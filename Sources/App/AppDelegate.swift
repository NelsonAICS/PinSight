import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private weak var appModel: AppModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    @MainActor
    func attach(appModel: AppModel) {
        guard self.appModel !== appModel else { return }
        self.appModel = appModel
        appModel.registerGlobalCaptureHotKey()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !flag else { return true }
        appModel?.showMainWindow()
        return true
    }
}
