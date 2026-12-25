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

    @Test func theAppIsNotMixedUpWithTheOther() {
        for one in SetupGuide.automations {
            let other = one.app == .quizlet ? "Google Docs" : "Quizlet"
            #expect(!one.steps.joined().contains(other), "\(one.id)")
        }
    }
}
