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

    nonisolated(unsafe) private var observerTokens: [any NSObjectProtocol] = []

    init() {
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: .csvExportSucceeded, object: nil, queue: .main
            ) { [weak self] note in
                self?.toastMessage = note.object as? String ?? "Export succeeded"
                self?.clearToastAfterDelay()
            }
        )
        observerTokens.append(
            NotificationCenter.default.addObserver(
                forName: .csvExportFailed, object: nil, queue: .main
            ) { [weak self] note in
                self?.toastMessage = "Export failed: \(note.object as? String ?? "unknown error")"
                self?.clearToastAfterDelay()
            }
        )
    }

    deinit {
        observerTokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    func importPDFs(_ urls: [URL]) async {
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        var newFiles: [LoadedFile] = []
        var errors: [String] = []

        await withTaskGroup(of: Result<LoadedFile, Error>.self) { group in
            for url in urls {
                group.addTask(priority: .userInitiated) {
                    do {
                        let result = try PDFParser.parse(url: url)
                        let file = LoadedFile(
                            id: UUID(),
                            url: url,
                            filename: url.lastPathComponent,
                            pageCount: result.pageCount,
                            transactions: result.transactions
                        )
                        return .success(file)
                    } catch {
                        return .failure(error)
                    }
                }
            }
            for await result in group {
                switch result {
                case .success(let file): newFiles.append(file)
                case .failure(let error): errors.append(error.localizedDescription)
                }
            }
        }

        if !errors.isEmpty {
            errorMessage = errors.joined(separator: "\n")
        }
        let allFiles = loadedFiles + newFiles
        mergeFiles(allFiles)
        loadedFiles = allFiles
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
