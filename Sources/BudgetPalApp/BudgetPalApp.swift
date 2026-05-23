import BudgetPalCore
import AuthenticationServices
import Foundation
import SwiftUI

@main
struct BudgetPalApp: App {
    @StateObject private var store = BudgetPalStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}

private enum RecordSheet: Identifiable {
    case income(Income?)
    case bill(Bill?)
    case expense(Expense?)
    case category

    var id: String {
        switch self {
        case let .income(record): return "income-\(record?.id.uuidString ?? "new")"
        case let .bill(record): return "bill-\(record?.id.uuidString ?? "new")"
        case let .expense(record): return "expense-\(record?.id.uuidString ?? "new")"
        case .category: return "category"
        }
    }
}

private struct IncomeActualDraft: Identifiable {
    var occurrence: IncomeOccurrence

    var id: String { occurrence.id }
}

private enum RootTab: CaseIterable {
    case dashboard
    case records
    case inbox
    case settings

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .records: return "Records"
        case .inbox: return "Inbox"
        case .settings: return "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.33percent"
        case .records: return "list.bullet.rectangle"
        case .inbox: return "tray.full"
        case .settings: return "gearshape"
        }
    }
}

private struct RootView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingOnboarding = false
    @State private var selectedTab: RootTab = .dashboard
    @State private var quickActionSheet: RecordSheet?
    @State private var pendingQuickActionSheet: RecordSheet?
    @State private var showingQuickActions = false

    var body: some View {
        Group {
            if !store.hasLocalAccount {
                AccountSetupView()
            } else if !store.isUnlocked {
                LockView()
            } else {
                selectedContent
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    FloatingFooter(
                        selectedTab: $selectedTab,
                        pendingReviewCount: store.pendingReviewCount,
                        addAction: {
                            withOptionalMotion {
                                showingQuickActions = true
                            }
                        }
                    )
                }
                .sheet(isPresented: $showingQuickActions) {
                    quickActionsSheet
                }
                .sheet(item: $quickActionSheet) { sheet in
                    quickActionView(sheet)
                    #if os(iOS)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    #endif
                }
                .onChange(of: showingQuickActions) { _, isPresented in
                    guard !isPresented, let pendingQuickActionSheet else { return }
                    self.pendingQuickActionSheet = nil
                    Task { @MainActor in
                        quickActionSheet = pendingQuickActionSheet
                    }
                }
                .task {
                    await store.refreshExchangeRatesIfNeeded()
                }
            }
        }
        .onAppear {
            store.load()
            showingOnboarding = store.hasLocalAccount && store.isUnlocked && !store.state.onboarding.isComplete
        }
        .onChange(of: store.isUnlocked) { _, unlocked in
            showingOnboarding = unlocked && !store.state.onboarding.isComplete
        }
        .sheet(isPresented: $showingOnboarding) {
            OnboardingView()
                .interactiveDismissDisabled()
        }
    }

    @ViewBuilder
    private var quickActionsSheet: some View {
        QuickActionSheet { sheet in
            pendingQuickActionSheet = sheet
            showingQuickActions = false
        }
        #if os(iOS)
        .presentationDetents([.height(430), .medium])
        .presentationDragIndicator(.visible)
        #endif
    }

    @ViewBuilder
    private var selectedContent: some View {
        switch selectedTab {
        case .dashboard:
            DashboardView()
        case .records:
            RecordsView()
        case .inbox:
            ReviewInboxView()
        case .settings:
            SettingsView()
        }
    }

    @ViewBuilder
    private func quickActionView(_ sheet: RecordSheet) -> some View {
        switch sheet {
        case let .income(record):
            IncomeFormView(income: record)
        case let .bill(record):
            BillFormView(bill: record)
        case let .expense(record):
            ExpenseFormView(expense: record, categories: store.expenseCategories)
        case .category:
            CategoryFormView()
        }
    }

    private func withOptionalMotion(_ updates: @escaping () -> Void) {
        if reduceMotion {
            updates()
        } else {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86), updates)
        }
    }
}

private struct FloatingFooter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Binding var selectedTab: RootTab
    var pendingReviewCount: Int
    var addAction: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            HStack(spacing: 0) {
                footerButton(.dashboard)
                footerButton(.records)

                Color.clear
                    .frame(maxWidth: .infinity)

                footerButton(.inbox)
                footerButton(.settings)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(height: 64)
            .background(.regularMaterial, in: Capsule())

            Button(action: addAction) {
                Image(systemName: "plus")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(fabIconColor)
                    .frame(width: 52, height: 52)
                    .background(.primary, in: Circle())
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            }
            .buttonStyle(BudgetPalPressButtonStyle())
            .accessibilityLabel("Add record")
            .offset(y: -20)
        }
        .frame(height: FloatingFooterMetrics.reservedHeight, alignment: .bottom)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func footerButton(_ tab: RootTab) -> some View {
        let isSelected = selectedTab == tab

        return Button {
            if reduceMotion {
                selectedTab = tab
            } else {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    selectedTab = tab
                }
            }
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: tab.systemImage)
                        .font(.system(size: 19, weight: isSelected ? .semibold : .regular))
                    if tab == .inbox && pendingReviewCount > 0 {
                        Text("\(min(pendingReviewCount, 99))")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .frame(minWidth: 16, minHeight: 16)
                            .padding(.horizontal, pendingReviewCount > 9 ? 3 : 0)
                            .background(.red, in: Capsule())
                            .offset(x: 11, y: -8)
                    }
                }
                Text(tab.title)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? .primary : .secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .scaleEffect(isSelected && !reduceMotion ? 1.04 : 1)
            .background {
                if isSelected {
                    Capsule()
                        .fill(.primary.opacity(0.1))
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82), value: isSelected)
        .accessibilityLabel(tab.title)
    }

    private var fabIconColor: Color {
        colorScheme == .dark ? .black : .white
    }
}

private struct QuickActionSheet: View {
    @Environment(\.dismiss) private var dismiss
    var select: (RecordSheet) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: BudgetPalSpacing.md) {
                Text("Add a record")
                    .font(.title2.weight(.bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Choose what you want to add to this budget period.")
                    .font(.budgetPalBody)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: BudgetPalSpacing.md) {
                    quickActionRow(
                        title: "Add Expense",
                        subtitle: "Track day-to-day spending.",
                        tone: .info,
                        systemImage: "cart.fill",
                        sheet: .expense(nil)
                    )
                    quickActionRow(
                        title: "Add Income",
                        subtitle: "Record money coming in.",
                        tone: .healthy,
                        systemImage: "arrow.down.circle.fill",
                        sheet: .income(nil)
                    )
                    quickActionRow(
                        title: "Add Bill",
                        subtitle: "Plan a bill or recurring payment.",
                        tone: .warning,
                        systemImage: "calendar.badge.clock",
                        sheet: .bill(nil)
                    )
                    quickActionRow(
                        title: "Add Category",
                        subtitle: "Organize income, bills, or expenses.",
                        tone: .neutral,
                        systemImage: "tag.fill",
                        sheet: .category
                    )
                }

                Spacer(minLength: 0)
            }
            .padding(BudgetPalSpacing.lg)
        }
    }

    private func quickActionRow(
        title: String,
        subtitle: String,
        tone: BudgetPalTone,
        systemImage: String,
        sheet: RecordSheet
    ) -> some View {
        Button {
            select(sheet)
        } label: {
            BudgetPalCard(style: .secondary, tone: tone) {
                HStack(spacing: BudgetPalSpacing.md) {
                    Image(systemName: systemImage)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(tone.color)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                        Text(title)
                            .font(.body.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(subtitle)
                            .font(.budgetPalMetadata)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(BudgetPalPressButtonStyle())
    }
}

private enum FloatingFooterMetrics {
    static let reservedHeight: CGFloat = 128
}

private struct FooterListSpacer: View {
    var body: some View {
        Color.clear
            .frame(height: FloatingFooterMetrics.reservedHeight)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

private struct AccountSetupView: View {
    @EnvironmentObject private var store: BudgetPalStore
    private enum Mode {
        case createProfile
        case signIn
    }

    @State private var mode: Mode = .signIn
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var homeCurrency: SupportedCurrency = .defaultHomeCurrency

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let isWide = proxy.size.width >= 760
                ScrollView {
                    VStack(spacing: BudgetPalSpacing.lg) {
                        if isWide {
                            HStack(alignment: .top, spacing: BudgetPalSpacing.lg) {
                                authPanel
                                    .frame(maxWidth: 460)
                                trustPanel
                                    .frame(maxWidth: 360)
                            }
                            .frame(maxWidth: 920)
                        } else {
                            VStack(spacing: BudgetPalSpacing.lg) {
                                authPanel
                                trustPanel
                            }
                            .frame(maxWidth: 520)
                        }

                        trustStrip
                    }
                    .padding(.horizontal, isWide ? BudgetPalSpacing.xl : BudgetPalSpacing.md)
                    .padding(.vertical, BudgetPalSpacing.xl)
                    .frame(maxWidth: .infinity)
                }
                .background(authBackground.ignoresSafeArea())
            }
        }
    }

    private var authPanel: some View {
        VStack(alignment: .leading, spacing: BudgetPalSpacing.lg) {
            brandHeader

            VStack(alignment: .leading, spacing: BudgetPalSpacing.md) {
                Text("Smart budgeting that helps you spend ")
                    .font(.system(size: 34, weight: .bold, design: .rounded)) +
                    Text("safely.")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(BudgetPalBrand.teal)
                Text("Track bills, expenses, and cash inflows.\nKnow what's safe to spend.")
                    .font(.budgetPalBody)
                    .foregroundStyle(.secondary)
                    .lineSpacing(4)
            }

            privacyPill
            authForm
        }
        .padding(BudgetPalSpacing.lg)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 24, y: 12)
    }

    private var brandHeader: some View {
        HStack(spacing: BudgetPalSpacing.md) {
            BudgetPalLogoMark(size: 46)
            Text("BudgetPal")
                .font(.title2.weight(.bold))
                .foregroundStyle(.primary)
        }
        .accessibilityElement(children: .combine)
    }

    private var privacyPill: some View {
        HStack(spacing: BudgetPalSpacing.md) {
            Image(systemName: "lock.shield.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(BudgetPalBrand.teal)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                Text("Your data stays private and secure.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("We never sell your data.")
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(BudgetPalSpacing.md)
        .background(BudgetPalBrand.mint.opacity(0.28), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var authForm: some View {
        VStack(alignment: .leading, spacing: BudgetPalSpacing.md) {
            Text(mode == .signIn ? "Sign In" : "Create Profile")
                .font(.title3.weight(.bold))

            BudgetPalAuthTextField(title: "Email address", systemImage: "envelope", text: $email)
            BudgetPalAuthTextField(title: "Password", systemImage: "lock", text: $password, isSecure: true)

            if mode == .createProfile {
                BudgetPalAuthTextField(title: "Confirm password", systemImage: "lock.rotation", text: $confirmPassword, isSecure: true)
                Picker("Home Currency", selection: $homeCurrency) {
                    ForEach(SupportedCurrency.allCases) { currency in
                        Text("\(currency.rawValue) - \(currency.displayName)").tag(currency)
                    }
                }
                .pickerStyle(.menu)
                .padding(.horizontal, BudgetPalSpacing.md)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(.secondary.opacity(0.18), lineWidth: 1)
                }
            } else {
                HStack {
                    Spacer()
                    Button("Forgot password?") {}
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(BudgetPalBrand.teal)
                        .disabled(true)
                        .accessibilityHint("Coming soon")
                }
            }

            if let lastError = store.lastError {
                BudgetPalEmptyState(title: lastError, tone: .risk)
            }

            BudgetPalAuthPrimaryButton(title: actionTitle, isEnabled: canCreate) {
                submit()
            }

            dividerLabel

            Button {
            } label: {
                Label("Sign in with Apple", systemImage: "apple.logo")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(.secondary.opacity(0.18), lineWidth: 1)
                    }
            }
            .disabled(true)
            .accessibilityHint("Coming soon")

            modeSwitch

            Text("By continuing, you agree to our Terms of Service and Privacy Policy.")
                .font(.budgetPalMetadata)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    private var dividerLabel: some View {
        HStack(spacing: BudgetPalSpacing.md) {
            Rectangle()
                .fill(.secondary.opacity(0.18))
                .frame(height: 1)
            Text("or")
                .font(.budgetPalMetadata)
                .foregroundStyle(.secondary)
            Rectangle()
                .fill(.secondary.opacity(0.18))
                .frame(height: 1)
        }
        .padding(.vertical, BudgetPalSpacing.xs)
    }

    private var modeSwitch: some View {
        HStack(spacing: BudgetPalSpacing.sm) {
            Spacer()
            Text(mode == .signIn ? "Don't have a profile?" : "Already have a profile?")
                .font(.budgetPalMetadata)
                .foregroundStyle(.secondary)
            Button(mode == .signIn ? "Create one" : "Sign in") {
                withAnimation(.easeInOut(duration: 0.22)) {
                    mode = mode == .signIn ? .createProfile : .signIn
                }
            }
            .font(.budgetPalMetadata.weight(.semibold))
            .foregroundStyle(BudgetPalBrand.teal)
            Spacer()
        }
    }

    private var trustPanel: some View {
        VStack(spacing: BudgetPalSpacing.lg) {
            BudgetPalCard(style: .primary, tone: .info) {
                VStack(alignment: .leading, spacing: BudgetPalSpacing.lg) {
                    ZStack {
                        Circle()
                            .stroke(BudgetPalBrand.teal.opacity(0.22), lineWidth: 1)
                            .frame(width: 190, height: 190)
                        Circle()
                            .fill(BudgetPalBrand.mint.opacity(0.34))
                            .frame(width: 132, height: 132)
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 70, weight: .semibold))
                            .foregroundStyle(BudgetPalBrand.authGradient)
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title.weight(.bold))
                            .foregroundStyle(BudgetPalBrand.teal)
                            .offset(x: 70, y: 54)
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
                        Text("Privacy first, always.")
                            .font(.title3.weight(.bold))
                        Text("BudgetPal is built with privacy at its core. Your data stays on your device unless you choose to sync.")
                            .font(.budgetPalBody)
                            .foregroundStyle(.secondary)
                            .lineSpacing(4)
                    }

                    BudgetPalAuthFeatureRow(title: "You're in control", subtitle: "No cloud by default. Profiles sync only when you choose.", systemImage: "iphone")
                    BudgetPalAuthFeatureRow(title: "Secure & private", subtitle: "Profile sync is designed around trusted budget records.", systemImage: "shield.lefthalf.filled")
                    BudgetPalAuthFeatureRow(title: "Sync when you want", subtitle: "Use profiles to keep your budget available across devices.", systemImage: "icloud")
                }
            }

            BudgetPalCard(style: .primary, tone: .healthy) {
                BudgetPalAuthFeatureRow(
                    title: "AI insights (optional)",
                    subtitle: "Get smart suggestions to help you save more and stress less.",
                    systemImage: "sparkles"
                )
            }
        }
    }

    private var trustStrip: some View {
        BudgetPalCard(style: .secondary, tone: .info) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: BudgetPalSpacing.lg) {
                    trustStripTitle
                    Spacer()
                    trustMiniItem("Private", "lock.fill")
                    trustMiniItem("Secure", "shield.fill")
                    trustMiniItem("Yours", "person.crop.circle.fill")
                }
                VStack(alignment: .leading, spacing: BudgetPalSpacing.md) {
                    trustStripTitle
                    HStack {
                        trustMiniItem("Private", "lock.fill")
                        trustMiniItem("Secure", "shield.fill")
                        trustMiniItem("Yours", "person.crop.circle.fill")
                    }
                }
            }
        }
        .frame(maxWidth: 920)
    }

    private var trustStripTitle: some View {
        HStack(spacing: BudgetPalSpacing.md) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(BudgetPalBrand.authGradient)
            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                Text("Local-first. Private. Secure.")
                    .font(.headline.weight(.semibold))
                Text("Your budget. Your data. Your rules.")
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func trustMiniItem(_ title: String, _ systemImage: String) -> some View {
        VStack(spacing: BudgetPalSpacing.xs) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(BudgetPalBrand.teal)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(BudgetPalBrand.teal)
        }
        .frame(minWidth: 58)
    }

    private var canCreate: Bool {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        switch mode {
        case .createProfile:
            return !trimmedEmail.isEmpty && !password.isEmpty && password == confirmPassword
        case .signIn:
            return !trimmedEmail.isEmpty && !password.isEmpty
        }
    }

    private var actionTitle: String {
        switch mode {
        case .createProfile: return "Create Profile"
        case .signIn: return "Sign In"
        }
    }

    private func submit() {
        switch mode {
        case .createProfile:
            Task { await store.createAccountProfile(email: email, password: password, homeCurrency: homeCurrency) }
        case .signIn:
            Task { await store.signInAccountProfile(email: email, password: password) }
        }
    }

    private var authBackground: Color {
        #if os(iOS)
        Color(.systemGroupedBackground)
        #else
        Color.secondary.opacity(0.08)
        #endif
    }
}

private struct LockView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Unlock BudgetPal") {
                    SecureField("Password", text: $password)
                    Button("Unlock") {
                        store.unlock(password: password)
                    }
                    .disabled(password.isEmpty)
                }
                if let lastError = store.lastError {
                    Text(lastError)
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle("BudgetPal Locked")
        }
    }
}

private struct DashboardView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var incomeActualDraft: IncomeActualDraft?

    private struct CashflowEvent: Identifiable {
        var id: String
        var title: String
        var subtitle: String
        var amount: Money
        var date: Date
        var tone: BudgetPalTone
        var systemImage: String
    }

    private struct CategoryBreakdown: Identifiable {
        var id: UUID
        var name: String
        var amount: Money
        var progress: Double
        var tone: BudgetPalTone
        var systemImage: String
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    BudgetPalCard(style: .primary, tone: safeToSpendTone) {
                        VStack(alignment: .leading, spacing: BudgetPalSpacing.lg) {
                            BudgetPalHeroMetric(
                                title: "Safe to Spend",
                                value: store.money(store.safeToSpend.safeToSpend),
                                message: safeToSpendMessage,
                                metadata: "\(store.state.budgetPeriod.name) · \(store.state.preferences.cadence.label)",
                                tone: safeToSpendTone,
                                status: safeToSpendStatus
                            )

                            VStack(alignment: .leading, spacing: BudgetPalSpacing.md) {
                                HStack(spacing: BudgetPalSpacing.sm) {
                                    heroBreakdownItem("Income", store.money(store.safeToSpend.periodIncome), tone: .healthy)
                                    Text("-")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    heroBreakdownItem("Expenses", store.money(store.safeToSpend.periodExpenses), tone: .info)
                                    Text("-")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    heroBreakdownItem("Bills", store.money(store.safeToSpend.unpaidBills), tone: store.safeToSpend.unpaidBills.amount > 0 ? .warning : .neutral)
                                }

                                BudgetPalProgressBar(
                                    title: "Spending progress",
                                    value: spendingProgressValue,
                                    progress: spendingProgress,
                                    tone: spendingProgressTone,
                                    caption: spendingProgressCaption
                                )

                                BudgetPalProgressBar(
                                    title: "Bills handled",
                                    value: billsProgressValue,
                                    progress: billsProgress,
                                    tone: billsProgressTone,
                                    caption: billsProgressCaption
                                )

                                if let forecastInsight {
                                    forecastStrip(forecastInsight)
                                }
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(
                        top: BudgetPalSpacing.sm,
                        leading: BudgetPalSpacing.md,
                        bottom: BudgetPalSpacing.sm,
                        trailing: BudgetPalSpacing.md
                    ))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                Section {
                    if urgentBills.isEmpty {
                        BudgetPalEmptyState(
                            title: "No urgent bills waiting on you",
                            message: "Everything looks good so far.",
                            tone: .healthy,
                            systemImage: "checkmark.seal"
                        )
                    } else {
                        ForEach(urgentBills) { bill in
                            urgentBillRow(bill)
                        }
                    }
                } header: {
                    BudgetPalSectionHeader("Needs Attention")
                }

                Section {
                    BudgetPalMetricRow(
                        title: "Income",
                        value: store.money(store.safeToSpend.periodIncome),
                        tone: .healthy,
                        systemImage: "arrow.down.circle.fill"
                    )
                    BudgetPalMetricRow(
                        title: "Expenses",
                        value: store.money(store.safeToSpend.periodExpenses),
                        tone: spendingProgressTone,
                        systemImage: "cart.fill"
                    )
                    BudgetPalMetricRow(
                        title: "Unpaid Bills",
                        value: store.money(store.safeToSpend.unpaidBills),
                        tone: billsProgressTone,
                        systemImage: "calendar.badge.clock"
                    )
                } header: {
                    BudgetPalSectionHeader("Period Snapshot")
                }

                Section {
                    if cashflowEvents.isEmpty {
                        BudgetPalEmptyState(
                            title: "Cashflow timeline is quiet",
                            message: "Income, bills, and expenses will appear here once this period has trusted records.",
                            tone: .neutral,
                            systemImage: "timeline.selection"
                        )
                    } else {
                        ForEach(cashflowEvents.prefix(6)) { event in
                            cashflowRow(event)
                        }
                    }
                } header: {
                    BudgetPalSectionHeader("Cashflow Timeline", subtitle: "Current period, sorted by date.")
                }

                Section {
                    if categoryBreakdown.isEmpty {
                        BudgetPalEmptyState(
                            title: "No category mix yet",
                            message: "Spending categories will appear once this period has home-currency expenses.",
                            tone: .info,
                            systemImage: "chart.pie.fill"
                        )
                    } else {
                        ForEach(categoryBreakdown) { item in
                            BudgetPalProgressBar(
                                title: item.name,
                                value: store.money(item.amount),
                                progress: item.progress,
                                tone: item.tone,
                                caption: nil
                            )
                            .padding(.vertical, BudgetPalSpacing.xs)
                        }
                    }
                } header: {
                    BudgetPalSectionHeader("Spending Mix")
                }

                Section {
                    if dashboardInsights.isEmpty {
                        BudgetPalEmptyState(
                            title: "Insights are getting ready",
                            message: "BudgetPal will surface patterns once it has more trusted records.",
                            tone: .info,
                            systemImage: "sparkles"
                        )
                    } else if priorityInsights.isEmpty {
                        BudgetPalEmptyState(
                            title: "No urgent guidance right now",
                            message: "Forecasts and softer insights are below.",
                            tone: .healthy,
                            systemImage: "checkmark.seal"
                        )
                    } else {
                        ForEach(priorityInsights) { insight in
                            insightNavigationLink(insight)
                        }
                    }
                } header: {
                    BudgetPalSectionHeader("Priority Guidance")
                }

                if !supportingInsights.isEmpty {
                    Section {
                        ForEach(supportingInsights) { insight in
                            insightNavigationLink(insight)
                        }
                    } header: {
                        BudgetPalSectionHeader("More Insights")
                    }
                }

                Section {
                    if store.incomeOccurrences.isEmpty {
                        BudgetPalEmptyState(
                            title: "No income recorded yet",
                            message: "Add income when you are ready to shape this period.",
                            tone: .info,
                            systemImage: "arrow.down.circle"
                        )
                    } else {
                        ForEach(store.incomeOccurrences) { income in
                            HStack {
                                VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                                    Text(income.name)
                                        .font(.body.weight(.medium))
                                    Text(store.shortDate(income.receivedDate))
                                        .font(.budgetPalMetadata)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(store.incomeAmountLabel(income))
                                    .font(.budgetPalRowValue)
                                if income.amountType == .variableEstimate {
                                    Button {
                                        incomeActualDraft = IncomeActualDraft(occurrence: income)
                                    } label: {
                                        Image(systemName: "pencil.circle")
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Set actual income")
                                }
                            }
                        }
                    }
                } header: {
                    BudgetPalSectionHeader("Income This Period")
                }

                Section {
                    if store.safeToSpend.upcomingUnpaidBills.isEmpty {
                        BudgetPalEmptyState(
                            title: "No unpaid bills waiting on you",
                            message: "Everything looks good so far.",
                            tone: .healthy
                        )
                    } else {
                        ForEach(store.safeToSpend.upcomingUnpaidBills) { bill in
                            billRow(bill)
                        }
                    }
                } header: {
                    BudgetPalSectionHeader("All Upcoming Bills")
                }

                FooterListSpacer()
            }
            .navigationTitle("BudgetPal")
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: store.safeToSpend.safeToSpend.amount)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: store.pendingReviewCount)
            .sheet(item: $incomeActualDraft) { draft in
                IncomeActualAmountView(occurrence: draft.occurrence)
            }
        }
    }

    private func cashflowRow(_ event: CashflowEvent) -> some View {
        HStack(alignment: .center, spacing: BudgetPalSpacing.md) {
            Image(systemName: event.systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(event.tone.color)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                Text(event.title)
                    .font(.body.weight(.medium))
                Text(event.subtitle)
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: BudgetPalSpacing.sm)
            Text(event.tone == .healthy ? store.money(event.amount) : "-\(store.money(event.amount))")
                .font(.budgetPalRowValue)
                .foregroundStyle(event.tone.color)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, BudgetPalSpacing.xs)
    }

    private func insightNavigationLink(_ insight: BudgetInsight) -> some View {
        NavigationLink {
            if insight.type == .safeToSpendForecast {
                SafeToSpendForecastDetailView()
            } else {
                InsightDetailView(insight: insight)
            }
        } label: {
            BudgetPalInsightCard(
                title: insight.title,
                summary: insight.summary,
                label: insightLabel(insight),
                tone: insightTone(insight),
                systemImage: insightIcon(insight)
            )
        }
        .listRowInsets(EdgeInsets(
            top: BudgetPalSpacing.xs,
            leading: BudgetPalSpacing.md,
            bottom: BudgetPalSpacing.xs,
            trailing: BudgetPalSpacing.md
        ))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }


    @ViewBuilder
    private func heroBreakdownItem(_ title: String, _ value: String, tone: BudgetPalTone) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.bold))
                .foregroundStyle(tone.color)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func forecastStrip(_ insight: BudgetInsight) -> some View {
        NavigationLink {
            SafeToSpendForecastDetailView()
        } label: {
            HStack(alignment: .top, spacing: BudgetPalSpacing.sm) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BudgetPalTone.info.color)
                VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                    Text("Forecast")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(insight.summary)
                        .font(.budgetPalMetadata)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(BudgetPalSpacing.sm)
            .background(BudgetPalTone.info.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func urgentBillRow(_ bill: BillOccurrence) -> some View {
        BudgetPalCard(style: .inline, tone: billUrgencyTone(bill)) {
            billRowContent(bill, showsUrgency: true)
        }
    }

    @ViewBuilder
    private func billRow(_ bill: BillOccurrence) -> some View {
        billRowContent(bill, showsUrgency: false)
    }

    private func billRowContent(_ bill: BillOccurrence, showsUrgency: Bool) -> some View {
        HStack(spacing: BudgetPalSpacing.sm) {
            Image(systemName: showsUrgency ? billUrgencyTone(bill).iconName : "calendar")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(billUrgencyTone(bill).color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                HStack(spacing: BudgetPalSpacing.sm) {
                    Text(bill.name)
                        .font(.body.weight(.medium))
                    if showsUrgency {
                        BudgetPalStatusPill(billUrgencyLabel(bill), tone: billUrgencyTone(bill), systemImage: nil)
                    }
                }
                Text(billSubtitle(bill))
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: BudgetPalSpacing.sm)
            Text(store.billAmountLabel(bill))
                .font(.budgetPalRowValue)
                .multilineTextAlignment(.trailing)
            Button {
                store.togglePaidState(for: bill.billID, occurrenceDate: bill.dueDate)
            } label: {
                Image(systemName: "checkmark.circle")
                    .font(.title3.weight(.medium))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mark paid")
        }
    }

    private var safeToSpendTone: BudgetPalTone {
        if store.safeToSpend.safeToSpend.amount < 0 {
            return .risk
        }
        if store.safeToSpend.safeToSpend.amount == 0 || store.safeToSpend.unpaidBills.amount > store.safeToSpend.safeToSpend.amount {
            return .warning
        }
        return .healthy
    }

    private var safeToSpendStatus: String {
        switch safeToSpendTone {
        case .healthy:
            return "On track"
        case .warning:
            return "Watch"
        case .risk:
            return "Tight"
        case .neutral:
            return "Steady"
        case .info:
            return "Updated"
        }
    }

    private var safeToSpendMessage: String {
        switch safeToSpendTone {
        case .healthy:
            return store.safeToSpend.upcomingUnpaidBills.isEmpty ? "Everything looks good so far." : "You're on track this month."
        case .warning:
            return "Spending is getting tight."
        case .risk:
            return "Review bills and expenses before spending more."
        case .neutral, .info:
            return "BudgetPal is keeping this period in view."
        }
    }

    private var urgentBills: [BillOccurrence] {
        Array(store.safeToSpend.upcomingUnpaidBills.prefix(3))
    }

    private var dashboardInsights: [BudgetInsight] {
        store.insights.sorted { left, right in
            insightPriority(left.type) < insightPriority(right.type)
        }
    }

    private var forecastInsight: BudgetInsight? {
        store.insights.first { $0.type == .safeToSpendForecast }
    }

    private var priorityInsights: [BudgetInsight] {
        dashboardInsights.filter { insightPriority($0.type) <= 3 }
    }

    private var supportingInsights: [BudgetInsight] {
        dashboardInsights.filter { insightPriority($0.type) > 3 }
    }

    private var cashflowEvents: [CashflowEvent] {
        let income = store.incomeOccurrences.map { occurrence in
            CashflowEvent(
                id: "income-\(occurrence.id)",
                title: occurrence.name,
                subtitle: "Income · \(store.shortDate(occurrence.receivedDate))",
                amount: occurrence.amount,
                date: occurrence.receivedDate,
                tone: .healthy,
                systemImage: "arrow.down.circle.fill"
            )
        }
        let bills = currentBillOccurrences.map { bill in
            CashflowEvent(
                id: "bill-\(bill.id)",
                title: bill.name,
                subtitle: "\(billUrgencyLabel(bill)) · \(store.shortDate(bill.dueDate))",
                amount: bill.amount,
                date: bill.dueDate,
                tone: bill.paymentState == .unpaid ? .warning : .neutral,
                systemImage: "calendar.badge.clock"
            )
        }
        let expenses = periodExpenses.map { expense in
            CashflowEvent(
                id: "expense-\(expense.id.uuidString)",
                title: expense.name,
                subtitle: "\(categoryName(for: expense.categoryID)) · \(store.shortDate(expense.spentAt))",
                amount: expense.amount,
                date: expense.spentAt,
                tone: .info,
                systemImage: categoryIcon(for: expense.categoryID)
            )
        }
        return (income + bills + expenses).sorted { $0.date < $1.date }
    }

    private var currentBillOccurrences: [BillOccurrence] {
        RecurrenceOccurrenceGenerator.billOccurrences(
            from: store.state.bills,
            in: store.state.budgetPeriod,
            paymentOverrides: store.state.paymentOverrides
        )
    }

    private var periodExpenses: [Expense] {
        store.state.expenses.filter { store.state.budgetPeriod.contains($0.spentAt) }
    }

    private var categoryBreakdown: [CategoryBreakdown] {
        let homeCurrency = store.homeCurrencyCode.uppercased()
        let expenses = periodExpenses.filter { $0.amount.currencyCode.uppercased() == homeCurrency }
        let groups = Dictionary(grouping: expenses, by: \.categoryID)
            .map { (id: $0.key, total: $0.value.reduce(Decimal(0)) { $0 + $1.amount.amount }) }
            .sorted { $0.total > $1.total }
        let total = groups.reduce(Decimal(0)) { $0 + $1.total }
        guard total > 0 else { return [] }
        return groups.prefix(4).map { group in
            CategoryBreakdown(
                id: group.id,
                name: categoryName(for: group.id),
                amount: Money(amount: group.total, currencyCode: homeCurrency),
                progress: progressFraction(group.total, over: total),
                tone: categoryTone(for: group.id),
                systemImage: categoryIcon(for: group.id)
            )
        }
    }

    private var spendingProgress: Double {
        progressFraction(store.safeToSpend.periodExpenses.amount, over: store.safeToSpend.periodIncome.amount)
    }

    private var spendingProgressTone: BudgetPalTone {
        guard store.safeToSpend.periodIncome.amount > 0 else {
            return store.safeToSpend.periodExpenses.amount > 0 ? .warning : .neutral
        }
        if spendingProgress >= 1 {
            return .risk
        }
        if spendingProgress >= 0.75 {
            return .warning
        }
        return .healthy
    }

    private var spendingProgressValue: String {
        guard store.safeToSpend.periodIncome.amount > 0 else {
            return store.safeToSpend.periodExpenses.amount > 0 ? "No income yet" : "Not started"
        }
        return "\(Int((spendingProgress * 100).rounded()))%"
    }

    private var spendingProgressCaption: String {
        if store.safeToSpend.periodIncome.amount <= 0 {
            return store.safeToSpend.periodExpenses.amount > 0 ? "Expenses are recorded before income for this period." : "Add income to see spending progress."
        }
        return "\(store.money(store.safeToSpend.periodExpenses)) spent from \(store.money(store.safeToSpend.periodIncome)) income."
    }

    private var billsProgress: Double {
        let total = store.safeToSpend.paidBills.amount + store.safeToSpend.unpaidBills.amount
        guard total > 0 else { return 0 }
        return progressFraction(store.safeToSpend.paidBills.amount, over: total)
    }

    private var billsProgressTone: BudgetPalTone {
        store.safeToSpend.unpaidBills.amount > 0 ? .warning : .healthy
    }

    private var billsProgressValue: String {
        let total = store.safeToSpend.paidBills.amount + store.safeToSpend.unpaidBills.amount
        guard total > 0 else { return "No bills due" }
        return "\(Int((billsProgress * 100).rounded()))%"
    }

    private var billsProgressCaption: String {
        if store.safeToSpend.unpaidBills.amount <= 0 {
            return "No unpaid bills are counted against Safe to Spend."
        }
        return "\(store.money(store.safeToSpend.unpaidBills)) still unpaid this period."
    }

    private func insightTone(_ insight: BudgetInsight) -> BudgetPalTone {
        switch insight.tone {
        case .informational:
            return .info
        case .watch:
            return .warning
        case .actionSuggested:
            return insight.type == .cashCrunchWarning ? .risk : .healthy
        }
    }

    private func insightIcon(_ insight: BudgetInsight) -> String {
        switch insight.type {
        case .cashCrunchWarning:
            return "exclamationmark.triangle.fill"
        case .billIncrease:
            return "arrow.up.forward.circle.fill"
        case .unusualSpending:
            return "magnifyingglass.circle.fill"
        case .safeToSpendForecast:
            return "chart.line.uptrend.xyaxis"
        case .categoryBudgetSuggestion:
            return "tag.fill"
        case .recurringChargeInsight:
            return "repeat.circle.fill"
        case .notificationSuggestion:
            return "bell.badge.fill"
        case .spendingTrend:
            return "chart.bar.fill"
        }
    }

    private func insightLabel(_ insight: BudgetInsight) -> String {
        if insight.detail.isProposal {
            return "Suggestion"
        }
        switch insight.type {
        case .safeToSpendForecast:
            return "Forecast"
        case .cashCrunchWarning, .billIncrease, .unusualSpending, .spendingTrend:
            return "Watch"
        case .notificationSuggestion:
            return "Reminder"
        case .categoryBudgetSuggestion, .recurringChargeInsight:
            return "Insight"
        }
    }

    private func insightPriority(_ type: BudgetInsightType) -> Int {
        switch type {
        case .cashCrunchWarning:
            return 0
        case .billIncrease:
            return 1
        case .unusualSpending:
            return 2
        case .spendingTrend:
            return 3
        case .safeToSpendForecast:
            return 4
        case .categoryBudgetSuggestion:
            return 5
        case .recurringChargeInsight:
            return 6
        case .notificationSuggestion:
            return 7
        }
    }

    private func billSubtitle(_ bill: BillOccurrence) -> String {
        "\(billUrgencyLabel(bill)) · \(store.shortDate(bill.dueDate))"
    }

    private func billUrgencyTone(_ bill: BillOccurrence) -> BudgetPalTone {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dueDate = calendar.startOfDay(for: bill.dueDate)
        let daysAway = calendar.dateComponents([.day], from: today, to: dueDate).day ?? 0

        if daysAway < 0 {
            return .risk
        }
        if daysAway <= 1 {
            return .warning
        }
        return .info
    }

    private func billUrgencyLabel(_ bill: BillOccurrence) -> String {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dueDate = calendar.startOfDay(for: bill.dueDate)
        let daysAway = calendar.dateComponents([.day], from: today, to: dueDate).day ?? 0

        if daysAway < 0 {
            return "Overdue"
        }
        if daysAway == 0 {
            return "Due today"
        }
        if daysAway == 1 {
            return "Due tomorrow"
        }
        return "Due in \(daysAway) days"
    }

    private func progressFraction(_ numerator: Decimal, over denominator: Decimal) -> Double {
        guard denominator > 0 else { return 0 }
        let raw = NSDecimalNumber(decimal: numerator / denominator).doubleValue
        guard raw.isFinite else { return 0 }
        return raw
    }

    private func categoryName(for id: UUID?) -> String {
        guard let id,
              let category = store.state.categories.first(where: { $0.id == id }) else {
            return "Uncategorized"
        }
        return category.name
    }

    private func categoryIcon(for id: UUID?) -> String {
        if let id,
           let category = store.state.categories.first(where: { $0.id == id }),
           let icon = category.iconSystemName {
            return icon
        }
        let name = categoryName(for: id).lowercased()
        if name.contains("grocer") { return "cart.fill" }
        if name.contains("transport") { return "car.fill" }
        if name.contains("shop") { return "bag.fill" }
        if name.contains("housing") { return "house.fill" }
        if name.contains("utilit") { return "bolt.fill" }
        if name.contains("income") { return "arrow.down.circle.fill" }
        return "tag.fill"
    }

    private func categoryTone(for id: UUID?) -> BudgetPalTone {
        guard let id,
              let category = store.state.categories.first(where: { $0.id == id }) else {
            return .neutral
        }
        switch category.kind {
        case .income:
            return .healthy
        case .bill:
            return .warning
        case .expense:
            return .info
        }
    }
}

private struct RecordsView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sheet: RecordSheet?
    @State private var selectedSegment: RecordsSegment = .expenses

    private enum RecordsSegment: String, CaseIterable, Identifiable {
        case expenses = "Expenses"
        case bills = "Bills"
        case income = "Income"

        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Record type", selection: recordsSegmentBinding) {
                        ForEach(RecordsSegment.allCases) { segment in
                            Text(segment.rawValue).tag(segment)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    summaryHeader
                }
                .listRowInsets(EdgeInsets(
                    top: BudgetPalSpacing.sm,
                    leading: BudgetPalSpacing.md,
                    bottom: BudgetPalSpacing.sm,
                    trailing: BudgetPalSpacing.md
                ))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                switch selectedSegment {
                case .expenses:
                    expensesContent
                case .bills:
                    billsContent
                case .income:
                    incomeContent
                }

                Section {
                    NavigationLink {
                        ManageCategoriesView()
                    } label: {
                        Label("Manage Categories", systemImage: "tag")
                    }
                }

                FooterListSpacer()
            }
            .navigationTitle("Records")
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: selectedSegment)
            .sheet(item: $sheet) { sheet in
                Group {
                    switch sheet {
                    case let .income(record):
                        IncomeFormView(income: record)
                    case let .bill(record):
                        BillFormView(bill: record)
                    case let .expense(record):
                        ExpenseFormView(expense: record, categories: store.expenseCategories)
                    case .category:
                        CategoryFormView()
                    }
                }
                #if os(iOS)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                #endif
            }
        }
    }

    private var recordsSegmentBinding: Binding<RecordsSegment> {
        Binding(
            get: { selectedSegment },
            set: { newValue in
                if reduceMotion {
                    selectedSegment = newValue
                } else {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        selectedSegment = newValue
                    }
                }
            }
        )
    }

    @ViewBuilder
    private var summaryHeader: some View {
        switch selectedSegment {
        case .expenses:
            BudgetPalSummaryHeader(
                title: "Spending This Period",
                value: store.money(store.safeToSpend.periodExpenses),
                subtitle: topExpenseCategoryLabel,
                tone: .info,
                systemImage: "cart.fill",
                metrics: [
                    ("Records", "\(store.state.expenses.count)"),
                    ("Categories", "\(Set(store.state.expenses.map(\.categoryID)).count)"),
                    ("This Period", "\(periodExpenses.count)")
                ]
            )
        case .bills:
            BudgetPalSummaryHeader(
                title: "Bills",
                value: store.money(store.safeToSpend.unpaidBills),
                subtitle: nextBillLabel,
                tone: store.safeToSpend.unpaidBills.amount > 0 ? .warning : .healthy,
                systemImage: "calendar.badge.clock",
                metrics: [
                    ("Unpaid", store.money(store.safeToSpend.unpaidBills)),
                    ("Paid", store.money(store.safeToSpend.paidBills)),
                    ("Records", "\(store.state.bills.count)")
                ]
            )
        case .income:
            BudgetPalSummaryHeader(
                title: "Income",
                value: store.money(store.safeToSpend.periodIncome),
                subtitle: "\(variableIncomeCount) estimated or variable source\(variableIncomeCount == 1 ? "" : "s")",
                tone: .healthy,
                systemImage: "arrow.down.circle.fill",
                metrics: [
                    ("Records", "\(store.state.income.count)"),
                    ("This Period", "\(store.incomeOccurrences.count)"),
                    ("Variable", "\(variableIncomeCount)")
                ]
            )
        }
    }

    @ViewBuilder
    private var expensesContent: some View {
        if store.state.expenses.isEmpty {
            Section {
                BudgetPalEmptyState(
                    title: "No spending recorded yet",
                    message: "Expenses will appear here as you add them.",
                    tone: .neutral,
                    systemImage: "cart"
                )
            }
        } else {
            ForEach(groupedExpenses, id: \.title) { group in
                Section {
                    ForEach(group.items) { expense in
                        Button {
                            sheet = .expense(expense)
                        } label: {
                            BudgetPalRecordRow(
                                title: expense.name,
                                subtitle: store.shortDate(expense.spentAt),
                                amount: store.money(expense.amount),
                                category: categoryName(for: expense.categoryID),
                                tone: categoryTone(for: expense.categoryID, kind: .expense),
                                systemImage: categoryIcon(for: expense.categoryID, kind: .expense),
                                status: nil
                            )
                        }
                    }
                    .onDelete { deleteExpenses($0, in: group.items) }
                } header: {
                    BudgetPalSectionHeader(group.title)
                }
            }
        }
    }

    @ViewBuilder
    private var billsContent: some View {
        if store.state.bills.isEmpty {
            Section {
                BudgetPalEmptyState(
                    title: "No bills added yet",
                    message: "Track recurring bills so Safe to Spend can stay grounded.",
                    tone: .warning,
                    systemImage: "calendar.badge.plus"
                )
            }
        } else {
            ForEach(groupedBills, id: \.title) { group in
                Section {
                    ForEach(group.items) { bill in
                        Button {
                            sheet = .bill(bill)
                        } label: {
                            BudgetPalRecordRow(
                                title: bill.name,
                                subtitle: store.billSubtitle(bill),
                                amount: store.billAmountLabel(bill),
                                category: categoryName(for: bill.categoryID),
                                tone: store.isPaid(bill) ? .healthy : .warning,
                                systemImage: categoryIcon(for: bill.categoryID, kind: .bill),
                                status: store.isPaid(bill) ? "Paid" : "Unpaid"
                            )
                        }
                    }
                    .onDelete { deleteBills($0, in: group.items) }
                } header: {
                    BudgetPalSectionHeader(group.title)
                }
            }
        }
    }

    @ViewBuilder
    private var incomeContent: some View {
        if store.state.income.isEmpty {
            Section {
                BudgetPalEmptyState(
                    title: "No income records yet",
                    message: "Add your first income source to help BudgetPal estimate what is safe.",
                    tone: .info,
                    systemImage: "arrow.down.circle"
                )
            }
        } else {
            ForEach(groupedIncome, id: \.title) { group in
                Section {
                    ForEach(group.items) { income in
                        Button {
                            sheet = .income(income)
                        } label: {
                            BudgetPalRecordRow(
                                title: income.name,
                                subtitle: store.shortDate(income.receivedDate),
                                amount: store.incomeAmountLabel(income),
                                category: categoryName(for: income.categoryID),
                                tone: income.amountType == .variableEstimate ? .info : .healthy,
                                systemImage: categoryIcon(for: income.categoryID, kind: .income),
                                status: income.amountType == .variableEstimate ? "Estimate" : "Fixed"
                            )
                        }
                    }
                    .onDelete { deleteIncome($0, in: group.items) }
                } header: {
                    BudgetPalSectionHeader(group.title)
                }
            }
        }
    }

    private var periodExpenses: [Expense] {
        store.state.expenses.filter { store.state.budgetPeriod.contains($0.spentAt) }
    }

    private var variableIncomeCount: Int {
        store.state.income.filter { $0.amountType == .variableEstimate }.count
    }

    private var topExpenseCategoryLabel: String {
        guard let top = Dictionary(grouping: periodExpenses, by: \.categoryID)
            .map({ (id: $0.key, total: $0.value.reduce(Decimal(0)) { $0 + $1.amount.amount }) })
            .sorted(by: { $0.total > $1.total })
            .first else {
            return "No spending recorded for this period."
        }
        return "Top category: \(categoryName(for: top.id))"
    }

    private var nextBillLabel: String {
        guard let bill = store.safeToSpend.upcomingUnpaidBills.first else {
            return "No unpaid bills waiting on you."
        }
        return "Next unpaid: \(bill.name) · \(store.shortDate(bill.dueDate))"
    }

    private var groupedExpenses: [(title: String, items: [Expense])] {
        let calendar = Calendar.current
        let sorted = store.state.expenses.sorted { $0.spentAt > $1.spentAt }
        let groups = Dictionary(grouping: sorted) { expense in
            calendar.startOfDay(for: expense.spentAt)
        }
        return groups.keys.sorted(by: >).map { date in
            (title: store.shortDate(date), items: groups[date] ?? [])
        }
    }

    private var groupedBills: [(title: String, items: [Bill])] {
        let unpaid = store.state.bills
            .filter { !store.isPaid($0) }
            .sorted { $0.dueDate < $1.dueDate }
        let paid = store.state.bills
            .filter { store.isPaid($0) }
            .sorted { $0.dueDate > $1.dueDate }
        return [
            (title: "Unpaid", items: unpaid),
            (title: "Paid", items: paid)
        ].filter { !$0.items.isEmpty }
    }

    private var groupedIncome: [(title: String, items: [Income])] {
        let recurring = store.state.income
            .filter { $0.recurrence != nil }
            .sorted { $0.receivedDate > $1.receivedDate }
        let oneTime = store.state.income
            .filter { $0.recurrence == nil }
            .sorted { $0.receivedDate > $1.receivedDate }
        return [
            (title: "Recurring", items: recurring),
            (title: "One-Time", items: oneTime)
        ].filter { !$0.items.isEmpty }
    }

    private func categoryName(for id: UUID?) -> String {
        guard let id,
              let category = store.state.categories.first(where: { $0.id == id }) else {
            return "Uncategorized"
        }
        return category.name
    }

    private func categoryIcon(for id: UUID?, kind fallbackKind: CategoryKind) -> String {
        if let id,
           let category = store.state.categories.first(where: { $0.id == id }),
           let icon = category.iconSystemName {
            return icon
        }
        let name = categoryName(for: id).lowercased()
        if name.contains("grocer") { return "cart.fill" }
        if name.contains("transport") { return "car.fill" }
        if name.contains("shop") { return "bag.fill" }
        if name.contains("housing") { return "house.fill" }
        if name.contains("utilit") { return "bolt.fill" }
        if name.contains("income") { return "arrow.down.circle.fill" }
        switch fallbackKind {
        case .income:
            return "arrow.down.circle.fill"
        case .bill:
            return "calendar.badge.clock"
        case .expense:
            return "cart.fill"
        }
    }

    private func categoryTone(for id: UUID?, kind fallbackKind: CategoryKind) -> BudgetPalTone {
        guard let id,
              let category = store.state.categories.first(where: { $0.id == id }) else {
            return fallbackKind == .expense ? .neutral : .info
        }
        switch category.kind {
        case .income:
            return .healthy
        case .bill:
            return .warning
        case .expense:
            return .info
        }
    }

    private func deleteExpenses(_ offsets: IndexSet, in visibleItems: [Expense]) {
        let ids = offsets.map { visibleItems[$0].id }
        let indexes = IndexSet(ids.compactMap { id in
            store.state.expenses.firstIndex { $0.id == id }
        })
        store.deleteExpenses(at: indexes)
    }

    private func deleteBills(_ offsets: IndexSet, in visibleItems: [Bill]) {
        let ids = offsets.map { visibleItems[$0].id }
        let indexes = IndexSet(ids.compactMap { id in
            store.state.bills.firstIndex { $0.id == id }
        })
        store.deleteBills(at: indexes)
    }

    private func deleteIncome(_ offsets: IndexSet, in visibleItems: [Income]) {
        let ids = offsets.map { visibleItems[$0].id }
        let indexes = IndexSet(ids.compactMap { id in
            store.state.income.firstIndex { $0.id == id }
        })
        store.deleteIncome(at: indexes)
    }
}

private struct ManageCategoriesView: View {
    @EnvironmentObject private var store: BudgetPalStore

    var body: some View {
        List {
            Section {
                BudgetPalSummaryHeader(
                    title: "Categories",
                    value: "\(store.state.categories.count)",
                    subtitle: "Presentation labels for income, bills, and expenses.",
                    tone: .info,
                    systemImage: "tag.fill",
                    metrics: [
                        ("Expenses", "\(categoryCount(.expense))"),
                        ("Bills", "\(categoryCount(.bill))"),
                        ("Income", "\(categoryCount(.income))")
                    ]
                )
            }
            .listRowInsets(EdgeInsets(
                top: BudgetPalSpacing.sm,
                leading: BudgetPalSpacing.md,
                bottom: BudgetPalSpacing.sm,
                trailing: BudgetPalSpacing.md
            ))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            ForEach(CategoryKind.allCasesForDisplay, id: \.rawValue) { kind in
                let categories = store.state.categories.filter { $0.kind == kind }
                if !categories.isEmpty {
                    Section(kind.rawValue.capitalized) {
                        ForEach(categories) { category in
                            HStack {
                                BudgetPalCategoryIcon(category: category, fallbackKind: category.kind, size: 34)
                                Text(category.name)
                                    .font(.body.weight(.medium))
                                Spacer()
                                BudgetPalStatusPill(category.kind.rawValue.capitalized, tone: tone(for: category), systemImage: "tag.fill")
                            }
                        }
                        .onDelete { offsets in
                            let ids = offsets.map { categories[$0].id }
                            ids.forEach(store.deleteCategory)
                        }
                    }
                }
            }
        }
        .navigationTitle("Categories")
    }

    private func categoryCount(_ kind: CategoryKind) -> Int {
        store.state.categories.filter { $0.kind == kind }.count
    }

    private func tone(for category: BudgetCategory) -> BudgetPalTone {
        switch category.kind {
        case .income:
            return .healthy
        case .bill:
            return .warning
        case .expense:
            return .info
        }
    }
}

private extension CategoryKind {
    static var allCasesForDisplay: [CategoryKind] {
        [.expense, .bill, .income]
    }
}

private struct ReviewInboxView: View {
    @EnvironmentObject private var store: BudgetPalStore

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        Task {
                            await store.syncGmailNow()
                        }
                    } label: {
                        if store.isGmailSyncing {
                            Label("Syncing Gmail...", systemImage: "arrow.triangle.2.circlepath")
                        } else {
                            Label("Sync Gmail now", systemImage: "envelope.badge")
                        }
                    }
                    .disabled(!store.state.preferences.gmailSyncEnabled || store.isGmailSyncing)
                    Button("Try a sample scan") {
                        store.enqueueSampleScan()
                    }
                }

                if store.isGmailSyncing || store.lastGmailSyncStatus != nil || store.lastError != nil {
                    Section {
                        if store.isGmailSyncing {
                            HStack {
                                ProgressView()
                                Text(store.lastGmailSyncStatus ?? "Checking Gmail...")
                                    .font(.subheadline)
                            }
                        } else if let status = store.lastGmailSyncStatus {
                            BudgetPalStatusPill(status, tone: .info, systemImage: "envelope.badge")
                        }
                        if let lastError = store.lastError {
                            BudgetPalEmptyState(title: lastError, tone: .risk)
                        }
                    } header: {
                        BudgetPalSectionHeader("Sync Status")
                    }
                }

                if !store.state.pendingPatternContributionPrompts.isEmpty {
                    Section("Improve Parsing") {
                        ForEach(store.state.pendingPatternContributionPrompts) { submission in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Share anonymous rule for \(submission.pattern.match.senderDomain)?")
                                Text("BudgetPal will send only sanitized labels and sender domain, not email text or amounts.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack {
                                    Button("Share") {
                                        Task {
                                            await store.submitPatternContribution(submission.id)
                                        }
                                    }
                                    .buttonStyle(.borderless)
                                    Button("Dismiss") {
                                        store.dismissPatternContribution(submission.id)
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                }

                if store.pendingReviewItems.isEmpty {
                    BudgetPalEmptyState(
                        title: "You're all caught up",
                        message: "No proposed records need review right now.",
                        tone: .healthy,
                        systemImage: "tray.fill"
                    )
                } else {
                    ForEach(store.pendingReviewItems) { item in
                        NavigationLink {
                            ReviewProposalView(item: item)
                        } label: {
                            BudgetPalRecordRow(
                                title: store.reviewTitle(for: item),
                                subtitle: store.reviewSubtitle(for: item),
                                amount: store.reviewAmountLabel(for: item),
                                category: reviewCategoryLabel(for: item),
                                tone: reviewTone(for: item),
                                systemImage: reviewIcon(for: item),
                                status: reviewStatus(for: item)
                            )
                        }
                    }
                }

                FooterListSpacer()
            }
            .navigationTitle("Review Inbox")
        }
    }

    private func reviewCategoryLabel(for item: ReviewQueueItem) -> String {
        item.proposal.categoryHint ?? item.proposal.kind.rawValue.capitalized
    }

    private func reviewStatus(for item: ReviewQueueItem) -> String {
        item.attentionFlags.isEmpty ? "Proposal" : "Needs review"
    }

    private func reviewTone(for item: ReviewQueueItem) -> BudgetPalTone {
        if !item.attentionFlags.isEmpty { return .warning }
        switch item.proposal.kind {
        case .income, .refund:
            return .healthy
        case .bill:
            return .warning
        case .expense:
            return .info
        case .payment:
            return .neutral
        }
    }

    private func reviewIcon(for item: ReviewQueueItem) -> String {
        switch item.proposal.kind {
        case .income:
            return "arrow.down.circle.fill"
        case .bill:
            return "calendar.badge.clock"
        case .expense:
            return "cart.fill"
        case .payment:
            return "creditcard.fill"
        case .refund:
            return "arrow.uturn.backward.circle.fill"
        }
    }
}

private struct ReviewProposalView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var item: ReviewQueueItem
    @State private var name: String
    @State private var amount: String
    @State private var currencyCode: String
    @State private var date: Date
    @State private var spendingTreatment: BillSpendingTreatment

    init(item: ReviewQueueItem) {
        self.item = item
        _name = State(initialValue: item.proposal.merchantOrPayee ?? "")
        _amount = State(initialValue: item.proposal.amount.map { "\($0.amount)" } ?? "")
        _currencyCode = State(initialValue: item.proposal.amount?.currencyCode ?? SupportedCurrency.defaultHomeCurrency.rawValue)
        _date = State(initialValue: item.proposal.dueDate ?? item.proposal.occurredAt ?? Date())
        _spendingTreatment = State(initialValue: item.proposal.billSpendingTreatment ?? .countsAsBill)
    }

    var body: some View {
        Form {
            Section("Detected Record") {
                StatRow(title: "Type", value: item.proposal.kind.rawValue.capitalized)
                TextField("Name", text: $name)
                TextField("Amount", text: $amount)
                CurrencyPicker(selection: $currencyCode)
                DatePicker(item.proposal.kind == .bill ? "Due" : "Date", selection: $date, displayedComponents: .date)
            }

            if item.proposal.kind == .bill && item.proposal.billAmountType == .variableEstimate {
                Section("Spending") {
                    Picker("Count this as", selection: $spendingTreatment) {
                        Text("Use statement as bill").tag(BillSpendingTreatment.countsAsBill)
                        Text("Purchases tracked separately").tag(BillSpendingTreatment.expensesTrackedSeparately)
                    }
                }
            }

            if !item.attentionFlags.isEmpty {
                Section("Flags") {
                    ForEach(item.attentionFlags, id: \.self) { flag in
                        Text(flag.rawValue.capitalized)
                    }
                }
            }

            Section {
                Button("Confirm") {
                    store.confirmProposal(
                        item.id,
                        name: name,
                        amountText: amount,
                        date: date,
                        categoryID: nil,
                        currencyCode: currencyCode,
                        spendingTreatment: spendingTreatment
                    )
                    dismiss()
                }
                .disabled(!canConfirm)

                Button("Defer") {
                    store.deferProposal(item.id)
                    dismiss()
                }

                if let target = store.pendingReviewItems.first(where: { $0.id != item.id }) {
                    Button("Merge with first pending duplicate") {
                        store.mergeProposal(item.id, into: target.id)
                        dismiss()
                    }
                }

                Button("Reject", role: .destructive) {
                    store.rejectProposal(item.id)
                    dismiss()
                }
            }
        }
        .navigationTitle("Review")
    }

    private var canConfirm: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            Decimal(string: amount) != nil &&
            item.proposal.kind != .payment &&
            item.proposal.kind != .refund
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var advancedAction: AdvancedSettingsAction?

    private enum AdvancedSettingsAction: Identifiable {
        case disconnectGmail
        case signOutProfile
        case signOutAIBeta
        case deleteProfileAndLocalData
        case deleteLocalData

        var id: String {
            switch self {
            case .disconnectGmail: return "disconnect-gmail"
            case .signOutProfile: return "sign-out-profile"
            case .signOutAIBeta: return "sign-out-ai-beta"
            case .deleteProfileAndLocalData: return "delete-profile-local"
            case .deleteLocalData: return "delete-local"
            }
        }

        var confirmationTitle: String {
            switch self {
            case .disconnectGmail:
                return "Disconnect Gmail?"
            case .signOutProfile:
                return "Sign out of BudgetPal Profile?"
            case .signOutAIBeta:
                return "Sign out of AI beta?"
            case .deleteProfileAndLocalData:
                return "Delete profile and local data?"
            case .deleteLocalData:
                return "Delete local data?"
            }
        }

        var confirmationMessage: String {
            switch self {
            case .disconnectGmail:
                return "BudgetPal will stop future Gmail scans and remove stored token state. Confirmed budget records stay until you delete them."
            case .signOutProfile:
                return "BudgetPal will remove this device's profile session and stop sync until you sign in again. Local budget records stay on this device."
            case .signOutAIBeta:
                return "AI assistance will be disabled until you sign in again."
            case .deleteProfileAndLocalData:
                return "This removes synced profile records, account identity, and local data for this device."
            case .deleteLocalData:
                return "This removes local trusted records, proposals, reminder preferences, and local settings on this device."
            }
        }

        var buttonTitle: String {
            switch self {
            case .disconnectGmail:
                return "Disconnect Gmail"
            case .signOutProfile:
                return "Sign Out of Profile"
            case .signOutAIBeta:
                return "Sign Out"
            case .deleteProfileAndLocalData:
                return "Delete Profile and Local Data"
            case .deleteLocalData:
                return "Delete Local Data"
            }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    BudgetPalSettingsRow(
                        title: "Home Currency",
                        subtitle: "Used for Safe to Spend and summaries.",
                        value: store.homeCurrencyCode,
                        tone: .info,
                        systemImage: "globe"
                    )
                    BudgetPalSettingsRow(
                        title: "Session",
                        subtitle: "BudgetPal stays unlocked until this session ends.",
                        value: sessionExpiryLabel,
                        tone: .healthy,
                        systemImage: "lock.open.fill"
                    )
                    Button("Lock BudgetPal") {
                        store.lock()
                    }
                } header: {
                    BudgetPalSectionHeader("Account")
                }

                Section {
                    BudgetPalCard(style: .inline, tone: .healthy) {
                        Text("Budget records are local-first. Email and AI proposals require your review before they affect Safe to Spend.")
                            .font(.budgetPalBody)
                    }
                    if !store.safeToSpend.conversionWarnings.isEmpty {
                        BudgetPalEmptyState(
                            title: "Exchange rates need a refresh",
                            message: "Some foreign-currency records are not included until rates update.",
                            tone: .warning,
                            systemImage: "arrow.triangle.2.circlepath"
                        )
                    }
                } header: {
                    BudgetPalSectionHeader("Privacy")
                }

                Section {
                    if store.hasAccountProfile {
                        BudgetPalSettingsRow(
                            title: "BudgetPal Profile",
                            subtitle: "Trusted records can sync across your devices.",
                            value: store.state.accountProfile.email ?? "Signed in",
                            tone: .info,
                            systemImage: "person.crop.circle"
                        )
                        HStack {
                            Text("Status")
                            Spacer()
                            BudgetPalStatusPill(profileSyncStatusLabel, tone: profileSyncTone)
                        }
                        StatRow(title: "Last Sync", value: profileSyncLabel)
                        Button("Sync Now") {
                            Task { await store.syncProfileNow() }
                        }
                        Button("Sign Out of Profile", role: .destructive) {
                            advancedAction = .signOutProfile
                        }
                    } else {
                        BudgetPalEmptyState(
                            title: "Profile sync is optional",
                            message: "Use a BudgetPal profile to sync trusted records and watched merchants across devices.",
                            tone: .info,
                            systemImage: "person.crop.circle"
                        )
                    }
                    HStack {
                        Text("Status")
                        Spacer()
                        BudgetPalStatusPill(cloudSyncStatusLabel, tone: cloudSyncTone)
                    }
                    Toggle("Trusted-record sync", isOn: Binding(
                        get: { store.state.preferences.cloudSyncEnabled },
                        set: { store.setCloudSyncEnabled($0) }
                    ))
                } header: {
                    BudgetPalSectionHeader("Sync")
                }

                Section {
                    Toggle("Gmail sync", isOn: Binding(
                        get: { store.state.preferences.gmailSyncEnabled },
                        set: { store.setGmailSyncEnabled($0) }
                    ))
                    HStack {
                        Text("Gmail")
                        Spacer()
                        BudgetPalStatusPill(gmailStatus, tone: gmailTone)
                    }
                    Text("Gmail scans are optional and only create proposed records for review.")
                        .font(.budgetPalMetadata)
                        .foregroundStyle(.secondary)
                    NavigationLink("Watched Merchants") {
                        WatchedMerchantsView()
                    }
                    Button("Connect Gmail") {
                        Task { await store.connectGmail() }
                    }
                } header: {
                    BudgetPalSectionHeader("Integrations")
                }

                Section {
                    VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
                        HStack {
                            Text("AI Beta Access")
                                .font(.budgetPalSectionTitle)
                            Spacer()
                            BudgetPalStatusPill(store.hasAIBetaAccess ? "Enabled" : "Invite-only", tone: store.hasAIBetaAccess ? .healthy : .neutral, systemImage: "sparkles")
                        }
                        Text(store.hasAIBetaAccess ? "Optional AI assistance is available for drafting and explanations." : "Gmail shared-pattern parsing remains available without AI access.")
                            .font(.budgetPalMetadata)
                            .foregroundStyle(.secondary)
                        Toggle("OpenAI automations", isOn: Binding(
                            get: { store.state.aiParsingSettings.isEnabled },
                            set: { store.setOpenAIAutomationsEnabled($0) }
                        ))
                        .disabled(!store.hasAIBetaAccess)
                        Button("Refresh AI access") {
                            Task { await store.refreshAIBetaFeatureFlags() }
                        }
                        if !store.hasAIBetaAccess {
                            #if DEBUG
                            Button {
                                Task { await store.completeLocalAIBetaSignInForDebug() }
                            } label: {
                                Label("Use Local AI Access", systemImage: "wand.and.sparkles")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(BudgetPalBrand.teal, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            #endif
                            SignInWithAppleButton(.signIn) { request in
                                store.beginAIBetaSignInRequest()
                                request.requestedScopes = [.email]
                            } onCompletion: { result in
                                handleAIBetaSignIn(result)
                            }
                            .frame(height: 44)
                        }
                        DisclosureGroup("Access details") {
                            aiBetaStatusRows
                        }
                    }
                } header: {
                    BudgetPalSectionHeader("AI Assistance")
                }

                Section {
                    NavigationLink("Support and privacy guidance") {
                        SupportView()
                    }
                    if let manifest = store.exportManifest() {
                        Text("Export includes: \(manifest.includedRecordKinds.map(\.rawValue).joined(separator: ", "))")
                            .font(.budgetPalMetadata)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    BudgetPalSectionHeader("Support")
                }

                Section {
                    Button("Disconnect Gmail", role: .destructive) {
                        advancedAction = .disconnectGmail
                    }
                    .disabled(!isGmailConnectedOrEnabled)
                    if store.hasAIBetaAccess {
                        Button("Sign out of AI beta", role: .destructive) {
                            advancedAction = .signOutAIBeta
                        }
                    }
                    if store.hasAccountProfile {
                        Button("Delete Profile and Local Data", role: .destructive) {
                            advancedAction = .deleteProfileAndLocalData
                        }
                    }
                    Button("Delete Local Data", role: .destructive) {
                        advancedAction = .deleteLocalData
                    }
                } header: {
                    BudgetPalSectionHeader("Advanced", subtitle: "Sensitive account and data actions.")
                }

                FooterListSpacer()
            }
            .navigationTitle("Settings")
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: store.hasAIBetaAccess)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: store.hasAccountProfile)
            .confirmationDialog(
                advancedAction?.confirmationTitle ?? "Confirm Action",
                isPresented: Binding(
                    get: { advancedAction != nil },
                    set: { if !$0 { advancedAction = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let advancedAction {
                    Button(advancedAction.buttonTitle, role: .destructive) {
                        performAdvancedAction(advancedAction)
                    }
                }
                Button("Cancel", role: .cancel) {
                    advancedAction = nil
                }
            } message: {
                if let advancedAction {
                    Text(advancedAction.confirmationMessage)
                }
            }
        }
    }

    @ViewBuilder
    private var aiBetaStatusRows: some View {
        StatRow(title: "AI beta", value: store.aiBetaSignInStatusText)
            .font(.caption)
        ForEach(Array(store.aiBetaSignInDebugDetails.enumerated()), id: \.offset) { _, detail in
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var isGmailConnectedOrEnabled: Bool {
        if store.state.preferences.gmailSyncEnabled { return true }
        if case .connected = store.state.gmailConnectionState { return true }
        return false
    }

    private func handleAIBetaSignIn(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case let .success(authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                store.completeAIBetaSignInMissingToken(appleUserID: nil, emailWasReturned: false)
                return
            }
            guard let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                store.completeAIBetaSignInMissingToken(
                    appleUserID: credential.user,
                    emailWasReturned: credential.email != nil
                )
                return
            }
            Task {
                await store.completeAIBetaSignIn(
                    appleUserID: credential.user,
                    identityToken: token,
                    email: credential.email
                )
            }
        case let .failure(error):
            store.recordAIBetaSignInFailure(error)
        }
    }

    private func performAdvancedAction(_ action: AdvancedSettingsAction) {
        switch action {
        case .disconnectGmail:
            store.disconnectGmail()
        case .signOutProfile:
            Task { await store.signOutAccountProfile() }
        case .signOutAIBeta:
            store.signOutAIBeta()
        case .deleteProfileAndLocalData:
            Task { await store.deleteAccountProfileAndLocalData() }
        case .deleteLocalData:
            store.deleteLocalData()
        }
        advancedAction = nil
    }

    private var gmailStatus: String {
        switch store.state.gmailConnectionState {
        case .disconnected:
            return "Disconnected"
        case .connecting:
            return "Connecting"
        case .connected:
            return "Connected"
        case let .failed(error):
            switch error {
            case .missingRequiredScope:
                return "Setup needs attention"
            case .userDeniedPermission:
                return "Permission denied"
            case .expiredToken:
                return "Reconnect needed"
            case .revokedAccess:
                return "Access revoked"
            case .providerUnavailable:
                return "Provider unavailable"
            case .unknown:
                return "Needs setup"
            }
        }
    }

    private var gmailTone: BudgetPalTone {
        switch store.state.gmailConnectionState {
        case .connected:
            return .healthy
        case .connecting:
            return .info
        case .disconnected:
            return .neutral
        case .failed:
            return .warning
        }
    }

    private var profileSyncStatusLabel: String {
        switch store.state.accountProfile.syncStatus {
        case .notConfigured:
            return "Not set up"
        case .idle:
            return "Synced"
        case .signingIn:
            return "Signing in"
        case .syncing:
            return "Syncing"
        case .offlineQueued:
            return "Waiting to sync"
        case .failed:
            return "Needs attention"
        }
    }

    private var profileSyncTone: BudgetPalTone {
        switch store.state.accountProfile.syncStatus {
        case .idle:
            return .healthy
        case .signingIn, .syncing:
            return .info
        case .offlineQueued:
            return .warning
        case .failed:
            return .risk
        case .notConfigured:
            return .neutral
        }
    }

    private var cloudSyncStatusLabel: String {
        switch store.state.cloudSyncStatus.state {
        case .notConfigured:
            return "Not set up"
        case .migratingLocalOnlyData:
            return "Preparing backup"
        case .idle:
            return "Ready"
        case .syncing:
            return "Syncing"
        case .offlineQueued:
            return "Waiting to sync"
        case .needsUserRecovery:
            return "Needs review"
        case .restoreComplete:
            return "Restored"
        }
    }

    private var cloudSyncTone: BudgetPalTone {
        switch store.state.cloudSyncStatus.state {
        case .idle, .restoreComplete:
            return .healthy
        case .migratingLocalOnlyData, .syncing:
            return .info
        case .offlineQueued, .needsUserRecovery:
            return .warning
        case .notConfigured:
            return .neutral
        }
    }

    private var sessionExpiryLabel: String {
        if store.state.accountProfile.canUseCachedSession {
            return "Profile session"
        }
        guard let date = store.state.localAccount.sessionExpiresAt else {
            return "Locked"
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private var profileSyncLabel: String {
        guard let date = store.state.accountProfile.lastSyncAt else {
            return "Never"
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

private struct WatchedMerchantsView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @State private var showingAdd = false

    var body: some View {
        List {
            if store.state.merchantWatchlist.isEmpty {
                Text("No watched merchants.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.state.merchantWatchlist) { entry in
                    NavigationLink {
                        MerchantWatchlistFormView(entry: entry)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.displayName)
                            Text(entry.senderDomain)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete(perform: store.deleteMerchantWatchlistEntries)
            }
        }
        .navigationTitle("Watched Merchants")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add") {
                    showingAdd = true
                }
            }
        }
        .sheet(isPresented: $showingAdd) {
            MerchantWatchlistFormView(entry: nil)
                .environmentObject(store)
        }
    }
}

private struct MerchantWatchlistFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var entry: MerchantWatchlistEntry?

    @State private var senderDomain: String
    @State private var displayName: String
    @State private var defaultCategoryID: UUID
    @State private var allowExpenses: Bool
    @State private var allowBills: Bool
    @State private var isEnabled: Bool

    init(entry: MerchantWatchlistEntry?) {
        self.entry = entry
        _senderDomain = State(initialValue: entry?.senderDomain ?? "")
        _displayName = State(initialValue: entry?.displayName ?? "")
        _defaultCategoryID = State(initialValue: entry?.defaultCategoryID ?? UUID())
        _allowExpenses = State(initialValue: entry?.allowedRecordKinds.contains(.expense) ?? true)
        _allowBills = State(initialValue: entry?.allowedRecordKinds.contains(.bill) ?? true)
        _isEnabled = State(initialValue: entry?.isEnabled ?? true)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Merchant") {
                    TextField("steampowered.com", text: $senderDomain)
                        .autocorrectionDisabled()
                    TextField("Display name", text: $displayName)
                    Toggle("Enabled", isOn: $isEnabled)
                }

                Section("Defaults") {
                    Picker("Category", selection: $defaultCategoryID) {
                        ForEach(store.expenseCategories) { category in
                            Text(category.name).tag(category.id)
                        }
                    }
                    Toggle("Create expenses", isOn: $allowExpenses)
                    Toggle("Create bills", isOn: $allowBills)
                }
            }
            .navigationTitle(entry == nil ? "Add Merchant" : "Edit Merchant")
            .toolbar { formToolbar(save: save, cancel: { dismiss() }) }
            .onAppear {
                if entry == nil || !store.expenseCategories.contains(where: { $0.id == defaultCategoryID }) {
                    defaultCategoryID = store.expenseCategories.first?.id ?? defaultCategoryID
                }
            }
        }
    }

    private var allowedKinds: [ProposedRecordKind] {
        var kinds: [ProposedRecordKind] = []
        if allowExpenses { kinds.append(.expense) }
        if allowBills { kinds.append(.bill) }
        return kinds
    }

    private func save() {
        if let entry {
            store.updateMerchantWatchlistEntry(
                id: entry.id,
                senderDomain: senderDomain,
                displayName: displayName,
                defaultCategoryID: defaultCategoryID,
                allowedRecordKinds: allowedKinds,
                isEnabled: isEnabled
            )
        } else {
            store.addMerchantWatchlistEntry(
                senderDomain: senderDomain,
                displayName: displayName,
                defaultCategoryID: defaultCategoryID,
                allowedRecordKinds: allowedKinds,
                isEnabled: isEnabled
            )
        }
        if store.lastError == nil {
            dismiss()
        }
    }
}

private struct SupportView: View {
    var body: some View {
        List {
            Section("Help") {
                Text("Contact support from your App Store support URL or TestFlight feedback channel.")
                Text("Do not include balances, bill names, merchant names, raw email text, screenshots with account numbers, or OAuth tokens.")
            }
            Section("Data") {
                Text("Deleting your BudgetPal profile removes synced profile records and the account identity. Local deletion removes data only on this device.")
                Text("Disconnecting Gmail stops future scans and removes token state. Confirmed budget records stay until you delete them.")
                Text("Deleting local data removes trusted records, proposals, reminder preferences, and local settings on this device.")
            }
        }
        .navigationTitle("Support")
    }
}

private struct InsightDetailView: View {
    @EnvironmentObject private var store: BudgetPalStore
    var insight: BudgetInsight
    @State private var aiSummary: AIInsightSummary?
    @State private var isSummarizing = false

    var body: some View {
        List {
            Section("Summary") {
                Text(insight.summary)
                Text(insight.detail.explanation)
                    .foregroundStyle(.secondary)
            }
            if store.canUseAIAssist {
                Section("AI Explanation") {
                    if let aiSummary {
                        Text(aiSummary.text)
                        ForEach(aiSummary.caveats, id: \.self) { caveat in
                            Text(caveat)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button(isSummarizing ? "Explaining..." : "Explain") {
                        Task { await summarize() }
                    }
                    .disabled(isSummarizing)
                }
            }
            Section("Inputs") {
                ForEach(insight.detail.calculationInputs, id: \.self) { input in
                    Text(input)
                }
            }
            Section("Sources") {
                ForEach(insight.detail.sourceRecords) { source in
                    StatRow(title: source.kind.rawValue.capitalized, value: source.displayName)
                }
            }
            if insight.type == .notificationSuggestion {
                Section {
                    Button("Approve reminder suggestion") {
                        store.approveReminderSuggestion(insight)
                    }
                    Button("Dismiss suggestion") {
                        store.dismissReminderSuggestion(insight)
                    }
                }
            }
        }
        .navigationTitle(insight.title)
    }

    private func summarize() async {
        isSummarizing = true
        defer { isSummarizing = false }
        aiSummary = await store.summarizeInsightWithAI(insight)
    }
}

private struct SafeToSpendForecastDetailView: View {
    @EnvironmentObject private var store: BudgetPalStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealsMethodology = false

    private var forecast: SafeToSpendForecast {
        store.safeToSpendForecast
    }

    private var tone: BudgetPalTone {
        switch forecast.status {
        case .healthy:
            return .healthy
        case .tight:
            return .warning
        case .risk:
            return .risk
        }
    }

    var body: some View {
        List {
            Section {
                BudgetPalCard(style: .primary, tone: tone) {
                    VStack(alignment: .leading, spacing: BudgetPalSpacing.lg) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                                Text("Projected Safe to Spend")
                                    .font(.budgetPalSectionTitle)
                                Text(forecastPeriodText)
                                    .font(.budgetPalMetadata)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            BudgetPalStatusPill(statusLabel, tone: tone)
                        }

                        Text(store.money(forecast.projectedEndSafeToSpend))
                            .font(.budgetPalHeroMoney)
                            .foregroundStyle(forecast.status == .risk ? tone.color : .primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.56)

                        HStack(alignment: .top, spacing: BudgetPalSpacing.sm) {
                            Image(systemName: tone.iconName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(tone.color)
                                .padding(.top, 2)
                            Text(statusMessage)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }
            .listRowInsets(EdgeInsets(
                top: BudgetPalSpacing.sm,
                leading: BudgetPalSpacing.md,
                bottom: BudgetPalSpacing.sm,
                trailing: BudgetPalSpacing.md
            ))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            Section {
                BudgetPalCard(style: .secondary, tone: tone) {
                    VStack(alignment: .leading, spacing: BudgetPalSpacing.md) {
                        HStack {
                            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                                Text("Forecast Timeline")
                                    .font(.budgetPalSectionTitle)
                                Text("Lowest point: \(store.money(forecast.projectedMinimumSafeToSpend)) on \(store.shortDate(forecast.projectedMinimumDate))")
                                    .font(.budgetPalMetadata)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(tone.color)
                        }

                        SafeToSpendProjectionChart(
                            points: forecast.projectionPoints,
                            impacts: forecast.upcomingImpacts,
                            minimumDate: forecast.projectedMinimumDate,
                            tone: tone
                        )
                        .frame(height: 190)
                        .accessibilityLabel("Safe to Spend forecast timeline")
                        .accessibilityValue(statusMessage)

                        HStack(spacing: BudgetPalSpacing.sm) {
                            forecastLegend("Income", tone: .healthy, systemImage: "arrow.down.circle.fill")
                            forecastLegend("Bills", tone: .warning, systemImage: "calendar.badge.clock")
                            forecastLegend("Low point", tone: tone, systemImage: "smallcircle.filled.circle")
                        }
                    }
                }
            }
            .listRowInsets(EdgeInsets(
                top: BudgetPalSpacing.xs,
                leading: BudgetPalSpacing.md,
                bottom: BudgetPalSpacing.xs,
                trailing: BudgetPalSpacing.md
            ))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            Section {
                if forecast.upcomingImpacts.isEmpty {
                    BudgetPalEmptyState(
                        title: "No upcoming changes in this forecast",
                        message: "New income, bills, and expenses will appear here as your month changes.",
                        tone: .healthy,
                        systemImage: "checkmark.seal"
                    )
                } else {
                    ForEach(forecast.upcomingImpacts.prefix(8)) { impact in
                        forecastImpactRow(impact)
                    }
                }
            } header: {
                BudgetPalSectionHeader("Upcoming Impacts", subtitle: "What changes the projection from here.")
            }

            Section {
                BudgetPalMetricRow(
                    title: "Income this period",
                    value: store.money(forecast.incomeIncluded),
                    tone: .healthy,
                    systemImage: "arrow.down.circle.fill"
                )
                BudgetPalMetricRow(
                    title: "Expenses so far",
                    value: store.money(forecast.expensesIncluded),
                    tone: .info,
                    systemImage: "cart.fill"
                )
                BudgetPalMetricRow(
                    title: "Unpaid bills ahead",
                    value: store.money(forecast.unpaidBillsIncluded),
                    tone: forecast.unpaidBillsIncluded.amount > 0 ? .warning : .healthy,
                    systemImage: "calendar.badge.clock"
                )
            } header: {
                BudgetPalSectionHeader("Forecast Breakdown")
            }

            Section {
                StatRow(title: "Current budget cycle", value: store.state.budgetPeriod.name)
                StatRow(title: "Projected through", value: store.shortDate(forecast.horizonEndDate))
                StatRow(title: "Updated", value: store.shortDate(forecast.asOfDate))
            } header: {
                BudgetPalSectionHeader("Forecast Period")
            }

            Section {
                DisclosureGroup("How this forecast works", isExpanded: $revealsMethodology) {
                    Text("BudgetPal looks ahead using your latest income, bills, expenses, and paid bill updates. Safe to Spend adjusts as those upcoming changes move through the month.")
                        .font(.budgetPalMetadata)
                        .foregroundStyle(.secondary)
                }
            }

            FooterListSpacer()
        }
        .navigationTitle("Forecast")
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: forecast.projectedEndSafeToSpend.amount)
    }

    private var statusLabel: String {
        switch forecast.status {
        case .healthy:
            return "On track"
        case .tight:
            return "Watch"
        case .risk:
            return "Risk"
        }
    }

    private var forecastPeriodText: String {
        "\(store.shortDate(forecast.asOfDate)) to \(store.shortDate(forecast.horizonEndDate))"
    }

    private var statusMessage: String {
        switch forecast.status {
        case .healthy:
            return "You're projected to stay positive through this forecast."
        case .tight:
            return "Your spending may get tight near \(store.shortDate(forecast.projectedMinimumDate))."
        case .risk:
            return "Your forecast may drop below \(store.money(Money(amount: 0, currencyCode: forecast.projectedMinimumSafeToSpend.currencyCode))) on \(store.shortDate(forecast.projectedMinimumDate))."
        }
    }

    private func forecastLegend(_ title: String, tone: BudgetPalTone, systemImage: String) -> some View {
        Label {
            Text(title)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        } icon: {
            Image(systemName: systemImage)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(tone.color)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func forecastImpactRow(_ impact: SafeToSpendForecastImpact) -> some View {
        let rowTone = impact.amount.amount >= 0 ? BudgetPalTone.healthy : BudgetPalTone.warning
        return HStack(alignment: .center, spacing: BudgetPalSpacing.md) {
            Image(systemName: impactIcon(impact))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(rowTone.color)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                Text(impact.title)
                    .font(.body.weight(.medium))
                Text("\(impactKindLabel(impact)) · \(store.shortDate(impact.date))")
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: BudgetPalSpacing.sm)
            VStack(alignment: .trailing, spacing: 2) {
                Text(signedMoney(impact.amount))
                    .font(.budgetPalRowValue)
                    .foregroundStyle(rowTone.color)
                Text(store.money(impact.projectedSafeToSpendAfterImpact))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, BudgetPalSpacing.xs)
    }

    private func impactIcon(_ impact: SafeToSpendForecastImpact) -> String {
        switch impact.kind {
        case .income:
            return "arrow.down.circle.fill"
        case .bill:
            return "calendar.badge.clock"
        case .expense:
            return "cart.fill"
        }
    }

    private func impactKindLabel(_ impact: SafeToSpendForecastImpact) -> String {
        switch impact.kind {
        case .income:
            return "Income"
        case .bill:
            return "Bill"
        case .expense:
            return "Expense"
        }
    }

    private func signedMoney(_ money: Money) -> String {
        if money.amount < 0 {
            return "-\(store.money(Money(amount: -money.amount, currencyCode: money.currencyCode)))"
        }
        return "+\(store.money(money))"
    }
}

private struct SafeToSpendProjectionChart: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var points: [SafeToSpendForecastPoint]
    var impacts: [SafeToSpendForecastImpact]
    var minimumDate: Date
    var tone: BudgetPalTone
    @State private var drawProgress = 0.0

    var body: some View {
        GeometryReader { proxy in
            let resolvedPoints = points.isEmpty ? [SafeToSpendForecastPoint(date: Date(), projectedSafeToSpend: .zero)] : points
            let coordinates = chartCoordinates(for: resolvedPoints, size: proxy.size)

            ZStack {
                baselinePath(points: coordinates, size: proxy.size)
                    .stroke(.secondary.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [5, 6]))

                projectionPath(points: coordinates)
                    .trim(from: 0, to: drawProgress)
                    .stroke(
                        LinearGradient(
                            colors: [tone.color.opacity(0.65), tone.color],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
                    )

                ForEach(Array(markerCoordinates(for: resolvedPoints, coordinates: coordinates).enumerated()), id: \.offset) { _, marker in
                    Circle()
                        .fill(marker.color)
                        .frame(width: marker.isMinimum ? 11 : 8, height: marker.isMinimum ? 11 : 8)
                        .overlay {
                            Circle()
                                .stroke(.background.opacity(0.85), lineWidth: 2)
                        }
                        .position(marker.point)
                        .opacity(drawProgress)
                }
            }
            .padding(.vertical, BudgetPalSpacing.sm)
            .onAppear {
                drawProgress = reduceMotion ? 1 : 0
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 0.75)) {
                    drawProgress = 1
                }
            }
            .onChange(of: points.map(\.id).joined(separator: ",")) {
                drawProgress = reduceMotion ? 1 : 0
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 0.75)) {
                    drawProgress = 1
                }
            }
        }
    }

    private func chartCoordinates(for points: [SafeToSpendForecastPoint], size: CGSize) -> [CGPoint] {
        let amounts = points.map(\.projectedSafeToSpend.amount)
        let minAmount = amounts.min() ?? 0
        let maxAmount = amounts.max() ?? 0
        let range = max(maxAmount - minAmount, 1)
        let width = max(size.width - 12, 1)
        let height = max(size.height - 20, 1)

        return points.enumerated().map { index, point in
            let xRatio = points.count == 1 ? 0 : Double(index) / Double(points.count - 1)
            let yDecimal = (point.projectedSafeToSpend.amount - minAmount) / range
            let yRatio = NSDecimalNumber(decimal: yDecimal).doubleValue
            return CGPoint(
                x: 6 + (width * xRatio),
                y: 10 + (height * (1 - min(max(yRatio, 0), 1)))
            )
        }
    }

    private func projectionPath(points: [CGPoint]) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
        }
    }

    private func baselinePath(points: [CGPoint], size: CGSize) -> Path {
        Path { path in
            let y = points.last?.y ?? size.height / 2
            path.move(to: CGPoint(x: 6, y: y))
            path.addLine(to: CGPoint(x: max(size.width - 6, 6), y: y))
        }
    }

    private func markerCoordinates(
        for points: [SafeToSpendForecastPoint],
        coordinates: [CGPoint]
    ) -> [(point: CGPoint, color: Color, isMinimum: Bool)] {
        let calendar = Calendar.current
        let incomeDates = Set(impacts.filter { $0.kind == .income }.map { calendar.startOfDay(for: $0.date) })
        let billDates = Set(impacts.filter { $0.kind == .bill }.map { calendar.startOfDay(for: $0.date) })
        let minimumDay = calendar.startOfDay(for: minimumDate)

        return zip(points, coordinates).compactMap { point, coordinate in
            let day = calendar.startOfDay(for: point.date)
            if day == minimumDay {
                return (coordinate, tone.color, true)
            }
            if incomeDates.contains(day) {
                return (coordinate, BudgetPalTone.healthy.color, false)
            }
            if billDates.contains(day) {
                return (coordinate, BudgetPalTone.warning.color, false)
            }
            return nil
        }
    }
}

private struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: OnboardingStep = .welcome
    @State private var cadence = "Monthly"
    @State private var remindersEnabled = false
    @State private var acceptedPrivacy = false

    private enum OnboardingStep: Int, CaseIterable {
        case welcome
        case budget
        case privacy
        case reminders
        case gmail
        case insights

        var title: String {
            switch self {
            case .welcome: return "Welcome"
            case .budget: return "Budget"
            case .privacy: return "Privacy"
            case .reminders: return "Reminders"
            case .gmail: return "Gmail"
            case .insights: return "Insights"
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressView(value: Double(step.rawValue + 1), total: Double(OnboardingStep.allCases.count))
                    .padding(.horizontal, BudgetPalSpacing.lg)
                    .padding(.top, BudgetPalSpacing.md)

                stepContainer

                HStack(spacing: BudgetPalSpacing.md) {
                    Button("Back") {
                        moveBack()
                    }
                    .disabled(step == .welcome)

                    Spacer()

                    Text("\(step.rawValue + 1) of \(OnboardingStep.allCases.count)")
                        .font(.budgetPalMetadata)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button(step == .insights ? "Start" : "Next") {
                        if step == .insights {
                            finish()
                        } else {
                            moveNext()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canContinue)
                }
                .padding(.horizontal, BudgetPalSpacing.lg)
                .padding(.vertical, BudgetPalSpacing.md)
            }
            .navigationTitle("Set Up BudgetPal")
        }
    }

    @ViewBuilder
    private var stepContainer: some View {
        #if os(iOS)
        TabView(selection: $step) {
            ForEach(OnboardingStep.allCases, id: \.rawValue) { step in
                stepView(step)
                    .tag(step)
                    .padding(BudgetPalSpacing.lg)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        #else
        stepView(step)
            .padding(BudgetPalSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }

    private var canContinue: Bool {
        guard step == .privacy || step == .insights else { return true }
        return acceptedPrivacy
    }

    @ViewBuilder
    private func stepView(_ step: OnboardingStep) -> some View {
        switch step {
        case .welcome:
            BudgetPalOnboardingStepCard(
                title: "A calmer way to read your money",
                subtitle: "BudgetPal helps you see what is safe to spend after income, bills, and expenses are accounted for.",
                tone: .info,
                systemImage: "gauge.with.dots.needle.33percent"
            ) {
                BudgetPalSettingsRow(title: "Private by default", subtitle: "Your budget starts local-first.", tone: .healthy, systemImage: "lock.shield.fill")
                BudgetPalSettingsRow(title: "Built around Safe to Spend", subtitle: "The dashboard stays focused on what matters next.", tone: .info, systemImage: "checkmark.seal.fill")
            }
        case .budget:
            BudgetPalOnboardingStepCard(
                title: "Choose your budgeting rhythm",
                subtitle: "This sets the period BudgetPal uses for summaries and Safe to Spend.",
                tone: .info,
                systemImage: "calendar"
            ) {
                Picker("Cadence", selection: $cadence) {
                    Text("Monthly").tag("Monthly")
                    Text("Every 14 days").tag("Every 14 days")
                }
                .pickerStyle(.segmented)
                BudgetPalSettingsRow(title: "Home Currency", value: store.homeCurrencyCode, tone: .info, systemImage: "globe")
            }
        case .privacy:
            BudgetPalOnboardingStepCard(
                title: "Your records stay yours",
                subtitle: "Email and AI can help later, but proposals require review before they affect Safe to Spend.",
                tone: .healthy,
                systemImage: "hand.raised.fill"
            ) {
                Toggle("I understand BudgetPal is local-first and proposals need review", isOn: $acceptedPrivacy)
                Text("This keeps automated suggestions separate from trusted budget records until you approve them.")
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
            }
        case .reminders:
            BudgetPalOnboardingStepCard(
                title: "Gentle bill reminders",
                subtitle: "BudgetPal can ask iOS to remind you before bills are due.",
                tone: .warning,
                systemImage: "bell.badge.fill"
            ) {
                Toggle("Ask for bill reminders", isOn: $remindersEnabled)
                Text("You can change reminder preferences later from your bill records.")
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
            }
        case .gmail:
            BudgetPalOnboardingStepCard(
                title: "Gmail is optional",
                subtitle: "When you are ready, BudgetPal can scan selected Gmail messages and send proposals to your Review Inbox.",
                tone: .info,
                systemImage: "envelope.badge"
            ) {
                BudgetPalSettingsRow(title: "Nothing connects now", subtitle: "This intro does not enable Gmail or request access.", tone: .neutral, systemImage: "checkmark.circle.fill")
                BudgetPalSettingsRow(title: "You stay in control", subtitle: "Detected records must be reviewed before they count.", tone: .healthy, systemImage: "person.crop.circle.badge.checkmark")
            }
        case .insights:
            BudgetPalOnboardingStepCard(
                title: "Forecasts, not noise",
                subtitle: "BudgetPal will surface calm insights when trusted records reveal something useful.",
                tone: .healthy,
                systemImage: "sparkles"
            ) {
                BudgetPalSettingsRow(title: "Safe to Spend forecast", subtitle: "Built from trusted records, not AI guesses.", tone: .info, systemImage: "chart.line.uptrend.xyaxis")
                BudgetPalSettingsRow(title: "Ready when you are", subtitle: "Start with manual records and add automation later.", tone: .healthy, systemImage: "checkmark.seal.fill")
            }
        }
    }

    private func moveNext() {
        guard let next = OnboardingStep(rawValue: step.rawValue + 1) else { return }
        updateStep(next)
    }

    private func moveBack() {
        guard let previous = OnboardingStep(rawValue: step.rawValue - 1) else { return }
        updateStep(previous)
    }

    private func updateStep(_ next: OnboardingStep) {
        if reduceMotion {
            step = next
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                step = next
            }
        }
    }

    private func finish() {
        store.completeOnboarding(
            cadence: cadence == "Monthly" ? .monthly : .payCycle(days: 14),
            currencyCode: store.homeCurrencyCode,
            remindersEnabled: remindersEnabled,
            acceptedPrivacy: acceptedPrivacy
        )
        dismiss()
    }
}

private struct StatRow: View {
    var title: String
    var value: String

    var body: some View {
        HStack(spacing: BudgetPalSpacing.md) {
            Text(title)
                .font(.budgetPalBody)
            Spacer()
            Text(value)
                .font(.budgetPalRowValue)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, BudgetPalSpacing.xs)
    }
}

private struct RecordRow: View {
    var title: String
    var subtitle: String
    var amount: String

    var body: some View {
        HStack(spacing: BudgetPalSpacing.md) {
            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                Text(title)
                    .font(.body.weight(.medium))
                Text(subtitle)
                    .font(.budgetPalMetadata)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(amount)
                .font(.budgetPalRowValue)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, BudgetPalSpacing.xs)
    }
}

private struct CurrencyPicker: View {
    @Binding var selection: String

    var body: some View {
        Picker("Currency", selection: $selection) {
            ForEach(SupportedCurrency.allCases) { currency in
                Text(currency.rawValue).tag(currency.rawValue)
            }
        }
    }
}

private struct PremiumFormScaffold<Content: View>: View {
    var title: String
    var subtitle: String
    var iconName: String
    var accentColor: Color
    var saveTitle: String
    var saveEnabled: Bool
    var save: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BudgetPalSpacing.lg) {
                VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
                    Image(systemName: iconName)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(accentColor)
                        .frame(width: 44, height: 44)
                        .background(accentColor.opacity(0.14), in: Circle())
                    Text(title)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.budgetPalBody)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, BudgetPalSpacing.lg)

                content
            }
            .padding(.horizontal, BudgetPalSpacing.lg)
            .padding(.bottom, 96)
        }
        .background(formBackground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BudgetPalBottomCTA(title: saveTitle, systemImage: "checkmark", isEnabled: saveEnabled, action: save)
                .padding(.horizontal, BudgetPalSpacing.lg)
                .padding(.top, BudgetPalSpacing.md)
                .padding(.bottom, BudgetPalSpacing.sm)
                .background(.regularMaterial)
        }
    }

    private var formBackground: Color {
        #if os(iOS)
        Color(.systemGroupedBackground)
        #else
        Color.secondary.opacity(0.08)
        #endif
    }
}

private struct PremiumFormSection<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
            if let title {
                Text(title)
                    .font(.budgetPalMetadata.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }
            VStack(spacing: BudgetPalSpacing.sm) {
                content
            }
        }
    }
}

private struct PremiumTextField: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var title: String
    var placeholder: String
    var systemImage: String
    var accentColor: Color
    @Binding var text: String
    var decimalKeyboard = false
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: BudgetPalSpacing.md) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accentColor)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                Text(title)
                    .font(.budgetPalMetadata.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField(placeholder, text: $text)
                    .font(.body.weight(.medium))
                    .focused($isFocused)
                    #if os(iOS)
                    .keyboardType(decimalKeyboard ? .decimalPad : .default)
                    #endif
            }
        }
        .padding(BudgetPalSpacing.md)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isFocused ? accentColor.opacity(0.65) : .secondary.opacity(0.14), lineWidth: isFocused ? 1.4 : 1)
        }
        .shadow(color: isFocused ? accentColor.opacity(0.16) : .clear, radius: 12, y: 6)
        .offset(y: isFocused && !reduceMotion ? -1 : 0)
        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.86), value: isFocused)
    }
}

private struct HeroAmountField: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var currencyCode: String
    var accentColor: Color
    @Binding var amount: String
    @Binding var currencySelection: String
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: BudgetPalSpacing.md) {
            TextField("0.00", text: $amount)
                .font(.budgetPalHeroMoney)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.52)
                .focused($isFocused)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .overlay(alignment: .leading) {
                    Text(currencySymbol)
                        .font(.title.weight(.bold))
                        .foregroundStyle(accentColor)
                        .offset(x: -8)
                }
                .padding(.horizontal, BudgetPalSpacing.lg)

            Menu {
                ForEach(SupportedCurrency.allCases) { currency in
                    Button("\(currency.rawValue) - \(currency.displayName)") {
                        currencySelection = currency.rawValue
                    }
                }
            } label: {
                Label(currencyCode, systemImage: "pesosign.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, BudgetPalSpacing.md)
                    .padding(.vertical, BudgetPalSpacing.sm)
                    .background(accentColor.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, BudgetPalSpacing.xl)
        .padding(.horizontal, BudgetPalSpacing.md)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(isFocused ? accentColor.opacity(0.58) : .secondary.opacity(0.12), lineWidth: isFocused ? 1.4 : 1)
        }
        .shadow(color: isFocused ? accentColor.opacity(0.18) : .black.opacity(0.05), radius: isFocused ? 18 : 10, y: isFocused ? 10 : 4)
        .scaleEffect(isFocused && !reduceMotion ? 1.01 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.86), value: isFocused)
    }

    private var currencySymbol: String {
        switch currencyCode.uppercased() {
        case "PHP":
            return "₱"
        case "USD":
            return "$"
        default:
            return currencyCode.uppercased()
        }
    }
}

private struct ChoiceChip<Value: Hashable>: View {
    var title: String
    var systemImage: String?
    var value: Value
    @Binding var selection: Value
    var color: Color

    var body: some View {
        Button {
            selection = value
        } label: {
            Label {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            } icon: {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption2.weight(.bold))
                }
            }
            .foregroundStyle(isSelected ? color : .secondary)
            .padding(.horizontal, BudgetPalSpacing.md)
            .padding(.vertical, BudgetPalSpacing.sm)
            .background((isSelected ? color.opacity(0.14) : Color.secondary.opacity(0.10)), in: Capsule())
        }
        .buttonStyle(BudgetPalPressButtonStyle())
    }

    private var isSelected: Bool {
        selection == value
    }
}

private struct InsightStrip: View {
    var message: String
    var systemImage: String
    var color: Color

    var body: some View {
        HStack(alignment: .top, spacing: BudgetPalSpacing.sm) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 22)
            Text(message)
                .font(.budgetPalMetadata.weight(.medium))
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
        }
        .padding(BudgetPalSpacing.md)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct IncomeFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var income: Income?
    private enum IncomeType: String, CaseIterable, Hashable {
        case salary = "Salary"
        case freelance = "Freelance"
        case bonus = "Bonus"
        case allowance = "Allowance"
        case other = "Other"

        var amountType: IncomeAmountType {
            self == .freelance ? .variableEstimate : .fixed
        }

        static func from(_ amountType: IncomeAmountType) -> IncomeType {
            amountType == .variableEstimate ? .freelance : .salary
        }
    }

    @State private var name: String
    @State private var amount: String
    @State private var incomeType: IncomeType
    @State private var currencyCode: String
    @State private var date: Date
    @State private var repeatsMonthly: Bool
    @State private var draftText = ""
    @State private var isDrafting = false

    init(income: Income? = nil) {
        self.income = income
        _name = State(initialValue: income?.name ?? "")
        _amount = State(initialValue: income.map { "\($0.amount.amount)" } ?? "")
        _incomeType = State(initialValue: IncomeType.from(income?.amountType ?? .fixed))
        _currencyCode = State(initialValue: income?.amount.currencyCode ?? SupportedCurrency.defaultHomeCurrency.rawValue)
        _date = State(initialValue: income?.receivedDate ?? Date())
        _repeatsMonthly = State(initialValue: income?.recurrence != nil)
    }

    var body: some View {
        PremiumFormScaffold(
            title: income == nil ? "Record incoming money" : "Edit income",
            subtitle: "Track your cash inflow so Safe to Spend feels grounded.",
            iconName: "arrow.down.circle.fill",
            accentColor: BudgetPalTone.healthy.color,
            saveTitle: income == nil ? "Save Income" : "Update Income",
            saveEnabled: canSave,
            save: save
        ) {
            HeroAmountField(currencyCode: currencyCode, accentColor: BudgetPalTone.healthy.color, amount: $amount, currencySelection: $currencyCode)

            PremiumFormSection {
                PremiumTextField(title: "Description", placeholder: "Salary, client payment, bonus", systemImage: "text.alignleft", accentColor: BudgetPalTone.healthy.color, text: $name)

                VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
                    Label("Income Type", systemImage: "sparkles")
                        .font(.budgetPalMetadata.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: BudgetPalSpacing.sm) {
                            ForEach(IncomeType.allCases, id: \.self) { type in
                                ChoiceChip(title: type.rawValue, systemImage: type == .freelance ? "briefcase.fill" : "arrow.down.circle.fill", value: type, selection: $incomeType, color: BudgetPalTone.healthy.color)
                            }
                        }
                    }
                }
                .padding(BudgetPalSpacing.md)
                .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                DatePicker(selection: $date, displayedComponents: .date) {
                    Label("Received Date", systemImage: "calendar")
                        .foregroundStyle(.secondary)
                }
                .padding(BudgetPalSpacing.md)
                .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            PremiumFormSection("Schedule") {
                Toggle(isOn: $repeatsMonthly) {
                    Label("Repeats monthly", systemImage: "repeat")
                }
                .padding(BudgetPalSpacing.md)
                .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                InsightStrip(
                    message: repeatsMonthly ? "This will improve your Safe to Spend forecast each month." : "One-time income will stay tied to this budget period.",
                    systemImage: repeatsMonthly ? "chart.line.uptrend.xyaxis" : "calendar",
                    color: BudgetPalTone.healthy.color
                )
            }

            if store.canUseAIAssist && income == nil {
                PremiumFormSection("AI Assist") {
                    PremiumTextField(title: "Draft from text", placeholder: "e.g. salary 50000 every month", systemImage: "sparkles", accentColor: BudgetPalBrand.teal, text: $draftText)
                    Button(isDrafting ? "Drafting..." : "Draft from text") {
                        Task { await applyDraft() }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BudgetPalBrand.teal)
                    .disabled(isDrafting || draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .onAppear {
            if income == nil {
                currencyCode = store.homeCurrencyCode
            }
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        Decimal(string: amount).map { $0 > 0 } == true
    }

    private var amountType: IncomeAmountType {
        incomeType.amountType
    }

    private func save() {
        if let income {
            store.updateIncome(
                id: income.id,
                name: name,
                amountText: amount,
                amountType: amountType,
                date: date,
                repeatsMonthly: repeatsMonthly,
                currencyCode: currencyCode
            )
        } else {
            store.addIncome(
                name: name,
                amountText: amount,
                amountType: amountType,
                date: date,
                repeatsMonthly: repeatsMonthly,
                currencyCode: currencyCode
            )
        }
        dismiss()
    }

    private func applyDraft() async {
        isDrafting = true
        defer { isDrafting = false }
        guard let draft = await store.draftRecordFromText(draftText, preferredKind: .income) else { return }
        if draft.kind == .income {
            name = draft.name ?? name
            amount = draft.amount.map { "\($0.amount)" } ?? amount
            currencyCode = draft.amount?.currencyCode ?? currencyCode
            date = draft.date ?? date
            repeatsMonthly = draft.repeatsMonthly
        }
    }
}

private struct IncomeActualAmountView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var occurrence: IncomeOccurrence
    @State private var amount: String
    @State private var currencyCode: String

    init(occurrence: IncomeOccurrence) {
        self.occurrence = occurrence
        _amount = State(initialValue: occurrence.isActualAmount ? "\(occurrence.amount.amount)" : "")
        _currencyCode = State(initialValue: occurrence.amount.currencyCode)
    }

    var body: some View {
        NavigationStack {
            Form {
                Text(occurrence.name)
                Text(store.shortDate(occurrence.receivedDate))
                    .foregroundStyle(.secondary)
                TextField("Actual Amount", text: $amount)
                CurrencyPicker(selection: $currencyCode)
            }
            .navigationTitle("Actual Income")
            .toolbar { formToolbar(save: save, cancel: { dismiss() }) }
        }
    }

    private func save() {
        store.setIncomeActualAmount(
            incomeID: occurrence.incomeID,
            occurrenceDate: occurrence.receivedDate,
            amountText: amount,
            currencyCode: currencyCode
        )
        dismiss()
    }
}

private struct BillFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var bill: Bill?
    @State private var name: String
    @State private var amount: String
    @State private var currencyCode: String
    @State private var amountType: BillAmountType
    @State private var spendingTreatment: BillSpendingTreatment
    @State private var dueDate: Date
    @State private var isPaid: Bool
    @State private var repeatsMonthly: Bool
    @State private var categoryID: UUID
    @State private var reminderEnabled: Bool
    @State private var draftText = ""
    @State private var isDrafting = false

    init(bill: Bill? = nil) {
        self.bill = bill
        _name = State(initialValue: bill?.name ?? "")
        _amount = State(initialValue: bill.map { "\($0.amount.amount)" } ?? "")
        _currencyCode = State(initialValue: bill?.amount.currencyCode ?? SupportedCurrency.defaultHomeCurrency.rawValue)
        _amountType = State(initialValue: bill?.amountType ?? .fixed)
        _spendingTreatment = State(initialValue: bill?.spendingTreatment ?? .countsAsBill)
        _dueDate = State(initialValue: bill?.dueDate ?? Date())
        _isPaid = State(initialValue: {
            if case .paid = bill?.paymentState { return true }
            return false
        }())
        _repeatsMonthly = State(initialValue: bill?.recurrence != nil)
        _categoryID = State(initialValue: bill?.categoryID ?? UUID())
        _reminderEnabled = State(initialValue: false)
    }

    var body: some View {
        PremiumFormScaffold(
            title: bill == nil ? "Record a bill" : "Edit bill",
            subtitle: "Plan what is due so future spending feels calmer.",
            iconName: "receipt.fill",
            accentColor: BudgetPalTone.warning.color,
            saveTitle: bill == nil ? "Save Bill" : "Update Bill",
            saveEnabled: canSave,
            save: save
        ) {
            HeroAmountField(currencyCode: currencyCode, accentColor: BudgetPalTone.warning.color, amount: $amount, currencySelection: $currencyCode)

            PremiumFormSection {
                PremiumTextField(title: "Description", placeholder: "Rent, internet, card statement", systemImage: "text.alignleft", accentColor: BudgetPalTone.warning.color, text: $name)
                billCategoryChips
                amountTypeChips
                if amountType == .variableEstimate {
                    spendingTreatmentChips
                }
            }

            PremiumFormSection("Scheduling") {
                DatePicker(selection: $dueDate, displayedComponents: .date) {
                    Label("Due Date", systemImage: "calendar")
                        .foregroundStyle(.secondary)
                }
                .padding(BudgetPalSpacing.md)
                .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Toggle(isOn: $repeatsMonthly) {
                    Label("Repeats monthly", systemImage: "repeat")
                }
                .padding(BudgetPalSpacing.md)
                .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Toggle(isOn: $reminderEnabled) {
                    Label("Reminder", systemImage: "bell.badge")
                }
                .padding(BudgetPalSpacing.md)
                .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                InsightStrip(message: dueTimingMessage, systemImage: dueTimingIcon, color: BudgetPalTone.warning.color)
            }

            PremiumFormSection("Status") {
                Toggle(isOn: $isPaid) {
                    Label("Already paid", systemImage: "checkmark.circle.fill")
                }
                .padding(BudgetPalSpacing.md)
                .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            if store.canUseAIAssist && bill == nil {
                PremiumFormSection("AI Assist") {
                    PremiumTextField(title: "Draft from text", placeholder: "e.g. BPI card varies due every 20th", systemImage: "sparkles", accentColor: BudgetPalBrand.teal, text: $draftText)
                    Button(isDrafting ? "Drafting..." : "Draft from text") {
                        Task { await applyDraft() }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BudgetPalBrand.teal)
                    .disabled(isDrafting || draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .onAppear {
            if let bill {
                categoryID = bill.categoryID ?? store.billCategories.first?.id ?? UUID()
                reminderEnabled = store.reminderEnabled(for: bill.id)
            } else {
                categoryID = store.billCategories.first?.id ?? UUID()
                currencyCode = store.homeCurrencyCode
            }
        }
    }

    private var billCategoryChips: some View {
        VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
            Label("Category", systemImage: "tag.fill")
                .font(.budgetPalMetadata.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BudgetPalSpacing.sm) {
                    ForEach(store.billCategories) { category in
                        ChoiceChip(
                            title: category.name,
                            systemImage: category.iconSystemName ?? "tag.fill",
                            value: category.id,
                            selection: $categoryID,
                            color: (category.colorToken ?? .orange).budgetPalColor
                        )
                    }
                }
            }
        }
        .padding(BudgetPalSpacing.md)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var amountTypeChips: some View {
        HStack(spacing: BudgetPalSpacing.sm) {
            ChoiceChip(title: "Fixed", systemImage: "lock.fill", value: BillAmountType.fixed, selection: $amountType, color: BudgetPalTone.warning.color)
            ChoiceChip(title: "Monthly Variable", systemImage: "waveform.path.ecg", value: BillAmountType.variableEstimate, selection: $amountType, color: BudgetPalTone.warning.color)
        }
        .padding(BudgetPalSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var spendingTreatmentChips: some View {
        VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
            Label("Spending", systemImage: "creditcard.fill")
                .font(.budgetPalMetadata.weight(.semibold))
                .foregroundStyle(.secondary)
            ChoiceChip(title: "Use statement as bill", systemImage: "receipt.fill", value: BillSpendingTreatment.countsAsBill, selection: $spendingTreatment, color: BudgetPalTone.warning.color)
            ChoiceChip(title: "Purchases tracked separately", systemImage: "cart.fill", value: BillSpendingTreatment.expensesTrackedSeparately, selection: $spendingTreatment, color: BudgetPalTone.info.color)
        }
        .padding(BudgetPalSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        Decimal(string: amount).map { $0 > 0 } == true &&
        store.billCategories.contains { $0.id == categoryID }
    }

    private var dueTimingMessage: String {
        let calendar = Calendar.current
        let startToday = calendar.startOfDay(for: Date())
        let startDue = calendar.startOfDay(for: dueDate)
        let days = calendar.dateComponents([.day], from: startToday, to: startDue).day ?? 0
        let timing: String
        if days == 0 {
            timing = "Due today"
        } else if days > 0 {
            timing = "Due in \(days) day\(days == 1 ? "" : "s")"
        } else {
            timing = "Overdue by \(abs(days)) day\(abs(days) == 1 ? "" : "s")"
        }
        let reminder = reminderEnabled ? " BudgetPal will nudge you before it lands." : ""
        return timing + "." + reminder
    }

    private var dueTimingIcon: String {
        dueDate < Calendar.current.startOfDay(for: Date()) ? "exclamationmark.triangle.fill" : "calendar.badge.clock"
    }

    private func save() {
        let treatment = amountType == .fixed ? .countsAsBill : spendingTreatment
        if let bill {
            store.updateBill(
                id: bill.id,
                name: name,
                amountText: amount,
                amountType: amountType,
                spendingTreatment: treatment,
                dueDate: dueDate,
                isPaid: isPaid,
                repeatsMonthly: repeatsMonthly,
                categoryID: categoryID,
                reminderEnabled: reminderEnabled,
                currencyCode: currencyCode
            )
        } else {
            store.addBill(
                name: name,
                amountText: amount,
                amountType: amountType,
                spendingTreatment: treatment,
                dueDate: dueDate,
                isPaid: isPaid,
                repeatsMonthly: repeatsMonthly,
                categoryID: categoryID,
                reminderEnabled: reminderEnabled,
                currencyCode: currencyCode
            )
        }
        dismiss()
    }

    private func applyDraft() async {
        isDrafting = true
        defer { isDrafting = false }
        guard let draft = await store.draftRecordFromText(draftText, preferredKind: .bill) else { return }
        if draft.kind == .bill {
            name = draft.name ?? name
            amount = draft.amount.map { "\($0.amount)" } ?? amount
            currencyCode = draft.amount?.currencyCode ?? currencyCode
            dueDate = draft.date ?? dueDate
            repeatsMonthly = draft.repeatsMonthly
            amountType = draft.billAmountType ?? amountType
            spendingTreatment = draft.billSpendingTreatment ?? spendingTreatment
            if let categoryName = draft.categoryName,
               let category = store.billCategories.first(where: { $0.name.caseInsensitiveCompare(categoryName) == .orderedSame }) {
                categoryID = category.id
            }
        }
    }
}

private struct ExpenseFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    var expense: Expense?
    @State private var name: String
    @State private var amount: String
    @State private var currencyCode: String
    @State private var date: Date
    @State private var categoryID: UUID
    @State private var draftText = ""
    @State private var isDrafting = false
    @State private var isSuggestingCategory = false
    private var categories: [BudgetCategory]

    init(expense: Expense? = nil, categories: [BudgetCategory]) {
        self.expense = expense
        self.categories = categories
        _name = State(initialValue: expense?.name ?? "")
        _amount = State(initialValue: expense.map { "\($0.amount.amount)" } ?? "")
        _currencyCode = State(initialValue: expense?.amount.currencyCode ?? SupportedCurrency.defaultHomeCurrency.rawValue)
        _date = State(initialValue: expense?.spentAt ?? Date())
        _categoryID = State(initialValue: expense?.categoryID ?? categories.first?.id ?? UUID())
    }

    var body: some View {
        PremiumFormScaffold(
            title: expense == nil ? "Record an expense" : "Edit expense",
            subtitle: "Track where your money went without making it feel heavy.",
            iconName: "cart.fill",
            accentColor: BudgetPalTone.info.color,
            saveTitle: expense == nil ? "Save Expense" : "Update Expense",
            saveEnabled: canSave,
            save: save
        ) {
            HeroAmountField(currencyCode: currencyCode, accentColor: BudgetPalTone.info.color, amount: $amount, currencySelection: $currencyCode)

            PremiumFormSection {
                PremiumTextField(title: "Description", placeholder: "Groceries, coffee, ride home", systemImage: "text.alignleft", accentColor: BudgetPalTone.info.color, text: $name)
                expenseCategoryChips
                DatePicker(selection: $date, displayedComponents: .date) {
                    Label("Date", systemImage: "calendar")
                        .foregroundStyle(.secondary)
                }
                .padding(BudgetPalSpacing.md)
                .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                InsightStrip(message: categorySpendingInsight, systemImage: "chart.pie.fill", color: selectedCategoryColor)
            }

            if store.canUseAIAssist && expense == nil {
                PremiumFormSection("AI Assist") {
                    PremiumTextField(title: "Draft from text", placeholder: "e.g. groceries 850 today", systemImage: "sparkles", accentColor: BudgetPalBrand.teal, text: $draftText)
                    HStack(spacing: BudgetPalSpacing.sm) {
                        Button(isDrafting ? "Drafting..." : "Draft from text") {
                            Task { await applyDraft() }
                        }
                        .disabled(isDrafting || draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button(isSuggestingCategory ? "Suggesting..." : "Suggest category") {
                            Task { await suggestCategory() }
                        }
                        .disabled(isSuggestingCategory || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BudgetPalBrand.teal)
                }
            }
        }
        .onAppear {
            if expense == nil {
                currencyCode = store.homeCurrencyCode
            }
        }
    }

    private var expenseCategoryChips: some View {
        VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
            Label("Category", systemImage: "tag.fill")
                .font(.budgetPalMetadata.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BudgetPalSpacing.sm) {
                    ForEach(categories) { category in
                        ChoiceChip(
                            title: category.name,
                            systemImage: category.iconSystemName ?? "tag.fill",
                            value: category.id,
                            selection: $categoryID,
                            color: (category.colorToken ?? .blue).budgetPalColor
                        )
                    }
                }
            }
        }
        .padding(BudgetPalSpacing.md)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var selectedCategory: BudgetCategory? {
        categories.first { $0.id == categoryID }
    }

    private var selectedCategoryColor: Color {
        (selectedCategory?.colorToken ?? .blue).budgetPalColor
    }

    private var categorySpendingInsight: String {
        guard let selectedCategory else {
            return "Pick a category so this expense is easy to scan later."
        }
        let homeCurrency = currencyCode.uppercased()
        let total = store.state.expenses
            .filter { $0.categoryID == selectedCategory.id && store.state.budgetPeriod.contains($0.spentAt) && $0.amount.currencyCode.uppercased() == homeCurrency }
            .reduce(Decimal(0)) { $0 + $1.amount.amount }
        if total > 0 {
            return "You've spent \(store.money(Money(amount: total, currencyCode: homeCurrency))) on \(selectedCategory.name) this period."
        }
        return "This will start your \(selectedCategory.name) pattern for the period."
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        Decimal(string: amount).map { $0 > 0 } == true &&
        categories.contains { $0.id == categoryID }
    }

    private func save() {
        if let expense {
            store.updateExpense(id: expense.id, name: name, amountText: amount, date: date, categoryID: categoryID, currencyCode: currencyCode)
        } else {
            store.addExpense(name: name, amountText: amount, date: date, categoryID: categoryID, currencyCode: currencyCode)
        }
        dismiss()
    }

    private func applyDraft() async {
        isDrafting = true
        defer { isDrafting = false }
        guard let draft = await store.draftRecordFromText(draftText, preferredKind: .expense) else { return }
        if draft.kind == .expense {
            name = draft.name ?? name
            amount = draft.amount.map { "\($0.amount)" } ?? amount
            currencyCode = draft.amount?.currencyCode ?? currencyCode
            date = draft.date ?? date
            if let categoryName = draft.categoryName,
               let category = categories.first(where: { $0.name.caseInsensitiveCompare(categoryName) == .orderedSame }) {
                categoryID = category.id
            }
        }
    }

    private func suggestCategory() async {
        isSuggestingCategory = true
        defer { isSuggestingCategory = false }
        if let suggestedID = await store.suggestExpenseCategory(name: name, amountText: amount, currencyCode: currencyCode) {
            categoryID = suggestedID
        }
    }
}

private struct CategoryFormView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: BudgetPalStore
    @State private var name = ""
    @State private var kind: CategoryKind = .expense
    @State private var iconSystemName = "tag.fill"
    @State private var colorToken: CategoryColorToken = .blue

    private let icons = [
        "cart.fill", "bag.fill", "car.fill", "house.fill",
        "bolt.fill", "fork.knife", "creditcard.fill", "heart.fill",
        "gift.fill", "arrow.down.circle.fill", "tag.fill", "sparkles"
    ]

    var body: some View {
        PremiumFormScaffold(
            title: "Create a category",
            subtitle: "Give your money a label that feels easy to recognize.",
            iconName: iconSystemName,
            accentColor: colorToken.budgetPalColor,
            saveTitle: "Save Category",
            saveEnabled: canSave,
            save: save
        ) {
            BudgetPalCard(style: .secondary, tone: .info) {
                HStack(spacing: BudgetPalSpacing.md) {
                    ZStack {
                        Circle()
                            .fill(colorToken.budgetPalColor.opacity(0.16))
                        Image(systemName: iconSystemName)
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(colorToken.budgetPalColor)
                    }
                    .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: BudgetPalSpacing.xs) {
                        Text(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "New Category" : name)
                            .font(.title3.weight(.bold))
                        Text("\(kind.rawValue.capitalized) Category")
                            .font(.budgetPalMetadata)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }

            PremiumFormSection {
                PremiumTextField(title: "Name", placeholder: "Groceries, subscriptions, rent", systemImage: "text.alignleft", accentColor: colorToken.budgetPalColor, text: $name)

                VStack(alignment: .leading, spacing: BudgetPalSpacing.sm) {
                    Label("Kind", systemImage: "square.grid.2x2.fill")
                        .font(.budgetPalMetadata.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(spacing: BudgetPalSpacing.sm) {
                        ChoiceChip(title: "Expense", systemImage: "cart.fill", value: CategoryKind.expense, selection: $kind, color: CategoryColorToken.blue.budgetPalColor)
                        ChoiceChip(title: "Bill", systemImage: "receipt.fill", value: CategoryKind.bill, selection: $kind, color: CategoryColorToken.orange.budgetPalColor)
                        ChoiceChip(title: "Income", systemImage: "arrow.down.circle.fill", value: CategoryKind.income, selection: $kind, color: CategoryColorToken.green.budgetPalColor)
                    }
                }
                .padding(BudgetPalSpacing.md)
                .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            PremiumFormSection("Icon") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: BudgetPalSpacing.sm), count: 4), spacing: BudgetPalSpacing.sm) {
                    ForEach(icons, id: \.self) { icon in
                        Button {
                            iconSystemName = icon
                        } label: {
                            Image(systemName: icon)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(iconSystemName == icon ? colorToken.budgetPalColor : .secondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background((iconSystemName == icon ? colorToken.budgetPalColor.opacity(0.14) : Color.secondary.opacity(0.08)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(BudgetPalPressButtonStyle())
                    }
                }
            }

            PremiumFormSection("Color") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: BudgetPalSpacing.sm), count: 4), spacing: BudgetPalSpacing.sm) {
                    ForEach(CategoryColorToken.allCases, id: \.self) { token in
                        Button {
                            colorToken = token
                        } label: {
                            HStack(spacing: BudgetPalSpacing.xs) {
                                Circle()
                                    .fill(token.budgetPalColor)
                                    .frame(width: 14, height: 14)
                                Text(token.label)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(colorToken == token ? token.budgetPalColor : .secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background((colorToken == token ? token.budgetPalColor.opacity(0.14) : Color.secondary.opacity(0.08)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(BudgetPalPressButtonStyle())
                    }
                }
            }

            InsightStrip(message: "This category will appear as a soft chip across records and summaries.", systemImage: "sparkles", color: colorToken.budgetPalColor)
        }
        .onChange(of: kind) { _, newKind in
            if name.isEmpty {
                switch newKind {
                case .income:
                    iconSystemName = "arrow.down.circle.fill"
                    colorToken = .green
                case .bill:
                    iconSystemName = "receipt.fill"
                    colorToken = .orange
                case .expense:
                    iconSystemName = "cart.fill"
                    colorToken = .blue
                }
            }
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        store.addCategory(
            name: name,
            kind: kind,
            iconSystemName: iconSystemName,
            colorToken: colorToken
        )
        dismiss()
    }
}

@ToolbarContentBuilder
private func formToolbar(save: @escaping () -> Void, cancel: @escaping () -> Void) -> some ToolbarContent {
    ToolbarItem(placement: .cancellationAction) {
        Button("Cancel", action: cancel)
    }
    ToolbarItem(placement: .confirmationAction) {
        Button("Save", action: save)
    }
}
