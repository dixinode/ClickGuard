import Foundation
import ClickGuardCore

/// Settings stored in UserDefaults with range checks. Read on the main thread only;
/// the event tap callback receives a prepared immutable snapshot.
final class Settings {
    private enum Key {
        static let enabled = "filterEnabled"
        static let radius = "radius"
        static let exclusions = "exclusions"
        static let correctUp = "experimentalCorrectUp"
        static let language = "language"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Protection against accidental drags (false = paused). Persists across launches.
    var filterEnabled: Bool {
        get { (defaults.object(forKey: Key.enabled) as? Bool) ?? true }
        set { defaults.set(newValue, forKey: Key.enabled) }
    }

    /// Tolerance radius, 1…15 pt.
    var radius: Int {
        get { FilterSettings.sanitizeRadius(any: defaults.object(forKey: Key.radius)) }
        set { defaults.set(FilterSettings.sanitizeRadius(newValue), forKey: Key.radius) }
    }

    /// Bundle IDs of excluded apps.
    var exclusions: [String] {
        get { FilterSettings.sanitizeExclusions(any: defaults.object(forKey: Key.exclusions)) }
        set { defaults.set(FilterSettings.sanitizeExclusions(any: newValue), forKey: Key.exclusions) }
    }

    /// Experimental release-point correction. Off by default until verified on real hardware.
    var correctUp: Bool {
        get { (defaults.object(forKey: Key.correctUp) as? Bool) ?? false }
        set { defaults.set(newValue, forKey: Key.correctUp) }
    }

    /// Interface language. English unless the user picked another one.
    var language: AppLanguage {
        get { AppLanguage.from(stored: defaults.object(forKey: Key.language)) }
        set { defaults.set(newValue.rawValue, forKey: Key.language) }
    }

    /// Diagnostics (last-gesture summary in the test window). Off by default, never written to disk.
    var diagnostics = false
}

/// Current interface language for UI code (main thread).
enum Lang {
    nonisolated(unsafe) static var current: AppLanguage = .default
}

/// Localized string in the current interface language.
func tr(_ key: LKey) -> String {
    L10n.string(key, Lang.current)
}

/// Localized format string in the current interface language.
func tr(_ key: LKey, _ args: CVarArg...) -> String {
    String(format: L10n.string(key, Lang.current), arguments: args)
}
