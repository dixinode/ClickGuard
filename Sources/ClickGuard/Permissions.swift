import AppKit
import ApplicationServices

/// Accessibility permission. An active (modifying) event tap for mouse events needs it.
/// The TCC database is never touched; Input Monitoring and Screen Recording are never requested.
enum Permissions {
    /// Check without showing the system dialog (normal launch, menu opening).
    static func isTrusted() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: false] as CFDictionary)
    }

    /// System prompt. Only after an explicit user action.
    @discardableResult
    static func requestWithPrompt() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    /// Open System Settings → Privacy & Security → Accessibility.
    static func openAccessibilitySettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
        ]
        for s in urls {
            if let url = URL(string: s), NSWorkspace.shared.open(url) { return }
        }
    }

    /// Explain why access is needed, then show the system prompt if the user agrees.
    @MainActor
    static func explainAndRequest() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = tr(.accessTitle)
        alert.informativeText = tr(.accessBody)
        alert.addButton(withTitle: tr(.buttonContinue))
        alert.addButton(withTitle: tr(.buttonCancel))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if !requestWithPrompt() {
            openAccessibilitySettings()
        }
    }
}
