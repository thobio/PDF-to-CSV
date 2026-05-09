import Foundation
import Observation

@Observable
@MainActor
final class AppViewModel {
    var loadedFiles: [LoadedFile] = []
    var transactions: [Transaction] = []
    var isLoading = false
    var errorMessage: String?
    var toastMessage: String?

    init() {
        NotificationCenter.default.addObserver(
            forName: .csvExportSucceeded, object: nil, queue: .main
        ) { [weak self] note in
            self?.toastMessage = note.object as? String
            self?.clearToastAfterDelay()
        }
        NotificationCenter.default.addObserver(
            forName: .csvExportFailed, object: nil, queue: .main
        ) { [weak self] note in
            self?.toastMessage = "Export failed: \(note.object as? String ?? "unknown error")"
            self?.clearToastAfterDelay()
        }
    }

    func importPDFs(_ urls: [URL]) async {
        isLoading = true
        errorMessage = nil
        var newFiles: [LoadedFile] = []
        for url in urls {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try PDFParser.parse(url: url)
                }.value
                let file = LoadedFile(
                    id: UUID(),
                    url: url,
                    filename: url.lastPathComponent,
                    pageCount: result.pageCount,
                    transactions: result.transactions
                )
                newFiles.append(file)
            } catch {
                errorMessage = "Could not read \(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
        let allFiles = loadedFiles + newFiles
        mergeFiles(allFiles)
        loadedFiles = allFiles
        isLoading = false
    }

    func mergeFiles(_ files: [LoadedFile]) {
        var seen = Set<String>()
        var merged: [Transaction] = []
        for file in files {
            for t in file.transactions where seen.insert(t.fingerprint).inserted {
                merged.append(t)
            }
        }
        transactions = merged
    }

    func exportCSV() {
        CSVExporter.export(transactions)
    }

    private func clearToastAfterDelay() {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            toastMessage = nil
        }
    }
}
