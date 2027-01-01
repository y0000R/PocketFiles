import Foundation
import Combine

final class Workspace: ObservableObject {
    @Published var clip: [URL] = []
    @Published var clipIsCut: Bool = false
    @Published var bookmarks: [BookmarkItem] = []
    @Published var toast: String?

    private let key = "PocketFiles.bookmarks.v1"

    init() {
        loadBookmarks()
    }

    func copy(_ urls: [URL]) {
        clip = urls
        clipIsCut = false
    }

    func cut(_ urls: [URL]) {
        clip = urls
        clipIsCut = true
    }

    func clearClip() {
        clip = []
        clipIsCut = false
    }

    func paste(into dir: URL) {
        guard !clip.isEmpty else {
            toast = "剪贴板为空"
            return
        }
        do {
            try FileOps.moveCopy(from: clip, to: dir, move: clipIsCut)
            if clipIsCut { clearClip() }
        } catch {
            toast = "粘贴失败：\(error.localizedDescription)"
        }
    }

    func run(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            toast = "操作失败：\(error.localizedDescription)"
        }
    }

    // MARK: - Bookmarks (folders picked from the Files app)

    func loadBookmarks() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let items = try? JSONDecoder().decode([BookmarkItem].self, from: data) else { return }
        bookmarks = items
    }

    func saveBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    @discardableResult
    func addBookmark(url: URL) -> URL {
        _ = url.startAccessingSecurityScopedResource()
        if bookmarks.contains(where: { $0.path == url.path }) { return url }
        guard let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else {
            toast = "无法记住这个文件夹，请重试。"
            return url
        }
        bookmarks.append(BookmarkItem(name: url.lastPathComponent, path: url.path, bookmark: data))
        saveBookmarks()
        return url
    }

    func removeBookmark(_ item: BookmarkItem) {
        bookmarks.removeAll { $0.id == item.id }
        saveBookmarks()
    }

    func resolve(_ item: BookmarkItem) -> URL? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: item.bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else {
            toast = "这个收藏已失效，请重新添加。"
            return nil
        }
        _ = url.startAccessingSecurityScopedResource()
        return url
    }
}
