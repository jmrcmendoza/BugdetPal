import XCTest
@testable import BudgetPalCore

final class FinanceModelsTests: XCTestCase {
    func testCreatesCorePhaseOneFinancialModels() throws {
        let calendar = Calendar(identifier: .gregorian)
        let periodStart = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 5, day: 1)))
        let periodEnd = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 6, day: 1)))
        let paidDate = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 5, day: 4)))

        let paycheckCategory = try BudgetCategory(name: "Paycheck", kind: .income)
        let housingCategory = try BudgetCategory(name: "Housing", kind: .bill)
        let groceriesCategory = try BudgetCategory(name: "Groceries", kind: .expense)
        let period = try BudgetPeriod(name: "May 2026", startDate: periodStart, endDate: periodEnd)
        let monthly = try RecurrenceRule(frequency: .monthly)

        let income = try Income(
            name: "Salary",
            amount: Money(amount: 3_500),
            receivedDate: periodStart,
            recurrence: monthly,
            categoryID: paycheckCategory.id
        )

        let bill = try Bill(
            name: "Rent",
            amount: Money(amount: 1_500),
            dueDate: paidDate,
            paymentState: .paid(on: paidDate),
            recurrence: monthly,
            categoryID: housingCategory.id
        )

        let expense = try Expense(
            name: "Market run",
            amount: Money(amount: 84.25),
            spentAt: paidDate,
            categoryID: groceriesCategory.id
        )

        XCTAssertEqual(income.categoryID, paycheckCategory.id)
        XCTAssertEqual(bill.paymentState, .paid(on: paidDate))
        XCTAssertEqual(expense.categoryID, groceriesCategory.id)
        XCTAssertTrue(period.contains(paidDate))
        XCTAssertFalse(period.contains(periodEnd))
    }

    func testRejectsInvalidModelFields() throws {
        let date = Date()
        let category = try BudgetCategory(name: "Food", kind: .expense)

        XCTAssertThrowsError(try BudgetCategory(name: " ", kind: .bill)) { error in
            XCTAssertEqual(error as? BudgetPalValidationError, .emptyName)
        }

        XCTAssertThrowsError(try BudgetPeriod(name: "Bad", startDate: date, endDate: date)) { error in
            XCTAssertEqual(error as? BudgetPalValidationError, .invalidBudgetPeriod)
        }

        XCTAssertThrowsError(try RecurrenceRule(frequency: .weekly, interval: 0)) { error in
            XCTAssertEqual(error as? BudgetPalValidationError, .invalidRecurrenceInterval)
        }

        XCTAssertThrowsError(try Income(name: "Refund", amount: .zero, receivedDate: date)) { error in
            XCTAssertEqual(error as? BudgetPalValidationError, .nonPositiveAmount)
        }

        XCTAssertThrowsError(try Bill(name: "", amount: Money(amount: 10), dueDate: date)) { error in
            XCTAssertEqual(error as? BudgetPalValidationError, .emptyName)
        }

        XCTAssertThrowsError(try Expense(name: "Coffee", amount: Money(amount: -4), spentAt: date, categoryID: category.id)) { error in
            XCTAssertEqual(error as? BudgetPalValidationError, .nonPositiveAmount)
        }
    }

    func testModelsRoundTripThroughCodableFixtures() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601

        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-05-08T00:00:00Z"))
        let category = try BudgetCategory(name: "Utilities", kind: .bill)
        let bill = try Bill(
            name: "Electric",
            amount: Money(amount: 126.45),
            dueDate: date,
            paymentState: .unpaid,
            recurrence: try RecurrenceRule(frequency: .monthly),
            categoryID: category.id
        )

        let data = try encoder.encode(bill)
        let decoded = try decoder.decode(Bill.self, from: data)

        XCTAssertEqual(decoded, bill)
    }
}
