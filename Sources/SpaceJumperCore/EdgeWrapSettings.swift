import Foundation

/// Configurable edge-swipe wrap timing and hold-to-cancel settings.
public struct EdgeWrapSettings: Equatable, Sendable {
    public static let defaultWrapDelayMilliseconds: Int = 0
    public static let wrapDelayRange: ClosedRange<Int> = 0...700
    public static let defaultSkipEdgeBounce = false
    public static let defaultHoldCancelEnabled = true
    public static let defaultHoldCancelMilliseconds = 350
    public static let holdCancelRange = 200...800

    public static let defaults = EdgeWrapSettings()

    public var wrapDelayMilliseconds: Int {
        didSet { wrapDelayMilliseconds = Self.clampWrapDelay(wrapDelayMilliseconds) }
    }
    public var skipEdgeBounce: Bool
    public var holdCancelEnabled: Bool
    public var holdCancelMilliseconds: Int {
        didSet { holdCancelMilliseconds = Self.clampHoldCancel(holdCancelMilliseconds) }
    }

    public init(
        wrapDelayMilliseconds: Int = defaultWrapDelayMilliseconds,
        skipEdgeBounce: Bool = defaultSkipEdgeBounce,
        holdCancelEnabled: Bool = defaultHoldCancelEnabled,
        holdCancelMilliseconds: Int = defaultHoldCancelMilliseconds
    ) {
        self.wrapDelayMilliseconds = Self.clampWrapDelay(wrapDelayMilliseconds)
        self.skipEdgeBounce = skipEdgeBounce
        self.holdCancelEnabled = holdCancelEnabled
        self.holdCancelMilliseconds = Self.clampHoldCancel(holdCancelMilliseconds)
    }

    public static func clampWrapDelay(_ milliseconds: Int) -> Int {
        min(max(milliseconds, wrapDelayRange.lowerBound), wrapDelayRange.upperBound)
    }

    public static func clampHoldCancel(_ milliseconds: Int) -> Int {
        min(max(milliseconds, holdCancelRange.lowerBound), holdCancelRange.upperBound)
    }

    public var isDefault: Bool { self == Self.defaults }
    public var settleDelay: TimeInterval { Double(wrapDelayMilliseconds) / 1000 }
    public var holdCancelDuration: TimeInterval? {
        holdCancelEnabled ? Double(holdCancelMilliseconds) / 1000 : nil
    }

    public mutating func restoreDefaults() {
        self = Self.defaults
    }
}
