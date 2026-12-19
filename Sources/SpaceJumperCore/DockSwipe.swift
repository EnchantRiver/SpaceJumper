import Foundation
/// One horizontal Dock swipe event from the trackpad (event type 30, "Dock
/// control", with IOHIDEventType 23, "Dock swipe"), reduced to what the
/// interceptor needs. Field numbers are in the app's `GestureTap`; they follow
/// InstantSpaceSwitcher (jurplel/InstantSpaceSwitcher, `Sources/ISS/ISS.c`).
public struct DockSwipeEvent: Equatable, Sendable {
    public enum Phase: Int, Sendable {
        case began = 1
        case changed = 2
        case ended = 4
        case cancelled = 8
        case mayBegin = 128
    }

    /// Nil for a phase value the interceptor does not know.
    public let phase: Phase?
    /// How far the swipe has moved (field 124); its sign gives the direction.
    public let progress: Double
    /// Horizontal velocity (field 129), set on the Ended event.
    public let velocity: Double
    /// Event timestamp in seconds (0 when unspecified).
    public let timestamp: TimeInterval

    public init(phase: Phase?, progress: Double = 0, velocity: Double = 0, timestamp: TimeInterval = 0) {
        self.phase = phase
        self.progress = progress
        self.velocity = velocity
        self.timestamp = timestamp
    }
}

/// What to do with an intercepted event.
public struct SwipeVerdict: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        /// Hand the event on unchanged.
        case pass
        /// Remove the event; the Dock never sees it.
        case drop
        /// Hand the event on with progress and velocity set to zero, so the
        /// Dock closes its gesture state without switching.
        case passWithoutMotion
    }

    public let action: Action
    /// Switch one Space in this direction.
    public let switchDirection: Direction?

    public init(_ action: Action, switchDirection: Direction? = nil) {
        self.action = action
        self.switchDirection = switchDirection
    }

    public static let pass = SwipeVerdict(.pass)
    public static let drop = SwipeVerdict(.drop)
}

/// Replaces the Dock's animated swipe with one instant switch per swipe, or
/// can leave native swipes intact and intercept only a swipe that wraps at an
/// end Space.
///
/// In `.interceptAll` mode, the Began event is dropped, so the Dock never
/// starts its slide. The first Changed event with nonzero progress gives the
/// direction and triggers the switch; later Changed events are dropped. In
/// `.wrapAroundOnly` mode, Began and all events pass until the direction is
/// known; native swipes pass unchanged unless they would wrap, in which case
/// motion is dropped and the switch is handled by SpaceJumper. In
/// `.listenOnlyWrapAround` mode, all events always pass unchanged; an outward
/// edge swipe triggers once after its Ended event (never on Cancelled) if the
/// display was at that boundary when the swipe began and is still at that
/// boundary when it ends. If a swipe ends before any progress, the Ended
/// event's velocity gives the direction. The Ended event itself is dropped
/// before macOS 27; from macOS 27 on, the Dock needs it to close its gesture
/// state, so it is passed on without motion.
public struct SwipeInterceptor: Sendable {
    public enum Mode: Equatable, Sendable {
        /// SpaceJumper handles every swipe instead of the Dock.
        case interceptAll
        /// Native swipes pass unchanged except those that wrap at an edge.
        case wrapAroundOnly
        /// Passive wrap-around detection for listen-only taps: never drops or
        /// modifies events, and triggers once on `.ended` for outward edge swipes.
        case listenOnlyWrapAround
        /// Drops outward edge swipe motion to suppress native edge bounce, and
        /// triggers wrap-around once on `.ended` unless reversed.
        case suppressEdgeBounceWrapAround
    }

    public static let defaultHoldCancelDuration: TimeInterval = 0.35
    public static let defaultPullBackRatio: Double = 0.75
    public static let outwardAdvanceEpsilon: Double = 0.005

    /// Whether Ended events are passed on without motion (macOS 27 and later)
    /// instead of dropped.
    public let passesEndedWithoutMotion: Bool
    public let mode: Mode
    /// How long an outward edge swipe may be held before wrap-around is cancelled.
    /// `nil` or `<= 0` disables duration/dwell hold cancel.
    public var holdCancelDuration: TimeInterval?
    /// Minimum fraction of peak outward progress that must remain at `.ended`
    /// to avoid treating the swipe as pulled back.
    public var pullBackRatio: Double
    /// Reason the most recent boundary swipe was cancelled, if any.
    public private(set) var lastCancelReason: String?
    /// Whether the most recent switch verdict came from a swipe intercepted at `.began`.
    public private(set) var lastSwitchWasInterceptedFromBegan = false
    public private(set) var isTracking = false
    private enum Decision: Equatable, Sendable { case undecided, native, intercepted }
    private var decision: Decision = .undecided
    private var hasSwitched = false
    private var interceptedFromBegan = false
    private var eligibleLeftAtStart = false
    private var eligibleRightAtStart = false
    private var lastChangedDirection: Direction?
    private var outwardDirection: Direction?
    private var beganTime: TimeInterval?
    private var outwardBeganTime: TimeInterval?
    private var lastOutwardAdvanceTime: TimeInterval?
    private var peakOutwardProgress: Double = 0
    private var lastOutwardProgress: Double = 0
    private var hasReversedDirection = false

    public init(passesEndedWithoutMotion: Bool,
                mode: Mode = .interceptAll,
                holdCancelDuration: TimeInterval? = defaultHoldCancelDuration,
                pullBackRatio: Double = defaultPullBackRatio) {
        self.passesEndedWithoutMotion = passesEndedWithoutMotion
        self.mode = mode
        self.holdCancelDuration = holdCancelDuration
        self.pullBackRatio = pullBackRatio
    }

    /// Progress or velocity greater than zero means right.
    public static func direction(for value: Double) -> Direction? {
        value == 0 ? nil : (value > 0 ? .right : .left)
    }

    /// `leftToDock`: the swipe begins in a Dock view that handles swipes
    /// itself (App Exposé, see `DockExposeView`); all its events are passed
    /// on. `shouldWrap` is consulted only in `.wrapAroundOnly` mode, when the
    /// direction is known. Swipes inside Mission Control can be intercepted:
    /// the switch is instant there as well, and Mission Control shows the new
    /// Space.
    public mutating func handle(_ event: DockSwipeEvent, leftToDock: Bool = false,
                                shouldWrap: (Direction) -> Bool = { _ in false },
                                canInterceptWithoutDock: () -> Bool = { false }) -> SwipeVerdict {
        if mode == .listenOnlyWrapAround {
            return handleListenOnlyWrapAround(event, leftToDock: leftToDock, shouldWrap: shouldWrap)
        }
        if mode == .suppressEdgeBounceWrapAround {
            return handleSuppressEdgeBounceWrapAround(event, leftToDock: leftToDock,
                                                      shouldWrap: shouldWrap,
                                                      canInterceptWithoutDock: canInterceptWithoutDock)
        }
        switch event.phase {
        case .began:
            if leftToDock {
                isTracking = false
                decision = .native
                hasSwitched = false
                return .pass
            }
            isTracking = true
            hasSwitched = false
            decision = mode == .interceptAll ? .intercepted : .undecided
            return mode == .interceptAll ? .drop : .pass

        case .changed:
            guard isTracking else { return .pass }
            switch decision {
            case .native:
                return .pass
            case .undecided:
                guard let direction = Self.direction(for: event.progress) else { return .pass }
                guard shouldWrap(direction) else {
                    decision = .native
                    return .pass
                }
                decision = .intercepted
                hasSwitched = true
                return SwipeVerdict(.drop, switchDirection: direction)
            case .intercepted:
                if !hasSwitched, let direction = Self.direction(for: event.progress) {
                    hasSwitched = true
                    return SwipeVerdict(.drop, switchDirection: direction)
                }
                return .drop
            }

        case .ended:
            guard isTracking else { return .pass }
            var direction: Direction?
            switch decision {
            case .native:
                finishTracking()
                return .pass
            case .undecided:
                guard let velocityDirection = Self.direction(for: event.velocity) else {
                    finishTracking()
                    return .pass
                }
                guard shouldWrap(velocityDirection) else {
                    finishTracking()
                    return .pass
                }
                decision = .intercepted
                direction = velocityDirection
            case .intercepted:
                direction = hasSwitched ? nil : Self.direction(for: event.velocity)
            }
            finishTracking()
            return SwipeVerdict(passesEndedWithoutMotion ? .passWithoutMotion : .drop,
                                switchDirection: direction)

        case .cancelled:
            guard isTracking else { return .pass }
            let action: SwipeVerdict.Action = mode == .wrapAroundOnly ? .pass : .drop
            finishTracking()
            return SwipeVerdict(action)

        case .mayBegin, nil:
            guard isTracking else { return .pass }
            return decision == .intercepted ? .drop : .pass
        }
    }

    /// The gesture events (type 29) that accompany Dock swipe events are
    /// dropped while an intercepted swipe is in progress. In wrap-only mode,
    /// undecided and native swipes are left to the Dock.
    public func handleCompanionGesture() -> SwipeVerdict {
        isTracking && decision == .intercepted ? .drop : .pass
    }

    private mutating func handleListenOnlyWrapAround(_ event: DockSwipeEvent, leftToDock: Bool,
                                                   shouldWrap: (Direction) -> Bool) -> SwipeVerdict {
        switch event.phase {
        case .began:
            lastCancelReason = nil
            finishTracking()
            if leftToDock {
                decision = .native
                return .pass
            }
            eligibleLeftAtStart = shouldWrap(.left)
            eligibleRightAtStart = shouldWrap(.right)
            beganTime = event.timestamp > 0 ? event.timestamp : nil
            isTracking = true
            hasSwitched = false
            decision = (eligibleLeftAtStart || eligibleRightAtStart) ? .undecided : .native
            return .pass

        case .changed:
            guard isTracking, decision != .native else { return .pass }
            if let direction = Self.direction(for: event.progress) {
                lastChangedDirection = direction
                let isEligibleOutward = direction == .left ? eligibleLeftAtStart : eligibleRightAtStart
                if let tracked = outwardDirection {
                    if direction != tracked {
                        hasReversedDirection = true
                    } else if !hasReversedDirection {
                        let magnitude = abs(event.progress)
                        lastOutwardProgress = magnitude
                        if magnitude > peakOutwardProgress + Self.outwardAdvanceEpsilon {
                            peakOutwardProgress = magnitude
                            if event.timestamp > 0 {
                                lastOutwardAdvanceTime = event.timestamp
                            }
                        }
                    }
                } else if isEligibleOutward {
                    outwardDirection = direction
                    let magnitude = abs(event.progress)
                    peakOutwardProgress = magnitude
                    lastOutwardProgress = magnitude
                    let start = event.timestamp > 0 ? event.timestamp : beganTime
                    outwardBeganTime = start
                    lastOutwardAdvanceTime = start
                }
            }
            return .pass

        case .ended:
            guard isTracking else { return .pass }
            defer { finishTracking() }
            guard decision != .native else { return .pass }
            let velocityDirection = Self.direction(for: event.velocity)
            if let velocityDirection, let lastChangedDirection, velocityDirection != lastChangedDirection {
                return .pass
            }
            let progressDirection = Self.direction(for: event.progress) ?? lastChangedDirection
            guard let direction = velocityDirection ?? progressDirection else { return .pass }
            let eligibleAtStart = direction == .left ? eligibleLeftAtStart : eligibleRightAtStart
            guard eligibleAtStart, shouldWrap(direction) else { return .pass }

            if hasReversedDirection {
                lastCancelReason = "reversed"
                return .pass
            }
            if peakOutwardProgress > 0 {
                let finalOutward = (Self.direction(for: event.progress) == direction ? abs(event.progress) : lastOutwardProgress)
                if finalOutward < peakOutwardProgress * pullBackRatio {
                    lastCancelReason = "pulledBack"
                    return .pass
                }
            }

            if let holdLimit = holdCancelDuration, holdLimit > 0, event.timestamp > 0 {
                let startTime = outwardBeganTime ?? beganTime
                if let startTime, (event.timestamp - startTime) >= holdLimit {
                    lastCancelReason = "holdDuration"
                    return .pass
                }
                let dwellLimit = holdLimit * 0.6
                if let lastAdvance = lastOutwardAdvanceTime, (event.timestamp - lastAdvance) >= dwellLimit {
                    lastCancelReason = "holdDwell"
                    return .pass
                }
            }

            return SwipeVerdict(.pass, switchDirection: direction)

        case .cancelled:
            lastCancelReason = nil
            guard isTracking else { return .pass }
            finishTracking()
            return .pass

        case .mayBegin, nil:
            return .pass
        }
    }

    private mutating func handleSuppressEdgeBounceWrapAround(_ event: DockSwipeEvent, leftToDock: Bool,
                                                             shouldWrap: (Direction) -> Bool,
                                                             canInterceptWithoutDock: () -> Bool) -> SwipeVerdict {
        switch event.phase {
        case .began:
            lastCancelReason = nil
            lastSwitchWasInterceptedFromBegan = false
            finishTracking()
            if leftToDock {
                decision = .native
                return .pass
            }
            if canInterceptWithoutDock() {
                isTracking = true
                hasSwitched = false
                decision = .intercepted
                interceptedFromBegan = true
                return .drop
            }
            eligibleLeftAtStart = shouldWrap(.left)
            eligibleRightAtStart = shouldWrap(.right)
            isTracking = true
            hasSwitched = false
            decision = (eligibleLeftAtStart || eligibleRightAtStart) ? .undecided : .native
            return .pass

        case .changed:
            guard isTracking else { return .pass }
            if interceptedFromBegan {
                if !hasSwitched, let direction = Self.direction(for: event.progress) {
                    hasSwitched = true
                    lastSwitchWasInterceptedFromBegan = true
                    return SwipeVerdict(.drop, switchDirection: direction)
                }
                return .drop
            }
            switch decision {
            case .native:
                return .pass
            case .undecided:
                guard let direction = Self.direction(for: event.progress) else { return .pass }
                let eligible = direction == .left ? eligibleLeftAtStart : eligibleRightAtStart
                guard eligible, shouldWrap(direction) else {
                    decision = .native
                    return .pass
                }
                decision = .intercepted
                outwardDirection = direction
                return .drop
            case .intercepted:
                return .drop
            }

        case .ended:
            guard isTracking else { return .pass }
            defer { finishTracking() }
            if interceptedFromBegan {
                let direction = hasSwitched ? nil : Self.direction(for: event.velocity)
                if direction != nil {
                    lastSwitchWasInterceptedFromBegan = true
                }
                return SwipeVerdict(passesEndedWithoutMotion ? .passWithoutMotion : .drop,
                                    switchDirection: direction)
            }
            switch decision {
            case .native:
                return .pass
            case .undecided:
                guard let velocityDirection = Self.direction(for: event.velocity) else { return .pass }
                let eligible = velocityDirection == .left ? eligibleLeftAtStart : eligibleRightAtStart
                guard eligible, shouldWrap(velocityDirection) else { return .pass }
                return SwipeVerdict(passesEndedWithoutMotion ? .passWithoutMotion : .drop,
                                    switchDirection: velocityDirection)
            case .intercepted:
                let action: SwipeVerdict.Action = passesEndedWithoutMotion ? .passWithoutMotion : .drop
                guard let direction = outwardDirection, shouldWrap(direction) else {
                    return SwipeVerdict(action)
                }
                if let velocityDirection = Self.direction(for: event.velocity), velocityDirection != direction {
                    lastCancelReason = "reversed"
                    return SwipeVerdict(action)
                }
                return SwipeVerdict(action, switchDirection: direction)
            }

        case .cancelled:
            lastCancelReason = nil
            lastSwitchWasInterceptedFromBegan = false
            guard isTracking else { return .pass }
            let action: SwipeVerdict.Action = interceptedFromBegan ? .drop : .pass
            finishTracking()
            return SwipeVerdict(action)

        case .mayBegin, nil:
            guard isTracking else { return .pass }
            return decision == .intercepted ? .drop : .pass
        }
    }

    private mutating func finishTracking() {
        isTracking = false
        decision = .undecided
        hasSwitched = false
        interceptedFromBegan = false
        eligibleLeftAtStart = false
        eligibleRightAtStart = false
        lastChangedDirection = nil
        outwardDirection = nil
        beganTime = nil
        outwardBeganTime = nil
        lastOutwardAdvanceTime = nil
        peakOutwardProgress = 0
        lastOutwardProgress = 0
        hasReversedDirection = false
    }
}

/// The Exposé view the Dock shows, judged from the identifiers of the Dock's
/// top-level accessibility elements: Mission Control adds a group with
/// identifier `mc`, App Exposé one with `appexpose` (macOS 27.0.1).
public enum DockExposeView: Equatable, Sendable {
    case none
    case missionControl
    case appExpose

    public init(topLevelIdentifiers identifiers: [String]) {
        if identifiers.contains("appexpose") {
            self = .appExpose
        } else if identifiers.contains("mc") {
            self = .missionControl
        } else {
            self = .none
        }
    }

    /// In App Exposé macOS does not switch Spaces on a swipe, so swipes are
    /// left to the Dock there.
    public var leavesSwipesToDock: Bool { self == .appExpose }

    /// Whether a swipe has to ask the Dock which view it shows. On macOS
    /// 27.2.1 macOS switches Spaces on a swipe in App Exposé itself, and the
    /// Dock no longer shows the `mc` and `appexpose` groups (2026-12-04), so
    /// the question is skipped from that version on. Needed on 27.0.1; the
    /// versions in between were not tested.
    ///
    /// Deprecated: remove this check, `GestureTap.dockExposeView()` and
    /// `leavesSwipesToDock` when SpaceJumper requires macOS 27.2.1.
    public static func isAskedOnSwipe(macOS version: OperatingSystemVersion) -> Bool {
        (version.majorVersion, version.minorVersion, version.patchVersion) < (27, 2, 1)
    }
}
