import Foundation
import Testing
@testable import SpaceJumperCore

private func began() -> DockSwipeEvent { DockSwipeEvent(phase: .began) }
private func changed(_ progress: Double) -> DockSwipeEvent { DockSwipeEvent(phase: .changed, progress: progress) }
private func ended(velocity: Double = 0) -> DockSwipeEvent { DockSwipeEvent(phase: .ended, velocity: velocity) }

@Suite struct SwipeInterceptorTests {
    @Test func oneSwipeSwitchesOnceAndHidesItFromTheDock() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true)
        #expect(interceptor.handle(began()) == .drop)
        #expect(interceptor.handleCompanionGesture() == .drop)
        #expect(interceptor.handle(changed(0)) == .drop)
        #expect(interceptor.handle(changed(0.02)) == SwipeVerdict(.drop, switchDirection: .right))
        #expect(interceptor.handle(changed(0.3)) == .drop)
        #expect(interceptor.handle(changed(0.6)) == .drop)
        #expect(interceptor.handle(ended(velocity: 4)) == SwipeVerdict(.passWithoutMotion))
        #expect(!interceptor.isTracking)
        #expect(interceptor.handleCompanionGesture() == .pass)
    }

    @Test func negativeProgressIsLeft() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true)
        _ = interceptor.handle(began())
        #expect(interceptor.handle(changed(-0.01)).switchDirection == .left)
    }

    /// A quick flick can end before any Changed event moved.
    @Test func endedVelocitySwitchesWhenProgressNeverMoved() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true)
        _ = interceptor.handle(began())
        #expect(interceptor.handle(ended(velocity: -3)) == SwipeVerdict(.passWithoutMotion, switchDirection: .left))
    }

    @Test func endedWithoutAnyMotionDoesNotSwitch() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true)
        _ = interceptor.handle(began())
        #expect(interceptor.handle(ended()) == SwipeVerdict(.passWithoutMotion))
    }

    @Test func beforeMacOS27TheEndedEventIsDropped() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: false)
        _ = interceptor.handle(began())
        _ = interceptor.handle(changed(0.1))
        #expect(interceptor.handle(ended(velocity: 2)) == .drop)
    }


    @Test func swipesBeganInAppExposeAreLeftToTheDock() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true)
        #expect(interceptor.handle(began(), leftToDock: true) == .pass)
        #expect(interceptor.handleCompanionGesture() == .pass)
        #expect(interceptor.handle(changed(0.2)) == .pass)
        #expect(interceptor.handle(ended(velocity: 2)) == .pass)
    }

    @Test func dockExposeViews() {
        #expect(DockExposeView(topLevelIdentifiers: []) == DockExposeView.none)
        #expect(DockExposeView(topLevelIdentifiers: ["mc"]) == .missionControl)
        #expect(DockExposeView(topLevelIdentifiers: ["appexpose"]) == .appExpose)
        #expect(DockExposeView.appExpose.leavesSwipesToDock)
        #expect(!DockExposeView.missionControl.leavesSwipesToDock)
        #expect(!DockExposeView.none.leavesSwipesToDock)
    }

    /// macOS 27.2.1 switches Spaces in App Exposé itself; before, the Dock
    /// is asked.
    @Test func theDockIsAskedBeforeMacOS27_2_1() {
        func v(_ major: Int, _ minor: Int, _ patch: Int) -> OperatingSystemVersion {
            OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: patch)
        }
        #expect(DockExposeView.isAskedOnSwipe(macOS: v(15, 7, 0)))
        #expect(DockExposeView.isAskedOnSwipe(macOS: v(26, 4, 1)))
        #expect(DockExposeView.isAskedOnSwipe(macOS: v(27, 0, 1)))
        #expect(DockExposeView.isAskedOnSwipe(macOS: v(27, 2, 0)))
        #expect(!DockExposeView.isAskedOnSwipe(macOS: v(27, 2, 1)))
        #expect(!DockExposeView.isAskedOnSwipe(macOS: v(27, 3, 0)))
        #expect(!DockExposeView.isAskedOnSwipe(macOS: v(28, 0, 0)))
    }

    @Test func cancelledEndsTracking() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true)
        _ = interceptor.handle(began())
        #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled)) == .drop)
        #expect(interceptor.handle(changed(0.2)) == .pass)
    }

    /// Events of a swipe that began while the tap was off reach the Dock.
    @Test func eventsWithoutABeganPassThrough() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true)
        #expect(interceptor.handle(changed(0.2)) == .pass)
        #expect(interceptor.handle(ended(velocity: 2)) == .pass)
        #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled)) == .pass)
    }

    @Test func unknownPhasesFollowTheTracking() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true)
        #expect(interceptor.handle(DockSwipeEvent(phase: .mayBegin)) == .pass)
        #expect(interceptor.handle(DockSwipeEvent(phase: nil)) == .pass)
        _ = interceptor.handle(began())
        #expect(interceptor.handle(DockSwipeEvent(phase: nil)) == .drop)
    }

    @Test func eachSwipeSwitchesAgain() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true)
        for _ in 0..<2 {
            _ = interceptor.handle(began())
            #expect(interceptor.handle(changed(0.1)).switchDirection == .right)
            _ = interceptor.handle(ended(velocity: 1))
        }
    }

    @Test func wrapOnlyFallbackInterceptsEdgeSwipesInBothDirectionsOnce() {
        for (progress, direction) in [(-0.01, Direction.left), (0.01, Direction.right)] {
            var interceptor = SwipeInterceptor(
                passesEndedWithoutMotion: true,
                mode: .wrapAroundOnly
            )
            let atBoundary: (Direction) -> Bool = { $0 == direction }

            #expect(interceptor.handle(began(), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handle(changed(0), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handleCompanionGesture() == .pass)
            #expect(interceptor.handle(changed(progress), shouldWrap: atBoundary)
                    == SwipeVerdict(.drop, switchDirection: direction))
            #expect(interceptor.handleCompanionGesture() == .drop)
            #expect(interceptor.handle(changed(progress * 2), shouldWrap: atBoundary) == .drop)
            #expect(interceptor.handle(ended(velocity: progress), shouldWrap: atBoundary)
                    == SwipeVerdict(.passWithoutMotion))
            #expect(!interceptor.isTracking)
        }
    }

    @Test func wrapOnlyFallbackPassesNonEdgeSwipesToTheDock() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .wrapAroundOnly)
        let noBoundary: (Direction) -> Bool = { _ in false }

        #expect(interceptor.handle(began(), shouldWrap: noBoundary) == .pass)
        #expect(interceptor.handleCompanionGesture() == .pass)
        #expect(interceptor.handle(changed(0.02), shouldWrap: noBoundary) == .pass)
        #expect(interceptor.handleCompanionGesture() == .pass)
        #expect(interceptor.handle(changed(0.3), shouldWrap: noBoundary) == .pass)
        #expect(interceptor.handle(ended(velocity: 2), shouldWrap: noBoundary) == .pass)
        #expect(!interceptor.isTracking)
    }

    @Test func wrapOnlyCancellationResetsTrackingWithoutDuplicateSwitches() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .wrapAroundOnly)
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(changed(-0.01), shouldWrap: atLeftBoundary)
                == SwipeVerdict(.drop, switchDirection: .left))
        #expect(interceptor.handleCompanionGesture() == .drop)
        #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled), shouldWrap: atLeftBoundary) == .pass)
        #expect(!interceptor.isTracking)
        #expect(interceptor.handleCompanionGesture() == .pass)
        #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)

        #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(changed(-0.01), shouldWrap: atLeftBoundary)
                == SwipeVerdict(.drop, switchDirection: .left))
        #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .drop)
        #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled), shouldWrap: atLeftBoundary) == .pass)
        #expect(!interceptor.isTracking)
    }

    @Test func listenOnlyWrapAroundNeitherDropsNorModifiesEvents() {
        for passesEndedWithoutMotion in [false, true] {
            var interceptor = SwipeInterceptor(
                passesEndedWithoutMotion: passesEndedWithoutMotion,
                mode: .listenOnlyWrapAround
            )
            let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

            #expect(interceptor.handle(DockSwipeEvent(phase: .mayBegin), shouldWrap: atLeftBoundary).action == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: nil), shouldWrap: atLeftBoundary).action == .pass)
            #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handleCompanionGesture() == .pass)
            #expect(interceptor.handle(changed(0), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handleCompanionGesture() == .pass)

            let endVerdict = interceptor.handle(ended(velocity: -2), shouldWrap: atLeftBoundary)
            #expect(endVerdict == SwipeVerdict(.pass, switchDirection: .left))
            #expect(interceptor.handleCompanionGesture() == .pass)

            _ = interceptor.handle(began(), shouldWrap: atLeftBoundary)
            #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled), shouldWrap: atLeftBoundary) == .pass)

            #expect(interceptor.handle(began(), leftToDock: true, shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: -2), shouldWrap: atLeftBoundary) == .pass)
        }
    }

    @Test func listenOnlyWrapAroundTriggersOutwardFirstAndLastOnlyOnceAtEnd() {
        for (progress, direction) in [(-0.01, Direction.left), (0.01, Direction.right)] {
            var interceptor = SwipeInterceptor(
                passesEndedWithoutMotion: false,
                mode: .listenOnlyWrapAround
            )
            let atBoundary: (Direction) -> Bool = { $0 == direction }

            #expect(interceptor.handle(began(), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handle(changed(0), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handle(changed(progress), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handle(changed(progress * 2), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: progress), shouldWrap: atBoundary)
                    == SwipeVerdict(.pass, switchDirection: direction))
            #expect(!interceptor.isTracking)

            // Flick without Changed events uses Ended velocity once at the end.
            #expect(interceptor.handle(began(), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: progress), shouldWrap: atBoundary)
                    == SwipeVerdict(.pass, switchDirection: direction))
            #expect(!interceptor.isTracking)

            // Ended with zero velocity falls back to last Changed direction.
            #expect(interceptor.handle(began(), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handle(changed(progress), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: 0), shouldWrap: atBoundary)
                    == SwipeVerdict(.pass, switchDirection: direction))
            #expect(!interceptor.isTracking)

            // Ended without any motion does not switch.
            #expect(interceptor.handle(began(), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handle(ended(), shouldWrap: atBoundary) == .pass)
            #expect(!interceptor.isTracking)
        }
    }

    @Test func listenOnlyWrapAroundCancellationDoesNotTriggerAndResetsTracking() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled), shouldWrap: atLeftBoundary) == .pass)
        #expect(!interceptor.isTracking)
        #expect(interceptor.handleCompanionGesture() == .pass)
        #expect(interceptor.handle(ended(velocity: -2), shouldWrap: atLeftBoundary) == .pass)

        #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(ended(velocity: -2), shouldWrap: atLeftBoundary)
                == SwipeVerdict(.pass, switchDirection: .left))
        #expect(!interceptor.isTracking)
    }

    @Test func listenOnlyWrapAroundReversalCases() {
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        // Initially inward, then turning outward before ending outward: triggers outward.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(0.2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(-0.1), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: -1), shouldWrap: atLeftBoundary)
                    == SwipeVerdict(.pass, switchDirection: .left))
        }

        // Inward Changed followed immediately by outward velocity at Ended: must not trigger.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(0.2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: -1), shouldWrap: atLeftBoundary) == .pass)
        }

        // Outward Changed followed by inward velocity at Ended: must not trigger.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: 1), shouldWrap: atLeftBoundary) == .pass)
        }

        // Outward Changed turning inward in Changed and ending inward: must not trigger.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(0.1), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: 1), shouldWrap: atLeftBoundary) == .pass)
        }
    }

    @Test func listenOnlyWrapAroundNonEdgeLandingOnEdgeDoesNotTrigger() {
        // Started on a middle Space, landed on the left edge before Ended.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            var isAtLeftEdge = false
            let shouldWrap: (Direction) -> Bool = { $0 == .left && isAtLeftEdge }

            #expect(interceptor.handle(began(), shouldWrap: shouldWrap) == .pass)
            #expect(interceptor.handle(changed(-0.3), shouldWrap: shouldWrap) == .pass)
            isAtLeftEdge = true
            #expect(interceptor.handle(ended(velocity: -2), shouldWrap: shouldWrap) == .pass)
            #expect(!interceptor.isTracking)
        }

        // Started on the right edge, swiped left onto the left edge before Ended.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            var currentEdge: Direction? = .right
            let shouldWrap: (Direction) -> Bool = { $0 == currentEdge }

            #expect(interceptor.handle(began(), shouldWrap: shouldWrap) == .pass)
            #expect(interceptor.handle(changed(-0.5), shouldWrap: shouldWrap) == .pass)
            currentEdge = .left
            #expect(interceptor.handle(ended(velocity: -2), shouldWrap: shouldWrap) == .pass)
            #expect(!interceptor.isTracking)
        }
    }

    @Test func listenOnlyWrapAroundMissingAndRepeatedPhases() {
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        // Missing Began: Changed, Ended, and Cancelled pass without triggering.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: -2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled), shouldWrap: atLeftBoundary) == .pass)
            #expect(!interceptor.isTracking)
        }

        // Repeated Ended only triggers on the first Ended.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: -2), shouldWrap: atLeftBoundary)
                    == SwipeVerdict(.pass, switchDirection: .left))
            #expect(interceptor.handle(ended(velocity: -2), shouldWrap: atLeftBoundary) == .pass)
            #expect(!interceptor.isTracking)
        }

        // Repeated Cancelled stays idle and does not trigger.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled), shouldWrap: atLeftBoundary) == .pass)
            #expect(!interceptor.isTracking)
        }

        // Repeated Began resets prior gesture state (and leftToDock).
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(began(), leftToDock: true, shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: 0), shouldWrap: atLeftBoundary) == .pass)
            #expect(!interceptor.isTracking)
        }

        // Unknown / mayBegin phases mid-swipe pass without disturbing tracking.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .mayBegin), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: nil), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(changed(-0.2), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: -2), shouldWrap: atLeftBoundary)
                    == SwipeVerdict(.pass, switchDirection: .left))
        }
    }

    @Test func listenOnlyWrapAroundRechecksBoundaryAtEnd() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
        var isAtLeftEdge = true
        let shouldWrap: (Direction) -> Bool = { $0 == .left && isAtLeftEdge }

        #expect(interceptor.handle(began(), shouldWrap: shouldWrap) == .pass)
        #expect(interceptor.handle(changed(-0.2), shouldWrap: shouldWrap) == .pass)
        isAtLeftEdge = false
        #expect(interceptor.handle(ended(velocity: -2), shouldWrap: shouldWrap) == .pass)
        #expect(!interceptor.isTracking)
    }

    @Test func listenOnlyWrapAroundQuickFlickWrapsCleanly() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 1.000), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.08, timestamp: 1.010), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.18, timestamp: 1.040), shouldWrap: atLeftBoundary) == .pass)
        let verdict = interceptor.handle(
            DockSwipeEvent(phase: .ended, progress: -0.20, velocity: -2.0, timestamp: 1.070),
            shouldWrap: atLeftBoundary
        )
        #expect(verdict == SwipeVerdict(.pass, switchDirection: .left))
        #expect(interceptor.lastCancelReason == nil)
    }

    @Test func listenOnlyWrapAroundHoldDurationCancelsWrap() {
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        // 400 ms continuously advancing outward swipe (>= 350 ms default).
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 1.000), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.05, timestamp: 1.010), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.12, timestamp: 1.150), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.20, timestamp: 1.290), shouldWrap: atLeftBoundary) == .pass)
            let verdict = interceptor.handle(
                DockSwipeEvent(phase: .ended, progress: -0.25, velocity: -1.0, timestamp: 1.410),
                shouldWrap: atLeftBoundary
            )
            #expect(verdict.switchDirection == nil)
            #expect(interceptor.lastCancelReason == "holdDuration")
        }

        // 1300 ms continuously advancing outward swipe.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 10.000), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.05, timestamp: 10.010), shouldWrap: atLeftBoundary) == .pass)
            var t = 10.210
            var p = -0.10
            while t < 11.300 {
                #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: p, timestamp: t), shouldWrap: atLeftBoundary) == .pass)
                t += 0.200
                p -= 0.05
            }
            let verdict = interceptor.handle(
                DockSwipeEvent(phase: .ended, progress: p, velocity: -0.5, timestamp: 11.310),
                shouldWrap: atLeftBoundary
            )
            #expect(verdict.switchDirection == nil)
            #expect(interceptor.lastCancelReason == "holdDuration")
        }
    }

    @Test func listenOnlyWrapAroundHoldDwellCancelsWrap() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 1.000), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.200, timestamp: 1.010), shouldWrap: atLeftBoundary) == .pass)
        // Micro-jitter <= 0.005 does not reset the dwell timer.
        #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.204, timestamp: 1.100), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.198, timestamp: 1.180), shouldWrap: atLeftBoundary) == .pass)
        let verdict = interceptor.handle(
            DockSwipeEvent(phase: .ended, progress: -0.202, velocity: -0.5, timestamp: 1.230),
            shouldWrap: atLeftBoundary
        )
        #expect(verdict.switchDirection == nil)
        #expect(interceptor.lastCancelReason == "holdDwell")
    }

    @Test func listenOnlyWrapAroundPullBackAndReversalSetCancelReason() {
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        // Pulling back below 75% of peak outward progress.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 1.000), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.40, timestamp: 1.010), shouldWrap: atLeftBoundary) == .pass)
            let verdict = interceptor.handle(
                DockSwipeEvent(phase: .ended, progress: -0.25, velocity: -0.5, timestamp: 1.050),
                shouldWrap: atLeftBoundary
            )
            #expect(verdict.switchDirection == nil)
            #expect(interceptor.lastCancelReason == "pulledBack")
        }

        // Reversing outward direction mid-swipe cancels even if ending outward again.
        do {
            var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
            #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 1.000), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.20, timestamp: 1.010), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: 0.10, timestamp: 1.030), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.15, timestamp: 1.050), shouldWrap: atLeftBoundary) == .pass)
            let verdict = interceptor.handle(
                DockSwipeEvent(phase: .ended, progress: -0.15, velocity: -1.0, timestamp: 1.070),
                shouldWrap: atLeftBoundary
            )
            #expect(verdict.switchDirection == nil)
            #expect(interceptor.lastCancelReason == "reversed")
        }
    }

    @Test func listenOnlyWrapAroundEndedWithZeroProgressDoesNotTriggerPullBack() {
        var interceptor = SwipeInterceptor(passesEndedWithoutMotion: true, mode: .listenOnlyWrapAround)
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 1.000), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.20, timestamp: 1.010), shouldWrap: atLeftBoundary) == .pass)
        let verdict = interceptor.handle(
            DockSwipeEvent(phase: .ended, progress: 0, velocity: -1.0, timestamp: 1.050),
            shouldWrap: atLeftBoundary
        )
        #expect(verdict == SwipeVerdict(.pass, switchDirection: .left))
        #expect(interceptor.lastCancelReason == nil)
    }

    @Test func listenOnlyWrapAroundDisabledHoldCancelAllowsLongSwipeButStillCancelsPullBack() {
        var interceptor = SwipeInterceptor(
            passesEndedWithoutMotion: true,
            mode: .listenOnlyWrapAround,
            holdCancelDuration: nil
        )
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        // 1300 ms outward swipe wraps when hold cancel is disabled.
        #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 2.000), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.20, timestamp: 2.010), shouldWrap: atLeftBoundary) == .pass)
        let longVerdict = interceptor.handle(
            DockSwipeEvent(phase: .ended, progress: -0.20, velocity: -1.0, timestamp: 3.310),
            shouldWrap: atLeftBoundary
        )
        #expect(longVerdict == SwipeVerdict(.pass, switchDirection: .left))
        #expect(interceptor.lastCancelReason == nil)

        // Pull-back still cancels even with hold cancel disabled.
        #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 4.000), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.40, timestamp: 4.010), shouldWrap: atLeftBoundary) == .pass)
        let pullBackVerdict = interceptor.handle(
            DockSwipeEvent(phase: .ended, progress: -0.20, velocity: -0.5, timestamp: 4.060),
            shouldWrap: atLeftBoundary
        )
        #expect(pullBackVerdict.switchDirection == nil)
        #expect(interceptor.lastCancelReason == "pulledBack")
    }

    @Test func listenOnlyWrapAroundCustomHoldCancelDurationScalesBothThresholds() {
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        // Custom 0.60 s limit: 450 ms continuously advancing wraps cleanly (dwell 150 ms < 360 ms).
        do {
            var interceptor = SwipeInterceptor(
                passesEndedWithoutMotion: true,
                mode: .listenOnlyWrapAround,
                holdCancelDuration: 0.60
            )
            #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 1.000), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.05, timestamp: 1.010), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.12, timestamp: 1.160), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.20, timestamp: 1.310), shouldWrap: atLeftBoundary) == .pass)
            let verdict = interceptor.handle(
                DockSwipeEvent(phase: .ended, progress: -0.25, velocity: -1.0, timestamp: 1.460),
                shouldWrap: atLeftBoundary
            )
            #expect(verdict == SwipeVerdict(.pass, switchDirection: .left))
            #expect(interceptor.lastCancelReason == nil)
        }

        // Custom 0.60 s limit: 370 ms dwell cancels with "holdDwell" (>= 0.60 * 0.6 = 0.36 s).
        do {
            var interceptor = SwipeInterceptor(
                passesEndedWithoutMotion: true,
                mode: .listenOnlyWrapAround,
                holdCancelDuration: 0.60
            )
            #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 1.000), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.200, timestamp: 1.010), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.204, timestamp: 1.200), shouldWrap: atLeftBoundary) == .pass)
            let verdict = interceptor.handle(
                DockSwipeEvent(phase: .ended, progress: -0.203, velocity: -0.5, timestamp: 1.380),
                shouldWrap: atLeftBoundary
            )
            #expect(verdict.switchDirection == nil)
            #expect(interceptor.lastCancelReason == "holdDwell")
        }

        // Custom 0.60 s limit: 610 ms continuously advancing cancels with "holdDuration".
        do {
            var interceptor = SwipeInterceptor(
                passesEndedWithoutMotion: true,
                mode: .listenOnlyWrapAround,
                holdCancelDuration: 0.60
            )
            #expect(interceptor.handle(DockSwipeEvent(phase: .began, timestamp: 1.000), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.05, timestamp: 1.010), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.12, timestamp: 1.210), shouldWrap: atLeftBoundary) == .pass)
            #expect(interceptor.handle(DockSwipeEvent(phase: .changed, progress: -0.20, timestamp: 1.410), shouldWrap: atLeftBoundary) == .pass)
            let verdict = interceptor.handle(
                DockSwipeEvent(phase: .ended, progress: -0.26, velocity: -1.0, timestamp: 1.620),
                shouldWrap: atLeftBoundary
            )
            #expect(verdict.switchDirection == nil)
            #expect(interceptor.lastCancelReason == "holdDuration")
        }
    }

    // MARK: - Suppress Edge Bounce Wrap-Around

    @Test func suppressEdgeBounceDropsOutwardEdgeSwipeAndTriggersOnceAtEnd() {
        for (progress, direction) in [(-0.01, Direction.left), (0.01, Direction.right)] {
            let atBoundary: (Direction) -> Bool = { $0 == direction }

            for passesEndedWithoutMotion in [true, false] {
                var interceptor = SwipeInterceptor(
                    passesEndedWithoutMotion: passesEndedWithoutMotion,
                    mode: .suppressEdgeBounceWrapAround
                )

                #expect(interceptor.handle(began(), shouldWrap: atBoundary) == .pass)
                #expect(interceptor.handle(changed(0), shouldWrap: atBoundary) == .pass)
                #expect(interceptor.handleCompanionGesture() == .pass)
                #expect(interceptor.handle(changed(progress), shouldWrap: atBoundary) == .drop)
                #expect(interceptor.handleCompanionGesture() == .drop)
                #expect(interceptor.handle(changed(progress * 2), shouldWrap: atBoundary) == .drop)

                let expectedEndAction: SwipeVerdict.Action = passesEndedWithoutMotion ? .passWithoutMotion : .drop
                #expect(interceptor.handle(ended(velocity: progress), shouldWrap: atBoundary)
                        == SwipeVerdict(expectedEndAction, switchDirection: direction))
                #expect(!interceptor.lastSwitchWasInterceptedFromBegan)
                #expect(!interceptor.isTracking)
                #expect(interceptor.handleCompanionGesture() == .pass)
            }
        }
    }

    @Test func suppressEdgeBouncePassesOrdinaryInwardSwipeUnchanged() {
        var interceptor = SwipeInterceptor(
            passesEndedWithoutMotion: true,
            mode: .suppressEdgeBounceWrapAround
        )
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handleCompanionGesture() == .pass)
        #expect(interceptor.handle(changed(0.05), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handleCompanionGesture() == .pass)
        #expect(interceptor.handle(changed(0.3), shouldWrap: atLeftBoundary) == .pass)
        let endVerdict = interceptor.handle(ended(velocity: 2), shouldWrap: atLeftBoundary)
        #expect(endVerdict == SwipeVerdict(.pass, switchDirection: nil))
        #expect(!interceptor.lastSwitchWasInterceptedFromBegan)
        #expect(!interceptor.isTracking)
    }

    @Test func suppressEdgeBounceFastFlickSwitchesOnEndedVelocityBeforeChanged() {
        for (velocity, direction) in [(-2.0, Direction.left), (2.0, Direction.right)] {
            var interceptor = SwipeInterceptor(
                passesEndedWithoutMotion: true,
                mode: .suppressEdgeBounceWrapAround
            )
            let atBoundary: (Direction) -> Bool = { $0 == direction }

            #expect(interceptor.handle(began(), shouldWrap: atBoundary) == .pass)
            #expect(interceptor.handle(ended(velocity: velocity), shouldWrap: atBoundary)
                    == SwipeVerdict(.passWithoutMotion, switchDirection: direction))
            #expect(!interceptor.lastSwitchWasInterceptedFromBegan)
            #expect(!interceptor.isTracking)
        }
    }

    @Test func suppressEdgeBounceCancelledResetsTrackingWithoutSwitching() {
        var interceptor = SwipeInterceptor(
            passesEndedWithoutMotion: true,
            mode: .suppressEdgeBounceWrapAround
        )
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(changed(-0.05), shouldWrap: atLeftBoundary) == .drop)
        #expect(interceptor.handleCompanionGesture() == .drop)
        #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled), shouldWrap: atLeftBoundary) == .pass)
        #expect(!interceptor.isTracking)
        #expect(interceptor.handleCompanionGesture() == .pass)
        #expect(interceptor.handle(ended(velocity: -2), shouldWrap: atLeftBoundary) == .pass)
    }

    @Test func suppressEdgeBounceReversedVelocityCancelsWrap() {
        var interceptor = SwipeInterceptor(
            passesEndedWithoutMotion: true,
            mode: .suppressEdgeBounceWrapAround
        )
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }

        #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary) == .pass)
        #expect(interceptor.handle(changed(-0.1), shouldWrap: atLeftBoundary) == .drop)
        let endVerdict = interceptor.handle(ended(velocity: 1.0), shouldWrap: atLeftBoundary)
        #expect(endVerdict == SwipeVerdict(.passWithoutMotion, switchDirection: nil))
        #expect(interceptor.lastCancelReason == "reversed")
        #expect(!interceptor.isTracking)
    }

    @Test func suppressEdgeBounceRechecksBoundaryAtEnd() {
        var interceptor = SwipeInterceptor(
            passesEndedWithoutMotion: true,
            mode: .suppressEdgeBounceWrapAround
        )
        var isAtLeftEdge = true
        let shouldWrap: (Direction) -> Bool = { $0 == .left && isAtLeftEdge }

        #expect(interceptor.handle(began(), shouldWrap: shouldWrap) == .pass)
        #expect(interceptor.handle(changed(-0.1), shouldWrap: shouldWrap) == .drop)
        isAtLeftEdge = false
        let endVerdict = interceptor.handle(ended(velocity: -1.0), shouldWrap: shouldWrap)
        #expect(endVerdict == SwipeVerdict(.passWithoutMotion, switchDirection: nil))
        #expect(!interceptor.lastSwitchWasInterceptedFromBegan)
        #expect(!interceptor.isTracking)
    }

    @Test func suppressEdgeBounceInterceptsFromBeganOnFirstChangedInBothDirections() {
        let atLeftBoundary: (Direction) -> Bool = { $0 == .left }
        let canIntercept: () -> Bool = { true }

        // Test both outward (.left at left edge) and inward (.right at left edge)
        for (progress, direction) in [(-0.01, Direction.left), (0.01, Direction.right)] {
            for passesEndedWithoutMotion in [true, false] {
                var interceptor = SwipeInterceptor(
                    passesEndedWithoutMotion: passesEndedWithoutMotion,
                    mode: .suppressEdgeBounceWrapAround
                )

                #expect(interceptor.handle(began(), shouldWrap: atLeftBoundary, canInterceptWithoutDock: canIntercept) == .drop)
                #expect(interceptor.isTracking)
                #expect(interceptor.handleCompanionGesture() == .drop)
                #expect(interceptor.handle(changed(0), shouldWrap: atLeftBoundary, canInterceptWithoutDock: canIntercept) == .drop)
                #expect(interceptor.handle(changed(progress), shouldWrap: atLeftBoundary, canInterceptWithoutDock: canIntercept)
                        == SwipeVerdict(.drop, switchDirection: direction))
                #expect(interceptor.lastSwitchWasInterceptedFromBegan)
                #expect(interceptor.handle(changed(progress * 2), shouldWrap: atLeftBoundary, canInterceptWithoutDock: canIntercept) == .drop)
                #expect(interceptor.handleCompanionGesture() == .drop)

                let expectedEndAction: SwipeVerdict.Action = passesEndedWithoutMotion ? .passWithoutMotion : .drop
                #expect(interceptor.handle(ended(velocity: progress), shouldWrap: atLeftBoundary, canInterceptWithoutDock: canIntercept)
                        == SwipeVerdict(expectedEndAction, switchDirection: nil))
                #expect(!interceptor.isTracking)
                #expect(interceptor.handleCompanionGesture() == .pass)
            }
        }
    }

    @Test func suppressEdgeBounceInterceptedFromBeganFastFlickSwitchesOnEndedVelocity() {
        let canIntercept: () -> Bool = { true }
        for (velocity, direction) in [(-2.5, Direction.left), (2.5, Direction.right)] {
            var interceptor = SwipeInterceptor(
                passesEndedWithoutMotion: true,
                mode: .suppressEdgeBounceWrapAround
            )

            #expect(interceptor.handle(began(), canInterceptWithoutDock: canIntercept) == .drop)
            #expect(interceptor.isTracking)
            #expect(interceptor.handleCompanionGesture() == .drop)
            #expect(interceptor.handle(ended(velocity: velocity), canInterceptWithoutDock: canIntercept)
                    == SwipeVerdict(.passWithoutMotion, switchDirection: direction))
            #expect(interceptor.lastSwitchWasInterceptedFromBegan)
            #expect(!interceptor.isTracking)
            #expect(interceptor.handleCompanionGesture() == .pass)
        }
    }

    @Test func suppressEdgeBounceInterceptedFromBeganCancelledDropsAndResets() {
        let canIntercept: () -> Bool = { true }
        var interceptor = SwipeInterceptor(
            passesEndedWithoutMotion: true,
            mode: .suppressEdgeBounceWrapAround
        )

        #expect(interceptor.handle(began(), canInterceptWithoutDock: canIntercept) == .drop)
        #expect(interceptor.handle(changed(-0.05), canInterceptWithoutDock: canIntercept)
                == SwipeVerdict(.drop, switchDirection: .left))
        #expect(interceptor.lastSwitchWasInterceptedFromBegan)
        #expect(interceptor.handle(DockSwipeEvent(phase: .cancelled), canInterceptWithoutDock: canIntercept) == .drop)
        #expect(!interceptor.lastSwitchWasInterceptedFromBegan)
        #expect(!interceptor.isTracking)
        #expect(interceptor.handleCompanionGesture() == .pass)
        #expect(interceptor.handle(changed(-0.2), canInterceptWithoutDock: canIntercept) == .pass)
    }

    @Test func suppressEdgeBounceInterceptedFromBeganLeftToDockPassesThrough() {
        let canIntercept: () -> Bool = { true }
        var interceptor = SwipeInterceptor(
            passesEndedWithoutMotion: true,
            mode: .suppressEdgeBounceWrapAround
        )

        #expect(interceptor.handle(began(), leftToDock: true, canInterceptWithoutDock: canIntercept) == .pass)
        #expect(!interceptor.lastSwitchWasInterceptedFromBegan)
        #expect(!interceptor.isTracking)
        #expect(interceptor.handleCompanionGesture() == .pass)
        #expect(interceptor.handle(changed(-0.2), canInterceptWithoutDock: canIntercept) == .pass)
        #expect(interceptor.handle(ended(velocity: -2), canInterceptWithoutDock: canIntercept) == .pass)
        #expect(!interceptor.lastSwitchWasInterceptedFromBegan)
    }
}
