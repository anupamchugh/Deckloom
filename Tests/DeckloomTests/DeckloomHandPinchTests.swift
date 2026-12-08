import SwiftUI
import Testing
@testable import Deckloom

@Suite("Deckloom 2.0 Hands-Free Air-Pinch")
struct DeckloomHandPinchTests {
    private let thumb = DeckloomHandPoint(x: 0.50, y: 0.50)
    private let far = DeckloomHandPoint(x: 0.85, y: 0.85)

    @Test("Index pinch classifies as swipeNext")
    func indexPinchClassifiesAsSwipeNext() {
        let pose = DeckloomHandPose(
            thumbTip: thumb,
            indexTip: DeckloomHandPoint(x: 0.52, y: 0.51),
            middleTip: far,
            ringTip: far,
            littleTip: far
        )
        #expect(DeckloomPinchGestureRecognizer.classify(pose) == .swipeNext)
    }

    @Test("Middle pinch classifies as swipePrevious")
    func middlePinchClassifiesAsSwipePrevious() {
        let pose = DeckloomHandPose(
            thumbTip: thumb,
            indexTip: far,
            middleTip: DeckloomHandPoint(x: 0.51, y: 0.52),
            ringTip: far,
            littleTip: far
        )
        #expect(DeckloomPinchGestureRecognizer.classify(pose) == .swipePrevious)
    }

    @Test("Ring pinch classifies as fanDeck")
    func ringPinchClassifiesAsFanDeck() {
        let pose = DeckloomHandPose(
            thumbTip: thumb,
            indexTip: far,
            middleTip: far,
            ringTip: DeckloomHandPoint(x: 0.50, y: 0.53),
            littleTip: far
        )
        #expect(DeckloomPinchGestureRecognizer.classify(pose) == .fanDeck)
    }

    @Test("Little finger pinch classifies as openTopCard")
    func littlePinchClassifiesAsOpenTopCard() {
        let pose = DeckloomHandPose(
            thumbTip: thumb,
            indexTip: far,
            middleTip: far,
            ringTip: far,
            littleTip: DeckloomHandPoint(x: 0.52, y: 0.52)
        )
        #expect(DeckloomPinchGestureRecognizer.classify(pose) == .openTopCard)
    }

    @Test("Open palm returns nil")
    func openPalmReturnsNil() {
        let openPalm = DeckloomHandPose(
            thumbTip: thumb,
            indexTip: DeckloomHandPoint(x: 0.30, y: 0.80),
            middleTip: DeckloomHandPoint(x: 0.50, y: 0.88),
            ringTip: DeckloomHandPoint(x: 0.68, y: 0.84),
            littleTip: DeckloomHandPoint(x: 0.82, y: 0.72)
        )
        #expect(DeckloomPinchGestureRecognizer.classify(openPalm) == nil)
    }

    @Test("Closest fingertip wins when multiple tips are within threshold")
    func closestFingertipWins() {
        let pose = DeckloomHandPose(
            thumbTip: thumb,
            indexTip: DeckloomHandPoint(x: 0.55, y: 0.50),
            middleTip: DeckloomHandPoint(x: 0.51, y: 0.50),
            ringTip: far,
            littleTip: far
        )
        #expect(DeckloomPinchGestureRecognizer.classify(pose) == .swipePrevious)
    }

    @Test("Low confidence landmarks are ignored")
    func lowConfidenceIgnored() {
        let lowConfidenceIndex = DeckloomHandPose(
            thumbTip: thumb,
            indexTip: DeckloomHandPoint(x: 0.51, y: 0.50, confidence: 0.2)
        )
        #expect(DeckloomPinchGestureRecognizer.classify(lowConfidenceIndex) == nil)

        let lowConfidenceThumb = DeckloomHandPose(
            thumbTip: DeckloomHandPoint(x: 0.50, y: 0.50, confidence: 0.1),
            indexTip: DeckloomHandPoint(x: 0.51, y: 0.50, confidence: 0.95)
        )
        #expect(DeckloomPinchGestureRecognizer.classify(lowConfidenceThumb) == nil)
    }

    @Test("Debounce cooldown suppresses rapid duplicate pinches and recovers after cooldown")
    func debounceCooldown() {
        var recognizer = DeckloomPinchGestureRecognizer(
            configuration: DeckloomPinchConfiguration(pinchThreshold: 0.06, minimumConfidence: 0.5, cooldown: 0.5)
        )
        let indexPinch = DeckloomHandPose(
            thumbTip: thumb,
            indexTip: DeckloomHandPoint(x: 0.51, y: 0.50),
            middleTip: far,
            ringTip: far,
            littleTip: far
        )
        let ringPinch = DeckloomHandPose(
            thumbTip: thumb,
            indexTip: far,
            middleTip: far,
            ringTip: DeckloomHandPoint(x: 0.50, y: 0.52),
            littleTip: far
        )

        #expect(recognizer.recognize(indexPinch, at: 10.0) == .swipeNext)
        #expect(recognizer.recognize(indexPinch, at: 10.2) == nil)
        #expect(recognizer.recognize(ringPinch, at: 10.49) == nil)
        #expect(recognizer.recognize(ringPinch, at: 10.5) == .fanDeck)
        #expect(recognizer.lastAction == .fanDeck)

        recognizer.reset()
        #expect(recognizer.recognize(indexPinch, at: 10.55) == .swipeNext)
    }

    @Test("Glass presentation respects reduceMotion and reduceTransparency")
    func glassPresentationRespectsAccessibility() {
        let standard = DeckloomGlassPresentation(reduceMotion: false, reduceTransparency: false)
        #expect(standard.usesGlassMaterial)
        #expect(standard.usesSpringMotion)
        #expect(standard.animation != nil)
        #expect(standard.backdropOpacity < 0.8)

        let accessible = DeckloomGlassPresentation(reduceMotion: true, reduceTransparency: true)
        #expect(!accessible.usesGlassMaterial)
        #expect(!accessible.usesSpringMotion)
        #expect(accessible.animation == nil)
        #expect(accessible.backdropOpacity > 0.9)
        #expect(accessible.transitionAnimation == .easeInOut(duration: 0.2))
    }

    @Test("Controller applies pinch actions to caller-owned state")
    func controllerAppliesActions() {
        let ids = ["a", "b", "c"]
        var selection: String? = "a"
        var isFanned = false
        var opened: String? = nil

        DeckloomHandPinchController.apply(.swipeNext, ids: ids, selection: &selection, isFanned: &isFanned, opened: &opened)
        #expect(selection == "b")

        DeckloomHandPinchController.apply(.swipePrevious, ids: ids, selection: &selection, isFanned: &isFanned, opened: &opened)
        #expect(selection == "a")

        DeckloomHandPinchController.apply(.swipePrevious, ids: ids, selection: &selection, isFanned: &isFanned, opened: &opened)
        #expect(selection == "a")

        DeckloomHandPinchController.apply(.fanDeck, ids: ids, selection: &selection, isFanned: &isFanned, opened: &opened)
        #expect(isFanned == true)

        DeckloomHandPinchController.apply(.openTopCard, ids: ids, selection: &selection, isFanned: &isFanned, opened: &opened)
        #expect(opened == "a")

        DeckloomHandPinchController.apply(.openTopCard, ids: ids, selection: &selection, isFanned: &isFanned, opened: &opened)
        #expect(opened == nil)
    }
}
