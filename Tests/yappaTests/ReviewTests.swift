import CoreGraphics
import Testing
import YappaCore

@testable import yappa

/// A dictation with review, where `answer` stands in for what the user does with the words.
@MainActor
private func dictate(
    review: Bool = true, presses: Int = 0, answer: String?
) async throws -> (Rig, [String]) {
    var shown: [String] = []
    let rig = try Rig(
        reviews: review,
        answer: { text in
            shown.append(text)
            return answer
        })
    rig.tap()
    for _ in 0..<presses { rig.reviewKey() }
    rig.tap()
    await rig.done()
    return (rig, shown)
}

@MainActor @Test func theEditedWordsAreInserted() async throws {
    let (rig, shown) = try await dictate(answer: "see you on Monday")
    #expect(shown == ["see you Friday"])
    #expect(rig.lastText == "see you on Monday")
    #expect(rig.recorded.map(\.words) == [4])
}

@MainActor @Test func discardedWordsGoNowhere() async throws {
    let (rig, _) = try await dictate(answer: nil)
    #expect(rig.lastText == nil)
    #expect(rig.recorded.map(\.cancelled) == [true])
}

@MainActor @Test(arguments: [(false, 1, 1), (true, 1, 0), (false, 2, 0), (true, 2, 1)])
func theReviewKeyChangesOnlyThisDictation(review: Bool, presses: Int, times: Int) async throws {
    let (rig, shown) = try await dictate(review: review, presses: presses, answer: "ok")
    #expect(shown.count == times)
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(rig.reviewed == times + (review ? 1 : 0))
}

@Test func thePillHoldsTheWordsInReview() {
    var pill = PillContent()
    pill.open()
    #expect(pill.showsKeys)
    pill.clean("see you")
    pill.review("See you.")
    pill.hear("too late")
    #expect(pill.isReviewing && pill.words == "See you." && pill.message == nil && !pill.showsKeys)
    pill.open()
    #expect(!pill.isReviewing)
}

@Test func theWindowForReviewStaysOnTheScreen() {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let window = CGRect(x: 100, y: 500, width: 380, height: 107)
    #expect(PillLayout.taller(window, height: 250, fromTop: true, screen: screen).maxY == window.maxY)
    #expect(PillLayout.taller(window, height: 250, fromTop: false, screen: screen).minY == window.minY)
    #expect(PillLayout.taller(window, height: 800, fromTop: true, screen: screen).minY == 0)
    #expect(PillLayout.reviewHeight(lines: 30) == PillLayout.reviewHeight(lines: 10))
}

@MainActor @Test func nothingElseStartsWhileWordsWaitForReview() async throws {
    let rig = try Rig(reviews: true)
    rig.tap()
    rig.tap()
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(rig.played == [.start, .finish])
    #expect(rig.reviewed == 1)
}

@Test @MainActor func thePillTakesTheKeyboardForReview() async throws {
    let pill = PillPanel(position: .bottom) { true }
    let review = Task { await pill.review("See you.") }
    while !pill.isReviewing { try await Task.sleep(for: .milliseconds(10)) }
    #expect(pill.window.canBecomeKey)
    #expect(!pill.window.canBecomeMain)
    review.cancel()
}
