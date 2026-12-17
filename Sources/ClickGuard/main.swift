import AppKit

// Menu bar app without a Dock icon (LSUIElement = YES in Info.plist;
// .accessory also covers running the bare binary while debugging).
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let controller = AppController()
    app.delegate = controller
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(controller) {
        app.run()
    }
}
