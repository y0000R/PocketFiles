import Foundation
import UIKit
import ImageIO

enum DiffKind {
    case same, add, del
}

struct DiffRow: Identifiable {
    let id = UUID()
    let kind: DiffKind
    let text: String
    let noA: Int   // 文件 A 的行号（不适用为 0）
    let noB: Int   // 文件 B 的行号（不适用为 0）
}

struct GrepHit: Identifiable {
    let id = UUID()
    let file: URL
    let lineNo: Int
    let text: String
}

/// 第二批工具的核心逻辑：批量重命名、查重、内容搜索、文本对比、缩略图。
enum FileTools {
    static let fm = FileManager.default

    // MARK: - 批量重命名

    enum RenameMode { case number, replace, affix }

    /// 计算某个文件在指定模式下的新文件名；不适用时返回 nil（跳过）。
    static func newName(for url: URL, index: Int, mode: RenameMode,
                        prefix: String, suffix: String,
                        find: String, replaceWith: String,
                        startNumber: Int, pad: Int) -> String? {
        let ext = url.pathExtension
        let base = url.deletingPathExtension().lastPathComponent
        let stem: String
        switch mode {
        case .number:
            let n = String(startNumber + index)
            let padded = n.count < pad ? String(repeating: "0", count: pad - n.count) + n : n
            stem = prefix + padded + suffix
        case .replace:
            guard !find.isEmpty else { return nil }
            let r = base.replacingOccurrences(of: find, with: replaceWith)
            guard r != base else { return nil }
            stem = r
        case .affix:
            guard !(prefix.isEmpty && suffix.isEmpty) else { return nil }
            stem = prefix + base + suffix
        }
        guard !stem.isEmpty else { return nil }
        return ext.isEmpty ? stem : "\(stem).\(ext)"
    }

    static func batchRename(_ urls: [URL], mode: RenameMode,
                            prefix: String, suffix: String,
                            find: String, replaceWith: String,
                            startNumber: Int, pad: Int) -> (done: Int, errors: [String]) {
        var done = 0
        var errors: [String] = []
        for (i, u) in urls.enumerated() {
            guard let name = newName(for: u, index: i, mode: mode,
                                     prefix: prefix, suffix: suffix,
                                     find: find, replaceWith: replaceWith,
                                     startNumber: startNumber, pad: pad) else { continue }
            let dest = u.deletingLastPathComponent().appendingPathComponent(name)
            if dest.path == u.path { continue }
            if fm.fileExists(atPath: dest.path) {
                errors.append("\(u.lastPathComponent) → \(name)：目标名已存在")
                continue
            }
            do {
                try fm.moveItem(at: u, to: dest)
                done += 1
            } catch {
                errors.append("\(u.lastPathComponent)：\(error.localizedDescription)")
            }
        }
        return (done, errors)
    }

    // MARK: - 递归扫描

    static func fileSize(_ url: URL) -> Int64 {
        return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    static func recursiveFiles(_ root: URL, showHidden: Bool, limit: Int = 30000) -> [URL] {
        var out: [URL] = []
        let keys: [URLResourceKey] = [.isDirectoryKey]
        let opts: FileManager.DirectoryEnumerationOptions = showHidden ? [] : [.skipsHiddenFiles]
        guard let e = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: opts, errorHandler: nil) else {
            return out
        }
        for case let u as URL in e {
            if out.count >= limit { break }
            let isDir = (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if !isDir {
                out.append(u.standardizedFileURL)
            }
        }
        return out
    }

    // MARK: - 重复文件查找

    /// 按「大小相同 → 内容 MD5 相同」分组，返回每组文件列表。
    static func findDuplicates(_ files: [URL]) -> [[URL]] {
        var bySize: [Int64: [URL]] = [:]
        for f in files {
            let s = Int64((try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            bySize[s, default: []].append(f)
        }
        var groups: [[URL]] = []
        for (size, list) in bySize where list.count > 1 && size > 0 {
            var byHash: [String: [URL]] = [:]
            for f in list {
                let h = FileOps.checksum(f, algorithm: "MD5") ?? "读取失败"
                byHash[h, default: []].append(f)
            }
            for g in byHash.values where g.count > 1 {
                groups.append(g)
            }
        }
        return groups.sorted { ($0.first?.path ?? "") < ($1.first?.path ?? "") }
    }

    // MARK: - 文本内容搜索

    private static func isSearchable(_ url: URL) -> Bool {
        let skipExts: Set<String> = ["zip", "ipa", "apk", "jar", "7z", "rar", "tar", "gz",
                                     "png", "jpg", "jpeg", "gif", "webp", "heic", "bmp",
                                     "mp3", "wav", "m4a", "flac", "aac", "ogg",
                                     "mp4", "mov", "mkv", "avi", "webm",
                                     "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx",
                                     "ttf", "otf", "woff", "woff2", "so", "dylib", "a", "o"]
        return !skipExts.contains(url.pathExtension.lowercased())
    }

    static func grep(_ root: URL, query: String, caseSensitive: Bool,
                     showHidden: Bool, maxHits: Int = 300) -> (hits: [GrepHit], truncated: Bool, scanned: Int) {
        var hits: [GrepHit] = []
        var truncated = false
        let files = recursiveFiles(root, showHidden: showHidden)
        for f in files {
            if hits.count >= maxHits { truncated = true; break }
            guard isSearchable(f) else { continue }
            guard let data = try? Data(contentsOf: f) else { continue }
            guard data.count <= 2_000_000 else { continue }          // 跳过 2MB 以上的"文本"文件
            guard !data.prefix(4096).contains(0) else { continue }   // 跳过二进制
            guard let content = String(data: data, encoding: .utf8) else { continue }
            let lines = content.components(separatedBy: "\n")
            for (i, line) in lines.enumerated() {
                let matched = caseSensitive
                    ? line.contains(query)
                    : line.localizedCaseInsensitiveContains(query)
                if matched {
                    hits.append(GrepHit(file: f, lineNo: i + 1, text: String(line.prefix(200))))
                    if hits.count >= maxHits { truncated = true; break }
                }
            }
        }
        return (hits, truncated, files.count)
    }

    // MARK: - 文本对比（逐行 LCS diff）

    static func diff(_ aURL: URL, _ bURL: URL) -> (rows: [DiffRow], note: String) {
        guard let da = try? Data(contentsOf: aURL), let db = try? Data(contentsOf: bURL) else {
            return ([], "无法读取文件。")
        }
        guard let ta = String(data: da, encoding: .utf8) ?? String(data: da, encoding: .isoLatin1),
              let tb = String(data: db, encoding: .utf8) ?? String(data: db, encoding: .isoLatin1) else {
            return ([], "无法按文本读取，请确认两个文件都是文本文件。")
        }
        var la = ta.components(separatedBy: "\n")
        var lb = tb.components(separatedBy: "\n")
        var note = ""
        let cap = 2000
        if la.count > cap || lb.count > cap {
            note = "文件超过 \(cap) 行，仅对比前 \(cap) 行。"
            la = Array(la.prefix(cap))
            lb = Array(lb.prefix(cap))
        }
        let n = la.count, m = lb.count
        // LCS 动态规划
        var dp = [[Int16]](repeating: [Int16](repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                dp[i][j] = la[i] == lb[j] ? dp[i + 1][j + 1] + 1 : max(dp[i + 1][j], dp[i][j + 1])
            }
        }
        var rows: [DiffRow] = []
        var i = 0, j = 0
        while i < n && j < m {
            if la[i] == lb[j] {
                rows.append(DiffRow(kind: .same, text: la[i], noA: i + 1, noB: j + 1))
                i += 1; j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                rows.append(DiffRow(kind: .del, text: la[i], noA: i + 1, noB: 0))
                i += 1
            } else {
                rows.append(DiffRow(kind: .add, text: lb[j], noA: 0, noB: j + 1))
                j += 1
            }
        }
        while i < n {
            rows.append(DiffRow(kind: .del, text: la[i], noA: i + 1, noB: 0))
            i += 1
        }
        while j < m {
            rows.append(DiffRow(kind: .add, text: lb[j], noA: 0, noB: j + 1))
            j += 1
        }
        return (rows, note)
    }

    // MARK: - 图片缩略图

    static func imageExtensions: Set<String> {
        ["png", "jpg", "jpeg", "gif", "webp", "heic", "bmp", "tiff"]
    }

    static func images(in dir: URL, showHidden: Bool) -> [URL] {
        return FileOps.list(dir, showHidden: showHidden)
            .filter { !$0.isDirectory && imageExtensions.contains($0.url.pathExtension.lowercased()) }
            .map { $0.url }
    }

    static func loadImage(_ url: URL, maxPixel: CGFloat) -> UIImage? {
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }
}
