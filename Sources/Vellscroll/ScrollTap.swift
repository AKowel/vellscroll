import AppKit
import CoreGraphics
import os
import VellscrollCore

/// Intercepts scroll events and flips them for the devices the user chose.
///
/// A `CGEvent` tap rather than a passive monitor, because this has to *change*
/// events, not just watch them — which means a `.defaultTap`, and Accessibility
/// permission.
///
/// The callback deliberately does **not** hop to the main actor. Scroll events
/// arrive in a dense stream, and queueing each one behind whatever the UI is
/// doing would add latency to every scroll and risk the system disabling the
/// tap for being slow. Instead the settings it needs are published into a lock
/// the callback can read directly.
@MainActor
final class ScrollTap {

    static let shared = ScrollTap()
    private init() {}

    private var source: CFRunLoopSource?

    var isRunning: Bool { TapRuntime.hasTap }
    var isEnabled: Bool { TapRuntime.isEnabled }

    func start() {
        guard !TapRuntime.hasTap,
              AccessibilityPermission.isTrusted,
              !SettingsStore.shared.settings.isNoOp
        else { return }

        publishSettings()

        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                           place: .headInsertEventTap,
                                           options: .defaultTap,
                                           eventsOfInterest: mask,
                                           callback: scrollTapCallback,
                                           userInfo: nil)
        else { return }

        TapRuntime.setTap(port)
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    func stop() {
        TapRuntime.disableAndClear()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
    }

    /// Start or stop to match current settings. There is no reason to sit in
    /// the event stream when every device is set to pass through untouched.
    func syncWithSettings() {
        publishSettings()
        SettingsStore.shared.settings.isNoOp ? stop() : start()
    }

    /// Snapshot of what the tap has actually handled.
    var eventCounts: (seen: Int, flipped: Int, lastContinuous: Bool) {
        let c = TapRuntime.counts.withLock { $0 }
        return (c.seen, c.flipped, c.lastWasContinuous)
    }

    /// Before/after deltas of the most recent event, to confirm the flip is
    /// coherent across all three encodings rather than only one.
    var lastDeltas: (lineIn: Int, pointIn: Int, lineOut: Int, pointOut: Int) {
        let c = TapRuntime.counts.withLock { $0 }
        return (c.lastLineIn, c.lastPointIn, c.lastLineOut, c.lastPointOut)
    }

    private func publishSettings() {
        // Read on the actor first: `withLock`'s closure is Sendable and cannot
        // reach main-actor state from inside.
        let current = SettingsStore.shared.settings
        TapRuntime.settings.withLock { $0 = current }
    }
}

// MARK: - What the callback is allowed to touch

private enum TapRuntime {

    /// Read on the event-tap thread, written on the main actor. A lock rather
    /// than an unguarded global because "it's only three booleans" is exactly
    /// the reasoning that produces real races.
    static let settings = OSAllocatedUnfairLock(initialState: ScrollSettings.standard)

    /// Counters, so "is it actually doing anything" is answerable rather than
    /// inferred. Every failure mode here is otherwise invisible.
    struct Counts: Sendable {
        var seen = 0
        var flipped = 0
        var lastWasContinuous = false
        var lastLineIn = 0
        var lastPointIn = 0
        var lastLineOut = 0
        var lastPointOut = 0
    }
    static let counts = OSAllocatedUnfairLock(initialState: Counts())

    /// `CFMachPort` is not `Sendable`. It is created and destroyed only on the
    /// main actor during start/stop, and read from the callback solely to
    /// re-enable a tap the system just disabled — a single pointer read of a
    /// value that is non-nil for the whole time the callback can run.
    nonisolated(unsafe) private static var tap: CFMachPort?

    static var hasTap: Bool { tap != nil }

    /// A tap can exist yet be disabled — the system switches one off if it is
    /// too slow, and it starts disabled if creation half-succeeded.
    static var isEnabled: Bool {
        guard let tap else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    static func setTap(_ port: CFMachPort) { tap = port }

    static func disableAndClear() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        tap = nil
    }

    /// The system disables a tap that takes too long, or on certain user input.
    /// Re-enabling is not optional: without it Vellscroll silently stops
    /// working, and the only symptom is scrolling quietly going back to normal.
    static func reenable() {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    static func transform(_ event: CGEvent) {
        let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
        let current = settings.withLock { $0 }
        let decision = ScrollPolicy.decide(isContinuous: isContinuous, settings: current)

        counts.withLock {
            $0.seen += 1
            $0.lastWasContinuous = isContinuous
            if !decision.isIdentity { $0.flipped += 1 }
        }

        guard !decision.isIdentity else { return }

        let beforeLine = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let beforePoint = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)

        if decision.invertVertical { negate(event, axis: 1) }
        if decision.invertHorizontal { negate(event, axis: 2) }

        let afterLine = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        let afterPoint = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
        counts.withLock {
            $0.lastLineIn = Int(beforeLine);  $0.lastPointIn = Int(beforePoint)
            $0.lastLineOut = Int(afterLine);  $0.lastPointOut = Int(afterPoint)
        }
    }

    /// A scroll event carries the same movement in three parallel encodings —
    /// line, pixel, and fixed-point. Flipping only one leaves apps disagreeing
    /// about which way the user scrolled, so all three move together.
    private static func negate(_ event: CGEvent, axis: Int) {
        let line: CGEventField  = axis == 1 ? .scrollWheelEventDeltaAxis1
                                            : .scrollWheelEventDeltaAxis2
        let point: CGEventField = axis == 1 ? .scrollWheelEventPointDeltaAxis1
                                            : .scrollWheelEventPointDeltaAxis2
        let fixed: CGEventField = axis == 1 ? .scrollWheelEventFixedPtDeltaAxis1
                                            : .scrollWheelEventFixedPtDeltaAxis2

        // Read all three BEFORE writing any of them. Setting one delta makes
        // CoreGraphics recompute the others, so interleaving reads and writes
        // negates the already-negated values — the line delta ends up flipped
        // while point and fixed are flipped back. Most apps read the point
        // delta, so the visible result is nothing happening at all.
        let lineValue = event.getIntegerValueField(line)
        let pointValue = event.getIntegerValueField(point)
        let fixedValue = event.getDoubleValueField(fixed)

        event.setIntegerValueField(line, value: -lineValue)
        event.setIntegerValueField(point, value: -pointValue)
        event.setDoubleValueField(fixed, value: -fixedValue)
    }
}

private let scrollTapCallback: CGEventTapCallBack = { _, type, event, _ in
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        TapRuntime.reenable()
        return nil
    case .scrollWheel:
        TapRuntime.transform(event)
        return Unmanaged.passUnretained(event)
    default:
        return Unmanaged.passUnretained(event)
    }
}
