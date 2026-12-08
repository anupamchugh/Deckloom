import Foundation
import SwiftUI

#if canImport(Vision)
import Vision
#endif
#if canImport(CoreVideo)
import CoreVideo
#endif
#if canImport(ImageIO)
import ImageIO
#endif

/// Hands-free air-pinch actions mapped from thumb-to-finger tip pinches.
public enum DeckloomPinchAction: String, Sendable, Equatable, Hashable, CaseIterable {
    /// Thumb + index tip pinch: advance to the next card.
    case swipeNext
    /// Thumb + middle tip pinch: return to the previous card.
    case swipePrevious
    /// Thumb + ring tip pinch: toggle the fanned card layout.
    case fanDeck
    /// Thumb + little tip pinch: open or close the front card.
    case openTopCard

    /// VoiceOver-friendly description of the gesture action.
    public var accessibilityLabel: String {
        switch self {
        case .swipeNext: "Next card"
        case .swipePrevious: "Previous card"
        case .fanDeck: "Fan deck"
        case .openTopCard: "Open top card"
        }
    }

    /// SF Symbol representing the gesture action.
    public var systemImage: String {
        switch self {
        case .swipeNext: "arrow.right"
        case .swipePrevious: "arrow.left"
        case .fanDeck: "rectangle.stack"
        case .openTopCard: "arrow.up.left.and.arrow.down.right"
        }
    }
}

/// A normalized 2D landmark point (matching Vision's `0...1` coordinate space) with detection confidence.
public struct DeckloomHandPoint: Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let confidence: Float

    public init(x: Double, y: Double, confidence: Float = 1.0) {
        self.x = x
        self.y = y
        self.confidence = confidence
    }

    /// Euclidean distance between two normalized hand landmarks.
    public func distance(to other: DeckloomHandPoint) -> Double {
        hypot(x - other.x, y - other.y)
    }
}

/// Five-finger fingertip snapshot used for pure, deterministic pinch classification.
public struct DeckloomHandPose: Sendable, Equatable {
    public let thumbTip: DeckloomHandPoint?
    public let indexTip: DeckloomHandPoint?
    public let middleTip: DeckloomHandPoint?
    public let ringTip: DeckloomHandPoint?
    public let littleTip: DeckloomHandPoint?

    public init(
        thumbTip: DeckloomHandPoint? = nil,
        indexTip: DeckloomHandPoint? = nil,
        middleTip: DeckloomHandPoint? = nil,
        ringTip: DeckloomHandPoint? = nil,
        littleTip: DeckloomHandPoint? = nil
    ) {
        self.thumbTip = thumbTip
        self.indexTip = indexTip
        self.middleTip = middleTip
        self.ringTip = ringTip
        self.littleTip = littleTip
    }
}

/// Threshold and debounce tuning for ``DeckloomPinchGestureRecognizer``.
public struct DeckloomPinchConfiguration: Sendable, Equatable {
    /// Maximum normalized distance between the thumb tip and another fingertip to count as a pinch.
    public let pinchThreshold: Double
    /// Minimum Vision confidence required for both the thumb tip and candidate fingertip.
    public let minimumConfidence: Float
    /// Minimum elapsed seconds between emitted actions to prevent rapid duplicate triggers.
    public let cooldown: TimeInterval

    public init(
        pinchThreshold: Double = 0.06,
        minimumConfidence: Float = 0.5,
        cooldown: TimeInterval = 0.45
    ) {
        self.pinchThreshold = pinchThreshold
        self.minimumConfidence = minimumConfidence
        self.cooldown = cooldown
    }
}

/// Pure Swift 6 `Sendable` 5-finger air-pinch classifier and debounced recognizer.
///
/// Uses pure Euclidean fingertip distance math so unit tests run deterministically without a camera,
/// and provides Vision `VNDetectHumanHandPoseRequest` entry points when Vision is available.
public struct DeckloomPinchGestureRecognizer: Sendable {
    public let configuration: DeckloomPinchConfiguration
    public private(set) var lastActionTimestamp: TimeInterval?
    public private(set) var lastAction: DeckloomPinchAction?

    public init(configuration: DeckloomPinchConfiguration = .init()) {
        self.configuration = configuration
    }

    /// Classifies a single hand pose snapshot without applying debounce state.
    ///
    /// When multiple fingertips are within `configuration.pinchThreshold` of the thumb tip,
    /// the closest fingertip wins. Returns `nil` for an open palm or low-confidence landmarks.
    public static func classify(
        _ pose: DeckloomHandPose,
        configuration: DeckloomPinchConfiguration = .init()
    ) -> DeckloomPinchAction? {
        guard let thumb = pose.thumbTip, thumb.confidence >= configuration.minimumConfidence else {
            return nil
        }

        let candidates: [(DeckloomPinchAction, DeckloomHandPoint?)] = [
            (.swipeNext, pose.indexTip),
            (.swipePrevious, pose.middleTip),
            (.fanDeck, pose.ringTip),
            (.openTopCard, pose.littleTip)
        ]

        var bestMatch: (action: DeckloomPinchAction, distance: Double)?
        for (action, tip) in candidates {
            guard let tip, tip.confidence >= configuration.minimumConfidence else { continue }
            let distance = thumb.distance(to: tip)
            guard distance <= configuration.pinchThreshold else { continue }
            if let current = bestMatch {
                if distance < current.distance {
                    bestMatch = (action, distance)
                }
            } else {
                bestMatch = (action, distance)
            }
        }

        return bestMatch?.action
    }

    /// Evaluates `pose` at `timestamp` (in seconds), enforcing `configuration.cooldown`.
    @discardableResult
    public mutating func recognize(
        _ pose: DeckloomHandPose,
        at timestamp: TimeInterval
    ) -> DeckloomPinchAction? {
        guard let action = Self.classify(pose, configuration: configuration) else {
            return nil
        }
        if let lastTimestamp = lastActionTimestamp, (timestamp - lastTimestamp) < configuration.cooldown {
            return nil
        }
        lastActionTimestamp = timestamp
        lastAction = action
        return action
    }

    /// Clears debounce state so the next valid pinch is emitted immediately.
    public mutating func reset() {
        lastActionTimestamp = nil
        lastAction = nil
    }
}

#if canImport(Vision)
extension DeckloomPinchGestureRecognizer {
    /// Extracts the five fingertip landmarks from a Vision hand pose observation.
    public static func extractPose(from observation: VNHumanHandPoseObservation) -> DeckloomHandPose {
        func point(for joint: VNHumanHandPoseObservation.JointName) -> DeckloomHandPoint? {
            guard let recognized = try? observation.recognizedPoint(joint) else { return nil }
            return DeckloomHandPoint(
                x: Double(recognized.location.x),
                y: Double(recognized.location.y),
                confidence: recognized.confidence
            )
        }

        return DeckloomHandPose(
            thumbTip: point(for: .thumbTip),
            indexTip: point(for: .indexTip),
            middleTip: point(for: .middleTip),
            ringTip: point(for: .ringTip),
            littleTip: point(for: .littleTip)
        )
    }

    /// Runs `VNDetectHumanHandPoseRequest` on `requestHandler` and classifies the first detected hand.
    @discardableResult
    public mutating func recognize(
        in requestHandler: VNImageRequestHandler,
        at timestamp: TimeInterval
    ) throws -> DeckloomPinchAction? {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        try requestHandler.perform([request])
        guard let observation = request.results?.first else { return nil }
        return recognize(Self.extractPose(from: observation), at: timestamp)
    }

    #if canImport(CoreVideo) && canImport(ImageIO)
    /// Runs `VNDetectHumanHandPoseRequest` on a camera `CVPixelBuffer` and classifies the first detected hand.
    @discardableResult
    public mutating func recognize(
        pixelBuffer: CVPixelBuffer,
        orientation: CGImagePropertyOrientation = .up,
        at timestamp: TimeInterval
    ) throws -> DeckloomPinchAction? {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: orientation)
        return try recognize(in: handler, at: timestamp)
    }
    #endif
}
#endif

/// Pure accessibility presentation settings for Liquid Glass and motion behavior.
public struct DeckloomGlassPresentation: Sendable, Equatable {
    public let reduceMotion: Bool
    public let reduceTransparency: Bool

    public init(reduceMotion: Bool, reduceTransparency: Bool) {
        self.reduceMotion = reduceMotion
        self.reduceTransparency = reduceTransparency
    }

    /// Uses translucent Liquid Glass when transparency is allowed; falls back to an opaque surface otherwise.
    public var usesGlassMaterial: Bool { !reduceTransparency }

    /// Uses spring motion unless Reduce Motion is enabled.
    public var usesSpringMotion: Bool { !reduceMotion }

    /// Higher-contrast scrim opacity when Reduce Transparency is enabled.
    public var backdropOpacity: Double { reduceTransparency ? 0.96 : 0.72 }

    /// Spring animation when motion is allowed, or `nil` when Reduce Motion is enabled.
    public var animation: Animation? {
        reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8)
    }

    /// Gentle cross-fade when Reduce Motion is enabled, or spring otherwise.
    public var transitionAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.8)
    }
}

/// Pure state transitions applying a ``DeckloomPinchAction`` to caller-owned Deckloom state.
public enum DeckloomHandPinchController: Sendable {
    public static func apply<ID: Equatable>(
        _ action: DeckloomPinchAction,
        ids: [ID],
        selection: inout ID?,
        isFanned: inout Bool,
        opened: inout ID?
    ) {
        guard !ids.isEmpty else { return }
        let current = DeckSelection.index(of: selection, in: ids)
        switch action {
        case .swipeNext:
            selection = ids[min(current + 1, ids.count - 1)]
        case .swipePrevious:
            selection = ids[max(current - 1, 0)]
        case .fanDeck:
            isFanned.toggle()
        case .openTopCard:
            opened = opened == nil ? ids[current] : nil
        }
    }
}

/// A compact Liquid Glass status pill for displaying the active hands-free air-pinch action.
///
/// Respects `accessibilityReduceMotion` (disables spring motion) and
/// `accessibilityReduceTransparency` (switches to a solid high-contrast surface).
public struct DeckloomHandPinchBadge: View {
    private let action: DeckloomPinchAction?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init(action: DeckloomPinchAction?) {
        self.action = action
    }

    public var body: some View {
        let presentation = DeckloomGlassPresentation(
            reduceMotion: reduceMotion,
            reduceTransparency: reduceTransparency
        )
        Group {
            if let action {
                Label(action.accessibilityLabel, systemImage: action.systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .deckloomGlassSurface(in: Capsule())
                    .transition(.opacity)
                    .accessibilityLabel("Air pinch: \(action.accessibilityLabel)")
            }
        }
        .animation(presentation.animation, value: action)
    }
}

/// Applies Liquid Glass when available and falls back to an opaque surface when Reduce Transparency is on.
private struct DeckloomGlassSurfaceModifier<SurfaceShape: InsettableShape>: ViewModifier {
    let shape: SurfaceShape
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(opaqueFill, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.2), lineWidth: 1))
        } else {
            #if !os(visionOS)
            if #available(iOS 26, macOS 26, *) {
                content.glassEffect(.regular, in: shape)
            } else {
                content.background(.ultraThinMaterial, in: shape)
            }
            #else
            content.background(.ultraThinMaterial, in: shape)
            #endif
        }
    }

    private var opaqueFill: Color {
        #if os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color(uiColor: .systemBackground)
        #endif
    }
}

public extension View {
    /// Styles a control surface with Liquid Glass while honoring `accessibilityReduceTransparency`.
    func deckloomGlassSurface<S: InsettableShape>(in shape: S) -> some View {
        modifier(DeckloomGlassSurfaceModifier(shape: shape))
    }
}
