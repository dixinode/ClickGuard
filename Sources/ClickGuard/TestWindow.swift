import AppKit
import ClickGuardCore

/// “Test a click” window: a test button, a draggable square, a text field for selection
/// and a quick A/B switch. Shows the events that reached AppKit and what they did.
/// Pre-filter data appears only with diagnostics explicitly on: session totals in memory.
@MainActor
final class TestWindowController: NSWindowController, NSWindowDelegate {
    private unowned let controller: AppController

    private let statusLabel = NSTextField(labelWithString: "")
    private let modeControl = NSSegmentedControl(labels: [tr(.modeOff), tr(.modeSuppress), tr(.modeCorrect)],
                                                 trackingMode: .selectOne, target: nil, action: nil)
    private let abButton = NSButton(title: tr(.abButton), target: nil, action: nil)
    private let testButton = NSButton(title: tr(.testButton), target: nil, action: nil)
    private let buttonCounter = NSTextField(labelWithString: tr(.buttonClicksFmt, 0))
    private let canvas = TestCanvas()
    private let gestureLabel = NSTextField(wrappingLabelWithString: "")
    private let countersLabel = NSTextField(wrappingLabelWithString: "")
    private let diagCheck = NSButton(checkboxWithTitle: tr(.diagCheckbox), target: nil, action: nil)
    private let diagLabel = NSTextField(wrappingLabelWithString: "")
    private let textView = NSTextView()

    private var buttonClicks = 0
    private var refreshTimer: Timer?
    private var counters = Counters()

    struct Counters {
        var cleanClicks = 0
        var falseDrags = 0
        var intentionalDrags = 0
        var confirmedInZone = 0
        var falseDragsOfConfirmed = 0
    }

    init(controller: AppController) {
        self.controller = controller
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 640),
                              styleMask: [.titled, .closable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.title = tr(.testTitle)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        build()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        guard let content = window?.contentView else { return }

        modeControl.target = self
        modeControl.action = #selector(modeChanged)
        abButton.target = self
        abButton.action = #selector(toggleAB)
        abButton.keyEquivalent = "b"
        abButton.keyEquivalentModifierMask = .command
        testButton.target = self
        testButton.action = #selector(testButtonPressed)
        diagCheck.target = self
        diagCheck.action = #selector(diagChanged)

        canvas.onGesture = { [weak self] g in self?.record(g) }

        let resetButton = NSButton(title: tr(.resetCounters), target: self, action: #selector(resetCounters))

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        textView.isEditable = true
        textView.isSelectable = true
        textView.font = NSFont.systemFont(ofSize: 13)
        textView.string = tr(.sampleText)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        scroll.documentView = textView
        scroll.heightAnchor.constraint(equalToConstant: 70).isActive = true

        for l in [gestureLabel, countersLabel, diagLabel] {
            l.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            l.preferredMaxLayoutWidth = 600
        }
        statusLabel.font = NSFont.boldSystemFont(ofSize: 13)

        let modeRow = NSStackView(views: [modeControl, abButton])
        let buttonRow = NSStackView(views: [testButton, buttonCounter])
        canvas.translatesAutoresizingMaskIntoConstraints = false
        canvas.heightAnchor.constraint(equalToConstant: 200).isActive = true

        let hint = NSTextField(wrappingLabelWithString: tr(.testHint))
        hint.textColor = .secondaryLabelColor
        hint.font = NSFont.systemFont(ofSize: 11)
        hint.preferredMaxLayoutWidth = 600

        let stack = NSStackView(views: [statusLabel, modeRow, buttonRow, hint, canvas, gestureLabel, countersLabel,
                                        resetButton, scroll, diagCheck, diagLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 20, bottom: 16, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor),
            canvas.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
        ])
        updateCounters()
        gestureLabel.stringValue = tr(.gestureNone)
    }

    func present() {
        refreshStatus()
        if window?.isVisible != true { window?.center() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        startRefresh()
    }

    // MARK: - Refresh (rarely, and only while the window is open)

    private func startRefresh() {
        guard refreshTimer == nil else { return }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshDiagnostics() }
        }
    }

    func windowWillClose(_ notification: Notification) {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    func refreshStatus() {
        guard window != nil else { return }
        statusLabel.stringValue = tr(.testStatusFmt, controller.status.title, controller.radius)
        modeControl.selectedSegment = controller.mode.rawValue
        canvas.radius = Double(controller.radius)
        refreshDiagnostics()
    }

    private func refreshDiagnostics() {
        guard controller.settings.diagnostics else {
            diagLabel.stringValue = ""
            return
        }
        guard let s = controller.tap.stats() else {
            diagLabel.stringValue = tr(.diagNoTap)
            return
        }
        var text = tr(.diagSessionFmt, s.downs, s.ups, s.dragsIn, s.dragsSuppressed,
                      s.clicksProtected, s.dragsStarted, s.bypassedGestures, s.upsCorrected)
        if let g = s.lastGesture {
            text += "\n" + tr(.diagLastFmt, g.rawDrags, g.suppressedDrags, g.maxDeviation, g.upDistance)
            if g.bypassed { text += tr(.diagBypass) }
            if g.upCorrected { text += tr(.diagUpCorrected) }
        }
        diagLabel.stringValue = text
    }

    // MARK: - Gesture accounting

    private func record(_ g: TestCanvas.Gesture) {
        let r = Double(controller.radius)
        let moved = g.squareDisplacement
        let kind: String
        if moved == 0 {
            counters.cleanClicks += 1
            kind = tr(.kindClean)
        } else if moved <= r {
            counters.falseDrags += 1
            kind = tr(.kindFalse)
        } else {
            counters.intentionalDrags += 1
            kind = tr(.kindDrag)
        }

        // A confirmed movement inside the radius: from pre-filter data (diagnostics),
        // or from AppKit's own events when the filter is off.
        var rawDeviation: Double?
        if controller.mode == .off {
            rawDeviation = g.appKitDrags > 0 ? g.maxDeviation : nil
        } else if controller.settings.diagnostics, let last = controller.tap.stats()?.lastGesture,
                  last.rawDrags > 0, !last.bypassed {
            rawDeviation = last.maxDeviation
        }
        if let d = rawDeviation, d > 0, d <= r {
            counters.confirmedInZone += 1
            if moved > 0 { counters.falseDragsOfConfirmed += 1 }
        }

        gestureLabel.stringValue = tr(.gestureFmt, g.appKitDrags, g.maxDeviation, g.upDistance, moved, kind)
        updateCounters()
    }

    private func updateCounters() {
        countersLabel.stringValue = tr(.countersFmt, counters.cleanClicks, counters.falseDrags, counters.intentionalDrags,
                                       counters.confirmedInZone, counters.falseDragsOfConfirmed)
    }

    // MARK: - Actions

    @objc private func modeChanged() {
        controller.setMode(FilterMode(rawValue: modeControl.selectedSegment) ?? .suppress)
    }

    @objc private func toggleAB() {
        controller.toggleAB()
    }

    @objc private func testButtonPressed() {
        buttonClicks += 1
        buttonCounter.stringValue = tr(.buttonClicksFmt, buttonClicks)
    }

    @objc private func diagChanged() {
        controller.settings.diagnostics = diagCheck.state == .on
        if controller.settings.diagnostics { controller.tap.resetStats() }
        refreshDiagnostics()
    }

    @objc private func resetCounters() {
        counters = Counters()
        buttonClicks = 0
        buttonCounter.stringValue = tr(.buttonClicksFmt, 0)
        canvas.resetSquare()
        controller.tap.resetStats()
        updateCounters()
    }
}

/// Canvas with a draggable square. Counts the mouse events that reached AppKit.
final class TestCanvas: NSView {
    struct Gesture {
        var appKitDrags: Int
        var maxDeviation: Double
        var upDistance: Double
        var squareDisplacement: Double
    }

    var onGesture: ((Gesture) -> Void)?
    var radius: Double = 4 { didSet { needsDisplay = true } }

    private var square = NSRect(x: 40, y: 60, width: 90, height: 60)
    private var downPoint: NSPoint?
    private var squareAtDown = NSPoint.zero
    private var lastPoint = NSPoint.zero
    private var draggingSquare = false
    private var drags = 0
    private var maxDev: Double = 0

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func resetSquare() {
        square.origin = NSPoint(x: 40, y: 60)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlBackgroundColor.setFill()
        bounds.fill()
        NSColor.separatorColor.setStroke()
        NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5)).stroke()

        let path = NSBezierPath(roundedRect: square, xRadius: 8, yRadius: 8)
        (draggingSquare ? NSColor.controlAccentColor.withAlphaComponent(0.8) : NSColor.controlAccentColor).setFill()
        path.fill()
        let title = tr(.tabLabel) as NSString
        let attrs: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.white, .font: NSFont.boldSystemFont(ofSize: 13)]
        let size = title.size(withAttributes: attrs)
        title.draw(at: NSPoint(x: square.midX - size.width / 2, y: square.midY - size.height / 2), withAttributes: attrs)

        if let d = downPoint {
            // Tolerance circle around the press point.
            NSColor.systemOrange.setStroke()
            let ring = NSBezierPath(ovalIn: NSRect(x: d.x - radius, y: d.y - radius, width: radius * 2, height: radius * 2))
            ring.lineWidth = 1
            ring.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        downPoint = p
        lastPoint = p
        drags = 0
        maxDev = 0
        draggingSquare = square.contains(p)
        squareAtDown = square.origin
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let d = downPoint else { return }
        let p = convert(event.locationInWindow, from: nil)
        drags += 1
        maxDev = max(maxDev, hypot(p.x - d.x, p.y - d.y))
        if draggingSquare {
            // Like a tab: the object follows every drag event that arrives.
            square.origin.x += p.x - lastPoint.x
            square.origin.y += p.y - lastPoint.y
        }
        lastPoint = p
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let d = downPoint else { return }
        let p = convert(event.locationInWindow, from: nil)
        let moved = draggingSquare ? hypot(square.origin.x - squareAtDown.x, square.origin.y - squareAtDown.y) : 0
        let g = Gesture(appKitDrags: drags, maxDeviation: maxDev, upDistance: hypot(p.x - d.x, p.y - d.y),
                        squareDisplacement: moved)
        let hitSquare = draggingSquare
        downPoint = nil
        draggingSquare = false
        // Keep the square inside the canvas.
        square.origin.x = min(max(square.origin.x, 0), bounds.width - square.width)
        square.origin.y = min(max(square.origin.y, 0), bounds.height - square.height)
        needsDisplay = true
        if hitSquare { onGesture?(g) }
    }
}
