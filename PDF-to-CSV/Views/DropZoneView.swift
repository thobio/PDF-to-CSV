import SwiftUI
import UniformTypeIdentifiers

struct DropZoneView: View {
    let loadedFiles: [LoadedFile]
    let onDrop: ([URL]) -> Void

    @State private var isHovering = false
    @State private var showFilePicker = false

    var body: some View {
        VStack(spacing: 12) {
            if loadedFiles.isEmpty {
                emptyState
            } else {
                fileList
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(
                    isHovering ? Color.accentColor : Color.secondary.opacity(0.4),
                    style: StrokeStyle(lineWidth: 2, dash: [6])
                )
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(isHovering ? Color.accentColor.opacity(0.05) : Color.clear)
                )
        )
        .onDrop(of: [UTType.pdf], isTargeted: $isHovering) { providers in
            Task {
                var urls: [URL] = []
                for provider in providers {
                    if let url = try? await withCheckedThrowingContinuation({ (continuation: CheckedContinuation<URL, Error>) in
                        provider.loadTransferable(type: URL.self) { result in
                            continuation.resume(with: result)
                        }
                    }) {
                        urls.append(url)
                    }
                }
                if !urls.isEmpty { onDrop(urls) }
            }
            return true
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result { onDrop(urls) }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.richtext")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Drop SBI PDF here")
                .font(.headline)
            Text("or")
                .foregroundStyle(.secondary)
            Button("Select PDF…") { showFilePicker = true }
        }
        .padding(.vertical, 20)
    }

    private var fileList: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(loadedFiles) { file in
                HStack {
                    Image(systemName: "doc.fill")
                        .foregroundStyle(Color.accentColor)
                    Text(file.filename)
                        .lineLimit(1)
                    Spacer()
                    Text("\(file.pageCount)p")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    Text("\(file.transactions.count) tx")
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.15))
                        .clipShape(Capsule())
                        .font(.caption.bold())
                }
            }
            Button("Select PDF…") { showFilePicker = true }
        }
    }
}
