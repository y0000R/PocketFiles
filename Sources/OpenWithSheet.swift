import SwiftUI

struct OpenWithTarget: Identifiable {
    let id = UUID()
    let url: URL
}

struct BuiltinOpener: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String
    let color: Color
}

/// 内置打开方式目录 + 默认打开方式存取
enum OpenWithCatalog {
    static let all: [BuiltinOpener] = [
        .init(id: "quicklook", name: "预览", icon: "eye", color: .blue),
        .init(id: "text", name: "文本查看", icon: "doc.plaintext", color: .teal),
        .init(id: "hex", name: "十六进制查看", icon: "number", color: .orange),
        .init(id: "image", name: "图片浏览", icon: "photo", color: .green),
        .init(id: "info", name: "文件信息", icon: "info.circle", color: .gray),
        .init(id: "zip", name: "压缩为 zip", icon: "archivebox", color: .brown),
        .init(id: "unzip", name: "解压到此处", icon: "shippingbox", color: .indigo),
        .init(id: "share", name: "系统分享", icon: "square.and.arrow.up", color: .blue),
    ]

    static func isApplicable(_ m: BuiltinOpener, url: URL) -> Bool {
        if m.id == "unzip" { return url.pathExtension.lowercased() == "zip" }
        return true
    }

    static func defaultKey(for url: URL) -> String {
        "PocketFiles.openWith.default." + url.pathExtension.lowercased()
    }

    static func defaultOpener(for url: URL) -> BuiltinOpener? {
        guard let id = UserDefaults.standard.string(forKey: defaultKey(for: url)) else { return nil }
        guard let m = all.first(where: { $0.id == id }) else { return nil }
        return isApplicable(m, url: url) ? m : nil
    }
}

/// 「打开方式选择」弹窗：标题+搜索 / 六分类标签 / 内容区 / 右下角关闭。
struct OpenWithCard: View {
    let url: URL
    var onSelect: (BuiltinOpener) -> Void
    var onSystemPanel: () -> Void
    var onClose: () -> Void

    @State private var category = 0
    @State private var searchText = ""
    @State private var refresh = 0

    private let categories = ["内置", "系统建议", "文本", "图片", "视频", "音频"]

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            Divider()
            tabBar
            Divider()
            content
            Divider()
            HStack {
                Spacer()
                Button {
                    onClose()
                } label: {
                    Text("关闭")
                        .font(.subheadline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: 520)
        .background(Color(uiColor: .systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.25), radius: 18)
    }

    // MARK: - 第一行：标题 + 搜索

    private var titleBar: some View {
        HStack(spacing: 8) {
            Text("打开方式...")
                .font(.headline)
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                TextField("搜索打开方式", text: $searchText)
                    .font(.system(size: 12))
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.secondary.opacity(0.12))
            .cornerRadius(8)
            .frame(width: 150)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - 第二行：分类标签（横向占满，选中黑体加粗）

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(categories.indices, id: \.self) { i in
                if i > 0 {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.35))
                        .frame(width: 0.5, height: 18)
                }
                Button {
                    withAnimation(.easeInOut(duration: 0.12)) { category = i }
                } label: {
                    Text(categories[i])
                        .font(.system(size: 12, weight: category == i ? .bold : .regular))
                        .foregroundColor(category == i ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.plain)
            }
        }
        .background(Color.secondary.opacity(0.06))
    }

    // MARK: - 内容区

    @ViewBuilder
    private var content: some View {
        if category == 0 {
            builtinGrid
        } else {
            systemPanel
        }
    }

    private var builtinGrid: some View {
        let list = OpenWithCatalog.all
            .filter { OpenWithCatalog.isApplicable($0, url: url) }
            .filter { searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText) }
        return ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), spacing: 10)], spacing: 14) {
                ForEach(list) { m in
                    builtinCell(m)
                }
            }
            .padding(14)
        }
        .frame(maxHeight: 330)
        .id(refresh)
    }

    private func builtinCell(_ m: BuiltinOpener) -> some View {
        let isDefault = OpenWithCatalog.defaultOpener(for: url)?.id == m.id
        return Button {
            onSelect(m)
        } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(m.color.opacity(0.15))
                        .frame(width: 52, height: 52)
                    Image(systemName: m.icon)
                        .font(.system(size: 22))
                        .foregroundColor(m.color)
                    if isDefault {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                            .foregroundColor(.yellow)
                            .padding(3)
                            .background(Circle().fill(Color(uiColor: .systemBackground)))
                    }
                }
                Text(m.name)
                    .font(.system(size: 11))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                let key = OpenWithCatalog.defaultKey(for: url)
                if isDefault {
                    UserDefaults.standard.removeObject(forKey: key)
                } else {
                    UserDefaults.standard.set(m.id, forKey: key)
                }
                refresh += 1
            } label: {
                Label(isDefault ? "取消默认打开方式" : "设为默认打开方式",
                      systemImage: isDefault ? "star.slash" : "star")
            }
        }
    }

    private var systemPanel: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.and.arrow.up.on.square")
                .font(.system(size: 34))
                .foregroundColor(.secondary)
            Text(panelText)
                .font(.footnote)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Button {
                onSystemPanel()
            } label: {
                Label("打开系统面板", systemImage: "arrow.up.forward.app")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.accentColor.opacity(0.15))
                    .cornerRadius(10)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: 330)
    }

    private var panelText: String {
        let name = url.lastPathComponent
        switch category {
        case 1:
            return "iOS 系统会根据文件类型推荐所有能打开「\(name)」的应用（含系统自带方式），在系统面板中选择即可。"
        case 2:
            return "系统面板会列出支持文本查看或编辑的应用（按「\(name)」的类型匹配）。"
        case 3:
            return "系统面板会列出支持图片预览或编辑的应用（按「\(name)」的类型匹配）。"
        case 4:
            return "系统面板会列出支持视频播放或编辑的应用（按「\(name)」的类型匹配）。"
        case 5:
            return "系统面板会列出支持音频播放或编辑的应用（按「\(name)」的类型匹配）。"
        default:
            return ""
        }
    }
}
