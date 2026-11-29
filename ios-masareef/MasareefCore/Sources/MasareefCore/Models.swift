import Foundation

/// نوع العملية
public enum TxnType: String, Codable, Sendable {
    case salary = "SALARY"
    case expense = "EXPENSE"
    case income = "INCOME"
}

/// مصدر الرسالة: بنك أو محفظة
public enum Source: String, Codable, Sendable {
    case bank = "BANK"
    case wallet = "WALLET"
    case other = "OTHER"
}

public struct Txn: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let time: Date
    public let sender: String
    public let body: String
    /// المبلغ بالريال. Decimal وليس Double حتى لا تتراكم أخطاء الكسور في المجاميع.
    public let amount: Decimal
    public let type: TxnType
    public let source: Source
    public let merchant: String?

    public init(id: String, time: Date, sender: String, body: String,
                amount: Decimal, type: TxnType, source: Source, merchant: String?) {
        self.id = id
        self.time = time
        self.sender = sender
        self.body = body
        self.amount = amount
        self.type = type
        self.source = source
        self.merchant = merchant
    }
}
