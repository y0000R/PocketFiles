import SwiftUI

// MARK: - Text / Hex viewer

struct ViewerSheet: View {
    let target: ViewerTarget
    @Environment(\.dismiss) private var dismiss
    @State private var mode: Int
    @State private var text = ""
    @State private var isBinary = false
    @State private var hex = ""
    @State private var hexNote = ""
    @State private var loaded = false
    @State private var savedNote: String?

    init(target: ViewerTarget) {
        self.target = target
        _mode = State(initialValue: target.mode == .hex ? 1 : 0)
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Picker("查看方式", selection: $mode) {
                    Text("文本").tag(0)
                    Text("十六进制").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)

                if mode == 0 {
                    if isBinary {
                        VStack(spacing: 8) {
                            Image(systemName: "doc.zipper")
                                .font(.system(size: 36))
                                .foregroundColor(.secondary)
                            Text("这是二进制文件，请切到「十六进制」查看。")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        TextEditor(text: $text)
                            .font(.system(size: 12, design: .monospaced))
                            .autocorrectionDisabled(true)
                            .textInputAutocapitalization(.never)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        if !hexNote.isEmpty {
                            Text(hexNote)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 10)
                        }
                        ScrollView([.horizontal, .vertical]) {
                            Text(hex)
                                .font(.system(size: 11, design: .monospaced))
                                .textSelection(.enabled)
                                .padding(8)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .navigationTitle(target.url.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if mode == 0 && !isBinary {
                        Button("保存") { save() }
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { load() }
        .alert("提示", isPresented: Binding(get: { savedNote != nil }, set: { if !$0 { savedNote = nil } })) {
            Button("好", role: .cancel) { savedNote = nil }
        } message: {
            Text(savedNote ?? "")
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        let r = FileOps.readText(target.url)
        isBinary = r.isBinary
        text = r.text
        let h = FileOps.hexDump(target.url)
        hex = h.text
        if h.truncated {
            hexNote = "文件共 \(AppFmt.bytes(h.total))，这里只显示前 512 KB。"
        }
    }

    private func save() {
        guard !isBinary, let d = text.data(using: .utf8) else { return }
        do {
            try d.write(to: target.url)
            savedNote = "已保存"
        } catch {
            savedNote = "保存失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - File info

struct InfoSheet: View {
    let target: InfoTarget
    @Environment(\.dismiss) private var dismiss
    @State private var sha: String?
    @State private var md5: String?
    @State private var busy = false
    @State private var detail: [String] = []

    var body: some View {
        NavigationView {
            List {
                Section("基本信息") {
                    infoRow("名称", target.url.lastPathComponent)
                    infoRow("路径", target.url.path)
                    ForEach(detail, id: \.self) { line in
                        Text(line)
                            .font(.footnote)
                            .textSelection(.enabled)
                    }
                }
                Section("校验和") {
                    Button(busy ? "计算中…" : "计算 SHA-256 与 MD5") { calc() }
                        .disabled(busy)
                    if let s = sha {
                        checksumRow("SHA-256", s)
                    }
                    if let m = md5 {
                        checksumRow("MD5", m)
                    }
                }
            }
            .navigationTitle("文件信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { loadDetail() }
    }

    private func infoRow(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(k)
                .foregroundColor(.secondary)
                .font(.footnote)
            Spacer(minLength: 4)
            Text(v)
                .font(.footnote)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }

    private func checksumRow(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
        }
    }

    private func loadDetail() {
        let u = target.url
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .creationDateKey,
                                         .contentModificationDateKey, .posixPermissionsKey]
        let v = try? u.resourceValues(forKeys: keys)
        var lines: [String] = []
        let isDir = v?.isDirectory ?? false
        lines.append("类型：" + (isDir ? "文件夹" : "文件"))
        let size = isDir ? FileOps.totalSize(u) : Int64(v?.fileSize ?? 0)
        lines.append("大小：" + AppFmt.bytes(size))
        if let c = v?.creationDate {
            lines.append("创建：" + AppFmt.date.string(from: c))
        }
        if let m = v?.contentModificationDate {
            lines.append("修改：" + AppFmt.date.string(from: m))
        }
        if let p = v?.posixPermissions {
            lines.append("权限：" + String(p, radix: 8))
        }
        detail = lines
    }

    private func calc() {
        busy = true
        let url = target.url
        DispatchQueue.global(qos: .userInitiated).async {
            let s = FileOps.checksum(url, algorithm: "SHA-256")
            let m = FileOps.checksum(url, algorithm: "MD5")
            DispatchQueue.main.async {
                self.sha = s
                self.md5 = m
                self.busy = false
            }
        }
    }
}

// MARK: - Bookmarks

struct BookmarksSheet: View {
    @ObservedObject var workspace: Workspace
    var onOpen: (URL) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                if workspace.bookmarks.isEmpty {
                    Text("还没有收藏。回到主界面点右上角「文件夹+」图标，在系统「文件」里选一个文件夹授权给 PocketFiles，它就会出现在这里。")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(workspace.bookmarks) { b in
                        Button {
                            if let url = workspace.resolve(b) {
                                onOpen(url)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.name)
                                    .font(.body)
                                Text(b.path)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .onDelete { idx in
                        for i in idx {
                            workspace.removeBookmark(workspace.bookmarks[i])
                        }
                    }
                }
            }
            .navigationTitle("收藏夹")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}
