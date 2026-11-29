import XCTest
@testable import MasareefCore

final class SmsParserTests: XCTestCase {
    let cfg = SenderConfig.default
    let t0 = Date(timeIntervalSince1970: 1_764_000_000)

    func testWalletPurchaseIsExpenseWithMerchant() throws {
        let txn = try XCTUnwrap(SmsParser.parse(
            sender: "STC Pay", body: "شراء عبر Apple Pay\nبمبلغ: 45.50 SAR\nلدى: هرفي.\nفي 2026-11-20",
            time: t0, config: cfg))
        XCTAssertEqual(txn.type, .expense)
        XCTAssertEqual(txn.source, .wallet)
        XCTAssertEqual(txn.amount, Decimal(string: "45.50"))
        XCTAssertEqual(txn.merchant, "هرفي")
    }

    func testBankSalary() throws {
        let txn = try XCTUnwrap(SmsParser.parse(
            sender: "AlRajhiBank", body: "إيداع راتب\nمبلغ: SAR 12,500.00\nحساب: **1234",
            time: t0, config: cfg))
        XCTAssertEqual(txn.type, .salary)
        XCTAssertEqual(txn.amount, 12500)
    }

    func testBankTransferToWalletIsIgnored() {
        XCTAssertNil(SmsParser.parse(
            sender: "AlRajhiBank", body: "حوالة صادرة إلى STC Pay بمبلغ 3000 ريال",
            time: t0, config: cfg))
    }

    func testWalletIncome() throws {
        let txn = try XCTUnwrap(SmsParser.parse(
            sender: "urpay", body: "تم استلام حوالة واردة بمبلغ 3000 ريال", time: t0, config: cfg))
        XCTAssertEqual(txn.type, .income)
    }

    /// أندرويد يعدّ "deposit" مصروفاً لأنها تحتوي "pos". هنا تُطابق الكلمة كاملة.
    func testEnglishDepositIsNotExpense() throws {
        let txn = try XCTUnwrap(SmsParser.parse(
            sender: "Tiqmo", body: "Deposit of SAR 200.00 to your wallet", time: t0, config: cfg))
        XCTAssertEqual(txn.type, .income)
    }

    func testEnglishPosIsExpense() throws {
        let txn = try XCTUnwrap(SmsParser.parse(
            sender: "barq", body: "POS purchase SAR 19.00 at JAHEZ", time: t0, config: cfg))
        XCTAssertEqual(txn.type, .expense)
        XCTAssertEqual(txn.merchant, "JAHEZ")
    }

    func testArabicIndicDigits() {
        XCTAssertEqual(SmsParser.extractAmount("خصم ٤٥٫٥٠ ريال"), Decimal(string: "45.50"))
        XCTAssertEqual(SmsParser.extractAmount("بمبلغ ١٬٢٠٠ ر.س"), 1200)
    }

    func testUnknownSenderAndMissingAmount() {
        XCTAssertNil(SmsParser.parse(sender: "Jahez", body: "شراء بمبلغ 20 ريال", time: t0, config: cfg))
        XCTAssertNil(SmsParser.parse(sender: "STC Pay", body: "رمز التحقق 1234", time: t0, config: cfg))
    }

    func testCustomSenderList() {
        let custom = SenderConfig(banks: [], wallets: SenderConfig.parseList("my wallet، other"))
        XCTAssertEqual(custom.classify("MY-WALLET"), .wallet)
        XCTAssertEqual(custom.classify("AlRajhiBank"), .other)
    }

    func testIdStableWithinTwoMinutes() {
        let a = SmsParser.makeId(sender: "s", body: "b", time: Date(timeIntervalSince1970: 1200))
        let b = SmsParser.makeId(sender: "s", body: "b", time: Date(timeIntervalSince1970: 1300))
        let c = SmsParser.makeId(sender: "s", body: "b", time: Date(timeIntervalSince1970: 1500))
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }
}

final class SummaryTests: XCTestCase {
    private func txn(_ id: String, _ day: Double, _ amount: Decimal, _ type: TxnType,
                     _ source: Source = .wallet) -> Txn {
        Txn(id: id, time: Date(timeIntervalSince1970: day * 86_400), sender: "", body: "",
            amount: amount, type: type, source: source, merchant: nil)
    }

    func testCycleStartsAtLatestSalary() {
        let all = [
            txn("old", 1, 100, .expense),
            txn("s1", 2, 9000, .salary, .bank),
            txn("s2", 30, 10000, .salary, .bank),
            txn("e1", 31, 250, .expense),
            txn("e2", 32, Decimal(string: "50.5")!, .expense),
            txn("in", 33, 500, .income),
        ]
        let s = CycleSummary.compute(txns: all, manualSalary: 0,
                                     now: Date(timeIntervalSince1970: 40 * 86_400))
        XCTAssertEqual(s.salary, 10000)
        XCTAssertEqual(s.spent, Decimal(string: "300.5"))
        XCTAssertEqual(s.remaining, Decimal(string: "9699.5"))
        XCTAssertEqual(s.txns.map(\.id), ["in", "e2", "e1", "s2"])
    }

    func testManualSalaryOverrides() {
        let s = CycleSummary.compute(txns: [txn("s", 1, 9000, .salary, .bank), txn("e", 2, 1000, .expense)],
                                     manualSalary: 4000, now: Date(timeIntervalSince1970: 3 * 86_400))
        XCTAssertEqual(s.salary, 4000)
        XCTAssertEqual(s.remaining, 3000)
        XCTAssertEqual(s.progress, 0.25, accuracy: 1e-9)
    }
}

final class StoreTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testAddIfNewDeduplicatesAndPersists() throws {
        let store = TxnStore(directory: dir)
        let t = try XCTUnwrap(SmsParser.parse(sender: "STC Pay", body: "شراء بمبلغ 10 ريال",
                                              time: Date(timeIntervalSince1970: 1_764_000_000), config: .default))
        XCTAssertEqual(try store.addIfNew([t]), 1)
        XCTAssertEqual(try store.addIfNew([t]), 0)
        XCTAssertEqual(TxnStore(directory: dir).load(), [t])
        try store.delete(id: t.id)
        XCTAssertEqual(store.load(), [])
    }

    func testCorruptFileIsMovedAsideNotOverwritten() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: dir.appendingPathComponent("txns.json"))
        XCTAssertEqual(TxnStore(directory: dir).load(), [])
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertTrue(names.contains { $0.hasPrefix("txns.corrupt-") })
    }

    func testManualSalaryRoundTrip() {
        let suite = "masareef-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let s = SettingsStore(defaults: defaults)
        XCTAssertEqual(s.manualSalary, 0)
        s.manualSalary = Decimal(string: "8500.75")!
        XCTAssertEqual(SettingsStore(defaults: defaults).manualSalary, Decimal(string: "8500.75"))
        XCTAssertEqual(s.senders, .default)
    }
}
