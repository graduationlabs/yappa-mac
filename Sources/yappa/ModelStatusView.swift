import SwiftUI
import YappaCore

/// A model's download or loading, in the system's progress views.
struct ModelStatusView: View {
    let status: ModelStatus

    var body: some View {
        switch status {
        case .downloading(let part):
            ProgressView(value: min(max(part, 0), 1)) { Text(status.text) }
        case .preparing:
            HStack {
                ProgressView().controlSize(.small)
                Text(status.text)
            }
        case .ready: Text(status.text).foregroundStyle(.green)
        case .failed: Text(status.text).foregroundStyle(.orange)
        }
    }
}
