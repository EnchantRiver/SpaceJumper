import ApplicationServices
import CoreGraphics
import ColorSync
import Darwin
import Foundation
import SkyLightBridge

/// Selects a Space through Mission Control's accessibility controls on macOS
/// builds where WindowServer rejects SpaceJumper's direct SkyLight bridge.
/// Call this off the UI thread: opening Mission Control and waiting for AX can
/// take a few seconds.
public final class MissionControlSpaceSwitcher {
    private let messagingTimeout: Float = 0.2
    private let missionControlTimeout: TimeInterval = 3
    private let switchTimeout: TimeInterval = 3

    public static let windowManagerBundleIdentifier = "com.apple.WindowManager"

    /// Looks up a public `CFString` constant by symbol name so builds against
    /// older macOS SDKs (e.g. SDK 26) compile while still using macOS 27.3+
    /// Accessibility options at runtime.
    public static func axStringConstant(_ name: String) -> CFString? {
        let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
        guard let symbol = dlsym(rtldDefault, name) else { return nil }
        return symbol.assumingMemoryBound(to: CFString?.self).pointee
    }

    private static let targetBundleIdentifierOption = axStringConstant("kAXTrustedCheckOptionTargetBundleIdentifier")

    public static var hasAccessibilityPermission: Bool {
        if let targetOption = targetBundleIdentifierOption {
            return AXIsProcessTrustedWithOptions([targetOption as String: windowManagerBundleIdentifier] as CFDictionary)
        }
        return AXIsProcessTrusted()
    }

    @discardableResult
    public static func requestAccessibilityPermission() -> Bool {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if let targetOption = targetBundleIdentifierOption {
            _ = AXIsProcessTrustedWithOptions([
                prompt: true,
                targetOption as String: windowManagerBundleIdentifier
            ] as CFDictionary)
            return true
        }
        return false
    }

    public init() {}

    /// Returns nil after WindowServer confirms the target and Mission Control
    /// has closed; otherwise returns a user-readable failure reason.
    public func switchTo(_ targetSpace: UInt64, on display: DisplaySpaces) -> String? {
        guard Self.hasAccessibilityPermission else {
            return "Mission Control switching needs Accessibility access; no Space was changed."
        }
        guard let currentDisplay = managedDisplay(identifier: display.identifier),
              let target = currentDisplay.spaces.first(where: { $0.id == targetSpace }) else {
            return "Space \(targetSpace) is no longer on display \(display.identifier)."
        }
        let originalSpace = currentDisplay.current
        guard currentDisplay.spaces.contains(where: { $0.id == originalSpace }) else {
            return "WindowServer did not list the current Space for display \(display.identifier); no Space was changed."
        }
        guard let managerPID = windowManagerPID() else {
            return "The WindowManager accessibility process is unavailable; no Space was changed."
        }
        let manager = AXUIElementCreateApplication(managerPID)
        AXUIElementSetMessagingTimeout(manager, messagingTimeout)

        // Scoped AX preflight on macOS 27.3+ can return true even when
        // WindowManager's AX server rejects queries; verify with a non-prompting
        // AX attribute read before opening Mission Control.
        var role: CFTypeRef?
        let probeResult = AXUIElementCopyAttributeValue(manager, kAXRoleAttribute as CFString, &role)
        if probeResult == .apiDisabled {
            return "WindowManager denied Accessibility access (AXError \(probeResult.rawValue)); grant Accessibility access to SpaceJumper in System Settings. No Space was changed."
        }
        guard probeResult == .success else {
            return "WindowManager did not respond to Accessibility queries (AXError \(probeResult.rawValue)); no Space was changed."
        }

        let wasOpen = !findSpaceLists(in: manager).isEmpty
        if !wasOpen, !openMissionControl() {
            return "Could not open Mission Control; no Space was changed."
        }
        guard let list = waitForSpaceList(in: manager, on: currentDisplay) else {
            if !wasOpen { _ = pressCurrentSpaceToClose(originalSpace, on: display.identifier, manager: manager) }
            return "Mission Control did not expose an unambiguous Spaces list for display \(display.identifier); no Space was changed."
        }
        guard let targetButton = button(for: target, in: currentDisplay, list: list) else {
            if !wasOpen { _ = pressCurrentSpaceToClose(originalSpace, on: display.identifier, manager: manager) }
            return "Mission Control did not expose Space \(targetSpace) as a selectable Space; no Space was changed."
        }

        let pressResult = AXUIElementPerformAction(targetButton, kAXPressAction as CFString)
        guard pressResult == .success else {
            let actual = currentSpace(on: display.identifier)
            if actual != originalSpace {
                _ = restore(originalSpace, on: display.identifier, manager: manager)
            } else if !wasOpen {
                _ = pressCurrentSpaceToClose(originalSpace, on: display.identifier, manager: manager)
            }
            let reportedSpace = actual.map { String($0) } ?? "unavailable"
            return "Mission Control could not select Space \(targetSpace) (AX error \(pressResult.rawValue), WindowServer reports \(reportedSpace) for display \(display.identifier)); the original Space \(originalSpace) was restored when possible."
        }

        guard waitForCurrentSpace(targetSpace, on: display.identifier) else {
            let actual = currentSpace(on: display.identifier)
            if actual != originalSpace {
                _ = restore(originalSpace, on: display.identifier, manager: manager)
            } else if !wasOpen {
                _ = pressCurrentSpaceToClose(originalSpace, on: display.identifier, manager: manager)
            }
            let reportedSpace = actual.map { String($0) } ?? "unavailable"
            return "WindowServer did not confirm Space \(targetSpace) on display \(display.identifier) (it reports \(reportedSpace)); the original Space \(originalSpace) was restored when possible."
        }

        // AXPress normally dismisses Mission Control, as selecting a Space in
        // the UI does. Re-press the selected Space if the overlay is still up.
        if !findSpaceLists(in: manager).isEmpty {
            _ = AXUIElementPerformAction(targetButton, kAXPressAction as CFString)
            _ = waitForSpaceListToClose(in: manager)
        }
        guard findSpaceLists(in: manager).isEmpty else {
            return "WindowServer switched to Space \(targetSpace), but Mission Control did not close."
        }
        return nil
    }

    private func windowManagerPID() -> pid_t? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        process.arguments = ["-x", "WindowManager"]
        process.standardOutput = output
        guard run(process, timeout: 1) else { return nil }
        guard let text = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8),
              let pid = text.split(whereSeparator: \.isNewline).compactMap({ Int32(String($0)) }).first else { return nil }
        return pid
    }

    private func localizedProcessName(_ pid: Int32) -> String? {
        let windows = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.first(where: { ($0[kCGWindowOwnerPID as String] as? Int32) == pid })?[kCGWindowOwnerName as String] as? String
    }

    private func openMissionControl() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", "Mission Control"]
        return run(process, timeout: 2)
    }

    private func run(_ process: Process, timeout: TimeInterval) -> Bool {
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do { try process.run() } catch { return false }
        guard finished.wait(timeout: .now() + timeout) == .success else {
            process.terminate()
            _ = finished.wait(timeout: .now() + 0.5)
            return false
        }
        return process.terminationStatus == 0
    }

    private func waitForSpaceList(in manager: AXUIElement, on display: DisplaySpaces) -> AXUIElement? {
        let deadline = Date().addingTimeInterval(missionControlTimeout)
        repeat {
            if let list = spaceList(in: manager, on: display) { return list }
            Thread.sleep(forTimeInterval: 0.1)
        } while Date() < deadline
        return spaceList(in: manager, on: display)
    }

    private func waitForSpaceListToClose(in manager: AXUIElement) -> Bool {
        let deadline = Date().addingTimeInterval(missionControlTimeout)
        repeat {
            if findSpaceLists(in: manager).isEmpty { return true }
            Thread.sleep(forTimeInterval: 0.1)
        } while Date() < deadline
        return findSpaceLists(in: manager).isEmpty
    }

    private func waitForCurrentSpace(_ target: UInt64, on displayIdentifier: String) -> Bool {
        let deadline = Date().addingTimeInterval(switchTimeout)
        repeat {
            if currentSpace(on: displayIdentifier) == target { return true }
            Thread.sleep(forTimeInterval: 0.1)
        } while Date() < deadline
        return currentSpace(on: displayIdentifier) == target
    }

    private func findSpaceLists(in manager: AXUIElement) -> [AXUIElement] {
        find(manager, identifier: "mc.spaces.list")
    }

    private func find(_ element: AXUIElement, identifier: String, depth: Int = 0) -> [AXUIElement] {
        guard depth < 10 else { return [] }
        var matches = stringValue(element, "AXIdentifier") == identifier ? [element] : []
        let role = stringValue(element, kAXRoleAttribute as String)
        guard role == kAXApplicationRole as String || role == kAXGroupRole as String || role == kAXListRole as String else {
            return matches
        }
        for child in children(element) {
            matches.append(contentsOf: find(child, identifier: identifier, depth: depth + 1))
        }
        return matches
    }

    /// In a single logical display setup there is only one possible Spaces
    /// list. With per-display Spaces, list position and its button count are
    /// not display identifiers: require the list's own display ID or a frame
    /// wholly contained by exactly one display.
    private func spaceList(in manager: AXUIElement, on display: DisplaySpaces) -> AXUIElement? {
        let lists = findSpaceLists(in: manager)
        let displays = managedDisplays()
        guard displays.contains(where: { $0.identifier == display.identifier }) else { return nil }
        if displays.count == 1, lists.count == 1 { return lists[0] }

        let matches = lists.filter { displayIdentifier(for: $0, among: displays) == display.identifier }
        return matches.count == 1 ? matches[0] : nil
    }

    private func managedDisplays() -> [DisplaySpaces] {
        DisplaySpaces.parse(SLBCopyManagedDisplaySpaces() as? [[String: Any]] ?? [])
    }

    private func managedDisplay(identifier: String) -> DisplaySpaces? {
        managedDisplays().first(where: { $0.identifier == identifier })
    }

    private func currentSpace(on displayIdentifier: String) -> UInt64? {
        managedDisplay(identifier: displayIdentifier)?.current
    }

    private struct DisplayGeometry {
        let displayID: CGDirectDisplayID
        let identifier: String?
        let bounds: CGRect
    }

    private func displayIdentifier(for element: AXUIElement, among displays: [DisplaySpaces]) -> String? {
        let geometries = activeDisplayGeometries(for: displays)
        var accessibilityIDs = Set<String>()
        for attribute in ["AXDisplayIdentifier", "AXDisplayID"] {
            var result: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success,
                  let result else { continue }
            if let value = result as? String {
                if let match = displays.first(where: { normalize($0.identifier) == normalize(value) }) {
                    accessibilityIDs.insert(match.identifier)
                } else if let number = UInt32(value),
                          let match = geometries.first(where: { $0.displayID == number })?.identifier {
                    accessibilityIDs.insert(match)
                }
            } else if let value = result as? NSNumber,
                      let match = geometries.first(where: { $0.displayID == value.uint32Value })?.identifier {
                accessibilityIDs.insert(match)
            }
        }
        guard accessibilityIDs.count <= 1 else { return nil }
        let accessibilityID = accessibilityIDs.first
        let frameMatches = frameValue(element).map { frame in
            geometries.filter { $0.bounds.insetBy(dx: -1, dy: -1).contains(frame) }
        } ?? []
        let geometryID = frameMatches.count == 1 ? frameMatches[0].identifier : nil
        if let accessibilityID, let geometryID, accessibilityID != geometryID { return nil }
        return accessibilityID ?? geometryID
    }

    private func activeDisplayGeometries(for displays: [DisplaySpaces]) -> [DisplayGeometry] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard displayIDs.withUnsafeMutableBufferPointer({
            CGGetActiveDisplayList(count, $0.baseAddress, &count)
        }) == .success else { return [] }
        return displayIDs.prefix(Int(count)).map { displayID in
            let uuid = CGDisplayCreateUUIDFromDisplayID(displayID).takeRetainedValue()
            let identifier = CFUUIDCreateString(nil, uuid) as String
            let matchedDisplay = displays.first(where: { normalize($0.identifier) == normalize(identifier) })
            return DisplayGeometry(displayID: displayID, identifier: matchedDisplay?.identifier,
                                   bounds: CGDisplayBounds(displayID))
        }
    }

    private func frameValue(_ element: AXUIElement) -> CGRect? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, "AXFrame" as CFString, &result) == .success,
              let result, CFGetTypeID(result) == AXValueGetTypeID() else { return nil }
        let value = unsafeBitCast(result, to: AXValue.self)
        guard AXValueGetType(value) == .cgRect else { return nil }
        var frame = CGRect.zero
        guard AXValueGetValue(value, .cgRect, &frame), !frame.isNull, !frame.isInfinite,
              frame.width > 0, frame.height > 0 else { return nil }
        return frame
    }

    private func normalize(_ identifier: String) -> String {
        identifier.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    private func button(for target: Space, in display: DisplaySpaces, list: AXUIElement) -> AXUIElement? {
        let buttons = children(list).filter { stringValue($0, kAXRoleAttribute as String) == kAXButtonRole as String }
        guard let targetIndex = display.spaces.firstIndex(where: { $0.id == target.id }) else { return nil }
        let displays = managedDisplays()
        if displays.count > 1,
           displayIdentifier(for: list, among: displays) != display.identifier { return nil }

        // Only after the list has been resolved to this display, the current
        // macOS 27.3 tree lists one button per Space in SLS order.
        if buttons.count == display.spaces.count { return buttons[targetIndex] }

        let desktops = display.spaces.filter(\.isDesktop)
        if target.isDesktop, let desktopIndex = desktops.firstIndex(where: { $0.id == target.id }) {
            if buttons.count == desktops.count { return buttons[desktopIndex] }
            let number = desktopIndex + 1
            let matches = buttons.filter { desktopNumber(in: $0) == number }
            if matches.count == 1 { return matches[0] }
        }

        // Full-screen Space buttons can expose their managed ID or their app
        // name (including the "A & B" split-view name).
        let marker = ".space.\(target.id)"
        let byID = buttons.filter { (stringValue($0, "AXIdentifier") ?? "").hasSuffix(marker) }
        if byID.count == 1 { return byID[0] }
        if let name = target.missionControlName(appName: { localizedProcessName($0) }) {
            let byName = buttons.filter {
                stringValue($0, kAXTitleAttribute as String) == name
                    || stringValue($0, kAXDescriptionAttribute as String) == name
            }
            if byName.count == 1 { return byName[0] }
        }
        return nil
    }

    private func desktopNumber(in element: AXUIElement) -> Int? {
        let candidates = [stringValue(element, kAXTitleAttribute as String),
                          stringValue(element, kAXDescriptionAttribute as String)].compactMap { $0 }
        let regex = try? NSRegularExpression(pattern: "([0-9]+)\\s*$")
        for candidate in candidates {
            let range = NSRange(candidate.startIndex..<candidate.endIndex, in: candidate)
            if let match = regex?.firstMatch(in: candidate, range: range),
               let numberRange = Range(match.range(at: 1), in: candidate),
               let number = Int(candidate[numberRange]) {
                return number
            }
        }
        return nil
    }

    private func restore(_ originalSpace: UInt64, on displayIdentifier: String, manager: AXUIElement) -> Bool {
        guard let initialDisplay = managedDisplay(identifier: displayIdentifier) else { return false }
        if findSpaceLists(in: manager).isEmpty {
            guard openMissionControl(), waitForSpaceList(in: manager, on: initialDisplay) != nil else { return false }
        }
        guard let display = managedDisplay(identifier: displayIdentifier),
              let original = display.spaces.first(where: { $0.id == originalSpace }),
              let list = spaceList(in: manager, on: display),
              let originalButton = button(for: original, in: display, list: list),
              AXUIElementPerformAction(originalButton, kAXPressAction as CFString) == .success,
              waitForCurrentSpace(originalSpace, on: displayIdentifier) else { return false }
        return waitForSpaceListToClose(in: manager)
    }

    private func pressCurrentSpaceToClose(_ originalSpace: UInt64, on displayIdentifier: String,
                                          manager: AXUIElement) -> Bool {
        guard let display = managedDisplay(identifier: displayIdentifier),
              display.current == originalSpace,
              let original = display.spaces.first(where: { $0.id == originalSpace }),
              let list = spaceList(in: manager, on: display),
              let button = button(for: original, in: display, list: list),
              AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
        else { return false }
        return waitForSpaceListToClose(in: manager)
    }

    private func children(_ element: AXUIElement) -> [AXUIElement] {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &result) == .success else {
            return []
        }
        return result as? [AXUIElement] ?? []
    }

    private func stringValue(_ element: AXUIElement, _ name: String) -> String? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result as? String
    }
}
