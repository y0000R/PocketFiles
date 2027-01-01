import SwiftUI
import UIKit

struct MCPSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var running = MCPHTTPServer.shared.isRunning
    @State private var address = ""
    @State private var errorText: String?

    var body: some View {
        NavigationView {
            List {
                Section {
                    Toggle("启用 MCP 服务", isOn: Binding(get: { running }, set: { setRunning($0) }))
                    if running {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("地址（给支持 Streamable HTTP 的 AI 客户端）")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(address + "/mcp")
                                .font(.system(size: 13, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        Button("复制地址") {
                            UIPasteboard.general.string = address + "/mcp"
                        }
                    }
                    if let e = errorText {
                        Text(e)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                } header: {
                    Text("MCP 服务（局域网）")
                } footer: {
                    Text("在支持 MCP 的 AI 客户端（Claude Desktop、Cursor 等）里添加此地址后，AI 就能调用下面的工具来读写 PocketFiles 里的文件。只允许访问 App 自己的「内部存储」以及你用「文件」授权过的文件夹；使用期间请让 PocketFiles 留在前台，电脑和手机连在同一个 Wi-Fi。")
                }

                Section("Tools（AI 可调用的内置工具）") {
                    ForEach(MCPTools.names, id: \.self) { n in
                        Text(n)
                            .font(.system(size: 12, design: .monospaced))
                    }
                }
            }
            .navigationTitle("MCP 服务")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { refresh() }
    }

    private func refresh() {
        running = MCPHTTPServer.shared.isRunning
        let ip = mcpLocalIPAddress() ?? "127.0.0.1"
        address = "http://\(ip):\(MCPHTTPServer.shared.port)"
    }

    private func setRunning(_ on: Bool) {
        errorText = nil
        if on {
            do {
                try MCPHTTPServer.shared.start(port: 8765)
                refresh()
            } catch {
                errorText = "启动失败：\(error.localizedDescription)"
                running = false
            }
        } else {
            MCPHTTPServer.shared.stop()
            refresh()
        }
    }
}
