import AVFoundation
import YappaCore

/// Where a dictation's audio comes from, as 16 kHz mono.
protocol Listening: AnyObject {
    func start(onSamples: @escaping @Sendable ([Float]) -> Void) throws
    func stop()
}

/// Captures the default input as 16 kHz mono. It only runs while dictating, so the microphone
/// indicator is off the rest of the time.
final class Microphone: Listening {
    private var engine: AVAudioEngine?

    /// A new engine each time picks up a changed input device.
    func start(onSamples: @escaping @Sendable ([Float]) -> Void) throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0,
            let format = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
            let converter = AVAudioConverter(from: inputFormat, to: format)
        else { throw ServiceError(description: "no microphone available") }
        converter.primeMethod = .none
        input.installTap(onBus: 0, bufferSize: 2_048, format: inputFormat) { @Sendable buffer, _ in
            let capacity =
                AVAudioFrameCount(
                    Double(buffer.frameLength) * 16_000 / buffer.format.sampleRate) + 32
            guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
            nonisolated(unsafe) var pending: AVAudioPCMBuffer? = buffer
            var error: NSError?
            converter.convert(to: output, error: &error) { _, status in
                status.pointee = pending == nil ? .noDataNow : .haveData
                defer { pending = nil }
                return pending
            }
            guard error == nil, let channel = output.floatChannelData?[0] else { return }
            onSamples(Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength))))
        }
        engine.prepare()
        try engine.start()
        self.engine = engine
    }

    func stop() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
}
