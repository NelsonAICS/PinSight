import SwiftUI

struct ContentView: View {
    @Bindable var appModel: AppModel

    var body: some View {
        NavigationSplitView {
            List(selection: $appModel.selectedSidebarItem) {
                Section("截图历史") {
                    ForEach(appModel.captures) { capture in
                        SidebarCaptureRow(capture: capture)
                            .tag(SidebarSelection.capture(capture.id))
                    }
                }

                Section("问答会话") {
                    ForEach(appModel.sessions) { session in
                        SidebarSessionRow(session: session)
                            .tag(SidebarSelection.session(session.id))
                    }
                }

                Section {
                    Label("设置", systemImage: "gearshape")
                        .tag(SidebarSelection.settings)
                }
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .top) {
                SidebarHeader(shortcut: appModel.settings.captureHotKey)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
            }
        } detail: {
            Group {
                switch appModel.selectedSidebarItem {
                case let .capture(id):
                    if let capture = appModel.captures.first(where: { $0.id == id }) {
                        CaptureWorkspaceView(appModel: appModel, capture: capture)
                    } else {
                        PlaceholderView(shortcut: appModel.settings.captureHotKey)
                    }
                case let .session(id):
                    if let session = appModel.sessions.first(where: { $0.id == id }) {
                        ChatWorkspaceView(appModel: appModel, session: session)
                    } else {
                        PlaceholderView(shortcut: appModel.settings.captureHotKey)
                    }
                case .settings:
                    SettingsView(appModel: appModel)
                case nil:
                    PlaceholderView(shortcut: appModel.settings.captureHotKey)
                }
            }
            .background(
                LinearGradient(
                    colors: [Color(nsColor: .windowBackgroundColor), Color(nsColor: .underPageBackgroundColor)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 2) {
                    Text("贴图识文")
                        .font(.headline)
                    Text("快捷截图 · OCR · 公式 · 桌面贴图")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    appModel.beginCapture()
                } label: {
                    Label("截图", systemImage: "camera.viewfinder")
                }
                .help("快捷键：\(appModel.settings.captureHotKey.displayName)")

                Button {
                    appModel.performOCRForSelection()
                } label: {
                    Label("识别", systemImage: "text.viewfinder")
                }
                .disabled(appModel.selectedCapture == nil)

                Button {
                    appModel.extractFormulaForSelection()
                } label: {
                    Label("公式", systemImage: "function")
                }
                .disabled(appModel.selectedCapture == nil)

                Button {
                    appModel.pinSelectedCapture()
                } label: {
                    Label("贴图", systemImage: "pin")
                }
                .disabled(appModel.selectedCapture == nil)

                Button {
                    appModel.exportSelectionAsMarkdown()
                } label: {
                    Label("导出", systemImage: "square.and.arrow.down")
                }
                .disabled(appModel.selectedCapture == nil)
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Circle()
                    .fill(appModel.isBusy ? Color.orange : Color.green)
                    .frame(width: 10, height: 10)
                Text(appModel.statusMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial)
        }
    }
}

private struct PlaceholderView: View {
    let shortcut: CaptureHotKey

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(.blue)
            Text("从一张截图开始")
                .font(.system(size: 30, weight: .bold))
            Text("按 \(shortcut.displayName)，或点击工具栏里的“截图”，开始新的截图工作流。")
                .foregroundStyle(.secondary)
            Text("支持 OCR、LaTeX 提取、桌面贴图和 AI 追问。")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SidebarHeader: View {
    let shortcut: CaptureHotKey

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("贴图识文")
                .font(.title2.bold())
            Text("\(shortcut.displayName) 快速截图")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct SidebarCaptureRow: View {
    let capture: CaptureAsset

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(capture.title)
                .font(.headline)
                .lineLimit(1)
            HStack(spacing: 8) {
                Label(DateFormatter.sidebarTimestamp.string(from: capture.createdAt), systemImage: "clock")
                Text("\(capture.pixelWidth)x\(capture.pixelHeight)")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

private struct SidebarSessionRow: View {
    let session: ChatSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(session.title)
                .lineLimit(1)
            Text("\(session.turns.count) 条消息")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
