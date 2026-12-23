import Testing

@testable import S2NightAudio

/// A microphone that delivers nothing but digital silence, and the length of the audio buffers, on a
/// fake phone.
@MainActor
struct MicrophoneTests {
    let night = Night()
    var phone: FakeHardware { night.hardware }
    var controller: NightController { night.controller }

    /// Seconds from the start of a test until 01:00, when the first tone is due.
    private let wait = 3.0 * 3600

    private func lines(_ text: String) -> Int {
        night.text(controller.file).components(separatedBy: text).count - 1
    }

    @Test func aSilentMicrophoneCountsAsLost() async {
        await night.begin()
        night.run(seconds: Int(wait) - 5)
        #expect(phone.recordingAttempts.count == 1)

        // Ten seconds from the first silent level to the last: the tone at 01:00 still plays.
        night.run(seconds: 10, level: -160)
        #expect(controller.isRecording)
        #expect(phone.nightTones == [wait])
        night.run(seconds: 1, level: -160)
        #expect(!controller.isRecording)
        #expect(lines("recording off cause=silence\n") == 1)

        // Retries as for any loss. None that brings only silence counts, and no tone plays.
        let count = phone.recordingAttempts.count
        for _ in 0..<56 {
            night.run(seconds: 1, level: -160)
            controller.playDueTone()
            #expect(!controller.isRecording)
        }
        #expect(phone.recordingAttempts.count >= count + 10)
        #expect(phone.nightTones == [wait])
        #expect(lines("recording off") == 1)
        #expect(lines("recording on") == 1)
        #expect(lines("tone left-out cause=no-levels\n") == 6)
        // The noise isn't touched.
        #expect(phone.isNoisePlaying)
        #expect(controller.noise == .playing)
        #expect(phone.noiseStarts.count == 1)

        // The faintest sound brings the recording and the tones back.
        night.run(seconds: 9, level: -159.9)
        #expect(controller.isRecording)
        #expect(lines("recording on") == 2)
        #expect(phone.nightTones == [wait, wait + 70])

        // Every level is in the file, silent or not.
        controller.file?.flushIfDue()
        let file = controller.file
        controller.end()
        let text = night.text(file)
        #expect(text.components(separatedBy: ",-160.0\n").count - 1 == 67)
    }

    /// Also a microphone that is silent from the start, and one that is silent after another loss.
    @Test func silenceAtTheStartAndAfterACallCounts() async {
        await night.begin()
        night.run(seconds: 10, level: -160)
        #expect(controller.isRecording)
        night.run(seconds: 1, level: -160)
        #expect(!controller.isRecording)
        night.run(seconds: 10)
        #expect(controller.isRecording)

        phone.onChange?(.interruptionBegan)
        phone.onChange?(.interruptionEnded)
        night.run(seconds: 4, level: -160)
        #expect(!controller.isRecording)
        night.run(seconds: 1)
        #expect(controller.isRecording)
    }

    @Test func shortSilenceChangesNothing() async {
        await night.begin()
        night.run(seconds: Int(wait) - 20)
        for _ in 0..<5 {
            for _ in 0..<10 {
                night.run(seconds: 1, level: -160)
                #expect(controller.isRecording)
            }
            night.run(seconds: 1, level: -159.9)
            #expect(controller.isRecording)
        }
        #expect(phone.recordingAttempts.count == 1)
        #expect(phone.nightTones == [wait, wait + 10, wait + 20, wait + 30])
        #expect(phone.isNoisePlaying)
        #expect(lines("recording off") == 0)
    }

    /// At the start, and whenever it or the answer to the request changes.
    @Test func theFileHoldsTheBufferDuration() async {
        await night.begin()
        #expect(lines("buffer ms=10.00 request=accepted\n") == 1)
        night.run(seconds: 60)
        #expect(lines("buffer ms=") == 1)
        phone.bufferDuration = 0.0232
        night.run(seconds: 1)
        #expect(lines("buffer ms=23.20 request=accepted\n") == 1)
        phone.isBufferRequestRefused = true
        night.run(seconds: 60)
        #expect(lines("buffer ms=23.20 request=refused\n") == 1)
        #expect(lines("buffer ms=") == 3)
        controller.end()

        // Refused from the start: the night runs all the same, and the next file has its own line.
        await night.begin()
        #expect(controller.isRunning)
        #expect(controller.noise == .playing)
        #expect(lines("buffer ms=23.20 request=refused\n") == 1)
    }
}
