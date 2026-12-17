import AppKit
import ClickGuardCore

enum GuardStatus: Equatable {
    case active
    case paused
    case needsAccess
    case error

    var title: String {
        switch self {
        case .active: return tr(.statusActive)
        case .paused: return tr(.statusPaused)
        case .needsAccess: return tr(.statusNeedsAccess)
        case .error: return tr(.statusError)
        }
    }
}

/// Comparison mode for the “Test a click” window.
enum FilterMode: Int {
    case off = 0
    case suppress = 1
    case suppressAndCorrectUp = 2
}

@MainActor
final class AppController: NSObject, NSApplicationDelegate {
    let settings = Settings()
    let tap = EventTapService()
    let apps = AppContext()

    private var menu: StatusMenu!
    private var testWindow: TestWindowController?
    private var exclusionsWindow: ExclusionsWindowController?

    private(set) var status: GuardStatus = .needsAccess
    /// Reason shown in the menu (an honest status, not just an icon color).
    private(set) var statusDetail: LKey?

    /// The filter stopped after three disables within a minute and waits for a manual resume.
    private var suspended = false
    private var accessPollTimer: Timer?
    private var accessPollDeadline = Date.distantPast
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        if exitIfAnotherInstanceRuns() { return }
        Lang.current = settings.language

        tap.onNotice = { [weak self] notice in
            MainActor.assumeIsolated { self?.handle(notice) }
        }
        apps.onChange = { [weak self] _, abort in
            guard let self else { return }
            self.tap.update(config: self.currentConfig())
            if abort { self.tap.abortGesture() }
        }
        apps.setExclusions(settings.exclusions)
        apps.start()

        menu = StatusMenu(controller: self)
        installObservers()
        reconcile()
        openDebugWindowsIfRequested()
    }

    /// Developer aid for screenshots and manual checks: CLICKGUARD_OPEN=test,exclusions.
    private func openDebugWindowsIfRequested() {
        let value = ProcessInfo.processInfo.environment["CLICKGUARD_OPEN"] ?? ""
        let parts = Set(value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
        if parts.contains("test") { showTestWindow() }
        if parts.contains("exclusions") { showExclusions() }
        // CLICKGUARD_SNAPSHOT_DIR=/path: save PNGs of the opened windows (no Screen Recording needed).
        if let dir = ProcessInfo.processInfo.environment["CLICKGUARD_SNAPSHOT_DIR"], !dir.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                MainActor.assumeIsolated { self?.saveSnapshots(to: dir) }
            }
        }
    }

    private func saveSnapshots(to dir: String) {
        let lang = settings.language.rawValue
        let windows: [(String, NSWindow?)] = [("test", testWindow?.window), ("exclusions", exclusionsWindow?.window)]
        for (name, window) in windows {
            guard let view = window?.contentView?.superview ?? window?.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(lang).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Return to normal input immediately.
        tap.stop()
    }

    private func exitIfAnotherInstanceRuns() -> Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        let me = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .filter { $0.processIdentifier != me && !$0.isTerminated }
        guard !others.isEmpty else { return false }
        NSApp.terminate(nil)
        return true
    }

    private func installObservers() {
        let ws = NSWorkspace.shared.notificationCenter
        let nc = NotificationCenter.default
        let dnc = DistributedNotificationCenter.default()

        func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor () -> Void) {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { action() }
            }
            observers.append((center, token))
        }

        // Sleep and lock: abort the current gesture.
        observe(ws, NSWorkspace.willSleepNotification) { [weak self] in self?.tap.abortGesture() }
        observe(ws, NSWorkspace.sessionDidResignActiveNotification) { [weak self] in self?.tap.abortGesture() }
        // Wake and unlock: re-check access and the tap without creating a duplicate.
        observe(ws, NSWorkspace.didWakeNotification) { [weak self] in self?.reconcile() }
        observe(ws, NSWorkspace.screensDidWakeNotification) { [weak self] in self?.reconcile() }
        observe(ws, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in self?.reconcile() }
        // Display reconfiguration.
        observe(nc, NSApplication.didChangeScreenParametersNotification) { [weak self] in self?.tap.abortGesture() }
        // Accessibility list changed (system notification, no polling).
        observe(dnc, Notification.Name("com.apple.accessibility.api")) { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                MainActor.assumeIsolated { self?.reconcile() }
            }
        }
    }

    // MARK: - Reconcile desired and actual state

    func currentConfig() -> TapConfig {
        TapConfig(enabled: settings.filterEnabled,
                  radius: Double(settings.radius),
                  correctUp: settings.correctUp,
                  apps: apps.snapshot)
    }

    /// The only place where the tap is started and stopped.
    func reconcile() {
        defer { menu?.refresh(); testWindow?.refreshStatus() }

        guard Permissions.isTrusted() else {
            tap.stop()
            suspended = false
            status = .needsAccess
            statusDetail = .detailNoAccess
            return
        }
        stopAccessPolling()

        guard settings.filterEnabled else {
            tap.stop()
            suspended = false
            status = .paused
            statusDetail = nil
            return
        }

        if suspended {
            status = .error
            statusDetail = .detailSuspended
            return
        }

        if tap.isRunning {
            if !tap.isTapEnabled {
                // The tap exists but is disabled (e.g. after sleep): recreate it, never duplicate.
                tap.stop()
            } else {
                tap.update(config: currentConfig())
            }
        }
        if !tap.isRunning {
            if tap.start(config: currentConfig()) == .failed {
                status = .error
                statusDetail = .detailTapFailed
                return
            }
        }
        if tap.isTapEnabled {
            status = .active
            statusDetail = nil
        } else {
            status = .error
            statusDetail = .detailTapDisabled
        }
    }

    private func handle(_ notice: TapNotice) {
        switch notice {
        case .recovered:
            // The tap is enabled again. If access was revoked, tear it down and show the status.
            if !Permissions.isTrusted() { reconcile() }
        case .suspendedAfterFailures:
            suspended = true
            reconcile()
        }
    }

    // MARK: - Menu commands

    var filterEnabled: Bool { settings.filterEnabled }

    func toggleFilter() {
        setFilterEnabled(!settings.filterEnabled)
    }

    func setFilterEnabled(_ enabled: Bool) {
        settings.filterEnabled = enabled
        if enabled { suspended = false }
        reconcile()
    }

    func resumeAfterSuspension() {
        suspended = false
        tap.stop()
        reconcile()
    }

    var radius: Int { settings.radius }

    func setRadius(_ value: Int) {
        let clamped = min(max(value, FilterSettings.radiusRange.lowerBound), FilterSettings.radiusRange.upperBound)
        guard clamped != settings.radius else { return }
        settings.radius = clamped
        tap.update(config: currentConfig()) // takes effect from the next press
        menu?.refresh()
        testWindow?.refreshStatus()
    }

    func resetRadius() { setRadius(FilterSettings.defaultRadius) }

    var mode: FilterMode {
        guard settings.filterEnabled else { return .off }
        return settings.correctUp ? .suppressAndCorrectUp : .suppress
    }

    func setMode(_ mode: FilterMode) {
        switch mode {
        case .off:
            setFilterEnabled(false)
        case .suppress, .suppressAndCorrectUp:
            settings.correctUp = (mode == .suppressAndCorrectUp)
            if settings.filterEnabled {
                tap.update(config: currentConfig())
                menu?.refresh()
                testWindow?.refreshStatus()
            } else {
                setFilterEnabled(true)
            }
        }
    }

    func toggleAB() {
        // correctUp is persisted and untouched when switching off,
        // so the last enabled mode survives a relaunch.
        let onMode: FilterMode = settings.correctUp ? .suppressAndCorrectUp : .suppress
        setMode(mode == .off ? onMode : .off)
    }

    // MARK: Access

    func requestAccess() {
        Permissions.explainAndRequest()
        startAccessPolling()
        reconcile()
    }

    /// Time-limited check after an explicit access request (not permanent polling).
    private func startAccessPolling() {
        accessPollDeadline = Date().addingTimeInterval(120)
        guard accessPollTimer == nil else { return }
        accessPollTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if Permissions.isTrusted() || Date() > self.accessPollDeadline {
                    self.stopAccessPolling()
                    self.reconcile()
                }
            }
        }
    }

    private func stopAccessPolling() {
        accessPollTimer?.invalidate()
        accessPollTimer = nil
    }

    func relaunch() {
        // Wait for this process to exit (up to 10 s), otherwise the new copy sees the old one and quits.
        let script = """
        n=0
        while /bin/kill -0 "$1" 2>/dev/null && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n+1)); done
        exec /usr/bin/open "$0"
        """
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", script, Bundle.main.bundlePath,
                          String(ProcessInfo.processInfo.processIdentifier)]
        try? task.run()
        NSApp.terminate(nil)
    }

    // MARK: Exclusions

    var exclusions: [String] { settings.exclusions }

    func setExclusions(_ ids: [String]) {
        settings.exclusions = ids
        apps.setExclusions(settings.exclusions)
        exclusionsWindow?.reload()
    }

    // MARK: Open at login

    var loginItemState: LoginItem.State { LoginItem.state }

    func toggleLoginItem() {
        let state = LoginItem.state
        if state == .requiresApproval {
            LoginItem.openSystemSettings()
            return
        }
        if let error = LoginItem.set(state != .enabled) {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = tr(.loginErrorTitle)
            alert.informativeText = error + "\n\n" + tr(.loginErrorHint)
            alert.runModal()
        } else if LoginItem.state == .requiresApproval {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = tr(.loginPendingTitle)
            alert.informativeText = tr(.loginPendingBody)
            alert.addButton(withTitle: tr(.buttonOpenSettings))
            alert.addButton(withTitle: tr(.buttonLater))
            if alert.runModal() == .alertFirstButtonReturn { LoginItem.openSystemSettings() }
        }
        menu?.refresh()
    }

    // MARK: Language

    var language: AppLanguage { settings.language }

    /// Switch the interface language live: rebuild menu texts and reopen visible windows.
    func setLanguage(_ language: AppLanguage) {
        guard language != settings.language else { return }
        settings.language = language
        Lang.current = language
        menu?.refresh()

        let testWasVisible = testWindow?.window?.isVisible == true
        let exclusionsWasVisible = exclusionsWindow?.window?.isVisible == true
        testWindow?.close()
        exclusionsWindow?.close()
        testWindow = nil
        exclusionsWindow = nil
        if testWasVisible { showTestWindow() }
        if exclusionsWasVisible { showExclusions() }
    }

    // MARK: Windows

    func showTestWindow() {
        if testWindow == nil { testWindow = TestWindowController(controller: self) }
        testWindow?.present()
    }

    func showExclusions() {
        if exclusionsWindow == nil { exclusionsWindow = ExclusionsWindowController(controller: self) }
        exclusionsWindow?.present()
    }

    func menuWillOpen() {
        reconcile()
    }

    func quit() {
        tap.stop()
        NSApp.terminate(nil)
    }
}
