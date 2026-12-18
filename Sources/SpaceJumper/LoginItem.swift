import Foundation

/// Open at Login for the ad hoc local build. SMAppService registration depends
/// on a verifiable app identity, which this fork intentionally does not have;
/// an explicitly requested per-user LaunchAgent works without changing the
/// signed app or requiring administrator access.
enum LoginItem {
    /// Keep this distinct from the original app's identity and login helper.
    private static let label = "io.enchantriver.SpaceJumperLocal.login"

    private static var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(label).plist")
    }

    private static var launchDomain: String { "gui/\(getuid())" }

    /// The plist is the persistent, user-controlled source of truth. It is
    /// written only by `setEnabled(true)`, which is called by the Settings
    /// toggle; merely starting the app never changes login behavior.
    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: launchAgentURL.path)
    }

    static var statusMessage: String {
        let path = launchAgentURL.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        return "This local build uses a per-user LaunchAgent at \(path); it starts at the next login."
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try enable()
        } else {
            try disable()
        }
    }

    private static func enable() throws {
        guard Bundle.main.bundleIdentifier == "io.enchantriver.SpaceJumperLocal" else {
            throw LoginItemError.wrongBundleIdentifier(Bundle.main.bundleIdentifier)
        }
        guard let appPath = appBundlePath else { throw LoginItemError.notInApplicationBundle }
        if configuredAppPath == appPath { return }

        let directory = launchAgentURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        // If this label was loaded from an older app path, unload that
        // registration before replacing its plist. The new plist is picked up
        // automatically at the next login; we do not launch the app again now.
        if try isLoaded() {
            try checkedLaunchctl(["bootout", "\(launchDomain)/\(label)"])
        }

        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": ["/usr/bin/open", "-a", appPath],
            "RunAtLoad": true,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: launchAgentURL, options: .atomic)
    }

    private static func disable() throws {
        if try isLoaded() {
            try checkedLaunchctl(["bootout", "\(launchDomain)/\(label)"])
        }
        if FileManager.default.fileExists(atPath: launchAgentURL.path) {
            try FileManager.default.removeItem(at: launchAgentURL)
        }
    }

    private static var configuredAppPath: String? {
        guard let data = try? Data(contentsOf: launchAgentURL),
              let value = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let plist = value as? [String: Any],
              plist["Label"] as? String == label,
              let arguments = plist["ProgramArguments"] as? [String],
              arguments.count == 3,
              arguments[0] == "/usr/bin/open", arguments[1] == "-a"
        else { return nil }
        return arguments[2]
    }

    private static var appBundlePath: String? {
        let bundleURL = Bundle.main.bundleURL.standardizedFileURL
        guard bundleURL.pathExtension == "app",
              let executable = Bundle.main.object(forInfoDictionaryKey: "CFBundleExecutable") as? String,
              FileManager.default.isExecutableFile(
                atPath: bundleURL.appendingPathComponent("Contents/MacOS", isDirectory: true)
                    .appendingPathComponent(executable).path
              )
        else { return nil }
        return bundleURL.path
    }

    private static func isLoaded() throws -> Bool {
        try runLaunchctl(["print", "\(launchDomain)/\(label)"]).status == 0
    }

    @discardableResult
    private static func runLaunchctl(_ arguments: [String]) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = outputPipe
        try process.run()
        let output = outputPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: output, as: UTF8.self))
    }

    private enum LoginItemError: LocalizedError {
        case wrongBundleIdentifier(String?)
        case notInApplicationBundle

        var errorDescription: String? {
            switch self {
            case .wrongBundleIdentifier(let identifier):
                return "Open at Login is only available in the local fork (io.enchantriver.SpaceJumperLocal); this app reports \(identifier ?? "no bundle identifier")."
            case .notInApplicationBundle:
                return "Open at Login is available only when SpaceJumper is running from a built .app bundle. Move the app to a permanent location and try again."
            }
        }
    }
}

private extension LoginItem {
    static func checkedLaunchctl(_ arguments: [String]) throws {
        let result = try runLaunchctl(arguments)
        guard result.status == 0 else {
            let detail = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            throw NSError(domain: "SpaceJumper.LoginItem", code: Int(result.status), userInfo: [
                NSLocalizedDescriptionKey: detail.isEmpty
                    ? "launchctl \(arguments.joined(separator: " ")) failed (\(result.status))."
                    : detail,
            ])
        }
    }
}
