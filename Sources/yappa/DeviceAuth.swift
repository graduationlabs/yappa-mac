import Foundation
import LocalAuthentication

/// Prompts the user for Touch ID or their Mac login password.
enum DeviceAuth {
    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return false
        }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason))
            ?? false
    }

    static func authenticateSync(reason: String) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var ok = false
        Task.detached {
            ok = await authenticate(reason: reason)
            semaphore.signal()
        }
        semaphore.wait()
        return ok
    }
}
