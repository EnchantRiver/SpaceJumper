import Carbon.HIToolbox
import CoreGraphics
import Foundation
import SkyLightBridge

/// Switches desktops via macOS's native "Switch to Desktop 1" … "Switch to Desktop 9"
/// symbolic hotkeys on a single managed display.
public enum NativeDesktopShortcut {
    public struct MappingError: Error, Equatable, Sendable, CustomStringConvertible {
        public let message: String
        public var description: String { message }

        public init(_ message: String) {
            self.message = message
        }
    }

    /// Exact `CGEventFlags` required for native desktop shortcuts: standard Control only.
    public static let standardControlFlags: UInt64 = CGEventFlags.maskControl.rawValue

    /// Physical modifier flags that conflict with posting a standalone Control+digit shortcut.
    public static let conflictingModifierMask: UInt64 =
        CGEventFlags.maskShift.rawValue
        | CGEventFlags.maskAlternate.rawValue
        | CGEventFlags.maskCommand.rawValue
        | CGEventFlags.maskSecondaryFn.rawValue
        | CGEventFlags.maskHelp.rawValue
        | CGEventFlags.maskNumericPad.rawValue

    private static let switchTimeout: TimeInterval = 2.0
    private static let pollInterval: TimeInterval = 0.05
    public static let modifierReleaseTimeout: TimeInterval = 0.5
    public static let modifierReleasePollInterval: TimeInterval = 0.01

    /// Returns the desktop numbers (1…9) whose native macOS "Switch to Desktop N"
    /// shortcut is currently enabled, unambiguously mapped to exact Control + top-row digit,
    /// and matched by WindowServer.
    public static func availableNumbers() -> Set<Int> {
        guard ensureSkyLightLoaded() == nil else { return [] }
        let shortcuts = enabledSystemShortcuts()
        return availableNumbers(in: shortcuts) { id, keyCode, flags in
            SLBEventMatchesSymbolicHotKey(UInt16(keyCode), flags, id)
        }
    }

    /// Switches to `target` on `display` by posting one synthetic CGEvent pair to the
    /// enabled native `WorkspacesN` shortcut, then bounded-polling `display.current`.
    /// Returns `nil` on confirmed success, or a clear error message otherwise.
    public static func switchTo(_ target: UInt64, on display: DisplaySpaces) -> String? {
        if let loadError = ensureSkyLightLoaded() {
            return loadError
        }
        guard CGPreflightPostEventAccess() else {
            return "Native desktop shortcut switching needs Post Event access; no Space was changed."
        }

        _ = waitForConflictingModifiersToRelease()

        let managedDisplays = queryManagedDisplays()
        let number: Int
        switch desktopNumber(for: target, on: display, in: managedDisplays) {
        case .success(let resolved):
            number = resolved
        case .failure(let error):
            return error.message
        }

        let shortcuts = enabledSystemShortcuts()
        let shortcut: SystemShortcut
        switch matchingShortcut(forDesktop: number, in: shortcuts, eventMatches: { id, keyCode, flags in
            SLBEventMatchesSymbolicHotKey(UInt16(keyCode), flags, id)
        }) {
        case .success(let matched):
            shortcut = matched
        case .failure(let error):
            return error.message
        }

        if managedDisplays[0].current == target {
            return nil
        }

        let physicalFlags = CGEventSource.flagsState(.hidSystemState).rawValue
        if hasConflictingModifiers(physicalFlags) {
            return "Conflicting modifier keys are currently pressed; no Space was changed."
        }

        guard let source = CGEventSource(stateID: .privateState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(shortcut.keyCode), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(shortcut.keyCode), keyDown: false)
        else {
            return "Could not create keyboard events for ⌃\(number); no Space was changed."
        }

        let flags = CGEventFlags(rawValue: shortcut.flags)
        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)

        let deadline = Date().addingTimeInterval(switchTimeout)
        repeat {
            let currentDisplays = queryManagedDisplays()
            if currentDisplays.count == 1,
               currentDisplays[0].identifier == display.identifier,
               currentDisplays[0].current == target {
                return nil
            }
            Thread.sleep(forTimeInterval: pollInterval)
        } while Date() < deadline

        let finalDisplays = queryManagedDisplays()
        if finalDisplays.count == 1,
           finalDisplays[0].identifier == display.identifier,
           finalDisplays[0].current == target {
            return nil
        }

        let reported: String
        if finalDisplays.count == 1, finalDisplays[0].identifier == display.identifier {
            reported = String(finalDisplays[0].current)
        } else {
            reported = "unavailable"
        }
        return "WindowServer did not confirm Space \(target) on display \(display.identifier) after posting ⌃\(number) (it reports \(reported))."
    }

    // MARK: - Pure Mapping Helpers (Exposed for Tests)

    /// Top-row ANSI key code for desktop number 1…9, or `nil` outside 1…9.
    public static func digitKeyCode(for number: Int) -> Int? {
        guard (1...9).contains(number) else { return nil }
        return HotKeyBinding.digitKeyCodes[number - 1]
    }

    /// SkyLight symbolic hotkey name for desktop number 1…9, or `nil` outside 1…9.
    public static func shortcutName(forDesktop number: Int) -> String? {
        guard (1...9).contains(number) else { return nil }
        return "Workspaces\(number)"
    }

    /// Parses a SkyLight symbolic hotkey name like `"Workspaces1"`…`"Workspaces9"` into 1…9.
    public static func desktopNumber(forShortcutName name: String) -> Int? {
        let prefix = "Workspaces"
        guard name.hasPrefix(prefix) else { return nil }
        let suffix = String(name.dropFirst(prefix.count))
        guard let number = Int(suffix), (1...9).contains(number), String(number) == suffix else {
            return nil
        }
        return number
    }

    /// Resolves the 1-based Mission Control desktop index (excluding full-screen Spaces)
    /// for `target` on `display`, requiring a single managed display that matches `display`.
    public static func desktopNumber(
        for target: UInt64,
        on display: DisplaySpaces,
        in managedDisplays: [DisplaySpaces]
    ) -> Result<Int, MappingError> {
        guard !managedDisplays.isEmpty else {
            return .failure(MappingError("WindowServer did not report any managed displays; no Space was changed."))
        }
        guard managedDisplays.count == 1, let singleDisplay = managedDisplays.first else {
            return .failure(MappingError("Native desktop shortcuts only support a single managed display (found \(managedDisplays.count)); no Space was changed."))
        }
        guard singleDisplay.identifier == display.identifier else {
            return .failure(MappingError("Display \(display.identifier) does not match the single managed display \(singleDisplay.identifier); no Space was changed."))
        }
        guard let space = singleDisplay.spaces.first(where: { $0.id == target }) else {
            return .failure(MappingError("Space \(target) is no longer on display \(display.identifier); no Space was changed."))
        }
        guard space.isDesktop else {
            return .failure(MappingError("Space \(target) is a full-screen Space, not a desktop; no Space was changed."))
        }
        guard let number = SpaceNavigator.desktopNumber(of: target, in: singleDisplay.spaces) else {
            return .failure(MappingError("Could not determine the desktop number for Space \(target); no Space was changed."))
        }
        guard (1...9).contains(number) else {
            return .failure(MappingError("Desktop \(number) is outside the native desktop shortcut range 1–9; no Space was changed."))
        }
        return .success(number)
    }

    /// Returns whether `shortcut` is configured as exact standard Control + top-row digit `number`
    /// with SkyLight name `"Workspaces\(number)"`.
    public static func isExactStandardControlShortcut(_ shortcut: SystemShortcut, forDesktop number: Int) -> Bool {
        guard let expectedName = shortcutName(forDesktop: number),
              let expectedKeyCode = digitKeyCode(for: number)
        else { return false }
        return shortcut.identifier == expectedName
            && shortcut.keyCode == expectedKeyCode
            && shortcut.flags == standardControlFlags
    }

    /// Finds the unique enabled shortcut for desktop `number`, verifying exact Control + top-row digit,
    /// `eventMatches` confirmation, and no other enabled shortcut matching the same key/flags.
    public static func matchingShortcut(
        forDesktop number: Int,
        in shortcuts: [SystemShortcut],
        eventMatches: (Int32, Int, UInt64) -> Bool
    ) -> Result<SystemShortcut, MappingError> {
        guard let expectedName = shortcutName(forDesktop: number),
              let expectedKeyCode = digitKeyCode(for: number)
        else {
            return .failure(MappingError("Desktop \(number) is outside the native desktop shortcut range 1–9; no Space was changed."))
        }

        let namedMatches = shortcuts.filter { $0.identifier == expectedName }
        guard !namedMatches.isEmpty else {
            return .failure(MappingError("The macOS “Switch to Desktop \(number)” shortcut is not enabled; no Space was changed."))
        }
        guard namedMatches.count == 1, let candidate = namedMatches.first else {
            return .failure(MappingError("Multiple enabled macOS shortcuts claim “\(expectedName)”; refusing to post on ambiguity."))
        }
        guard isExactStandardControlShortcut(candidate, forDesktop: number) else {
            return .failure(MappingError("The macOS “Switch to Desktop \(number)” shortcut is not configured as standard ⌃\(number); no Space was changed."))
        }
        guard eventMatches(candidate.id, expectedKeyCode, standardControlFlags) else {
            return .failure(MappingError("WindowServer did not match ⌃\(number) to “Switch to Desktop \(number)”; no Space was changed."))
        }

        let conflictingMatches = shortcuts.filter {
            $0.id != candidate.id
                && $0.keyCode == expectedKeyCode
                && eventMatches($0.id, expectedKeyCode, standardControlFlags)
        }
        guard conflictingMatches.isEmpty else {
            return .failure(MappingError("⌃\(number) also triggers another enabled macOS shortcut; refusing to post on ambiguity."))
        }

        return .success(candidate)
    }

    /// Pure version of `availableNumbers()` over an injected shortcut list and matcher.
    public static func availableNumbers(
        in shortcuts: [SystemShortcut],
        eventMatches: (Int32, Int, UInt64) -> Bool
    ) -> Set<Int> {
        var result: Set<Int> = []
        for number in 1...9 {
            if case .success = matchingShortcut(forDesktop: number, in: shortcuts, eventMatches: eventMatches) {
                result.insert(number)
            }
        }
        return result
    }

    /// Returns whether `flags` contains any physical modifier that conflicts with ⌃+digit.
    public static func hasConflictingModifiers(_ flags: UInt64) -> Bool {
        (flags & conflictingModifierMask) != 0
    }

    /// Waits up to `timeout` on a background thread for conflicting physical modifiers
    /// to be released, returning `true` when clear or `false` if still held (or on main thread).
    @discardableResult
    public static func waitForConflictingModifiersToRelease(
        timeout: TimeInterval = modifierReleaseTimeout,
        pollInterval: TimeInterval = modifierReleasePollInterval,
        isMainThread: () -> Bool = { Thread.isMainThread },
        currentFlags: () -> UInt64 = { CGEventSource.flagsState(.hidSystemState).rawValue },
        now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        sleep: (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }
    ) -> Bool {
        if !hasConflictingModifiers(currentFlags()) {
            return true
        }
        guard !isMainThread(), timeout > 0 else {
            return false
        }
        let deadline = now() + timeout
        let interval = max(pollInterval, 0.001)
        while true {
            let remaining = deadline - now()
            guard remaining > 0 else {
                return !hasConflictingModifiers(currentFlags())
            }
            sleep(min(interval, remaining))
            if !hasConflictingModifiers(currentFlags()) {
                return true
            }
        }
    }

    // MARK: - Private SkyLight Helpers

    private static func ensureSkyLightLoaded() -> String? {
        var error: NSString?
        guard SLBLoad(&error) else {
            return (error as String?) ?? "SkyLight could not be loaded."
        }
        return nil
    }

    private static func queryManagedDisplays() -> [DisplaySpaces] {
        DisplaySpaces.parse((SLBCopyManagedDisplaySpaces() as? [[String: Any]]) ?? [])
    }

    private static func enabledSystemShortcuts() -> [SystemShortcut] {
        SLBCopyEnabledSymbolicHotKeys().compactMap { entry in
            guard let id = entry["id"]?.int32Value,
                  let keyCode = entry["keyCode"]?.intValue,
                  let flags = entry["flags"]?.uint64Value
            else { return nil }
            return SystemShortcut(id: id, keyCode: keyCode, flags: flags, identifier: SLBSymbolicHotKeyName(id))
        }
    }
}
