import SwiftUI

struct SpaceJumperApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(model: model)
        }
    }
}

/// The desktop number in the menu bar, and the name of a full-screen Space
/// when that setting is on.
private struct MenuBarLabel: View {
    @ObservedObject var model: AppModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Image(nsImage: image)
            .accessibilityLabel(model.statusLine)
            #if DEBUG
            // `--show-settings` opens the Settings window at launch, for
            // screenshots and checks without clicking the menu.
            .task {
                guard CommandLine.arguments.contains("--show-settings") else { return }
                AppActivation.activate()
                openSettings()
                SettingsWindow.bringToFront()
            }
            #endif
    }

    /// The single number unless the labels of another mode are there.
    private var image: NSImage {
        if model.menuBarIndicator != .currentSpace, !model.menuBarLabels.isEmpty {
            return MenuBarTitleImage.make(labels: model.menuBarLabels, frame: model.menuBarFrame,
                                          shape: model.menuBarFrameShape)
        }
        return MenuBarTitleImage.make(model.menuBarTitle, name: model.menuBarShowsSpaceName ? model.spaceName : nil,
                                      frame: model.menuBarFrame, shape: model.menuBarFrameShape)
    }
}

private struct MenuContent: View {
    @ObservedObject var model: AppModel
    @Environment(\.openSettings) private var openSettings

    /// A state where `AppModel.attentionMessage` points at missing
    /// Accessibility access. The menu offers one short action for all of
    /// them instead of the model's sentence, which wraps to several lines
    /// in the narrow menu.
    private var accessMissing: Bool {
        model.missionControlNeedsAccess
            || model.swipesNeedAccess
            || model.forceTapNeedsAccess
            || (model.switchesOnActivation && model.inputNeedsAccess)
    }

    var body: some View {
        if let loadError = model.loadError {
            Text("Cannot switch Spaces: \(loadError)")
                .menuText(lines: 2)
        } else {
            Text(model.statusLine)
                .menuText(lines: 1)
        }
        // Checked in the model's order: without a working switch path its
        // own sentence is the one to show, whatever else is missing.
        if accessMissing, model.spaceSwitchingUnavailableReason == nil {
            // One row in place of the model's long permission message; it
            // opens the pane where the access is granted.
            Button("Review Space Access…") { model.openAccessibilitySettings() }
        } else if let message = model.attentionMessage {
            Text(message)
                .menuText(lines: 2)
        }
        Divider()

        // An app without a Dock icon opens its windows behind the active app
        // unless it activates itself first (`AppActivation`).
        Button("Settings…") {
            AppActivation.activate()
            openSettings()
            SettingsWindow.bringToFront()
        }
        .keyboardShortcut(",")
        Button("About SpaceJumper Local") { AboutPanel.show() }
        Button("Copy Diagnostics…") { DiagnosticsCopier.run(model: model) }
        Divider()

        Button("Quit SpaceJumper Local") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

private extension View {
    /// A status or warning line of the menu: at most `lines` of text inside
    /// the menu's own width, so a long message cannot stretch the native
    /// menu past about 260–300 pt.
    func menuText(lines: Int) -> some View {
        lineLimit(lines)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: 280, alignment: .leading)
    }
}

/// Makes SpaceJumper the active app before it shows a window. Since macOS 14
/// `NSApp.activate()` is a request that macOS can decline while another app is
/// active; the window then opened behind that app (seen with Ghostty), or in
/// front but dimmed, as an inactive app's window, until it was clicked.
/// `activate(from:options:)` with the frontmost app was accepted in a test
/// where `NSApp.activate()` was declined (macOS 27.0.1, 2026-10-28).
@MainActor
enum AppActivation {
    static func activate() {
        if let front = NSWorkspace.shared.frontmostApplication, front != NSRunningApplication.current {
            NSRunningApplication.current.activate(from: front, options: [])
        } else {
            NSApp.activate()
        }
    }
}

/// Orders the Settings window to the front in case the activation is declined
/// all the same (`AppActivation`).
@MainActor
enum SettingsWindow {
    static func bringToFront() {
        // `openSettings` creates the window on a later pass of the run loop.
        DispatchQueue.main.async {
            guard let window = NSApp.windows.first(where: {
                $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window"
            }) else { return }
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        }
    }
}

/// macOS's standard About panel: name, version and build from Info.plist,
/// the copyright line (`NSHumanReadableCopyright`), and a credit with the
/// README's description and a link to the original project. Brought to the front
/// like the Settings window (`SettingsWindow`).
@MainActor
enum AboutPanel {
    private static let repository = URL(string: "https://github.com/alberti42/SpaceJumper")!

    static func show() {
        AppActivation.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits()])
        // The panel is a plain NSPanel (macOS 27.0.1); the app's other windows
        // are status-bar windows and the SwiftUI Settings window.
        DispatchQueue.main.async {
            guard let panel = NSApp.windows.first(where: { type(of: $0) == NSPanel.self && $0.isVisible }) else { return }
            panel.makeKeyAndOrderFront(nil)
            panel.orderFrontRegardless()
        }
    }

    private static func credits() -> NSAttributedString {
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let description = "SpaceJumper Local is a local fork of SpaceJumper by Andrea Alberti. " +
            "It switches between Spaces without the slide animation, or with a slide as long as you choose.\n\n"
        let text = NSMutableAttributedString(
            string: description,
            attributes: [.font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: centered])
        text.append(NSAttributedString(
            string: "Original project: github.com/alberti42/SpaceJumper",
            attributes: [.font: font, .link: repository, .paragraphStyle: centered]))
        return text
    }
}
