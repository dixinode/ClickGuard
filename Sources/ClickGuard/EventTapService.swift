import CoreGraphics
import Foundation
import os
import ClickGuardCore

/// Immutable settings snapshot for the callback. Prepared on the main thread,
/// delivered to the tap thread via CFRunLoopPerformBlock.
struct TapConfig: Equatable {
    var enabled: Bool
    var radius: Double
    var correctUp: Bool
    var apps: AppExclusionSnapshot
}

/// Messages from the tap thread to the main thread (asynchronous, never blocking).
enum TapNotice {
    /// macOS disabled the tap (timeout or user input); it has been re-enabled.
    case recovered(count: Int)
    /// Three disables within a minute: the filter stays off until resumed manually.
    case suspendedAfterFailures
}

/// All tap-thread state. Every field except `published` is read and written on the tap thread only.
final class TapContext {
    var filter = DragFilter()
    var config: TapConfig
    var port: CFMachPort?
    var source: CFRunLoopSource?
    var suspended = false
    private var disableTimes: [CFAbsoluteTime] = []
    private let notify: (TapNotice) -> Void

    /// Totals for the test window. The only field read from the main thread.
    let published = OSAllocatedUnfairLock(initialState: FilterStats())

    init(config: TapConfig, notify: @escaping (TapNotice) -> Void) {
        self.config = config
        self.notify = notify
    }

    /// Handles one event. No disk, network, UserDefaults, Accessibility or UI access.
    @inline(__always)
    func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // Check special events before reading coordinates.
        let kind: MouseEventKind
        switch type {
        case .leftMouseDown: kind = .leftDown
        case .leftMouseDragged: kind = .leftDragged
        case .leftMouseUp: kind = .leftUp
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            handleDisabled()
            return Unmanaged.passUnretained(event)
        default:
            return Unmanaged.passUnretained(event)
        }
        if suspended { return Unmanaged.passUnretained(event) }

        let location = event.location
        let targetPID = Int32(truncatingIfNeeded: event.getIntegerValueField(.eventTargetUnixProcessID))
        let context = FilterContext(enabled: config.enabled,
                                    excluded: config.apps.isExcluded(targetPID: targetPID),
                                    radius: config.radius,
                                    correctUp: config.correctUp)
        let decision = filter.handle(kind,
                                     at: FilterPoint(x: Double(location.x), y: Double(location.y)),
                                     flags: event.flags.rawValue,
                                     context: context)
        let stats = filter.stats
        published.withLock { $0 = stats }

        switch decision {
        case .pass:
            return Unmanaged.passUnretained(event)
        case .suppress:
            return nil
        case let .passAt(point):
            // Only the location changes; timestamp, button, flags and clickState are preserved.
            event.location = CGPoint(x: point.x, y: point.y)
            return Unmanaged.passUnretained(event)
        }
    }

    /// macOS disabled the tap: re-enable it, but no more than twice a minute.
    private func handleDisabled() {
        filter.reset()
        let now = CFAbsoluteTimeGetCurrent()
        disableTimes = disableTimes.filter { now - $0 < 60 }
        disableTimes.append(now)
        if disableTimes.count >= 3 {
            suspended = true
            notify(.suspendedAfterFailures)
        } else if let port {
            CGEvent.tapEnable(tap: port, enable: true)
            notify(.recovered(count: disableTimes.count))
        }
    }
}

/// Quartz C callback. userInfo is the TapContext, retained until the thread stops.
private func clickGuardTapCallback(proxy: CGEventTapProxy,
                                   type: CGEventType,
                                   event: CGEvent,
                                   userInfo: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let context = Unmanaged<TapContext>.fromOpaque(userInfo).takeUnretainedValue()
    return context.handle(type: type, event: event)
}

/// One active Quartz event tap per process, on a dedicated thread with its own CFRunLoop.
final class EventTapService {
    enum StartResult: Equatable {
        case started
        case alreadyRunning
        case failed
    }

    private final class StartBox {
        var runLoop: CFRunLoop?
        var port: CFMachPort?
    }

    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private var port: CFMachPort?
    private var context: TapContext?
    private var retainedContext: Unmanaged<TapContext>?
    private var exitSignal: DispatchSemaphore?

    /// Called on the main thread.
    var onNotice: ((TapNotice) -> Void)?

    var isRunning: Bool { context != nil }

    /// The tap exists and macOS keeps it enabled.
    var isTapEnabled: Bool {
        guard let port else { return false }
        return CGEvent.tapIsEnabled(tap: port)
    }

    func start(config: TapConfig) -> StartResult {
        guard context == nil else { return .alreadyRunning }

        let ctx = TapContext(config: config) { [weak self] notice in
            DispatchQueue.main.async { self?.onNotice?(notice) }
        }
        let retained = Unmanaged.passRetained(ctx)
        let started = DispatchSemaphore(value: 0)
        let exited = DispatchSemaphore(value: 0)
        let box = StartBox()

        let mask: CGEventMask =
            (1 << CGEventMask(CGEventType.leftMouseDown.rawValue)) |
            (1 << CGEventMask(CGEventType.leftMouseDragged.rawValue)) |
            (1 << CGEventMask(CGEventType.leftMouseUp.rawValue))

        let thread = Thread {
            if let port = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                            place: .headInsertEventTap,
                                            options: .defaultTap,
                                            eventsOfInterest: mask,
                                            callback: clickGuardTapCallback,
                                            userInfo: retained.toOpaque()),
               let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) {
                let rl = CFRunLoopGetCurrent()
                ctx.port = port
                ctx.source = source
                CFRunLoopAddSource(rl, source, .commonModes)
                CGEvent.tapEnable(tap: port, enable: true)
                box.runLoop = rl
                box.port = port
                started.signal()
                CFRunLoopRun()
            } else {
                started.signal()
            }
            exited.signal()
        }
        thread.name = "ClickGuard.EventTap"
        thread.qualityOfService = .userInteractive
        thread.start()
        started.wait()

        guard let rl = box.runLoop, let port = box.port else {
            exited.wait()
            retained.release()
            return .failed
        }
        self.thread = thread
        self.runLoop = rl
        self.port = port
        self.context = ctx
        self.retainedContext = retained
        self.exitSignal = exited
        return .started
    }

    /// Stop the filter: disable the tap, remove the source, invalidate the port,
    /// stop the run loop and release the context. No synthetic mouse-up is posted.
    func stop() {
        guard let rl = runLoop, let ctx = context else { return }
        CFRunLoopPerformBlock(rl, CFRunLoopMode.commonModes.rawValue) {
            if let port = ctx.port {
                CGEvent.tapEnable(tap: port, enable: false)
                if let source = ctx.source {
                    CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
                }
                CFMachPortInvalidate(port)
            }
            ctx.port = nil
            ctx.source = nil
            ctx.filter.reset()
            CFRunLoopStop(CFRunLoopGetCurrent())
        }
        CFRunLoopWakeUp(rl)
        let finished = exitSignal?.wait(timeout: .now() + 2) == .success
        // Release userInfo only once the callback can no longer run.
        if finished { retainedContext?.release() }
        retainedContext = nil
        context = nil
        runLoop = nil
        port = nil
        thread = nil
        exitSignal = nil
    }

    private func perform(_ block: @escaping (TapContext) -> Void) {
        guard let rl = runLoop, let ctx = context else { return }
        CFRunLoopPerformBlock(rl, CFRunLoopMode.commonModes.rawValue) { block(ctx) }
        CFRunLoopWakeUp(rl)
    }

    /// New settings snapshot. Radius and mode are captured on mouse-down, so
    /// a change takes effect from the next press.
    func update(config: TapConfig) {
        perform { $0.config = config }
    }

    /// Stop filtering the current gesture until the next mouse-down.
    func abortGesture() {
        perform { $0.filter.abortGesture() }
    }

    func resetStats() {
        perform { ctx in
            ctx.filter.resetStats()
            ctx.published.withLock { $0 = FilterStats() }
        }
    }

    /// Totals for the test window (main thread).
    func stats() -> FilterStats? {
        context?.published.withLock { $0 }
    }
}
