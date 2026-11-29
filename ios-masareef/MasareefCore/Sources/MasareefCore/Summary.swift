import Foundation

/// ملخص الدورة الحالية: من آخر راتب حتى الآن.
public struct CycleSummary: Equatable, Sendable {
    public let salary: Decimal
    public let spent: Decimal
    public let remaining: Decimal
    /// نسبة المصروف من الراتب، بين 0 و 1
    public let progress: Double
    public let cycleStart: Date
    public let salaryTxn: Txn?
    /// عمليات الدورة، الأحدث أولاً
    public let txns: [Txn]

    /// المتبقي = الراتب − مجموع مصروفات المحفظة منذ تاريخ آخر راتب.
    /// بلا رسالة راتب: الدورة تبدأ من أول الشهر. الراتب اليدوي (> 0) يتقدّم على رسالة الراتب.
    public static func compute(txns all: [Txn], manualSalary: Decimal,
                               now: Date = Date(), calendar: Calendar = .current) -> CycleSummary {
        let salaryTxn = all.filter { $0.type == .salary }.max { $0.time < $1.time }
        let salary = manualSalary > 0 ? manualSalary : (salaryTxn?.amount ?? 0)
        let monthStart = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let cycleStart = salaryTxn?.time ?? monthStart
        let cycle = all.filter { $0.time >= cycleStart }.sorted { $0.time > $1.time }
        let spent = cycle
            .filter { $0.type == .expense && $0.source == .wallet }
            .reduce(Decimal(0)) { $0 + $1.amount }
        let progress: Double
        if salary > 0 {
            let ratio = NSDecimalNumber(decimal: spent / salary).doubleValue
            progress = min(max(ratio, 0), 1)
        } else {
            progress = 0
        }
        return CycleSummary(salary: salary, spent: spent, remaining: salary - spent,
                            progress: progress, cycleStart: cycleStart,
                            salaryTxn: salaryTxn, txns: cycle)
    }
}
