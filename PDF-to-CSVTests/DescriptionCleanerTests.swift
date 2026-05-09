import Testing
@testable import PDF_to_CSV

@Suite("DescriptionCleaner")
struct DescriptionCleanerTests {
    @Test("UPI/DR known payees", arguments: [
        ("UPI/DR/440007378970/SWIGGY I/ICIC/some@upi/Ref", "UPI/DR - SWIGGY Instamart"),
        ("UPI/DR/440007378970/SWIGGY/ICIC/some@upi/Ref",  "UPI/DR - SWIGGY"),
        ("UPI/DR/440007378970/Amazon P/ICIC/some@upi/Ref", "UPI/DR - Amazon Pay"),
        ("UPI/DR/440007378970/Amazon I/ICIC/some@upi/Ref", "UPI/DR - Amazon"),
        ("UPI/DR/440007378970/NETFLIX/ICIC/some@upi/Ref",  "UPI/DR - NETFLIX"),
        ("UPI/DR/440007378970/Flipkart/ICIC/some@upi/Ref", "UPI/DR - Flipkart"),
        ("UPI/DR/440007378970/Google I/ICIC/some@upi/Ref", "UPI/DR - Google Pay Credit"),
        ("UPI/DR/440007378970/JIO Post/YESB/some@upi/Ref", "UPI/DR - JIO Post"),
        ("UPI/DR/440007378970/APPLE ME/ICIC/some@upi/Ref", "UPI/DR - Apple Services"),
        ("UPI/DR/440007378970/Crunchyr/ICIC/some@upi/Ref", "UPI/DR - Crunchyroll"),
        ("UPI/DR/440007378970/BSNL Rec/ICIC/some@upi/Ref", "UPI/DR - BSNL Recharge"),
        ("UPI/DR/440007378970/ZEE ENTE/ICIC/some@upi/Ref", "UPI/DR - ZEE ENTERTAINMENT"),
        ("UPI/DR/440007378970/bookmysh/ICIC/some@upi/Ref", "UPI/DR - Bookmyshow"),
        ("UPI/DR/440007378970/BIGTREE/ICIC/some@upi/Ref",  "UPI/DR - Bookmyshow"),
        ("UPI/DR/440007378970/ZOMATO/ICIC/some@upi/Ref",   "UPI/DR - ZOMATO"),
        ("UPI/DR/440007378970/Airtel R/ICIC/some@upi/Ref", "UPI/DR - Airtel Recharge"),
        ("UPI/DR/440007378970/PhonePe/ICIC/some@upi/Ref",  "UPI/DR - PhonePe"),
        ("UPI/DR/440007378970/STAR HEA/ICIC/some@upi/Ref", "UPI/DR - STAR HEALTH"),
        ("UPI/DR/440007378970/JOHN DOE/HDFC/some@upi/Ref", "UPI/DR - JOHN DOE"),
    ])
    func upiDRKnownPayees(input: String, expected: String) {
        #expect(DescriptionCleaner.clean(input) == expected)
    }

    @Test("UPI/CR fallback")
    func upiCRFallback() {
        let input = "UPI/CR/440007378970/JANE DOE/HDFC/jane@upi/Ref"
        #expect(DescriptionCleaner.clean(input) == "UPI/CR - JANE DOE")
    }

    @Test("UPI/CR Remitly")
    func upiCRRemitly() {
        let input = "UPI/CR/440007378970/JOHN DOE/HDFC/remitly123@upi/Ref"
        #expect(DescriptionCleaner.clean(input) == "UPI/CR - JOHN DOE (Remitly)")
    }

    @Test("UPI/REV appends Refund")
    func upiREV() {
        let input = "UPI/REV/440007378970/Crunchyr/ICIC/some@upi/Ref"
        #expect(DescriptionCleaner.clean(input) == "UPI/DR - Crunchyroll (Refund)")
    }

    @Test("UPI/REF appends Refund")
    func upiREF() {
        let input = "UPI/REF/440007378970/JOHN DOE/HDFC/some@upi/Ref"
        #expect(DescriptionCleaner.clean(input) == "UPI/DR - JOHN DOE (Refund)")
    }

    @Test("ATM CASH extracts location")
    func atmCash() {
        let input = "ATM WDL ATM CASH WITHDRAWAL AT CHANGANASSERY- INDUSTRIAL ESTATE"
        #expect(DescriptionCleaner.clean(input) == "ATM CASH - CHANGANASSERY- INDUSTRIAL ESTATE")
    }

    @Test("POS OTHPG extracts merchant")
    func posOTHPG() {
        let input = "POS ATM PURCH OTHPG BIG BAZAAR KOCHI"
        #expect(DescriptionCleaner.clean(input) == "POS - BIG BAZAAR KOCHI")
    }

    @Test("POS OTHPOS extracts merchant")
    func posOTHPOS() {
        let input = "POS ATM PURCH OTHPOS RELIANCE FRESH"
        #expect(DescriptionCleaner.clean(input) == "POS - RELIANCE FRESH")
    }

    @Test("IMPS joins segments")
    func imps() {
        let input = "IMPS/123456789012/NEFT TRANSFER/HDFC BANK"
        #expect(DescriptionCleaner.clean(input) == "IMPS - 123456789012 NEFT TRANSFER HDFC BANK")
    }

    @Test("DEP TFR WEB NETWORK PTY LTD")
    func depTFRAustralia() {
        let input = "DEP TFR 123456 WEB NETWORK PTY LTD"
        #expect(DescriptionCleaner.clean(input) == "DEP TFR - AUSTRALIADC... WEB NETWORK PTY LTD")
    }

    @Test("multi-line block: UPI extracted from concatenated text")
    func multiLineUPI() {
        let input = "WDL TFR UPI/DR/440007378970/JIO Post/YESB/paytm-5381/Paym 0097692162094 AT 70230 CHANGANASSERY"
        #expect(DescriptionCleaner.clean(input) == "UPI/DR - JIO Post")
    }
}
