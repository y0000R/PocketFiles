import Foundation

/// Built-in "Tools" exposed through the MCP server.
/// Every path is checked against the allowed roots: the app's Documents folder
/// plus folders the user granted from the Files app (stored as bookmarks).
final class MCPTools {
    static let shared = MCPTools()
    static let names: [String] = ["get_roots", "list_dir", "file_info", "read_file", "write_file",
                                  "make_dir", "delete", "zip", "unzip", "search",
                                  "find_duplicates", "grep_text", "diff_files"]

    private let bookmarkKey = "PocketFiles.bookmarks.v1"

    // MARK: - Roots / path policy

    static var documentsRoot: URL { FileOps.documentsURL }

    static func allowedRoots() -> [URL] {
        var roots: [URL] = [documentsRoot]
        if let data = UserDefaults.standard.data(forKey: "PocketFiles.bookmarks.v1"),
           let items = try? JSONDecoder().decode([BookmarkItem].self, from: data) {
            for it in items {
                var stale = false
                if let url = try? URL(resolvingBookmarkData: it.bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) {
                    _ = url.startAccessingSecurityScopedResource()
                    roots.append(url.standardizedFileURL)
                }
            }
        }
        return roots
    }

    /// Maps a client supplied path to a URL inside the allowed roots.
    /// "" or "/" means the app's Documents folder. A leading "/" is treated as the
    /// virtual root of Documents (so "/notes/a.txt" == Documents/notes/a.txt), unless
    /// it is already a real absolute path inside an allowed root (e.g. the value
    /// returned by get_roots). Relative paths are relative to Documents too.
    static func resolve(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let roots = allowedRoots()
        let doc = documentsRoot
        if trimmed.isEmpty || trimmed == "/" { return doc }

        if trimmed.hasPrefix("/") {
            // 1) real absolute path inside an allowed root (as printed by get_roots)
            let abs = URL(fileURLWithPath: trimmed).standardizedFileURL
            if isInside(abs, roots: roots) { return abs }
            // 2) virtual path relative to Documents
            let rel = String(trimmed.dropFirst())
            let virt = doc.appendingPathComponent(rel).standardizedFileURL
            if isInside(virt, roots: roots) { return virt }
            return nil
        }

        let relURL = doc.appendingPathComponent(trimmed).standardizedFileURL
        if isInside(relURL, roots: roots) { return relURL }
        return nil
    }

    private static func isInside(_ url: URL, roots: [URL]) -> Bool {
        let p = url.path
        for r in roots {
            let rp = r.standardizedFileURL.path
            if p == rp || p.hasPrefix(rp.hasSuffix("/") ? rp : rp + "/") { return true }
        }
        return false
    }

    // MARK: - Definitions (tools/list)

    func definitions() -> [[String: Any]] {
        [
            tool("get_roots", "列出允许访问的根目录（App 内部存储以及用户授权的文件夹），返回名称与绝对路径。",
                 properties: [:]),
            tool("list_dir", "列出目录内容。path 为绝对路径；省略或传 \"/\" 表示内部存储根目录。",
                 properties: ["path": prop("string", "目录的绝对路径"),
                              "show_hidden": prop("boolean", "是否列出隐藏文件，默认 false")]),
            tool("file_info", "查看文件或文件夹的信息：类型、大小、创建/修改时间。",
                 properties: ["path": prop("string", "文件或文件夹的绝对路径")],
                 required: ["path"]),
            tool("read_file", "按 UTF-8 文本读取一个文件（最多返回 max_bytes 字节）。",
                 properties: ["path": prop("string", "文件的绝对路径"),
                              "max_bytes": prop("integer", "最多读取的字节数，默认 65536")],
                 required: ["path"]),
            tool("write_file", "把文本内容写入文件（覆盖已有内容，文件不存在则创建）。",
                 properties: ["path": prop("string", "目标文件的绝对路径"),
                              "content": prop("string", "要写入的 UTF-8 文本")],
                 required: ["path", "content"]),
            tool("make_dir", "创建文件夹（可递归创建多级目录）。",
                 properties: ["path": prop("string", "要创建的文件夹绝对路径")],
                 required: ["path"]),
            tool("delete", "删除文件或文件夹（文件夹会递归删除，不可恢复）。",
                 properties: ["path": prop("string", "要删除的路径")],
                 required: ["path"]),
            tool("zip", "把一个或多个文件/文件夹压缩成 zip 归档。",
                 properties: ["paths": prop("array", "要压缩的路径列表（绝对路径）"),
                              "dest": prop("string", "输出的 .zip 文件绝对路径")],
                 required: ["paths", "dest"]),
            tool("unzip", "把 zip 归档解压到一个文件夹（不存在则创建）。",
                 properties: ["zip": prop("string", ".zip 文件的绝对路径"),
                              "dest": prop("string", "解压到的文件夹绝对路径；省略则在 zip 同目录新建同名文件夹")],
                 required: ["zip"]),
            tool("search", "按文件名递归搜索（不区分大小写，子串匹配）。",
                 properties: ["query": prop("string", "文件名关键字"),
                              "path": prop("string", "搜索起点，默认内部存储根目录"),
                              "max_results": prop("integer", "最多返回条数，默认 50")],
                 required: ["query"]),
            tool("find_duplicates", "在目录内递归查找内容完全相同的重复文件（按大小+MD5 分组）。",
                 properties: ["path": prop("string", "扫描起点目录，默认内部存储根目录")]),
            tool("grep_text", "在目录内递归搜索文本文件的内容（逐行查找关键字）。",
                 properties: ["query": prop("string", "要搜索的关键字"),
                              "path": prop("string", "搜索起点目录，默认内部存储根目录"),
                              "case_sensitive": prop("boolean", "是否区分大小写，默认 false"),
                              "max_results": prop("integer", "最多返回条数，默认 100")],
                 required: ["query"]),
            tool("diff_files", "逐行对比两个文本文件的差异。",
                 properties: ["path_a": prop("string", "第一个文件的绝对路径"),
                              "path_b": prop("string", "第二个文件的绝对路径")],
                 required: ["path_a", "path_b"])
        ]
    }

    private func prop(_ type: String, _ desc: String) -> [String: Any] {
        if type == "array" {
            return ["type": "array", "description": desc, "items": ["type": "string"]]
        }
        return ["type": type, "description": desc]
    }

    private func tool(_ name: String, _ desc: String, properties: [String: Any], required: [String] = []) -> [String: Any] {
        ["name": name, "description": desc,
         "inputSchema": ["type": "object", "properties": properties, "required": required]]
    }

    // MARK: - Call (tools/call)

    func call(name: String, args: [String: Any]) -> [String: Any] {
        switch name {
        case "get_roots": return rootsTool()
        case "list_dir": return listDir(args)
        case "file_info": return fileInfo(args)
        case "read_file": return readFile(args)
        case "write_file": return writeFile(args)
        case "make_dir": return makeDir(args)
        case "delete": return deleteTool(args)
        case "zip": return zipTool(args)
        case "unzip": return unzipTool(args)
        case "search": return searchTool(args)
        case "find_duplicates": return findDuplicatesTool(args)
        case "grep_text": return grepTool(args)
        case "diff_files": return diffTool(args)
        default: return text("未知工具：\(name)", isError: true)
        }
    }

    private func text(_ s: String, isError: Bool = false) -> [String: Any] {
        let item: [String: Any] = ["type": "text", "text": s]
        return ["content": [item], "isError": isError]
    }

    private func str(_ a: [String: Any], _ k: String) -> String? {
        if let s = a[k] as? String { return s }
        return nil
    }

    private func int(_ a: [String: Any], _ k: String, _ def: Int) -> Int {
        if let i = a[k] as? Int { return i }
        if let n = a[k] as? NSNumber { return n.intValue }
        return def
    }

    private func bool(_ a: [String: Any], _ k: String) -> Bool {
        if let b = a[k] as? Bool { return b }
        if let n = a[k] as? NSNumber { return n.boolValue }
        return false
    }

    // MARK: - Tool implementations

    private func rootsTool() -> [String: Any] {
        let roots = MCPTools.allowedRoots()
        var lines: [String] = []
        for (i, r) in roots.enumerated() {
            let name = i == 0 ? "内部存储" : r.lastPathComponent
            lines.append("\(name): \(r.path)")
        }
        return text(lines.joined(separator: "\n"))
    }

    private func listDir(_ a: [String: Any]) -> [String: Any] {
        let raw = str(a, "path") ?? "/"
        guard let dir = MCPTools.resolve(raw) else { return text("路径不在允许范围内：\(raw)", isError: true) }
        var isDir: ObjCBool = false
        guard FileOps.fm.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else {
            return text("目录不存在：\(dir.path)", isError: true)
        }
        let entries = FileOps.list(dir, showHidden: bool(a, "show_hidden"))
        var lines = ["目录：\(dir.path)", ""]
        if entries.isEmpty {
            lines.append("（空文件夹）")
        } else {
            for e in FileOps.sort(entries, by: .name, ascending: true) {
                if e.isDirectory {
                    lines.append("DIR   \(e.name)/")
                } else {
                    lines.append("FILE  \(e.size)\t\(e.name)")
                }
            }
        }
        return text(lines.joined(separator: "\n"))
    }

    private func fileInfo(_ a: [String: Any]) -> [String: Any] {
        let raw = str(a, "path") ?? ""
        guard let url = MCPTools.resolve(raw) else { return text("路径不在允许范围内：\(raw)", isError: true) }
        guard FileOps.fm.fileExists(atPath: url.path) else { return text("不存在：\(url.path)", isError: true) }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey]
        let v = try? url.resourceValues(forKeys: keys)
        let isDir = v?.isDirectory ?? false
        var lines = ["名称：\(url.lastPathComponent)", "路径：\(url.path)", "类型：\(isDir ? "文件夹" : "文件")"]
        let size = isDir ? FileOps.totalSize(url) : Int64(v?.fileSize ?? 0)
        lines.append("大小：\(size) 字节（\(AppFmt.bytes(size))）")
        if let c = v?.creationDate { lines.append("创建：\(AppFmt.date.string(from: c))") }
        if let m = v?.contentModificationDate { lines.append("修改：\(AppFmt.date.string(from: m))") }
        if let p = FileOps.posixPermissions(url) { lines.append("权限：" + p) }
        return text(lines.joined(separator: "\n"))
    }

    private func readFile(_ a: [String: Any]) -> [String: Any] {
        let raw = str(a, "path") ?? ""
        guard let url = MCPTools.resolve(raw) else { return text("路径不在允许范围内：\(raw)", isError: true) }
        guard let data = try? Data(contentsOf: url) else { return text("无法读取：\(url.path)", isError: true) }
        if data.prefix(8192).contains(0) {
            return text("这是二进制文件（\(data.count) 字节），无法按文本读取。", isError: true)
        }
        let maxBytes = max(1, int(a, "max_bytes", 65536))
        let slice = data.prefix(maxBytes)
        var out = String(data: slice, encoding: .utf8) ?? String(decoding: slice, as: UTF8.self)
        if data.count > maxBytes {
            out += "\n…（已截断：文件共 \(data.count) 字节，仅返回前 \(maxBytes) 字节）"
        }
        return text(out)
    }

    private func writeFile(_ a: [String: Any]) -> [String: Any] {
        let raw = str(a, "path") ?? ""
        guard let url = MCPTools.resolve(raw) else { return text("路径不在允许范围内：\(raw)", isError: true) }
        let content = str(a, "content") ?? ""
        do {
            try FileOps.fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard let data = content.data(using: .utf8) else { return text("内容无法编码为 UTF-8", isError: true) }
            try data.write(to: url)
            return text("已写入 \(data.count) 字节：\(url.path)")
        } catch {
            return text("写入失败：\(error.localizedDescription)", isError: true)
        }
    }

    private func makeDir(_ a: [String: Any]) -> [String: Any] {
        let raw = str(a, "path") ?? ""
        guard let url = MCPTools.resolve(raw) else { return text("路径不在允许范围内：\(raw)", isError: true) }
        do {
            try FileOps.fm.createDirectory(at: url, withIntermediateDirectories: true)
            return text("已创建文件夹：\(url.path)")
        } catch {
            return text("创建失败：\(error.localizedDescription)", isError: true)
        }
    }

    private func deleteTool(_ a: [String: Any]) -> [String: Any] {
        let raw = str(a, "path") ?? ""
        guard let url = MCPTools.resolve(raw) else { return text("路径不在允许范围内：\(raw)", isError: true) }
        if url.standardizedFileURL.path == MCPTools.documentsRoot.path {
            return text("不能删除内部存储根目录。", isError: true)
        }
        guard FileOps.fm.fileExists(atPath: url.path) else { return text("不存在：\(url.path)", isError: true) }
        do {
            try FileOps.fm.removeItem(at: url)
            return text("已删除：\(url.path)")
        } catch {
            return text("删除失败：\(error.localizedDescription)", isError: true)
        }
    }

    private func zipTool(_ a: [String: Any]) -> [String: Any] {
        let rawPaths = (a["paths"] as? [Any] ?? []).compactMap { $0 as? String }
        guard !rawPaths.isEmpty else { return text("paths 不能为空", isError: true) }
        guard let destRaw = str(a, "dest") else { return text("缺少 dest", isError: true) }
        guard let dest = MCPTools.resolve(destRaw) else { return text("目标路径不在允许范围内：\(destRaw)", isError: true) }
        var urls: [URL] = []
        for p in rawPaths {
            guard let u = MCPTools.resolve(p) else { return text("路径不在允许范围内：\(p)", isError: true) }
            guard FileOps.fm.fileExists(atPath: u.path) else { return text("不存在：\(u.path)", isError: true) }
            urls.append(u)
        }
        do {
            try FileOps.zip(urls, to: dest)
            return text("已压缩 \(urls.count) 项 → \(dest.path)")
        } catch {
            return text("压缩失败：\(error.localizedDescription)", isError: true)
        }
    }

    private func unzipTool(_ a: [String: Any]) -> [String: Any] {
        let zipRaw = str(a, "zip") ?? ""
        guard let zipURL = MCPTools.resolve(zipRaw) else { return text("路径不在允许范围内：\(zipRaw)", isError: true) }
        guard FileOps.fm.fileExists(atPath: zipURL.path) else { return text("不存在：\(zipURL.path)", isError: true) }
        let destURL: URL
        if let d = str(a, "dest"), !d.isEmpty {
            guard let u = MCPTools.resolve(d) else { return text("目标路径不在允许范围内：\(d)", isError: true) }
            destURL = u
        } else {
            let base = zipURL.deletingPathExtension().lastPathComponent
            destURL = FileOps.uniqueURL(in: zipURL.deletingLastPathComponent(), name: base)
        }
        do {
            try FileOps.fm.createDirectory(at: destURL, withIntermediateDirectories: true)
            let n = try FileOps.unzip(zipURL, to: destURL)
            return text("已解压 \(n) 个文件 → \(destURL.path)")
        } catch {
            return text("解压失败：\(error.localizedDescription)", isError: true)
        }
    }

    private func searchTool(_ a: [String: Any]) -> [String: Any] {
        let query = (str(a, "query") ?? "").lowercased()
        guard !query.isEmpty else { return text("query 不能为空", isError: true) }
        let startRaw = str(a, "path") ?? "/"
        guard let start = MCPTools.resolve(startRaw) else { return text("路径不在允许范围内：\(startRaw)", isError: true) }
        let limit = max(1, int(a, "max_results", 50))
        var results: [String] = []
        if let e = FileOps.fm.enumerator(at: start, includingPropertiesForKeys: [.isDirectoryKey], options: [], errorHandler: nil) {
            for case let item as URL in e {
                if results.count >= limit { break }
                if item.lastPathComponent.lowercased().contains(query) {
                    results.append(item.path)
                }
            }
        }
        if results.isEmpty { return text("没有找到名称包含「\(query)」的文件。") }
        // /var 在 iOS 上是 /private/var 的符号链接，去掉前缀使路径可被其他工具直接使用。
        let display = results.map { p in
            p.hasPrefix("/private/") ? String(p.dropFirst("/private".count)) : p
        }
        return text(display.joined(separator: "\n"))
    }

    private func findDuplicatesTool(_ a: [String: Any]) -> [String: Any] {
        let raw = str(a, "path") ?? "/"
        guard let root = MCPTools.resolve(raw) else { return text("路径不在允许范围内：\(raw)", isError: true) }
        var isDir: ObjCBool = false
        guard FileOps.fm.fileExists(atPath: root.path, isDirectory: &isDir), isDir.boolValue else {
            return text("目录不存在：\(root.path)", isError: true)
        }
        let files = FileTools.recursiveFiles(root, showHidden: false)
        let groups = FileTools.findDuplicates(files)
        if groups.isEmpty {
            return text("共扫描 \(files.count) 个文件，没有发现内容完全相同的重复文件。")
        }
        var lines: [String] = ["共扫描 \(files.count) 个文件，发现 \(groups.count) 组重复文件："]
        let maxGroups = 30
        for (i, g) in groups.prefix(maxGroups).enumerated() {
            lines.append("")
            lines.append("组 \(i + 1)（\(AppFmt.bytes(FileTools.fileSize(g[0])))，\(g.count) 个）：")
            for u in g {
                lines.append("  \(u.path)")
            }
        }
        if groups.count > maxGroups {
            lines.append("…还有 \(groups.count - maxGroups) 组未显示")
        }
        return text(lines.joined(separator: "\n"))
    }

    private func grepTool(_ a: [String: Any]) -> [String: Any] {
        let query = str(a, "query") ?? ""
        guard !query.isEmpty else { return text("query 不能为空", isError: true) }
        let raw = str(a, "path") ?? "/"
        guard let root = MCPTools.resolve(raw) else { return text("路径不在允许范围内：\(raw)", isError: true) }
        let caseSensitive = bool(a, "case_sensitive")
        let limit = max(1, int(a, "max_results", 100))
        let r = FileTools.grep(root, query: query, caseSensitive: caseSensitive,
                               showHidden: false, maxHits: limit)
        if r.hits.isEmpty {
            return text("没有找到内容包含「\(query)」的文本文件（共扫描 \(r.scanned) 个文件）。")
        }
        var lines = ["在 \(r.scanned) 个文件中命中 \(r.hits.count) 处\(r.truncated ? "（已达上限）" : "")："]
        for h in r.hits {
            let t = String(h.text.prefix(160))
            lines.append("\(h.file.path):\(h.lineNo): \(t)")
        }
        return text(lines.joined(separator: "\n"))
    }

    private func diffTool(_ a: [String: Any]) -> [String: Any] {
        guard let rawA = str(a, "path_a"), let rawB = str(a, "path_b") else {
            return text("需要 path_a 和 path_b 两个参数", isError: true)
        }
        guard let urlA = MCPTools.resolve(rawA) else { return text("路径不在允许范围内：\(rawA)", isError: true) }
        guard let urlB = MCPTools.resolve(rawB) else { return text("路径不在允许范围内：\(rawB)", isError: true) }
        guard FileOps.fm.fileExists(atPath: urlA.path) else { return text("不存在：\(urlA.path)", isError: true) }
        guard FileOps.fm.fileExists(atPath: urlB.path) else { return text("不存在：\(urlB.path)", isError: true) }
        let r = FileTools.diff(urlA, urlB)
        if !r.note.isEmpty {
            return text("无法完成对比：\(r.note)")
        }
        let same = r.rows.filter { $0.kind == .same }.count
        let removed = r.rows.filter { $0.kind == .del }.count
        let added = r.rows.filter { $0.kind == .add }.count
        var lines = ["A：\(urlA.path)", "B：\(urlB.path)",
                     "相同 \(same) 行，A 独有 \(removed) 行，B 独有 \(added) 行。"]
        let diffs = r.rows.filter { $0.kind != .same }
        if diffs.isEmpty {
            lines.append("两个文件内容完全相同。")
        } else {
            lines.append("")
            lines.append("差异（最多显示 100 处）：")
            for d in diffs.prefix(100) {
                let body = String(d.text.prefix(120))
                switch d.kind {
                case .del:
                    lines.append("- A 行 \(d.noA): \(body)")
                case .add:
                    lines.append("+ B 行 \(d.noB): \(body)")
                case .same:
                    break
                }
            }
            if diffs.count > 100 {
                lines.append("…共 \(diffs.count) 处差异")
            }
        }
        return text(lines.joined(separator: "\n"))
    }
}
