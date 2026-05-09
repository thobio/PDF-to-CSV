import Foundation

enum DescriptionCleaner {
    static func clean(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        if let range = text.range(of: "UPI/") {
            return cleanUPI(String(text[range.lowerBound...]), fullText: text)
        }
        if text.contains("ATM WDL") || text.contains("ATM CASH") {
            return cleanATM(text)
        }
        if text.contains("POS") && (text.contains("OTHPG") || text.contains("OTHPOS")) {
            return cleanPOS(text)
        }
        if let range = text.range(of: "IMPS/") {
            return cleanIMPS(String(text[range.lowerBound...]))
        }
        if text.contains("DEP TFR") && text.contains("WEB NETWORK PTY LTD") {
            return "DEP TFR - AUSTRALIADC... WEB NETWORK PTY LTD"
        }
        return text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func cleanUPI(_ text: String, fullText: String) -> String {
        let parts = text.components(separatedBy: "/")
        guard parts.count >= 2 else { return text }
        let type = parts[1]
        switch type {
        case "REV", "REF":
            let base = upiDRLabel(parts: parts)
            return "\(base) (Refund)"
        case "DR":
            return upiDRLabel(parts: parts)
        case "CR":
            return upiCRLabel(parts: parts, raw: fullText)
        default:
            return text
        }
    }

    private static func upiDRLabel(parts: [String]) -> String {
        guard parts.count >= 4 else { return "UPI/DR" }
        let payee = parts[3]
        let mapping: [(String, String)] = [
            ("SWIGGY I", "SWIGGY Instamart"),
            ("SWIGGY",   "SWIGGY"),
            ("Amazon P", "Amazon Pay"),
            ("Amazon I", "Amazon"),
            ("NETFLIX",  "NETFLIX"),
            ("Flipkart", "Flipkart"),
            ("Google I", "Google Pay Credit"),
            ("JIO Post", "JIO Post"),
            ("APPLE ME", "Apple Services"),
            ("Crunchyr", "Crunchyroll"),
            ("BSNL Rec", "BSNL Recharge"),
            ("ZEE ENTE", "ZEE ENTERTAINMENT"),
            ("bookmysh", "Bookmyshow"),
            ("BIGTREE",  "Bookmyshow"),
            ("ZOMATO",   "ZOMATO"),
            ("Airtel R", "Airtel Recharge"),
            ("PhonePe",  "PhonePe"),
            ("STAR HEA", "STAR HEALTH"),
        ]
        for (prefix, label) in mapping where payee.hasPrefix(prefix) {
            return "UPI/DR - \(label)"
        }
        return "UPI/DR - \(payee)"
    }

    private static func upiCRLabel(parts: [String], raw: String) -> String {
        guard parts.count >= 4 else { return "UPI/CR" }
        let payee = parts[3]
        let base = "UPI/CR - \(payee)"
        return raw.lowercased().contains("remitly") ? "\(base) (Remitly)" : base
    }

    private static func cleanATM(_ text: String) -> String {
        if let range = text.range(of: " AT ") {
            let location = String(text[range.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return "ATM CASH - \(location)"
        }
        return "ATM CASH"
    }

    private static func cleanPOS(_ text: String) -> String {
        for token in ["OTHPG", "OTHPOS"] {
            if let range = text.range(of: token) {
                let merchant = String(text[range.upperBound...])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !merchant.isEmpty { return "POS - \(merchant)" }
            }
        }
        return "POS"
    }

    private static func cleanIMPS(_ text: String) -> String {
        let rest = String(text.dropFirst(5)) // drop "IMPS/"
        let parts = rest.components(separatedBy: "/")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return "IMPS - \(parts.joined(separator: " "))"
    }
}
