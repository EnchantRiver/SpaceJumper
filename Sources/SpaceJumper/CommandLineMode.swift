import CoreGraphics
import Foundation
import SpaceJumperCore

/// Runs a command given on the command line and exits, for testing the switch
/// without hotkeys. Returns without doing anything if there is no command.
enum CommandLineMode {
    static func runIfRequested(_ arguments: [String]) {
        let command: Command
        switch Command.parse(arguments) {
        case .none: return
        case .invalid: fail(Command.usage)
        case .command(let parsed): command = parsed
        }

        let switcher: SpaceSwitcher
        do {
            switcher = try SpaceSwitcher()
        } catch {
            fail("\(error)")
        }
        switcher.usesNativeDesktopShortcuts = UserDefaults.standard.bool(forKey: "useNativeDesktopShortcuts")

        switch command {
        case .list:
            list(switcher)
        case .move(let direction):
            report(switcher.move(direction), switcher)
        case .desktop(let number):
            report(switcher.goToSpace(numbered: number), switcher)
        case .space(let space):
            guard let display = switcher.displays().first(where: { $0.spaces.contains { $0.id == space } }) else {
                fail("No display has Space \(space).")
            }
            guard switcher.switchTo(space, on: display) else {
                fail(switcher.lastSpaceSwitchingError ?? switcher.spaceSwitchingUnavailableReason ?? "Could not request the Space switch.")
            }
            report(space, switcher, onDisplay: display.identifier)
        case .app(let pid):
            guard let target = switcher.followActivation(ofProcess: pid) else {
                print("no switch: a window is on a current Space, or none is shown")
                exit(0)
            }
            report(target, switcher)
        }
        exit(0)
    }

    private static func list(_ switcher: SpaceSwitcher) {
        if switcher.usesMissionControlFallback {
            if switcher.usesNativeDesktopShortcuts {
                let numbers = NativeDesktopShortcut.availableNumbers().sorted()
                let numbersText = numbers.isEmpty
                    ? "none enabled"
                    : numbers.map { "⌃\($0)" }.joined(separator: ", ")
                let postText = CGPreflightPostEventAccess() ? "allowed" : "not allowed"
                print("switching: native desktop shortcuts (system desktop shortcuts: \(numbersText); event posting: \(postText))")
            } else {
                print("switching: Mission Control AX fallback (native trackpad swipes remain with macOS)")
            }
        }
        let active = switcher.activeDisplay()?.identifier
        for display in switcher.displays() {
            print("display \(display.identifier)\(display.identifier == active ? " (active)" : "")")
            for space in display.spaces {
                let number = SpaceNavigator.desktopNumber(of: space.id, in: display.spaces)
                let name = number.map { "desktop \($0)" } ?? "full screen"
                print("  \(space.id == display.current ? "*" : " ") \(space.id)\t\(name)")
            }
        }
        for prefix in ModifierPrefix.allCases {
            let clashes = switcher.clashes(with: HotKeyBinding.enabled(prefix: prefix, arrowKeys: true, desktopKeys: true))
            print("\(prefix.symbols): \(clashes.isEmpty ? "no clash with macOS shortcuts" : clashes.map(\.description).joined(separator: "; "))")
        }
    }

    /// Waits for the asynchronous operations, then prints what WindowServer reports.
    private static func report(_ target: UInt64?, _ switcher: SpaceSwitcher, onDisplay displayIdentifier: String? = nil) {
        guard let target else {
            fail(switcher.lastSpaceSwitchingError ?? switcher.spaceSwitchingUnavailableReason ?? "No Space in that direction or with that number.")
        }
        guard let targetDisplay = displayIdentifier
                ?? switcher.displays().first(where: { $0.spaces.contains { $0.id == target } })?.identifier else {
            fail("Space switch failed: no display currently contains requested Space \(target).")
        }

        let deadline = Date().addingTimeInterval(3)
        var current: UInt64?
        repeat {
            current = switcher.displays().first(where: { $0.identifier == targetDisplay })?.current
            if current == target {
                print("switched to \(target) on display \(targetDisplay); WindowServer reports \(current.map(String.init) ?? "nothing")")
                return
            }
            let remaining = deadline.timeIntervalSinceNow
            if remaining > 0 {
                RunLoop.current.run(until: Date().addingTimeInterval(min(0.05, remaining)))
            }
        } while Date() < deadline
        fail("Space switch failed: requested \(target) on display \(targetDisplay); WindowServer reports \(current.map(String.init) ?? "nothing").")
    }

    private static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}
