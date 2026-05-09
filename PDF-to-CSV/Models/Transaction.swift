import Foundation

struct Transaction: Identifiable, Hashable, Sendable {
    let id: UUID
    let date: String
    let description: String
    let debit: String
    let credit: String
    let balance: String

    var fingerprint: String {
        let amount = debit.isEmpty ? credit : debit
        return "\(date)|\(amount)|\(balance)"
    }
}
