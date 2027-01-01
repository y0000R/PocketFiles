import SwiftUI
import UIKit

struct ShareTarget: Identifiable {
    let id = UUID()
    let url: URL
}

/// 「打开方式…」：调起系统分享面板，自动列出手机上所有能打开该文件类型的应用。
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        return vc
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
