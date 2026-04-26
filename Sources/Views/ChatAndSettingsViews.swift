import SwiftUI

@MainActor
struct CaptureChatPanelView: View {
    @Bindable var appModel: AppModel
    let captureID: UUID

    var body: some View {
        let _ = appModel.captureDraftRevision

        VStack(spacing: 0) {
            header

            Divider()

            ScrollView {
                messageList
            }

            Divider()

            composer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(Color.white.opacity(0.7), lineWidth: 1)
        )
        .overlay(alignment: .topLeading) {
            WindowDragLayer()
                .frame(height: 64)
                .padding(.trailing, 112)
        }
        .padding(10)
    }

    private var session: ChatSession? {
        appModel.linkedSession(for: captureID)
    }

    private var draftBinding: Binding<String> {
        Binding(
            get: { appModel.captureDraftMessage(for: captureID) },
            set: { appModel.updateCaptureDraftMessage($0, for: captureID) }
        )
    }

    private var header: some View {
        HStack {
            Label("AI 问答", systemImage: "bubble.left.and.bubble.right")
                .font(.headline)
            Spacer()
            if let session {
                Button {
                    appModel.exportChatSessionAsMarkdown(session.id)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .background(Color.white.opacity(0.001), in: RoundedRectangle(cornerRadius: 8))
                .help("导出对话 Markdown")
            }
            Button {
                appModel.closeChatPanel(for: captureID)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .background(Color.white.opacity(0.001), in: RoundedRectangle(cornerRadius: 8))
        }
        .padding(16)
    }

    private var messageList: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let session, !session.turns.isEmpty {
                ForEach(session.turns) { turn in
                    turnCard(turn)
                }
            } else {
                Text("在这里直接对当前截图提问。支持连续追问，会保留这张图的会话上下文。")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if appModel.isChatPending(for: captureID) {
                pendingCard
            }
        }
        .padding(16)
    }

    private var pendingCard: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text("AI 正在阅读截图并生成回答...")
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }

    private func turnCard(_ turn: ChatTurn) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(turn.role == .user ? "我" : "助手")
                .font(.caption.weight(.bold))
                .foregroundStyle(turn.role == .user ? Color.accentColor : Color.secondary)

            MarkdownText(turn.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .padding(12)
        .background(
            turn.role == .user ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 16)
        )
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("直接问这张截图，例如：这段内容在讲什么？", text: draftBinding, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3...8)

            HStack {
                if let capture = appModel.capture(for: captureID) {
                    Text(capture.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    appModel.sendCaptureDraftMessage(for: captureID)
                } label: {
                    if appModel.isChatPending(for: captureID) {
                        Label("等待中", systemImage: "hourglass")
                    } else {
                        Label("发送", systemImage: "arrow.up.circle.fill")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    appModel.captureDraftMessage(for: captureID).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                    appModel.isChatPending(for: captureID)
                )
            }
        }
        .padding(16)
        .background(.regularMaterial)
    }
}

struct ChatWorkspaceView: View {
    @Bindable var appModel: AppModel
    let session: ChatSession

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.title)
                        .font(.title3.weight(.semibold))
                    Text("\(session.turns.count) 条消息")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    appModel.exportChatSessionAsMarkdown(session.id)
                } label: {
                    Label("导出 Markdown", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            }
            .padding(16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(session.turns) { turn in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(turn.role == .user ? "我" : "助手")
                                    .font(.headline)
                                Spacer()
                                Text(DateFormatter.sidebarTimestamp.string(from: turn.createdAt))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            MarkdownText(turn.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                            if !turn.captureIDs.isEmpty {
                                Text("已附加截图：\(turn.captureIDs.count)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(14)
                        .background(turn.role == .user ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                    }

                    if appModel.isChatPending(sessionID: session.id) {
                        HStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.small)
                            Text("AI 正在生成回答...")
                                .foregroundStyle(.secondary)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                .padding(20)
            }

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                if let capture = appModel.selectedCapture {
                    Label("当前附加截图：\(capture.title)", systemImage: "paperclip")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .bottom, spacing: 12) {
                    TextField("继续追问这张截图，或引用 OCR 结果继续分析...", text: $appModel.draftMessage, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(3...8)

                    Button {
                        appModel.sendDraftMessage()
                    } label: {
                        if appModel.isChatPending(sessionID: session.id) {
                            Label("等待中", systemImage: "hourglass")
                        } else {
                            Label("发送", systemImage: "arrow.up.circle.fill")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        appModel.draftMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        appModel.isChatPending(sessionID: session.id)
                    )
                }
            }
            .padding(16)
            .background(.regularMaterial)
        }
    }
}

@MainActor
struct SettingsView: View {
    @Bindable var appModel: AppModel
    @State private var isRecordingCaptureHotKey = false

    var body: some View {
        Form {
            Section("导出") {
                HStack {
                    Text("Markdown 目录")
                    Spacer()
                    Text(appModel.settings.exportFolderPath)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Button("选择目录") {
                    appModel.chooseExportFolder()
                }
            }

            Section("AI 服务") {
                Picker("服务商", selection: providerSelection) {
                    ForEach(AIProviderID.allCases) { providerID in
                        Text(providerID.preset.title).tag(providerID)
                    }
                }

                Text(appModel.settings.provider.providerID.preset.note)
                    .font(.callout)
                    .foregroundStyle(.secondary)

                if appModel.settings.provider.providerID.preset.models.isEmpty {
                    TextField("模型名称", text: $appModel.settings.provider.model)
                        .textFieldStyle(.roundedBorder)
                } else {
                    Picker("模型", selection: $appModel.settings.provider.model) {
                        ForEach(appModel.settings.provider.providerID.preset.models, id: \.self) { model in
                            Text(model).tag(model)
                        }
                    }
                }

                SecureField("API Key（\(appModel.settings.provider.providerID.preset.apiKeyName)）", text: $appModel.apiKeyDraft)
                    .textFieldStyle(.roundedBorder)

                DisclosureGroup("高级：端点地址") {
                    TextField("Chat Completions URL", text: $appModel.settings.provider.baseURL)
                        .textFieldStyle(.roundedBorder)
                    Button("恢复当前服务商默认端点和模型") {
                        appModel.applySelectedProviderPreset()
                    }
                    .disabled(appModel.settings.provider.providerID == .custom)
                }

                HStack {
                    Button {
                        appModel.testAIConnection()
                    } label: {
                        if appModel.isTestingAIConnection {
                            Label("正在测试...", systemImage: "hourglass")
                        } else {
                            Label("测试连接", systemImage: "checkmark.seal")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(appModel.isTestingAIConnection || appModel.apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Text(appModel.aiConnectionTestMessage)
                        .font(.callout)
                        .foregroundStyle(appModel.aiConnectionTestMessage == "连接成功" ? Color.green : Color.secondary)
                        .lineLimit(2)
                }

                Toggle("关闭截图窗口时同步关闭 AI 问答窗口", isOn: $appModel.settings.closesChatPanelWithPinnedImage)
            }

            Section("快捷键") {
                HotKeyRecorderRow(
                    title: "全局截图",
                    shortcut: appModel.settings.captureHotKey,
                    isRecording: $isRecordingCaptureHotKey
                ) { shortcut in
                    appModel.updateCaptureHotKey(shortcut)
                }

                Text("点击“修改快捷键”后，直接按新的组合键。至少需要包含 Command、Option、Control 或 Shift。")
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("保存设置") {
                    appModel.saveSettings()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .formStyle(.grouped)
        .padding(20)
    }

    private var providerSelection: Binding<AIProviderID> {
        Binding(
            get: { appModel.settings.provider.providerID },
            set: { appModel.selectAIProvider($0) }
        )
    }
}

private struct HotKeyRecorderRow: View {
    let title: String
    let shortcut: CaptureHotKey
    @Binding var isRecording: Bool
    let onChange: (CaptureHotKey) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
            Spacer()
            Text(isRecording ? "请按新的组合键" : shortcut.displayName)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(isRecording ? Color.accentColor : Color.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.thinMaterial, in: Capsule())

            Button(isRecording ? "取消" : "修改快捷键") {
                isRecording.toggle()
            }
        }
        .background(
            HotKeyCaptureField(isRecording: $isRecording) { shortcut in
                onChange(shortcut)
            }
            .frame(width: 0, height: 0)
        )
    }
}

private struct HotKeyCaptureField: NSViewRepresentable {
    @Binding var isRecording: Bool
    let onCapture: (CaptureHotKey) -> Void

    func makeNSView(context: Context) -> HotKeyCaptureNSView {
        let view = HotKeyCaptureNSView()
        view.onCapture = onCapture
        return view
    }

    func updateNSView(_ nsView: HotKeyCaptureNSView, context: Context) {
        nsView.isRecording = isRecording
        nsView.onCapture = onCapture
        nsView.onRecordingChanged = { isRecording = $0 }

        if isRecording {
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }
}

private final class HotKeyCaptureNSView: NSView {
    var isRecording = false
    var onCapture: ((CaptureHotKey) -> Void)?
    var onRecordingChanged: ((Bool) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)
            return
        }

        if event.keyCode == 53 {
            isRecording = false
            onRecordingChanged?(false)
            return
        }

        guard let shortcut = CaptureHotKey(event: event) else {
            NSSound.beep()
            return
        }

        isRecording = false
        onRecordingChanged?(false)
        onCapture?(shortcut)
    }
}

private struct MarkdownText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        if let attributed = try? AttributedString(markdown: text) {
            Text(attributed)
        } else {
            Text(text)
        }
    }
}

private struct WindowDragLayer: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowDragNSView {
        WindowDragNSView()
    }

    func updateNSView(_ nsView: WindowDragNSView, context: Context) {}
}

private final class WindowDragNSView: NSView {
    override var isOpaque: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let event = NSApp.currentEvent else { return nil }
        switch event.type {
        case .leftMouseDown, .leftMouseDragged:
            return self
        default:
            return nil
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}
