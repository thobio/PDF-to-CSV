import Foundation

struct LoadedFile: Identifiable, Sendable {
    let id: UUID
    let url: URL
    let filename: String
    let pageCount: Int
    let transactions: [Transaction]
}
