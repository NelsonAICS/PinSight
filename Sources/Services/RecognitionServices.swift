import AppKit
import Foundation
import NaturalLanguage
import Vision

final class OCRService {
    func recognizeText(in cgImage: CGImage) async throws -> OCRResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let blocks: [OCRTextBlock] = observations.compactMap { observation in
                    guard let candidate = observation.topCandidates(1).first else { return nil }
                    let rect = observation.boundingBox
                    return OCRTextBlock(
                        text: candidate.string,
                        boundingRect: NormalizedRect(
                            x: rect.minX,
                            y: 1 - rect.maxY,
                            width: rect.width,
                            height: rect.height
                        ),
                        confidence: Double(candidate.confidence)
                    )
                }
                .sorted { lhs, rhs in
                    if abs(lhs.boundingRect.y - rhs.boundingRect.y) > 0.02 {
                        return lhs.boundingRect.y < rhs.boundingRect.y
                    }
                    return lhs.boundingRect.x < rhs.boundingRect.x
                }

                let selectableBlocks = observations
                    .flatMap { observation -> [OCRTextBlock] in
                        guard let candidate = observation.topCandidates(1).first else { return [] }
                        let tokens = self.characterRanges(in: candidate.string)
                        let blocks = tokens.compactMap { token -> OCRTextBlock? in
                            guard let box = try? candidate.boundingBox(for: token.range) else { return nil }
                            let rect = box.boundingBox
                            return OCRTextBlock(
                                text: token.text,
                                boundingRect: NormalizedRect(
                                    x: rect.minX,
                                    y: 1 - rect.maxY,
                                    width: rect.width,
                                    height: rect.height
                                ),
                                confidence: Double(candidate.confidence)
                            )
                        }
                        return blocks.isEmpty ? [] : blocks
                    }
                    .sorted { lhs, rhs in
                        if abs(lhs.boundingRect.y - rhs.boundingRect.y) > 0.02 {
                            return lhs.boundingRect.y < rhs.boundingRect.y
                        }
                        return lhs.boundingRect.x < rhs.boundingRect.x
                    }

                let confidence = blocks.map(\.confidence).reduce(0, +) / Double(max(blocks.count, 1))
                continuation.resume(
                    returning: OCRResult(
                        blocks: blocks,
                        selectableBlocks: selectableBlocks.isEmpty ? nil : selectableBlocks,
                        confidence: confidence,
                        engine: "Vision"
                    )
                )
            }

                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.minimumTextHeight = 0.015
                request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
                if #available(macOS 13.0, *) {
                    request.automaticallyDetectsLanguage = true
                }

                let handler = VNImageRequestHandler(cgImage: cgImage)
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func characterRanges(in text: String) -> [(text: String, range: Range<String.Index>)] {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text

        var wordRanges: [Range<String.Index>] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            wordRanges.append(range)
            return true
        }

        var result: [(text: String, range: Range<String.Index>)] = []
        var cursor = text.startIndex
        for range in wordRanges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            appendNonWhitespaceRanges(in: cursor..<range.lowerBound, text: text, to: &result)
            let token = String(text[range])
            if !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                result.append((token, range))
            }
            cursor = range.upperBound
        }
        appendNonWhitespaceRanges(in: cursor..<text.endIndex, text: text, to: &result)

        return result.isEmpty ? nonWhitespaceRanges(in: text) : result
    }

    private func appendNonWhitespaceRanges(
        in range: Range<String.Index>,
        text: String,
        to result: inout [(text: String, range: Range<String.Index>)]
    ) {
        guard range.lowerBound < range.upperBound else { return }
        var tokenStart: String.Index?
        var index = range.lowerBound

        while index < range.upperBound {
            let next = text.index(after: index)
            let isWhitespace = text[index..<next].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if isWhitespace {
                if let start = tokenStart {
                    result.append((String(text[start..<index]), start..<index))
                    tokenStart = nil
                }
            } else if tokenStart == nil {
                tokenStart = index
            }
            index = next
        }

        if let start = tokenStart {
            result.append((String(text[start..<range.upperBound]), start..<range.upperBound))
        }
    }

    private func nonWhitespaceRanges(in text: String) -> [(text: String, range: Range<String.Index>)] {
        var result: [(text: String, range: Range<String.Index>)] = []
        var tokenStart: String.Index?
        var index = text.startIndex

        while index < text.endIndex {
            let next = text.index(after: index)
            let isWhitespace = text[index..<next].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if isWhitespace {
                if let start = tokenStart {
                    result.append((String(text[start..<index]), start..<index))
                    tokenStart = nil
                }
            } else if tokenStart == nil {
                tokenStart = index
            }
            index = next
        }

        if let start = tokenStart {
            result.append((String(text[start..<text.endIndex]), start..<text.endIndex))
        }

        return result
    }
}

struct AIChatResponse {
    var text: String
}

final class AIService {
    func testConnection(settings: AppSettings, apiKey: String) async throws {
        let response = try await chat(
            session: ChatSession(title: "连接测试", turns: []),
            prompt: "请只回复 OK，用来测试 API 连接是否正常。",
            capture: nil,
            settings: settings,
            apiKey: apiKey,
            image: nil,
            ocrText: nil
        )

        guard !response.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NSError(domain: AppPaths.appBundleID, code: 4, userInfo: [NSLocalizedDescriptionKey: "模型没有返回内容"])
        }
    }

    func chat(
        session: ChatSession,
        prompt: String,
        capture: CaptureAsset?,
        settings: AppSettings,
        apiKey: String,
        image: NSImage?,
        ocrText: String?
    ) async throws -> AIChatResponse {
        let baseURL = URL(string: settings.provider.baseURL) ?? URL(string: "https://api.openai.com/v1/chat/completions")!
        var request = URLRequest(url: baseURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        var messages: [[String: Any]] = [
            [
                "role": "system",
                "content": "You are a precise multimodal assistant inside a macOS screenshot tool. Prefer concise, practical answers. When OCR text is provided, use it. When formulas are present, preserve LaTeX formatting."
            ]
        ]

        for turn in session.turns.suffix(10) {
            messages.append([
                "role": turn.role.rawValue,
                "content": turn.text
            ])
        }

        var content: [[String: Any]] = [
            [
                "type": "text",
                "text": prompt
            ]
        ]

        if let capture {
            content.append([
                "type": "text",
                "text": "Capture title: \(capture.title)"
            ])
        }

        if let ocrText, !ocrText.isEmpty {
            content.append([
                "type": "text",
                "text": "OCR context:\n\(ocrText)"
            ])
        }

        if let image, let pngData = image.pngData {
            let dataURL = "data:image/png;base64,\(pngData.base64EncodedString())"
            content.append([
                "type": "image_url",
                "image_url": [
                    "url": dataURL
                ]
            ])
        }

        messages.append([
            "role": "user",
            "content": content
        ])

        let payload: [String: Any] = [
            "model": settings.provider.model,
            "messages": messages,
            "temperature": 0.2
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            let body = String(decoding: data, as: UTF8.self)
            throw NSError(domain: AppPaths.appBundleID, code: 2, userInfo: [NSLocalizedDescriptionKey: "AI request failed: \(body)"])
        }

        let decoded = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let choices = decoded?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]

        if let content = message?["content"] as? String {
            return AIChatResponse(text: content)
        }

        if let arrayContent = message?["content"] as? [[String: Any]] {
            let text = arrayContent.compactMap { item -> String? in
                if let type = item["type"] as? String, type == "text" {
                    return item["text"] as? String
                }
                return nil
            }.joined(separator: "\n")
            return AIChatResponse(text: text)
        }

        throw NSError(domain: AppPaths.appBundleID, code: 3, userInfo: [NSLocalizedDescriptionKey: "AI response did not contain readable content"])
    }

    func extractFormula(
        image: NSImage,
        settings: AppSettings,
        apiKey: String,
        ocrText: String
    ) async throws -> [FormulaResult] {
        let prompt = """
        Extract any mathematical expressions visible in this screenshot and convert them into LaTeX.
        Return one formula per line. If there is no formula, return exactly: NONE
        OCR hint:
        \(ocrText)
        """

        let response = try await chat(
            session: ChatSession(title: "Formula", turns: []),
            prompt: prompt,
            capture: nil,
            settings: settings,
            apiKey: apiKey,
            image: image,
            ocrText: ocrText
        )

        let lines = response.text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != "NONE" }

        return lines.map { FormulaResult(latex: $0, confidence: 0.8) }
    }
}

final class MarkdownExportService {
    func export(capture: CaptureAsset, settings: AppSettings, imageSourcePath: String) throws -> String {
        let fileManager = FileManager.default
        let folderURL = URL(fileURLWithPath: settings.exportFolderPath, isDirectory: true)
        try fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true)

        let timestamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let baseName = "capture-\(timestamp)"
        let imageURL = folderURL.appendingPathComponent("\(baseName).png")
        let markdownURL = folderURL.appendingPathComponent("\(baseName).md")

        if fileManager.fileExists(atPath: imageURL.path) {
            try fileManager.removeItem(at: imageURL)
        }
        try fileManager.copyItem(at: URL(fileURLWithPath: imageSourcePath), to: imageURL)

        var markdown = "# \(capture.title)\n\n"
        markdown += "- Created: \(DateFormatter.sidebarTimestamp.string(from: capture.createdAt))\n"
        markdown += "- Image: `\(imageURL.lastPathComponent)`\n\n"
        markdown += "![Capture](\(imageURL.lastPathComponent))\n\n"

        if let ocr = capture.ocrResult {
            markdown += "## OCR Text\n\n"
            markdown += "```text\n\(ocr.plainText)\n```\n\n"
        }

        if !capture.formulaResults.isEmpty {
            markdown += "## LaTeX\n\n"
            for formula in capture.formulaResults {
                markdown += "- `\(formula.latex)`\n"
            }
            markdown += "\n"
        }

        try markdown.write(to: markdownURL, atomically: true, encoding: .utf8)
        return markdownURL.path
    }

    func export(capture: CaptureAsset, imageSourcePath: String, to markdownURL: URL) throws -> String {
        let fileManager = FileManager.default
        let folderURL = markdownURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true)

        let baseName = markdownURL.deletingPathExtension().lastPathComponent
        let imageURL = folderURL.appendingPathComponent("\(baseName).png")

        if fileManager.fileExists(atPath: imageURL.path) {
            try fileManager.removeItem(at: imageURL)
        }
        try fileManager.copyItem(at: URL(fileURLWithPath: imageSourcePath), to: imageURL)

        var markdown = "# \(capture.title)\n\n"
        markdown += "- Created: \(DateFormatter.sidebarTimestamp.string(from: capture.createdAt))\n"
        markdown += "- Image: `\(imageURL.lastPathComponent)`\n\n"
        markdown += "![Capture](\(imageURL.lastPathComponent))\n\n"

        if let ocr = capture.ocrResult {
            markdown += "## OCR Text\n\n"
            markdown += "```text\n\(ocr.plainText)\n```\n\n"
        }

        if !capture.formulaResults.isEmpty {
            markdown += "## LaTeX\n\n"
            for formula in capture.formulaResults {
                markdown += "- `\(formula.latex)`\n"
            }
            markdown += "\n"
        }

        try markdown.write(to: markdownURL, atomically: true, encoding: .utf8)
        return markdownURL.path
    }

    func export(session: ChatSession, captures: [CaptureAsset], to markdownURL: URL) throws -> String {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: markdownURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        var markdown = "# \(session.title)\n\n"
        markdown += "- Created: \(DateFormatter.sidebarTimestamp.string(from: session.createdAt))\n"
        markdown += "- Updated: \(DateFormatter.sidebarTimestamp.string(from: session.updatedAt))\n"
        markdown += "- Messages: \(session.turns.count)\n\n"

        if !captures.isEmpty {
            markdown += "## 关联截图\n\n"
            for capture in captures {
                markdown += "- \(capture.title)"
                if let path = capture.lastExportPath {
                    markdown += " (`\(URL(fileURLWithPath: path).lastPathComponent)`)"
                }
                markdown += "\n"
            }
            markdown += "\n"
        }

        markdown += "## 对话记录\n\n"
        for turn in session.turns {
            let role = turn.role == .user ? "我" : "助手"
            markdown += "### \(role) · \(DateFormatter.sidebarTimestamp.string(from: turn.createdAt))\n\n"
            if !turn.captureIDs.isEmpty {
                markdown += "_附加截图：\(turn.captureIDs.count) 张_\n\n"
            }
            markdown += "\(turn.text)\n\n"
        }

        try markdown.write(to: markdownURL, atomically: true, encoding: .utf8)
        return markdownURL.path
    }
}
