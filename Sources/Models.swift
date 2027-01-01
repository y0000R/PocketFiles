import Foundation
import CryptoKit

struct FileEntry: Identifiable, Hashable {
    let url: URL
    let name: String
    let isDirectory: Bool
    let size: Int64
    let modified: Date
    var id: URL { url }
}

enum SortField: String, CaseIterable, Identifiable {
    case name, size, date
    var id: String { rawValue }
    var title: String {
        switch self {
        case .name: return "名称"
        case .size: return "大小"
        case .date: return "日期"
        }
    }
}

struct BookmarkItem: Codable, Identifiable, Hashable {
    var id: String { path }
    let name: String
    let path: String
    let bookmark: Data
}

struct ViewerTarget: Identifiable {
    enum Mode { case text, hex }
    let id = UUID()
    let url: URL
    let mode: Mode
}

struct InfoTarget: Identifiable {
    let id = UUID()
    let url: URL
}

enum AppFmt {
    static let date: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    static func bytes(_ n: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useKB, .useMB, .useGB, .useBytes]
        return f.string(fromByteCount: n)
    }
}
