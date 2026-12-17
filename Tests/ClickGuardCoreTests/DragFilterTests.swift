import XCTest
@testable import ClickGuardCore

/// Coordinates are relative to the mouse-down. The base point can be moved
/// to test fractional and negative values.
private struct Harness {
    var filter = DragFilter()
    var base = FilterPoint(x: 500, y: 300)
    var context = FilterContext(enabled: true, excluded: false, radius: 4, correctUp: false)

    func p(_ x: Double, _ y: Double) -> FilterPoint { FilterPoint(x: base.x + x, y: base.y + y) }

    @discardableResult
    mutating func down(_ flags: UInt64 = 0) -> FilterDecision {
        filter.handle(.leftDown, at: p(0, 0), flags: flags, context: context)
    }
    @discardableResult
    mutating func drag(_ x: Double, _ y: Double, _ flags: UInt64 = 0) -> FilterDecision {
        filter.handle(.leftDragged, at: p(x, y), flags: flags, context: context)
    }
    @discardableResult
    mutating func up(_ x: Double = 0, _ y: Double = 0, _ flags: UInt64 = 0) -> FilterDecision {
        filter.handle(.leftUp, at: p(x, y), flags: flags, context: context)
    }
}

final class DragFilterTests: XCTestCase {

    // down → up without movement
    func testDownUpWithoutMovement() {
        var h = Harness()
        XCTAssertEqual(h.down(), .pass)
        XCTAssertEqual(h.up(), .pass)
        XCTAssertEqual(h.filter.state, .idle)
    }

    // down → drag (1,1) → drag (4,0) → up (2,0)
    func testSmallDragsSuppressedUpOriginal() {
        var h = Harness()
        h.down()
        XCTAssertEqual(h.drag(1, 1), .suppress)
        XCTAssertEqual(h.drag(4, 0), .suppress) // exactly on the radius counts as inside
        XCTAssertEqual(h.up(2, 0), .pass)       // no correction: original mouse-up
        XCTAssertEqual(h.filter.state, .idle)
        XCTAssertEqual(h.filter.stats.dragsSuppressed, 2)
        XCTAssertEqual(h.filter.stats.clicksProtected, 1)
    }

    func testSmallDragsSuppressedUpCorrected() {
        var h = Harness()
        h.context.correctUp = true
        h.down()
        XCTAssertEqual(h.drag(1, 1), .suppress)
        XCTAssertEqual(h.drag(4, 0), .suppress)
        XCTAssertEqual(h.up(2, 0), .passAt(h.p(0, 0)))
        XCTAssertEqual(h.filter.state, .idle)
        XCTAssertEqual(h.filter.stats.upsCorrected, 1)
    }

    func testCorrectionNotNeededWhenUpAtOrigin() {
        var h = Harness()
        h.context.correctUp = true
        h.down()
        XCTAssertEqual(h.up(0, 0), .pass)
    }

    // down → drag (3,3) → drag (0,0) → up
    func testExitThenReturnDoesNotRearm() {
        var h = Harness()
        h.context.correctUp = true
        h.down()
        XCTAssertEqual(h.drag(3, 3), .pass) // 18 > 16: outside
        XCTAssertEqual(h.filter.state, .dragging)
        XCTAssertEqual(h.drag(0, 0), .pass)
        XCTAssertEqual(h.up(1, 0), .pass)   // no correction after a drag
        XCTAssertEqual(h.filter.state, .idle)
        XCTAssertEqual(h.filter.stats.dragsStarted, 1)
    }

    // down → drag (5,0) → up
    func testFirstDragBeyondThresholdPassesImmediately() {
        var h = Harness()
        h.down()
        XCTAssertEqual(h.drag(5, 0), .pass)
        XCTAssertEqual(h.filter.state, .dragging)
        XCTAssertEqual(h.up(5, 0), .pass)
    }

    // down → 100 oscillations between −2 and +2 → up
    func testOscillationNeverEmitsDrag() {
        var h = Harness()
        h.down()
        for i in 0..<100 {
            let x: Double = (i % 2 == 0) ? 2 : -2
            XCTAssertEqual(h.drag(x, 0), .suppress)
        }
        XCTAssertEqual(h.up(), .pass)
        XCTAssertEqual(h.filter.stats.dragsSuppressed, 100)
    }

    // down → steps 1…8 along X → up
    func testStepsOneToEightPassFromFive() {
        var h = Harness()
        h.down()
        var passed: [Int] = []
        for step in 1...8 where h.drag(Double(step), 0) == .pass { passed.append(step) }
        XCTAssertEqual(passed, [5, 6, 7, 8])
        XCTAssertEqual(h.up(8, 0), .pass)
    }

    // Ten consecutive one-unit steps: the drag starts on the fifth.
    func testTenUnitStepsTriggerOnFifth() {
        var h = Harness()
        h.down()
        var first: Int?
        for step in 1...10 where h.drag(Double(step), 0) == .pass && first == nil { first = step }
        XCTAssertEqual(first, 5)
    }

    // Path length is not accumulated: (4,0) is inside, (3,3) outside.
    func testEuclideanNotPathLength() {
        var h = Harness()
        h.down()
        for _ in 0..<50 { XCTAssertEqual(h.drag(1, 0), .suppress); XCTAssertEqual(h.drag(0, 0), .suppress) }
        XCTAssertEqual(h.drag(4, 0), .suppress)
        XCTAssertEqual(h.drag(3, 3), .pass)
    }

    // down → up (8,0) without an intermediate drag
    func testUpOutsideRadiusWithoutDragKeepsRealPosition() {
        var h = Harness()
        h.context.correctUp = true
        h.down()
        XCTAssertEqual(h.up(8, 0), .pass)
        XCTAssertEqual(h.filter.state, .idle)
    }

    // Two down/up pairs with click count 1 and 2: button events are untouched.
    func testDoubleClickPairsPassUntouched() {
        var h = Harness()
        h.context.correctUp = true
        for _ in 0..<2 {
            XCTAssertEqual(h.down(), .pass)
            XCTAssertEqual(h.up(), .pass)
        }
        XCTAssertEqual(h.filter.stats.downs, 2)
        XCTAssertEqual(h.filter.stats.ups, 2)
        XCTAssertEqual(h.filter.state, .idle)
    }

    // Modifier on mouse-down
    func testModifierOnDownBypassesWholeGesture() {
        for mod in [GestureModifiers.shift, GestureModifiers.control, GestureModifiers.option, GestureModifiers.command] {
            var h = Harness()
            h.context.correctUp = true
            XCTAssertEqual(h.down(mod), .pass)
            XCTAssertEqual(h.filter.state, .bypass)
            XCTAssertEqual(h.drag(1, 0, mod), .pass)
            XCTAssertEqual(h.drag(1, 0), .pass) // modifier released: still bypassed until mouse-up
            XCTAssertEqual(h.up(1, 0), .pass)
            XCTAssertEqual(h.filter.state, .idle)
        }
    }

    // Modifier during Pending
    func testModifierDuringPendingBypassesFromDetection() {
        var h = Harness()
        h.context.correctUp = true
        h.down()
        XCTAssertEqual(h.drag(1, 0), .suppress)
        XCTAssertEqual(h.drag(1, 1, GestureModifiers.option), .pass)
        XCTAssertEqual(h.filter.state, .bypass)
        XCTAssertEqual(h.drag(2, 0), .pass)
        XCTAssertEqual(h.up(1, 0), .pass)
    }

    func testModifierOnUpDisablesCorrection() {
        var h = Harness()
        h.context.correctUp = true
        h.down()
        h.drag(1, 0)
        XCTAssertEqual(h.up(1, 0, GestureModifiers.command), .pass)
    }

    func testCapsLockIsNotABypassModifier() {
        var h = Harness()
        let capsLock: UInt64 = 0x0001_0000
        h.down(capsLock)
        XCTAssertEqual(h.drag(1, 0, capsLock), .suppress)
    }

    // Radius changed mid-gesture
    func testRadiusChangeAppliesFromNextDown() {
        var h = Harness()
        h.down()
        h.context.radius = 10
        XCTAssertEqual(h.drag(5, 0), .pass) // the old radius 4 still applies
        h.up(5, 0)
        h.down()
        XCTAssertEqual(h.drag(5, 0), .suppress) // now 10
        XCTAssertEqual(h.drag(10, 0), .suppress)
        XCTAssertEqual(h.drag(10.5, 0), .pass)
        h.up()
    }

    // Pause, failure, lost mouse-up, new mouse-down, lone mouse-up
    func testPauseAbortLostUpRecovery() {
        var h = Harness()
        // Pause mid-gesture
        h.down()
        XCTAssertEqual(h.drag(1, 0), .suppress)
        h.context.enabled = false
        XCTAssertEqual(h.drag(1, 0), .pass)
        XCTAssertEqual(h.filter.state, .bypass)
        XCTAssertEqual(h.up(), .pass)
        // Mouse-down while paused: bypass
        XCTAssertEqual(h.down(), .pass)
        XCTAssertEqual(h.drag(1, 0), .pass)
        XCTAssertEqual(h.up(), .pass)
        h.context.enabled = true

        // Tap failure: reset mid-gesture
        h.down()
        h.filter.reset()
        XCTAssertEqual(h.filter.state, .idle)
        XCTAssertEqual(h.drag(1, 0), .pass)
        XCTAssertEqual(h.up(), .pass)

        // Lost mouse-up: a new mouse-down clears the rest
        h.down()
        XCTAssertEqual(h.drag(10, 0), .pass)
        XCTAssertEqual(h.filter.state, .dragging)
        h.down() // the mouse-up never arrived
        XCTAssertEqual(h.filter.state, .pending(origin: h.p(0, 0), radius: 4, correctUp: false))
        XCTAssertEqual(h.drag(1, 0), .suppress)
        XCTAssertEqual(h.up(), .pass)

        // Lone mouse-up and lone drag in Idle
        XCTAssertEqual(h.up(), .pass)
        XCTAssertEqual(h.drag(1, 0), .pass)
        XCTAssertEqual(h.filter.state, .idle)
    }

    func testAbortGestureOnContextChange() {
        var h = Harness()
        h.context.correctUp = true
        h.down()
        XCTAssertEqual(h.drag(1, 0), .suppress)
        h.filter.abortGesture() // app switch / display reconfiguration
        XCTAssertEqual(h.filter.state, .bypass)
        XCTAssertEqual(h.drag(1, 0), .pass)
        XCTAssertEqual(h.up(1, 0), .pass)
        // The next mouse-down is filtered again
        h.down()
        XCTAssertEqual(h.drag(1, 0), .suppress)
        h.up()
        // abort in Idle changes nothing
        h.filter.abortGesture()
        XCTAssertEqual(h.filter.state, .idle)
    }

    // Excluded app
    func testExcludedApplicationBypass() {
        var h = Harness()
        h.context.excluded = true
        h.down()
        XCTAssertEqual(h.filter.state, .bypass)
        XCTAssertEqual(h.drag(1, 0), .pass)
        h.up()
        h.context.excluded = false
        h.down()
        h.context.excluded = true // focus changed mid-gesture
        XCTAssertEqual(h.drag(1, 0), .pass)
        XCTAssertEqual(h.filter.state, .bypass)
        h.up()
    }

    // Negative and fractional coordinates, no rounding
    func testNegativeAndFractionalCoordinates() {
        var h = Harness()
        h.base = FilterPoint(x: -1440.25, y: -0.75) // second display to the left/above
        h.down()
        XCTAssertEqual(h.drag(-2.5, 3.0), .suppress)  // 6.25 + 9 = 15.25
        XCTAssertEqual(h.drag(-2.5, 3.25), .pass)     // 6.25 + 10.5625 > 16
        h.up()
        h.down()
        XCTAssertEqual(h.drag(3.99, 0), .suppress)
        XCTAssertEqual(h.drag(4.0001, 0), .pass)
        h.up()
    }

    func testRadiusBoundsInContextAreClamped() {
        var h = Harness()
        h.context.radius = 1000
        h.down()
        XCTAssertEqual(h.drag(15, 0), .suppress)
        XCTAssertEqual(h.drag(15.1, 0), .pass)
        h.up()
        h.context.radius = .nan
        h.down()
        XCTAssertEqual(h.drag(4, 0), .suppress)
        XCTAssertEqual(h.drag(4.1, 0), .pass)
        h.up()
        h.context.radius = 0
        h.down()
        XCTAssertEqual(h.drag(0.5, 0), .suppress) // 0 → minimum 1
        XCTAssertEqual(h.drag(1.5, 0), .pass)
        h.up()
    }

    func testGestureRecordHasOnlyRelativeValues() {
        var h = Harness()
        h.down()
        h.drag(1, 0); h.drag(0, 2); h.drag(-1, 1)
        h.up(1, 1)
        let g = h.filter.stats.lastGesture
        XCTAssertEqual(g?.rawDrags, 3)
        XCTAssertEqual(g?.suppressedDrags, 3)
        XCTAssertEqual(g?.maxDeviation ?? 0, 2, accuracy: 1e-9)
        XCTAssertEqual(g?.upDistance ?? 0, 2.0.squareRoot(), accuracy: 1e-9)
        XCTAssertEqual(g?.becameDrag, false)
    }

    // MARK: - Generative check

    /// Deterministic generator (SplitMix64) with a fixed seed.
    private struct SplitMix64 {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) }
        mutating func double(_ lo: Double, _ hi: Double) -> Double {
            lo + (hi - lo) * Double(next() >> 11) / Double(1 << 53)
        }
    }

    func testRandomSequencesHoldInvariants() {
        for seed: UInt64 in [1, 42, 2026, 0xC11C_C6A2D] {
            var rng = SplitMix64(state: seed)
            var filter = DragFilter()
            var inButtons = 0, outButtons = 0
            var crossedSinceDown = false

            for _ in 0..<20_000 {
                let roll = rng.int(100)
                let kind: MouseEventKind = roll < 10 ? .leftDown : (roll < 20 ? .leftUp : .leftDragged)
                let point = FilterPoint(x: rng.double(-20, 20), y: rng.double(-20, 20))
                let flags: UInt64 = rng.int(20) == 0 ? GestureModifiers.all : (rng.int(30) == 0 ? 0x10000 : 0)
                let ctx = FilterContext(enabled: rng.int(25) != 0,
                                        excluded: rng.int(40) == 0,
                                        radius: Double(rng.int(17)),
                                        correctUp: rng.int(2) == 0)
                if rng.int(200) == 0 { filter.abortGesture() }
                if rng.int(500) == 0 { filter.reset() }

                let stateBefore = filter.state
                let decision = filter.handle(kind, at: point, flags: flags, context: ctx)

                switch kind {
                case .leftDown, .leftUp:
                    inButtons += 1
                    // Button events are never dropped.
                    XCTAssertNotEqual(decision, .suppress)
                    outButtons += 1
                    if case let .passAt(q) = decision {
                        // Correction only for a mouse-up from Pending, and only to the mouse-down point.
                        XCTAssertEqual(kind, .leftUp)
                        guard case let .pending(o, r, c) = stateBefore else { return XCTFail("correction outside Pending") }
                        XCTAssertTrue(c)
                        XCTAssertEqual(q, o)
                        XCTAssertLessThanOrEqual(point.distanceSquared(to: o), r * r)
                    }
                    if kind == .leftDown { crossedSinceDown = false }
                    if kind == .leftUp { XCTAssertEqual(filter.state, .idle) }
                case .leftDragged:
                    XCTAssertFalse({ if case .passAt = decision { return true }; return false }())
                    if decision == .suppress {
                        // Only leftDragged inside Pending is dropped.
                        guard case let .pending(o, r, _) = stateBefore else { return XCTFail("suppression outside Pending") }
                        XCTAssertLessThanOrEqual(point.distanceSquared(to: o), r * r)
                        // After crossing the threshold, nothing is dropped until the next mouse-down.
                        XCTAssertFalse(crossedSinceDown)
                    } else if case .pending = stateBefore, filter.state == .dragging {
                        crossedSinceDown = true
                    }
                }
            }
            XCTAssertEqual(inButtons, outButtons)
        }
    }
}

final class FilterSettingsTests: XCTestCase {
    func testRadiusSanitization() {
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: nil), 4)
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: 7), 7)
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: 0), 4)
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: 16), 4)
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: -3), 4)
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: 6.0), 6)
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: 6.5), 4)
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: Double.infinity), 4)
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: " 12 "), 12)
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: "abc"), 4)
        XCTAssertEqual(FilterSettings.sanitizeRadius(any: [1, 2]), 4)
        XCTAssertEqual(FilterSettings.clampRadius(15), 15)
        XCTAssertEqual(FilterSettings.clampRadius(1), 1)
    }

    func testExclusionsSanitization() {
        XCTAssertEqual(FilterSettings.sanitizeExclusions(any: nil), [])
        XCTAssertEqual(FilterSettings.sanitizeExclusions(any: "com.a"), [])
        XCTAssertEqual(FilterSettings.sanitizeExclusions(any: ["com.a", " com.b ", "", 5, "COM.A", "com.b"]),
                       ["com.a", "com.b"])
    }

    func testExclusionSnapshot() {
        let snap = AppExclusionSnapshot(excludedPIDs: [100], frontmostPID: 200, frontmostExcluded: false)
        XCTAssertTrue(snap.isExcluded(targetPID: 100))   // click into an inactive excluded window
        XCTAssertFalse(snap.isExcluded(targetPID: 300))
        XCTAssertFalse(snap.isExcluded(targetPID: 0))    // target unknown → active app
        let excludedFront = AppExclusionSnapshot(excludedPIDs: [200], frontmostPID: 200, frontmostExcluded: true)
        XCTAssertTrue(excludedFront.isExcluded(targetPID: 0))
        let unknown = AppExclusionSnapshot()
        XCTAssertTrue(unknown.isExcluded(targetPID: 0))  // context unknown → bypass
    }
}
