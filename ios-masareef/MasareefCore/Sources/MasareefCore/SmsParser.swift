import Foundation
import CryptoKit

/// محلل رسائل البنوك والمحافظ السعودية، منقول من نسخة أندرويد (SmsParser.kt).
///
///  - الراتب يُؤخذ من رسالة البنك (كلمة "راتب").
///  - المصروفات تُحسب فقط من رسائل المحفظة (شراء / خصم / دفع ...).
///  - تحويل الراتب من البنك للمحفظة لا يُحسب مصروفاً.
///
/// فرق مقصود عن أندرويد: الكلمات الإنجليزية تُطابق ككلمات كاملة،
/// حتى لا تُعدّ "deposit" مصروفاً لأنها تحتوي "pos".
public enum SmsParser {

    static let salaryKeywords = ["راتب", "salary"]

    static let expenseKeywords = [
        "شراء", "خصم", "تم خصم", "دفع", "سداد", "مدفوعات", "سحب",
        "حوالة صادرة", "تحويل صادر", "تحويل الى", "تحويل إلى",
        "pos", "purchase", "payment", "paid", "debit", "withdraw", "transfer to",
    ]

    static let incomeKeywords = [
        "إيداع", "ايداع", "استلام", "حوالة واردة", "تحويل وارد",
        "اضافة", "إضافة", "استرداد", "شحن محفظة",
        "received", "credit", "deposit", "refund", "top up", "topup",
    ]

    private static let currency = #"(?:SAR|ر\.?\s?س|ريال)"#
    private static let number = #"([0-9][0-9,]*(?:\.[0-9]{1,2})?)"#

    private static let amountPatterns: [NSRegularExpression] = [
        // SAR 1,234.56 / ر.س 500 / مبلغ: 120.5 / بمبلغ 70
        try! NSRegularExpression(
            pattern: #"(?:SAR|ر\.?\s?س|ريال|مبلغ|بمبلغ)\s*[:：]?\s*"# + number,
            options: [.caseInsensitive]),
        // 1,234.56 SAR / 500 ريال
        try! NSRegularExpression(
            pattern: number + #"\s*"# + currency,
            options: [.caseInsensitive]),
    ]

    private static let merchantPatterns: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: #"لدى\s*[:：]?\s*(.+)"#),
        try! NSRegularExpression(pattern: #"(?:عند|من متجر)\s*[:：]?\s*(.+)"#),
        try! NSRegularExpression(pattern: #"\bat[:\s]+(.+)"#, options: [.caseInsensitive]),
    ]

    private static let posix = Locale(identifier: "en_US_POSIX")

    /// تحويل الأرقام العربية الهندية والفارسية إلى أرقام غربية
    public static func normalizeDigits(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            switch u.value {
            case 0x0660...0x0669: out.append(Unicode.Scalar(u.value - 0x0660 + 0x30)!)
            case 0x06F0...0x06F9: out.append(Unicode.Scalar(u.value - 0x06F0 + 0x30)!)
            case 0x066B: out.append(".")   // فاصلة عشرية عربية
            case 0x066C: out.append(",")   // فاصل آلاف عربي
            default: out.append(u)
            }
        }
        return String(out)
    }

    private static func firstGroup(_ re: NSRegularExpression, in text: String) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        guard let m = re.firstMatch(in: text, range: range),
              m.numberOfRanges > 1,
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    public static func extractAmount(_ body: String) -> Decimal? {
        let text = normalizeDigits(body)
        for p in amountPatterns {
            guard let raw = firstGroup(p, in: text)?.replacingOccurrences(of: ",", with: ""),
                  let v = Decimal(string: raw, locale: posix), v > 0 else { continue }
            return v
        }
        return nil
    }

    static func extractMerchant(_ body: String) -> String? {
        for p in merchantPatterns {
            guard let raw = firstGroup(p, in: body) else { continue }
            let line = raw.split(whereSeparator: \.isNewline).first.map(String.init) ?? raw
            var m = line.trimmingCharacters(in: .whitespaces)
            while let last = m.last, ".،,".contains(last) { m.removeLast() }
            m = m.trimmingCharacters(in: .whitespaces)
            if !m.isEmpty { return String(m.prefix(40)) }
        }
        return nil
    }

    private static func isLatin(_ s: String) -> Bool {
        s.unicodeScalars.allSatisfy { $0.isASCII }
    }

    static func containsAny(_ text: String, _ keywords: [String]) -> Bool {
        let t = text.lowercased()
        for k in keywords {
            if isLatin(k) {
                let pattern = "(?<![a-z])" + NSRegularExpression.escapedPattern(for: k) + "(?![a-z])"
                if t.range(of: pattern, options: .regularExpression) != nil { return true }
            } else if t.contains(k) {
                return true
            }
        }
        return false
    }

    /// نفس الرسالة خلال دقيقتين = نفس المعرّف، حتى لا تتكرر إذا شغّلت الأتمتة مرتين.
    public static func makeId(sender: String, body: String, time: Date) -> String {
        let bucket = Int64(time.timeIntervalSince1970 / 120)
        let digest = SHA256.hash(data: Data("\(sender)|\(body)|\(bucket)".utf8))
        return digest.prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// يحلل رسالة واحدة ويرجع عملية إن كانت مالية، أو nil.
    public static func parse(sender: String, body: String, time: Date, config: SenderConfig) -> Txn? {
        let source = config.classify(sender)
        if source == .other { return nil }

        guard let amount = extractAmount(body) else { return nil }

        let type: TxnType
        if source == .bank && containsAny(body, salaryKeywords) {
            type = .salary
        } else if containsAny(body, incomeKeywords) && !containsAny(body, expenseKeywords) {
            type = .income
        } else if containsAny(body, expenseKeywords) {
            type = .expense
        } else {
            return nil
        }

        // رسائل البنك: نهتم فقط بالراتب (التحويل للمحفظة ليس مصروفاً)
        if source == .bank && type != .salary { return nil }

        return Txn(
            id: makeId(sender: sender, body: body, time: time),
            time: time,
            sender: sender,
            body: body,
            amount: amount,
            type: type,
            source: source,
            merchant: extractMerchant(body)
        )
    }
}
