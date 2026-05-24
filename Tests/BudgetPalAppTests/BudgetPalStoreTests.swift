import XCTest
import BudgetPalCore
@testable import BudgetPalApp

@MainActor
final class BudgetPalStoreTests: XCTestCase {
    func testAIParsingEndpointConfigurationUsesSupabaseURLs() {
        XCTAssertEqual(
            BudgetPalConfiguration.aiParsingEndpointURL(for: .debug),
            URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/parse-email")
        )
        XCTAssertEqual(
            BudgetPalConfiguration.aiParsingEndpointURL(for: .release),
            URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/parse-email")
        )
        XCTAssertEqual(
            BudgetPalConfiguration.aiAssistanceEndpointURL(for: .debug),
            URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/ai-assist")
        )
        XCTAssertEqual(
            BudgetPalConfiguration.aiAssistanceEndpointURL(for: .release),
            URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/ai-assist")
        )
        XCTAssertEqual(
            BudgetPalConfiguration.sharedPatternsBaseURL(for: .debug),
            URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1")
        )
        XCTAssertEqual(
            BudgetPalConfiguration.sharedPatternsBaseURL(for: .release),
            URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1")
        )
        XCTAssertEqual(
            BudgetPalConfiguration.featureFlagsEndpointURL(for: .debug),
            URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/feature-flags")
        )
        XCTAssertEqual(
            BudgetPalConfiguration.featureFlagsEndpointURL(for: .release),
            URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/feature-flags")
        )

        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )

        XCTAssertEqual(store.configuredAIParsingEndpointURL, BudgetPalConfiguration.aiParsingEndpointURL)
        XCTAssertEqual(store.configuredAIAssistanceEndpointURL, BudgetPalConfiguration.aiAssistanceEndpointURL)
        XCTAssertEqual(BudgetPalConfiguration.supabaseURL, URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co"))
        XCTAssertEqual(BudgetPalConfiguration.supabaseAnonKey, "sb_publishable_EdSvJBhFbGEtFCI6GFg2yQ_DuVU71hS")
    }

    func testSupabaseProfileSignInBuildsTokenGrantQueryURL() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        URLProtocolStub.handler = { request in
            XCTAssertEqual(request.url?.path, "/auth/v1/token")
            XCTAssertEqual(request.url?.query, "grant_type=password")
            XCTAssertFalse(request.url?.absoluteString.contains("%3F") ?? true)
            XCTAssertEqual(request.value(forHTTPHeaderField: "apikey"), "test-anon-key")
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                Data("""
                {
                  "access_token": "access",
                  "refresh_token": "refresh",
                  "expires_in": 3600,
                  "user": {
                    "id": "profile-1",
                    "email": "user@example.com"
                  }
                }
                """.utf8)
            )
        }
        defer { URLProtocolStub.handler = nil }
        let service = SupabaseProfileSyncService(
            supabaseURL: URL(string: "https://example.supabase.co")!,
            anonKey: "test-anon-key",
            session: session
        )

        let authSession = try await service.signIn(email: "user@example.com", password: "private")

        XCTAssertEqual(authSession.profileID, "profile-1")
        XCTAssertEqual(authSession.email, "user@example.com")
        XCTAssertEqual(authSession.accessToken, "access")
    }

    func testGmailSyncBoundaryStartsAtCurrentMonthWhenNoCheckpointExists() throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let boundary = store.gmailSyncBoundary(
            syncStartedAt: date("2026-05-25T10:00:00Z"),
            calendar: calendar
        )

        XCTAssertEqual(isoDate(boundary.startDate), "2026-05-01")
        XCTAssertEqual(boundary.endDate, date("2026-05-25T10:00:00Z"))
        XCTAssertEqual(boundary.includedLabelIDs, [])
        XCTAssertEqual(boundary.excludedLabelIDs, ["TRASH", "SPAM"])
        XCTAssertEqual(boundary.providerQuery, "after:2026/4/30")
        XCTAssertEqual(boundary.maxMessages, 500)
    }

    func testAddCategoryPersistsPresentationMetadata() throws {
        let url = temporaryURL()
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()

        store.addCategory(
            name: "Subscriptions",
            kind: .expense,
            iconSystemName: "sparkles",
            colorToken: .purple
        )

        let category = try XCTUnwrap(store.state.categories.first { $0.name == "Subscriptions" })
        XCTAssertEqual(category.iconSystemName, "sparkles")
        XCTAssertEqual(category.colorToken, .purple)

        let reloaded = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        reloaded.load()

        let reloadedCategory = try XCTUnwrap(reloaded.state.categories.first { $0.name == "Subscriptions" })
        XCTAssertEqual(reloadedCategory.iconSystemName, "sparkles")
        XCTAssertEqual(reloadedCategory.colorToken, .purple)
    }

    func testLocalAccountPersistsAndUnlockSessionExpiresAfterConfiguredDuration() throws {
        let url = temporaryURL()
        let credentials = MemoryCredentialStore()
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: credentials,
            exchangeRateClient: StaticExchangeRateClient(),
            sessionDuration: 30 * 24 * 60 * 60
        )
        store.load()

        store.createLocalAccount(password: "private", homeCurrency: .php)

        XCTAssertTrue(store.hasLocalAccount)
        XCTAssertTrue(store.isUnlocked)
        XCTAssertEqual(store.state.preferences.currencyCode, "PHP")
        XCTAssertGreaterThan(try XCTUnwrap(store.state.localAccount.sessionExpiresAt), Date().addingTimeInterval(29 * 24 * 60 * 60))

        let reloaded = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: credentials,
            exchangeRateClient: StaticExchangeRateClient()
        )
        reloaded.load()

        XCTAssertTrue(reloaded.hasLocalAccount)
        XCTAssertTrue(reloaded.isUnlocked)
        reloaded.lock()
        XCTAssertFalse(reloaded.isUnlocked)
        reloaded.unlock(password: "private")
        XCTAssertTrue(reloaded.isUnlocked)
    }

    func testAccountProfileSignUpPersistsSessionAndPushesTrustedSnapshotOnly() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()

        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)

        XCTAssertTrue(store.hasAccountProfile)
        XCTAssertTrue(store.isUnlocked)
        XCTAssertEqual(store.state.accountProfile.email, "user@example.com")
        XCTAssertEqual(store.state.accountProfile.syncStatus, .idle)
        XCTAssertEqual(sessionStore.savedSession?.refreshToken, "refresh")
        let pushedKinds = Set(profileService.pushedRecords.map(\.recordKind))
        XCTAssertTrue(pushedKinds.contains(.budgetPreferences))
        XCTAssertTrue(pushedKinds.contains(.merchantWatchlist) || store.state.merchantWatchlist.isEmpty)
        XCTAssertFalse(pushedKinds.contains(.proposedFinancialRecord))
        XCTAssertFalse(pushedKinds.contains(.rawEmailContent))
        XCTAssertFalse(pushedKinds.contains(.gmailOAuthToken))
    }

    func testAccountProfileSignUpShowsSupabaseRateLimitMessage() async throws {
        let profileService = FakeProfileSyncService()
        profileService.signUpError = BudgetPalServiceError.supabaseRequestFailed(429, "email rate limit exceeded")
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: MemoryProfileSessionStore(),
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()

        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)

        XCTAssertFalse(store.hasAccountProfile)
        XCTAssertEqual(store.lastError, "Supabase email rate limit hit. Wait a bit or configure SMTP in Supabase, then try again.")
    }

    func testAccountProfileSignUpFallsBackToSignInForExistingProfile() async throws {
        let profileService = FakeProfileSyncService()
        profileService.signUpError = BudgetPalServiceError.supabaseRequestFailed(400, "User already registered")
        profileService.remoteRecords = [
            try profileRecord(
                kind: .income,
                id: UUID().uuidString,
                payload: Income(
                    name: "Remote Pay",
                    amount: Money(amount: 1000),
                    receivedDate: Date()
                )
            )
        ]
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: MemoryProfileSessionStore(),
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()

        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)

        XCTAssertTrue(store.hasAccountProfile)
        XCTAssertTrue(store.isUnlocked)
        XCTAssertEqual(profileService.signInCallCount, 1)
        XCTAssertEqual(store.state.income.count, 1)
        XCTAssertNil(store.lastError)
    }

    func testAccountProfileSignUpShowsExistingProfileMessageWhenFallbackSignInFails() async throws {
        let profileService = FakeProfileSyncService()
        profileService.signUpError = BudgetPalServiceError.supabaseRequestFailed(400, "User already registered")
        profileService.signInError = BudgetPalServiceError.supabaseRequestFailed(400, "Invalid login credentials")
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: MemoryProfileSessionStore(),
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()

        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)

        XCTAssertFalse(store.hasAccountProfile)
        XCTAssertEqual(profileService.signInCallCount, 1)
        XCTAssertEqual(store.lastError, "That email already has a BudgetPal profile. Switch to Sign In to continue.")
    }

    func testAccountProfileSignUpShowsEmailConfirmationMessage() async throws {
        let profileService = FakeProfileSyncService()
        profileService.signUpError = BudgetPalServiceError.emailConfirmationRequired("user@example.com")
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: MemoryProfileSessionStore(),
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()

        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)

        XCTAssertFalse(store.hasAccountProfile)
        XCTAssertEqual(store.lastError, "Check your email to confirm your BudgetPal profile, then sign in.")
    }

    func testProfileSignInPullsTrustedRecordsAndWatchedMerchants() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let remoteCategory = try BudgetCategory(id: UUID(), name: "Subscriptions", kind: .expense)
        let remoteWatch = try MerchantWatchlistEntry(
            senderDomain: "steampowered.com",
            displayName: "Steam",
            defaultCategoryID: remoteCategory.id,
            allowedRecordKinds: [.expense],
            isEnabled: true
        )
        profileService.remoteRecords = [
            try profileRecord(kind: .category, id: remoteCategory.id.uuidString, payload: remoteCategory),
            try profileRecord(kind: .merchantWatchlist, id: remoteWatch.id.uuidString, payload: remoteWatch)
        ]
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()

        await store.signInAccountProfile(email: "user@example.com", password: "private")

        XCTAssertTrue(store.state.categories.contains(remoteCategory))
        XCTAssertTrue(store.state.merchantWatchlist.contains { $0.senderDomain == remoteWatch.senderDomain })
        XCTAssertTrue(store.state.reviewQueue.items.isEmpty)
        XCTAssertEqual(profileService.pullCallCount, 1)
    }

    func testProfileSignOutRemovesKeychainSessionButKeepsLocalTrustedData() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        store.addIncome(name: "Salary", amountText: "1000", date: Date(), repeatsMonthly: false, currencyCode: "PHP")

        await store.signOutAccountProfile()

        XCTAssertFalse(store.hasAccountProfile)
        XCTAssertFalse(store.hasLocalAccount)
        XCTAssertFalse(store.isUnlocked)
        XCTAssertNil(sessionStore.savedSession)
        XCTAssertEqual(store.state.income.count, 1)
        XCTAssertFalse(store.state.preferences.cloudSyncEnabled)
        XCTAssertEqual(store.state.cloudSyncStatus.state, .notConfigured)
    }

    func testProfileSignInAfterSignOutRestoresSessionAndSyncsTrustedRecords() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let remoteCategory = try BudgetCategory(id: UUID(), name: "Utilities", kind: .bill)
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        profileService.pushedRecords.removeAll()
        store.addIncome(name: "Salary", amountText: "1000", date: Date(), repeatsMonthly: false, currencyCode: "PHP")
        await store.signOutAccountProfile()
        profileService.remoteRecords = [
            try profileRecord(kind: .category, id: remoteCategory.id.uuidString, payload: remoteCategory)
        ]

        await store.signInAccountProfile(email: "user@example.com", password: "private")

        XCTAssertTrue(store.hasAccountProfile)
        XCTAssertTrue(store.isUnlocked)
        XCTAssertNotNil(sessionStore.savedSession)
        XCTAssertEqual(store.state.accountProfile.sessionState, .signedIn)
        XCTAssertEqual(store.state.accountProfile.syncStatus, .idle)
        XCTAssertTrue(store.state.categories.contains(remoteCategory))
        XCTAssertTrue(store.state.pendingProfileSyncRecords.isEmpty)
        XCTAssertEqual(profileService.pushedRecords.map(\.recordKind), [.income])
    }

    func testProfileRecordMutationsQueueAndSuccessfulSyncClearsThem() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        profileService.pushedRecords.removeAll()

        store.addIncome(name: "Salary", amountText: "1000", date: Date(), repeatsMonthly: false, currencyCode: "PHP")

        XCTAssertEqual(store.state.pendingProfileSyncRecords.map(\.recordKind), [.income])
        await store.syncProfileNow()

        XCTAssertTrue(store.state.pendingProfileSyncRecords.isEmpty)
        XCTAssertEqual(profileService.pushedRecords.map(\.recordKind), [.income])
        XCTAssertEqual(store.state.accountProfile.syncStatus, .idle)
    }

    func testFailedProfilePushKeepsQueuedMutations() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        store.addIncome(name: "Salary", amountText: "1000", date: Date(), repeatsMonthly: false, currencyCode: "PHP")
        profileService.pushError = BudgetPalServiceError.invalidHTTPResponse

        await store.syncProfileNow()

        XCTAssertEqual(store.state.pendingProfileSyncRecords.count, 1)
        XCTAssertEqual(store.state.accountProfile.syncStatus, .offlineQueued)
        XCTAssertEqual(store.state.cloudSyncStatus.state, .offlineQueued)
    }

    func testProfileDeleteQueuesTombstoneAndRemoteTombstoneRemovesLocalRecord() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        store.addIncome(name: "Salary", amountText: "1000", date: Date(), repeatsMonthly: false, currencyCode: "PHP")
        let incomeID = try XCTUnwrap(store.state.income.first?.id)

        store.deleteIncome(at: IndexSet(integer: 0))

        let tombstone = try XCTUnwrap(store.state.pendingProfileSyncRecords.first { $0.recordKind == .income })
        XCTAssertEqual(tombstone.trustedRecordID, incomeID.uuidString)
        XCTAssertNotNil(tombstone.deletedAt)

        let secondStore = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        let remoteIncome = try Income(
            id: incomeID,
            name: "Remote Salary",
            amount: Money(amount: 1000, currencyCode: "PHP"),
            receivedDate: Date()
        )
        profileService.remoteRecords = [
            try profileRecord(kind: .income, id: incomeID.uuidString, payload: remoteIncome)
        ]
        secondStore.load()
        await secondStore.signInAccountProfile(email: "user@example.com", password: "private")
        XCTAssertTrue(secondStore.state.income.contains { $0.id == incomeID })
        profileService.remoteRecords = [tombstone]

        await secondStore.syncProfileNow()

        XCTAssertFalse(secondStore.state.income.contains { $0.id == incomeID })
    }

    func testAccountDeletionClearsSessionAndLocalStateAfterServerDelete() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        store.addIncome(name: "Salary", amountText: "1000", date: Date(), repeatsMonthly: false, currencyCode: "PHP")

        await store.deleteAccountProfileAndLocalData()

        XCTAssertTrue(profileService.deleteAccountCallCount == 1)
        XCTAssertNil(sessionStore.savedSession)
        XCTAssertFalse(store.hasAccountProfile)
        XCTAssertTrue(store.state.income.isEmpty)
    }

    func testExpiredLocalAccountSessionRequiresPasswordAgain() throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sessionDuration: -1
        )
        store.load()

        store.createLocalAccount(password: "private", homeCurrency: .usd)

        XCTAssertTrue(store.hasLocalAccount)
        XCTAssertFalse(store.isUnlocked)
        XCTAssertEqual(store.state.preferences.currencyCode, "USD")
    }

    func testGmailAndOpenAITogglesDefaultOffAndPersistIndependently() throws {
        let url = temporaryURL()
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()

        XCTAssertFalse(store.state.preferences.gmailSyncEnabled)
        XCTAssertFalse(store.state.aiParsingSettings.isEnabled)

        store.setGmailSyncEnabled(true)
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        let reloaded = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        reloaded.load()

        XCTAssertTrue(reloaded.state.preferences.gmailSyncEnabled)
        XCTAssertTrue(reloaded.state.aiParsingSettings.isEnabled)
        XCTAssertTrue(reloaded.state.preferences.aiParsingEnabled)
        XCTAssertEqual(reloaded.state.aiParsingSettings.endpointURL, BudgetPalConfiguration.aiAssistanceEndpointURL)
    }

    func testAIAssistanceRequiresOpenAIFlagAndDoesNotSaveDrafts() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.recordDraft = AIRecordDraft(
            kind: .expense,
            name: "Groceries",
            amount: Money(amount: 850, currencyCode: "PHP"),
            date: date("2026-05-10T00:00:00Z"),
            categoryName: "Groceries",
            confidenceReasons: ["user_text"]
        )
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()

        let disabledDraft = await store.draftRecordFromText("groceries 850 today", preferredKind: .expense)
        XCTAssertNil(disabledDraft)
        XCTAssertEqual(aiClient.recordDraftRequests.count, 0)

        grantAIBetaAccess(to: store)

        store.setOpenAIAutomationsEnabled(true)
        let draft = await store.draftRecordFromText("groceries 850 today", preferredKind: .expense)

        XCTAssertEqual(draft?.name, "Groceries")
        XCTAssertEqual(draft?.amount?.amount, Decimal(850))
        XCTAssertEqual(aiClient.recordDraftRequests.count, 1)
        XCTAssertTrue(store.state.expenses.isEmpty)
    }

    func testAIAssistanceIncludesProfileAccessTokenWhenSignedIntoProfile() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let aiClient = FakeAIAssistanceClient()
        aiClient.recordDraft = AIRecordDraft(
            kind: .expense,
            name: "Coffee",
            amount: Money(amount: 100, currencyCode: "PHP")
        )
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()

        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)
        _ = await store.draftRecordFromText("coffee 100", preferredKind: .expense)

        XCTAssertEqual(aiClient.recordDraftRequests.last?.profileAccessToken, "access")
        XCTAssertNil(aiClient.recordDraftRequests.last?.identityToken)
    }

    func testAIBetaSignInPersistsFeatureFlagsAndAllowsAIToggle() async throws {
        let featureClient = FakeAIBetaFeatureFlagClient(flags: AIBetaFeatureFlags(
            aiBetaEnabled: true,
            aiParsingEnabled: true,
            aiAssistEnabled: true,
            reason: "enabled"
        ))
        let url = temporaryURL()
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiFeatureFlagClient: featureClient
        )
        store.load()

        await store.completeAIBetaSignIn(
            appleUserID: "apple-user",
            identityToken: "identity-token",
            email: "tester@example.com"
        )
        store.setOpenAIAutomationsEnabled(true)

        XCTAssertTrue(store.hasAIBetaAccess)
        XCTAssertTrue(store.state.aiParsingSettings.isEnabled)
        let requests = await featureClient.observedRequests()
        XCTAssertEqual(requests.map(\.identityToken), ["identity-token"])
        XCTAssertEqual(requests.map(\.profileAccessToken), [nil])

        let reloaded = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        reloaded.load()

        XCTAssertEqual(reloaded.state.aiBetaAccess.identity?.appleUserID, "apple-user")
        XCTAssertTrue(reloaded.state.aiBetaAccess.flags.aiBetaEnabled)
        XCTAssertEqual(reloaded.state.aiBetaAccess.signInState.status, .succeeded)
        XCTAssertTrue(reloaded.state.aiBetaAccess.signInState.identityTokenWasReturned)
        XCTAssertTrue(reloaded.state.aiBetaAccess.signInState.emailWasReturned)
    }

    func testAIBetaFeatureFlagsIncludeProfileAccessTokenWhenSignedIntoProfile() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let featureClient = FakeAIBetaFeatureFlagClient(flags: AIBetaFeatureFlags(
            aiBetaEnabled: true,
            aiParsingEnabled: true,
            aiAssistEnabled: true,
            reason: "enabled"
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient(),
            aiFeatureFlagClient: featureClient
        )
        store.load()

        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        await store.refreshAIBetaFeatureFlags()

        let requests = await featureClient.observedRequests()
        XCTAssertEqual(requests.last?.identityToken, nil)
        XCTAssertEqual(requests.last?.profileAccessToken, "access")
        XCTAssertTrue(store.hasAIBetaAccess)
    }

    func testAIBetaFeatureFlagsRefreshExpiredProfileSessionBeforeWhitelistCheck() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let featureClient = FakeAIBetaFeatureFlagClient(flags: AIBetaFeatureFlags(
            aiBetaEnabled: true,
            aiParsingEnabled: true,
            aiAssistEnabled: true,
            reason: "enabled"
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient(),
            aiFeatureFlagClient: featureClient
        )
        store.load()

        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        sessionStore.savedSession?.expiresAt = Date().addingTimeInterval(-60)
        await store.setOpenAIAutomationsEnabledFromUserIntent(true)

        XCTAssertTrue(store.hasAIBetaAccess)
        XCTAssertTrue(store.state.aiParsingSettings.isEnabled)
        XCTAssertEqual(sessionStore.savedSession?.accessToken, "access-refreshed")
        let requests = await featureClient.observedRequests()
        XCTAssertEqual(requests.last?.profileAccessToken, "access-refreshed")
    }

    func testOpenAIToggleIntentRefreshesProfileWhitelistAndEnablesAI() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let featureClient = FakeAIBetaFeatureFlagClient(flags: AIBetaFeatureFlags(
            aiBetaEnabled: true,
            aiParsingEnabled: true,
            aiAssistEnabled: true,
            reason: "enabled"
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient(),
            aiFeatureFlagClient: featureClient
        )
        store.load()

        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        await store.setOpenAIAutomationsEnabledFromUserIntent(true)

        XCTAssertTrue(store.hasAIBetaAccess)
        XCTAssertTrue(store.state.aiParsingSettings.isEnabled)
        XCTAssertEqual(store.state.aiParsingSettings.endpointURL, BudgetPalConfiguration.aiAssistanceEndpointURL)
        let requests = await featureClient.observedRequests()
        XCTAssertEqual(requests.last?.profileAccessToken, "access")
    }

    func testOpenAIToggleIntentKeepsAIDisabledWhenFeatureFlagsUnavailable() async throws {
        let featureClient = FakeAIBetaFeatureFlagClient(error: BudgetPalServiceError.invalidHTTPResponse)
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiFeatureFlagClient: featureClient
        )
        store.load()

        await store.setOpenAIAutomationsEnabledFromUserIntent(true)

        XCTAssertFalse(store.hasAIBetaAccess)
        XCTAssertFalse(store.state.aiParsingSettings.isEnabled)
        XCTAssertEqual(store.lastError, "Could not refresh AI beta access.")
        let requests = await featureClient.observedRequests()
        XCTAssertEqual(requests.count, 1)
    }

    func testOpenAIToggleIntentDisablesWithoutRefreshingFeatureFlags() async throws {
        let featureClient = FakeAIBetaFeatureFlagClient(error: BudgetPalServiceError.invalidHTTPResponse)
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiFeatureFlagClient: featureClient
        )
        store.load()
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        await store.setOpenAIAutomationsEnabledFromUserIntent(false)

        XCTAssertTrue(store.hasAIBetaAccess)
        XCTAssertFalse(store.state.aiParsingSettings.isEnabled)
        let requests = await featureClient.observedRequests()
        XCTAssertTrue(requests.isEmpty)
    }

    func testAIBetaSignInMissingTokenRecordsVisibleFailure() async throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        store.beginAIBetaSignInRequest()
        store.completeAIBetaSignInMissingToken(appleUserID: "apple-user", emailWasReturned: true)

        XCTAssertEqual(store.state.aiBetaAccess.signInState.status, .failed)
        XCTAssertEqual(store.state.aiBetaAccess.signInState.appleUserID, "apple-user")
        XCTAssertTrue(store.state.aiBetaAccess.signInState.emailWasReturned)
        XCTAssertFalse(store.state.aiBetaAccess.signInState.identityTokenWasReturned)
        XCTAssertEqual(store.aiBetaSignInStatusText, "Failed")
        XCTAssertEqual(store.lastError, "Apple sign-in did not return an identity token.")
    }

    func testAIBetaSignInFailureRecordsDomainCodeAndMessage() async throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        let error = NSError(
            domain: "com.apple.AuthenticationServices.AuthorizationError",
            code: 1000,
            userInfo: [NSLocalizedDescriptionKey: "Authorization failed"]
        )

        store.beginAIBetaSignInRequest()
        store.recordAIBetaSignInFailure(error)

        XCTAssertEqual(store.state.aiBetaAccess.signInState.status, .failed)
        XCTAssertEqual(store.state.aiBetaAccess.signInState.errorDomain, error.domain)
        XCTAssertEqual(store.state.aiBetaAccess.signInState.errorCode, error.code)
        XCTAssertTrue(store.aiBetaSignInDebugDetails.contains("Error: com.apple.AuthenticationServices.AuthorizationError 1000"))
        XCTAssertEqual(store.lastError, "Apple sign-in failed: Authorization failed")
    }

    func testAIBetaSignInCancelledDoesNotRecordLastError() async throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        let error = NSError(
            domain: "com.apple.AuthenticationServices.AuthorizationError",
            code: 1001,
            userInfo: [NSLocalizedDescriptionKey: "Canceled"]
        )

        store.recordAIBetaSignInFailure(error)

        XCTAssertEqual(store.state.aiBetaAccess.signInState.status, .cancelled)
        XCTAssertNil(store.lastError)
        XCTAssertEqual(store.aiBetaSignInStatusText, "Cancelled")
    }

    func testAIBetaSignedInButNotWhitelistedStatusIsVisible() async throws {
        let featureClient = FakeAIBetaFeatureFlagClient(flags: AIBetaFeatureFlags(reason: "not_whitelisted"))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiFeatureFlagClient: featureClient
        )
        store.load()

        await store.completeAIBetaSignIn(appleUserID: "apple-user", identityToken: "identity-token")

        XCTAssertFalse(store.hasAIBetaAccess)
        XCTAssertEqual(store.aiBetaSignInStatusText, "Signed in but not whitelisted")
        XCTAssertTrue(store.aiBetaSignInDebugDetails.contains("Feature flags: not_whitelisted"))
    }

    func testAIBetaFeatureFlagFailureDisablesAIByDefault() async throws {
        let featureClient = FakeAIBetaFeatureFlagClient(error: BudgetPalServiceError.invalidHTTPResponse)
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiFeatureFlagClient: featureClient
        )
        store.load()
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        await store.completeAIBetaSignIn(appleUserID: "apple-user", identityToken: "expired-token")

        XCTAssertFalse(store.hasAIBetaAccess)
        XCTAssertFalse(store.state.aiParsingSettings.isEnabled)
        XCTAssertEqual(store.lastError, "Could not refresh AI beta access.")
    }

    func testAIAssistanceDropsAbsurdBillDraftDates() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.recordDraft = AIRecordDraft(
            kind: .bill,
            name: "Credit Card",
            amount: Money(amount: 5000, currencyCode: "PHP"),
            date: date("5420-01-05T00:00:00Z"),
            billAmountType: .variableEstimate,
            confidenceReasons: ["user_text"]
        )
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        let draft = await store.draftRecordFromText("credit card due every 5th", preferredKind: .bill)

        XCTAssertEqual(draft?.name, "Credit Card")
        XCTAssertNil(draft?.date)
        XCTAssertEqual(aiClient.recordDraftRequests.count, 1)
    }

    func testAIAssistanceTreatsBillDraftWithAmountAsFixed() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.recordDraft = AIRecordDraft(
            kind: .bill,
            name: "Internet",
            amount: Money(amount: 1799, currencyCode: "PHP"),
            date: Date(),
            billAmountType: .variableEstimate,
            billSpendingTreatment: .expensesTrackedSeparately,
            confidenceReasons: ["amount_in_text"]
        )
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        let draft = await store.draftRecordFromText("internet bill 1799 every month", preferredKind: .bill)

        XCTAssertEqual(draft?.billAmountType, .fixed)
        XCTAssertEqual(draft?.billSpendingTreatment, .countsAsBill)
    }

    func testAIAssistanceSuggestsOnlyExistingExpenseCategories() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.categorySuggestion = AICategorySuggestion(categoryName: "Groceries", confidence: 0.9, reasons: ["merchant"])
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        let categoryID = await store.suggestExpenseCategory(name: "Supermarket", amountText: "1200", currencyCode: "PHP")

        XCTAssertEqual(categoryID, store.expenseCategories.first { $0.name == "Groceries" }?.id)
        XCTAssertEqual(aiClient.categoryRequests.count, 1)
    }

    func testAIAssistanceSummarizesDeterministicInsightsWithoutChangingRecords() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.insightSummary = AIInsightSummary(text: "Your unpaid bills are reducing what is safe to spend.", caveats: ["No records were changed."])
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)
        let insight = BudgetInsight(
            type: .safeToSpendForecast,
            tone: .informational,
            title: "Safe to Spend forecast",
            summary: "Safe to Spend is PHP 100.",
            generatedAt: date("2026-05-10T00:00:00Z"),
            detail: BudgetInsightDetail(
                explanation: "Derived from trusted records.",
                calculationInputs: ["Trusted bills"],
                sourceRecords: [],
                isProposal: false,
                changesFinancialState: false
            )
        )

        let summary = await store.summarizeInsightWithAI(insight)

        XCTAssertEqual(summary?.text, "Your unpaid bills are reducing what is safe to spend.")
        XCTAssertEqual(aiClient.insightRequests.count, 1)
        XCTAssertTrue(store.state.bills.isEmpty)
        XCTAssertTrue(store.state.expenses.isEmpty)
    }

    func testAIAssistanceSuggestsRecurringRecordsFromTrustedRecordsOnly() async throws {
        let aiClient = FakeAIAssistanceClient()
        aiClient.recurringSuggestions = [
            AIRecurringSuggestion(sourceRecordIDs: [], frequency: .monthly, summary: "Looks monthly.")
        ]
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            aiAssistanceClient: aiClient
        )
        store.load()
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)
        store.addExpense(
            name: "Subscription",
            amountText: "199",
            date: date("2026-05-10T00:00:00Z"),
            categoryID: try XCTUnwrap(store.expenseCategories.first?.id),
            currencyCode: "PHP"
        )

        let suggestions = await store.recurringSuggestionsFromTrustedRecords()

        XCTAssertEqual(suggestions.first?.frequency, .monthly)
        XCTAssertEqual(aiClient.recurringRequests.count, 1)
        XCTAssertEqual(aiClient.recurringRequests.first?.records.count, 1)
    }

    func testConnectGmailUsesOAuthManagerWhenSyncIsEnabled() async throws {
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [])
        )
        store.load()
        store.setGmailSyncEnabled(true)

        await store.connectGmail()

        XCTAssertEqual(oauth.connectCallCount, 1)
        XCTAssertEqual(oauth.lastConfiguration?.clientID, BudgetPalConfiguration.gmailOAuthConfiguration.clientID)
        XCTAssertEqual(store.state.gmailConnectionState, oauth.result)
    }

    func testConnectGmailRequiresSyncOptIn() async throws {
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [])
        )
        store.load()

        await store.connectGmail()

        XCTAssertEqual(oauth.connectCallCount, 0)
        XCTAssertEqual(store.lastError, "Enable Gmail sync before connecting.")
    }

    func testSyncGmailNowDoesNotEnqueueGenericParserProposalsWithoutPatternOrWatchlist() async throws {
        let envelope = try gmailEnvelope(
            senderDomain: "utility.example",
            sender: "billing@utility.example",
            subject: "Utility bill due",
            snippet: "Amount due $84.25",
            body: "Merchant: Utility Provider\nAmount due: $84.25\nDue date: 2026-05-04"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let gmailClient = FakeGmailClient(envelopes: [envelope])
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: gmailClient
        )
        store.load()
        store.setGmailSyncEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertEqual(store.pendingReviewCount, 0)
        XCTAssertEqual(store.lastGmailSyncStatus, "Scanned 1 Gmail messages; no new bill proposals.")
        XCTAssertNotNil(store.state.gmailLastSyncAt)
        XCTAssertEqual(gmailClient.observedBoundaries.last?.providerQuery, "after:2026/4/30")
    }

    func testSuccessfulGmailSyncRecordsCheckpointAndNextSyncUsesIt() async throws {
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let gmailClient = FakeGmailClient(envelopes: [])
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: gmailClient
        )
        store.load()
        store.setGmailSyncEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        let firstCheckpoint = try XCTUnwrap(store.state.gmailLastSyncAt)
        XCTAssertEqual(store.lastGmailSyncStatus, "Gmail returned 0 messages for this sync window.")

        await store.syncGmailNow()

        XCTAssertEqual(gmailClient.observedBoundaries.count, 2)
        XCTAssertEqual(gmailClient.observedBoundaries.last?.startDate, firstCheckpoint)
        XCTAssertNotEqual(store.state.gmailLastSyncAt, nil)
    }

    func testFailedGmailSyncDoesNotAdvanceCheckpoint() async throws {
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let gmailClient = FakeGmailClient(envelopes: [], error: BudgetPalServiceError.invalidHTTPResponse)
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: gmailClient
        )
        store.load()
        store.setGmailSyncEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertNil(store.state.gmailLastSyncAt)
    }

    func testSyncGmailIgnoresMoneymaxLikeEmailWithoutPatternOrWatchlist() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .bill,
            amount: Money(amount: 1200, currencyCode: "PHP"),
            dueDate: date("2026-05-20T00:00:00Z"),
            merchantOrPayee: "Moneymax",
            confidence: try ParserConfidence(score: 0.9)
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "moneymax.ph",
            sender: "Moneymax <newsletter@moneymax.ph>",
            subject: "Your insurance bill reminder",
            snippet: "Amount due PHP 1,200.00",
            body: "Merchant: Moneymax\nAmount due: PHP 1,200.00\nDue date: 2026-05-20"
        )
        let store = try await connectedGmailStore(envelopes: [envelope], aiClient: aiClient)
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
        XCTAssertEqual(store.lastGmailSyncStatus, "Scanned 1 Gmail messages; no new bill proposals.")
    }

    func testSyncGmailUsesApprovedPatternCacheBeforeGenericParser() async throws {
        let pattern = try approvedUtilityPattern()
        let sharedPatterns = FakeSharedPatternService(patterns: [pattern])
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .bill,
            amount: Money(amount: 999, currencyCode: "PHP"),
            dueDate: date("2026-05-20T00:00:00Z"),
            merchantOrPayee: "AI Utility",
            confidence: try ParserConfidence(score: 0.9)
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "utility.example",
            sender: "billing@utility.example",
            subject: "Monthly statement",
            snippet: "Your statement is ready",
            body: "Amount payable: PHP 1,234.56\nPayment deadline: 2026-05-20"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: sharedPatterns,
            aiParsingClient: aiClient
        )
        store.load()
        let category = try XCTUnwrap(store.expenseCategories.first)
        store.addMerchantWatchlistEntry(
            senderDomain: "utility.example",
            displayName: "Utility",
            defaultCategoryID: category.id,
            allowedRecordKinds: [.bill],
            isEnabled: true
        )
        store.setGmailSyncEnabled(true)
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        let proposal = try XCTUnwrap(store.pendingReviewItems.first?.proposal)
        XCTAssertEqual(proposal.parserIdentifier, "parser-pattern-v1")
        XCTAssertEqual(proposal.merchantOrPayee, "Utility Provider")
        XCTAssertEqual(proposal.amount?.amount, Decimal(string: "1234.56"))
        XCTAssertTrue(aiClient.requests.isEmpty)
    }

    func testSyncGmailUsesApprovedExpensePatternsWithoutAI() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 999, currencyCode: "PHP"),
            occurredAt: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "AI Market",
            confidence: try ParserConfidence(score: 0.9)
        ))
        let sharedPatterns = FakeSharedPatternService(patterns: [try approvedExpensePattern()])
        let envelope = try gmailEnvelope(
            senderDomain: "market.example",
            sender: "receipts@market.example",
            subject: "Receipt",
            snippet: "Your order total is PHP 257.00",
            body: "Order total: PHP 257.00\nDate: 2026-05-10"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: sharedPatterns,
            aiParsingClient: aiClient
        )
        store.load()
        let category = try XCTUnwrap(store.expenseCategories.first)
        store.addMerchantWatchlistEntry(
            senderDomain: "market.example",
            displayName: "Market",
            defaultCategoryID: category.id,
            allowedRecordKinds: [.expense],
            isEnabled: true
        )
        store.setGmailSyncEnabled(true)
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        let proposal = try XCTUnwrap(store.pendingReviewItems.first?.proposal)
        XCTAssertEqual(proposal.kind, .expense)
        XCTAssertEqual(proposal.parserIdentifier, "parser-pattern-v1")
        XCTAssertTrue(aiClient.requests.isEmpty)
    }

    func testSyncGmailUsesLocalSavedPatternsWithoutAI() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 999, currencyCode: "PHP"),
            occurredAt: date("2026-05-08T00:00:00Z"),
            merchantOrPayee: "AI Grocery Market",
            confidence: try ParserConfidence(score: 0.9)
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "billing.example",
            sender: "billing@example.com",
            subject: "Receipt for Grocery Market",
            snippet: "Total $43.15 merchant: Grocery Market",
            body: "Receipt\nmerchant: Grocery Market\nTotal $43.15\nDate: 2026-05-09"
        )
        let sharedPatterns = FakeSharedPatternService(patterns: [])
        let url = temporaryURL()
        try writeStateWithSampleProposal(to: url)
        let store = try await connectedGmailStore(
            envelopes: [envelope],
            aiClient: aiClient,
            sharedPatternService: sharedPatterns,
            storageURL: url
        )
        let item = try XCTUnwrap(store.pendingReviewItems.first)
        store.confirmProposal(
            item.id,
            name: "Grocery Market",
            amountText: "42.15",
            date: date("2026-05-08T00:00:00Z"),
            categoryID: nil
        )
        let submission = try XCTUnwrap(store.state.pendingPatternContributionPrompts.first)
        await store.submitPatternContribution(submission.id)

        await store.syncGmailNow()

        let proposal = try XCTUnwrap(store.pendingReviewItems.first { $0.proposal.reviewState == .pending }?.proposal)
        XCTAssertEqual(proposal.parserIdentifier, "parser-pattern-v1")
        XCTAssertEqual(proposal.merchantOrPayee, "Grocery Market")
        XCTAssertTrue(aiClient.requests.isEmpty)
    }

    func testSyncGmailDoesNotUseAIWhenDeterministicProposalIsMissingAmount() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .bill,
            amount: Money(amount: 249, currencyCode: "PHP"),
            dueDate: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "BPI Credit Card",
            categoryHint: "Credit Card",
            paymentState: .unpaid,
            billAmountType: .variableEstimate,
            billSpendingTreatment: .expensesTrackedSeparately,
            confidence: try ParserConfidence(score: 0.86, reasons: ["openai-amount-found"])
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "bpi.com.ph",
            sender: "BPI Cards <cards@bpi.com.ph>",
            subject: "BPI Credit Card statement",
            snippet: "Your statement is available",
            body: "Your credit card statement is ready for review. Due date: 2026-05-10"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: []),
            aiParsingClient: aiClient
        )
        store.load()
        store.addBill(
            name: "BPI Credit Card",
            amountText: "1",
            amountType: .variableEstimate,
            spendingTreatment: .expensesTrackedSeparately,
            dueDate: date("2026-05-10T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: true,
            categoryID: nil,
            reminderEnabled: false,
            currencyCode: "PHP"
        )
        store.setGmailSyncEnabled(true)
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
        XCTAssertEqual(store.lastGmailSyncStatus, "Scanned 1 Gmail messages; bill-like matches were missing an amount or due date in the email body.")
    }

    func testSyncGmailDoesNotCallAIWhenOpenAIIsDisabled() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 199, currencyCode: "PHP"),
            occurredAt: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "foodpanda",
            categoryHint: "Food",
            paymentState: .paid(on: date("2026-05-10T00:00:00Z")),
            confidence: try ParserConfidence(score: 0.9, reasons: ["openai-amount-found"])
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "foodpanda.ph",
            sender: "foodpanda <contact@foodpanda.ph>",
            subject: "Your foodpanda bill",
            snippet: "Bill available",
            body: "Your order is ready for review. Date: 2026-05-10"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: []),
            aiParsingClient: aiClient
        )
        store.load()
        store.addBill(
            name: "Foodpanda Credit Card",
            amountText: "1",
            amountType: .variableEstimate,
            spendingTreatment: .expensesTrackedSeparately,
            dueDate: date("2026-05-10T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: true,
            categoryID: nil,
            reminderEnabled: false,
            currencyCode: "PHP"
        )
        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(false)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
    }

    func testSyncGmailIgnoresDeterministicPurchaseReceipts() async throws {
        let envelope = try gmailEnvelope(
            senderDomain: "pandamart.ph",
            sender: "pandamart <contact@pandamart.ph>",
            subject: "Your pandamart order receipt",
            snippet: "Your order has been delivered",
            body: """
            Bananas PHP 88.00
            Yogurt PHP 120.00
            Delivery fee PHP 49.00
            Order total PHP 257.00
            Date: 2026-05-10
            """
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: [])
        )
        store.load()
        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(false)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertEqual(store.lastGmailSyncStatus, "Scanned 1 Gmail messages; non-bill matches were ignored.")
    }

    func testSyncGmailSkipsMarketplacePurchaseEmailsEvenWhenBillLike() async throws {
        let envelope = try gmailEnvelope(
            senderDomain: "pandamart.ph",
            sender: "pandamart <contact@pandamart.ph>",
            subject: "Your pandamart bill",
            snippet: "Your order has been delivered",
            body: """
            Order number PM-123
            Total due PHP 2,970.77
            Due date: 2026-05-10
            Delivery fee PHP 49.00
            """
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: [])
        )
        store.load()
        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(false)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertEqual(store.lastGmailSyncStatus, "Scanned 1 Gmail messages; non-bill matches were ignored.")
    }

    func testSyncGmailSkipsDeterministicBillsMissingDueDate() async throws {
        let envelope = try gmailEnvelope(
            senderDomain: "unionbankph.com",
            sender: "UnionBank of the Philippines <alerts@unionbankph.com>",
            subject: "Statement balance available",
            snippet: "Statement balance PHP 500.00",
            body: "Statement balance PHP 500.00"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: [])
        )
        store.load()
        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(false)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertEqual(store.lastGmailSyncStatus, "Scanned 1 Gmail messages; bill-like matches were missing an amount or due date in the email body.")
    }

    func testSyncGmailDoesNotEnqueueStrongCreditCardStatementWithoutPatternOrWatchlist() async throws {
        let envelope = try gmailEnvelope(
            senderDomain: "bpi.com.ph",
            sender: "BPI Cards <cards@bpi.com.ph>",
            subject: "BPI Credit Card statement",
            snippet: "Statement balance PHP 1,420.50",
            body: "Your credit card statement balance PHP 1,420.50 is available."
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: [])
        )
        store.load()
        store.setGmailSyncEnabled(true)
        store.setOpenAIAutomationsEnabled(false)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertEqual(store.lastGmailSyncStatus, "Scanned 1 Gmail messages; bill-like matches were missing an amount or due date in the email body.")
    }

    func testSyncGmailUsesAIForWatchedMerchantExpenseFallback() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 499, currencyCode: "PHP"),
            occurredAt: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "Steam",
            categoryHint: "Entertainment",
            transactionReference: "ORDER-123",
            confidence: try ParserConfidence(score: 0.91, reasons: ["receipt_total"])
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "steampowered.com",
            sender: "Steam <noreply@steampowered.com>",
            subject: "Thank you for your Steam purchase",
            snippet: "Your receipt is ready",
            body: "Steam purchase receipt\nTotal PHP 499.00\nOrder ORDER-123"
        )
        let store = try await connectedGmailStore(
            envelopes: [envelope],
            aiClient: aiClient
        )
        let category = try XCTUnwrap(store.expenseCategories.first)
        store.addMerchantWatchlistEntry(
            senderDomain: "steampowered.com",
            displayName: "Steam",
            defaultCategoryID: category.id,
            allowedRecordKinds: [.expense, .bill],
            isEnabled: true
        )
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        await store.syncGmailNow()

        let proposal = try XCTUnwrap(store.pendingReviewItems.first?.proposal)
        XCTAssertEqual(proposal.kind, .expense)
        XCTAssertEqual(proposal.merchantOrPayee, "Steam")
        XCTAssertEqual(proposal.transactionReference, "order-123")
        XCTAssertEqual(aiClient.requests.count, 1)
        XCTAssertEqual(aiClient.requests.first?.watchedMerchantContext?.displayName, "Steam")
        XCTAssertTrue(store.lastGmailSyncStatus?.contains("AI checked 1 watched merchant email") == true)
    }

    func testSyncGmailUsesAIForWatchedMerchantBillFallback() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .bill,
            amount: Money(amount: 1200, currencyCode: "PHP"),
            dueDate: date("2026-05-20T00:00:00Z"),
            merchantOrPayee: "Hosting Provider",
            paymentState: .unpaid,
            billAmountType: .variableEstimate,
            billSpendingTreatment: .countsAsBill,
            confidence: try ParserConfidence(score: 0.88, reasons: ["invoice_total"])
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "hosting.example",
            sender: "Billing <billing@hosting.example>",
            subject: "Your invoice is available",
            snippet: "Invoice ready",
            body: "Your invoice is ready. Open the billing portal for details."
        )
        let store = try await connectedGmailStore(envelopes: [envelope], aiClient: aiClient)
        let category = try XCTUnwrap(store.expenseCategories.first)
        store.addMerchantWatchlistEntry(
            senderDomain: "hosting.example",
            displayName: "Hosting Provider",
            defaultCategoryID: category.id,
            allowedRecordKinds: [.bill],
            isEnabled: true
        )
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        await store.syncGmailNow()

        let proposal = try XCTUnwrap(store.pendingReviewItems.first?.proposal)
        XCTAssertEqual(proposal.kind, .bill)
        XCTAssertEqual(proposal.billAmountType, .variableEstimate)
        XCTAssertEqual(aiClient.requests.count, 1)
    }

    func testSyncGmailDoesNotUseAIForUnwatchedMerchant() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 499, currencyCode: "PHP"),
            occurredAt: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "Steam",
            confidence: try ParserConfidence(score: 0.91)
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "steampowered.com",
            sender: "Steam <noreply@steampowered.com>",
            subject: "Thank you for your Steam purchase",
            snippet: "Your receipt is ready",
            body: "Steam purchase receipt\nTotal PHP 499.00"
        )
        let store = try await connectedGmailStore(envelopes: [envelope], aiClient: aiClient)
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
    }

    func testSyncGmailSkipsWatchedMerchantAIWhenOpenAIIsDisabled() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 499, currencyCode: "PHP"),
            occurredAt: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "Steam",
            confidence: try ParserConfidence(score: 0.91)
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "steampowered.com",
            sender: "Steam <noreply@steampowered.com>",
            subject: "Thank you for your Steam purchase",
            snippet: "Your receipt is ready",
            body: "Steam purchase receipt\nTotal PHP 499.00"
        )
        let store = try await connectedGmailStore(envelopes: [envelope], aiClient: aiClient)
        let category = try XCTUnwrap(store.expenseCategories.first)
        store.addMerchantWatchlistEntry(
            senderDomain: "steampowered.com",
            displayName: "Steam",
            defaultCategoryID: category.id,
            allowedRecordKinds: [.expense],
            isEnabled: true
        )

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
        XCTAssertTrue(store.lastGmailSyncStatus?.contains("AI beta access is disabled") == true)
    }

    func testSyncGmailSkipsLowConfidenceWatchedMerchantAIResponse() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 499, currencyCode: "PHP"),
            occurredAt: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "Steam",
            confidence: try ParserConfidence(score: 0.42)
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "steampowered.com",
            sender: "Steam <noreply@steampowered.com>",
            subject: "Thank you for your Steam purchase",
            snippet: "Your receipt is ready",
            body: "Steam purchase receipt\nTotal PHP 499.00"
        )
        let store = try await connectedGmailStore(envelopes: [envelope], aiClient: aiClient)
        let category = try XCTUnwrap(store.expenseCategories.first)
        store.addMerchantWatchlistEntry(
            senderDomain: "steampowered.com",
            displayName: "Steam",
            defaultCategoryID: category.id,
            allowedRecordKinds: [.expense],
            isEnabled: true
        )
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertEqual(aiClient.requests.count, 1)
        XCTAssertTrue(store.lastGmailSyncStatus?.contains("Skipped 1 unparseable") == true)
    }

    func testSyncGmailSkipsDuplicateWatchedMerchantAIResponsesByReference() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 399, currencyCode: "PHP"),
            occurredAt: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "foodpanda",
            transactionReference: "FP-ORDER-1",
            confidence: try ParserConfidence(score: 0.9)
        ))
        let envelopes = try [
            gmailEnvelope(
                senderDomain: "foodpanda.ph",
                sender: "foodpanda <contact@foodpanda.ph>",
                subject: "Your foodpanda order",
                snippet: "Order received",
                body: "Order FP-ORDER-1 total PHP 399.00"
            ),
            gmailEnvelope(
                senderDomain: "foodpanda.ph",
                sender: "foodpanda <contact@foodpanda.ph>",
                subject: "Your foodpanda order was delivered",
                snippet: "Order completed",
                body: "Order FP-ORDER-1 total PHP 399.00"
            )
        ]
        let store = try await connectedGmailStore(envelopes: envelopes, aiClient: aiClient)
        let category = try XCTUnwrap(store.expenseCategories.first)
        store.addMerchantWatchlistEntry(
            senderDomain: "foodpanda.ph",
            displayName: "foodpanda",
            defaultCategoryID: category.id,
            allowedRecordKinds: [.expense],
            isEnabled: true
        )
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)

        await store.syncGmailNow()

        XCTAssertEqual(store.pendingReviewCount, 1)
        XCTAssertEqual(aiClient.requests.count, 2)
        XCTAssertTrue(store.lastGmailSyncStatus?.contains("Skipped 1 duplicate") == true)
    }

    func testSyncGmailDoesNotCallAIForFixedBills() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .bill,
            amount: Money(amount: 249, currencyCode: "PHP"),
            dueDate: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "BPI Credit Card",
            paymentState: .unpaid,
            confidence: try ParserConfidence(score: 0.86, reasons: ["openai-amount-found"])
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "bpi.com.ph",
            sender: "BPI Cards <cards@bpi.com.ph>",
            subject: "BPI Credit Card statement",
            snippet: "Your statement is available",
            body: "Your credit card statement is ready for review. Due date: 2026-05-10"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: []),
            aiParsingClient: aiClient
        )
        store.load()
        store.addBill(
            name: "BPI Credit Card",
            amountText: "1",
            amountType: .fixed,
            spendingTreatment: .countsAsBill,
            dueDate: date("2026-05-10T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: true,
            categoryID: nil,
            reminderEnabled: false,
            currencyCode: "PHP"
        )
        store.setGmailSyncEnabled(true)
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
    }

    func testSyncGmailIgnoresNonBillAIResponses() async throws {
        let aiClient = FakeAIEmailParsingClient(response: AIEmailParsingResponse(
            kind: .expense,
            amount: Money(amount: 249, currencyCode: "PHP"),
            occurredAt: date("2026-05-10T00:00:00Z"),
            merchantOrPayee: "BPI Credit Card",
            paymentState: .paid(on: date("2026-05-10T00:00:00Z")),
            confidence: try ParserConfidence(score: 0.86, reasons: ["openai-amount-found"])
        ))
        let envelope = try gmailEnvelope(
            senderDomain: "bpi.com.ph",
            sender: "BPI Cards <cards@bpi.com.ph>",
            subject: "BPI Credit Card statement",
            snippet: "Your statement is available",
            body: "Your credit card statement is ready for review. Due date: 2026-05-10"
        )
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: [envelope]),
            sharedPatternService: FakeSharedPatternService(patterns: []),
            aiParsingClient: aiClient
        )
        store.load()
        store.addBill(
            name: "BPI Credit Card",
            amountText: "1",
            amountType: .variableEstimate,
            spendingTreatment: .expensesTrackedSeparately,
            dueDate: date("2026-05-10T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: true,
            categoryID: nil,
            reminderEnabled: false,
            currencyCode: "PHP"
        )
        store.setGmailSyncEnabled(true)
        grantAIBetaAccess(to: store)
        store.setOpenAIAutomationsEnabled(true)
        await store.connectGmail()

        await store.syncGmailNow()

        XCTAssertTrue(store.pendingReviewItems.isEmpty)
        XCTAssertTrue(aiClient.requests.isEmpty)
    }

    func testConfirmingProposalCreatesSanitizedContributionPromptWithoutUploading() async throws {
        let sharedPatterns = FakeSharedPatternService(patterns: [])
        let url = temporaryURL()
        try writeStateWithSampleProposal(to: url)
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: sharedPatterns
        )
        store.load()

        let item = try XCTUnwrap(store.pendingReviewItems.first)
        store.confirmProposal(
            item.id,
            name: "Grocery Market",
            amountText: "42.15",
            date: date("2026-05-08T00:00:00Z"),
            categoryID: nil
        )

        let submission = try XCTUnwrap(store.state.pendingPatternContributionPrompts.first)
        XCTAssertEqual(submission.pattern.approvalState, .pending)
        XCTAssertEqual(submission.pattern.match.senderDomain, "billing.example")
        let submittedCount = await sharedPatterns.submittedCount()
        XCTAssertEqual(submittedCount, 0)
    }

    func testPatternContributionUploadsOnlyAfterExplicitOptIn() async throws {
        let sharedPatterns = FakeSharedPatternService(patterns: [])
        let url = temporaryURL()
        try writeStateWithSampleProposal(to: url)
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: sharedPatterns
        )
        store.load()
        let item = try XCTUnwrap(store.pendingReviewItems.first)
        store.confirmProposal(
            item.id,
            name: "Grocery Market",
            amountText: "42.15",
            date: date("2026-05-08T00:00:00Z"),
            categoryID: nil
        )
        let submission = try XCTUnwrap(store.state.pendingPatternContributionPrompts.first)

        await store.submitPatternContribution(submission.id)

        let submittedCount = await sharedPatterns.submittedCount()
        XCTAssertEqual(submittedCount, 1)
        XCTAssertTrue(store.state.pendingPatternContributionPrompts.isEmpty)
        let localPattern = try XCTUnwrap(store.state.approvedPatternCache.first)
        XCTAssertEqual(localPattern.source, .local)
        XCTAssertEqual(localPattern.approvalState, .local)
        XCTAssertEqual(localPattern.match.senderDomain, submission.pattern.match.senderDomain)
    }

    func testFailedPatternContributionKeepsPromptAndDoesNotApproveLocally() async throws {
        let sharedPatterns = FakeSharedPatternService(patterns: [], submitError: BudgetPalServiceError.missingSharedPatternEndpoint)
        let url = temporaryURL()
        try writeStateWithSampleProposal(to: url)
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: sharedPatterns
        )
        store.load()
        let item = try XCTUnwrap(store.pendingReviewItems.first)
        store.confirmProposal(
            item.id,
            name: "Grocery Market",
            amountText: "42.15",
            date: date("2026-05-08T00:00:00Z"),
            categoryID: nil
        )
        let submission = try XCTUnwrap(store.state.pendingPatternContributionPrompts.first)

        await store.submitPatternContribution(submission.id)

        XCTAssertEqual(store.state.pendingPatternContributionPrompts.map(\.id), [submission.id])
        XCTAssertTrue(store.state.approvedPatternCache.isEmpty)
        XCTAssertEqual(store.lastError, "Could not submit parser pattern contribution.")
    }

    func testSubmittingStalePatternContributionIsHarmless() async throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: FakeSharedPatternService(patterns: [])
        )
        store.load()

        await store.submitPatternContribution(UUID())

        XCTAssertNil(store.lastError)
    }

    func testApprovedPatternCachePersistsAcrossStoreReload() async throws {
        let url = temporaryURL()
        let pattern = try approvedUtilityPattern()
        let store = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: FakeSharedPatternService(patterns: [pattern])
        )
        store.load()

        await store.syncSharedPatterns()

        let reloaded = BudgetPalStore(
            storageURL: url,
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            sharedPatternService: FakeSharedPatternService(patterns: [])
        )
        reloaded.load()

        XCTAssertEqual(reloaded.state.approvedPatternCache, [pattern])
    }

    func testLocalStateDecodesLegacyDataWithoutMerchantWatchlist() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var object = try JSONSerialization.jsonObject(
            with: encoder.encode(BudgetPalLocalState.empty()),
            options: []
        ) as? [String: Any]
        object?["merchantWatchlist"] = nil
        let legacyData = try JSONSerialization.data(withJSONObject: try XCTUnwrap(object))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decoded = try decoder.decode(BudgetPalLocalState.self, from: legacyData)

        XCTAssertTrue(decoded.merchantWatchlist.isEmpty)
        XCTAssertNil(decoded.gmailLastSyncAt)
    }

    func testSyncGmailNowRequiresConnectedGmail() async throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: FakeGmailOAuthManager(result: .disconnected),
            gmailClient: FakeGmailClient(envelopes: [])
        )
        store.load()
        store.setGmailSyncEnabled(true)

        await store.syncGmailNow()

        XCTAssertEqual(store.pendingReviewCount, 0)
        XCTAssertEqual(store.lastError, "Connect Gmail before scanning.")
    }

    func testGmailClientRefreshesExpiredAccessTokenBeforeFetchingMessages() async throws {
        let tokenStore = MemoryTokenStore()
        let tokenKey = "gmail-test-token"
        try tokenStore.saveToken(
            SecureToken(
                accessToken: "access-expired",
                refreshToken: "refresh-stable",
                expiresAt: Date().addingTimeInterval(-60)
            ),
            for: tokenKey
        )
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let body = "Receipt\nTotal PHP 850.00"
        let encodedBody = Data(body.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        var authorizedGmailRequests = 0
        URLProtocolStub.handler = { request in
            if request.url?.absoluteString == "https://oauth2.googleapis.com/token" {
                let body = String(data: URLProtocolStub.bodyData(from: request), encoding: .utf8) ?? ""
                XCTAssertTrue(body.contains("grant_type=refresh_token"))
                XCTAssertTrue(body.contains("refresh_token=refresh-stable"))
                return (
                    HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                    Data(#"{"access_token":"access-refreshed","expires_in":3600}"#.utf8)
                )
            }
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer access-refreshed")
            authorizedGmailRequests += 1
            if request.url?.path == "/gmail/v1/users/me/messages" {
                return (
                    HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                    Data(#"{"messages":[{"id":"message-1"}]}"#.utf8)
                )
            }
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                Data("""
                {
                  "id": "message-1",
                  "threadId": "thread-1",
                  "internalDate": "1779062400000",
                  "snippet": "Receipt total PHP 850.00",
                  "payload": {
                    "mimeType": "text/plain",
                    "headers": [
                      { "name": "From", "value": "Shop <billing@example.com>" },
                      { "name": "Subject", "value": "Receipt" }
                    ],
                    "body": { "data": "\(encodedBody)" }
                  }
                }
                """.utf8)
            )
        }
        defer { URLProtocolStub.handler = nil }
        let client = GmailAPIClient(
            tokenStore: tokenStore,
            session: session,
            tokenKey: tokenKey,
            clientID: "test-client-id"
        )

        let envelopes = try await client.fetchMessages(boundary: EmailSyncBoundary(
            startDate: Date().addingTimeInterval(-86400),
            endDate: Date(),
            maxMessages: 10
        ))

        XCTAssertEqual(envelopes.count, 1)
        XCTAssertEqual(authorizedGmailRequests, 2)
        let savedToken = try XCTUnwrap(tokenStore.loadToken(for: tokenKey))
        XCTAssertEqual(savedToken.accessToken, "access-refreshed")
        XCTAssertEqual(savedToken.refreshToken, "refresh-stable")
        XCTAssertFalse(savedToken.needsRefresh)
    }

    func testGmailDiscoveryIncludesOrderPurchaseAndDeliveryLanguage() throws {
        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            messageID: "order-email",
            internalDate: date("2026-05-10T00:00:00Z"),
            senderDomain: "foodpanda.ph"
        )
        let candidate = FinanceEmailCandidate(
            source: source,
            sender: "foodpanda <contact@foodpanda.ph>",
            subject: "Your order has been delivered",
            receivedAt: date("2026-05-10T00:00:00Z"),
            snippet: "Thanks for your purchase"
        )

        let classification = KeywordFinanceEmailDiscoveryService().classify(candidate)

        guard case let .included(reasons) = classification else {
            return XCTFail("Expected order-like email to be included")
        }
        XCTAssertTrue(reasons.contains("order"))
    }

    func testGmailBodyDecoderKeepsHTMLOnlyReceiptsParseable() throws {
        let html = """
        <html><body>
        <h1>Your order receipt</h1>
        <p>Chicken rice PHP 180.00</p>
        <p>Delivery fee PHP 49.00</p>
        <strong>Order total PHP 229.00</strong>
        <p>Date: 2026-05-10</p>
        </body></html>
        """
        let part = GmailAPIClient.MessagePart(
            mimeType: "text/html",
            filename: nil,
            headers: nil,
            body: GmailAPIClient.MessageBody(data: base64URL(html)),
            parts: nil
        )

        let decoded = GmailMessageBodyDecoder.decodedBody(from: part)

        XCTAssertTrue(decoded.contains("Your order receipt"))
        XCTAssertTrue(decoded.contains("Order total PHP 229.00"))
        XCTAssertFalse(decoded.contains("<strong>"))
    }

    func testRecordCreationUsesHomeCurrencyByDefaultAndPreservesUSDOverride() throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        store.createLocalAccount(password: "private", homeCurrency: .php)
        store.completeOnboarding(cadence: .monthly, currencyCode: "USD", remindersEnabled: false, acceptedPrivacy: true)

        store.addIncome(name: "Salary", amountText: "1000", date: Date(), repeatsMonthly: false)
        store.addExpense(
            name: "Online purchase",
            amountText: "10",
            date: Date(),
            categoryID: try XCTUnwrap(store.expenseCategories.first?.id),
            currencyCode: "USD"
        )

        XCTAssertEqual(store.state.preferences.currencyCode, "PHP")
        XCTAssertEqual(store.state.income.first?.amount.currencyCode, "PHP")
        XCTAssertEqual(store.state.expenses.first?.amount.currencyCode, "USD")
    }

    func testRefreshingExchangeRatesCachesBothDirectionsForForeignRecords() async throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        store.createLocalAccount(password: "private", homeCurrency: .php)
        store.addExpense(
            name: "Online purchase",
            amountText: "10",
            date: Date(),
            categoryID: try XCTUnwrap(store.expenseCategories.first?.id),
            currencyCode: "USD"
        )

        await store.refreshExchangeRatesIfNeeded()

        XCTAssertTrue(store.state.exchangeRateCache.rates.contains {
            $0.baseCurrencyCode == "USD" && $0.quoteCurrencyCode == "PHP"
        })
        XCTAssertTrue(store.state.exchangeRateCache.rates.contains {
            $0.baseCurrencyCode == "PHP" && $0.quoteCurrencyCode == "USD"
        })
    }

    func testPersistsOnboardingRecordsPaymentOverridesRemindersReviewQueueAndInsights() throws {
        let url = temporaryURL()
        try writeStateWithSampleProposal(to: url)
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
        grantAIBetaAccess(to: store)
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

    func testVariableIncomeActualAmountUpdatesSafeToSpendWithoutChangingEstimate() throws {
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false
        )
        store.load()
        store.completeOnboarding(cadence: .monthly, currencyCode: "PHP", remindersEnabled: false, acceptedPrivacy: true)
        store.addIncome(
            name: "Commission",
            amountText: "1000",
            amountType: .variableEstimate,
            date: date("2026-05-15T00:00:00Z"),
            repeatsMonthly: false,
            currencyCode: "PHP"
        )

        let income = try XCTUnwrap(store.state.income.first)
        store.setIncomeActualAmount(
            incomeID: income.id,
            occurrenceDate: income.receivedDate,
            amountText: "1350",
            currencyCode: "PHP"
        )

        XCTAssertEqual(store.state.income.first?.amountType, .variableEstimate)
        XCTAssertEqual(store.state.income.first?.amount.amount, Decimal(1000))
        XCTAssertEqual(store.state.incomeAmountOverrides.first?.actualAmount.amount, Decimal(1350))
        XCTAssertEqual(store.safeToSpend.periodIncome.amount, Decimal(1350))
    }

    func testDeletingIncomeRemovesAndQueuesActualAmountOverrideTombstone() async throws {
        let sessionStore = MemoryProfileSessionStore()
        let profileService = FakeProfileSyncService()
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            profileSessionStore: sessionStore,
            profileSyncService: profileService,
            exchangeRateClient: StaticExchangeRateClient()
        )
        store.load()
        await store.createAccountProfile(email: "user@example.com", password: "private", homeCurrency: .php)
        store.setCloudSyncEnabled(true)
        store.addIncome(
            name: "Commission",
            amountText: "1000",
            amountType: .variableEstimate,
            date: date("2026-05-15T00:00:00Z"),
            repeatsMonthly: false,
            currencyCode: "PHP"
        )
        let income = try XCTUnwrap(store.state.income.first)
        store.setIncomeActualAmount(
            incomeID: income.id,
            occurrenceDate: income.receivedDate,
            amountText: "1350",
            currencyCode: "PHP"
        )

        store.deleteIncome(at: IndexSet(integer: 0))

        XCTAssertTrue(store.state.incomeAmountOverrides.isEmpty)
        XCTAssertTrue(store.state.pendingProfileSyncRecords.contains {
            $0.recordKind == .income && $0.isDeleted
        })
        XCTAssertTrue(store.state.pendingProfileSyncRecords.contains {
            $0.recordKind == .incomeAmountOverride && $0.isDeleted
        })
    }

    func testReminderReconcileUsesUnpaidOccurrencesAndUpdatesAfterPaidToggle() throws {
        let scheduler = CapturingReminderScheduler()
        let store = BudgetPalStore(
            storageURL: temporaryURL(),
            reminderScheduler: scheduler,
            requestsSystemNotifications: false
        )
        store.load()
        store.completeOnboarding(cadence: .monthly, currencyCode: "PHP", remindersEnabled: true, acceptedPrivacy: true)
        store.addBill(
            name: "Rent",
            amountText: "1500",
            amountType: .fixed,
            spendingTreatment: .countsAsBill,
            dueDate: date("2026-05-05T00:00:00Z"),
            isPaid: false,
            repeatsMonthly: false,
            categoryID: store.billCategories.first?.id,
            reminderEnabled: true,
            currencyCode: "PHP"
        )
        let bill = try XCTUnwrap(store.state.bills.first)

        XCTAssertTrue(scheduler.reconciledEnabled)
        XCTAssertEqual(scheduler.reconciledBillOccurrences.filter { $0.paymentState == .unpaid }.count, 1)

        store.togglePaidState(for: bill.id, occurrenceDate: bill.dueDate)

        XCTAssertEqual(scheduler.reconciledBillOccurrences.filter { $0.paymentState == .unpaid }.count, 0)
        XCTAssertTrue(scheduler.reconcileCallCount >= 2)
    }

    func testReminderPlannerCreatesDayBeforeAndDueDayNineAMNotificationsForUnpaidBills() throws {
        let billID = UUID(uuidString: "00000000-0000-0000-0000-000000000711")!
        let bill = try Bill(
            id: billID,
            name: "Rent",
            amount: Money(amount: 1500),
            dueDate: date("2026-05-05T00:00:00Z"),
            paymentState: .unpaid
        )
        let paidBill = try Bill(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000712")!,
            name: "Internet",
            amount: Money(amount: 100),
            dueDate: date("2026-05-06T00:00:00Z"),
            paymentState: .paid(on: date("2026-05-01T00:00:00Z"))
        )
        let period = try BudgetPeriod(
            name: "May 2026",
            startDate: date("2026-05-01T00:00:00Z"),
            endDate: date("2026-06-01T00:00:00Z")
        )
        let occurrences = RecurrenceOccurrenceGenerator.billOccurrences(from: [bill, paidBill], in: period)
        let reminders = UserNotificationBillReminderScheduler.plannedReminders(
            billOccurrences: occurrences,
            preferences: [
                try ReminderPreference(billID: bill.id),
                try ReminderPreference(billID: paidBill.id)
            ],
            calendar: Calendar(identifier: .gregorian)
        )

        XCTAssertEqual(reminders.map(\.phase), [.dayBefore, .dueDay])
        XCTAssertEqual(reminders.map(\.hour), [9, 9])
        XCTAssertEqual(reminders.map(\.minute), [0, 0])
        XCTAssertEqual(reminders.map { isoDate($0.triggerDate) }, ["2026-05-04", "2026-05-05"])
        XCTAssertTrue(reminders.allSatisfy { $0.billID == billID })
    }

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("budgetpal-local.json")
    }

    private func date(_ value: String) -> Date {
        ISO8601DateFormatter().date(from: value)!
    }

    private func grantAIBetaAccess(to store: BudgetPalStore) {
        store.applyAIBetaFeatureFlags(AIBetaFeatureFlags(
            aiBetaEnabled: true,
            aiParsingEnabled: true,
            aiAssistEnabled: true,
            reason: "test"
        ))
    }

    private func isoDate(_ value: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return formatter.string(from: value)
    }

    private func base64URL(_ value: String) -> String {
        Data(value.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func gmailEnvelope(
        senderDomain: String = "market.example",
        sender: String = "receipts@market.example",
        subject: String = "Receipt",
        snippet: String = "Total charged $84.25",
        body: String
    ) throws -> GmailMessageEnvelope {
        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            messageID: UUID().uuidString,
            internalDate: date("2026-05-04T00:00:00Z"),
            senderDomain: senderDomain,
            subjectHash: "subject"
        )
        let candidate = FinanceEmailCandidate(
            source: source,
            sender: sender,
            subject: subject,
            receivedAt: date("2026-05-04T00:00:00Z"),
            snippet: snippet,
            discoveryReasons: ["test"]
        )
        return GmailMessageEnvelope(candidate: candidate, content: try EmailMessageContent(bodyText: body))
    }

    private func sampleProposal() throws -> ProposedFinancialRecord {
        let source = try EmailMessageSourceReference(
            provider: .gmail,
            accountIdentifierHash: "sample_account",
            messageID: UUID().uuidString,
            internalDate: date("2026-05-08T00:00:00Z"),
            senderDomain: "billing.example",
            subjectHash: "sample"
        )
        let candidate = FinanceEmailCandidate(
            source: source,
            sender: "billing@example.com",
            subject: "Receipt for Grocery Market",
            receivedAt: date("2026-05-08T00:00:00Z"),
            snippet: "Total $42.15 merchant: Grocery Market",
            discoveryReasons: ["sample_finance_keyword"]
        )
        let content = try EmailMessageContent(bodyText: "Receipt\nmerchant: Grocery Market\nTotal $42.15\nDate: 2026-05-08")
        return try DeterministicEmailParser.parse(candidate: candidate, content: content)
    }

    private func writeStateWithSampleProposal(to url: URL) throws {
        var state = BudgetPalLocalState.empty()
        _ = try state.reviewQueue.enqueue(sampleProposal())
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(state).write(to: url, options: .atomic)
    }

    @MainActor
    private func connectedGmailStore(
        envelopes: [GmailMessageEnvelope],
        aiClient: FakeAIEmailParsingClient,
        sharedPatternService: any SharedPatternService = FakeSharedPatternService(patterns: []),
        storageURL: URL? = nil
    ) async throws -> BudgetPalStore {
        let oauth = FakeGmailOAuthManager(result: .connected(
            provider: .gmail,
            accountIdentifierHash: "account-hash",
            connectedAt: Date()
        ))
        let store = BudgetPalStore(
            storageURL: storageURL ?? temporaryURL(),
            reminderScheduler: CapturingReminderScheduler(),
            requestsSystemNotifications: false,
            credentialStore: MemoryCredentialStore(),
            exchangeRateClient: StaticExchangeRateClient(),
            gmailOAuthManager: oauth,
            gmailClient: FakeGmailClient(envelopes: envelopes),
            sharedPatternService: sharedPatternService,
            aiParsingClient: aiClient
        )
        store.load()
        store.setGmailSyncEnabled(true)
        await store.connectGmail()
        return store
    }

    private func approvedUtilityPattern() throws -> ParserPattern {
        let date = date("2026-05-01T00:00:00Z")
        return try ParserPattern(
            match: ParserPatternMatch(
                provider: .gmail,
                senderDomain: "utility.example",
                subjectKeywords: ["statement"],
                bodyKeywords: ["amount payable"],
                countryCode: "PH",
                currencyCode: "PHP"
            ),
            extraction: ParserPatternExtraction(
                recordKind: .bill,
                amountLabel: "Amount payable",
                dateLabel: "Payment deadline",
                payeeFallback: "Utility Provider",
                categoryHint: "Utilities"
            ),
            source: .community,
            approvalState: .approved,
            confidence: 0.9,
            createdAt: date,
            updatedAt: date
        )
    }

    private func approvedExpensePattern() throws -> ParserPattern {
        let date = date("2026-05-01T00:00:00Z")
        return try ParserPattern(
            match: ParserPatternMatch(
                provider: .gmail,
                senderDomain: "market.example",
                subjectKeywords: ["receipt"],
                bodyKeywords: ["order total"],
                countryCode: "PH",
                currencyCode: "PHP"
            ),
            extraction: ParserPatternExtraction(
                recordKind: .expense,
                amountLabel: "Order total",
                dateLabel: "Date",
                payeeFallback: "Market",
                categoryHint: "Groceries"
            ),
            source: .community,
            approvalState: .approved,
            confidence: 0.9,
            createdAt: date,
            updatedAt: date
        )
    }

    private func profileRecord<Payload: Encodable>(
        kind: SyncableRecordKind,
        id: String,
        payload: Payload
    ) throws -> ProfileSyncRecord {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try ProfileSyncRecord(
            id: "\(kind.rawValue):\(id)",
            recordKind: kind,
            trustedRecordID: id,
            updatedAt: date("2026-05-15T00:00:00Z"),
            deviceID: "remote-device",
            payloadData: encoder.encode(payload)
        )
    }
}

private final class CapturingReminderScheduler: BillReminderScheduling {
    var reconcileCallCount = 0
    var reconciledBillOccurrences: [BillOccurrence] = []
    var reconciledEnabled = false

    func reconcile(
        bills: [Bill],
        billOccurrences: [BillOccurrence],
        preferences: [ReminderPreference],
        enabled: Bool
    ) {
        reconcileCallCount += 1
        reconciledBillOccurrences = billOccurrences
        reconciledEnabled = enabled
    }
}

private final class MemoryCredentialStore: LocalCredentialStore, @unchecked Sendable {
    private var password: String?

    func savePassword(_ password: String) throws {
        self.password = password
    }

    func hasPassword() throws -> Bool {
        password != nil
    }

    func validatePassword(_ password: String) throws -> Bool {
        self.password == password
    }

    func deletePassword() throws {
        password = nil
    }
}

private final class MemoryProfileSessionStore: ProfileSessionStore, @unchecked Sendable {
    var savedSession: ProfileAuthSession?

    func saveSession(_ session: ProfileAuthSession) throws {
        savedSession = session
    }

    func loadSession() throws -> ProfileAuthSession? {
        savedSession
    }

    func deleteSession() throws {
        savedSession = nil
    }
}

@MainActor
private final class FakeProfileSyncService: ProfileSyncService {
    var remoteRecords: [ProfileSyncRecord] = []
    var pushedRecords: [ProfileSyncRecord] = []
    var pullCallCount = 0
    var signOutCallCount = 0
    var deleteAccountCallCount = 0
    var signInCallCount = 0
    var signUpError: Error?
    var signInError: Error?
    var pushError: Error?

    func signUp(email: String, password: String) async throws -> ProfileAuthSession {
        if let signUpError {
            throw signUpError
        }
        return session(email: email)
    }

    func signIn(email: String, password: String) async throws -> ProfileAuthSession {
        signInCallCount += 1
        if let signInError {
            throw signInError
        }
        return session(email: email)
    }

    func refreshSession(_ session: ProfileAuthSession) async throws -> ProfileAuthSession {
        ProfileAuthSession(
            profileID: session.profileID,
            email: session.email,
            accessToken: "access-refreshed",
            refreshToken: session.refreshToken,
            expiresAt: Date().addingTimeInterval(3600)
        )
    }

    func signOut(_ session: ProfileAuthSession?) async throws {
        signOutCallCount += 1
    }

    func deleteAccount(session: ProfileAuthSession) async throws {
        deleteAccountCallCount += 1
        remoteRecords.removeAll()
    }

    func pullChanges(session: ProfileAuthSession, since cursor: Date?) async throws -> ProfileSyncChanges {
        pullCallCount += 1
        return ProfileSyncChanges(records: remoteRecords, serverCursor: remoteRecords.map(\.updatedAt).max())
    }

    func push(records: [ProfileSyncRecord], session: ProfileAuthSession) async throws -> ProfileSyncChanges {
        if let pushError {
            throw pushError
        }
        pushedRecords.append(contentsOf: records)
        remoteRecords.append(contentsOf: records)
        return ProfileSyncChanges(records: records, serverCursor: records.map(\.updatedAt).max())
    }

    func exportUserData(session: ProfileAuthSession) async throws -> UserDataExportManifest {
        try UserDataExportManifest(id: "export", requestedAt: Date())
    }

    private func session(email: String) -> ProfileAuthSession {
        ProfileAuthSession(
            profileID: "profile-1",
            email: email,
            accessToken: "access",
            refreshToken: "refresh",
            expiresAt: Date().addingTimeInterval(3600)
        )
    }
}

private struct StaticExchangeRateClient: ExchangeRateClient {
    func fetchRate(from baseCurrencyCode: String, to quoteCurrencyCode: String) async throws -> ExchangeRate {
        ExchangeRate(baseCurrencyCode: baseCurrencyCode, quoteCurrencyCode: quoteCurrencyCode, rate: 56)
    }
}

private final class FakeGmailClient: GmailClient {
    var envelopes: [GmailMessageEnvelope]
    var error: Error?
    var observedBoundaries: [EmailSyncBoundary] = []

    init(envelopes: [GmailMessageEnvelope], error: Error? = nil) {
        self.envelopes = envelopes
        self.error = error
    }

    func fetchMessages(boundary: EmailSyncBoundary) async throws -> [GmailMessageEnvelope] {
        observedBoundaries.append(boundary)
        if let error {
            throw error
        }
        return envelopes
    }
}

private final class MemoryTokenStore: TokenStore, @unchecked Sendable {
    private var tokens: [String: SecureToken] = [:]

    func saveToken(_ token: SecureToken, for key: String) throws {
        tokens[key] = token
    }

    func loadToken(for key: String) throws -> SecureToken? {
        tokens[key]
    }

    func deleteToken(for key: String) throws {
        tokens.removeValue(forKey: key)
    }
}

private final class URLProtocolStub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    static func bodyData(from request: URLRequest) -> Data {
        if let httpBody = request.httpBody {
            return httpBody
        }
        guard let stream = request.httpBodyStream else {
            return Data()
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: bufferSize)
            if count <= 0 {
                break
            }
            data.append(buffer, count: count)
        }
        return data
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: BudgetPalServiceError.invalidHTTPResponse)
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@MainActor
private final class FakeGmailOAuthManager: GmailOAuthManaging {
    var result: OAuthConnectionState
    var connectCallCount = 0
    var lastConfiguration: GmailOAuthConfiguration?

    init(result: OAuthConnectionState) {
        self.result = result
    }

    func connectionState() async -> OAuthConnectionState {
        result
    }

    func connect(configuration: GmailOAuthConfiguration) async throws -> OAuthConnectionState {
        connectCallCount += 1
        lastConfiguration = configuration
        return result
    }

    func disconnect() async throws -> OAuthConnectionState {
        .disconnected
    }
}

private actor FakeSharedPatternService: SharedPatternService {
    private var patterns: [ParserPattern]
    private var submissions: [SanitizedPatternSubmission] = []
    private var submitError: Error?

    init(patterns: [ParserPattern], submitError: Error? = nil) {
        self.patterns = patterns
        self.submitError = submitError
    }

    func fetchApprovedPatterns(provider: EmailProviderKind, countryCode: String) async throws -> [ParserPattern] {
        patterns.filter {
            $0.approvalState == .approved &&
                $0.match.provider == provider &&
                ($0.match.countryCode == nil || $0.match.countryCode == countryCode)
        }
    }

    func submitPatternContribution(_ submission: SanitizedPatternSubmission) async throws {
        if let submitError {
            throw submitError
        }
        submissions.append(submission)
    }

    func submittedCount() -> Int {
        submissions.count
    }
}

private actor FakeAIBetaFeatureFlagClient: AIBetaFeatureFlagClient {
    struct Request: Equatable {
        var identityToken: String?
        var profileAccessToken: String?
    }

    var flags: AIBetaFeatureFlags
    var error: Error?
    private var requests: [Request] = []

    init(flags: AIBetaFeatureFlags = AIBetaFeatureFlags(), error: Error? = nil) {
        self.flags = flags
        self.error = error
    }

    func fetchFeatureFlags(identityToken: String?, profileAccessToken: String?) async throws -> AIBetaFeatureFlags {
        requests.append(Request(identityToken: identityToken, profileAccessToken: profileAccessToken))
        if let error {
            throw error
        }
        return flags
    }

    func observedRequests() -> [Request] {
        requests
    }
}

private final class FakeAIEmailParsingClient: AIEmailParsingClient {
    var response: AIEmailParsingResponse
    private(set) var requests: [AIEmailParsingRequest] = []

    init(response: AIEmailParsingResponse) {
        self.response = response
    }

    func parse(_ request: AIEmailParsingRequest) async throws -> AIEmailParsingResponse {
        requests.append(request)
        return response
    }
}

private final class FakeAIAssistanceClient: AIAssistanceClient {
    var recordDraft = AIRecordDraft(kind: .expense)
    var categorySuggestion = AICategorySuggestion(categoryName: nil, confidence: 0)
    var recurringSuggestions: [AIRecurringSuggestion] = []
    var insightSummary = AIInsightSummary(text: "")

    private(set) var recordDraftRequests: [AIRecordDraftRequest] = []
    private(set) var categoryRequests: [AICategorySuggestionRequest] = []
    private(set) var recurringRequests: [AIRecurringSuggestionRequest] = []
    private(set) var insightRequests: [AIInsightSummaryRequest] = []

    func draftRecord(_ request: AIRecordDraftRequest) async throws -> AIRecordDraft {
        recordDraftRequests.append(request)
        return recordDraft
    }

    func suggestCategory(_ request: AICategorySuggestionRequest) async throws -> AICategorySuggestion {
        categoryRequests.append(request)
        return categorySuggestion
    }

    func suggestRecurringRecords(_ request: AIRecurringSuggestionRequest) async throws -> [AIRecurringSuggestion] {
        recurringRequests.append(request)
        return recurringSuggestions
    }

    func summarizeInsight(_ request: AIInsightSummaryRequest) async throws -> AIInsightSummary {
        insightRequests.append(request)
        return insightSummary
    }
}
