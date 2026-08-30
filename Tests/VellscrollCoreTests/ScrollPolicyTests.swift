import Foundation
import Testing
@testable import VellscrollCore

@Suite("Scroll source classification")
struct ScrollSourceTests {

    @Test("continuous events are gesture surfaces, discrete ones are wheels")
    func classification() {
        #expect(ScrollSource.classify(isContinuous: true) == .trackpad)
        #expect(ScrollSource.classify(isContinuous: false) == .mouse)
    }
}

@Suite("Scroll policy")
struct ScrollPolicyTests {

    @Test("the default inverts the mouse and leaves the trackpad alone")
    func defaultSettings() {
        let s = ScrollSettings.standard
        #expect(ScrollPolicy.shouldInvertVertical(source: .mouse, settings: s))
        #expect(!ScrollPolicy.shouldInvertVertical(source: .trackpad, settings: s))
    }

    @Test("each device is controlled independently")
    func independentDevices() {
        let trackpadOnly = ScrollSettings(invertMouse: false, invertTrackpad: true)
        #expect(!ScrollPolicy.shouldInvertVertical(source: .mouse, settings: trackpadOnly))
        #expect(ScrollPolicy.shouldInvertVertical(source: .trackpad, settings: trackpadOnly))

        let both = ScrollSettings(invertMouse: true, invertTrackpad: true)
        #expect(ScrollPolicy.shouldInvertVertical(source: .mouse, settings: both))
        #expect(ScrollPolicy.shouldInvertVertical(source: .trackpad, settings: both))
    }

    @Test("horizontal inversion only applies where vertical already does")
    func horizontalFollowsVertical() {
        // Horizontal is on, but the mouse is not being inverted at all.
        let s = ScrollSettings(invertMouse: false, invertTrackpad: true, invertHorizontal: true)
        #expect(!ScrollPolicy.shouldInvertHorizontal(source: .mouse, settings: s))
        #expect(ScrollPolicy.shouldInvertHorizontal(source: .trackpad, settings: s))
    }

    @Test("horizontal stays untouched unless explicitly enabled")
    func horizontalOffByDefault() {
        let s = ScrollSettings.standard
        #expect(!ScrollPolicy.shouldInvertHorizontal(source: .mouse, settings: s))
    }

    @Test("a decision covers both axes in one call")
    func decisions() {
        let s = ScrollSettings(invertMouse: true, invertTrackpad: false, invertHorizontal: true)
        let mouse = ScrollPolicy.decide(isContinuous: false, settings: s)
        #expect(mouse.invertVertical)
        #expect(mouse.invertHorizontal)
        #expect(!mouse.isIdentity)

        let trackpad = ScrollPolicy.decide(isContinuous: true, settings: s)
        #expect(!trackpad.invertVertical)
        #expect(!trackpad.invertHorizontal)
        #expect(trackpad.isIdentity, "an untouched device must produce no change at all")
    }

    @Test("turning everything off is recognised as doing nothing")
    func noOpDetection() {
        #expect(ScrollSettings(invertMouse: false, invertTrackpad: false).isNoOp)
        #expect(!ScrollSettings.standard.isNoOp)
        // Horizontal alone must not make it look like there is work to do.
        #expect(ScrollSettings(invertMouse: false, invertTrackpad: false,
                               invertHorizontal: true).isNoOp)
    }

    @Test("settings survive a round trip through storage")
    func codable() throws {
        let s = ScrollSettings(invertMouse: false, invertTrackpad: true, invertHorizontal: true)
        let data = try JSONEncoder().encode(s)
        #expect(try JSONDecoder().decode(ScrollSettings.self, from: data) == s)
    }
}
