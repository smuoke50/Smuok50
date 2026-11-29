import SwiftUI
import MasareefCore

/// لصق رسالة يدوياً: لرسائل قديمة قبل ضبط الأتمتة، أو للتجربة.
struct AddMessageView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var sender = ""
    @State private var body_ = ""
    @State private var result: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("المرسل") {
                    TextField("مثال: STC Pay أو AlRajhiBank", text: $sender)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("نص الرسالة") {
                    TextEditor(text: $body_).frame(minHeight: 140)
                }
                if let result {
                    Section { Text(result) }
                }
            }
            .navigationTitle("إضافة رسالة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("تسجيل") {
                        result = model.add(sender: sender.trimmingCharacters(in: .whitespacesAndNewlines),
                                           body: body_)
                    }
                    .disabled(sender.trimmingCharacters(in: .whitespaces).isEmpty
                              || body_.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var salary = ""
    @State private var banks = ""
    @State private var wallets = ""
    @State private var invalidSalary = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("مثال: 8500", text: $salary).keyboardType(.decimalPad)
                } header: { Text("الراتب اليدوي") } footer: {
                    Text(invalidSalary ? "اكتب رقماً صحيحاً، أو اتركه فارغاً."
                                       : "اتركه فارغاً ليُؤخذ الراتب من رسالة البنك.")
                        .foregroundStyle(invalidSalary ? .red : .secondary)
                }
                Section {
                    TextEditor(text: $banks).frame(minHeight: 80)
                } header: { Text("مرسلو البنك") } footer: { Text("افصل بينهم بفاصلة. يكفي جزء من الاسم.") }
                Section("مرسلو المحفظة") {
                    TextEditor(text: $wallets).frame(minHeight: 80)
                }
                Section {
                    Button("استرجاع القوائم الافتراضية", role: .destructive) {
                        AppEnv.settings.resetSenders()
                        load()
                    }
                }
            }
            .navigationTitle("الإعدادات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("حفظ", action: save) }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        let s = AppEnv.settings
        let m = s.manualSalary
        salary = m > 0 ? NSDecimalNumber(decimal: m).stringValue : ""
        banks = s.senders.banks.joined(separator: ", ")
        wallets = s.senders.wallets.joined(separator: ", ")
    }

    private func save() {
        let raw = SmsParser.normalizeDigits(salary).trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: "")
        let value: Decimal
        if raw.isEmpty {
            value = 0
        } else if let v = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")), v >= 0,
                  raw.allSatisfy({ $0.isNumber || $0 == "." }) {
            value = v
        } else {
            invalidSalary = true
            return
        }
        AppEnv.settings.manualSalary = value
        AppEnv.settings.senders = SenderConfig(banks: SenderConfig.parseList(banks),
                                               wallets: SenderConfig.parseList(wallets))
        dismiss()
    }
}

struct SetupGuideView: View {
    @Environment(\.dismiss) private var dismiss

    private let steps = [
        "افتح تطبيق «الاختصارات» ← تبويب «الأتمتة» ← زر +.",
        "اختر «رسالة»، ثم «المرسل» واختر جهة البنك أو المحفظة (أو استخدم «الرسالة تحتوي على» مثل: ريال).",
        "اختر «تشغيل فوراً» بدلاً من «التشغيل بعد التأكيد»، ثم «التالي».",
        "أنشئ اختصاراً جديداً وأضف إجراء «تسجيل رسالة بنك أو محفظة» من تطبيق مصاريفي.",
        "في خانة «نص الرسالة» اختر المتغير «مُدخل الاختصار» ← «المحتوى»، وفي «المرسل» اختر «مُدخل الاختصار» ← «المرسل».",
        "كرر الأتمتة لكل بنك ومحفظة تستخدمها. تأكد أن اسم المرسل موجود في الإعدادات.",
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("الآيفون لا يسمح لأي تطبيق بقراءة الرسائل مباشرة. الحل: أتمتة في تطبيق الاختصارات ترسل نص كل رسالة من البنك أو المحفظة إلى مصاريفي في الخلفية.")
                }
                Section("الخطوات") {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(i + 1)").font(.headline).frame(width: 22)
                            Text(step)
                        }
                    }
                }
                Section {
                    Text("للرسائل القديمة: انسخ الرسالة من تطبيق الرسائل والصقها من زر + في الشاشة الرئيسية.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("طريقة الإعداد")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
        }
    }
}
