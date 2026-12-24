import NightcueCore
import NightcueSessions
import Testing

@Suite struct SetupGuideTests {
    /// A screen may keep what Ryan ticked off by these ids, so they must not change.
    @Test func theIDsStayTheSame() {
        #expect(
            SetupGuide.automations.map(\.id) == [
                "googleDocs-opened", "googleDocs-closed", "quizlet-opened", "quizlet-closed",
            ])
    }

    /// Only the wanted trigger is left on, whatever was on before.
    @Test func eachAutomationTurnsOneTriggerOnAndTheOtherOff() {
        for one in SetupGuide.automations {
            let isOpened = one.trigger == .opened
            let on = one.steps.filter { $0.hasPrefix("Turn on ") }
            let off = one.steps.filter { $0.hasPrefix("Turn off ") }
            #expect(on.count == 1 && off.count == 1)
            #expect(on.first?.contains(isOpened ? "Is Opened" : "Is Closed") == true)
            #expect(off.first?.contains(isOpened ? "Is Closed" : "Is Opened") == true)
        }
    }

    @Test func theAppIsNotMixedUpWithTheOther() {
        for one in SetupGuide.automations {
            let other = one.app == .quizlet ? "Google Docs" : "Quizlet"
            #expect(!one.steps.joined().contains(other), "\(one.id)")
        }
    }
}
