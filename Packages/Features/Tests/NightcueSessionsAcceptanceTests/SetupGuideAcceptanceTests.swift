import Foundation
import NightcueCore
import NightcueSessions
import Testing

@Suite struct SetupGuideAcceptanceTests {
    private let names: [StudyApp: String] = [.googleDocs: "Google Docs", .quizlet: "Quizlet"]

    @Test func opensAndClosesForGoogleDocsAndQuizletOnly() {
        let all = SetupGuide.automations
        #expect(all.count == 4)
        #expect(Set(all.map(\.id)).count == 4)
        for app in [StudyApp.googleDocs, .quizlet] {
            let mine = all.filter { $0.app == app }
            #expect(mine.map(\.trigger) == [.opened, .closed], "\(app)")
            #expect(mine.map(\.action) == [.start, .stop], "\(app)")
        }
    }

    /// The words Ryan has to find on the screen, in the order in which they come.
    @Test func everyAutomationNamesWhatToTap() throws {
        for one in SetupGuide.automations {
            let text = one.steps.joined(separator: "\n")
            let app = try #require(names[one.app])
            let trigger = one.trigger == .opened ? "Is Opened" : "Is Closed"
            var rest = text[...]
            for word in ["Automation", app, trigger, "Run Immediately", one.actionTitle] {
                let found = try #require(rest.range(of: word), "\(one.id): \(word)")
                rest = rest[found.upperBound...]
            }
            let other = one.trigger == .opened ? "Is Closed" : "Is Opened"
            // "Is Opened" is switched on by default, so the other steps may only turn it off.
            for step in one.steps where step.contains(other) {
                #expect(step.contains("off"), "\(one.id): \(step)")
            }
        }
    }

    /// Nothing is left to choose in the action, as iOS may ask for it again each time.
    @Test func everyAutomationEndsWithTheActionAndTheCheckmark() throws {
        for one in SetupGuide.automations {
            let last = one.steps.suffix(2)
            try #require(last.count == 2)
            #expect(last.first?.contains(one.actionTitle) == true, "\(one.id)")
            #expect(last.last?.contains("blue checkmark") == true, "\(one.id)")
        }
    }

    /// "Is Opened" has its checkmark from the start, so nobody should tap it away.
    @Test func isOpenedIsOnlyLookedAt() {
        for one in SetupGuide.automations where one.trigger == .opened {
            #expect(one.steps.contains("Make sure Is Opened has a checkmark."), "\(one.id)")
        }
    }

    @Test func whatGoesBesideTheStepsIsDataToo() {
        #expect(SetupGuide.airPodsCondition.contains("AirPods"))
        #expect(SetupGuide.unfinishedAutomation.contains("No actions"))
    }

    @Test func theAirPodsStepsAreForTheIPad() {
        let text = SetupGuide.airPodsOnIPad.joined(separator: "\n")
        for word in [
            "iPad", "Settings", "Connect to This iPad", "When Last Connected to This iPad",
        ] {
            #expect(text.contains(word), "\(word)")
        }
    }

    @Test func noStepIsEmpty() {
        let steps = SetupGuide.automations.flatMap(\.steps) + SetupGuide.airPodsOnIPad
        #expect(!SetupGuide.airPodsOnIPad.isEmpty)
        for step in steps {
            #expect(!step.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}
