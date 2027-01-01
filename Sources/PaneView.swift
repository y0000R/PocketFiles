import SwiftUI

struct PaneView: View {
    @ObservedObject var model: PaneModel
    let isActive: Bool
    @ObservedObject var workspace: Workspace
    var onActivate: () -> Void
    var onOpenWith: (URL) -> Void = { _ in }

    @State private var viewer: ViewerTarget?
    @State private var preview: PreviewTarget?
    @State private var shareTarget: ShareTarget?
    @State private var info: InfoTarget?
    @State private var renameTarget: FileEntry?
    @State private var renameText = ""
    @State private var showRename = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            searchField
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.visible) { e in
                        row(e)
                    }
                    if model.visible.isEmpty {
                        Text("此文件夹为空")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .padding(16)
                    }
                }
            }
        }
        .sheet(item: $viewer) { target in
            ViewerSheet(target: target)
        }
        .sheet(item: $preview) { target in
            QuickLookView(url: target.url)
        }
        .sheet(item: $shareTarget) { target in
            ShareSheet(items: [target.url])
        }
        .sheet(item: $info) { target in
            InfoSheet(target: target)
        }
        .alert("重命名", isPresented: $showRename) {
            TextField("新名称", text: $renameText)
            Button("确定") { doRename() }
            Button("取消", role: .cancel) { renameTarget = nil }
        }
    }

    // MARK: - Header

    private var displayPath: String {
        let doc = FileOps.documentsURL.path
        let p = model.current.path
        if p == doc { return "内部存储" }
        if p.hasPrefix(doc + "/") { return "内部存储/" + String(p.dropFirst(doc.count + 1)) }
        return model.current.lastPathComponent
    }

    private var header: some View {
        HStack(spacing: 6) {
            Button {
                model.goBack()
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 20, height: 26)
            }
            .disabled(model.backStack.isEmpty)
            .opacity(model.backStack.isEmpty ? 0.3 : 1)

            Button {
                model.goUp()
            } label: {
                Image(systemName: "arrow.up")
                    .frame(width: 20, height: 26)
            }

            Text(displayPath)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.head)

            Spacer(minLength: 0)

            Button {
                model.load()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .frame(width: 20, height: 26)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(isActive ? Color.accentColor.opacity(0.12) : Color.clear)
    }

    private var searchField: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            TextField("筛选当前文件夹", text: $model.searchText)
                .font(.system(size: 12))
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    // MARK: - Row

    private func icon(_ e: FileEntry) -> String {
        if e.isDirectory { return "folder.fill" }
        let ext = e.url.pathExtension.lowercased()
        switch ext {
        case "png", "jpg", "jpeg", "gif", "webp", "heic", "bmp":
            return "photo"
        case "mp3", "wav", "m4a", "flac", "aac":
            return "music.note"
        case "mp4", "mov", "mkv", "avi":
            return "film"
        case "zip", "ipa", "apk", "jar", "7z", "rar", "tar", "gz":
            return "archivebox"
        case "txt", "md", "json", "plist", "xml", "csv", "log", "swift", "c", "h", "py", "js", "html", "css":
            return "doc.text"
        default:
            return "doc"
        }
    }

    private func iconColor(_ e: FileEntry) -> Color {
        if e.isDirectory { return .accentColor }
        let ext = e.url.pathExtension.lowercased()
        switch ext {
        case "png", "jpg", "jpeg", "gif", "webp", "heic", "bmp":
            return .orange
        case "mp3", "wav", "m4a", "flac", "aac":
            return .pink
        case "zip", "ipa", "apk", "jar", "7z", "rar", "tar", "gz":
            return .brown
        default:
            return .secondary
        }
    }

    private func subtitle(_ e: FileEntry) -> String {
        if e.isDirectory { return "文件夹" }
        return "\(AppFmt.bytes(e.size)) · \(AppFmt.date.string(from: e.modified))"
    }

    private func row(_ e: FileEntry) -> some View {
        let selected = model.selection.contains(e.url)
        return HStack(spacing: 6) {
            Image(systemName: icon(e))
                .font(.system(size: 15))
                .foregroundColor(iconColor(e))
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.name)
                    .font(.system(size: 13))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(subtitle(e))
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.accentColor)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? Color.accentColor.opacity(0.16) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { handleTap(e) }
        .contextMenu { contextMenu(e) }
    }

    private func handleTap(_ e: FileEntry) {
        onActivate()
        if !model.selection.isEmpty {
            model.toggle(e)
            return
        }
        if e.isDirectory {
            model.enter(e)
        } else if FileOps.looksLikeText(e.url) {
            // 文本文件直进文本编辑器
            viewer = ViewerTarget(url: e.url, mode: .text)
        } else {
            // 其他文件弹出「打开方式选择」
            onOpenWith(e.url)
        }
    }

    // MARK: - Context menu

    @ViewBuilder
    private func contextMenu(_ e: FileEntry) -> some View {
        Button {
            model.toggle(e)
        } label: {
            Label(model.selection.contains(e.url) ? "取消选择" : "选择", systemImage: "checkmark.circle")
        }
        Button {
            renameTarget = e
            renameText = e.name
            showRename = true
        } label: {
            Label("重命名", systemImage: "pencil")
        }
        Button {
            viewer = ViewerTarget(url: e.url, mode: FileOps.looksLikeText(e.url) ? .text : .hex)
        } label: {
            Label("文本/十六进制查看", systemImage: "doc.plaintext")
        }
        Button {
            shareTarget = ShareTarget(url: e.url)
        } label: {
            Label("系统分享", systemImage: "square.and.arrow.up")
        }
        Button {
            onOpenWith(e.url)
        } label: {
            Label("打开方式...", systemImage: "arrow.up.forward.app")
        }
        Button {
            let urls = model.selection.contains(e.url) ? Array(model.selection) : [e.url]
            workspace.copy(urls)
            workspace.toast = "已复制 \(urls.count) 项，可在任意一栏点「粘贴」"
        } label: {
            Label("复制", systemImage: "doc.on.doc")
        }
        Button {
            let urls = model.selection.contains(e.url) ? Array(model.selection) : [e.url]
            workspace.cut(urls)
            workspace.toast = "已剪切 \(urls.count) 项，可在任意一栏点「粘贴」"
        } label: {
            Label("剪切", systemImage: "scissors")
        }
        Button {
            compressOne(e)
        } label: {
            Label("压缩为 zip", systemImage: "archivebox")
        }
        if e.url.pathExtension.lowercased() == "zip" {
            Button {
                extractZip(e)
            } label: {
                Label("解压到此处", systemImage: "square.and.arrow.down")
            }
        }
        Button {
            info = InfoTarget(url: e.url)
        } label: {
            Label("信息", systemImage: "info.circle")
        }
        Divider()
        Button(role: .destructive) {
            deleteOne(e)
        } label: {
            Label("删除", systemImage: "trash")
        }
    }

    // MARK: - Item actions

    private func doRename() {
        guard let t = renameTarget else { return }
        renameTarget = nil
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != t.name else { return }
        let dest = t.url.deletingLastPathComponent().appendingPathComponent(name)
        workspace.run {
            try FileOps.fm.moveItem(at: t.url, to: dest)
        }
        model.load()
    }

    private func compressOne(_ e: FileEntry) {
        let dir = model.current
        let dest = FileOps.uniqueURL(in: dir, name: e.name + ".zip")
        workspace.run {
            try FileOps.zip([e.url], to: dest)
        }
        model.load()
    }

    private func extractZip(_ e: FileEntry) {
        let dir = model.current
        let folderName = e.url.deletingPathExtension().lastPathComponent
        let destDir = FileOps.uniqueURL(in: dir, name: folderName)
        workspace.run {
            try FileOps.fm.createDirectory(at: destDir, withIntermediateDirectories: true)
            _ = try FileOps.unzip(e.url, to: destDir)
        }
        model.load()
    }

    private func deleteOne(_ e: FileEntry) {
        workspace.run {
            try FileOps.delete([e.url])
        }
        model.selection.remove(e.url)
        model.load()
    }
}
