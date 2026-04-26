import AppKit
import SwiftUI

@MainActor
struct CaptureWorkspaceView: View {
    @Bindable var appModel: AppModel
    let capture: CaptureAsset

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                headerCard

                if let image = appModel.image(for: capture) {
                    InteractiveCaptureView(
                        captureID: capture.id,
                        image: image,
                        blocks: capture.ocrResult?.interactiveBlocks ?? [],
                        annotations: capture.annotations,
                        copyBlocks: { appModel.copySelectedBlocks($0) },
                        addRectangle: { appModel.addRectangleAnnotation(captureID: capture.id, rect: $0) }
                    )
                    .frame(height: 460)
                }

                HStack(alignment: .top, spacing: 16) {
                    infoCard(title: "识别文本", icon: "text.alignleft") {
                        if let ocr = capture.ocrResult, !ocr.blocks.isEmpty {
                            ScrollView {
                                Text(ocr.plainText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                            }
                        } else {
                            Text("点击“识别”后，这里会显示可复制的结构化文本。")
                                .foregroundStyle(.secondary)
                        }
                    }

                    infoCard(title: "LaTeX 公式", icon: "function") {
                        if capture.formulaResults.isEmpty {
                            Text("点击“公式”后，这里会显示识别出的 LaTeX 内容。")
                                .foregroundStyle(.secondary)
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(capture.formulaResults) { formula in
                                    Text(formula.latex)
                                        .font(.system(.body, design: .monospaced))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(10)
                                        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(Color.clear)
    }

    private func infoCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.headline)
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(Color.white.opacity(0.5), lineWidth: 1)
        )
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(capture.title)
                        .font(.system(size: 34, weight: .bold))
                    Text("\(capture.pixelWidth) × \(capture.pixelHeight) 像素")
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 10) {
                    ActionCapsule(title: "贴图", systemImage: "pin") {
                        Task { @MainActor in
                            appModel.pinCapture(capture.id)
                        }
                    }
                    ActionCapsule(title: "识别", systemImage: "text.viewfinder") {
                        Task { @MainActor in
                            appModel.performOCR(for: capture.id)
                        }
                    }
                    ActionCapsule(title: "公式", systemImage: "function") {
                        Task { @MainActor in
                            appModel.extractFormula(for: capture.id)
                        }
                    }
                    ActionCapsule(title: "导出", systemImage: "square.and.arrow.down") {
                        Task { @MainActor in
                            appModel.exportCaptureAsMarkdown(capture.id)
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                MetaBadge(text: "快捷截图 \(appModel.settings.captureHotKey.displayName)", systemImage: "keyboard")
                MetaBadge(text: "贴图可原位复制文字", systemImage: "cursorarrow.text.interactive")
                MetaBadge(text: "支持 AI 追问", systemImage: "bubble.left.and.text.bubble.right")
            }
        }
        .padding(22)
        .background(
            LinearGradient(
                colors: [Color.white.opacity(0.92), Color(nsColor: .windowBackgroundColor)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 26)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26)
                .strokeBorder(Color.white.opacity(0.75), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.05), radius: 22, y: 8)
    }
}

struct InteractiveCaptureView: View {
    let captureID: UUID
    let image: NSImage
    let blocks: [OCRTextBlock]
    let annotations: [Annotation]
    let copyBlocks: ([OCRTextBlock]) -> Void
    let addRectangle: (NormalizedRect) -> Void
    var allowsAnnotationMode: Bool = true
    var showsTopChrome: Bool = true
    var usesMaterialBackground: Bool = true
    var showsCanvasBackdrop: Bool = true
    var contentPadding: CGFloat = 18
    var usesFittedLayout: Bool = true
    var onTextModeRightClick: (() -> Void)? = nil

    @State private var selectedBlockIDs: Set<UUID> = []
    @State private var lastSelectedBlockID: UUID?
    @State private var hoveredBlockID: UUID?
    @State private var dragStart: CGPoint?
    @State private var dragCurrent: CGPoint?
    @State private var mode: CanvasMode = .text
    @State private var zoom: CGFloat = 1

    enum CanvasMode: String, CaseIterable, Identifiable {
        case text
        case annotate

        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: showsTopChrome ? 14 : 0) {
            if showsTopChrome {
                HStack {
                    if allowsAnnotationMode {
                        Picker("模式", selection: $mode) {
                            Text("文字选择").tag(CanvasMode.text)
                            Text("矩形标注").tag(CanvasMode.annotate)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 240)
                    } else {
                        Label("文字选择", systemImage: "cursorarrow.text.interactive")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        zoom = max(0.5, zoom - 0.1)
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                    }

                    Text("\(Int(zoom * 100))%")
                        .frame(minWidth: 44)
                        .foregroundStyle(.secondary)

                    Button {
                        zoom = min(2.5, zoom + 0.1)
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                    }

                    Button("复制已选文字") {
                        let blocks = blocks.filter { selectedBlockIDs.contains($0.id) }
                        copyBlocks(blocks)
                    }
                    .disabled(selectedBlockIDs.isEmpty)
                }
                .padding(.horizontal, 4)
            }

            GeometryReader { proxy in
                let imageRect = usesFittedLayout
                    ? ImageMath.fittedImageRect(container: proxy.size, image: image.size, zoom: zoom)
                    : CGRect(origin: .zero, size: proxy.size)

                ZStack(alignment: .topLeading) {
                    if showsCanvasBackdrop {
                        RoundedRectangle(cornerRadius: 24)
                            .fill(.thinMaterial)
                    }

                    captureImageView(in: imageRect)

                    if mode == .text {
                        TextSelectionInteractionLayer(
                            blocks: blocks,
                            selectedBlockIDs: $selectedBlockIDs,
                            hoveredBlockID: $hoveredBlockID,
                            lastSelectedBlockID: $lastSelectedBlockID,
                            onCopySelection: { selectedIDs in
                                let selectedBlocks = blocks.filter { selectedIDs.contains($0.id) }
                                copyBlocks(selectedBlocks)
                            },
                            onRightClick: onTextModeRightClick
                        )
                        .frame(width: imageRect.width, height: imageRect.height)
                        .position(x: imageRect.midX, y: imageRect.midY)
                    }

                    ForEach(blocks) { block in
                        let rect = ImageMath.denormalize(block.boundingRect, in: imageRect)
                        Rectangle()
                            .fill(blockFill(for: block))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(blockStroke(for: block), lineWidth: selectedBlockIDs.contains(block.id) ? 2 : 1)
                            )
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                            .opacity(mode == .text ? 1 : 0.18)
                            .allowsHitTesting(false)
                    }

                    ForEach(annotations) { annotation in
                        let rect = ImageMath.denormalize(annotation.rect, in: imageRect)
                        Rectangle()
                            .stroke(Color.orange, lineWidth: 3)
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                    }

                    if let selectionRect {
                        Rectangle()
                            .stroke(mode == .text ? Color.blue : Color.orange, style: StrokeStyle(lineWidth: 2, dash: [8, 5]))
                            .background((mode == .text ? Color.blue : Color.orange).opacity(0.08))
                            .frame(width: selectionRect.width, height: selectionRect.height)
                            .position(x: selectionRect.midX, y: selectionRect.midY)
                    }

                }
                .contentShape(Rectangle())
                .modifier(AnnotationGestureModifier(
                    isEnabled: allowsAnnotationMode && mode == .annotate,
                    gesture: annotationGesture(in: imageRect)
                ))
            }
        }
        .padding(contentPadding)
        .background(backgroundShape)
    }

    private var selectionRect: CGRect? {
        guard let dragStart, let dragCurrent else { return nil }
        return rect(from: dragStart, to: dragCurrent)
    }

    @ViewBuilder
    private func captureImageView(in imageRect: CGRect) -> some View {
        if usesFittedLayout {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: imageRect.width, height: imageRect.height)
                .position(x: imageRect.midX, y: imageRect.midY)
        } else {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: imageRect.width, height: imageRect.height)
                .position(x: imageRect.midX, y: imageRect.midY)
        }
    }

    private func rect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    private func handleBlockSelection(_ block: OCRTextBlock) {
        let modifiers = NSEvent.modifierFlags.intersection([.command, .shift])

        if modifiers.contains(.shift), let lastSelectedBlockID,
           let currentIndex = blocks.firstIndex(where: { $0.id == block.id }),
           let lastIndex = blocks.firstIndex(where: { $0.id == lastSelectedBlockID }) {
            let start = min(currentIndex, lastIndex)
            let end = max(currentIndex, lastIndex)
            selectedBlockIDs = Set(blocks[start...end].map(\.id))
            return
        }

        if modifiers.contains(.command) {
            if selectedBlockIDs.contains(block.id) {
                selectedBlockIDs.remove(block.id)
            } else {
                selectedBlockIDs.insert(block.id)
                lastSelectedBlockID = block.id
            }
            return
        }

        selectedBlockIDs = [block.id]
        lastSelectedBlockID = block.id
    }

    private func blockFill(for block: OCRTextBlock) -> Color {
        if selectedBlockIDs.contains(block.id) {
            return Color.accentColor.opacity(0.22)
        }
        if hoveredBlockID == block.id {
            return Color.accentColor.opacity(0.06)
        }
        return .clear
    }

    private func blockStroke(for block: OCRTextBlock) -> Color {
        return .clear
    }

    private func annotationGesture(in imageRect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard allowsAnnotationMode, mode == .annotate else { return }
                dragStart = value.startLocation
                dragCurrent = value.location
            }
            .onEnded { value in
                defer {
                    dragStart = nil
                    dragCurrent = nil
                }

                guard allowsAnnotationMode, mode == .annotate else { return }
                let selection = rect(from: value.startLocation, to: value.location)
                guard selection.width > 4, selection.height > 4 else { return }

                let clipped = selection.intersection(imageRect)
                guard !clipped.isNull, clipped.width > 8, clipped.height > 8 else { return }
                addRectangle(ImageMath.normalize(clipped, in: imageRect))
            }
    }

    @ViewBuilder
    private var backgroundShape: some View {
        if usesMaterialBackground {
            RoundedRectangle(cornerRadius: 26)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 26)
                        .strokeBorder(Color.white.opacity(0.6), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.04), radius: 18, y: 8)
        }
    }
}

@MainActor
struct CaptureReviewView: View {
    @Bindable var appModel: AppModel
    let captureID: UUID
    let layout: CaptureWindowLayout
    @State private var dockHoverLabel: String?

    var body: some View {
        let _ = appModel.captureRevision
        if let capture = appModel.capture(for: captureID), let image = appModel.image(for: capture) {
            ZStack(alignment: .topLeading) {
                arrangedContent(capture: capture, image: image)
                imageBadges(capture: capture)
                    .allowsHitTesting(false)

                if let toast = appModel.toast {
                    AppToastView(message: toast.message)
                        .frame(width: layout.windowFrame.width, alignment: .center)
                        .padding(.top, 14)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        .allowsHitTesting(false)
                }
            }
            .frame(width: layout.windowFrame.width, height: layout.windowFrame.height, alignment: .topLeading)
            .background(Color.clear)
        } else {
            Text("截图不可用")
                .padding(30)
        }
    }

    @ViewBuilder
    private func arrangedContent(capture: CaptureAsset, image: NSImage) -> some View {
        switch layout.placement {
        case .bottom:
            VStack(alignment: .leading, spacing: layout.gap) {
                captureImage(capture: capture, image: image)
                    .frame(width: layout.imageSize.width, height: layout.imageSize.height)

                dockContainer {
                    reviewQuickActionDock(capture: capture)
                }
                .frame(width: layout.windowFrame.width, height: layout.dockSize.height, alignment: .center)
            }
        case .top:
            VStack(alignment: .leading, spacing: layout.gap) {
                dockContainer {
                    reviewQuickActionDock(capture: capture)
                }
                .frame(width: layout.windowFrame.width, height: layout.dockSize.height, alignment: .center)

                captureImage(capture: capture, image: image)
                    .frame(width: layout.imageSize.width, height: layout.imageSize.height)
            }
        case .trailing:
            HStack(alignment: .bottom, spacing: layout.gap) {
                captureImage(capture: capture, image: image)
                    .frame(width: layout.imageSize.width, height: layout.imageSize.height)

                dockContainer {
                    reviewQuickActionDock(capture: capture)
                }
                .frame(width: layout.dockSize.width, height: layout.windowFrame.height, alignment: .top)
            }
        case .leading:
            HStack(alignment: .bottom, spacing: layout.gap) {
                dockContainer {
                    reviewQuickActionDock(capture: capture)
                }
                .frame(width: layout.dockSize.width, height: layout.windowFrame.height, alignment: .top)

                captureImage(capture: capture, image: image)
                    .frame(width: layout.imageSize.width, height: layout.imageSize.height)
            }
        }
    }

    private func imageBadges(capture: CaptureAsset) -> some View {
        EmptyView()
    }

    private var imageContentOffset: CGPoint {
        switch layout.placement {
        case .bottom:
            return .zero
        case .top:
            return CGPoint(x: 0, y: layout.dockSize.height + layout.gap)
        case .trailing:
            return .zero
        case .leading:
            return CGPoint(x: layout.dockSize.width + layout.gap, y: 0)
        }
    }

    private func captureImage(capture: CaptureAsset, image: NSImage) -> some View {
        InteractiveCaptureView(
            captureID: capture.id,
            image: image,
            blocks: capture.ocrResult?.interactiveBlocks ?? [],
            annotations: capture.annotations,
            copyBlocks: { blocks in
                Task { @MainActor in
                    appModel.copySelectedBlocks(blocks)
                }
            },
            addRectangle: { rect in
                Task { @MainActor in
                    appModel.addRectangleAnnotation(captureID: capture.id, rect: rect)
                }
            },
            allowsAnnotationMode: false,
            showsTopChrome: false,
            usesMaterialBackground: false,
            showsCanvasBackdrop: false,
            contentPadding: 0,
            usesFittedLayout: false,
            onTextModeRightClick: nil
        )
    }

    @MainActor
    private func reviewQuickActionDock(capture: CaptureAsset) -> some View {
        let isRecognizing = appModel.isRecognizing(capture.id)

        return HStack(spacing: 4) {
            QuickToolDockButton(title: "确认并复制", systemImage: "checkmark", tone: .success, hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.confirmCapture(captureID: capture.id)
                }
            }

            QuickToolDockButton(title: "固定到屏幕", systemImage: "pin", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.pinCapture(capture.id)
                }
            }

            QuickToolDockButton(title: "保存图片", systemImage: "square.and.arrow.down", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.saveImageAs(captureID: capture.id)
                }
            }

            dockDivider

            QuickToolDockButton(
                title: isRecognizing ? "正在识别..." : (capture.ocrResult == nil ? "识别文字" : "关闭识别"),
                systemImage: "text.viewfinder",
                tone: (capture.ocrResult == nil && !isRecognizing) ? .neutral : .accent,
                hoveredTitle: $dockHoverLabel,
                isLoading: isRecognizing,
                isDisabled: isRecognizing
            ) {
                Task { @MainActor in
                    appModel.performOCR(for: capture.id)
                }
            }

            QuickToolDockButton(title: "复制识别文本", systemImage: "text.badge.checkmark", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.copyRecognizedText(captureID: capture.id)
                }
            }

            QuickToolDockButton(title: "提取公式", systemImage: "function", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.extractFormula(for: capture.id)
                }
            }

            QuickToolDockButton(title: "AI 对话", systemImage: "bubble.left.and.bubble.right", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.openChatPanel(for: capture.id)
                }
            }

            dockDivider

            QuickToolDockButton(title: "导出 Markdown", systemImage: "square.and.arrow.up.on.square", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.exportCaptureAsMarkdown(capture.id)
                }
            }

            QuickToolDockButton(title: "打开历史和设置", systemImage: "sidebar.right", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.revealCaptureInMainWindow(capture.id)
                }
            }

            QuickToolDockButton(title: "丢弃截图", systemImage: "xmark", tone: .destructive, hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.discardCapture(captureID: capture.id)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Color.white.opacity(0.72), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 24, y: 10)
    }

    private func dockContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .overlay(alignment: .top) {
                if let dockHoverLabel {
                    Text(dockHoverLabel)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.76), in: Capsule())
                        .foregroundStyle(.white)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        .offset(y: -38)
                }
            }
    }

}

@MainActor
struct PinnedShotView: View {
    @Bindable var appModel: AppModel
    let captureID: UUID
    let layout: CaptureWindowLayout
    var onToolbarVisibilityChange: ((Bool) -> Void)? = nil
    @State private var toolbarVisible = false
    @State private var dockHoverLabel: String?
    @State private var glowEnabled = true

    var body: some View {
        if let capture = appModel.capture(for: captureID), let image = appModel.image(for: capture) {
            ZStack {
                pinnedArrangement(capture: capture, image: image)
            }
            .frame(width: currentWindowSize.width, height: currentWindowSize.height, alignment: .topLeading)
            .background(Color.clear)
            .animation(.spring(response: 0.26, dampingFraction: 0.88), value: toolbarVisible)
            .onAppear {
                AppLog.pinning.info("PinnedShotView onAppear capture=\(captureID.uuidString, privacy: .public)")
                onToolbarVisibilityChange?(toolbarVisible)
            }
            .onChange(of: toolbarVisible) { _, newValue in
                AppLog.pinning.info("PinnedShotView toolbarVisible changed to \(newValue, privacy: .public) for capture \(captureID.uuidString, privacy: .public)")
                onToolbarVisibilityChange?(newValue)
            }
        } else {
            Text("截图不可用")
                .padding(30)
        }
    }

    @ViewBuilder
    private func pinnedArrangement(capture: CaptureAsset, image: NSImage) -> some View {
        if !toolbarVisible {
            pinnedImage(capture: capture, image: image)
                .frame(width: layout.imageSize.width, height: layout.imageSize.height)
        } else {
            switch layout.placement {
            case .bottom:
                VStack(alignment: .leading, spacing: layout.gap) {
                    pinnedImage(capture: capture, image: image)
                        .frame(width: layout.imageSize.width, height: layout.imageSize.height)

                    dockContainer {
                        pinnedToolbar(capture: capture)
                    }
                    .frame(width: layout.windowFrame.width, alignment: .center)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            case .top:
                VStack(alignment: .leading, spacing: layout.gap) {
                    dockContainer {
                        pinnedToolbar(capture: capture)
                    }
                    .frame(width: layout.windowFrame.width, alignment: .center)
                    .transition(.opacity.combined(with: .move(edge: .top)))

                    pinnedImage(capture: capture, image: image)
                        .frame(width: layout.imageSize.width, height: layout.imageSize.height)
                }
            case .trailing:
                HStack(alignment: .top, spacing: layout.gap) {
                    pinnedImage(capture: capture, image: image)
                        .frame(width: layout.imageSize.width, height: layout.imageSize.height)

                    dockContainer {
                        pinnedToolbar(capture: capture)
                    }
                    .frame(width: layout.dockSize.width, height: layout.windowFrame.height, alignment: .top)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            case .leading:
                HStack(alignment: .top, spacing: layout.gap) {
                    dockContainer {
                        pinnedToolbar(capture: capture)
                    }
                    .frame(width: layout.dockSize.width, height: layout.windowFrame.height, alignment: .top)
                    .transition(.opacity.combined(with: .move(edge: .leading)))

                    pinnedImage(capture: capture, image: image)
                        .frame(width: layout.imageSize.width, height: layout.imageSize.height)
                }
            }
        }
    }

    private var currentWindowSize: CGSize {
        toolbarVisible ? layout.windowFrame.size : layout.imageSize
    }

    private func pinnedImage(capture: CaptureAsset, image: NSImage) -> some View {
        ZStack {
            InteractiveCaptureView(
                captureID: capture.id,
                image: image,
                blocks: capture.ocrResult?.interactiveBlocks ?? [],
                annotations: [],
                copyBlocks: { blocks in
                    Task { @MainActor in
                        appModel.copySelectedBlocks(blocks)
                    }
                },
                addRectangle: { _ in },
                allowsAnnotationMode: false,
                showsTopChrome: false,
                usesMaterialBackground: false,
                showsCanvasBackdrop: false,
                contentPadding: 0,
                usesFittedLayout: false,
                onTextModeRightClick: {
                    NSApp.activate(ignoringOtherApps: true)
                    AppLog.pinning.info("Pinned text selection layer right click; showing toolbar for capture \(capture.id.uuidString, privacy: .public)")
                    toolbarVisible = true
                }
            )

            if toolbarVisible {
                RightClickCaptureLayer {
                    NSApp.activate(ignoringOtherApps: true)
                    AppLog.pinning.info("Pinned image right click while toolbar visible; hiding toolbar for capture \(capture.id.uuidString, privacy: .public)")
                    toolbarVisible = false
                }
            } else {
                PinnedImageInteractionLayer(
                    onRightClick: {
                        NSApp.activate(ignoringOtherApps: true)
                        AppLog.pinning.info("Pinned image right click while toolbar hidden; showing toolbar for capture \(capture.id.uuidString, privacy: .public)")
                        toolbarVisible = true
                    },
                    onDrag: { _ in
                    },
                    canDrag: {
                        true
                    }
                )
            }
        }
        .overlay {
            if glowEnabled {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.clear)
                    .shadow(color: Color.accentColor.opacity(0.22), radius: 10)
                    .shadow(color: Color.accentColor.opacity(0.14), radius: 22)
                    .shadow(color: Color.white.opacity(0.12), radius: 5)
                    .allowsHitTesting(false)
            }
        }
    }

    @MainActor
    private func pinnedToolbar(capture: CaptureAsset) -> some View {
        let isRecognizing = appModel.isRecognizing(capture.id)

        return HStack(spacing: 4) {
            QuickToolDockButton(title: "确认并复制", systemImage: "checkmark", tone: .success, hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.confirmCapture(captureID: capture.id)
                }
            }

            QuickToolDockButton(title: "继续贴图", systemImage: "pin.fill", hoveredTitle: $dockHoverLabel) {
                toolbarVisible = false
            }

            QuickToolDockButton(
                title: glowEnabled ? "关闭发光" : "开启发光",
                systemImage: glowEnabled ? "sparkles" : "sparkles",
                tone: glowEnabled ? .accent : .neutral,
                hoveredTitle: $dockHoverLabel
            ) {
                glowEnabled.toggle()
            }

            QuickToolDockButton(title: "复制图片", systemImage: "doc.on.doc", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.copyImage(captureID: capture.id)
                }
            }

            QuickToolDockButton(title: "保存图片", systemImage: "square.and.arrow.down", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.saveImageAs(captureID: capture.id)
                }
            }

            dockDivider

            QuickToolDockButton(
                title: isRecognizing ? "正在识别..." : (capture.ocrResult == nil ? "识别文字" : "关闭识别"),
                systemImage: "text.viewfinder",
                tone: (capture.ocrResult == nil && !isRecognizing) ? .neutral : .accent,
                hoveredTitle: $dockHoverLabel,
                isLoading: isRecognizing,
                isDisabled: isRecognizing
            ) {
                Task { @MainActor in
                    appModel.performOCR(for: capture.id)
                }
            }

            QuickToolDockButton(title: "复制识别文本", systemImage: "text.badge.checkmark", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.copyRecognizedText(captureID: capture.id)
                }
            }

            QuickToolDockButton(title: "提取公式", systemImage: "function", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.extractFormula(for: capture.id)
                }
            }

            QuickToolDockButton(title: "AI 对话", systemImage: "bubble.left.and.bubble.right", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.openChatPanel(for: capture.id)
                }
            }

            dockDivider

            QuickToolDockButton(title: "导出 Markdown", systemImage: "square.and.arrow.up.on.square", hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.exportCaptureAsMarkdown(capture.id)
                }
            }

            QuickToolDockButton(title: "关闭贴图", systemImage: "xmark", tone: .destructive, hoveredTitle: $dockHoverLabel) {
                Task { @MainActor in
                    appModel.closePinnedCapture(capture.id)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Color.white.opacity(0.72), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 22, y: 9)
    }

    private func dockContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .overlay(alignment: .top) {
                if let dockHoverLabel {
                    Text(dockHoverLabel)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.76), in: Capsule())
                        .foregroundStyle(.white)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        .offset(y: -38)
                }
            }
    }
}

final class PinnedOverlayPreferences: ObservableObject {
    @Published var glowEnabled = true
}

struct PinnedImageView: View {
    @Bindable var appModel: AppModel
    let captureID: UUID
    @ObservedObject var preferences: PinnedOverlayPreferences
    let onShowToolbar: () -> Void
    let onImageDrag: (CGRect) -> Void

    var body: some View {
        let _ = appModel.captureRevision
        if let capture = appModel.capture(for: captureID), let image = appModel.image(for: capture) {
            ZStack {
                InteractiveCaptureView(
                    captureID: capture.id,
                    image: image,
                    blocks: capture.ocrResult?.interactiveBlocks ?? [],
                    annotations: [],
                    copyBlocks: { blocks in
                        Task { @MainActor in
                            appModel.copySelectedBlocks(blocks)
                        }
                    },
                    addRectangle: { _ in },
                    allowsAnnotationMode: false,
                    showsTopChrome: false,
                    usesMaterialBackground: false,
                    showsCanvasBackdrop: false,
                    contentPadding: 0,
                    usesFittedLayout: false,
                    onTextModeRightClick: {
                        NSApp.activate(ignoringOtherApps: true)
                        onShowToolbar()
                    }
                )

                if capture.ocrResult == nil {
                    PinnedImageInteractionLayer(
                        onRightClick: {
                            NSApp.activate(ignoringOtherApps: true)
                            onShowToolbar()
                    },
                    onDrag: { frame in
                        onImageDrag(frame)
                    },
                    canDrag: {
                        appModel.capture(for: captureID)?.ocrResult == nil
                    }
                )
                } else {
                    RightClickCaptureLayer {
                        NSApp.activate(ignoringOtherApps: true)
                        onShowToolbar()
                    }
                }

                if let toast = appModel.toast {
                    VStack {
                        AppToastView(message: toast.message)
                            .padding(.top, 14)
                        Spacer()
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .allowsHitTesting(false)
                }
            }
            .background(Color.clear)
        } else {
            EmptyView()
        }
    }
}

@MainActor
struct PinnedToolbarView: View {
    @Bindable var appModel: AppModel
    let captureID: UUID
    @ObservedObject var preferences: PinnedOverlayPreferences
    let onHideToolbar: () -> Void
    @State private var dockHoverLabel: String?

    var body: some View {
        if let capture = appModel.capture(for: captureID) {
            let isRecognizing = appModel.isRecognizing(capture.id)

            HStack(spacing: 4) {
                QuickToolDockButton(title: "确认并复制", systemImage: "checkmark", tone: .success, hoveredTitle: $dockHoverLabel) {
                    Task { @MainActor in
                        appModel.confirmCapture(captureID: capture.id)
                    }
                }

                QuickToolDockButton(title: "继续贴图", systemImage: "pin.fill", hoveredTitle: $dockHoverLabel) {
                    onHideToolbar()
                }

                QuickToolDockButton(
                    title: preferences.glowEnabled ? "关闭发光" : "开启发光",
                    systemImage: "sparkles",
                    tone: preferences.glowEnabled ? .accent : .neutral,
                    hoveredTitle: $dockHoverLabel
                ) {
                    preferences.glowEnabled.toggle()
                }

                QuickToolDockButton(title: "复制图片", systemImage: "doc.on.doc", hoveredTitle: $dockHoverLabel) {
                    Task { @MainActor in
                        appModel.copyImage(captureID: capture.id)
                    }
                }

                QuickToolDockButton(title: "保存图片", systemImage: "square.and.arrow.down", hoveredTitle: $dockHoverLabel) {
                    Task { @MainActor in
                        appModel.saveImageAs(captureID: capture.id)
                    }
                }

                dockDivider

                QuickToolDockButton(
                    title: isRecognizing ? "正在识别..." : (capture.ocrResult == nil ? "识别文字" : "关闭识别"),
                    systemImage: "text.viewfinder",
                    tone: (capture.ocrResult == nil && !isRecognizing) ? .neutral : .accent,
                    hoveredTitle: $dockHoverLabel,
                    isLoading: isRecognizing,
                    isDisabled: isRecognizing
                ) {
                    Task { @MainActor in
                        appModel.performOCR(for: capture.id)
                    }
                }

                QuickToolDockButton(title: "复制识别文本", systemImage: "text.badge.checkmark", hoveredTitle: $dockHoverLabel) {
                    Task { @MainActor in
                        appModel.copyRecognizedText(captureID: capture.id)
                    }
                }

                QuickToolDockButton(title: "提取公式", systemImage: "function", hoveredTitle: $dockHoverLabel) {
                    Task { @MainActor in
                        appModel.extractFormula(for: capture.id)
                    }
                }

                QuickToolDockButton(title: "AI 对话", systemImage: "bubble.left.and.bubble.right", hoveredTitle: $dockHoverLabel) {
                    Task { @MainActor in
                        appModel.openChatPanel(for: capture.id)
                    }
                }

                dockDivider

                QuickToolDockButton(title: "导出 Markdown", systemImage: "square.and.arrow.up.on.square", hoveredTitle: $dockHoverLabel) {
                    Task { @MainActor in
                        appModel.exportCaptureAsMarkdown(capture.id)
                    }
                }

                QuickToolDockButton(title: "关闭贴图", systemImage: "xmark", tone: .destructive, hoveredTitle: $dockHoverLabel) {
                    Task { @MainActor in
                        appModel.closePinnedCapture(capture.id)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color.white.opacity(0.72), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.12), radius: 22, y: 9)
            .overlay(alignment: .top) {
                if let dockHoverLabel {
                    Text(dockHoverLabel)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.76), in: Capsule())
                        .foregroundStyle(.white)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        .offset(y: -38)
                }
            }
            .background(Color.clear)
        }
    }
}

private struct ActionCapsule: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .tint(.primary)
        .background(.ultraThinMaterial, in: Capsule())
    }
}

private struct MetaBadge: View {
    let text: String
    let systemImage: String

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.callout)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.72), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
            )
    }
}

private struct PanelToolButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
    }
}

private struct QuickToolDockButton: View {
    enum Tone {
        case neutral
        case accent
        case success
        case destructive
    }

    let title: String
    let systemImage: String
    var tone: Tone = .neutral
    var hoveredTitle: Binding<String?>? = nil
    var isLoading = false
    var isDisabled = false
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Group {
                if isLoading {
                    ProgressView()
                        .scaleEffect(0.58)
                        .frame(width: 34, height: 34)
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 34, height: 34)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(backgroundColor)
        )
        .foregroundStyle(isDisabled ? Color.secondary.opacity(0.65) : foregroundColor)
        .scaleEffect(isHovering && !isDisabled ? 1.06 : 1)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(borderColor, lineWidth: isHovering && !isDisabled ? 1 : 0)
        )
        .shadow(color: isHovering && !isDisabled ? Color.black.opacity(0.08) : .clear, radius: 10, y: 3)
        .onHover { hovering in
            isHovering = hovering
            guard !isDisabled else {
                if hoveredTitle?.wrappedValue == title {
                    hoveredTitle?.wrappedValue = nil
                }
                return
            }
            hoveredTitle?.wrappedValue = hovering ? title : (hoveredTitle?.wrappedValue == title ? nil : hoveredTitle?.wrappedValue)
        }
        .accessibilityLabel(title)
        .help(title)
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }

    private var foregroundColor: Color {
        switch tone {
        case .neutral:
            return isHovering ? .primary : .primary.opacity(0.85)
        case .accent:
            return isHovering ? .accentColor : .accentColor.opacity(0.92)
        case .success:
            return isHovering ? Color.green.opacity(0.9) : Color.green.opacity(0.78)
        case .destructive:
            return isHovering ? Color.red.opacity(0.9) : Color.red.opacity(0.78)
        }
    }

    private var backgroundColor: Color {
        switch tone {
        case .neutral:
            return isHovering ? Color.white.opacity(0.82) : Color.white.opacity(0.001)
        case .accent:
            return isHovering ? Color.accentColor.opacity(0.16) : Color.accentColor.opacity(0.07)
        case .success:
            return isHovering ? Color.green.opacity(0.14) : Color.green.opacity(0.07)
        case .destructive:
            return isHovering ? Color.red.opacity(0.14) : Color.red.opacity(0.07)
        }
    }

    private var borderColor: Color {
        switch tone {
        case .neutral:
            return Color.white.opacity(0.7)
        case .accent:
            return Color.accentColor.opacity(0.22)
        case .success:
            return Color.green.opacity(0.25)
        case .destructive:
            return Color.red.opacity(0.25)
        }
    }
}

private struct AppToastView: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.72), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
    }
}

private struct RightClickCaptureLayer: NSViewRepresentable {
    let onRightClick: () -> Void

    func makeNSView(context: Context) -> RightClickCaptureNSView {
        let view = RightClickCaptureNSView()
        view.onRightClick = onRightClick
        return view
    }

    func updateNSView(_ nsView: RightClickCaptureNSView, context: Context) {
        nsView.onRightClick = onRightClick
    }
}

private final class RightClickCaptureNSView: NSView {
    var onRightClick: (() -> Void)?

    override var isOpaque: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let event = NSApp.currentEvent else { return nil }
        switch event.type {
        case .rightMouseDown, .rightMouseUp:
            return self
        default:
            return nil
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onRightClick?()
    }
}

private struct PinnedImageInteractionLayer: NSViewRepresentable {
    let onRightClick: () -> Void
    let onDrag: (CGRect) -> Void
    let canDrag: () -> Bool

    func makeNSView(context: Context) -> PinnedImageInteractionNSView {
        let view = PinnedImageInteractionNSView()
        view.onRightClick = onRightClick
        view.onDrag = onDrag
        view.canDrag = canDrag
        return view
    }

    func updateNSView(_ nsView: PinnedImageInteractionNSView, context: Context) {
        nsView.onRightClick = onRightClick
        nsView.onDrag = onDrag
        nsView.canDrag = canDrag
    }
}

private final class PinnedImageInteractionNSView: NSView {
    var onRightClick: (() -> Void)?
    var onDrag: ((CGRect) -> Void)?
    var canDrag: (() -> Bool)?
    private var dragStartMouseLocation: CGPoint?
    private var dragStartWindowFrame: CGRect?

    override var isOpaque: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let event = NSApp.currentEvent else { return nil }
        switch event.type {
        case .rightMouseDown, .rightMouseUp:
            return self
        case .leftMouseDown, .leftMouseDragged, .leftMouseUp:
            return canDrag?() == true ? self : nil
        default:
            return nil
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard canDrag?() == true else { return }
        guard let window else { return }
        dragStartMouseLocation = NSEvent.mouseLocation
        dragStartWindowFrame = window.frame
        window.makeKey()
        AppLog.pinning.info("Pinned image mouseDown; starting live window drag")
    }

    override func mouseDragged(with event: NSEvent) {
        guard canDrag?() == true else { return }
        guard let window, let dragStartMouseLocation, let dragStartWindowFrame else { return }
        let currentMouseLocation = NSEvent.mouseLocation
        let delta = CGPoint(
            x: currentMouseLocation.x - dragStartMouseLocation.x,
            y: currentMouseLocation.y - dragStartMouseLocation.y
        )
        let nextFrame = CGRect(
            x: dragStartWindowFrame.minX + delta.x,
            y: dragStartWindowFrame.minY + delta.y,
            width: dragStartWindowFrame.width,
            height: dragStartWindowFrame.height
        )
        window.setFrameOrigin(nextFrame.origin)
        onDrag?(nextFrame)
    }

    override func mouseUp(with event: NSEvent) {
        dragStartMouseLocation = nil
        dragStartWindowFrame = nil
    }

    override func rightMouseDown(with event: NSEvent) {
        AppLog.pinning.info("Pinned image rightMouseDown")
        onRightClick?()
    }
}

private struct TextSelectionInteractionLayer: NSViewRepresentable {
    let blocks: [OCRTextBlock]
    @Binding var selectedBlockIDs: Set<UUID>
    @Binding var hoveredBlockID: UUID?
    @Binding var lastSelectedBlockID: UUID?
    var onCopySelection: ((Set<UUID>) -> Void)?
    var onRightClick: (() -> Void)?

    func makeNSView(context: Context) -> TextSelectionInteractionNSView {
        let view = TextSelectionInteractionNSView()
        view.onSelectionChanged = { ids, lastID in
            self.selectedBlockIDs = ids
            self.lastSelectedBlockID = lastID
        }
        view.onHoverChanged = { hoveredID in
            self.hoveredBlockID = hoveredID
        }
        view.onCopySelection = onCopySelection
        view.onRightClick = onRightClick
        return view
    }

    func updateNSView(_ nsView: TextSelectionInteractionNSView, context: Context) {
        nsView.blocks = blocks
        nsView.onSelectionChanged = { ids, lastID in
            self.selectedBlockIDs = ids
            self.lastSelectedBlockID = lastID
        }
        nsView.onHoverChanged = { hoveredID in
            self.hoveredBlockID = hoveredID
        }
        nsView.onCopySelection = onCopySelection
        nsView.onRightClick = onRightClick
    }
}

private final class TextSelectionInteractionNSView: NSView {
    var blocks: [OCRTextBlock] = []
    var onSelectionChanged: ((Set<UUID>, UUID?) -> Void)?
    var onHoverChanged: ((UUID?) -> Void)?
    var onCopySelection: ((Set<UUID>) -> Void)?
    var onRightClick: (() -> Void)?

    private var dragStart: CGPoint?
    private var dragAnchorBlockID: UUID?
    private var currentSelection: Set<UUID> = []
    private var trackingAreaRef: NSTrackingArea?

    override var isOpaque: Bool { false }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .iBeam)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        self
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaRef {
            removeTrackingArea(trackingAreaRef)
        }
        let tracking = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(tracking)
        trackingAreaRef = tracking
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        onHoverChanged?(hitBlock(at: point)?.id)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChanged?(nil)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        window?.makeFirstResponder(self)
        dragStart = point
        dragAnchorBlockID = nearestBlock(to: point)?.id
        if let dragAnchorBlockID {
            currentSelection = [dragAnchorBlockID]
            onSelectionChanged?(currentSelection, dragAnchorBlockID)
        } else {
            currentSelection.removeAll()
            onSelectionChanged?([], nil)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let current = convert(event.locationInWindow, from: nil)
        guard let anchorID = dragAnchorBlockID else { return }
        guard let currentID = nearestBlock(to: current)?.id else {
            onSelectionChanged?(currentSelection, dragAnchorBlockID)
            return
        }

        let matched = selectedRange(from: anchorID, to: currentID)
        currentSelection = Set(matched.map(\.id))
        onSelectionChanged?(currentSelection, currentID)
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        defer {
            dragStart = nil
            dragAnchorBlockID = nil
        }

        guard let dragStart else {
            onSelectionChanged?([], nil)
            return
        }

        let distance = hypot(point.x - dragStart.x, point.y - dragStart.y)
        if distance < 4 {
            if let hit = nearestBlock(to: point) {
                onSelectionChanged?([hit.id], hit.id)
            } else {
                onSelectionChanged?([], nil)
            }
            return
        }

        guard let anchorID = dragAnchorBlockID, let currentID = nearestBlock(to: point)?.id else {
            onSelectionChanged?(currentSelection, dragAnchorBlockID)
            return
        }

        let matched = selectedRange(from: anchorID, to: currentID)
        onSelectionChanged?(Set(matched.map(\.id)), currentID)
    }

    override func rightMouseDown(with event: NSEvent) {
        onRightClick?()
    }

    override func keyDown(with event: NSEvent) {
        if handleCopyShortcut(event) {
            return
        }
        super.keyDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if handleCopyShortcut(event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    private func hitBlock(at point: CGPoint) -> OCRTextBlock? {
        blocks.first(where: { blockRect(for: $0).insetBy(dx: -6, dy: -6).contains(point) })
    }

    private func nearestBlock(to point: CGPoint) -> OCRTextBlock? {
        if let directHit = hitBlock(at: point) {
            return directHit
        }

        return blocks.min { lhs, rhs in
            distance(from: point, to: blockRect(for: lhs)) < distance(from: point, to: blockRect(for: rhs))
        }
    }

    private func selectedRange(from startID: UUID, to endID: UUID) -> [OCRTextBlock] {
        guard let startIndex = blocks.firstIndex(where: { $0.id == startID }),
              let endIndex = blocks.firstIndex(where: { $0.id == endID }) else {
            return []
        }

        let lower = min(startIndex, endIndex)
        let upper = max(startIndex, endIndex)
        return Array(blocks[lower...upper])
    }

    private func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let clampedX = min(max(point.x, rect.minX), rect.maxX)
        let clampedY = min(max(point.y, rect.minY), rect.maxY)
        let dx = point.x - clampedX
        let dy = point.y - clampedY
        return hypot(dx, dy)
    }

    private func handleCopyShortcut(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command),
              event.charactersIgnoringModifiers?.lowercased() == "c",
              !currentSelection.isEmpty else {
            return false
        }
        onCopySelection?(currentSelection)
        return true
    }

    private func blockRect(for block: OCRTextBlock) -> CGRect {
        CGRect(
            x: block.boundingRect.x * bounds.width,
            y: block.boundingRect.y * bounds.height,
            width: block.boundingRect.width * bounds.width,
            height: block.boundingRect.height * bounds.height
        )
    }
}

private struct AnnotationGestureModifier<G: Gesture>: ViewModifier {
    let isEnabled: Bool
    let gesture: G

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.gesture(gesture)
        } else {
            content
        }
    }
}

private var dockDivider: some View {
    Rectangle()
        .fill(Color.black.opacity(0.08))
        .frame(width: 1, height: 24)
        .padding(.horizontal, 4)
}

private func inspectorCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 10) {
        Label(title, systemImage: icon)
            .font(.headline)
        content()
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
    .overlay(
        RoundedRectangle(cornerRadius: 22)
            .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
    )
}
