import ArgumentParser
import FluidAudio
import Foundation
import YappaCore

struct Doctor: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Check permissions, models and shortcuts.")

    /// Only reads: it asks for no permission, downloads nothing and changes nothing.
    func run() throws {
        let diagnosis = Self.diagnosis()
        print(SignOff.appended(to: diagnosis.report, terminal: isatty(STDOUT_FILENO) == 1))
        if diagnosis.hasProblems { throw ExitCode.failure }
    }

    /// Also shown in the app's settings. It waits for answers from macOS, so keep it off the main thread.
    static func diagnosis() -> Diagnosis {
        let service = Service()
        return Diagnosis(
            config: Result { try Config.load() },
            configPath: Config.defaultFile.path,
            service: try? service.state(),
            logPath: service.logFile.path,
            systemShortcuts: systemShortcuts(),
            speechModelDownloaded: isDownloaded,
            detectorDownloaded: {
                FileManager.default.fileExists(
                    atPath: MLModelConfigurationUtils.defaultModelsDirectory(for: .vad)
                        .appending(path: ModelNames.VAD.sileroVadFile).path)
            })
    }

    private static func isDownloaded(_ model: Config.Speech.Model) -> Bool {
        switch model {
        case .parakeet:
            return AsrModels.modelsExist(
                at: AsrModels.defaultCacheDirectory(for: .ultra), version: .ultra)
        case .apple:
            // macOS only answers this asynchronously.
            let done = DispatchSemaphore(value: 0)
            nonisolated(unsafe) var installed = false
            Task.detached {
                installed = await AppleSpeech().isInstalled()
                done.signal()
            }
            done.wait()
            return installed
        }
    }
}
