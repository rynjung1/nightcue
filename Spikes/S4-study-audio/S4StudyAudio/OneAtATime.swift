/// The study sound, the hearing check and the comparison: whatever is asked for last ends the others.
@MainActor enum OneAtATime {
    /// Each closure first gives up what was asked for so far, without waiting. So nothing that is asked for later is hit.
    static func connect(_ probe: Probe, _ check: CheckProbe, _ comparison: Comparison) {
        probe.whenPressed = {
            check.cancelNow()
            comparison.giveUp(because: "the study sound")
        }
        probe.beforePlay = {
            let cancel = check.cancelNow()
            await comparison.stop(because: "the study sound")
            await cancel.value
        }
        check.beforeBegin = { await comparison.stop(because: "a check") }
        comparison.beforeStart = {
            let cancel = check.cancelNow()
            await probe.stop()
            await cancel.value
            guard !Task.isCancelled else { return }
            probe.beginRun()
            // Before the comparison itself reads it.
            await check.notePermission()
        }
    }

    static func stop(_ probe: Probe, _ check: CheckProbe, _ comparison: Comparison) async {
        // All before the first wait.
        probe.giveUpStarts()
        let cancel = check.cancelNow()
        comparison.giveUp(because: "the button")
        await comparison.stop(because: "the button")
        await cancel.value
        await probe.stop()
    }
}
