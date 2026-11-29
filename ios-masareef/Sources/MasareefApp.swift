import SwiftUI
import MasareefCore

@main
struct MasareefApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(model)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
                .tint(Color(red: 0, green: 0.41, blue: 0.36))
        }
        .onChange(of: scenePhase) { phase in
            // الأتمتة قد تكون أضافت عمليات والتطبيق في الخلفية
            if phase == .active { model.refresh() }
        }
    }
}

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable {
        case add, settings, setup
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            List {
                Section { SummaryCard(summary: model.summary) }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                Section("عمليات الدورة") {
                    if model.summary.txns.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("لا توجد عمليات بعد.")
                            Button("اضبط أتمتة الرسائل") { sheet = .setup }
                        }
                        .padding(.vertical, 6)
                    } else {
                        ForEach(model.summary.txns) { TxnRow(txn: $0) }
                            .onDelete { idx in idx.map { model.summary.txns[$0] }.forEach(model.delete) }
                    }
                }
            }
            .navigationTitle("مصاريفي")
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button { sheet = .add } label: { Image(systemName: "plus") }
                        .accessibilityLabel("إضافة رسالة")
                    Button { sheet = .settings } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("الإعدادات")
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { sheet = .setup } label: { Image(systemName: "questionmark.circle") }
                        .accessibilityLabel("طريقة الإعداد")
                }
            }
            .refreshable { model.refresh() }
            .onAppear { model.refresh() }
            .sheet(item: $sheet, onDismiss: { model.refresh() }) { s in
                switch s {
                case .add: AddMessageView()
                case .settings: SettingsView()
                case .setup: SetupGuideView()
                }
            }
            .alert("خطأ", isPresented: Binding(get: { model.errorMessage != nil },
                                               set: { if !$0 { model.errorMessage = nil } })) {
                Button("حسناً", role: .cancel) {}
            } message: { Text(model.errorMessage ?? "") }
        }
    }
}

struct SummaryCard: View {
    let summary: CycleSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("المتبقي").font(.subheadline).foregroundStyle(.white.opacity(0.85))
            Text(Fmt.sar(summary.remaining))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            ProgressView(value: summary.progress).tint(.white)
            HStack {
                stat("الراتب", summary.salary > 0 ? Fmt.sar(summary.salary) : "غير محدد")
                Spacer()
                stat("المصروف", Fmt.sar(summary.spent))
            }
            Text("الدورة من \(Fmt.date.string(from: summary.cycleStart))")
                .font(.caption).foregroundStyle(.white.opacity(0.8))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0, green: 0.41, blue: 0.36), in: RoundedRectangle(cornerRadius: 20))
        .padding(.vertical, 8)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.8))
            Text(value).font(.headline).foregroundStyle(.white)
        }
    }
}

struct TxnRow: View {
    let txn: Txn

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(Fmt.label(txn)).font(.body)
                Text("\(txn.sender) · \(Fmt.date.string(from: txn.time))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text((txn.type == .expense ? "−" : "+") + Fmt.sar(txn.amount))
                .font(.body.monospacedDigit())
                .foregroundStyle(txn.type == .expense ? .red : .green)
        }
        .accessibilityElement(children: .combine)
    }
}
