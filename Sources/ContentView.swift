import SwiftUI

struct ContentView: View {
    @StateObject private var left: PaneModel
    @StateObject private var right: PaneModel
    @StateObject private var workspace: Workspace
    @State private var activePane: Int = 0
    @State private var showFolderPicker = false
    @State private var showBookmarks = false
    @State private var showNewFolder = false
    @State private var showNewFile = false
    @State private var newName = ""
    @State private var showDeleteConfirm = false
    @State private var showMCP = false
    @State private var showBatchRename = false
    @State private var showDuplicates = false
    @State private var showContentSearch = false
    @State private var showDiff = false
    @State private var showGallery = false
    @State private var openWithTarget: OpenWithTarget?
    @State private var cardViewer: ViewerTarget?
    @State private var cardPreview: PreviewTarget?
    @State private var cardInfo: InfoTarget?
    @State private var cardShare: ShareTarget?

    init() {
        let start = FileOps.documentsURL
        _left = StateObject(wrappedValue: PaneModel(id: 0, initial: start))
        _right = StateObject(wrappedValue: PaneModel(id: 1, initial: start))
        _workspace = StateObject(wrappedValue: Workspace())
    }

    private var active: PaneModel { activePane == 0 ? left : right }
    private var other: PaneModel { activePane == 0 ? right : left }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            GeometryReader { geo in
                HStack(spacing: 0) {
                    PaneView(model: left, isActive: activePane == 0, workspace: workspace,
                             onOpenWith: { url in openWith(url) }) {
                        activePane = 0
                    }
                    .frame(width: geo.size.width / 2)

                    Rectangle()
                        .fill(Color.secondary.opacity(0.35))
                        .frame(width: 1)

                    PaneView(model: right, isActive: activePane == 1, workspace: workspace,
                             onOpenWith: { url in openWith(url) }) {
                        activePane = 1
                    }
                    .frame(width: geo.size.width / 2 - 1)
                }
            }
            Divider()
            bottomBar
        }
        .background(Color(uiColor: .systemBackground))
        .sheet(isPresented: $showFolderPicker) {
            FolderPicker { url in
                showFolderPicker = false
                let picked = workspace.addBookmark(url: url)
                jump(active, to: picked)
            }
        }
        .sheet(isPresented: $showBookmarks) {
            BookmarksSheet(workspace: workspace) { url in
                showBookmarks = false
                jump(active, to: url)
            }
        }
        .sheet(isPresented: $showMCP) {
            MCPSheet()
        }
        .sheet(isPresented: $showBatchRename) {
            BatchRenameSheet(targets: Array(active.selection).sorted { $0.path < $1.path }) {
                active.clearSelection()
                active.load()
            }
        }
        .sheet(isPresented: $showDuplicates) {
            DuplicatesSheet(root: active.current, showHidden: active.showHidden) {
                active.load()
            }
        }
        .sheet(isPresented: $showContentSearch) {
            ContentSearchSheet(root: active.current, showHidden: active.showHidden)
        }
        .sheet(isPresented: $showDiff) {
            let sel = Array(active.selection).sorted { $0.path < $1.path }
            DiffSheet(urlA: sel[0], urlB: sel[1])
        }
        .sheet(isPresented: $showGallery) {
            GallerySheet(dir: active.current, showHidden: active.showHidden)
        }
        .alert("新建文件夹", isPresented: $showNewFolder) {
            TextField("名称", text: $newName)
            Button("确定") { createFolder() }
            Button("取消", role: .cancel) {}
        }
        .alert("新建文件", isPresented: $showNewFile) {
            TextField("文件名", text: $newName)
            Button("确定") { createFile() }
            Button("取消", role: .cancel) {}
        }
        .alert("删除所选项目？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) { deleteSelection() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("共 \(active.selection.count) 项，删除后不可恢复。")
        }
        .alert("提示", isPresented: Binding(get: { workspace.toast != nil }, set: { if !$0 { workspace.toast = nil } })) {
            Button("好", role: .cancel) { workspace.toast = nil }
        } message: {
            Text(workspace.toast ?? "")
        }
        .onReceive(NotificationCenter.default.publisher(for: .pocketFilesInbox)) { note in
            if let dest = note.object as? URL {
                workspace.toast = "已接收文件：\(dest.lastPathComponent)，保存在「收到的文件」里。"
            } else {
                workspace.toast = "接收文件失败，可能是该类型文件不允许复制。"
            }
            left.load()
            right.load()
        }
        .overlay(alignment: .center) {
            if let t = openWithTarget {
                ZStack {
                    Color.black.opacity(0.4)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { openWithTarget = nil }
                    OpenWithCard(
                        url: t.url,
                        onSelect: { m in executeBuiltin(m, url: t.url) },
                        onSystemPanel: { openSystemPanel(for: t.url) },
                        onClose: { openWithTarget = nil }
                    )
                    .padding(.horizontal, 20)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: openWithTarget != nil)
        .sheet(item: $cardViewer) { ViewerSheet(target: $0) }
        .sheet(item: $cardPreview) { QuickLookView(url: $0.url) }
        .sheet(item: $cardInfo) { InfoSheet(target: $0) }
        .sheet(item: $cardShare) { ShareSheet(items: [$0.url]) }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 14) {
            Text("PocketFiles")
                .font(.system(size: 18, weight: .bold))
            Spacer()
            Button {
                showBookmarks = true
            } label: {
                Image(systemName: "bookmark")
                    .frame(width: 30, height: 30)
            }
            Button {
                showFolderPicker = true
            } label: {
                Image(systemName: "folder.badge.plus")
                    .frame(width: 30, height: 30)
            }
            Button {
                showMCP = true
            } label: {
                Image(systemName: "network")
                    .frame(width: 30, height: 30)
            }
            Menu {
                Button {
                    activePane = 0
                } label: {
                    Label("激活左栏", systemImage: "rectangle.lefthalf.inset.filled")
                }
                Button {
                    activePane = 1
                } label: {
                    Label("激活右栏", systemImage: "rectangle.righthalf.inset.filled")
                }
                Divider()
                Menu("排序") {
                    ForEach(SortField.allCases) { f in
                        Button {
                            active.sortField = f
                        } label: {
                            if active.sortField == f {
                                Label(f.title, systemImage: "checkmark")
                            } else {
                                Text(f.title)
                            }
                        }
                    }
                    Divider()
                    Button(active.ascending ? "改为降序" : "改为升序") {
                        active.ascending.toggle()
                    }
                }
                Button {
                    active.showHidden.toggle()
                    active.load()
                } label: {
                    Label(active.showHidden ? "不显示隐藏文件" : "显示隐藏文件", systemImage: "eye")
                }
                Divider()
                Button {
                    active.selectAll()
                } label: {
                    Label("全选", systemImage: "checkmark.circle")
                }
                Button {
                    active.clearSelection()
                } label: {
                    Label("取消选择", systemImage: "xmark.circle")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .frame(width: 30, height: 30)
            }
        }
        .font(.system(size: 17))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.08))
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                toolButton("新建", "folder.badge.plus") {
                    newName = ""
                    showNewFolder = true
                }
                toolButton("新文件", "doc.badge.plus") {
                    newName = ""
                    showNewFile = true
                }
                toolButton("粘贴", "doc.on.clipboard") {
                    paste()
                }
                toolButton("复制到对栏", "doc.on.doc") {
                    sendToOther(move: false)
                }
                toolButton("移到对栏", "arrow.left.arrow.right") {
                    sendToOther(move: true)
                }
                toolButton("压缩", "archivebox") {
                    zipSelection()
                }
                toolButton("解压", "square.and.arrow.down") {
                    unzipSelection()
                }
                toolButton("删除", "trash") {
                    guard !active.selection.isEmpty else {
                        workspace.toast = "先选择要删除的项目"
                        return
                    }
                    showDeleteConfirm = true
                }
                toolButton("改名", "pencil.and.outline") {
                    guard !active.selection.isEmpty else {
                        workspace.toast = "先选择要批量重命名的文件"
                        return
                    }
                    showBatchRename = true
                }
                toolButton("查重", "square.3.layers.3d") {
                    showDuplicates = true
                }
                toolButton("搜索", "text.magnifyingglass") {
                    showContentSearch = true
                }
                toolButton("对比", "arrow.left.arrow.right.square") {
                    let sel = Array(active.selection).filter { u in
                        let isDir = (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                        return !isDir
                    }
                    guard sel.count == 2 else {
                        workspace.toast = "先选择恰好 2 个文件（不能是文件夹）再对比"
                        return
                    }
                    showDiff = true
                }
                toolButton("相册", "photo.on.rectangle") {
                    showGallery = true
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
        }
        .background(Color.secondary.opacity(0.08))
    }

    private func toolButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.system(size: 17))
                Text(title)
                    .font(.system(size: 10))
            }
            .frame(width: 62)
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func jump(_ pane: PaneModel, to url: URL) {
        if pane.current.path != url.path {
            pane.backStack.append(pane.current)
        }
        pane.current = url
        pane.searchText = ""
        pane.selection = []
        pane.load()
    }

    private func createFolder() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        workspace.run {
            _ = try FileOps.makeDir(in: active.current, name: name)
        }
        active.load()
    }

    private func createFile() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        workspace.run {
            _ = try FileOps.makeFile(in: active.current, name: name)
        }
        active.load()
    }

    private func paste() {
        guard !workspace.clip.isEmpty else {
            workspace.toast = "剪贴板为空，先对文件选择「复制」或「剪切」"
            return
        }
        workspace.paste(into: active.current)
        active.load()
        other.load()
    }

    private func sendToOther(move: Bool) {
        let targets = Array(active.selection)
        guard !targets.isEmpty else {
            workspace.toast = "先在当前栏选择文件"
            return
        }
        let dest = other.current
        workspace.run {
            try FileOps.moveCopy(from: targets, to: dest, move: move)
        }
        active.clearSelection()
        active.load()
        other.load()
    }

    private func zipSelection() {
        let targets = Array(active.selection).sorted { $0.path < $1.path }
        guard !targets.isEmpty else {
            workspace.toast = "先选择要压缩的文件或文件夹"
            return
        }
        let dir = active.current
        let baseName = targets.count == 1 ? targets[0].lastPathComponent : dir.lastPathComponent
        let dest = FileOps.uniqueURL(in: dir, name: baseName + ".zip")
        workspace.run {
            try FileOps.zip(targets, to: dest)
        }
        active.clearSelection()
        active.load()
    }

    private func unzipSelection() {
        let targets = Array(active.selection)
        guard targets.count == 1, targets[0].pathExtension.lowercased() == "zip" else {
            workspace.toast = "请只选择一个 .zip 文件"
            return
        }
        let zipURL = targets[0]
        let dir = active.current
        let folderName = zipURL.deletingPathExtension().lastPathComponent
        let destDir = FileOps.uniqueURL(in: dir, name: folderName)
        workspace.run {
            try FileOps.fm.createDirectory(at: destDir, withIntermediateDirectories: true)
            _ = try FileOps.unzip(zipURL, to: destDir)
        }
        active.clearSelection()
        active.load()
    }

    private func deleteSelection() {
        let targets = Array(active.selection)
        workspace.run {
            try FileOps.delete(targets)
        }
        active.clearSelection()
        active.load()
    }

    // MARK: - 打开方式选择

    /// 非文本文件点击入口：有默认打开方式则直接执行，否则弹选择窗。
    private func openWith(_ url: URL) {
        if let m = OpenWithCatalog.defaultOpener(for: url) {
            executeBuiltin(m, url: url)
            return
        }
        openWithTarget = OpenWithTarget(url: url)
    }

    private func executeBuiltin(_ m: BuiltinOpener, url: URL) {
        openWithTarget = nil
        switch m.id {
        case "quicklook", "image":
            DispatchQueue.main.asyncAfter(.now() + 0.18) { cardPreview = PreviewTarget(url: url) }
        case "text":
            DispatchQueue.main.asyncAfter(.now() + 0.18) { cardViewer = ViewerTarget(url: url, mode: .text) }
        case "hex":
            DispatchQueue.main.asyncAfter(.now() + 0.18) { cardViewer = ViewerTarget(url: url, mode: .hex) }
        case "info":
            DispatchQueue.main.asyncAfter(.now() + 0.18) { cardInfo = InfoTarget(url: url) }
        case "share":
            DispatchQueue.main.asyncAfter(.now() + 0.25) { cardShare = ShareTarget(url: url) }
        case "zip":
            let dest = FileOps.uniqueURL(in: url.deletingLastPathComponent(),
                                         name: url.deletingPathExtension().lastPathComponent + ".zip")
            workspace.run { try FileOps.zip([url], to: dest) }
            left.load()
            right.load()
        case "unzip":
            let dir = url.deletingLastPathComponent()
            let destDir = FileOps.uniqueURL(in: dir, name: url.deletingPathExtension().lastPathComponent)
            workspace.run {
                try FileOps.fm.createDirectory(at: destDir, withIntermediateDirectories: true)
                _ = try FileOps.unzip(url, to: destDir)
            }
            left.load()
            right.load()
        default:
            break
        }
    }

    private func openSystemPanel(for url: URL) {
        openWithTarget = nil
        DispatchQueue.main.asyncAfter(.now() + 0.25) { cardShare = ShareTarget(url: url) }
    }
}
