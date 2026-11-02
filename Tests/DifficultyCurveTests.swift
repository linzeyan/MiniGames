import Testing
@testable import SmallGame

/// The user's rule for every endless game: the first 40 levels are easy for
/// anyone, 41–200 get harder slowly, and only past 200 does it climb in steps.
struct DifficultyCurveTests {
    @Test func firstFortyLevelsStayEasy() {
        #expect(DifficultyCurve.progress(level: 1) == 0)
        #expect(DifficultyCurve.progress(level: 40) <= 0.1)
        #expect(DifficultyCurve.progress(level: 0) == 0)
    }

    @Test func rampsGentlyToTwoHundred() {
        let levels = Array(40...200)
        let values = levels.map { DifficultyCurve.progress(level: $0) }
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 < $1 })
        // Gentle: no single level adds more than half a percent.
        #expect(zip(values, values.dropFirst()).allSatisfy { $1 - $0 < 0.005 })
        #expect(abs(DifficultyCurve.progress(level: 200) - 0.6) < 1e-9)
    }

    @Test func pastTwoHundredItClimbsInSteps() {
        // Flat within a step, then a jump at each 25th level.
        #expect(DifficultyCurve.progress(level: 201) == DifficultyCurve.progress(level: 224))
        #expect(DifficultyCurve.progress(level: 225) > DifficultyCurve.progress(level: 224))
        #expect(abs(DifficultyCurve.progress(level: 225) - 0.65) < 1e-9)
        #expect(DifficultyCurve.progress(level: 400) == 1)
        #expect(DifficultyCurve.progress(level: 10_000) == 1)
    }

    @Test func valueMapsOntoAGamesKnob() {
        #expect(DifficultyCurve.value(at: 1, from: 4, to: 6) == 4)
        #expect(DifficultyCurve.value(at: 400, from: 4, to: 6) == 6)
        // Works for knobs that shrink as it gets harder, too.
        #expect(DifficultyCurve.value(at: 400, from: 1.2, to: 0.4) == 0.4)
    }
}
