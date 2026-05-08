import XCTest
import BudgetPalCore
@testable import BudgetPalApp

@MainActor
final class BudgetPalStoreTests: XCTestCase {
    func testPersistsOnboardingRecordsPaymentOverridesRemindersReviewQueueAndInsights() throws {
        let url = temporaryURL()
        let scheduler = CapturingReminderScheduler()
        let store = BudgetPalStore(storageURL: url, reminderScheduler: scheduler, requestsSystemNotifications: false)
        store.load()

        store.completeOnboarding(
            cadence: .payCycle(days: 14),
            currencyCode: "PHP",
            remindersEnabled: true,
            acceptedPrivacy: true
        )
        store.addIncome(name: "Salary", amountText: "5000", date: date("2026-05-01T00:00:00Z"), repeatsMonthly: true)
        store.addBill(
            name: "Rent",
            amountText: "1500",
            amountType: .fixed,
            spendingTreatment: .countsAsBill,
            dueDate: date("2026-05-05T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: true,
            categoryID: store.billCategories.first?.id,
            reminderEnabled: true
        )
        store.addExpense(
            name: "Groceries",
            amountText: "250",
            date: date("2026-05-06T00:00:00Z"),
            categoryID: try XCTUnwrap(store.expenseCategories.first?.id)
        )
        let bill = try XCTUnwrap(store.state.bills.first)
        store.togglePaidState(for: bill.id, occurrenceDate: date("2026-05-05T00:00:00Z"))
        store.enqueueSampleScan()
        store.setAIParsingEnabled(true)
        store.setCloudSyncEnabled(true)

        let reloaded = BudgetPalStore(storageURL: url, reminderScheduler: CapturingReminderScheduler(), requestsSystemNotifications: false)
        reloaded.load()

        XCTAssertTrue(reloaded.state.onboarding.isComplete)
        XCTAssertEqual(reloaded.state.preferences.currencyCode, "PHP")
        XCTAssertEqual(reloaded.state.income.count, 1)
        XCTAssertEqual(reloaded.state.bills.count, 1)
        XCTAssertEqual(reloaded.state.expenses.count, 1)
        XCTAssertEqual(reloaded.state.paymentOverrides.count, 1)
        XCTAssertEqual(reloaded.state.reminderPreferences.count, 1)
        XCTAssertEqual(reloaded.pendingReviewCount, 1)
        XCTAssertTrue(reloaded.state.aiParsingSettings.isEnabled)
        XCTAssertTrue(reloaded.state.preferences.cloudSyncEnabled)
        XCTAssertTrue(scheduler.reconcileCallCount > 0)
    }

    func testUpdatingRecordsRecalculatesSafeToSpend() throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false
        )
        store.load()
        store.completeOnboarding(cadence: .monthly, currencyCode: "USD", remindersEnabled: false, acceptedPrivacy: true)
        store.addIncome(name: "Pay", amountText: "1000", date: Date(), repeatsMonthly: false)
        store.addBill(
            name: "Internet",
            amountText: "100",
            amountType: .fixed,
            spendingTreatment: .countsAsBill,
            dueDate: Date(),
            isPaid: false,
            repeatsMonthly: false,
            categoryID: store.billCategories.first?.id,
            reminderEnabled: false
        )
        store.addExpense(
            name: "Cafe",
            amountText: "25",
            date: Date(),
            categoryID: try XCTUnwrap(store.expenseCategories.first?.id)
        )

        let income = try XCTUnwrap(store.state.income.first)
        let expense = try XCTUnwrap(store.state.expenses.first)
        store.updateIncome(id: income.id, name: "Pay", amountText: "1200", date: income.receivedDate, repeatsMonthly: false)
        store.updateExpense(
            id: expense.id,
            name: "Cafe",
            amountText: "50",
            date: expense.spentAt,
            categoryID: expense.categoryID
        )

        XCTAssertEqual(store.safeToSpend.periodIncome.amount, Decimal(1200))
        XCTAssertEqual(store.safeToSpend.periodExpenses.amount, Decimal(50))
        XCTAssertEqual(store.safeToSpend.safeToSpend.amount, Decimal(1050))
    }

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("budgetpal-local.json")
    }

    private func date(_ value: String) -> Date {
        ISO8601DateFormatter().date(from: value)!
    }
}

private final class CapturingReminderScheduler: BillReminderScheduling {
    var reconcileCallCount = 0

    func reconcile(bills: [Bill], preferences: [ReminderPreference], enabled: Bool) {
        reconcileCallCount += 1
    }
}
