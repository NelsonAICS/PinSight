import AppKit
import Observation
import SwiftUI

struct AppToast: Identifiable, Equatable {
    let id = UUID()
    var message: String
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var captures: [CaptureAsset]
    var sessions: [ChatSession]
    var settings: AppSettings
    var selectedSidebarItem: SidebarSelection?
    var statusMessage = "准备就绪"
    var isBusy = false
    var draftMessage = ""
    var apiKeyDraft: String
    var captureRevision = 0
    var captureDraftRevision = 0
    var toast: AppToast?
    var recognizingCaptureIDs: Set<UUID> = []
    var pendingCaptureChatIDs: Set<UUID> = []
    var pendingSessionChatIDs: Set<UUID> = []
    var isTestingAIConnection = false
    var aiConnectionTestMessage = "尚未测试连接"

    private let persistence = PersistenceService()
    private let ocrService = OCRService()
    private let aiService = AIService()
    private let markdownService = MarkdownExportService()

    @ObservationIgnored
    lazy var screenshotCoordinator = ScreenshotCoordinator { [weak self] image, screenRect in
        Task { @MainActor in
            self?.ingestCapturedImage(image, screenRect: screenRect)
        }
    } onCancel: { [weak self] in
        Task { @MainActor in
            self?.statusMessage = "已取消截图"
            self?.isBusy = false
        }
    }

    @ObservationIgnored
    lazy var reviewWindowManager = CaptureReviewWindowManager(appModel: self)

    @ObservationIgnored
    lazy var pinnedWindowManager = PinnedWindowManager(appModel: self)

    @ObservationIgnored
    lazy var chatPanelWindowManager = CaptureChatPanelWindowManager(appModel: self)

    @ObservationIgnored
    private var draftCaptures: [UUID: CaptureAsset] = [:]

    @ObservationIgnored
    private var captureDraftMessages: [UUID: String] = [:]

    private init() {
        let loaded = persistence.load()
        self.captures = loaded.captures
        self.sessions = loaded.sessions
        self.settings = loaded.settings
        self.apiKeyDraft = KeychainHelper.shared.load(service: AppPaths.appBundleID, account: loaded.settings.provider.apiKeyAccount)
        self.selectedSidebarItem = loaded.captures.first.map { .capture($0.id) } ?? loaded.sessions.first.map { .session($0.id) } ?? .settings
    }

    var selectedCapture: CaptureAsset? {
        guard case let .capture(id)? = selectedSidebarItem else { return nil }
        return captures.first(where: { $0.id == id })
    }

    var selectedSession: ChatSession? {
        guard case let .session(id)? = selectedSidebarItem else { return nil }
        return sessions.first(where: { $0.id == id })
    }

    func beginCapture() {
        statusMessage = "截图模式已开启"
        isBusy = true
        screenshotCoordinator.beginCapture()
    }

    func registerGlobalCaptureHotKey() {
        let didRegister = HotKeyManager.shared.registerGlobalCaptureHotKey(shortcut: settings.captureHotKey) { [weak self] in
            Task { @MainActor in
                self?.beginCapture()
            }
        }
        if !didRegister {
            statusMessage = "快捷键注册失败，请换一个组合键"
        }
    }

    func updateCaptureHotKey(_ shortcut: CaptureHotKey) {
        guard shortcut.isValid else {
            statusMessage = "快捷键至少需要包含 Command、Option、Control 或 Shift"
            showToast("快捷键无效")
            return
        }

        settings.captureHotKey = shortcut
        registerGlobalCaptureHotKey()
        save()
        statusMessage = "截图快捷键已更新为 \(shortcut.displayName)"
        showToast("截图快捷键已更新：\(shortcut.compactDisplayName)")
    }

    func ingestCapturedImage(_ image: NSImage, screenRect: CGRect) {
        do {
            let path = try persistence.saveTemporaryImage(image, name: "capture-draft")
            let cgSize = image.cgImageValue.map { CGSize(width: $0.width, height: $0.height) } ?? image.size
            let capture = CaptureAsset.make(imagePath: path, imageSize: cgSize, screenRect: screenRect)
            draftCaptures[capture.id] = capture
            reviewWindowManager.show(captureID: capture.id)
            statusMessage = "已完成截图"
            isBusy = false
        } catch {
            statusMessage = error.localizedDescription
            isBusy = false
        }
    }

    func image(for capture: CaptureAsset) -> NSImage? {
        persistence.image(at: capture.imagePath)
    }

    func cgImage(for capture: CaptureAsset) -> CGImage? {
        persistence.cgImage(at: capture.imagePath)
    }

    func capture(for captureID: UUID) -> CaptureAsset? {
        captures.first(where: { $0.id == captureID }) ?? draftCaptures[captureID]
    }

    func performOCRForSelection() {
        guard let capture = selectedCapture else { return }
        performOCR(for: capture.id)
    }

    func performOCR(for captureID: UUID) {
        guard !recognizingCaptureIDs.contains(captureID) else { return }

        if capture(for: captureID)?.ocrResult != nil {
            updateCapture(captureID) { $0.ocrResult = nil }
            statusMessage = "已关闭文字识别"
            showToast("已关闭文字识别")
            return
        }

        guard let capture = capture(for: captureID), let cgImage = cgImage(for: capture) else { return }

        recognizingCaptureIDs.insert(captureID)
        isBusy = true
        statusMessage = "正在识别文字..."
        Task {
            do {
                let result = try await ocrService.recognizeText(in: cgImage)
                await MainActor.run {
                    self.recognizingCaptureIDs.remove(captureID)
                    self.updateCapture(captureID) { $0.ocrResult = result }
                    self.statusMessage = "文字识别完成"
                    self.isBusy = false
                    self.showToast(result.blocks.isEmpty ? "未识别到文字" : "文字识别完成")
                }
            } catch {
                await MainActor.run {
                    self.recognizingCaptureIDs.remove(captureID)
                    self.statusMessage = "文字识别失败：\(error.localizedDescription)"
                    self.isBusy = false
                    self.showToast("文字识别失败")
                }
            }
        }
    }

    func isRecognizing(_ captureID: UUID) -> Bool {
        recognizingCaptureIDs.contains(captureID)
    }

    func extractFormulaForSelection() {
        guard let capture = selectedCapture else { return }
        extractFormula(for: capture.id)
    }

    func extractFormula(for captureID: UUID) {
        guard let capture = capture(for: captureID), let image = image(for: capture) else { return }
        let apiKey = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            statusMessage = "请先在设置中配置 AI API Key，再提取公式"
            return
        }

        isBusy = true
        statusMessage = "正在提取 LaTeX..."

        Task {
            do {
                let formulas = try await aiService.extractFormula(
                    image: image,
                    settings: settings,
                    apiKey: apiKey,
                    ocrText: capture.ocrResult?.plainText ?? ""
                )
                await MainActor.run {
                    self.updateCapture(capture.id) { $0.formulaResults = formulas }
                    self.statusMessage = formulas.isEmpty ? "未检测到公式" : "公式提取完成"
                    self.isBusy = false
                }
            } catch {
                await MainActor.run {
                    self.statusMessage = "公式提取失败：\(error.localizedDescription)"
                    self.isBusy = false
                }
            }
        }
    }

    func pinSelectedCapture() {
        guard let capture = selectedCapture else { return }
        pinCapture(capture.id)
    }

    func pinCapture(_ captureID: UUID) {
        AppLog.pinning.info("Pin requested for capture \(captureID.uuidString, privacy: .public)")
        DispatchQueue.main.async {
            AppLog.pinning.info("Deferred pinned window show for capture \(captureID.uuidString, privacy: .public)")
            self.pinnedWindowManager.show(captureID: captureID)
        }
        DispatchQueue.main.async {
            AppLog.pinning.info("Closing review window for capture \(captureID.uuidString, privacy: .public)")
            self.reviewWindowManager.close(captureID: captureID)
        }
        statusMessage = "已打开贴图窗口"
    }

    func closePinnedCapture(_ captureID: UUID) {
        AppLog.pinning.info("Closing pinned capture \(captureID.uuidString, privacy: .public)")
        DispatchQueue.main.async {
            self.closeLinkedChatPanelIfNeeded(captureID)
            self.pinnedWindowManager.close(captureID: captureID)
            // Keep draft assets alive because retired pinned windows are retained
            // to avoid AppKit/SwiftUI teardown crashes on macOS 14.5.
            self.statusMessage = "已关闭贴图"
        }
    }

    func showCaptureReview(_ captureID: UUID) {
        reviewWindowManager.show(captureID: captureID)
        statusMessage = "已打开截图操作面板"
    }

    func closeCaptureReview(_ captureID: UUID) {
        closeLinkedChatPanelIfNeeded(captureID)
        reviewWindowManager.close(captureID: captureID)
    }

    func exportSelectionAsMarkdown() {
        guard let capture = selectedCapture else { return }
        exportCaptureAsMarkdown(capture.id)
    }

    func exportCaptureAsMarkdown(_ captureID: UUID) {
        guard let capture = capture(for: captureID) else { return }
        guard confirmEmptyCaptureMarkdownExportIfNeeded(capture) else {
            statusMessage = "已取消 Markdown 导出"
            showToast("已取消导出")
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.init(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(capture.title).md"

        if !settings.exportFolderPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: settings.exportFolderPath, isDirectory: true)
        }

        guard panel.runModal() == .OK, let markdownURL = panel.url else {
            statusMessage = "已取消 Markdown 导出"
            showToast("已取消导出")
            return
        }

        do {
            let exportPath = try markdownService.export(capture: capture, imageSourcePath: capture.imagePath, to: markdownURL)
            settings.exportFolderPath = markdownURL.deletingLastPathComponent().path
            updateCapture(capture.id) { $0.lastExportPath = exportPath }
            statusMessage = "Markdown 导出完成"
            showToast("Markdown 导出完成")
        } catch {
            statusMessage = "导出失败：\(error.localizedDescription)"
            showToast("导出失败")
        }
    }

    func exportChatSessionAsMarkdown(_ sessionID: UUID) {
        guard let session = sessions.first(where: { $0.id == sessionID }) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.init(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(safeFileName(session.title)).md"

        if !settings.exportFolderPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: settings.exportFolderPath, isDirectory: true)
        }

        guard panel.runModal() == .OK, let markdownURL = panel.url else {
            statusMessage = "已取消对话导出"
            showToast("已取消导出")
            return
        }

        let captureIDs = Array(Set(session.turns.flatMap(\.captureIDs)))
        let linkedCaptures = captureIDs.compactMap { capture(for: $0) }

        do {
            _ = try markdownService.export(session: session, captures: linkedCaptures, to: markdownURL)
            settings.exportFolderPath = markdownURL.deletingLastPathComponent().path
            save()
            statusMessage = "对话 Markdown 导出完成"
            showToast("对话导出完成")
        } catch {
            statusMessage = "对话导出失败：\(error.localizedDescription)"
            showToast("对话导出失败")
        }
    }

    func createSessionFromSelection() {
        let title: String
        let captureIDs: [UUID]
        if let capture = selectedCapture {
            title = "会话 · \(capture.title)"
            captureIDs = [capture.id]
        } else {
            title = "新会话"
            captureIDs = []
        }
        let session = ChatSession(title: title, turns: [])
        sessions.insert(session, at: 0)
        selectedSidebarItem = .session(session.id)
        if !captureIDs.isEmpty {
            statusMessage = "已为当前截图创建会话"
        }
        save()
    }

    func sendDraftMessage() {
        guard let session = selectedSession else { return }
        let prompt = draftMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }

        draftMessage = ""
        appendTurn(ChatTurn(role: .user, text: prompt, captureIDs: selectedCapture.map { [$0.id] } ?? []), to: session.id)

        let apiKey = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            appendTurn(
                ChatTurn(
                    role: .assistant,
                    text: "AI API 还没有配置。你可以先继续使用截图、OCR、贴图和 Markdown 导出；等在设置页填入兼容 OpenAI 的 `baseURL`、`model` 和 `API Key` 后，就可以对截图继续提问。",
                    captureIDs: []
                ),
                to: session.id
            )
            return
        }

        guard let refreshedSession = sessions.first(where: { $0.id == session.id }) else { return }
        let capture = selectedCapture
        let image = capture.flatMap { self.image(for: $0) }
        let ocrText = capture?.ocrResult?.plainText

        isBusy = true
        pendingSessionChatIDs.insert(session.id)
        statusMessage = "正在等待 AI 回复..."

        Task {
            do {
                let reply = try await aiService.chat(
                    session: refreshedSession,
                    prompt: prompt,
                    capture: capture,
                    settings: settings,
                    apiKey: apiKey,
                    image: image,
                    ocrText: ocrText
                )
                await MainActor.run {
                    self.appendTurn(ChatTurn(role: .assistant, text: reply.text, captureIDs: capture.map { [$0.id] } ?? []), to: session.id)
                    self.pendingSessionChatIDs.remove(session.id)
                    self.isBusy = false
                    self.statusMessage = "AI 回复完成"
                }
            } catch {
                await MainActor.run {
                    self.appendTurn(ChatTurn(role: .assistant, text: "AI 调用失败：\(error.localizedDescription)", captureIDs: []), to: session.id)
                    self.pendingSessionChatIDs.remove(session.id)
                    self.isBusy = false
                    self.statusMessage = "AI 请求失败"
                }
            }
        }
    }

    func copySelectedBlocks(_ blocks: [OCRTextBlock]) {
        let text = OCRTextAssembler.text(from: blocks)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            showToast("没有可复制的文字")
            return
        }
        Clipboard.copy(text)
        statusMessage = "已复制 \(blocks.count) 个文字块"
        showToast("已复制文字")
    }

    func copyImage(captureID: UUID) {
        guard let capture = capture(for: captureID), let image = image(for: capture) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        statusMessage = "已复制截图"
        showToast("已复制截图")
    }

    func copyRecognizedText(captureID: UUID) {
        guard let capture = capture(for: captureID) else { return }
        let text = capture.ocrResult?.plainText.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else {
            statusMessage = "当前截图还没有可复制的识别文本"
            showToast("没有可复制的识别文本")
            return
        }
        Clipboard.copy(text)
        statusMessage = "已复制识别文本"
        showToast("已复制识别文本")
    }

    func showToast(_ message: String, duration: TimeInterval = 1.6) {
        let toast = AppToast(message: message)
        self.toast = toast
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            if self.toast == toast {
                self.toast = nil
            }
        }
    }

    func saveImageAs(captureID: UUID) {
        guard let capture = capture(for: captureID) else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "\(capture.title).png"

        if panel.runModal() == .OK, let destination = panel.url {
            do {
                try persistence.copyImage(at: capture.imagePath, to: destination)
                statusMessage = "图片已保存到本地"
            } catch {
                statusMessage = "保存图片失败：\(error.localizedDescription)"
            }
        }
    }

    func revealCaptureInMainWindow(_ captureID: UUID) {
        selectedSidebarItem = .capture(captureID)
        showMainWindow()
    }

    func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        let mainWindow = NSApp.windows.first(where: { $0.level == .normal })
        mainWindow?.makeKeyAndOrderFront(nil)
    }

    func linkedSession(for captureID: UUID) -> ChatSession? {
        guard let capture = capture(for: captureID), let sessionID = capture.linkedSessionID else { return nil }
        return sessions.first(where: { $0.id == sessionID })
    }

    func ensureLinkedSession(for captureID: UUID) -> ChatSession? {
        guard let capture = capture(for: captureID) else { return nil }

        if let existing = linkedSession(for: captureID) {
            return existing
        }

        let session = ChatSession(title: "会话 · \(capture.title)", turns: [])
        sessions.insert(session, at: 0)
        updateCapture(captureID) { $0.linkedSessionID = session.id }
        save()
        return session
    }

    func captureDraftMessage(for captureID: UUID) -> String {
        captureDraftMessages[captureID] ?? ""
    }

    func updateCaptureDraftMessage(_ text: String, for captureID: UUID) {
        captureDraftMessages[captureID] = text
        captureDraftRevision += 1
    }

    func openChatPanel(for captureID: UUID) {
        guard ensureLinkedSession(for: captureID) != nil else { return }
        chatPanelWindowManager.show(captureID: captureID)
    }

    func closeChatPanel(for captureID: UUID) {
        chatPanelWindowManager.close(captureID: captureID)
    }

    func sendCaptureDraftMessage(for captureID: UUID) {
        let prompt = captureDraftMessage(for: captureID).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        sendCaptureMessage(prompt, for: captureID)
    }

    func sendCaptureMessage(_ prompt: String, for captureID: UUID) {
        guard let session = ensureLinkedSession(for: captureID), let capture = capture(for: captureID) else { return }

        captureDraftMessages[captureID] = ""
        captureDraftRevision += 1
        appendTurn(ChatTurn(role: .user, text: prompt, captureIDs: [captureID]), to: session.id)

        let apiKey = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            appendTurn(
                ChatTurn(
                    role: .assistant,
                    text: "AI API 还没有配置。先在设置页填入兼容 OpenAI 的 `baseURL`、`model` 和 `API Key`，就可以直接对这张截图继续提问。",
                    captureIDs: [captureID]
                ),
                to: session.id
            )
            statusMessage = "请先配置 AI API"
            return
        }

        let image = self.image(for: capture)
        let ocrText = capture.ocrResult?.plainText

        isBusy = true
        pendingCaptureChatIDs.insert(captureID)
        pendingSessionChatIDs.insert(session.id)
        statusMessage = "正在等待 AI 回复..."

        Task {
            do {
                let reply = try await aiService.chat(
                    session: session,
                    prompt: prompt,
                    capture: capture,
                    settings: settings,
                    apiKey: apiKey,
                    image: image,
                    ocrText: ocrText
                )
                await MainActor.run {
                    self.appendTurn(ChatTurn(role: .assistant, text: reply.text, captureIDs: [captureID]), to: session.id)
                    self.pendingCaptureChatIDs.remove(captureID)
                    self.pendingSessionChatIDs.remove(session.id)
                    self.isBusy = false
                    self.statusMessage = "AI 回复完成"
                }
            } catch {
                await MainActor.run {
                    self.appendTurn(ChatTurn(role: .assistant, text: "AI 调用失败：\(error.localizedDescription)", captureIDs: [captureID]), to: session.id)
                    self.pendingCaptureChatIDs.remove(captureID)
                    self.pendingSessionChatIDs.remove(session.id)
                    self.isBusy = false
                    self.statusMessage = "AI 请求失败"
                }
            }
        }
    }

    func isChatPending(for captureID: UUID) -> Bool {
        pendingCaptureChatIDs.contains(captureID)
    }

    func isChatPending(sessionID: UUID) -> Bool {
        pendingSessionChatIDs.contains(sessionID)
    }

    func addRectangleAnnotation(captureID: UUID, rect: NormalizedRect) {
        updateCapture(captureID) { capture in
            capture.annotations.append(Annotation(kind: .rectangle, rect: rect))
        }
    }

    func chooseExportFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false

        if panel.runModal() == .OK, let url = panel.url {
            settings.exportFolderPath = url.path
            save()
        }
    }

    func createSession(for captureID: UUID, revealMainWindow: Bool = true) {
        guard let capture = capture(for: captureID) else { return }
        let session = ChatSession(title: "会话 · \(capture.title)", turns: [])
        sessions.insert(session, at: 0)
        selectedSidebarItem = .session(session.id)
        statusMessage = "已为当前截图创建会话"
        save()

        if revealMainWindow {
            showMainWindow()
        }
    }

    func confirmCapture(captureID: UUID) {
        guard let draft = draftCaptures[captureID] else {
            copyImage(captureID: captureID)
            return
        }

        do {
            let finalPath = try persistence.persistImage(at: draft.imagePath, name: "capture-\(UUID().uuidString)")
            var persisted = draft
            persisted.imagePath = finalPath
            captures.insert(persisted, at: 0)
            draftCaptures.removeValue(forKey: captureID)
            persistence.deleteImage(at: draft.imagePath)
            selectedSidebarItem = .capture(captureID)
            save()
            copyImage(captureID: captureID)
            closeLinkedChatPanelIfNeeded(captureID)
            reviewWindowManager.close(captureID: captureID)
            statusMessage = "已复制到剪切板，并加入历史记录"
        } catch {
            statusMessage = "保存到历史失败：\(error.localizedDescription)"
        }
    }

    func discardCapture(captureID: UUID) {
        closeLinkedChatPanelIfNeeded(captureID)
        reviewWindowManager.close(captureID: captureID)
        if let draft = draftCaptures.removeValue(forKey: captureID) {
            persistence.deleteImage(at: draft.imagePath)
        }
        statusMessage = "已关闭截图草稿"
    }

    func saveSettings() {
        KeychainHelper.shared.save(
            key: apiKeyDraft,
            service: AppPaths.appBundleID,
            account: settings.provider.apiKeyAccount
        )
        registerGlobalCaptureHotKey()
        save()
        statusMessage = "设置已保存"
    }

    func selectAIProvider(_ providerID: AIProviderID) {
        KeychainHelper.shared.save(
            key: apiKeyDraft,
            service: AppPaths.appBundleID,
            account: settings.provider.apiKeyAccount
        )

        let preset = providerID.preset
        settings.provider.providerID = providerID
        settings.provider.apiKeyAccount = providerID.rawValue

        if providerID != .custom {
            settings.provider.baseURL = preset.chatCompletionsURL
            if !preset.models.contains(settings.provider.model) {
                settings.provider.model = preset.defaultModel
            }
        }

        apiKeyDraft = KeychainHelper.shared.load(service: AppPaths.appBundleID, account: settings.provider.apiKeyAccount)
        aiConnectionTestMessage = "尚未测试连接"
    }

    func applySelectedProviderPreset() {
        let preset = settings.provider.providerID.preset
        guard settings.provider.providerID != .custom else { return }
        settings.provider.baseURL = preset.chatCompletionsURL
        if !preset.models.contains(settings.provider.model) {
            settings.provider.model = preset.defaultModel
        }
    }

    func testAIConnection() {
        let apiKey = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            aiConnectionTestMessage = "请先填写 API Key"
            showToast("请先填写 API Key")
            return
        }

        isTestingAIConnection = true
        aiConnectionTestMessage = "正在测试连接..."
        statusMessage = "正在测试 AI 连接..."

        Task {
            do {
                try await aiService.testConnection(settings: settings, apiKey: apiKey)
                await MainActor.run {
                    self.isTestingAIConnection = false
                    self.aiConnectionTestMessage = "连接成功"
                    self.statusMessage = "AI 连接成功"
                    self.showToast("AI 连接成功")
                }
            } catch {
                await MainActor.run {
                    self.isTestingAIConnection = false
                    self.aiConnectionTestMessage = "连接失败：\(error.localizedDescription)"
                    self.statusMessage = "AI 连接失败"
                    self.showToast("AI 连接失败")
                }
            }
        }
    }

    private func appendTurn(_ turn: ChatTurn, to sessionID: UUID) {
        guard let index = sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        sessions[index].turns.append(turn)
        sessions[index].updatedAt = Date()
        save()
    }

    private func safeFileName(_ text: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        let cleaned = text.components(separatedBy: invalid).joined(separator: "-")
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "AI 对话" : cleaned
    }

    private func closeLinkedChatPanelIfNeeded(_ captureID: UUID) {
        guard settings.closesChatPanelWithPinnedImage else { return }
        chatPanelWindowManager.close(captureID: captureID)
    }

    private func confirmEmptyCaptureMarkdownExportIfNeeded(_ capture: CaptureAsset) -> Bool {
        let hasOCRText = !(capture.ocrResult?.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let hasFormula = !capture.formulaResults.isEmpty
        let hasAnnotations = !capture.annotations.isEmpty

        guard !hasOCRText, !hasFormula, !hasAnnotations else {
            return true
        }

        let alert = NSAlert()
        alert.messageText = "这张截图还没有识别内容"
        alert.informativeText = "当前还没有 OCR 文本、LaTeX 公式或标注。导出的 Markdown 只会包含截图图片信息。是否继续导出？"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "继续导出")
        alert.addButton(withTitle: "先不导出")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func updateCapture(_ captureID: UUID, mutate: (inout CaptureAsset) -> Void) {
        if let index = captures.firstIndex(where: { $0.id == captureID }) {
            mutate(&captures[index])
            captureRevision += 1
            save()
            return
        }

        guard var draft = draftCaptures[captureID] else { return }
        mutate(&draft)
        draftCaptures[captureID] = draft
        captureRevision += 1
    }

    private func save() {
        persistence.save(captures: captures, sessions: sessions, settings: settings)
    }
}
