import SwiftUI

@main
struct PinSightApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appModel = AppModel.shared

    var body: some Scene {
        WindowGroup("贴图识文", id: "main") {
            ContentView(appModel: appModel)
                .frame(minWidth: 1200, minHeight: 760)
                .onAppear {
                    appDelegate.attach(appModel: appModel)
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建截图") {
                    appModel.beginCapture()
                }

                Button("新建会话") {
                    appModel.createSessionFromSelection()
                }
                .keyboardShortcut("n", modifiers: [.command, .option])
            }

            CommandMenu("贴图识文") {
                Button("贴到桌面") {
                    appModel.pinSelectedCapture()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("重新识别文字") {
                    appModel.performOCRForSelection()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Button("导出 Markdown") {
                    appModel.exportSelectionAsMarkdown()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView(appModel: appModel)
                .frame(width: 720, height: 520)
        }
    }
}
