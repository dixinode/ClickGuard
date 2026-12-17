// ClickGuard's deterministic filter state machine.
// Independent of AppKit/CoreGraphics. Input: event kind, location in global
// CGEvent.location coordinates, modifier flags and a settings snapshot.
// No timers: every event is decided immediately.

public struct FilterPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }

    @inlinable
    public func distanceSquared(to other: FilterPoint) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        return dx * dx + dy * dy
    }
}

public enum MouseEventKind: Equatable, Sendable {
    case leftDown
    case leftDragged
    case leftUp
}

/// Flag masks matching CGEventFlags. Caps Lock (0x10000) is deliberately excluded.
public enum GestureModifiers {
    public static let shift: UInt64 = 0x0002_0000      // maskShift
    public static let control: UInt64 = 0x0004_0000    // maskControl
    public static let option: UInt64 = 0x0008_0000     // maskAlternate
    public static let command: UInt64 = 0x0010_0000    // maskCommand
    public static let all: UInt64 = shift | control | option | command

    @inlinable
    public static func containsBypassModifier(_ rawFlags: UInt64) -> Bool {
        rawFlags & all != 0
    }
}

/// Parameters in effect for one event.
/// Prepared outside the callback; inside the callback it is only read.
public struct FilterContext: Equatable, Sendable {
    /// Filtering is on (not paused, tap healthy).
    public var enabled: Bool
    /// The target app is excluded or the context is unknown.
    public var excluded: Bool
    /// Tolerance radius in logical pointer coordinate units.
    public var radius: Double
    /// Experimental release-point correction.
    public var correctUp: Bool

    public init(enabled: Bool = true, excluded: Bool = false, radius: Double = 4, correctUp: Bool = false) {
        self.enabled = enabled
        self.excluded = excluded
        self.radius = radius
        self.correctUp = correctUp
    }
}

public enum FilterDecision: Equatable, Sendable {
    /// Pass the original event unchanged.
    case pass
    /// Drop the event (only possible for leftDragged in Pending).
    case suppress
    /// Pass the original event with only its location replaced (release correction).
    case passAt(FilterPoint)
}

public enum FilterState: Equatable, Sendable {
    case idle
    case pending(origin: FilterPoint, radius: Double, correctUp: Bool)
    case dragging
    case bypass
}

/// Summary of one gesture. Relative values only, no absolute coordinates.
public struct GestureRecord: Equatable, Sendable {
    public var rawDrags = 0
    public var suppressedDrags = 0
    public var maxDeviation: Double = 0
    public var upDistance: Double = 0
    public var bypassed = false
    public var becameDrag = false
    public var upCorrected = false
    public init() {}
}

/// Session totals. No click history, no coordinates.
public struct FilterStats: Equatable, Sendable {
    public var downs = 0
    public var ups = 0
    public var dragsIn = 0
    public var dragsSuppressed = 0
    public var upsCorrected = 0
    /// Gestures with at least one suppressed movement that ended as a click.
    public var clicksProtected = 0
    /// Gestures that became a drag.
    public var dragsStarted = 0
    public var bypassedGestures = 0
    public var lastGesture: GestureRecord? = nil
    public init() {}
}

public struct DragFilter: Sendable {
    public private(set) var state: FilterState = .idle
    public private(set) var stats = FilterStats()
    private var origin = FilterPoint(x: 0, y: 0)
    private var current = GestureRecord()
    private var tracking = false

    public init() {}

    /// Main entry point. Returns the decision for this event.
    public mutating func handle(_ kind: MouseEventKind,
                                at location: FilterPoint,
                                flags rawFlags: UInt64,
                                context: FilterContext) -> FilterDecision {
        switch kind {
        case .leftDown:
            return handleDown(location, rawFlags, context)
        case .leftDragged:
            return handleDragged(location, rawFlags, context)
        case .leftUp:
            return handleUp(location, rawFlags, context)
        }
    }

    // MARK: - leftDown

    private mutating func handleDown(_ p: FilterPoint, _ flags: UInt64, _ ctx: FilterContext) -> FilterDecision {
        // Drop what is left of the previous gesture (e.g. a lost mouse-up).
        stats.downs += 1
        origin = p
        current = GestureRecord()
        tracking = true
        let radius = FilterSettings.clampRadius(ctx.radius)
        if !ctx.enabled || ctx.excluded || GestureModifiers.containsBypassModifier(flags) {
            state = .bypass
            current.bypassed = true
        } else {
            state = .pending(origin: p, radius: radius, correctUp: ctx.correctUp)
        }
        return .pass
    }

    // MARK: - leftDragged

    private mutating func handleDragged(_ p: FilterPoint, _ flags: UInt64, _ ctx: FilterContext) -> FilterDecision {
        stats.dragsIn += 1
        if tracking {
            current.rawDrags += 1
            current.maxDeviation = max(current.maxDeviation, p.distanceSquared(to: origin).squareRoot())
        }
        guard case let .pending(o, radius, _) = state else { return .pass }

        if GestureModifiers.containsBypassModifier(flags) || !ctx.enabled || ctx.excluded {
            state = .bypass
            current.bypassed = true
            return .pass
        }
        if p.distanceSquared(to: o) <= radius * radius {
            stats.dragsSuppressed += 1
            current.suppressedDrags += 1
            return .suppress
        }
        state = .dragging
        current.becameDrag = true
        return .pass
    }

    // MARK: - leftUp

    private mutating func handleUp(_ p: FilterPoint, _ flags: UInt64, _ ctx: FilterContext) -> FilterDecision {
        stats.ups += 1
        let previous = state
        state = .idle

        var decision = FilterDecision.pass
        if case let .pending(o, radius, correctUp) = previous,
           !GestureModifiers.containsBypassModifier(flags),
           ctx.enabled, !ctx.excluded,
           p.distanceSquared(to: o) <= radius * radius,
           correctUp {
            if p != o { decision = .passAt(o) }
        }

        if tracking {
            current.upDistance = p.distanceSquared(to: origin).squareRoot()
            if case .passAt = decision {
                current.upCorrected = true
                stats.upsCorrected += 1
            }
            switch previous {
            case .pending:
                if current.suppressedDrags > 0 { stats.clicksProtected += 1 }
            case .dragging:
                stats.dragsStarted += 1
            case .bypass:
                stats.bypassedGestures += 1
            case .idle:
                break
            }
            stats.lastGesture = current
            tracking = false
        }
        return decision
    }

    // MARK: - Control

    /// Stop filtering the current gesture until the next mouse-down:
    /// app switch, pause, exclusion, display reconfiguration.
    public mutating func abortGesture() {
        switch state {
        case .pending, .dragging:
            state = .bypass
            current.bypassed = true
        case .idle, .bypass:
            break
        }
    }

    /// Full reset (tap failure, restart). No button events are synthesized.
    public mutating func reset() {
        state = .idle
        tracking = false
        current = GestureRecord()
    }

    public mutating func resetStats() {
        stats = FilterStats()
    }
}
