import Carbon.HIToolbox
import CoreGraphics
import Testing
@testable import SpaceJumperCore

@Suite struct NativeDesktopShortcutTests {
    private static let controlFlags = NativeDesktopShortcut.standardControlFlags

    private func desktopShortcut(_ number: Int, id: Int32? = nil, keyCode: Int? = nil,
                                 flags: UInt64 = controlFlags,
                                 identifier: String? = nil) -> SystemShortcut {
        SystemShortcut(
            id: id ?? Int32(117 + number),
            keyCode: keyCode ?? NativeDesktopShortcut.digitKeyCode(for: number) ?? 0,
            flags: flags,
            identifier: identifier ?? "Workspaces\(number)"
        )
    }

    private func makeDisplay(_ identifier: String = "DISPLAY-1", current: UInt64 = 1,
                             spaces: [(UInt64, Int)]) -> DisplaySpaces {
        DisplaySpaces(
            identifier: identifier,
            current: current,
            spaces: spaces.map { Space(id: $0.0, type: $0.1) }
        )
    }

    // MARK: - Mapping

    @Test func digitKeyCodeMapsOneThroughNineOnly() {
        let expected = [
            kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3,
            kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6,
            kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
        ]
        for number in 1...9 {
            #expect(NativeDesktopShortcut.digitKeyCode(for: number) == expected[number - 1])
        }
        #expect(NativeDesktopShortcut.digitKeyCode(for: 0) == nil)
        #expect(NativeDesktopShortcut.digitKeyCode(for: -1) == nil)
        #expect(NativeDesktopShortcut.digitKeyCode(for: 10) == nil)
    }

    @Test func shortcutNameAndDesktopNumberRoundTrip() {
        for number in 1...9 {
            let name = NativeDesktopShortcut.shortcutName(forDesktop: number)
            #expect(name == "Workspaces\(number)")
            #expect(name.flatMap(NativeDesktopShortcut.desktopNumber(forShortcutName:)) == number)
        }
        #expect(NativeDesktopShortcut.shortcutName(forDesktop: 0) == nil)
        #expect(NativeDesktopShortcut.shortcutName(forDesktop: 10) == nil)
        #expect(NativeDesktopShortcut.desktopNumber(forShortcutName: "Workspaces0") == nil)
        #expect(NativeDesktopShortcut.desktopNumber(forShortcutName: "Workspaces10") == nil)
        #expect(NativeDesktopShortcut.desktopNumber(forShortcutName: "Workspaces01") == nil)
        #expect(NativeDesktopShortcut.desktopNumber(forShortcutName: "WorkspacesLeft") == nil)
        #expect(NativeDesktopShortcut.desktopNumber(forShortcutName: "WorkspacesNumPad1") == nil)
        #expect(NativeDesktopShortcut.desktopNumber(forShortcutName: "Other1") == nil)
        #expect(NativeDesktopShortcut.desktopNumber(forShortcutName: "") == nil)
    }

    @Test func exactStandardControlShortcutChecksNameKeyCodeAndFlags() {
        let valid = desktopShortcut(3)
        #expect(NativeDesktopShortcut.isExactStandardControlShortcut(valid, forDesktop: 3))
        #expect(!NativeDesktopShortcut.isExactStandardControlShortcut(valid, forDesktop: 2))
        #expect(!NativeDesktopShortcut.isExactStandardControlShortcut(valid, forDesktop: 0))
        #expect(!NativeDesktopShortcut.isExactStandardControlShortcut(valid, forDesktop: 10))

        #expect(!NativeDesktopShortcut.isExactStandardControlShortcut(
            SystemShortcut(id: 120, keyCode: kVK_ANSI_3, flags: Self.controlFlags, identifier: nil),
            forDesktop: 3
        ))
        #expect(!NativeDesktopShortcut.isExactStandardControlShortcut(
            desktopShortcut(3, keyCode: kVK_ANSI_Keypad3),
            forDesktop: 3
        ))
        #expect(!NativeDesktopShortcut.isExactStandardControlShortcut(
            desktopShortcut(3, flags: 0),
            forDesktop: 3
        ))
        #expect(!NativeDesktopShortcut.isExactStandardControlShortcut(
            desktopShortcut(3, flags: Self.controlFlags | CGEventFlags.maskShift.rawValue),
            forDesktop: 3
        ))
    }

    @Test func desktopNumberResolvesOneBasedDesktopUpToNine() {
        let spaces = (1...10).map { (UInt64($0 * 10), 0) }
        let display = makeDisplay(current: 10, spaces: spaces)

        #expect(NativeDesktopShortcut.desktopNumber(for: 10, on: display, in: [display]) == .success(1))
        #expect(NativeDesktopShortcut.desktopNumber(for: 90, on: display, in: [display]) == .success(9))
        #expect(NativeDesktopShortcut.desktopNumber(for: 100, on: display, in: [display]) ==
            .failure(.init("Desktop 10 is outside the native desktop shortcut range 1–9; no Space was changed.")))
        #expect(NativeDesktopShortcut.desktopNumber(for: 999, on: display, in: [display]) ==
            .failure(.init("Space 999 is no longer on display DISPLAY-1; no Space was changed.")))
        #expect(NativeDesktopShortcut.desktopNumber(for: 10, on: display, in: []) ==
            .failure(.init("WindowServer did not report any managed displays; no Space was changed.")))
    }

    // MARK: - Full-Screen Skipping

    @Test func desktopNumberSkipsFullScreenSpacesAndRejectsFullScreenTarget() {
        let display = makeDisplay(current: 10, spaces: [
            (5, 4),   // full-screen before Desktop 1
            (10, 0),  // Desktop 1
            (20, 4),  // full-screen between Desktop 1 and 2
            (30, 0),  // Desktop 2
            (40, 4),  // full-screen between Desktop 2 and 3
            (50, 0),  // Desktop 3
        ])

        #expect(NativeDesktopShortcut.desktopNumber(for: 10, on: display, in: [display]) == .success(1))
        #expect(NativeDesktopShortcut.desktopNumber(for: 30, on: display, in: [display]) == .success(2))
        #expect(NativeDesktopShortcut.desktopNumber(for: 50, on: display, in: [display]) == .success(3))
        #expect(NativeDesktopShortcut.desktopNumber(for: 20, on: display, in: [display]) ==
            .failure(.init("Space 20 is a full-screen Space, not a desktop; no Space was changed.")))
    }

    // MARK: - Wrong Display

    @Test func desktopNumberRejectsWrongOrMultipleDisplays() {
        let requested = makeDisplay("DISPLAY-A", current: 10, spaces: [(10, 0), (20, 0)])
        let other = makeDisplay("DISPLAY-B", current: 10, spaces: [(10, 0), (20, 0)])

        #expect(NativeDesktopShortcut.desktopNumber(for: 20, on: requested, in: [other]) ==
            .failure(.init("Display DISPLAY-A does not match the single managed display DISPLAY-B; no Space was changed.")))
        #expect(NativeDesktopShortcut.desktopNumber(for: 20, on: requested, in: [requested, other]) ==
            .failure(.init("Native desktop shortcuts only support a single managed display (found 2); no Space was changed.")))
    }

    // MARK: - Conflicts

    @Test func matchingShortcutRejectsAnotherShortcutMatchingSameKeyAndFlags() {
        let desktop1 = desktopShortcut(1)
        let otherOnSameKey = SystemShortcut(id: 300, keyCode: kVK_ANSI_1, flags: Self.controlFlags, identifier: "Other1")
        let otherOnDifferentKey = SystemShortcut(id: 301, keyCode: kVK_ANSI_2, flags: Self.controlFlags, identifier: "Other2")

        let conflicting = NativeDesktopShortcut.matchingShortcut(
            forDesktop: 1,
            in: [desktop1, otherOnSameKey]
        ) { _, keyCode, flags in
            keyCode == kVK_ANSI_1 && flags == Self.controlFlags
        }
        #expect(conflicting ==
            .failure(.init("⌃1 also triggers another enabled macOS shortcut; refusing to post on ambiguity.")))

        // Different keyCode does not conflict even if matcher returns true.
        let nonConflictingDifferentKey = NativeDesktopShortcut.matchingShortcut(
            forDesktop: 1,
            in: [desktop1, otherOnDifferentKey]
        ) { _, _, _ in true }
        #expect(nonConflictingDifferentKey == .success(desktop1))

        // Same keyCode with non-matching event (e.g. different modifier flags) does not conflict.
        let nonConflictingDifferentFlags = NativeDesktopShortcut.matchingShortcut(
            forDesktop: 1,
            in: [desktop1, otherOnSameKey]
        ) { id, _, _ in id == desktop1.id }
        #expect(nonConflictingDifferentFlags == .success(desktop1))
    }

    // MARK: - Modifiers

    @Test func hasConflictingModifiersDetectsPhysicalConflicts() {
        #expect(!NativeDesktopShortcut.hasConflictingModifiers(0))
        #expect(!NativeDesktopShortcut.hasConflictingModifiers(Self.controlFlags))
        #expect(!NativeDesktopShortcut.hasConflictingModifiers(CGEventFlags.maskAlphaShift.rawValue))

        let conflicting: [CGEventFlags] = [
            .maskShift,
            .maskAlternate,
            .maskCommand,
            .maskSecondaryFn,
            .maskHelp,
            .maskNumericPad,
        ]
        for flag in conflicting {
            #expect(NativeDesktopShortcut.hasConflictingModifiers(flag.rawValue))
            #expect(NativeDesktopShortcut.hasConflictingModifiers(Self.controlFlags | flag.rawValue))
        }
    }

    @Test func waitForConflictingModifiersNeverSleepsOnMainThread() {
        var sleepCalls = 0
        let heldResult = NativeDesktopShortcut.waitForConflictingModifiersToRelease(
            timeout: 0.25,
            pollInterval: 0.01,
            isMainThread: { true },
            currentFlags: { Self.controlFlags | CGEventFlags.maskCommand.rawValue },
            now: { 100.0 },
            sleep: { _ in sleepCalls += 1 }
        )
        #expect(!heldResult)
        #expect(sleepCalls == 0)

        let clearResult = NativeDesktopShortcut.waitForConflictingModifiersToRelease(
            timeout: 0.25,
            pollInterval: 0.01,
            isMainThread: { true },
            currentFlags: { Self.controlFlags },
            now: { 100.0 },
            sleep: { _ in sleepCalls += 1 }
        )
        #expect(clearResult)
        #expect(sleepCalls == 0)
    }

    @Test func waitForConflictingModifiersReturnsTrueWhenReleasedBeforeTimeout() {
        var clock = 10.0
        var sleepDurations: [Double] = []
        let heldFlags = Self.controlFlags | CGEventFlags.maskShift.rawValue

        let result = NativeDesktopShortcut.waitForConflictingModifiersToRelease(
            timeout: 0.05,
            pollInterval: 0.01,
            isMainThread: { false },
            currentFlags: { sleepDurations.count >= 2 ? Self.controlFlags : heldFlags },
            now: { clock },
            sleep: { duration in
                sleepDurations.append(duration)
                clock += duration
            }
        )

        #expect(result)
        #expect(sleepDurations.count == 2)
        #expect(sleepDurations.allSatisfy { abs($0 - 0.01) < 1e-9 })
    }

    @Test func waitForConflictingModifiersReturnsFalseOnTimeout() {
        var clock = 10.0
        var sleepDurations: [Double] = []
        let heldFlags = Self.controlFlags | CGEventFlags.maskAlternate.rawValue

        let result = NativeDesktopShortcut.waitForConflictingModifiersToRelease(
            timeout: 0.025,
            pollInterval: 0.01,
            isMainThread: { false },
            currentFlags: { heldFlags },
            now: { clock },
            sleep: { duration in
                sleepDurations.append(duration)
                clock += duration
            }
        )

        #expect(!result)
        #expect(sleepDurations.count == 3)
        #expect(abs(sleepDurations[0] - 0.01) < 1e-9)
        #expect(abs(sleepDurations[1] - 0.01) < 1e-9)
        #expect(abs(sleepDurations[2] - 0.005) < 1e-9)

        var zeroTimeoutSleeps = 0
        let zeroTimeoutResult = NativeDesktopShortcut.waitForConflictingModifiersToRelease(
            timeout: 0,
            pollInterval: 0.01,
            isMainThread: { false },
            currentFlags: { heldFlags },
            now: { 10.0 },
            sleep: { _ in zeroTimeoutSleeps += 1 }
        )
        #expect(!zeroTimeoutResult)
        #expect(zeroTimeoutSleeps == 0)
    }

    @Test func matchingShortcutRejectsNonStandardModifierConfigurations() {
        let withShift = desktopShortcut(1, flags: Self.controlFlags | CGEventFlags.maskShift.rawValue)
        let withNoModifiers = desktopShortcut(2, flags: 0)

        #expect(NativeDesktopShortcut.matchingShortcut(forDesktop: 1, in: [withShift]) { _, _, _ in true } ==
            .failure(.init("The macOS “Switch to Desktop 1” shortcut is not configured as standard ⌃1; no Space was changed.")))
        #expect(NativeDesktopShortcut.matchingShortcut(forDesktop: 2, in: [withNoModifiers]) { _, _, _ in true } ==
            .failure(.init("The macOS “Switch to Desktop 2” shortcut is not configured as standard ⌃2; no Space was changed.")))
    }

    // MARK: - Disabled and Ambiguous Keys

    @Test func matchingShortcutRejectsDisabledUnmatchedAndAmbiguousShortcuts() {
        let desktop1 = desktopShortcut(1)
        let duplicateDesktop1 = desktopShortcut(1, id: 999)
        let unnamed118 = SystemShortcut(id: 118, keyCode: kVK_ANSI_1, flags: Self.controlFlags, identifier: nil)
        let numpad1 = desktopShortcut(1, keyCode: kVK_ANSI_Keypad1)

        // Disabled / absent.
        #expect(NativeDesktopShortcut.matchingShortcut(forDesktop: 1, in: []) { _, _, _ in true } ==
            .failure(.init("The macOS “Switch to Desktop 1” shortcut is not enabled; no Space was changed.")))

        // Missing identifier cannot match "Workspaces1".
        #expect(NativeDesktopShortcut.matchingShortcut(forDesktop: 1, in: [unnamed118]) { _, _, _ in true } ==
            .failure(.init("The macOS “Switch to Desktop 1” shortcut is not enabled; no Space was changed.")))

        // Multiple shortcuts claiming "Workspaces1".
        #expect(NativeDesktopShortcut.matchingShortcut(forDesktop: 1, in: [desktop1, duplicateDesktop1]) { _, _, _ in true } ==
            .failure(.init("Multiple enabled macOS shortcuts claim “Workspaces1”; refusing to post on ambiguity.")))

        // Non-top-row keyCode.
        #expect(NativeDesktopShortcut.matchingShortcut(forDesktop: 1, in: [numpad1]) { _, _, _ in true } ==
            .failure(.init("The macOS “Switch to Desktop 1” shortcut is not configured as standard ⌃1; no Space was changed.")))

        // WindowServer eventMatches returns false.
        #expect(NativeDesktopShortcut.matchingShortcut(forDesktop: 1, in: [desktop1]) { _, _, _ in false } ==
            .failure(.init("WindowServer did not match ⌃1 to “Switch to Desktop 1”; no Space was changed.")))

        // Out-of-range desktop number.
        #expect(NativeDesktopShortcut.matchingShortcut(forDesktop: 10, in: [desktop1]) { _, _, _ in true } ==
            .failure(.init("Desktop 10 is outside the native desktop shortcut range 1–9; no Space was changed.")))
    }

    @Test func availableNumbersFiltersOutDisabledNonStandardConflictingAndUnmatched() {
        let shortcuts = [
            desktopShortcut(1),
            desktopShortcut(2, flags: Self.controlFlags | CGEventFlags.maskCommand.rawValue), // wrong modifier
            desktopShortcut(3),
            desktopShortcut(4), // will fail eventMatches
            desktopShortcut(5),
            SystemShortcut(id: 400, keyCode: kVK_ANSI_5, flags: Self.controlFlags, identifier: "Clash5"), // conflicts with 5
            desktopShortcut(6),
            desktopShortcut(6, id: 401), // ambiguous duplicate
        ]

        let available = NativeDesktopShortcut.availableNumbers(in: shortcuts) { id, _, _ in
            id != Int32(117 + 4)
        }
        #expect(available == [1, 3])
    }

    // MARK: - Event Planning

    @Test func planKeyEventsBracketsWithControlWhenNotPhysicallyHeld() {
        let events = NativeDesktopShortcut.planKeyEvents(
            keyCode: kVK_ANSI_2,
            flags: Self.controlFlags,
            physicalFlags: 0
        )
        #expect(events == [
            .controlDown(flags: Self.controlFlags),
            .keyDown(keyCode: kVK_ANSI_2, flags: Self.controlFlags),
            .keyUp(keyCode: kVK_ANSI_2, flags: Self.controlFlags),
            .controlUp,
        ])
        if case .controlDown = events.first, case .controlUp = events.last {
            // Paired control down/up
        } else {
            Issue.record("Expected synthetic controlDown and controlUp pair")
        }
    }

    @Test func planKeyEventsOmitsSyntheticControlWhenAlreadyHeld() {
        let events = NativeDesktopShortcut.planKeyEvents(
            keyCode: kVK_ANSI_2,
            flags: Self.controlFlags,
            physicalFlags: Self.controlFlags
        )
        #expect(events == [
            .keyDown(keyCode: kVK_ANSI_2, flags: Self.controlFlags),
            .keyUp(keyCode: kVK_ANSI_2, flags: Self.controlFlags),
        ])
    }

    // MARK: - Switch Execution (Virtual Clock)

    @Test func executeSwitchWaitsSwipeSettleDelayOnlyWhenAfterSwipe() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let target = makeDisplay(current: 20, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)

        // afterSwipe: true waits swipeSettleDelay before first post.
        var afterSwipeClock = 0.0
        var afterSwipePostTimes: [Double] = []
        let afterSwipeError = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: true,
            currentDisplays: { afterSwipePostTimes.isEmpty ? [initial] : [target] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                afterSwipePostTimes.append(afterSwipeClock)
                return true
            },
            now: { afterSwipeClock },
            sleep: { afterSwipeClock += $0 }
        )
        #expect(afterSwipeError == nil)
        #expect(afterSwipePostTimes.count == 1)
        #expect(abs(afterSwipePostTimes[0] - NativeDesktopShortcut.swipeSettleDelay) < 1e-9)

        // afterSwipe: false posts immediately with no settle sleep.
        var immediateClock = 0.0
        var immediateSleeps: [Double] = []
        var immediatePostTimes: [Double] = []
        let immediateError = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: false,
            currentDisplays: { immediatePostTimes.isEmpty ? [initial] : [target] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                immediatePostTimes.append(immediateClock)
                return true
            },
            now: { immediateClock },
            sleep: { duration in
                immediateSleeps.append(duration)
                immediateClock += duration
            }
        )
        #expect(immediateError == nil)
        #expect(immediatePostTimes == [0.0])
        #expect(immediateSleeps.isEmpty)
    }

    @Test func executeSwitchAbortsDuringSettleDelayWhenCancelled() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)
        var clock = 0.0
        var sleepCount = 0
        var postCount = 0

        let error = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: true,
            isCancelled: { sleepCount >= 2 },
            currentDisplays: { [initial] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                postCount += 1
                return true
            },
            now: { clock },
            sleep: { duration in
                sleepCount += 1
                clock += duration
            }
        )

        #expect(postCount == 0)
        #expect(error == "Native desktop shortcut switch to Space 20 was cancelled.")
    }

    @Test func executeSwitchReturnsSuccessDuringSettleDelayIfTargetAlreadyReached() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let target = makeDisplay(current: 20, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)
        var clock = 0.0
        var sleepCount = 0
        var postCount = 0

        let error = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: true,
            currentDisplays: { sleepCount >= 2 ? [target] : [initial] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                postCount += 1
                return true
            },
            now: { clock },
            sleep: { duration in
                sleepCount += 1
                clock += duration
            }
        )

        #expect(postCount == 0)
        #expect(error == nil)
    }

    @Test func executeSwitchAbortsDuringSettleDelayOnUnexpectedSpaceOrUnavailableDisplay() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0), (30, 0)])
        let otherSpace = makeDisplay(current: 30, spaces: [(10, 0), (20, 0), (30, 0)])
        let otherDisplay = makeDisplay("DISPLAY-2", current: 10, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)

        for (label, changedDisplays) in [
            ("unexpected space", [otherSpace]),
            ("empty displays", [DisplaySpaces]()),
            ("different display", [otherDisplay]),
        ] {
            var clock = 0.0
            var sleepCount = 0
            var postCount = 0

            let error = NativeDesktopShortcut.executeSwitch(
                target: 20,
                on: initial,
                shortcutNumber: 2,
                shortcut: shortcut,
                initialSpace: 10,
                afterSwipe: true,
                currentDisplays: { sleepCount >= 2 ? changedDisplays : [initial] },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postCount += 1
                    return true
                },
                now: { clock },
                sleep: { duration in
                    sleepCount += 1
                    clock += duration
                }
            )

            #expect(postCount == 0, "Expected 0 posts for \(label)")
            #expect(
                error == "The active Space changed before ⌃2 was posted; no Space was changed.",
                "Unexpected error for \(label): \(String(describing: error))"
            )
        }
    }

    @Test func executeSwitchRetriesOnceAfterRetryIntervalAndSucceeds() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let target = makeDisplay(current: 20, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)
        var clock = 0.0
        var postTimes: [Double] = []

        let error = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: false,
            currentDisplays: { postTimes.count >= 2 ? [target] : [initial] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                postTimes.append(clock)
                return true
            },
            now: { clock },
            sleep: { clock += $0 }
        )

        #expect(error == nil)
        #expect(postTimes.count == 2)
        #expect(postTimes[0] == 0.0)
        #expect(abs(postTimes[1] - NativeDesktopShortcut.retryInterval) < 1e-9)
    }

    @Test func executeSwitchCapsAtMaxPostAttemptsAndReportsShortcutAndSpace() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)
        var clock = 0.0
        var postCount = 0

        let error = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: false,
            currentDisplays: { [initial] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                postCount += 1
                return true
            },
            now: { clock },
            sleep: { clock += $0 }
        )

        #expect(postCount == NativeDesktopShortcut.maxPostAttempts)
        #expect(postCount == 2)
        #expect(error == "WindowServer did not confirm Space 20 on display DISPLAY-1 after posting ⌃2 (it reports 10).")
    }

    @Test func executeSwitchDoesNotRetryWhenSpaceMovesToUnexpectedSpace() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0), (30, 0)])
        let unexpected = makeDisplay(current: 30, spaces: [(10, 0), (20, 0), (30, 0)])
        let shortcut = desktopShortcut(2)
        var clock = 0.0
        var postCount = 0

        let error = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: false,
            currentDisplays: { postCount >= 1 ? [unexpected] : [initial] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                postCount += 1
                return true
            },
            now: { clock },
            sleep: { clock += $0 }
        )

        #expect(postCount == 1)
        #expect(error == "WindowServer did not confirm Space 20 on display DISPLAY-1 after posting ⌃2 (it reports 30).")
    }

    @Test func executeSwitchDoesNotRetryWhenCancelledAfterFirstPost() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)
        var clock = 0.0
        var postCount = 0

        let error = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: false,
            isCancelled: { postCount >= 1 },
            currentDisplays: { [initial] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                postCount += 1
                return true
            },
            now: { clock },
            sleep: { clock += $0 }
        )

        #expect(postCount == 1)
        #expect(error == "Native desktop shortcut switch to Space 20 was cancelled.")
    }

    @Test func executeSwitchDoesNotPostOrRetryWhenConflictingModifiersRemainHeld() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)
        let heldFlags = Self.controlFlags | CGEventFlags.maskCommand.rawValue

        // Held before first post -> 0 posts.
        var initialClock = 0.0
        var initialPostCount = 0
        var initialWaitCalls = 0
        let initialError = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: false,
            currentDisplays: { [initial] },
            currentFlags: { heldFlags },
            waitForModifiersToRelease: {
                initialWaitCalls += 1
                return false
            },
            postShortcut: { _, _ in
                initialPostCount += 1
                return true
            },
            now: { initialClock },
            sleep: { initialClock += $0 }
        )
        #expect(initialWaitCalls == 1)
        #expect(initialPostCount == 0)
        #expect(initialError == "Conflicting modifier keys are currently pressed; no Space was changed.")

        // Clear before first post, held before retry -> 1 post, no retry.
        var retryClock = 0.0
        var retryPostCount = 0
        var retryWaitCalls = 0
        let retryError = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: false,
            currentDisplays: { [initial] },
            currentFlags: { retryPostCount >= 1 ? heldFlags : 0 },
            waitForModifiersToRelease: {
                retryWaitCalls += 1
                return retryPostCount == 0
            },
            postShortcut: { _, _ in
                retryPostCount += 1
                return true
            },
            now: { retryClock },
            sleep: { retryClock += $0 }
        )
        #expect(retryWaitCalls == 2)
        #expect(retryPostCount == 1)
        #expect(retryError == "Conflicting modifier keys are currently pressed; no Space was changed.")
    }

    // MARK: - Default Timing Constants & Fast Retry

    @Test func defaultTimingConstantsMatchConfiguredValues() {
        #expect(NativeDesktopShortcut.swipeSettleDelay == 0.50)
        #expect(NativeDesktopShortcut.fastSwipeSettleDelay == 0.0)
        #expect(NativeDesktopShortcut.fastSwipeRetryIntervals == [0.09, 0.12, 0.18])
        #expect(NativeDesktopShortcut.displayAnimationWaitTimeout == 1.0)
        #expect(NativeDesktopShortcut.displayAnimationPollInterval == 0.005)
        #expect(NativeDesktopShortcut.animationConfirmationWindow == 0.60)
        #expect(NativeDesktopShortcut.swipeRetryInterval == 0.13)
        #expect(NativeDesktopShortcut.swipeMaxPostAttempts == 3)
        #expect(NativeDesktopShortcut.pollInterval == 0.01)
        #expect(NativeDesktopShortcut.keyEventInterval == 0.006)
    }

    @Test func executeSwitchAfterSwipeFastRetriesUpToThreeAttempts() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let target = makeDisplay(current: 20, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)

        // Confirmed on attempt 2 (~0.63 s).
        do {
            var clock = 0.0
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 20,
                on: initial,
                shortcutNumber: 2,
                shortcut: shortcut,
                initialSpace: 10,
                afterSwipe: true,
                initialDelay: NativeDesktopShortcut.swipeSettleDelay,
                retryInterval: NativeDesktopShortcut.swipeRetryInterval,
                maxAttempts: NativeDesktopShortcut.swipeMaxPostAttempts,
                currentDisplays: { postTimes.count >= 2 ? [target] : [initial] },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { clock += $0 }
            )
            #expect(error == nil)
            #expect(postTimes.count == 2)
            #expect(abs(postTimes[0] - 0.50) < 1e-9)
            #expect(abs(postTimes[1] - 0.63) < 1e-9)
        }

        // Confirmed on attempt 3 (~0.76 s).
        do {
            var clock = 0.0
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 20,
                on: initial,
                shortcutNumber: 2,
                shortcut: shortcut,
                initialSpace: 10,
                afterSwipe: true,
                initialDelay: NativeDesktopShortcut.swipeSettleDelay,
                retryInterval: NativeDesktopShortcut.swipeRetryInterval,
                maxAttempts: NativeDesktopShortcut.swipeMaxPostAttempts,
                currentDisplays: { postTimes.count >= 3 ? [target] : [initial] },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { clock += $0 }
            )
            #expect(error == nil)
            #expect(postTimes.count == 3)
            #expect(abs(postTimes[0] - 0.50) < 1e-9)
            #expect(abs(postTimes[1] - 0.63) < 1e-9)
            #expect(abs(postTimes[2] - 0.76) < 1e-9)
        }

        // Caps at 3 attempts on timeout.
        do {
            var clock = 0.0
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 20,
                on: initial,
                shortcutNumber: 2,
                shortcut: shortcut,
                initialSpace: 10,
                afterSwipe: true,
                initialDelay: NativeDesktopShortcut.swipeSettleDelay,
                retryInterval: NativeDesktopShortcut.swipeRetryInterval,
                maxAttempts: NativeDesktopShortcut.swipeMaxPostAttempts,
                currentDisplays: { [initial] },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { clock += $0 }
            )
            #expect(postTimes.count == 3)
            #expect(abs(postTimes[0] - 0.50) < 1e-9)
            #expect(abs(postTimes[1] - 0.63) < 1e-9)
            #expect(abs(postTimes[2] - 0.76) < 1e-9)
            #expect(error == "WindowServer did not confirm Space 20 on display DISPLAY-1 after posting ⌃2 (it reports 10).")
        }
    }

    @Test func waitForConflictingModifiersExitsImmediatelyWhenCancelled() {
        let heldFlags = Self.controlFlags | CGEventFlags.maskCommand.rawValue

        // Already cancelled before entering wait loop.
        var preCancelSleeps = 0
        let preCancelResult = NativeDesktopShortcut.waitForConflictingModifiersToRelease(
            timeout: 0.5,
            pollInterval: 0.01,
            isCancelled: { true },
            isMainThread: { false },
            currentFlags: { heldFlags },
            now: { 10.0 },
            sleep: { _ in preCancelSleeps += 1 }
        )
        #expect(!preCancelResult)
        #expect(preCancelSleeps == 0)

        // Cancelled during the first poll sleep.
        var clock = 10.0
        var sleepCount = 0
        let midWaitResult = NativeDesktopShortcut.waitForConflictingModifiersToRelease(
            timeout: 0.5,
            pollInterval: 0.01,
            isCancelled: { sleepCount >= 1 },
            isMainThread: { false },
            currentFlags: { heldFlags },
            now: { clock },
            sleep: { duration in
                sleepCount += 1
                clock += duration
            }
        )
        #expect(!midWaitResult)
        #expect(sleepCount == 1)
    }

    @Test func executeSwitchFastSwipeRetryIntervalsScheduleAndCapAtFourAttempts() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let target = makeDisplay(current: 20, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)
        let initialDelay = NativeDesktopShortcut.fastSwipeSettleDelay
        let retryIntervals = NativeDesktopShortcut.fastSwipeRetryIntervals

        // Confirms on attempt 1 (post at 0.0).
        do {
            var clock = 0.0
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 20,
                on: initial,
                shortcutNumber: 2,
                shortcut: shortcut,
                initialSpace: 10,
                afterSwipe: true,
                initialDelay: initialDelay,
                retryIntervals: retryIntervals,
                currentDisplays: { postTimes.count >= 1 ? [target] : [initial] },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { clock += $0 }
            )
            #expect(error == nil)
            #expect(postTimes.count == 1)
            #expect(abs(postTimes[0] - 0.0) < 1e-9)
        }

        // Confirms on attempt 2 (posts at 0.0, 0.09).
        do {
            var clock = 0.0
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 20,
                on: initial,
                shortcutNumber: 2,
                shortcut: shortcut,
                initialSpace: 10,
                afterSwipe: true,
                initialDelay: initialDelay,
                retryIntervals: retryIntervals,
                currentDisplays: { postTimes.count >= 2 ? [target] : [initial] },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { clock += $0 }
            )
            #expect(error == nil)
            #expect(postTimes.count == 2)
            #expect(abs(postTimes[0] - 0.0) < 1e-9)
            #expect(abs(postTimes[1] - 0.09) < 1e-9)
        }

        // Confirms on attempt 4 (posts at 0.0, 0.09, 0.21, 0.39).
        do {
            var clock = 0.0
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 20,
                on: initial,
                shortcutNumber: 2,
                shortcut: shortcut,
                initialSpace: 10,
                afterSwipe: true,
                initialDelay: initialDelay,
                retryIntervals: retryIntervals,
                currentDisplays: { postTimes.count >= 4 ? [target] : [initial] },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { clock += $0 }
            )
            #expect(error == nil)
            #expect(postTimes.count == 4)
            #expect(abs(postTimes[0] - 0.0) < 1e-9)
            #expect(abs(postTimes[1] - 0.09) < 1e-9)
            #expect(abs(postTimes[2] - 0.21) < 1e-9)
            #expect(abs(postTimes[3] - 0.39) < 1e-9)
        }

        // Caps at 4 attempts on timeout (posts at 0.0, 0.09, 0.21, 0.39).
        do {
            var clock = 0.0
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 20,
                on: initial,
                shortcutNumber: 2,
                shortcut: shortcut,
                initialSpace: 10,
                afterSwipe: true,
                initialDelay: initialDelay,
                retryIntervals: retryIntervals,
                currentDisplays: { [initial] },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { clock += $0 }
            )
            #expect(postTimes.count == 4)
            #expect(abs(postTimes[0] - 0.0) < 1e-9)
            #expect(abs(postTimes[1] - 0.09) < 1e-9)
            #expect(abs(postTimes[2] - 0.21) < 1e-9)
            #expect(abs(postTimes[3] - 0.39) < 1e-9)
            #expect(error == "WindowServer did not confirm Space 20 on display DISPLAY-1 after posting ⌃2 (it reports 10).")
        }
    }

    // MARK: - Display Animation Polling

    @Test func executeSwitchWaitsForDisplayAnimationToFinishBeforePosting() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let target = makeDisplay(current: 20, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)

        // When already not animating, posts immediately at 0.0 s with zero sleeps.
        do {
            var clock = 0.0
            var sleeps: [Double] = []
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 20,
                on: initial,
                shortcutNumber: 2,
                shortcut: shortcut,
                initialSpace: 10,
                afterSwipe: true,
                initialDelay: NativeDesktopShortcut.fastSwipeSettleDelay,
                retryIntervals: NativeDesktopShortcut.fastSwipeRetryIntervals,
                isDisplayAnimating: { false },
                currentDisplays: { postTimes.isEmpty ? [initial] : [target] },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { duration in
                    sleeps.append(duration)
                    clock += duration
                }
            )
            #expect(error == nil)
            #expect(postTimes == [0.0])
            #expect(sleeps.isEmpty)
        }

        // When animating for 250 ms, waits exactly 250 ms then posts immediately.
        do {
            var clock = 0.0
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 20,
                on: initial,
                shortcutNumber: 2,
                shortcut: shortcut,
                initialSpace: 10,
                afterSwipe: true,
                initialDelay: NativeDesktopShortcut.fastSwipeSettleDelay,
                retryIntervals: NativeDesktopShortcut.fastSwipeRetryIntervals,
                isDisplayAnimating: { clock < 0.25 },
                currentDisplays: { postTimes.isEmpty ? [initial] : [target] },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { clock += $0 }
            )
            #expect(error == nil)
            #expect(postTimes.count == 1)
            #expect(abs(postTimes[0] - 0.25) < 1e-9)
        }
    }

    @Test func executeSwitchResnapshotsBaselineAfterAnimationForConsecutiveAndReverseSwitches() {
        let spaces: [(UInt64, Int)] = [(1, 0), (2, 0), (3, 0), (4, 0), (5, 0)]
        let space3 = makeDisplay(current: 3, spaces: spaces)
        let space5 = makeDisplay(current: 5, spaces: spaces)

        // Forward consecutive switch: initialSpace = 3, animation lands on 5, target = 4.
        do {
            let space4 = makeDisplay(current: 4, spaces: spaces)
            var clock = 0.0
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 4,
                on: space3,
                shortcutNumber: 4,
                shortcut: desktopShortcut(4),
                initialSpace: 3,
                afterSwipe: true,
                initialDelay: NativeDesktopShortcut.fastSwipeSettleDelay,
                retryIntervals: NativeDesktopShortcut.fastSwipeRetryIntervals,
                isDisplayAnimating: { clock < 0.20 },
                currentDisplays: {
                    if !postTimes.isEmpty { return [space4] }
                    return clock < 0.20 ? [space3] : [space5]
                },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { clock += $0 }
            )
            #expect(error == nil)
            #expect(postTimes.count == 1)
            #expect(abs(postTimes[0] - 0.20) < 1e-9)
        }

        // Reverse consecutive switch: initialSpace = 3, animation lands on 5, target = 3.
        // Must NOT falsely return early seeing current == 3 during animation.
        do {
            var clock = 0.0
            var postTimes: [Double] = []
            let error = NativeDesktopShortcut.executeSwitch(
                target: 3,
                on: space3,
                shortcutNumber: 3,
                shortcut: desktopShortcut(3),
                initialSpace: 3,
                afterSwipe: true,
                initialDelay: NativeDesktopShortcut.fastSwipeSettleDelay,
                retryIntervals: NativeDesktopShortcut.fastSwipeRetryIntervals,
                isDisplayAnimating: { clock < 0.20 },
                currentDisplays: {
                    if !postTimes.isEmpty { return [space3] }
                    return clock < 0.20 ? [space3] : [space5]
                },
                currentFlags: { 0 },
                postShortcut: { _, _ in
                    postTimes.append(clock)
                    return true
                },
                now: { clock },
                sleep: { clock += $0 }
            )
            #expect(error == nil)
            #expect(postTimes.count == 1)
            #expect(abs(postTimes[0] - 0.20) < 1e-9)
        }
    }

    @Test func executeSwitchExtendsConfirmationWindowWhenDisplayStartsAnimatingAfterAttemptOne() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let target = makeDisplay(current: 20, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)
        var clock = 0.0
        var postTimes: [Double] = []

        let error = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: true,
            initialDelay: NativeDesktopShortcut.fastSwipeSettleDelay,
            retryIntervals: NativeDesktopShortcut.fastSwipeRetryIntervals,
            isDisplayAnimating: { !postTimes.isEmpty && clock < 0.26 },
            currentDisplays: { clock >= 0.26 ? [target] : [initial] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                postTimes.append(clock)
                return true
            },
            now: { clock },
            sleep: { clock += $0 }
        )

        #expect(error == nil)
        #expect(postTimes.count == 1)
        #expect(abs(postTimes[0] - 0.0) < 1e-9)
        #expect(clock >= 0.26)
    }

    @Test func executeSwitchRetriesAt90msWhenDisplayIsNotAnimatingAfterAttemptOne() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let target = makeDisplay(current: 20, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)
        var clock = 0.0
        var postTimes: [Double] = []

        let error = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: true,
            initialDelay: NativeDesktopShortcut.fastSwipeSettleDelay,
            retryIntervals: NativeDesktopShortcut.fastSwipeRetryIntervals,
            isDisplayAnimating: { false },
            currentDisplays: { postTimes.count >= 2 ? [target] : [initial] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                postTimes.append(clock)
                return true
            },
            now: { clock },
            sleep: { clock += $0 }
        )

        #expect(error == nil)
        #expect(postTimes.count == 2)
        #expect(abs(postTimes[0] - 0.0) < 1e-9)
        #expect(abs(postTimes[1] - 0.09) < 1e-9)
    }

    @Test func executeSwitchExitsImmediatelyWhenCancelledDuringAnimationWait() {
        let initial = makeDisplay(current: 10, spaces: [(10, 0), (20, 0)])
        let shortcut = desktopShortcut(2)
        var clock = 0.0
        var sleepCount = 0
        var postCount = 0

        let error = NativeDesktopShortcut.executeSwitch(
            target: 20,
            on: initial,
            shortcutNumber: 2,
            shortcut: shortcut,
            initialSpace: 10,
            afterSwipe: true,
            initialDelay: NativeDesktopShortcut.fastSwipeSettleDelay,
            retryIntervals: NativeDesktopShortcut.fastSwipeRetryIntervals,
            isDisplayAnimating: { true },
            isCancelled: { sleepCount >= 2 },
            currentDisplays: { [initial] },
            currentFlags: { 0 },
            postShortcut: { _, _ in
                postCount += 1
                return true
            },
            now: { clock },
            sleep: { duration in
                sleepCount += 1
                clock += duration
            }
        )

        #expect(postCount == 0)
        #expect(sleepCount == 2)
        #expect(error == "Native desktop shortcut switch to Space 20 was cancelled.")
    }
}
