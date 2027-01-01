import SwiftUI

// MARK: - 批量重命名

struct BatchRenameSheet: View {
    let targets: [URL]
    var onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0
    @State private var prefix = ""
    @State private var suffix = ""
    @State private var findText = ""
    @State private var replaceText = ""
    @State private var startNumber = 1
    @State private var pad = 3
    @State private var note: String?
    @State private var applySucceeded = false

    private var renameMode: FileTools.RenameMode {
        [FileTools.RenameMode.number, .replace, .affix][mode]
    }

    private var previews: [RenamePreview] {
        targets.prefix(30).enumerated().map { (i, u) in
            let n = FileTools.newName(for: u, index: i, mode: renameMode,
                                      prefix: prefix, suffix: suffix,
                                      find: findText, replaceWith: replaceText,
                                      startNumber: startNumber, pad: pad) ?? u.lastPathComponent
            return RenamePreview(id: i, old: u.lastPathComponent, new: n)
        }
    }

    private struct RenamePreview: Identifiable {
        let id: Int
        let old: String
        let new: String
    }

    var body: some View {
        NavigationView {
            Form {
                Section("模式") {
                    Picker("模式", selection: $mode) {
                        Text("序号编号").tag(0)
                        Text("查找替换").tag(1)
                        Text("加前后缀").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                Section("参数（共 \(targets.count) 个文件）") {
                    if mode == 0 {
                        TextField("前缀，如 Photo_", text: $prefix)
                            .autocorrectionDisabled(true)
                        TextField("后缀，可留空", text: $suffix)
                            .autocorrectionDisabled(true)
                        HStack {
                            Text("起始编号")
                            Spacer()
                            TextField("1", value: $startNumber, formatter: NumberFormatter())
                                .multilineTextAlignment(.trailing)
                                .frame(width: 70)
                                .keyboardType(.numberPad)
                        }
                        HStack {
                            Text("位数不足补 0")
                            Spacer()
                            TextField("3", value: $pad, formatter: NumberFormatter())
                                .multilineTextAlignment(.trailing)
                                .frame(width: 70)
                                .keyboardType(.numberPad)
                        }
                    } else if mode == 1 {
                        TextField("查找（文件名中的文字）", text: $findText)
                            .autocorrectionDisabled(true)
                        TextField("替换为（可留空表示删除）", text: $replaceText)
                            .autocorrectionDisabled(true)
                    } else {
                        TextField("加在原名称前面", text: $prefix)
                            .autocorrectionDisabled(true)
                        TextField("加在原名称后面（扩展名之前）", text: $suffix)
                            .autocorrectionDisabled(true)
                    }
                }
                if !previews.isEmpty {
                    Section("预览（最多显示 30 条）") {
                        ForEach(previews) { p in
                            HStack(spacing: 6) {
                                Text(p.old)
                                    .font(.system(size: 11))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 9))
                                    .foregroundColor(.secondary)
                                Text(p.new)
                                    .font(.system(size: 11, weight: .semibold))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                    }
                }
            }
            .navigationTitle("批量重命名")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("应用") { apply() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .alert("结果", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) {
            Button("好") {
                if applySucceeded {
                    onDone()
                    dismiss()
                }
            }
        } message: {
            Text(note ?? "")
        }
    }

    private func apply() {
        let r = FileTools.batchRename(targets, mode: renameMode,
                                      prefix: prefix, suffix: suffix,
                                      find: findText, replaceWith: replaceText,
                                      startNumber: startNumber, pad: max(1, pad))
        var msg = "已重命名 \(r.done) 个文件。"
        if !r.errors.isEmpty {
            msg += "\n" + r.errors.prefix(10).joined(separator: "\n")
            if r.errors.count > 10 { msg += "\n…共 \(r.errors.count) 条问题" }
        }
        applySucceeded = r.done > 0
        note = msg
    }
}

// MARK: - 重复文件查找

struct DuplicatesSheet: View {
    let root: URL
    let showHidden: Bool
    var onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var scanning = true
    @State private var groups: [[URL]] = []
    @State private var marks: Set<URL> = []
    @State private var totalScanned = 0
    @State private var confirmDelete = false
    @State private var note: String?
    @State private var deleteSucceeded = false

    var body: some View {
        NavigationView {
            Group {
                if scanning {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("正在递归扫描并计算校验和…")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if groups.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.seal")
                            .font(.system(size: 34))
                            .foregroundColor(.green)
                        Text("没有发现重复文件")
                            .font(.headline)
                        Text("共扫描 \(totalScanned) 个文件（含子文件夹）。")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        Section {
                            Text("共 \(groups.count) 组重复。每组默认保留第一个，其余打勾待删；点某一文件可切换是否删除。")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        ForEach(groups.indices, id: \.self) { gi in
                            let g = groups[gi]
                            Section("组 \(gi + 1) · \(AppFmt.bytes(FileTools.fileSize(g[0]))) · \(g.count) 个") {
                                ForEach(g, id: \.path) { u in
                                    row(u)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("重复文件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        confirmDelete = true
                    } label: {
                        Label("删除已标记（\(marks.count) 个）", systemImage: "trash")
                    }
                    .disabled(scanning || marks.isEmpty)
                }
            }
            .alert("确认删除？", isPresented: $confirmDelete) {
                Button("删除", role: .destructive) { deleteMarked() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将永久删除 \(marks.count) 个文件，不可恢复。")
            }
            .alert("结果", isPresented: Binding(get: { note != nil }, set: { if !$0 { note = nil } })) {
                Button("好") {
                    if deleteSucceeded {
                        onDone()
                        dismiss()
                    }
                }
            } message: {
                Text(note ?? "")
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { scan() }
    }

    private func row(_ u: URL) -> some View {
        let marked = marks.contains(u)
        return Button {
            if marked { marks.remove(u) } else { marks.insert(u) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: marked ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(marked ? .red : .secondary)
                    .font(.system(size: 15))
                Text(FileOps.relativePath(u, to: root))
                    .font(.footnote)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
        }
    }

    private func scan() {
        DispatchQueue.global(qos: .userInitiated).async {
            let files = FileTools.recursiveFiles(root, showHidden: showHidden)
            let found = FileTools.findDuplicates(files)
            DispatchQueue.main.async {
                totalScanned = files.count
                groups = found
                var m: Set<URL> = []
                for g in found {
                    for (i, u) in g.enumerated() where i > 0 { m.insert(u) }
                }
                marks = m
                scanning = false
            }
        }
    }

    private func deleteMarked() {
        let targets = Array(marks)
        do {
            try FileOps.delete(targets)
            deleteSucceeded = true
            note = "已删除 \(targets.count) 个重复文件。"
        } catch {
            deleteSucceeded = false
            note = "删除失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 文本内容搜索

struct ContentSearchSheet: View {
    let root: URL
    let showHidden: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var caseSensitive = false
    @State private var searching = false
    @State private var hits: [GrepHit] = []
    @State private var truncated = false
    @State private var scanned = 0
    @State private var searched = false
    @State private var viewer: ViewerTarget?

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField("在文件内容里搜索关键字", text: $query)
                            .autocorrectionDisabled(true)
                            .textInputAutocapitalization(.never)
                            .onSubmit { run() }
                        Button("搜索") { run() }
                            .disabled(query.isEmpty || searching)
                    }
                    .padding(8)
                    .background(Color.secondary.opacity(0.1))
                    .cornerRadius(8)
                    Toggle("区分大小写", isOn: $caseSensitive)
                        .font(.footnote)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)

                Divider()

                if searching {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("正在搜索…")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !searched {
                    VStack(spacing: 8) {
                        Image(systemName: "text.magnifyingglass")
                            .font(.system(size: 34))
                            .foregroundColor(.secondary)
                        Text("输入关键字后点「搜索」，\n会在当前文件夹（含子文件夹）的文本文件里逐行查找。")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if hits.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "questionmark.folder")
                            .font(.system(size: 34))
                            .foregroundColor(.secondary)
                        Text("没有找到包含「\(query)」的文本")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                        Text("共扫描 \(scanned) 个文件")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        Section {
                            Text("命中 \(hits.count) 处\(truncated ? "（已达上限，未显示全部）" : "")，共扫描 \(scanned) 个文件。点结果可查看整个文件。")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        ForEach(hits) { h in
                            Button {
                                viewer = ViewerTarget(url: h.file, mode: .text)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "doc.text")
                                            .font(.system(size: 11))
                                            .foregroundColor(.accentColor)
                                        Text("\(FileOps.relativePath(h.file, to: root)) 第 \(h.lineNo) 行")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    Text(h.text)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(.primary)
                                        .lineLimit(2)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("内容搜索")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .sheet(item: $viewer) { target in
            ViewerSheet(target: target)
        }
    }

    private func run() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searching = true
        searched = false
        DispatchQueue.global(qos: .userInitiated).async {
            let r = FileTools.grep(root, query: q, caseSensitive: caseSensitive,
                                   showHidden: showHidden, maxHits: 300)
            DispatchQueue.main.async {
                hits = r.hits
                truncated = r.truncated
                scanned = r.scanned
                searching = false
                searched = true
            }
        }
    }
}

// MARK: - 文件对比

struct DiffSheet: View {
    let urlA: URL
    let urlB: URL
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [DiffRow] = []
    @State private var note = ""
    @State private var loading = true

    private var added: Int { rows.filter { $0.kind == .add }.count }
    private var removed: Int { rows.filter { $0.kind == .del }.count }
    private var same: Int { rows.filter { $0.kind == .same }.count }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if loading {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    if !note.isEmpty {
                        Text(note)
                            .font(.caption)
                            .foregroundColor(.orange)
                            .padding(6)
                    }
                    Text("A：\(urlA.lastPathComponent)   B：\(urlB.lastPathComponent)   相同 \(same) 行，A 独有 \(removed) 行，B 独有 \(added) 行")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                    Divider()
                    if rows.isEmpty {
                        Text("（空文件）")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(rows) { r in
                                    diffRow(r)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("文件对比")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { compute() }
    }

    private func diffRow(_ r: DiffRow) -> some View {
        let (color, bg, sign): (Color, Color, String) = {
            switch r.kind {
            case .same: return (.secondary, Color.clear, " ")
            case .del: return (.red, Color.red.opacity(0.10), "-")
            case .add: return (.green, Color.green.opacity(0.10), "+")
            }
        }()
        let body = r.text.isEmpty ? " " : r.text
        return HStack(alignment: .top, spacing: 0) {
            Text(r.noA == 0 ? "" : String(r.noA))
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.secondary.opacity(0.7))
                .frame(width: 34, alignment: .trailing)
            Text(r.noB == 0 ? "" : String(r.noB))
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.secondary.opacity(0.7))
                .frame(width: 34, alignment: .trailing)
            Text(sign)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(color)
                .frame(width: 14)
            Text(body)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(r.kind == .same ? Color.secondary : color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 6)
        }
        .padding(.vertical, 1)
        .background(bg)
    }

    private func compute() {
        DispatchQueue.global(qos: .userInitiated).async {
            let r = FileTools.diff(urlA, urlB)
            DispatchQueue.main.async {
                rows = r.rows
                note = r.note
                loading = false
            }
        }
    }
}

// MARK: - 相册视图

struct GallerySheet: View {
    let dir: URL
    let showHidden: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var images: [URL] = []
    @State private var previewIndex: Int?

    private let columns = [GridItem(.adaptive(minimum: 105), spacing: 2)]

    var body: some View {
        NavigationView {
            Group {
                if images.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 34))
                            .foregroundColor(.secondary)
                        Text("这个文件夹里没有图片")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(images.indices, id: \.self) { i in
                                Button {
                                    previewIndex = i
                                } label: {
                                    GalleryThumb(url: images[i])
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2)
                    }
                }
            }
            .navigationTitle("相册（\(images.count) 张）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear {
            images = FileTools.images(in: dir, showHidden: showHidden)
        }
        .fullScreenCover(isPresented: Binding(get: { previewIndex != nil }, set: { if !$0 { previewIndex = nil } })) {
            if let idx = previewIndex {
                GalleryPreview(images: images, startIndex: idx)
            }
        }
    }
}

struct GalleryThumb: View {
    let url: URL
    @State private var img: UIImage?

    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.secondary.opacity(0.15))
            if let img = img {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ProgressView()
            }
        }
        .frame(height: 105)
        .clipped()
        .onAppear { load() }
    }

    private func load() {
        guard img == nil else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let u = FileTools.loadImage(url, maxPixel: 320)
            DispatchQueue.main.async { img = u }
        }
    }
}

struct GalleryPreview: View {
    let images: [URL]
    let startIndex: Int
    @Environment(\.dismiss) private var dismiss
    @State private var index: Int

    init(images: [URL], startIndex: Int) {
        self.images = images
        self.startIndex = startIndex
        _index = State(initialValue: startIndex)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(images.indices, id: \.self) { i in
                    GalleryPage(url: images[i])
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 26))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(12)
                    }
                }
                Spacer()
            }
        }
    }
}

struct GalleryPage: View {
    let url: URL
    @State private var img: UIImage?

    var body: some View {
        Group {
            if let img = img {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color.black)
        .onAppear { load() }
    }

    private func load() {
        guard img == nil else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let u = FileTools.loadImage(url, maxPixel: 2048)
            DispatchQueue.main.async { img = u }
        }
    }
}
