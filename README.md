# PinSight

![PinSight app icon](app-icon.svg)

PinSight（中文名：贴图识文）是一个面向 macOS 的原生截图工具，目标是把“截图、贴图、文字识别、公式识别、AI 追问和 Markdown 导出”放进同一条轻量工作流里。

它更接近 Snipaste 的桌面贴图体验，但额外加入 OCR、LaTeX、AI 多模态问答和会话记忆。项目当前适配 macOS 14+，已在 macOS 14.5 开发环境中验证。

## 名称与图标

- 英文名：`PinSight`
- 中文名：`贴图识文`
- macOS 显示名：`贴图识文`
- SwiftPM product：`PinSight`
- Bundle ID：`com.nelson.PinSight`
- 应用图标源码：`app-icon.svg`
- 图标生成脚本：`script/generate_app_icon.py`

图标采用 macOS 原生圆角图标风格：浅色圆角底板代表原生 App，蓝色取景框代表截图区域，气泡代表文字识别与问答，`AI` 圆形标识代表多模态 AI 能力。

打包时，`script/build_and_run.sh` 会调用 `script/generate_app_icon.py` 生成透明背景的 1024x1024 PNG，再转换为标准 macOS `.icns`：

```text
dist/PinSight.app/Contents/Resources/PinSight.icns
```

## 核心功能

- 原生截图流程：支持全局快捷键启动截图，快捷键可在设置中自由录制和保存。
- 桌面贴图：截图可以固定在屏幕上，支持移动、右键显示工具栏、复制、保存和关闭。
- OCR 文字识别：基于 macOS Vision 框架识别截图文字，识别后可在截图上选择和复制文本。
- LaTeX 公式提取：通过配置的多模态 AI 模型，将截图中的公式转换为 LaTeX。
- AI 问答：可围绕当前截图直接提问，支持同一会话继续追问。
- Markdown 导出：支持将截图、OCR 文本、公式和会话内容导出为 Markdown。
- AI 服务配置：内置 OpenAI、Google Gemini、豆包 / 火山方舟、通义千问 / 阿里云百炼和自定义 OpenAI 兼容端点。
- 原生图标生成：打包脚本会自动生成 macOS `.icns` 图标。

## 系统要求

- macOS 14.0 或更高版本。
- Swift 5.10 或更高版本。
- Xcode Command Line Tools。
- 可选：Python 3 和 Pillow，用于生成应用图标。当前开发环境已包含 Pillow。

如果本机只安装了 Command Line Tools，构建时可能出现类似下面的 warning：

```text
xcrun: error: unable to lookup item 'PlatformPath'
```

只要最终出现 `Build complete!`，这个 warning 通常不影响当前 SwiftPM 构建和运行。

## 快速开始

克隆项目后，在项目根目录执行：

```bash
swift build --product PinSight
```

打包并启动应用：

```bash
./script/build_and_run.sh
```

只验证能否构建并启动：

```bash
./script/build_and_run.sh --verify
```

查看应用日志：

```bash
./script/build_and_run.sh --logs
```

查看内部 telemetry 日志：

```bash
./script/build_and_run.sh --telemetry
```

## 使用方式

1. 打开应用。
2. 在设置页配置截图快捷键，默认是 `Command-Shift-2`。
3. 使用快捷键或工具栏按钮开始截图。
4. 截图后可以选择复制、贴图、OCR、公式识别、AI 问答或导出。
5. 如果需要 AI 能力，在设置页选择服务商、填写 API Key，并点击“测试连接”。

## AI 服务配置

应用使用 OpenAI 兼容的 Chat Completions 请求格式。当前内置服务商包括：

- OpenAI
- Google Gemini
- 豆包 / 火山方舟
- 通义千问 / 阿里云百炼
- 自定义 OpenAI 兼容服务

API Key 不会写入项目目录。应用使用 macOS Keychain 保存 Key，本地状态数据保存在用户级 Application Support 目录。

常见本地数据位置：

```text
~/Library/Application Support/PinSight/
```

Keychain service：

```text
com.nelson.PinSight
```

## 隐私说明

PinSight 默认在本机保存截图历史、导出路径、会话记录和应用设置。API Key 通过 macOS Keychain 保存。

需要注意：

- 使用 OCR 时，文字识别由本机 Vision 框架完成。
- 使用 AI 问答或公式识别时，截图内容、OCR 文本和用户问题会发送到你配置的 AI 服务商。
- 上传到 GitHub 前，不要提交 `.env`、Key 文件、导出截图、会话状态、打包产物和本地日志。

本项目的 `.gitignore` 已经覆盖这些常见敏感文件和构建产物，但发布前仍建议运行：

```bash
git status --short
```

确认没有误提交私人文件。

## 项目结构

```text
.
├── Package.swift
├── Sources
│   ├── App
│   ├── Managers
│   ├── Models
│   ├── Services
│   ├── Support
│   └── Views
├── script
│   ├── build_and_run.sh
│   └── generate_app_icon.py
├── docs
├── figma_disigncode
├── app-icon.svg
└── README.md
```

主要模块说明：

- `Sources/App`：SwiftUI App 入口和 AppDelegate。
- `Sources/Managers`：截图窗口、贴图窗口、全局快捷键等 AppKit 管理逻辑。
- `Sources/Models`：截图、OCR、会话、设置、快捷键等数据结构。
- `Sources/Services`：持久化、OCR、AI 请求、Markdown 导出。
- `Sources/Support`：路径、日志、Keychain、图片和剪贴板工具。
- `Sources/Views`：主界面、设置页、截图 review、贴图和 AI 对话界面。
- `script/build_and_run.sh`：构建、打包、生成 `.app` 和启动。
- `script/generate_app_icon.py`：生成 macOS 原生风格应用图标。

## 构建产物

运行打包脚本后会生成：

```text
dist/PinSight.app
```

`dist/` 是本地构建产物，不建议提交到 GitHub。需要发布时应单独走签名、notarization 和 release 流程。

## 当前状态

这是一个开发中的原生 macOS 工具，核心截图、贴图、OCR、AI 问答、Markdown 导出和可编辑快捷键已经具备基础能力。

仍建议继续完善：

- 更稳定的文字选择体验。
- 更快、更准确的 OCR 分块策略。
- 更完整的标注工具。
- 更规范的发布签名和 notarization。
- 自动化测试和 UI 回归测试。
