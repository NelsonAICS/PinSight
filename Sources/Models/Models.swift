import AppKit
import Carbon.HIToolbox
import Foundation

struct NormalizedRect: Codable, Hashable {
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat
    var height: CGFloat

    var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

struct ScreenRect: Codable, Hashable {
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat
    var height: CGFloat

    var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

struct OCRTextBlock: Identifiable, Codable, Hashable {
    var id = UUID()
    var text: String
    var boundingRect: NormalizedRect
    var confidence: Double

    var minX: CGFloat { boundingRect.x }
    var minY: CGFloat { boundingRect.y }
    var maxX: CGFloat { boundingRect.x + boundingRect.width }
    var centerY: CGFloat { boundingRect.y + boundingRect.height / 2 }
    var width: CGFloat { boundingRect.width }
    var height: CGFloat { boundingRect.height }
}

struct OCRResult: Codable, Hashable {
    var blocks: [OCRTextBlock]
    var selectableBlocks: [OCRTextBlock]?
    var confidence: Double
    var engine: String

    var plainText: String {
        OCRTextAssembler.text(from: blocks)
    }

    var interactiveBlocks: [OCRTextBlock] {
        selectableBlocks ?? blocks
    }
}

enum OCRTextAssembler {
    static func text(from blocks: [OCRTextBlock]) -> String {
        let meaningfulBlocks = blocks.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !meaningfulBlocks.isEmpty else { return "" }

        let sorted = meaningfulBlocks.sorted { lhs, rhs in
            if abs(lhs.centerY - rhs.centerY) > max(lineThreshold(for: meaningfulBlocks), 0.006) {
                return lhs.centerY < rhs.centerY
            }
            return lhs.minX < rhs.minX
        }

        var lines: [[OCRTextBlock]] = []
        for block in sorted {
            if let lastIndex = lines.indices.last {
                let anchor = lines[lastIndex].first!
                if abs(block.centerY - anchor.centerY) <= lineThreshold(for: meaningfulBlocks) {
                    lines[lastIndex].append(block)
                } else {
                    lines.append([block])
                }
            } else {
                lines.append([block])
            }
        }

        return lines
            .map { assembleLine($0.sorted { $0.minX < $1.minX }) }
            .joined(separator: "\n")
    }

    private static func lineThreshold(for blocks: [OCRTextBlock]) -> CGFloat {
        let averageHeight = blocks.map(\.height).reduce(0, +) / CGFloat(max(blocks.count, 1))
        return max(averageHeight * 0.7, 0.01)
    }

    private static func assembleLine(_ line: [OCRTextBlock]) -> String {
        guard let first = line.first else { return "" }
        let averageWidth = line.map(\.width).reduce(0, +) / CGFloat(max(line.count, 1))
        var result = first.text
        var previous = first

        for block in line.dropFirst() {
            let gap = block.minX - previous.maxX
            if gap > max(averageWidth * 0.6, 0.012) {
                result.append(" ")
            }
            result.append(block.text)
            previous = block
        }

        return result
    }
}

struct FormulaResult: Identifiable, Codable, Hashable {
    var id = UUID()
    var latex: String
    var confidence: Double
}

enum AnnotationKind: String, Codable, CaseIterable, Hashable {
    case rectangle
}

struct Annotation: Identifiable, Codable, Hashable {
    var id = UUID()
    var kind: AnnotationKind
    var rect: NormalizedRect
}

struct CaptureAsset: Identifiable, Codable, Hashable {
    var id = UUID()
    var createdAt = Date()
    var title: String
    var imagePath: String
    var screenRect: ScreenRect?
    var linkedSessionID: UUID?
    var pixelWidth: Int
    var pixelHeight: Int
    var ocrResult: OCRResult?
    var formulaResults: [FormulaResult]
    var annotations: [Annotation]
    var lastExportPath: String?

    var imageSize: CGSize {
        CGSize(width: pixelWidth, height: pixelHeight)
    }
}

enum ChatRole: String, Codable, Hashable {
    case system
    case user
    case assistant
}

struct ChatTurn: Identifiable, Codable, Hashable {
    var id = UUID()
    var createdAt = Date()
    var role: ChatRole
    var text: String
    var captureIDs: [UUID]
}

struct ChatSession: Identifiable, Codable, Hashable {
    var id = UUID()
    var createdAt = Date()
    var updatedAt = Date()
    var title: String
    var turns: [ChatTurn]
}

enum AIProviderID: String, Codable, CaseIterable, Identifiable, Hashable {
    case openAI
    case gemini
    case doubao
    case qwen
    case custom

    var id: String { rawValue }

    var preset: AIProviderPreset {
        switch self {
        case .openAI:
            return AIProviderPreset(
                id: self,
                title: "OpenAI",
                note: "官方 OpenAI API，适合英文、代码和通用视觉问答。",
                apiKeyName: "OPENAI_API_KEY",
                chatCompletionsURL: "https://api.openai.com/v1/chat/completions",
                models: ["gpt-5.4-mini", "gpt-5.4", "gpt-5.5", "gpt-5.2-chat-latest", "gpt-4o"],
                defaultModel: "gpt-5.4-mini"
            )
        case .gemini:
            return AIProviderPreset(
                id: self,
                title: "Google Gemini",
                note: "Google AI Studio API Key，使用 Gemini 的 OpenAI 兼容接口。",
                apiKeyName: "GEMINI_API_KEY",
                chatCompletionsURL: "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions",
                models: ["gemini-3-flash-preview", "gemini-3.1-pro-preview", "gemini-3.1-flash-lite-preview", "gemini-2.5-flash", "gemini-2.5-pro"],
                defaultModel: "gemini-3-flash-preview"
            )
        case .doubao:
            return AIProviderPreset(
                id: self,
                title: "豆包 / 火山方舟",
                note: "火山方舟 ARK API Key，默认走华北 2 北京地域。",
                apiKeyName: "ARK_API_KEY",
                chatCompletionsURL: "https://ark.cn-beijing.volces.com/api/v3/chat/completions",
                models: ["doubao-seed-1-6-251015", "doubao-seed-1-6-250615", "doubao-1-5-vision-pro-32k-250115", "doubao-1-5-pro-32k-250115"],
                defaultModel: "doubao-seed-1-6-251015"
            )
        case .qwen:
            return AIProviderPreset(
                id: self,
                title: "通义千问 / 阿里云百炼",
                note: "DashScope API Key，默认走北京地域 OpenAI 兼容接口。",
                apiKeyName: "DASHSCOPE_API_KEY",
                chatCompletionsURL: "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions",
                models: ["qwen3-vl-plus", "qwen3-vl-flash", "qwen-vl-max-latest", "qwen-vl-plus-latest", "qwen3.6-plus", "qwen-plus-latest"],
                defaultModel: "qwen3-vl-plus"
            )
        case .custom:
            return AIProviderPreset(
                id: self,
                title: "自定义 OpenAI 兼容",
                note: "适合本地模型、代理网关或其他兼容服务。",
                apiKeyName: "API_KEY",
                chatCompletionsURL: "https://api.openai.com/v1/chat/completions",
                models: [],
                defaultModel: ""
            )
        }
    }
}

struct AIProviderPreset: Hashable {
    var id: AIProviderID
    var title: String
    var note: String
    var apiKeyName: String
    var chatCompletionsURL: String
    var models: [String]
    var defaultModel: String
}

struct ProviderConfiguration: Codable, Hashable {
    var providerID: AIProviderID = .openAI
    var baseURL: String = AIProviderID.openAI.preset.chatCompletionsURL
    var model: String = AIProviderID.openAI.preset.defaultModel
    var apiKeyAccount: String = "default"

    enum CodingKeys: String, CodingKey {
        case providerID
        case baseURL
        case model
        case apiKeyAccount
    }

    init(
        providerID: AIProviderID = .openAI,
        baseURL: String = AIProviderID.openAI.preset.chatCompletionsURL,
        model: String = AIProviderID.openAI.preset.defaultModel,
        apiKeyAccount: String = "default"
    ) {
        self.providerID = providerID
        self.baseURL = baseURL
        self.model = model
        self.apiKeyAccount = apiKeyAccount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        providerID = try container.decodeIfPresent(AIProviderID.self, forKey: .providerID) ?? .openAI
        baseURL = try container.decodeIfPresent(String.self, forKey: .baseURL) ?? providerID.preset.chatCompletionsURL
        model = try container.decodeIfPresent(String.self, forKey: .model) ?? providerID.preset.defaultModel
        apiKeyAccount = try container.decodeIfPresent(String.self, forKey: .apiKeyAccount) ?? "default"
    }
}

struct CaptureHotKey: Codable, Hashable {
    var keyCode: UInt32
    var modifierFlags: UInt
    var keyLabel: String

    static let defaultCapture = CaptureHotKey(
        keyCode: UInt32(kVK_ANSI_2),
        modifierFlags: NSEvent.ModifierFlags([.command, .shift]).rawValue,
        keyLabel: "2"
    )

    init(keyCode: UInt32, modifierFlags: UInt, keyLabel: String) {
        self.keyCode = keyCode
        self.modifierFlags = modifierFlags
        self.keyLabel = keyLabel
    }

    init?(event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let label = Self.keyLabel(for: event)
        guard !modifiers.isEmpty, !label.isEmpty else { return nil }
        self.keyCode = UInt32(event.keyCode)
        self.modifierFlags = modifiers.rawValue
        self.keyLabel = label
    }

    var eventModifierFlags: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifierFlags)
            .intersection([.command, .option, .control, .shift])
    }

    var carbonModifierFlags: UInt32 {
        var flags: UInt32 = 0
        let modifiers = eventModifierFlags
        if modifiers.contains(.command) { flags |= UInt32(cmdKey) }
        if modifiers.contains(.option) { flags |= UInt32(optionKey) }
        if modifiers.contains(.control) { flags |= UInt32(controlKey) }
        if modifiers.contains(.shift) { flags |= UInt32(shiftKey) }
        return flags
    }

    var isValid: Bool {
        !eventModifierFlags.isEmpty && !keyLabel.isEmpty
    }

    var displayName: String {
        (modifierNames + [keyLabel]).joined(separator: "-")
    }

    var compactDisplayName: String {
        modifierSymbols.joined() + keyLabel
    }

    private var modifierNames: [String] {
        var names: [String] = []
        let modifiers = eventModifierFlags
        if modifiers.contains(.control) { names.append("Control") }
        if modifiers.contains(.option) { names.append("Option") }
        if modifiers.contains(.shift) { names.append("Shift") }
        if modifiers.contains(.command) { names.append("Command") }
        return names
    }

    private var modifierSymbols: [String] {
        var symbols: [String] = []
        let modifiers = eventModifierFlags
        if modifiers.contains(.control) { symbols.append("⌃") }
        if modifiers.contains(.option) { symbols.append("⌥") }
        if modifiers.contains(.shift) { symbols.append("⇧") }
        if modifiers.contains(.command) { symbols.append("⌘") }
        return symbols
    }

    private static func keyLabel(for event: NSEvent) -> String {
        if let special = specialKeyLabels[UInt32(event.keyCode)] {
            return special
        }

        let characters = event.charactersIgnoringModifiers ?? ""
        let trimmed = characters.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed.uppercased()
        }

        return ""
    }

    private static let specialKeyLabels: [UInt32: String] = [
        UInt32(kVK_Space): "Space",
        UInt32(kVK_Return): "Return",
        UInt32(kVK_Tab): "Tab",
        UInt32(kVK_Delete): "Delete",
        UInt32(kVK_ForwardDelete): "Forward Delete",
        UInt32(kVK_Home): "Home",
        UInt32(kVK_End): "End",
        UInt32(kVK_PageUp): "Page Up",
        UInt32(kVK_PageDown): "Page Down",
        UInt32(kVK_LeftArrow): "←",
        UInt32(kVK_RightArrow): "→",
        UInt32(kVK_UpArrow): "↑",
        UInt32(kVK_DownArrow): "↓",
        UInt32(kVK_Escape): "Esc",
        UInt32(kVK_F1): "F1",
        UInt32(kVK_F2): "F2",
        UInt32(kVK_F3): "F3",
        UInt32(kVK_F4): "F4",
        UInt32(kVK_F5): "F5",
        UInt32(kVK_F6): "F6",
        UInt32(kVK_F7): "F7",
        UInt32(kVK_F8): "F8",
        UInt32(kVK_F9): "F9",
        UInt32(kVK_F10): "F10",
        UInt32(kVK_F11): "F11",
        UInt32(kVK_F12): "F12",
    ]
}

struct AppSettings: Codable, Hashable {
    var exportFolderPath: String
    var provider: ProviderConfiguration = ProviderConfiguration()
    var closesChatPanelWithPinnedImage = true
    var captureHotKey: CaptureHotKey = .defaultCapture

    enum CodingKeys: String, CodingKey {
        case exportFolderPath
        case provider
        case closesChatPanelWithPinnedImage
        case captureHotKey
    }

    init(
        exportFolderPath: String,
        provider: ProviderConfiguration = ProviderConfiguration(),
        closesChatPanelWithPinnedImage: Bool = true,
        captureHotKey: CaptureHotKey = .defaultCapture
    ) {
        self.exportFolderPath = exportFolderPath
        self.provider = provider
        self.closesChatPanelWithPinnedImage = closesChatPanelWithPinnedImage
        self.captureHotKey = captureHotKey
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        exportFolderPath = try container.decode(String.self, forKey: .exportFolderPath)
        provider = try container.decodeIfPresent(ProviderConfiguration.self, forKey: .provider) ?? ProviderConfiguration()
        closesChatPanelWithPinnedImage = try container.decodeIfPresent(Bool.self, forKey: .closesChatPanelWithPinnedImage) ?? true
        captureHotKey = try container.decodeIfPresent(CaptureHotKey.self, forKey: .captureHotKey) ?? .defaultCapture
    }
}

struct StoredAppState: Codable {
    var captures: [CaptureAsset]
    var sessions: [ChatSession]
    var settings: AppSettings
}

enum SidebarSelection: Hashable {
    case capture(UUID)
    case session(UUID)
    case settings
}

extension CaptureAsset {
    static func make(imagePath: String, imageSize: CGSize, screenRect: CGRect? = nil) -> CaptureAsset {
        CaptureAsset(
            title: "截图 \(DateFormatter.captureTitle.string(from: Date()))",
            imagePath: imagePath,
            screenRect: screenRect.map { ScreenRect(x: $0.minX, y: $0.minY, width: $0.width, height: $0.height) },
            linkedSessionID: nil,
            pixelWidth: Int(imageSize.width),
            pixelHeight: Int(imageSize.height),
            ocrResult: nil,
            formulaResults: [],
            annotations: [],
            lastExportPath: nil
        )
    }
}
