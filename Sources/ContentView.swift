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
                    PaneView(model: left, isActive: activePane == 0, workspace: workspace) {
                        activePane = 0
                    }
                    .frame(width: geo.size.width / 2)

                    Rectangle()
                        .fill(Color.secondary.opacity(0.35))
                        .frame(width: 1)

                    PaneView(model: right, isActive: activePane == 1, workspace: workspace) {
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
}
