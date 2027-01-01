import Foundation
import ZIPFoundation
import CryptoKit

enum FileOps {
    static let fm = FileManager.default

    static var documentsURL: URL {
        if let u = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            return u.standardizedFileURL
        }
        return URL(fileURLWithPath: NSTemporaryDirectory()).standardizedFileURL
    }

    // MARK: - Listing

    static func list(_ dir: URL, showHidden: Bool) -> [FileEntry] {
        var opts: FileManager.DirectoryEnumerationOptions = []
        if !showHidden { opts.insert(.skipsHiddenFiles) }
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        let urls = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: opts)) ?? []
        var out: [FileEntry] = []
        for u in urls {
            let v = try? u.resourceValues(forKeys: Set(keys))
            let isDir = v?.isDirectory ?? false
            let size = Int64(v?.fileSize ?? 0)
            let date = v?.contentModificationDate ?? Date(timeIntervalSince1970: 0)
            out.append(FileEntry(url: u.standardizedFileURL, name: u.lastPathComponent, isDirectory: isDir, size: size, modified: date))
        }
        return out
    }

    static func sort(_ items: [FileEntry], by field: SortField, ascending: Bool) -> [FileEntry] {
        items.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory && !b.isDirectory }
            let r: ComparisonResult
            switch field {
            case .name:
                r = a.name.localizedStandardCompare(b.name)
            case .size:
                r = a.size == b.size ? .orderedSame : (a.size < b.size ? .orderedAscending : .orderedDescending)
            case .date:
                r = a.modified == b.modified ? .orderedSame : (a.modified < b.modified ? .orderedAscending : .orderedDescending)
            }
            if r == .orderedSame { return a.name < b.name }
            return ascending ? (r == .orderedAscending) : (r == .orderedDescending)
        }
    }

    static func looksLikeText(_ url: URL) -> Bool {
        let textExts: Set<String> = ["txt", "md", "json", "plist", "xml", "html", "htm", "css", "js", "ts",
                                     "swift", "c", "h", "m", "mm", "py", "sh", "log", "conf", "ini", "cfg",
                                     "yaml", "yml", "csv", "strings", "tsv", "lua", "java", "kt", "gradle",
                                     "properties", "entitlements"]
        if textExts.contains(url.pathExtension.lowercased()) { return true }
        guard let fh = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? fh.close() }
        if let d = try? fh.read(upToCount: 4096) {
            return !d.contains(0)
        }
        return false
    }

    // MARK: - Names and creation

    static func uniqueURL(in dir: URL, name: String) -> URL {
        var candidate = dir.appendingPathComponent(name)
        if !fm.fileExists(atPath: candidate.path) { return candidate }
        let ext = candidate.pathExtension
        let base = candidate.deletingPathExtension().lastPathComponent
        var i = 2
        while true {
            let n = ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)"
            candidate = dir.appendingPathComponent(n)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
            i += 1
        }
    }

    @discardableResult
    static func makeDir(in dir: URL, name: String) throws -> URL {
        let dest = uniqueURL(in: dir, name: name)
        try fm.createDirectory(at: dest, withIntermediateDirectories: false, attributes: nil)
        return dest
    }

    @discardableResult
    static func makeFile(in dir: URL, name: String) throws -> URL {
        let dest = uniqueURL(in: dir, name: name)
        try Data().write(to: dest)
        return dest
    }

    static func moveCopy(from urls: [URL], to dir: URL, move: Bool) throws {
        for u in urls {
            let dest = uniqueURL(in: dir, name: u.lastPathComponent)
            if dest.standardizedFileURL.path == u.standardizedFileURL.path { continue }
            if move { try fm.moveItem(at: u, to: dest) } else { try fm.copyItem(at: u, to: dest) }
        }
    }

    static func delete(_ urls: [URL]) throws {
        for u in urls where fm.fileExists(atPath: u.path) {
            try fm.removeItem(at: u)
        }
    }

    // MARK: - Size and checksums

    static func totalSize(_ url: URL) -> Int64 {
        let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
        if v?.isDirectory == true {
            var sum: Int64 = 0
            if let e = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey], options: [], errorHandler: nil) {
                for case let item as URL in e {
                    if let s = try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                        sum += Int64(s)
                    }
                }
            }
            return sum
        }
        return Int64(v?.fileSize ?? 0)
    }

    static func checksum(_ url: URL, algorithm: String) -> String? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        var hex = ""
        if algorithm == "SHA-256" {
            var h = SHA256()
            while let d = try? fh.read(upToCount: 262144), !d.isEmpty { h.update(data: d) }
            hex = h.finalize().map { String(format: "%02x", $0) }.joined()
        } else {
            var h = Insecure.MD5()
            while let d = try? fh.read(upToCount: 262144), !d.isEmpty { h.update(data: d) }
            hex = h.finalize().map { String(format: "%02x", $0) }.joined()
        }
        return hex
    }

    // MARK: - Readers

    static func readText(_ url: URL) -> (text: String, isBinary: Bool) {
        guard let data = try? Data(contentsOf: url) else { return ("", true) }
        let head = data.prefix(8192)
        if head.contains(0) { return ("", true) }
        if let s = String(data: data, encoding: .utf8) { return (s, false) }
        if let s = String(data: data, encoding: .isoLatin1) { return (s, false) }
        return ("", true)
    }

    static func hexDump(_ url: URL, limit: Int = 512 * 1024) -> (text: String, truncated: Bool, total: Int64) {
        guard let data = try? Data(contentsOf: url) else { return ("（无法读取文件）", false, 0) }
        let total = Int64(data.count)
        let slice = data.prefix(limit)
        let truncated = data.count > limit
        let bytes = [UInt8](slice)
        var lines: [String] = []
        lines.reserveCapacity(bytes.count / 16 + 1)
        var i = 0
        while i < bytes.count {
            let end = min(i + 16, bytes.count)
            var hexParts: [String] = []
            var ascii = ""
            for j in i..<end {
                let b = bytes[j]
                hexParts.append(String(format: "%02X", b))
                if b >= 32 && b < 127 {
                    ascii.append(Character(UnicodeScalar(b)))
                } else {
                    ascii.append(".")
                }
            }
            let padded = hexParts.joined(separator: " ")
            lines.append(String(format: "%08X  %@  %@", i, padded, ascii))
            i = end
        }
        return (lines.joined(separator: "\n"), truncated, total)
    }

    // MARK: - Archives

    static func relativePath(_ url: URL, to base: URL) -> String {
        let b = base.standardizedFileURL.path
        let p = url.standardizedFileURL.path
        if p.hasPrefix(b) {
            return String(p.dropFirst(b.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        return url.lastPathComponent
    }

    static func zip(_ urls: [URL], to dest: URL) throws {
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        let archive = try Archive(url: dest, accessMode: .create)
        for u in urls {
            let isDir = (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let base = u.deletingLastPathComponent()
            if isDir {
                try archive.addEntry(with: u.lastPathComponent + "/", relativeTo: base)
                if let e = fm.enumerator(at: u, includingPropertiesForKeys: [.isDirectoryKey], options: [], errorHandler: nil) {
                    for case let item as URL in e {
                        let rel = relativePath(item, to: base)
                        if rel.isEmpty { continue }
                        let d = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                        if d {
                            try archive.addEntry(with: rel + "/", relativeTo: base)
                        } else {
                            try archive.addEntry(with: rel, relativeTo: base, compressionMethod: .deflate)
                        }
                    }
                }
            } else {
                try archive.addEntry(with: u.lastPathComponent, relativeTo: base, compressionMethod: .deflate)
            }
        }
    }

    /// Octal permission string, e.g. "755". Uses FileManager because URLResourceValues has no posix permissions on iOS.
    static func posixPermissions(_ url: URL) -> String? {
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
              let mode = attrs[FileAttributeKey.posixPermissions] as? NSNumber else { return nil }
        return String(mode.intValue, radix: 8)
    }

    static func unzip(_ archiveURL: URL, to dir: URL) throws -> Int {
        let archive = try Archive(url: archiveURL, accessMode: .read)
        let destBase = dir.standardizedFileURL.path
        var count = 0
        for entry in archive {
            let path = entry.path
            if path.hasPrefix("/") || path.contains("..") { continue }
            let target = dir.appendingPathComponent(path).standardizedFileURL
            if !target.path.hasPrefix(destBase) { continue }
            if entry.type == .directory || path.hasSuffix("/") {
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
                continue
            }
            if entry.type == .symlink { continue }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            var data = Data()
            _ = try archive.extract(entry, bufferSize: 65536) { chunk in data.append(chunk) }
            try data.write(to: target)
            count += 1
        }
        return count
    }
}
