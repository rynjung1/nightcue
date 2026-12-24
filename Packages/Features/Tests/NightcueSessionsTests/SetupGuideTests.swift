import AppIntents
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

    /// Shortcuts begins with "Is Opened" on, so only "Is Closed" needs a change.
    @Test func onlyIsClosedNeedsTheTriggersChanged() {
        for one in SetupGuide.automations {
            let turned = one.steps.filter { $0.hasPrefix("Turn ") }
            if one.trigger == .opened {
                #expect(turned.isEmpty, "\(one.id)")
            } else {
                #expect(turned.count == 2, "\(one.id)")
                #expect(turned.first?.hasPrefix("Turn on Is Closed") == true, "\(one.id)")
                #expect(turned.last?.hasPrefix("Turn off Is Opened") == true, "\(one.id)")
            }
        }
    }

    /// The word in the step is the one that the action shows.
    @Test func theStepNamesTheParameterAndTheChoice() {
        for one in SetupGuide.automations {
            let choice = StudyAppChoice.allCases.first { $0.app == one.app }
            let name = choice.flatMap { StudyAppChoice.caseDisplayRepresentations[$0]?.title }
            let shown = name.map { String(localized: $0) } ?? "none"
            let parameter = String(localized: StartStudySession().$app.title)
            #expect(parameter == String(localized: StopStudySession().$app.title))
            #expect(one.steps.contains("In the action, tap \(parameter) and choose \(shown)."))
        }
    }

    @Test func theAppIsNotMixedUpWithTheOther() {
        for one in SetupGuide.automations {
            let other = one.app == .quizlet ? "Google Docs" : "Quizlet"
            #expect(!one.steps.joined().contains(other), "\(one.id)")
        }
    }
}
