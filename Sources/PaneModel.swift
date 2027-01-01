import Foundation
import Combine

final class PaneModel: ObservableObject {
    let id: Int
    @Published var current: URL
    @Published var entries: [FileEntry] = []
    @Published var selection: Set<URL> = []
    @Published var backStack: [URL] = []
    @Published var sortField: SortField = .name
    @Published var ascending: Bool = true
    @Published var showHidden: Bool = false
    @Published var searchText: String = ""

    init(id: Int, initial: URL) {
        self.id = id
        self.current = initial
        load()
    }

    func load() {
        entries = FileOps.list(current, showHidden: showHidden)
        let alive = Set(entries.map { $0.url })
        selection = selection.intersection(alive)
    }

    var visible: [FileEntry] {
        let filtered = entries.filter { e in
            searchText.isEmpty ? true : e.name.localizedCaseInsensitiveContains(searchText)
        }
        return FileOps.sort(filtered, by: sortField, ascending: ascending)
    }

    func enter(_ entry: FileEntry) {
        guard entry.isDirectory else { return }
        backStack.append(current)
        current = entry.url
        selection = []
        searchText = ""
        load()
    }

    func goBack() {
        guard let prev = backStack.popLast() else { return }
        current = prev
        selection = []
        searchText = ""
        load()
    }

    func goUp() {
        let parent = current.deletingLastPathComponent()
        if parent.path == current.path { return }
        backStack.append(current)
        current = parent
        selection = []
        searchText = ""
        load()
    }

    func toggle(_ entry: FileEntry) {
        if selection.contains(entry.url) {
            selection.remove(entry.url)
        } else {
            selection.insert(entry.url)
        }
    }

    func selectAll() {
        selection = Set(visible.map { $0.url })
    }

    func clearSelection() {
        selection = []
    }
}
