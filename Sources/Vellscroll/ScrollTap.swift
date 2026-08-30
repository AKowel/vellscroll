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

    /// `CFMachPort` is not `Sendable`. It is created and destroyed only on the
    /// main actor during start/stop, and read from the callback solely to
    /// re-enable a tap the system just disabled — a single pointer read of a
    /// value that is non-nil for the whole time the callback can run.
    nonisolated(unsafe) private static var tap: CFMachPort?

    static var hasTap: Bool { tap != nil }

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
        guard !decision.isIdentity else { return }

        if decision.invertVertical { negate(event, axis: 1) }
        if decision.invertHorizontal { negate(event, axis: 2) }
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

        event.setIntegerValueField(line, value: -event.getIntegerValueField(line))
        event.setIntegerValueField(point, value: -event.getIntegerValueField(point))
        event.setDoubleValueField(fixed, value: -event.getDoubleValueField(fixed))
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
