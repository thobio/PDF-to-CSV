import SwiftUI

struct TransactionTableView: View {
    let transactions: [Transaction]
    @State private var selection = Set<Transaction.ID>()
    @State private var sortOrder = [KeyPathComparator(\Transaction.date)]

    private var sorted: [Transaction] { transactions.sorted(using: sortOrder) }

    var body: some View {
        Table(sorted, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Date", value: \.date) { t in
                Text(t.date)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 90, ideal: 100)

            TableColumn("Description", value: \.description) { t in
                Text(t.description)
                    .lineLimit(1)
            }

            TableColumn("Debit", value: \.debit) { t in
                Text(t.debit.isEmpty ? "" : t.debit)
                    .foregroundStyle(t.debit.isEmpty ? Color.clear : Color.red)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 80, ideal: 100)

            TableColumn("Credit", value: \.credit) { t in
                Text(t.credit.isEmpty ? "" : t.credit)
                    .foregroundStyle(t.credit.isEmpty ? Color.clear : Color.green)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 80, ideal: 100)

            TableColumn("Balance", value: \.balance) { t in
                Text(t.balance)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 90, ideal: 110)
        }
        .alternatingRowBackgrounds()
    }
}
