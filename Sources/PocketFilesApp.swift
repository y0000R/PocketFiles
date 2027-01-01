import SwiftUI

extension Notification.Name {
    /// 从「其他应用打开」收到文件后发出的通知，object 为保存后的目标 URL（失败为 nil）。
    static let pocketFilesInbox = Notification.Name("pocketFilesInbox")
}

@main
struct PocketFilesApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    receiveFile(url)
                }
        }
    }

    /// 其他 App 通过「用其他应用打开」传文件进来时，复制到「收到的文件」文件夹。
    private func receiveFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let inbox = FileOps.documentsURL.appendingPathComponent("收到的文件")
        do {
            try FileOps.fm.createDirectory(at: inbox, withIntermediateDirectories: true)
            let dest = FileOps.uniqueURL(in: inbox, name: url.lastPathComponent)
            try FileOps.fm.copyItem(at: url, to: dest)
            NotificationCenter.default.post(name: .pocketFilesInbox, object: dest)
        } catch {
            NotificationCenter.default.post(name: .pocketFilesInbox, object: nil)
        }
    }
}
