import AppKit
import SunshotCore
import SunshotPlatform
import SwiftUI

/// Sunshot ▸ Settings… (⌘,): General and About tabs. Values are written to UserDefaults as they change.
struct SettingsView: View {
    @Bindable var controller: DocumentController
    let hotkey: GlobalCaptureHotkey
    let updates: UpdateChecker

    var body: some View {
        TabView {
            Tab(UIStrings.generalTab, systemImage: "gearshape") {
                GeneralSettingsView(controller: controller, hotkey: hotkey)
            }
            Tab(UIStrings.aboutTab, systemImage: "info.circle") {
                AboutSettingsView(controller: controller, updates: updates)
            }
        }
        // A fixed height that fits small screens: the General form scrolls inside it.
        .frame(width: 560, height: 640)
        .navigationTitle(UIStrings.settingsTitle)
    }
}

/// Settings ▸ General.
struct GeneralSettingsView: View {
    @Bindable var controller: DocumentController
    let hotkey: GlobalCaptureHotkey

    var body: some View {
        Form {
            Picker(UIStrings.appearance, selection: $controller.settings.appearance) {
                ForEach(AppearanceSetting.allCases, id: \.self) { Text(UIStrings.appearanceName($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel(UIStrings.appearance)

            FilenameFormatField(controller: controller)

            LabeledContent(UIStrings.exportFolder) {
                HStack {
                    Text(controller.settings.exportFolder?.path ?? UIStrings.exportFolderNone)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(Color(nsColor: SunshotPalette.secondaryText))
                        .accessibilityLabel(
                            "\(UIStrings.exportFolder): \(controller.settings.exportFolder?.path ?? UIStrings.exportFolderNone)"
                        )
                    Spacer()
                    Button(UIStrings.choose) { chooseFolder() }
                        .accessibilityLabel("\(UIStrings.choose) \(UIStrings.exportFolder)")
                    Button(UIStrings.clear) { controller.settings.exportFolder = nil }
                        .disabled(controller.settings.exportFolder == nil)
                        .accessibilityLabel("\(UIStrings.clear) \(UIStrings.exportFolder)")
                }
            }

            Toggle(UIStrings.confirmReset, isOn: $controller.settings.confirmReset)

            Toggle(isOn: $controller.settings.askToSaveOnClose) {
                Text(UIStrings.askToSaveSetting)
                Text(UIStrings.askToSaveSettingHint)
            }

            Section(UIStrings.menuBarSection) {
                Toggle(isOn: $controller.settings.showsMenuBarIcon) {
                    Text(UIStrings.showMenuBarIconSetting)
                    Text(UIStrings.showMenuBarIconHint)
                }
                LaunchAtLoginSetting()
                Toggle(isOn: $controller.settings.opensStudioAtLaunch) {
                    Text(UIStrings.studioAtLaunchSetting)
                    Text(UIStrings.studioAtLaunchHint)
                }
                .disabled(!controller.settings.showsMenuBarIcon)
                GlobalCaptureSettings(controller: controller, hotkey: hotkey)
                DefaultStyleSetting(controller: controller)
                Toggle(isOn: $controller.settings.styleSystemScreenshots) {
                    Text(UIStrings.styleSystemScreenshotsSetting)
                    Text(UIStrings.styleSystemScreenshotsHint)
                }
                Toggle(isOn: $controller.settings.annotateOnOpen) {
                    Text(UIStrings.annotateOnOpenSetting)
                    Text(UIStrings.annotateOnOpenHint)
                }
            }

            Picker(UIStrings.defaultTemplate, selection: $controller.defaultTemplateID) {
                ForEach(controller.model.templates.templates) { Text($0.name).tag($0.id) }
            }
            .disabled(controller.model.templates.templates.isEmpty)

            Toggle(UIStrings.suggestDeviceSetting, isOn: $controller.settings.suggestDevice)

            Toggle(UIStrings.autoBackdropSetting, isOn: $controller.settings.autoBackdropOnImport)
        }
        .formStyle(.grouped)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = controller.settings.exportFolder
        guard panel.runModal() == .OK, let url = panel.url else { return }
        controller.settings.exportFolder = url
    }
}

/// S16: whether a default style is saved (and when), with Clear. Saving happens in the studio.
struct DefaultStyleSetting: View {
    let controller: DocumentController

    var body: some View {
        LabeledContent {
            Button(UIStrings.clearDefaultStyle) { controller.clearQuickStyle() }
                .disabled(!controller.hasQuickStyle)
                .accessibilityLabel("\(UIStrings.clearDefaultStyle) \(UIStrings.defaultStyleSection)")
        } label: {
            Text(UIStrings.defaultStyleSection)
            Text(status)
            Text(UIStrings.defaultStyleHint)
        }
    }

    private var status: String {
        guard let style = controller.quickStyle else { return UIStrings.defaultStyleNone }
        return UIStrings.defaultStyleSaved(style.savedAt.formatted(date: .abbreviated, time: .shortened))
    }
}

/// Template field with a live preview of the resulting file name and a Reset button.
struct FilenameFormatField: View {
    @Bindable var controller: DocumentController

    var body: some View {
        let preview = FilenamePreview.preview(template: controller.settings.filenameTemplate, date: Date())
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField(UIStrings.filenameFormat, text: $controller.settings.filenameTemplate)
                    .accessibilityLabel(UIStrings.filenameFormat)
                Button(UIStrings.reset) { controller.settings.filenameTemplate = SunshotDefaults.filenameTemplate }
                    .accessibilityLabel(UIStrings.resetSection(UIStrings.filenameFormat))
            }
            Text(preview.name)
                .font(.callout.monospaced())
                .foregroundStyle(Color(nsColor: SunshotPalette.secondaryText))
                .textSelection(.enabled)
            if let warning = preview.warning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(Color(nsColor: SunshotPalette.primaryText))
            }
            Text(UIStrings.filenameTokensHint)
                .font(.caption)
                .foregroundStyle(Color(nsColor: SunshotPalette.secondaryText))
        }
    }
}

/// Settings ▸ Open Sunshot at login. Reads the system's state, so a login item removed in System Settings shows off.
struct LaunchAtLoginSetting: View {
    private let login = LaunchAtLogin()
    @State private var enabled = LaunchAtLogin().isEnabled
    @State private var status = LaunchAtLogin().status

    var body: some View {
        Toggle(
            isOn: Binding(
                get: { enabled },
                set: { newValue in
                    enabled = login.setEnabled(newValue)
                    status = login.status
                })
        ) {
            Text(UIStrings.launchAtLoginSetting)
            Text(status == .requiresApproval ? UIStrings.launchAtLoginApproval : UIStrings.launchAtLoginHint)
        }
        .onAppear {
            enabled = login.isEnabled
            status = login.status
        }
    }
}
