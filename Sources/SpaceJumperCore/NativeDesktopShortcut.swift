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

    /// Marker stored in `CGEventSource.userData` and `.eventSourceUserData` (`"SPJN"`).
    public static let eventSourceMarker: Int64 = 0x5350_4A4E
    public static let swipeSettleDelay: TimeInterval = 0.50
    public static let fastSwipeSettleDelay: TimeInterval = 0.0
    public static let fastSwipeRetryIntervals: [TimeInterval] = [0.09, 0.12, 0.18]
    public static let displayAnimationWaitTimeout: TimeInterval = 1.0
    public static let displayAnimationPollInterval: TimeInterval = 0.005
    public static let animationConfirmationWindow: TimeInterval = 0.60
    public static let swipeRetryInterval: TimeInterval = 0.13
    public static let swipeMaxPostAttempts: Int = 3
    public static let retryInterval: TimeInterval = 0.45
    public static let maxPostAttempts: Int = 2
    public static let keyEventInterval: TimeInterval = 0.006
    public static let switchTimeout: TimeInterval = 2.0
    public static let pollInterval: TimeInterval = 0.01
    public static let modifierReleaseTimeout: TimeInterval = 0.5
    public static let modifierReleasePollInterval: TimeInterval = 0.01

    public enum PlannedKeyEvent: Equatable, Sendable {
        case controlDown(flags: UInt64)
        case keyDown(keyCode: Int, flags: UInt64)
        case keyUp(keyCode: Int, flags: UInt64)
        case controlUp
    }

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

    /// Switches to `target` on `display` by posting one synthetic CGEvent sequence to the
    /// enabled native `WorkspacesN` shortcut, then bounded-polling `display.current`.
    /// Returns `nil` on confirmed success, or a clear error message otherwise.
    public static func switchTo(
        _ target: UInt64,
        on display: DisplaySpaces,
        afterSwipe: Bool = false,
        settleDelay: TimeInterval? = nil,
        suppressedEdgeBounce: Bool = false,
        isCancelled: @escaping @Sendable () -> Bool = { false }
    ) -> String? {
        if let loadError = ensureSkyLightLoaded() {
            return loadError
        }
        guard CGPreflightPostEventAccess() else {
            return "Native desktop shortcut switching needs Post Event access; no Space was changed."
        }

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

        let isDisplayAnimating: (() -> Bool)? = SLBHasManagedDisplayIsAnimating()
            ? { SLBManagedDisplayIsAnimating(display.identifier) }
            : nil

        let initialSpace = managedDisplays[0].current
        if initialSpace == target && !(isDisplayAnimating?() ?? false) {
            return nil
        }

        let initialDelay: TimeInterval
        let retryIntervals: [TimeInterval]?
        if afterSwipe && suppressedEdgeBounce {
            initialDelay = Self.fastSwipeSettleDelay
            retryIntervals = Self.fastSwipeRetryIntervals
        } else if afterSwipe {
            initialDelay = (isDisplayAnimating != nil)
                ? max(0, settleDelay ?? 0)
                : max(0, (settleDelay ?? 0) > 0 ? settleDelay! : Self.swipeSettleDelay)
            retryIntervals = nil
        } else {
            initialDelay = 0
            retryIntervals = nil
        }

        return executeSwitch(
            target: target,
            on: display,
            shortcutNumber: number,
            shortcut: shortcut,
            initialSpace: initialSpace,
            afterSwipe: afterSwipe,
            initialDelay: initialDelay,
            retryInterval: afterSwipe ? Self.swipeRetryInterval : Self.retryInterval,
            retryIntervals: retryIntervals,
            maxAttempts: afterSwipe ? Self.swipeMaxPostAttempts : Self.maxPostAttempts,
            isDisplayAnimating: isDisplayAnimating,
            isCancelled: isCancelled,
            currentDisplays: queryManagedDisplays,
            currentFlags: { CGEventSource.flagsState(.hidSystemState).rawValue },
            waitForModifiersToRelease: { waitForConflictingModifiersToRelease(isCancelled: isCancelled) },
            postShortcut: { postedShortcut, physicalFlags in
                postControlDigitShortcut(
                    keyCode: postedShortcut.keyCode,
                    flags: postedShortcut.flags,
                    physicalFlags: physicalFlags
                )
            },
            now: { ProcessInfo.processInfo.systemUptime },
            sleep: { Thread.sleep(forTimeInterval: $0) }
        )
    }

    // MARK: - Pure Event Planning & Orchestration Helpers (Exposed for Tests)

    /// Plans the ordered sequence of key/modifier events for posting a Control+digit shortcut.
    public static func planKeyEvents(keyCode: Int, flags: UInt64, physicalFlags: UInt64) -> [PlannedKeyEvent] {
        let controlAlreadyHeld = (physicalFlags & standardControlFlags) != 0
        if !controlAlreadyHeld {
            return [
                .controlDown(flags: flags),
                .keyDown(keyCode: keyCode, flags: flags),
                .keyUp(keyCode: keyCode, flags: flags),
                .controlUp,
            ]
        }
        return [
            .keyDown(keyCode: keyCode, flags: flags),
            .keyUp(keyCode: keyCode, flags: flags),
        ]
    }

    /// Injectable switch orchestrator supporting post-swipe settle delay, cancellation,
    /// modifier waiting, retry, and bounded WindowServer polling.
    public static func executeSwitch(
        target: UInt64,
        on display: DisplaySpaces,
        shortcutNumber: Int,
        shortcut: SystemShortcut,
        initialSpace: UInt64,
        afterSwipe: Bool,
        initialDelay: TimeInterval = swipeSettleDelay,
        retryInterval: TimeInterval = retryInterval,
        retryIntervals: [TimeInterval]? = nil,
        timeout: TimeInterval = switchTimeout,
        pollInterval: TimeInterval = pollInterval,
        maxAttempts: Int = maxPostAttempts,
        isDisplayAnimating: (() -> Bool)? = nil,
        animationWaitTimeout: TimeInterval = Self.displayAnimationWaitTimeout,
        animationPollInterval: TimeInterval = Self.displayAnimationPollInterval,
        animationConfirmationWindow: TimeInterval = Self.animationConfirmationWindow,
        isCancelled: () -> Bool = { false },
        currentDisplays: () -> [DisplaySpaces],
        currentFlags: () -> UInt64,
        waitForModifiersToRelease: () -> Bool = { true },
        postShortcut: (SystemShortcut, UInt64) -> Bool,
        now: () -> TimeInterval,
        sleep: (TimeInterval) -> Void
    ) -> String? {
        let totalStartTime = now()
        let stepInterval = max(pollInterval, 0.001)
        let animStepInterval = max(animationPollInterval, 0.001)
        let attempts = retryIntervals.map { $0.count + 1 } ?? max(1, maxAttempts)

        enum DisplayState {
            case targetReached
            case unchanged
            case changed(reported: String)
        }

        func inspect(_ displays: [DisplaySpaces], baseline: UInt64) -> DisplayState {
            if displays.count == 1 && displays[0].identifier == display.identifier {
                let current = displays[0].current
                if current == target {
                    return .targetReached
                }
                if current != baseline {
                    return .changed(reported: String(current))
                }
                return .unchanged
            }
            return .changed(reported: "unavailable")
        }

        let settleDeadline: TimeInterval? = (afterSwipe && initialDelay > 0) ? (now() + initialDelay) : nil
        let animationDeadline: TimeInterval? = (isDisplayAnimating != nil && animationWaitTimeout > 0) ? (now() + animationWaitTimeout) : nil
        var waitedForAnimation = false

        if settleDeadline != nil || animationDeadline != nil {
            while true {
                if isCancelled() {
                    return "Native desktop shortcut switch to Space \(target) was cancelled."
                }
                let animating = (isDisplayAnimating?() ?? false) && (animationDeadline.map { now() < $0 } ?? false)
                if animating {
                    waitedForAnimation = true
                }
                let settling = settleDeadline.map { now() < $0 } ?? false
                if !animating {
                    switch inspect(currentDisplays(), baseline: initialSpace) {
                    case .targetReached:
                        return nil
                    case .changed:
                        if !waitedForAnimation {
                            return "The active Space changed before ⌃\(shortcutNumber) was posted; no Space was changed."
                        }
                    case .unchanged:
                        break
                    }
                }
                if !animating && !settling {
                    break
                }
                let sleepDuration: TimeInterval
                if animating {
                    sleepDuration = min(animStepInterval, max(0, animationDeadline! - now()))
                } else {
                    sleepDuration = min(stepInterval, max(0, settleDeadline! - now()))
                }
                sleep(sleepDuration)
            }
        }

        let displaysAfterWait = currentDisplays()
        guard displaysAfterWait.count == 1 && displaysAfterWait[0].identifier == display.identifier else {
            return "The active Space changed before ⌃\(shortcutNumber) was posted; no Space was changed."
        }
        let currentAfterWait = displaysAfterWait[0].current
        if currentAfterWait == target {
            return nil
        }
        if !waitedForAnimation && currentAfterWait != initialSpace {
            return "The active Space changed before ⌃\(shortcutNumber) was posted; no Space was changed."
        }
        let baselineSpace = currentAfterWait

        for attempt in 1...attempts {
            if attempt > 1, let isDisplayAnimating, animationWaitTimeout > 0 {
                let retryAnimationDeadline = now() + animationWaitTimeout
                while isDisplayAnimating() {
                    if isCancelled() {
                        return "Native desktop shortcut switch to Space \(target) was cancelled."
                    }
                    if case .targetReached = inspect(currentDisplays(), baseline: baselineSpace) {
                        let elapsedMs = Int(((now() - totalStartTime) * 1000).rounded())
                        log.info("native desktop shortcut ⌃\(shortcutNumber, privacy: .public) confirmed on attempt \(attempt, privacy: .public) (\(elapsedMs, privacy: .public) ms)")
                        return nil
                    }
                    let remaining = retryAnimationDeadline - now()
                    guard remaining > 0 else { break }
                    sleep(min(animStepInterval, remaining))
                }
            }

            if isCancelled() {
                return "Native desktop shortcut switch to Space \(target) was cancelled."
            }
            _ = waitForModifiersToRelease()
            if isCancelled() {
                return "Native desktop shortcut switch to Space \(target) was cancelled."
            }

            let physicalFlags = currentFlags()
            if hasConflictingModifiers(physicalFlags) {
                return "Conflicting modifier keys are currently pressed; no Space was changed."
            }

            switch inspect(currentDisplays(), baseline: baselineSpace) {
            case .targetReached:
                if attempt > 1 {
                    let elapsedMs = Int(((now() - totalStartTime) * 1000).rounded())
                    log.info("native desktop shortcut ⌃\(shortcutNumber, privacy: .public) confirmed on attempt \(attempt, privacy: .public) (\(elapsedMs, privacy: .public) ms)")
                }
                return nil
            case .changed:
                return "The active Space changed before ⌃\(shortcutNumber) was posted; no Space was changed."
            case .unchanged:
                break
            }

            guard postShortcut(shortcut, physicalFlags) else {
                return "Could not create keyboard events for ⌃\(shortcutNumber); no Space was changed."
            }

            let postTime = now()
            let baseWait: TimeInterval
            if let customIntervals = retryIntervals {
                baseWait = attempt <= customIntervals.count ? max(0, customIntervals[attempt - 1]) : max(timeout, 0)
            } else {
                baseWait = attempt < attempts ? max(retryInterval, 0) : max(timeout, 0)
            }
            let maxAttemptDeadline = postTime + max(timeout, baseWait)
            var deadline = postTime + baseWait
            var sawAnimating = false
            while true {
                switch inspect(currentDisplays(), baseline: baselineSpace) {
                case .targetReached:
                    let elapsedMs = Int(((now() - totalStartTime) * 1000).rounded())
                    log.info("native desktop shortcut ⌃\(shortcutNumber, privacy: .public) confirmed on attempt \(attempt, privacy: .public) (\(elapsedMs, privacy: .public) ms)")
                    return nil
                case .changed(let reported):
                    return "WindowServer did not confirm Space \(target) on display \(display.identifier) after posting ⌃\(shortcutNumber) (it reports \(reported))."
                case .unchanged:
                    break
                }
                if isCancelled() {
                    return "Native desktop shortcut switch to Space \(target) was cancelled."
                }
                if !sawAnimating, isDisplayAnimating?() == true {
                    sawAnimating = true
                    deadline = min(maxAttemptDeadline, max(deadline, postTime + max(animationConfirmationWindow, 0)))
                }
                let remaining = deadline - now()
                if remaining <= 0 {
                    break
                }
                sleep(min(stepInterval, remaining))
            }
        }

        switch inspect(currentDisplays(), baseline: baselineSpace) {
        case .targetReached:
            let elapsedMs = Int(((now() - totalStartTime) * 1000).rounded())
            log.info("native desktop shortcut ⌃\(shortcutNumber, privacy: .public) confirmed on attempt \(attempts, privacy: .public) (\(elapsedMs, privacy: .public) ms)")
            return nil
        case .unchanged:
            return "WindowServer did not confirm Space \(target) on display \(display.identifier) after posting ⌃\(shortcutNumber) (it reports \(baselineSpace))."
        case .changed(let reported):
            return "WindowServer did not confirm Space \(target) on display \(display.identifier) after posting ⌃\(shortcutNumber) (it reports \(reported))."
        }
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
        isCancelled: () -> Bool = { false },
        isMainThread: () -> Bool = { Thread.isMainThread },
        currentFlags: () -> UInt64 = { CGEventSource.flagsState(.hidSystemState).rawValue },
        now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        sleep: (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }
    ) -> Bool {
        if isCancelled() {
            return false
        }
        if !hasConflictingModifiers(currentFlags()) {
            return true
        }
        guard !isMainThread(), timeout > 0 else {
            return false
        }
        let deadline = now() + timeout
        let interval = max(pollInterval, 0.001)
        while true {
            if isCancelled() {
                return false
            }
            let remaining = deadline - now()
            guard remaining > 0 else {
                return !hasConflictingModifiers(currentFlags())
            }
            sleep(min(interval, remaining))
            if isCancelled() {
                return false
            }
            if !hasConflictingModifiers(currentFlags()) {
                return true
            }
        }
    }

    // MARK: - Private SkyLight Helpers

    private static func postControlDigitShortcut(keyCode: Int, flags: UInt64, physicalFlags: UInt64) -> Bool {
        let source = CGEventSource(stateID: .hidSystemState) ?? CGEventSource(stateID: .combinedSessionState)
        source?.userData = eventSourceMarker

        let plan = planKeyEvents(keyCode: keyCode, flags: flags, physicalFlags: physicalFlags)
        var events: [(PlannedKeyEvent, CGEvent)] = []
        events.reserveCapacity(plan.count)

        for step in plan {
            let event: CGEvent?
            switch step {
            case .controlDown(let eventFlags):
                let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Control), keyDown: true)
                e?.type = .flagsChanged
                e?.flags = CGEventFlags(rawValue: eventFlags)
                e?.setIntegerValueField(.eventSourceUserData, value: eventSourceMarker)
                event = e
            case .keyDown(let code, let eventFlags):
                let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: true)
                e?.flags = CGEventFlags(rawValue: eventFlags)
                e?.setIntegerValueField(.eventSourceUserData, value: eventSourceMarker)
                event = e
            case .keyUp(let code, let eventFlags):
                let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: false)
                e?.flags = CGEventFlags(rawValue: eventFlags)
                e?.setIntegerValueField(.eventSourceUserData, value: eventSourceMarker)
                event = e
            case .controlUp:
                let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Control), keyDown: false)
                e?.type = .flagsChanged
                e?.flags = []
                e?.setIntegerValueField(.eventSourceUserData, value: eventSourceMarker)
                event = e
            }
            guard let event else { return false }
            events.append((step, event))
        }

        if case .controlDown = events.first?.0, case .controlUp = events.last?.0 {
            let controlDown = events[0].1
            let controlUp = events[events.count - 1].1
            controlDown.post(tap: .cghidEventTap)
            defer { controlUp.post(tap: .cghidEventTap) }
            Thread.sleep(forTimeInterval: keyEventInterval)
            for index in 1..<(events.count - 1) {
                events[index].1.post(tap: .cghidEventTap)
                Thread.sleep(forTimeInterval: keyEventInterval)
            }
        } else {
            for (index, item) in events.enumerated() {
                item.1.post(tap: .cghidEventTap)
                if index < events.count - 1 {
                    Thread.sleep(forTimeInterval: keyEventInterval)
                }
            }
        }
        return true
    }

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
