# PocketFiles

iOS 上的双栏文件管理器（SwiftUI），灵感来自 Android 上的
[OpenManager](https://github.com/uamo11/OpenManager) 与
[MP-Manager](https://github.com/AbdurazaaqMohammed/MP-Manager)，
定位是「iOS 上接近 MT 管理器的基本文件管理体验」。

> 本项目为独立编写的原生 iOS 应用，不复用上述 Android 项目的代码（它们为 GPL 许可的 Kotlin/Java 工程，无法在 iOS 运行）。

## 功能（v0.1）

- **双栏**：左右两个独立的文件面板，各自有返回栈、排序、筛选、选中状态；点哪一栏哪一栏就是「活动栏」
- **两栏之间传文件**：复制到对栏 / 移动到对栏
- **文件操作**：新建文件夹、新建文件、重命名、删除、复制、剪切、粘贴、批量选择
- **压缩与解压**：选中文件/文件夹压缩为 zip；选中 zip 解压到新文件夹（基于 ZIPFoundation）
- **查看与编辑**：文本文件可编辑保存；任意文件可用十六进制查看（前 512 KB）
- **信息与校验**：大小、创建/修改时间、权限（八进制）；一键计算 SHA-256 与 MD5
- **筛选与排序**：按名称/大小/日期排序，支持升序降序、显示隐藏文件、按名称筛选
- **文件夹关联**：通过系统「文件」选择器授权任意文件夹（iCloud Drive、On My iPhone、外置磁盘等），以书签形式记住，下次直接进入
- **文件共享**：`UIFileSharingEnabled` 已开启，App 自己的「内部存储」出现在系统「文件」App 的「我的 iPhone → PocketFiles」里
- **MCP 服务（v0.2）**：App 内置 MCP 服务器（JSON-RPC 2.0，Streamable HTTP，`POST /mcp`，默认端口 8765）。在 App 里点顶部网络图标 → 打开开关，把显示的 `http://<手机IP>:8765/mcp` 填进支持 MCP 的 AI 客户端，AI 即可调用内置工具操作文件。

### MCP Tools（内置小工具）

| 工具 | 作用 |
|---|---|
| `get_roots` | 列出允许访问的根目录（内部存储 + 已授权文件夹） |
| `list_dir` | 列出目录内容（支持隐藏文件开关） |
| `file_info` | 文件/文件夹信息：类型、大小、时间、权限 |
| `read_file` | 按 UTF-8 文本读取文件（可限字节数） |
| `write_file` | 写入文本到文件（覆盖/创建） |
| `make_dir` | 新建文件夹（可递归） |
| `delete` | 删除文件/文件夹（递归，不可恢复） |
| `zip` | 把文件/文件夹压缩成 zip |
| `unzip` | 解压 zip 到文件夹 |
| `search` | 按文件名递归搜索 |

访问策略：所有路径都必须在「App 内部存储」或用户通过「文件」App 授权过的文件夹之内，越界会直接被拒绝。MCP 服务默认关闭，只有在 App 里手动打开才监听局域网，且 App 退到后台时可能被系统挂起。

## 已知限制（受 iOS 沙盒限制）

- 只能访问 **App 自己的目录**（内部存储）和 **你在「文件」里明确授权的文件夹**；不能浏览 `/var`、其他 App 的目录或系统文件（这是非越狱 iOS 的硬限制，与 GX Files / Fila 等相同）
- 没有 APK 反编译 / DEX / ARSC 等 Android 专属能力；iOS 对应的「应用包」是 IPA（zip 格式），可用本工具的压缩/十六进制功能查看 IPA 内容
- 十六进制查看目前只读（v0.1）

## 构建

项目用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 从 `project.yml` 生成 Xcode 工程，
GitHub Actions 在 macOS 上编译 **未签名 IPA** 并发布到 Releases。

本地（macOS）：

```bash
python3 tools/make_icon.py
xcodegen generate
xcodebuild -project PocketFiles.xcodeproj -scheme PocketFiles -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/PocketFiles.app Payload/
zip -qry PocketFiles-unsigned.ipa Payload
```

## 安装

把 Releases 里的 `PocketFiles-unsigned.ipa` 用 Sideloadly（或 AltStore/SideStore）以你的 Apple ID 自签安装即可，
装完需在「设置 → 通用 → VPN 与设备管理」信任证书，并开启「开发者模式」。免费 Apple ID 签名的有效期为 7 天。

## 许可

MIT，见 [LICENSE](LICENSE)。
