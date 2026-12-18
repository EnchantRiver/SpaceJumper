import Foundation
import SpaceJumperCore

/// The local fork has its own defaults domain. Copy this user's SpaceJumper
/// preferences once, leaving the original app's domain and system state alone.
enum SettingsMigration {
    private static let oldDomain = "io.alberti42.SpaceJumper"
    private static let doneKey = "settingsMigratedFromSpaceJumper"

    /// Deliberately excludes Accessibility prompt state, update state, window
    /// state, and login-item registration. The latter lives outside defaults.
    private static let keys = [
        "modifierPrefix", "spaceModifiers", "arrowKeysEnabled", "desktopKeysEnabled",
        "swipesEnabled", "wrapsAround", "spaceNumbering", "appShortcuts",
        "previousSpaceShortcut", "appModifierPrefix", "followsReduceMotion",
        "switchesOnActivation", "pointerFollowsActivation", "animationDurationMilliseconds",
        "menuBarFrame", "menuBarFrameShape", "menuBarShowsSpaceName", "menuBarIndicator",
        "menuBarUnderlinesActiveDisplay", "menuBarRevealsSooner", "menuBarRevealWaitMilliseconds",
        "menuBarHideDelayMilliseconds",
    ]

    /// Runs before the app model reads preferences. Only allowlisted user
    /// settings are copied, and an existing value in the new domain wins.
    static func run() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        defaults.set(true, forKey: doneKey)
        guard let old = defaults.persistentDomain(forName: oldDomain) else { return }

        var copied: [String] = []
        for key in keys {
            guard let value = old[key], defaults.object(forKey: key) == nil else { continue }
            defaults.set(value, forKey: key)
            copied.append(key)
        }
        if !copied.isEmpty {
            log.info("copied SpaceJumper preferences: \(copied.joined(separator: ", "), privacy: .public)")
        }
    }
}
