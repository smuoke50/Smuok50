import Foundation

/// أسماء مرسلي البنك والمحفظة. نفس القوائم الافتراضية في نسخة أندرويد.
public struct SenderConfig: Codable, Equatable, Sendable {
    public var banks: [String]
    public var wallets: [String]

    public init(banks: [String], wallets: [String]) {
        self.banks = banks
        self.wallets = wallets
    }

    public static let defaultBanks = [
        "alrajhi", "الراجحي", "snb", "alahli", "الأهلي", "الاهلي",
        "riyadbank", "الرياض", "alinma", "الإنماء", "الانماء",
        "sab", "ساب", "albilad", "البلاد", "anb", "العربي",
        "bsf", "الفرنسي", "aljazira", "الجزيرة", "gib", "d360",
    ]

    public static let defaultWallets = [
        "stc pay", "stcpay", "urpay", "barq", "برق", "tiqmo",
        "mobilypay", "mobily pay", "enjaz", "انجاز", "tweeq",
        "loop", "friendi", "محفظة",
    ]

    public static let `default` = SenderConfig(banks: defaultBanks, wallets: defaultWallets)

    private static func key(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
    }

    /// يصنف اسم المرسل. المحفظة أولاً، كما في أندرويد.
    public func classify(_ sender: String) -> Source {
        let s = Self.key(sender)
        if s.isEmpty { return .other }
        for w in wallets {
            let k = Self.key(w)
            if !k.isEmpty && s.contains(k) { return .wallet }
        }
        for b in banks {
            let k = Self.key(b)
            if !k.isEmpty && s.contains(k) { return .bank }
        }
        return .other
    }

    /// يحوّل نصاً مفصولاً بفواصل (عربية أو إنجليزية) إلى قائمة.
    public static func parseList(_ csv: String) -> [String] {
        csv.split(whereSeparator: { $0 == "," || $0 == "،" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
