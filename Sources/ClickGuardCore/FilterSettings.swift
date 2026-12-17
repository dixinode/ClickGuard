// Settings range checks and the exclusion rule. No UserDefaults or AppKit,
// so that unit tests can cover it.

public enum FilterSettings {
    public static let radiusRange: ClosedRange<Int> = 1...15
    public static let defaultRadius = 4

    /// Radius for the state machine: rounded and clamped to 1…15; NaN/infinity fall back to the default.
    public static func clampRadius(_ value: Double) -> Double {
        guard value.isFinite else { return Double(defaultRadius) }
        let lo = Double(radiusRange.lowerBound), hi = Double(radiusRange.upperBound)
        return min(max(value.rounded(), lo), hi)
    }

    /// Stored radius: an integer 1…15, otherwise 4.
    public static func sanitizeRadius(_ value: Int?) -> Int {
        guard let value, radiusRange.contains(value) else { return defaultRadius }
        return value
    }

    /// Radius from an arbitrary UserDefaults value (string, number, garbage).
    public static func sanitizeRadius(any value: Any?) -> Int {
        switch value {
        case let v as Int: return sanitizeRadius(v)
        case let v as Double where v.isFinite && v == v.rounded(): return sanitizeRadius(Int(v))
        case let v as String: return sanitizeRadius(Int(v.trimmingCharacters(in: .whitespaces)))
        default: return defaultRadius
        }
    }

    /// Exclusion list: non-empty bundle IDs only, no duplicates, order preserved.
    public static func sanitizeExclusions(any value: Any?) -> [String] {
        guard let array = value as? [Any] else { return [] }
        var seen = Set<String>()
        var result: [String] = []
        for item in array {
            guard let s = item as? String else { continue }
            let id = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, id.count <= 255, !seen.contains(id.lowercased()) else { continue }
            seen.insert(id.lowercased())
            result.append(id)
        }
        return result
    }
}

/// Immutable app-context snapshot for the callback.
public struct AppExclusionSnapshot: Equatable, Sendable {
    /// PIDs of processes whose bundle IDs are excluded.
    public var excludedPIDs: Set<Int32>
    /// PID of the active app; nil if unknown.
    public var frontmostPID: Int32?
    /// The active app is excluded.
    public var frontmostExcluded: Bool

    public init(excludedPIDs: Set<Int32> = [], frontmostPID: Int32? = nil, frontmostExcluded: Bool = false) {
        self.excludedPIDs = excludedPIDs
        self.frontmostPID = frontmostPID
        self.frontmostExcluded = frontmostExcluded
    }

    /// targetPID is the event's kCGEventTargetUnixProcessID field (0 if not set).
    /// If the target is known it decides (click into an inactive window);
    /// otherwise the active app is used; with unknown context the gesture is bypassed.
    public func isExcluded(targetPID: Int32) -> Bool {
        if targetPID > 0 { return excludedPIDs.contains(targetPID) }
        guard frontmostPID != nil else { return true }
        return frontmostExcluded
    }
}

import Foundation
