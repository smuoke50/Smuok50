import Foundation
import MasareefCore

/// مخازن مشتركة بين الواجهة وأتمتة الاختصارات.
enum AppEnv {
    static let store: TxnStore = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Masareef", isDirectory: true)
        return TxnStore(directory: dir)
    }()
    static let settings = SettingsStore()

    /// يحلل الرسالة ويخزّنها. يرجع العملية (إن كانت مالية) وهل كانت جديدة.
    static func ingest(sender: String, body: String, time: Date = Date()) throws -> (Txn?, Bool) {
        guard let txn = SmsParser.parse(sender: sender, body: body, time: time,
                                        config: settings.senders) else { return (nil, false) }
        let added = try store.addIfNew([txn])
        return (txn, added > 0)
    }
}

enum Fmt {
    private static let number: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 2
        return f
    }()

    static func sar(_ d: Decimal) -> String {
        (number.string(from: NSDecimalNumber(decimal: d)) ?? "\(d)") + " ر.س"
    }

    static let date: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar")
        f.dateFormat = "d MMM، h:mm a"
        return f
    }()

    static func label(_ t: Txn) -> String {
        switch t.type {
        case .salary: return "راتب 💰"
        case .income: return "وارد للمحفظة"
        case .expense: return t.merchant ?? "مصروف"
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var summary = CycleSummary.compute(txns: [], manualSalary: 0)
    @Published var errorMessage: String?

    func refresh() {
        summary = CycleSummary.compute(txns: AppEnv.store.load(),
                                       manualSalary: AppEnv.settings.manualSalary)
    }

    func delete(_ txn: Txn) {
        do { try AppEnv.store.delete(id: txn.id) } catch { errorMessage = error.localizedDescription }
        refresh()
    }

    /// للإضافة اليدوية من شاشة اللصق
    func add(sender: String, body: String) -> String {
        do {
            let (txn, isNew) = try AppEnv.ingest(sender: sender, body: body)
            refresh()
            guard let txn else {
                return "ما تعرّفت على الرسالة كعملية مالية. تأكد أن اسم المرسل موجود في الإعدادات وأن الرسالة فيها مبلغ."
            }
            return isNew ? "سُجّلت: \(Fmt.label(txn)) — \(Fmt.sar(txn.amount))" : "هذه الرسالة مسجّلة من قبل."
        } catch {
            return "تعذّر الحفظ: \(error.localizedDescription)"
        }
    }
}
