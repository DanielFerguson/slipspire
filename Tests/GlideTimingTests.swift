import Testing
@testable import Ice

private func straightSlide(_ steps: Int, push: Int = 0, failure: Slide.Failure? = nil) -> Slide {
    let path = (0..<steps).map { Square(x: $0 + 1, y: 0) }
    let blocks = (0..<push).map { Square(x: steps + $0 + 1, y: 0) }
    let end = Square(x: steps, y: 0)
    return Slide(state: PuzzleState(position: end), path: path,
                 blockOrigin: push > 0 ? end : nil, blockPath: blocks, failure: failure)
}

@Test func everyGlideMovesFromTheFirstFrame() {
    for slide in [straightSlide(1), straightSlide(2), straightSlide(10),
                  straightSlide(1, push: 3), straightSlide(3, push: 2),
                  straightSlide(2, failure: .fragile)] {
        let timing = GlideTiming(slide: slide, undo: false, reduced: false)
        #expect(timing.sample(at: -1).player == 0)
        #expect(timing.sample(at: 0).player == 0)
        #expect(timing.sample(at: 0.001).player > 0.01)
        let first120Hz = timing.sample(at: 1.0 / 120)
        let first60Hz = timing.sample(at: 1.0 / 60)
        #expect(first120Hz.player > 0.09)
        #expect(first60Hz.player > 0.18 && first60Hz.player > first120Hz.player)
        #expect(first60Hz.finish == 0 && first60Hz.playerFinish == 0)
        if slide.blockOrigin != nil {
            #expect((first120Hz.crate > 0) == (slide.path.count == 1))
        }
    }
}

@Test func shortGlideLandsQuicklyAndStillSettles() {
    let timing = GlideTiming(slide: straightSlide(1), undo: false, reduced: false)
    #expect(timing.impactTime < 0.1)
    #expect(timing.playerImpactTime == timing.impactTime)
    let hit = timing.sample(at: timing.impactTime)
    #expect(hit.player == 1 && hit.finish == 0)
    #expect(abs(timing.duration - timing.impactTime - 0.14) < 0.00001)
    let halfway = timing.sample(at: (timing.impactTime + timing.duration) / 2)
    #expect(abs(halfway.finish - 0.5) < 0.00001)
    #expect(halfway.playerFinish == halfway.finish && halfway.player == 1)
    #expect(timing.sample(at: 100).finish == 1)
}

@Test func bentPathKeepsGlidingThroughCornersInBothDirections() {
    let origin = Square(x: 0, y: 0)
    let course = Course(id: "turn", name: "Turn", hint: "", par: 2, width: 5, height: 5,
                        start: origin, goal: Square(x: 2, y: 2), walls: [], crystals: [],
                        currents: [Square(x: 4, y: 0): .down, Square(x: 4, y: 4): .left,
                                   Square(x: 0, y: 4): .up])
    let slide = course.slide(from: course.initial, toward: .right)
    #expect(slide.path.count == 16 && slide.state.position == origin && !slide.failed)
    let forward = GlideTiming(slide: slide, undo: false, reduced: false)
    let reverse = GlideTiming(slide: slide, undo: true, reduced: false)
    let shortUndo = GlideTiming(slide: straightSlide(1), undo: true, reduced: false)
    #expect(shortUndo.duration < reverse.duration && reverse.duration < forward.duration)
    for timing in [forward, reverse] {
        var previous = 0.0
        for step in 1...slide.path.count {
            let time = timing.time(atStep: step)
            #expect(time > previous)
            let position = timing.sample(at: time).player
            let expected = timing.duration == forward.duration ? step : slide.path.count - step
            #expect(abs(position - Double(expected)) < 0.00001)
            previous = time
        }
        #expect(timing.time(atStep: -1) == 0)
        #expect(timing.time(atStep: 17) == timing.playerImpactTime)
        for corner in [4, 8, 12] {
            let t = timing.time(atStep: corner)
            let before = timing.sample(at: t - 0.001).player
            let after = timing.sample(at: t + 0.001).player
            #expect(abs(after - before) > 0.01)
        }
    }
}

@Test func playerBrakesWhileCrateCoastsAndUndoReversesTransfer() {
    let slide = straightSlide(3, push: 5)
    let timing = GlideTiming(slide: slide, undo: false, reduced: false)
    let contact = timing.time(atStep: 2)
    #expect(timing.sample(at: contact - 0.001).crate == 0)
    #expect(timing.sample(at: contact + 0.001).crate > 0)
    #expect(timing.time(atStep: 3) == timing.playerImpactTime)
    #expect(timing.playerImpactTime < timing.impactTime)
    let coast = timing.sample(at: timing.playerImpactTime + 0.15)
    #expect(coast.player == 3 && coast.playerFinish == 1)
    #expect(coast.crate > 1 && coast.crate < 5 && coast.finish == 0)
    let impact = timing.sample(at: timing.impactTime)
    #expect(impact.crate == 5 && impact.finish == 0)

    let undo = GlideTiming(slide: slide, undo: true, reduced: false)
    #expect(undo.playerImpactTime == undo.impactTime)
    let early = undo.sample(at: 0.04)
    #expect(early.player == 3 && early.crate < 5)
    let released = undo.sample(at: undo.time(atStep: 1))
    #expect(abs(released.player - 2) < 0.00001 && released.crate < 0.00001)
    let end = undo.sample(at: undo.duration)
    #expect(end.player == 0 && end.crate == 0 && end.finish == 1)
}

@Test func pushesAreContinuousAndNeverOverlap() {
    for (steps, push) in [(1, 1), (1, 3), (2, 1), (2, 3), (5, 5)] {
        let slide = straightSlide(steps, push: push)
        for undo in [false, true] {
            let timing = GlideTiming(slide: slide, undo: undo, reduced: false)
            var last = timing.sample(at: 0)
            let sign = undo ? -1.0 : 1.0
            for tick in 1...Int(timing.duration * 1000 + 1) {
                let now = timing.sample(at: Double(tick) / 1000)
                let playerDelta = (now.player - last.player) * sign
                let crateDelta = (now.crate - last.crate) * sign
                #expect((-1e-9...0.06).contains(playerDelta))
                #expect((-1e-9...0.06).contains(crateDelta))
                #expect(now.player <= Double(steps - 1) + now.crate + 1e-9)
                last = now
            }
            #expect(last.player == (undo ? 0 : Double(steps)))
            #expect(last.crate == (undo ? 0 : Double(push)))
        }
    }
}

@Test func fragileFallExtendsTheLandingOnly() {
    let normal = GlideTiming(slide: straightSlide(2), undo: false, reduced: false)
    let fall = GlideTiming(slide: straightSlide(2, failure: .fragile), undo: false, reduced: false)
    #expect(fall.impactTime == normal.impactTime)
    #expect(fall.duration > normal.duration + 0.15)
    #expect(fall.sample(at: normal.duration).finish < 0.5)
    #expect(fall.sample(at: fall.duration).finish == 1)
}

@Test func reducedMotionAndBlockedMovesTakeNoTime() {
    for undo in [false, true] {
        for slide in [straightSlide(3, push: 5), straightSlide(1, failure: .fragile), straightSlide(0)] {
            let timing = GlideTiming(slide: slide, undo: undo, reduced: slide.moved)
            #expect(timing.duration == 0 && timing.impactTime == 0 && timing.playerImpactTime == 0)
            #expect(timing.time(atStep: 1) == 0)
            let sample = timing.sample(at: 0)
            #expect(sample.player == (undo ? 0 : Double(slide.path.count)))
            #expect(sample.crate == (undo ? 0 : Double(slide.blockPath.count)))
            #expect(sample.finish == 1 && sample.playerFinish == 1)
        }
    }
}
