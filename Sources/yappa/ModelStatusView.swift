import SwiftUI
import YappaCore

/// A model's download or loading, in the system's progress views.
struct ModelStatusView: View {
    let status: ModelStatus
    /// How big the download is, and what starts it.
    var size = ""
    var download: (() -> Void)?
    /// What the download is of, to ask about it.
    var name = "the model"
    @State private var asking = false

    var body: some View {
        switch status {
        case .needed: offer
        case .downloading(let part):
            ProgressView(value: min(max(part, 0), 1)) { Text(status.text) }
        case .preparing:
            HStack {
                ProgressView().controlSize(.small)
                Text(status.text)
            }
        case .ready: Text(status.text).foregroundStyle(.green)
        case .failed: offer
        }
    }

    private var offer: some View {
        HStack {
            Text(status.text).foregroundStyle(.orange)
            Spacer()
            if let download {
                Button(size.isEmpty ? "Download" : "Download (\(size))") { asking = true }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    // Nothing is downloaded without a yes.
                    .alert("Download \(name)?", isPresented: $asking) {
                        Button("Download", action: download)
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text(
                            (size.isEmpty ? "macOS downloads it." : "It's a \(size) download.")
                                + " Once it's on your Mac, it works offline.")
                    }
            }
        }
    }
}
