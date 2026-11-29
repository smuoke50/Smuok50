import Foundation

/// تخزين العمليات في ملف JSON داخل التطبيق.
/// يُستدعى من الواجهة ومن أتمتة الاختصارات في نفس العملية، فالقفل يكفي.
public final class TxnStore: @unchecked Sendable {

    private let url: URL
    private let lock = NSLock()

    public init(directory: URL) {
        self.url = directory.appendingPathComponent("txns.json")
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .millisecondsSince1970
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .millisecondsSince1970
        return d
    }()

    private func loadUnlocked() -> [Txn] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        do {
            return try Self.decoder.decode([Txn].self, from: data)
        } catch {
            // لا نكتب فوق ملف تالف: ننقله جانباً حتى لا تضيع البيانات بصمت.
            let aside = url.deletingLastPathComponent()
                .appendingPathComponent("txns.corrupt-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: url, to: aside)
            return []
        }
    }

    private func saveUnlocked(_ txns: [Txn]) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try Self.encoder.encode(txns)
        #if os(iOS)
        // متاح بعد أول فتح للجوال، حتى تعمل الأتمتة والشاشة مقفلة.
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
    }

    public func load() -> [Txn] {
        lock.lock(); defer { lock.unlock() }
        return loadUnlocked()
    }

    /// يضيف العمليات الجديدة فقط (بدون تكرار). يرجع عدد المضاف.
    @discardableResult
    public func addIfNew(_ new: [Txn]) throws -> Int {
        lock.lock(); defer { lock.unlock() }
        var txns = loadUnlocked()
        var existing = Set(txns.map(\.id))
        var added = 0
        for t in new where !existing.contains(t.id) {
            txns.append(t)
            existing.insert(t.id)
            added += 1
        }
        if added > 0 {
            txns.sort { $0.time > $1.time }
            try saveUnlocked(txns)
        }
        return added
    }

    public func delete(id: String) throws {
        lock.lock(); defer { lock.unlock() }
        var txns = loadUnlocked()
        let before = txns.count
        txns.removeAll { $0.id == id }
        if txns.count != before { try saveUnlocked(txns) }
    }
}

/// الإعدادات: مرسلو البنك والمحفظة، والراتب اليدوي.
public final class SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private static let banksKey = "bank_senders"
    private static let walletsKey = "wallet_senders"
    private static let salaryKey = "manual_salary"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var senders: SenderConfig {
        get {
            SenderConfig(
                banks: defaults.stringArray(forKey: Self.banksKey) ?? SenderConfig.defaultBanks,
                wallets: defaults.stringArray(forKey: Self.walletsKey) ?? SenderConfig.defaultWallets)
        }
        set {
            defaults.set(newValue.banks, forKey: Self.banksKey)
            defaults.set(newValue.wallets, forKey: Self.walletsKey)
        }
    }

    public func resetSenders() {
        defaults.removeObject(forKey: Self.banksKey)
        defaults.removeObject(forKey: Self.walletsKey)
    }

    /// 0 = غير محدد (يُؤخذ الراتب من رسالة البنك)
    public var manualSalary: Decimal {
        get {
            defaults.string(forKey: Self.salaryKey)
                .flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) } ?? 0
        }
        set {
            if newValue > 0 {
                defaults.set(NSDecimalNumber(decimal: newValue).stringValue, forKey: Self.salaryKey)
            } else {
                defaults.removeObject(forKey: Self.salaryKey)
            }
        }
    }
}
