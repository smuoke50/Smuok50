import AppIntents
import Foundation
import MasareefCore

/// الإجراء الذي تستدعيه أتمتة الاختصارات عند وصول رسالة من البنك أو المحفظة.
/// يعمل في الخلفية بدون فتح التطبيق. الرسائل غير المالية تُتجاهل بلا خطأ
/// حتى لا تظهر للمستخدم تنبيهات فشل من الأتمتة.
struct AddMessageIntent: AppIntent {
    static var title: LocalizedStringResource = "تسجيل رسالة بنك أو محفظة"
    static var description = IntentDescription(
        "يقرأ نص رسالة البنك أو المحفظة ويسجّلها في مصاريفي: راتب، مصروف، أو وارد.")
    static var openAppWhenRun = false

    @Parameter(title: "المرسل", description: "اسم مرسل الرسالة كما يظهر في تطبيق الرسائل")
    var sender: String

    @Parameter(title: "نص الرسالة", inputOptions: String.IntentInputOptions(multiline: true))
    var body: String

    static var parameterSummary: some ParameterSummary {
        Summary("سجّل رسالة \(\.$body) من \(\.$sender)")
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let (txn, isNew) = try AppEnv.ingest(sender: sender, body: body)
        guard let txn else {
            return .result(value: "", dialog: "تم تجاهل الرسالة: ليست عملية مالية.")
        }
        let summary = CycleSummary.compute(txns: AppEnv.store.load(),
                                           manualSalary: AppEnv.settings.manualSalary)
        let line = isNew
            ? "\(Fmt.label(txn)): \(Fmt.sar(txn.amount)) — المتبقي \(Fmt.sar(summary.remaining))"
            : "مسجّلة من قبل — المتبقي \(Fmt.sar(summary.remaining))"
        return .result(value: line, dialog: IntentDialog(stringLiteral: line))
    }
}
