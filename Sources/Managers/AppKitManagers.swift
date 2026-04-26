import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

final class HotKeyManager {
    static let shared = HotKeyManager()

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var action: (() -> Void)?

    @discardableResult
    func registerGlobalCaptureHotKey(shortcut: CaptureHotKey, action: @escaping () -> Void) -> Bool {
        self.action = action

        if eventHandler == nil {
            var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: OSType(kEventHotKeyPressed))
            InstallEventHandler(
                GetApplicationEventTarget(),
                { _, eventRef, userData in
                    guard let userData else { return noErr }
                    let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                    var hotKeyID = EventHotKeyID()
                    GetEventParameter(
                        eventRef,
                        EventParamName(kEventParamDirectObject),
                        EventParamType(typeEventHotKeyID),
                        nil,
                        MemoryLayout<EventHotKeyID>.size,
                        nil,
                        &hotKeyID
                    )

                    if hotKeyID.id == 1 {
                        manager.action?()
                    }
                    return noErr
                },
                1,
                &eventType,
                Unmanaged.passUnretained(self).toOpaque(),
                &eventHandler
            )
        }

        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }

        guard shortcut.isValid else { return false }

        let hotKeyID = EventHotKeyID(signature: OSType(0x534E5054), id: 1)
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifierFlags,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        if status != noErr {
            hotKeyRef = nil
            return false
        }
        return true
    }
}

@MainActor
final class ScreenshotCoordinator: NSObject {
    private let onCapture: (NSImage, CGRect) -> Void
    private let onCancel: () -> Void
    private var hiddenWindowStates: [WindowVisibilityState] = []
    private var selectionWindowController: SelectionOverlayWindowController?

    init(onCapture: @escaping (NSImage, CGRect) -> Void, onCancel: @escaping () -> Void) {
        self.onCapture = onCapture
        self.onCancel = onCancel
    }

    func beginCapture() {
        guard selectionWindowController == nil else { return }

        hideAppWindowsForSelection()

        guard let screen = currentMouseScreen else {
            restoreWindows()
            onCancel()
            return
        }

        let controller = SelectionOverlayWindowController(screen: screen) { [weak self] screenRect, selectedScreen in
            Task { @MainActor [weak self] in
                self?.selectionWindowController = nil
                await self?.finishCapture(screenRect: screenRect, on: selectedScreen)
            }
        } onCancel: { [weak self] in
            Task { @MainActor [weak self] in
                self?.selectionWindowController = nil
                self?.restoreWindows()
                self?.onCancel()
            }
        }
        selectionWindowController = controller
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private func hideAppWindowsForSelection() {
        hiddenWindowStates = NSApp.windows
            .filter { $0.isVisible }
            .map { WindowVisibilityState(window: $0, alphaValue: $0.alphaValue, ignoresMouseEvents: $0.ignoresMouseEvents) }

        for state in hiddenWindowStates {
            state.window.alphaValue = 0
            state.window.ignoresMouseEvents = true
        }
    }

    private func restoreWindows() {
        for state in hiddenWindowStates {
            state.window.alphaValue = state.alphaValue
            state.window.ignoresMouseEvents = state.ignoresMouseEvents
        }
        hiddenWindowStates.removeAll()
    }

    private func keepAppWindowsHiddenAfterCapture() {
        for state in hiddenWindowStates {
            state.window.orderOut(nil)
            state.window.alphaValue = state.alphaValue
            state.window.ignoresMouseEvents = state.ignoresMouseEvents
        }
        hiddenWindowStates.removeAll()
    }

    private var currentMouseScreen: NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) ?? NSScreen.main
    }

    private func finishCapture(screenRect: CGRect, on screen: NSScreen) async {
        guard let result = captureImage(in: screenRect, on: screen) else {
            restoreWindows()
            onCancel()
            return
        }

        keepAppWindowsHiddenAfterCapture()
        onCapture(result.image, result.originalRect)
    }

    private func captureImage(in screenRect: CGRect, on screen: NSScreen) -> (image: NSImage, originalRect: CGRect)? {
        guard let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let fullImage = CGDisplayCreateImage(displayID)
        else {
            return nil
        }

        let displayBounds = CGDisplayBounds(displayID)
        let scaleX = CGFloat(fullImage.width) / max(displayBounds.width, 1)
        let scaleY = CGFloat(fullImage.height) / max(displayBounds.height, 1)
        let left = Int(floor((screenRect.minX - displayBounds.minX) * scaleX))
        let top = Int(floor((displayBounds.maxY - screenRect.maxY) * scaleY))
        let right = Int(ceil((screenRect.maxX - displayBounds.minX) * scaleX))
        let bottom = Int(ceil((displayBounds.maxY - screenRect.minY) * scaleY))
        let pixelOriginX = left
        let pixelOriginY = top
        let pixelWidth = right - left
        let pixelHeight = bottom - top
        let unclippedPixelRect = CGRect(x: pixelOriginX, y: pixelOriginY, width: pixelWidth, height: pixelHeight)
        let pixelRect = unclippedPixelRect.intersection(CGRect(x: 0, y: 0, width: fullImage.width, height: fullImage.height))

        AppLog.capture.info(
            "capture crop screenRect=\(NSStringFromRect(screenRect), privacy: .public) screenFrame=\(NSStringFromRect(screen.frame), privacy: .public) displayBounds=\(NSStringFromRect(displayBounds), privacy: .public) image=\(fullImage.width, privacy: .public)x\(fullImage.height, privacy: .public) pixelRect=\(NSStringFromRect(pixelRect), privacy: .public)"
        )

        guard let cropped = fullImage.cropping(to: pixelRect), pixelRect.width > 1, pixelRect.height > 1 else {
            return nil
        }

        return (
            NSImage(cgImage: cropped, size: screenRect.size),
            screenRect
        )
    }
}

private struct WindowVisibilityState {
    let window: NSWindow
    let alphaValue: CGFloat
    let ignoresMouseEvents: Bool
}

enum DockPlacement {
    case bottom
    case top
    case trailing
    case leading
}

struct CaptureWindowLayout {
    let placement: DockPlacement
    let imageSize: CGSize
    let dockSize: CGSize
    let gap: CGFloat
    let windowFrame: CGRect
}

enum CaptureLayoutFactory {
    static func reviewLayout(for capture: CaptureAsset) -> CaptureWindowLayout {
        layout(for: capture, dockSize: CGSize(width: 492, height: 62))
    }

    static func pinnedLayout(for capture: CaptureAsset) -> CaptureWindowLayout {
        layout(for: capture, dockSize: CGSize(width: 432, height: 62))
    }

    private static func layout(for capture: CaptureAsset, dockSize: CGSize) -> CaptureWindowLayout {
        let imageSize = capture.screenRect?.cgRect.size ?? capture.imageSize
        let imageRect = capture.screenRect?.cgRect ?? CGRect(origin: CGPoint(x: 180, y: 180), size: imageSize)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: imageRect.midX, y: imageRect.midY)) }) ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? imageRect.insetBy(dx: -80, dy: -80)
        let gap: CGFloat = 12
        let verticalRequired = dockSize.height + gap
        let horizontalRequired = dockSize.width + gap
        let candidates: [CaptureWindowLayout] = [
            CaptureWindowLayout(
                placement: .bottom,
                imageSize: imageSize,
                dockSize: dockSize,
                gap: gap,
                windowFrame: CGRect(
                    x: imageRect.minX,
                    y: imageRect.minY - verticalRequired,
                    width: max(imageRect.width, dockSize.width),
                    height: imageRect.height + verticalRequired
                )
            ),
            CaptureWindowLayout(
                placement: .top,
                imageSize: imageSize,
                dockSize: dockSize,
                gap: gap,
                windowFrame: CGRect(
                    x: imageRect.minX,
                    y: imageRect.minY,
                    width: max(imageRect.width, dockSize.width),
                    height: imageRect.height + verticalRequired
                )
            ),
            CaptureWindowLayout(
                placement: .trailing,
                imageSize: imageSize,
                dockSize: dockSize,
                gap: gap,
                windowFrame: CGRect(
                    x: imageRect.minX,
                    y: imageRect.minY,
                    width: imageRect.width + horizontalRequired,
                    height: max(imageRect.height, dockSize.height)
                )
            ),
            CaptureWindowLayout(
                placement: .leading,
                imageSize: imageSize,
                dockSize: dockSize,
                gap: gap,
                windowFrame: CGRect(
                    x: imageRect.minX - horizontalRequired,
                    y: imageRect.minY,
                    width: imageRect.width + horizontalRequired,
                    height: max(imageRect.height, dockSize.height)
                )
            )
        ]

        if let fullyVisible = candidates.first(where: { visibleFrame.contains($0.windowFrame) }) {
            return fullyVisible
        }

        return candidates.max { lhs, rhs in
            lhs.windowFrame.intersection(visibleFrame).area < rhs.windowFrame.intersection(visibleFrame).area
        } ?? candidates[0]
    }
}

private extension CGRect {
    var area: CGFloat {
        guard !isNull, !isEmpty else { return 0 }
        return width * height
    }
}

final class SelectionOverlayWindowController: NSWindowController {
    init(screen: NSScreen, onSelection: @escaping (CGRect, NSScreen) -> Void, onCancel: @escaping () -> Void) {
        let window = InteractiveBorderlessWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.ignoresMouseEvents = false

        let overlayView = SelectionOverlayView(frame: CGRect(origin: .zero, size: screen.frame.size), screen: screen, onSelection: onSelection, onCancel: onCancel)
        window.contentView = overlayView
        super.init(window: window)
        window.makeFirstResponder(overlayView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private final class SelectionOverlayView: NSView {
    private let screen: NSScreen
    private let onSelection: (CGRect, NSScreen) -> Void
    private let onCancel: () -> Void

    private var startPoint: CGPoint?
    private var currentPoint: CGPoint?
    private var startScreenPoint: CGPoint?
    private var currentScreenPoint: CGPoint?

    init(frame frameRect: CGRect, screen: NSScreen, onSelection: @escaping (CGRect, NSScreen) -> Void, onCancel: @escaping () -> Void) {
        self.screen = screen
        self.onSelection = onSelection
        self.onCancel = onCancel
        super.init(frame: frameRect)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.22).setFill()
        dirtyRect.fill()

        guard let selectionRect else { return }

        NSGraphicsContext.current?.cgContext.saveGState()
        NSColor.clear.setFill()
        selectionRect.fill(using: .clear)
        NSGraphicsContext.current?.cgContext.restoreGState()

        NSColor.systemBlue.setStroke()
        let path = NSBezierPath(rect: selectionRect)
        path.lineWidth = 2
        path.stroke()

        for handlePoint in handlePoints(for: selectionRect) {
            let handleRect = CGRect(x: handlePoint.x - 4, y: handlePoint.y - 4, width: 8, height: 8)
            let circle = NSBezierPath(ovalIn: handleRect)
            NSColor.white.setFill()
            circle.fill()
            NSColor.systemBlue.setStroke()
            circle.lineWidth = 1.5
            circle.stroke()
        }

        drawSizeBadge(for: selectionRect)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        startPoint = point
        currentPoint = point
        startScreenPoint = NSEvent.mouseLocation
        currentScreenPoint = startScreenPoint
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        currentPoint = convert(event.locationInWindow, from: nil)
        currentScreenPoint = NSEvent.mouseLocation
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        currentPoint = convert(event.locationInWindow, from: nil)
        defer {
            startPoint = nil
            currentPoint = nil
            startScreenPoint = nil
            currentScreenPoint = nil
            needsDisplay = true
        }

        guard let selectionRect, selectionRect.width > 4, selectionRect.height > 4,
              let screenSelectionRect
        else { return }
        window?.orderOut(nil)
        let screenRect = roundedScreenRect(fromScreenRect: screenSelectionRect)
        AppLog.capture.info(
            "selection local=\(NSStringFromRect(selectionRect), privacy: .public) screen=\(NSStringFromRect(screenRect), privacy: .public)"
        )
        DispatchQueue.main.async {
            self.onSelection(screenRect, self.screen)
        }
    }

    private var screenSelectionRect: CGRect? {
        guard let startScreenPoint, let currentScreenPoint else { return nil }
        return CGRect(
            x: min(startScreenPoint.x, currentScreenPoint.x),
            y: min(startScreenPoint.y, currentScreenPoint.y),
            width: abs(currentScreenPoint.x - startScreenPoint.x),
            height: abs(currentScreenPoint.y - startScreenPoint.y)
        )
    }

    private func roundedScreenRect(fromScreenRect screenRect: CGRect) -> CGRect {
        CGRect(
            x: round(screenRect.minX),
            y: round(screenRect.minY),
            width: round(screenRect.width),
            height: round(screenRect.height)
        )
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            window?.orderOut(nil)
            onCancel()
        } else {
            super.keyDown(with: event)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        window?.orderOut(nil)
        onCancel()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    private var selectionRect: CGRect? {
        guard let startPoint, let currentPoint else { return nil }
        return CGRect(
            x: min(startPoint.x, currentPoint.x),
            y: min(startPoint.y, currentPoint.y),
            width: abs(currentPoint.x - startPoint.x),
            height: abs(currentPoint.y - startPoint.y)
        )
    }

    private func handlePoints(for rect: CGRect) -> [CGPoint] {
        [
            CGPoint(x: rect.minX, y: rect.minY),
            CGPoint(x: rect.midX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.minX, y: rect.midY),
            CGPoint(x: rect.maxX, y: rect.midY),
            CGPoint(x: rect.minX, y: rect.maxY),
            CGPoint(x: rect.midX, y: rect.maxY),
            CGPoint(x: rect.maxX, y: rect.maxY),
        ]
    }

    private func drawSizeBadge(for rect: CGRect) {
        let badgeText = "\(Int(rect.width.rounded())) × \(Int(rect.height.rounded())) pt"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let textSize = badgeText.size(withAttributes: attributes)
        let badgeRect = CGRect(
            x: rect.minX,
            y: min(bounds.maxY - 34, rect.maxY + 10),
            width: textSize.width + 20,
            height: 24
        )
        let badgePath = NSBezierPath(roundedRect: badgeRect, xRadius: 12, yRadius: 12)
        NSColor.black.withAlphaComponent(0.78).setFill()
        badgePath.fill()
        badgeText.draw(
            at: CGPoint(x: badgeRect.minX + 10, y: badgeRect.minY + 5),
            withAttributes: attributes
        )
    }
}

@MainActor
final class CaptureReviewWindowManager {
    private weak var appModel: AppModel?
    private var windows: [UUID: NSWindowController] = [:]

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    func show(captureID: UUID) {
        if let existing = windows[captureID] {
            existing.showWindow(nil)
            existing.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        guard let appModel else { return }
        let controller = CaptureReviewWindowController(appModel: appModel, captureID: captureID) { [weak self] in
            self?.windows[captureID] = nil
        }
        windows[captureID] = controller
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close(captureID: UUID) {
        guard let controller = windows[captureID] else { return }
        controller.close()
        windows[captureID] = nil
    }
}

final class CaptureReviewWindowController: NSWindowController, NSWindowDelegate {
    private let onClose: () -> Void

    init(appModel: AppModel, captureID: UUID, onClose: @escaping () -> Void) {
        self.onClose = onClose
        let capture = appModel.capture(for: captureID)
        let layout = capture.map(CaptureLayoutFactory.reviewLayout) ?? CaptureWindowLayout(
            placement: .bottom,
            imageSize: CGSize(width: 900, height: 640),
            dockSize: CGSize(width: 492, height: 62),
            gap: 12,
            windowFrame: CGRect(x: 220, y: 180, width: 900, height: 714)
        )
        let window = InteractiveBorderlessWindow(
            contentRect: layout.windowFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .floating
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.setFrame(layout.windowFrame, display: false)

        let hosting = TransparentHostingView(rootView: CaptureReviewView(appModel: appModel, captureID: captureID, layout: layout))
        window.contentView = hosting
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
    }
}

@MainActor
final class PinnedWindowManager {
    private weak var appModel: AppModel?
    private var windows: [UUID: PinnedCaptureWindowsController] = [:]
    private var retiredControllers: [PinnedCaptureWindowsController] = []

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    func show(captureID: UUID) {
        if let existing = windows[captureID] {
            AppLog.pinning.info("Pinned window already exists for capture \(captureID.uuidString, privacy: .public)")
            existing.show()
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        guard let appModel else { return }
        AppLog.pinning.info("Creating pinned window for capture \(captureID.uuidString, privacy: .public)")
        let controller = PinnedCaptureWindowsController(appModel: appModel, captureID: captureID) { [weak self] in
            self?.windows[captureID] = nil
        }
        windows[captureID] = controller
        controller.show()
        AppLog.pinning.info("Pinned window shown for capture \(captureID.uuidString, privacy: .public)")
        NSApp.activate(ignoringOtherApps: true)
    }

    func close(captureID: UUID) {
        guard let controller = windows[captureID] else { return }
        AppLog.pinning.info("Pinned window close requested for capture \(captureID.uuidString, privacy: .public)")
        // macOS 14.5 can crash while tearing down SwiftUI-hosted borderless
        // windows from a toolbar click. Retire hidden controllers for the
        // process lifetime instead of releasing them on the same run loop.
        retiredControllers.append(controller)
        controller.close {
            self.windows[captureID] = nil
        }
    }
}

@MainActor
final class PinnedCaptureWindowsController: NSObject, NSWindowDelegate {
    private let onClose: () -> Void
    private let layout: CaptureWindowLayout
    private let imageFrame: CGRect
    private let captureID: UUID
    private weak var appModel: AppModel?
    private let preferences = PinnedOverlayPreferences()
    private var imageWindow: InteractiveBorderlessWindow?
    private var toolbarWindow: InteractiveBorderlessWindow?
    private var glowWindow: InteractiveBorderlessWindow?
    private var imageHostingView: TransparentHostingView<AnyView>?
    private var toolbarHostingView: TransparentHostingView<AnyView>?
    private var glowView: PinnedGlowNSView?
    private var cancellables: Set<AnyCancellable> = []
    private var isClosing = false

    init(appModel: AppModel, captureID: UUID, onClose: @escaping () -> Void) {
        self.onClose = onClose
        self.captureID = captureID
        self.appModel = appModel
        AppLog.pinning.info("Pinned window init begin for capture \(captureID.uuidString, privacy: .public)")
        let capture = appModel.capture(for: captureID)
        AppLog.pinning.info("Pinned window fetched capture for \(captureID.uuidString, privacy: .public)")
        let layout = capture.map(CaptureLayoutFactory.pinnedLayout) ?? CaptureWindowLayout(
            placement: .bottom,
            imageSize: CGSize(width: 760, height: 520),
            dockSize: CGSize(width: 432, height: 62),
            gap: 12,
            windowFrame: CGRect(x: 160, y: 160, width: 760, height: 594)
        )
        self.layout = layout
        AppLog.pinning.info("Pinned window layout computed for \(captureID.uuidString, privacy: .public)")
        self.imageFrame = capture?.screenRect?.cgRect ?? CGRect(origin: CGPoint(x: 160, y: 160), size: layout.imageSize)
        super.init()

        let imageWindow = InteractiveBorderlessWindow(
            contentRect: self.imageFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        AppLog.pinning.info("Pinned window instance created for \(captureID.uuidString, privacy: .public)")
        imageWindow.level = .floating
        imageWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        imageWindow.backgroundColor = .clear
        imageWindow.isOpaque = false
        imageWindow.hasShadow = false
        imageWindow.animationBehavior = .none
        imageWindow.setFrame(self.imageFrame, display: false)
        imageWindow.delegate = self
        AppLog.pinning.info(
            "Pinned window init capture=\(captureID.uuidString, privacy: .public) imageFrame=\(NSStringFromRect(self.imageFrame), privacy: .public) expandedFrame=\(NSStringFromRect(self.expandedFrame), privacy: .public)"
        )

        let hosting = TransparentHostingView(rootView: AnyView(EmptyView()))
        AppLog.pinning.info("Pinned window hosting view created for \(captureID.uuidString, privacy: .public)")
        imageWindow.contentView = hosting
        self.imageWindow = imageWindow
        self.imageHostingView = hosting

        hosting.rootView = AnyView(
            PinnedImageView(
                appModel: appModel,
                captureID: captureID,
                preferences: preferences,
                onShowToolbar: { [weak self] in
                    self?.showToolbar()
                },
                onImageDrag: { [weak self] frame in
                    self?.updateAttachedWindows(for: frame)
                }
            )
        )
        AppLog.pinning.info("Pinned window rootView assigned for \(captureID.uuidString, privacy: .public)")

        preferences.$glowEnabled
            .receive(on: RunLoop.main)
            .sink { [weak self] isEnabled in
                self?.setGlowVisible(isEnabled)
            }
            .store(in: &cancellables)
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === imageWindow {
            AppLog.pinning.info("Pinned window will close")
            guard !isClosing else { return }
            isClosing = true
            hideToolbar()
            DispatchQueue.main.async { [onClose] in
                onClose()
            }
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard notification.object as? NSWindow === imageWindow else { return }
        repositionToolbarIfNeeded()
    }

    func show() {
        setGlowVisible(preferences.glowEnabled)
        imageWindow?.makeKeyAndOrderFront(nil)
        if let glowWindow, let imageWindow {
            glowWindow.order(.below, relativeTo: imageWindow.windowNumber)
        }
    }

    func close(completion: @escaping () -> Void) {
        guard !isClosing else {
            completion()
            return
        }
        isClosing = true

        imageWindow?.ignoresMouseEvents = true
        toolbarWindow?.ignoresMouseEvents = true
        glowWindow?.ignoresMouseEvents = true
        imageWindow?.orderOut(nil)
        toolbarWindow?.orderOut(nil)
        glowWindow?.orderOut(nil)
        completion()
    }

    private var expandedFrame: CGRect {
        layout.windowFrame
    }

    private func showToolbar() {
        guard let appModel, let imageWindow else { return }

        if let toolbarWindow {
            toolbarWindow.makeKeyAndOrderFront(nil)
            repositionToolbarIfNeeded()
            return
        }

        let toolbarFrame = resolvedToolbarFrame(for: imageWindow.frame)
        let window = InteractiveBorderlessWindow(
            contentRect: toolbarFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.animationBehavior = .none

        let hosting = TransparentHostingView(
            rootView: AnyView(
                PinnedToolbarView(
                    appModel: appModel,
                    captureID: captureID,
                    preferences: preferences,
                    onHideToolbar: { [weak self] in
                        self?.hideToolbar()
                    }
                )
            )
        )
        window.contentView = hosting
        toolbarWindow = window
        toolbarHostingView = hosting
        window.makeKeyAndOrderFront(nil)
    }

    private func hideToolbar() {
        toolbarWindow?.orderOut(nil)
    }

    private func repositionToolbarIfNeeded() {
        guard let toolbarWindow, let imageWindow else { return }
        let target = resolvedToolbarFrame(for: imageWindow.frame)
        toolbarWindow.setFrame(target, display: false, animate: false)
    }

    private func updateAttachedWindows(for imageFrame: CGRect) {
        if let toolbarWindow, toolbarWindow.isVisible {
            toolbarWindow.setFrame(resolvedToolbarFrame(for: imageFrame), display: false, animate: false)
        }

        if let glowWindow {
            glowWindow.setFrame(glowFrame(for: imageFrame), display: false, animate: false)
            glowView?.needsDisplay = true
        }
    }

    private func setGlowVisible(_ isVisible: Bool) {
        guard let imageWindow else { return }

        if isVisible {
            if glowWindow == nil {
                let frame = glowFrame(for: imageWindow.frame)
                let window = InteractiveBorderlessWindow(
                    contentRect: frame,
                    styleMask: [.borderless],
                    backing: .buffered,
                    defer: false
                )
                window.level = .floating
                window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                window.backgroundColor = .clear
                window.isOpaque = false
                window.hasShadow = false
                window.ignoresMouseEvents = true
                window.animationBehavior = .none

                let glowView = PinnedGlowNSView(frame: CGRect(origin: .zero, size: frame.size))
                window.contentView = glowView
                self.glowWindow = window
                self.glowView = glowView
            }

            glowWindow?.setFrame(glowFrame(for: imageWindow.frame), display: false, animate: false)
            glowWindow?.orderFront(nil)
            glowWindow?.order(.below, relativeTo: imageWindow.windowNumber)
        } else {
            glowWindow?.orderOut(nil)
        }
    }

    private func glowFrame(for imageFrame: CGRect) -> CGRect {
        imageFrame.insetBy(dx: -PinnedGlowNSView.outset, dy: -PinnedGlowNSView.outset).integral
    }

    private func resolvedToolbarFrame(for imageFrame: CGRect) -> CGRect {
        let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: imageFrame.midX, y: imageFrame.midY)) }) ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? imageFrame.insetBy(dx: -120, dy: -120)
        let dockSize = layout.dockSize
        let gap = layout.gap

        let candidates = [
            CGRect(
                x: imageFrame.midX - dockSize.width / 2,
                y: imageFrame.minY - gap - dockSize.height,
                width: dockSize.width,
                height: dockSize.height
            ),
            CGRect(
                x: imageFrame.midX - dockSize.width / 2,
                y: imageFrame.maxY + gap,
                width: dockSize.width,
                height: dockSize.height
            ),
            CGRect(
                x: imageFrame.maxX + gap,
                y: imageFrame.midY - dockSize.height / 2,
                width: dockSize.width,
                height: dockSize.height
            ),
            CGRect(
                x: imageFrame.minX - gap - dockSize.width,
                y: imageFrame.midY - dockSize.height / 2,
                width: dockSize.width,
                height: dockSize.height
            )
        ]

        if let fullyVisible = candidates.first(where: { visibleFrame.contains($0) }) {
            return fullyVisible.integral
        }

        return clamp(candidates[0], inside: visibleFrame).integral
    }

    private func clamp(_ frame: CGRect, inside visibleFrame: CGRect) -> CGRect {
        CGRect(
            x: min(max(frame.minX, visibleFrame.minX), visibleFrame.maxX - frame.width),
            y: min(max(frame.minY, visibleFrame.minY), visibleFrame.maxY - frame.height),
            width: frame.width,
            height: frame.height
        )
    }
}

final class PinnedGlowNSView: NSView {
    static let outset: CGFloat = 50

    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)

        let imageRect = bounds.insetBy(dx: Self.outset, dy: Self.outset)
        let path = CGPath(rect: imageRect, transform: nil)

        context.saveGState()
        context.addRect(bounds)
        context.addPath(path)
        context.clip(using: .evenOdd)

        context.setShadow(offset: .zero, blur: 18, color: NSColor.systemBlue.withAlphaComponent(0.78).cgColor)
        context.addPath(path)
        context.setFillColor(NSColor.systemBlue.withAlphaComponent(0.52).cgColor)
        context.fillPath()

        context.setShadow(offset: .zero, blur: 8, color: NSColor.systemBlue.withAlphaComponent(0.58).cgColor)
        context.addPath(path)
        context.setStrokeColor(NSColor.systemBlue.withAlphaComponent(0.36).cgColor)
        context.setLineWidth(3)
        context.strokePath()
        context.restoreGState()
    }
}

@MainActor
final class CaptureChatPanelWindowManager {
    private weak var appModel: AppModel?
    private var windows: [UUID: NSWindowController] = [:]

    init(appModel: AppModel) {
        self.appModel = appModel
    }

    func show(captureID: UUID) {
        if let existing = windows[captureID] {
            existing.showWindow(nil)
            existing.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        guard let appModel, let capture = appModel.capture(for: captureID) else { return }
        let controller = CaptureChatPanelWindowController(appModel: appModel, capture: capture) { [weak self] in
            self?.windows[captureID] = nil
        }
        windows[captureID] = controller
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close(captureID: UUID) {
        guard let controller = windows[captureID] else { return }
        controller.close()
        windows[captureID] = nil
    }
}

final class CaptureChatPanelWindowController: NSWindowController, NSWindowDelegate {
    private let onClose: () -> Void

    init(appModel: AppModel, capture: CaptureAsset, onClose: @escaping () -> Void) {
        self.onClose = onClose
        let frame = Self.panelFrame(for: capture)
        let window = InteractiveBorderlessWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true

        let hosting = TransparentHostingView(
            rootView: CaptureChatPanelView(appModel: appModel, captureID: capture.id)
        )
        window.contentView = hosting
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
    }

    private static func panelFrame(for capture: CaptureAsset) -> CGRect {
        let imageRect = capture.screenRect?.cgRect ?? CGRect(x: 180, y: 180, width: 760, height: 520)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: imageRect.midX, y: imageRect.midY)) }) ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? imageRect.insetBy(dx: -120, dy: -120)
        let width: CGFloat = 360
        let height = min(max(imageRect.height, 320), 520)
        let gap: CGFloat = 14

        let x: CGFloat
        if visibleFrame.maxX - imageRect.maxX >= width + gap {
            x = imageRect.maxX + gap
        } else {
            x = max(visibleFrame.minX, imageRect.minX - width - gap)
        }

        let y = min(max(imageRect.maxY - height, visibleFrame.minY), visibleFrame.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

final class InteractiveBorderlessWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown:
            // The screenshot and toolbar are separate borderless windows. When the
            // other one is key, AppKit can otherwise consume the first click just
            // to activate this window, which makes toolbar buttons feel like they
            // need a double-click.
            makeKey()
            orderFront(nil)
        default:
            break
        }
        super.sendEvent(event)
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

final class TransparentHostingView<Content: View>: NSHostingView<Content> {
    override var isOpaque: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    required init(rootView: Content) {
        super.init(rootView: rootView)
        configureTransparency()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        configureTransparency()
    }

    private func configureTransparency() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }
}
