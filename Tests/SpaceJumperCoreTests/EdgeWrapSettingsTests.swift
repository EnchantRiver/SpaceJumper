import Testing
@testable import SpaceJumperCore

@Suite struct EdgeWrapSettingsTests {
    @Test func defaultsMatchExpectedValues() {
        let settings = EdgeWrapSettings()
        #expect(settings == EdgeWrapSettings.defaults)
        #expect(settings.wrapDelayMilliseconds == 500)
        #expect(settings.skipEdgeBounce == false)
        #expect(settings.holdCancelEnabled == true)
        #expect(settings.holdCancelMilliseconds == 350)
        #expect(settings.isDefault == true)
        #expect(settings.settleDelay == 0.50)
        #expect(settings.holdCancelDuration == 0.35)
    }

    @Test func initClampsWrapDelayAndHoldCancel() {
        #expect(EdgeWrapSettings(wrapDelayMilliseconds: -50).wrapDelayMilliseconds == 400)
        #expect(EdgeWrapSettings(wrapDelayMilliseconds: 300).wrapDelayMilliseconds == 400)
        #expect(EdgeWrapSettings(wrapDelayMilliseconds: 400).wrapDelayMilliseconds == 400)
        #expect(EdgeWrapSettings(wrapDelayMilliseconds: 500).wrapDelayMilliseconds == 500)
        #expect(EdgeWrapSettings(wrapDelayMilliseconds: 700).wrapDelayMilliseconds == 700)
        #expect(EdgeWrapSettings(wrapDelayMilliseconds: 999).wrapDelayMilliseconds == 700)

        #expect(EdgeWrapSettings(holdCancelMilliseconds: 50).holdCancelMilliseconds == 200)
        #expect(EdgeWrapSettings(holdCancelMilliseconds: 1500).holdCancelMilliseconds == 800)
        #expect(EdgeWrapSettings(holdCancelMilliseconds: 200).holdCancelMilliseconds == 200)
        #expect(EdgeWrapSettings(holdCancelMilliseconds: 500).holdCancelMilliseconds == 500)
        #expect(EdgeWrapSettings(holdCancelMilliseconds: 800).holdCancelMilliseconds == 800)
    }

    @Test func mutationClampsWrapDelayAndHoldCancel() {
        var settings = EdgeWrapSettings()

        settings.wrapDelayMilliseconds = -50
        #expect(settings.wrapDelayMilliseconds == 400)
        settings.wrapDelayMilliseconds = 300
        #expect(settings.wrapDelayMilliseconds == 400)
        settings.wrapDelayMilliseconds = 400
        #expect(settings.wrapDelayMilliseconds == 400)
        settings.wrapDelayMilliseconds = 500
        #expect(settings.wrapDelayMilliseconds == 500)
        settings.wrapDelayMilliseconds = 700
        #expect(settings.wrapDelayMilliseconds == 700)
        settings.wrapDelayMilliseconds = 999
        #expect(settings.wrapDelayMilliseconds == 700)

        settings.holdCancelMilliseconds = 50
        #expect(settings.holdCancelMilliseconds == 200)
        settings.holdCancelMilliseconds = 1500
        #expect(settings.holdCancelMilliseconds == 800)
        settings.holdCancelMilliseconds = 200
        #expect(settings.holdCancelMilliseconds == 200)
        settings.holdCancelMilliseconds = 500
        #expect(settings.holdCancelMilliseconds == 500)
        settings.holdCancelMilliseconds = 800
        #expect(settings.holdCancelMilliseconds == 800)
    }

    @Test func disablingHoldCancelClearsDurationAndIsNotDefault() {
        var settings = EdgeWrapSettings()
        settings.holdCancelEnabled = false

        #expect(settings.holdCancelDuration == nil)
        #expect(settings.isDefault == false)
    }

    @Test func enablingSkipEdgeBounceIsNotDefault() {
        var settings = EdgeWrapSettings()
        #expect(settings.skipEdgeBounce == false)

        settings.skipEdgeBounce = true

        #expect(settings.isDefault == false)
    }

    @Test func restoreDefaultsResetsAllProperties() {
        var settings = EdgeWrapSettings(
            wrapDelayMilliseconds: 420,
            skipEdgeBounce: true,
            holdCancelEnabled: false,
            holdCancelMilliseconds: 500
        )
        #expect(settings.isDefault == false)

        settings.restoreDefaults()

        #expect(settings == EdgeWrapSettings.defaults)
        #expect(settings.wrapDelayMilliseconds == 500)
        #expect(settings.skipEdgeBounce == false)
        #expect(settings.holdCancelEnabled == true)
        #expect(settings.holdCancelMilliseconds == 350)
        #expect(settings.isDefault == true)
    }

    @Test func defaultsMatchCoreConstants() {
        #expect(EdgeWrapSettings.defaults.settleDelay == NativeDesktopShortcut.swipeSettleDelay)
        #expect(EdgeWrapSettings.defaults.holdCancelDuration == SwipeInterceptor.defaultHoldCancelDuration)
    }
}
