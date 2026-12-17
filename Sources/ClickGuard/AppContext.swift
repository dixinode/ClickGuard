import AppKit
import ClickGuardCore

/// Tracks the active app and the PIDs of excluded apps.
/// Exclusions are stored by bundle ID. The callback snapshot is recomputed here,
/// on the main thread, from NSWorkspace notifications (no polling).
@MainActor
final class AppContext {
    private(set) var snapshot = AppExclusionSnapshot()
    private var exclusions: Set<String> = []
    private var observers: [NSObjectProtocol] = []

    /// (new snapshot, whether to abort the current gesture)
    var onChange: ((AppExclusionSnapshot, Bool) -> Void)?

    init() {
        let nc = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
        ]
        for name in names {
            observers.append(nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated { self?.handle(note) }
            })
        }
    }

    func setExclusions(_ bundleIDs: [String]) {
        exclusions = Set(bundleIDs.map { $0.lowercased() })
        // Changing exclusions aborts the current gesture.
        recompute(abort: true)
    }

    var frontmostBundleID: String? { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }

    private func handle(_ note: Notification) {
        recompute(abort: nil)
    }

    /// abort == nil: abort the gesture only if the active app's exclusion status changed.
    /// Rationale: a click into an inactive window arrives before the activation notification;
    /// an unconditional abort would disable protection exactly when clicking a tab in another window.
    private func recompute(abort: Bool?) {
        let ws = NSWorkspace.shared
        var pids = Set<Int32>()
        if !exclusions.isEmpty {
            for app in ws.runningApplications {
                if let id = app.bundleIdentifier?.lowercased(), exclusions.contains(id) {
                    pids.insert(app.processIdentifier)
                }
            }
        }
        let front = ws.frontmostApplication
        let frontExcluded = front.map { pids.contains($0.processIdentifier) } ?? false
        let new = AppExclusionSnapshot(excludedPIDs: pids,
                                       frontmostPID: front?.processIdentifier,
                                       frontmostExcluded: frontExcluded)
        let old = snapshot
        guard new != old || abort == true else { return }
        snapshot = new
        let shouldAbort = abort ?? (old.frontmostExcluded != new.frontmostExcluded || old.frontmostPID == nil)
        onChange?(new, shouldAbort)
    }

    func start() { recompute(abort: false) }
}
