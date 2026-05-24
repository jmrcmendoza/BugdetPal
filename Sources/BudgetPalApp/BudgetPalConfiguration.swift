import BudgetPalCore
import Foundation

enum BudgetPalConfiguration {
    enum BuildEnvironment {
        case debug
        case release
    }

    static let gmailOAuthClientID = "340380836955-g5b8gi3ur4gere6v8f78vqg10fifvqnu.apps.googleusercontent.com"
    static let gmailOAuthRedirectScheme = "com.googleusercontent.apps.340380836955-g5b8gi3ur4gere6v8f78vqg10fifvqnu"
    static let bundleIdentifier = "com.jmrcmendoza.dev.BudgetPal"
    static let debugAIParsingEndpointURL = URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/parse-email")!
    static let productionAIParsingEndpointURL = URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/parse-email")!
    static let debugAIAssistanceEndpointURL = URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/ai-assist")!
    static let productionAIAssistanceEndpointURL = URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/ai-assist")!
    static let debugSharedPatternsBaseURL = URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1")!
    static let productionSharedPatternsBaseURL = URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1")!
    static let debugFeatureFlagsEndpointURL = URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/feature-flags")!
    static let productionFeatureFlagsEndpointURL = URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co/functions/v1/feature-flags")!
    static let defaultSupabaseURL = URL(string: "https://ppozfwfkxlhkenhczsvs.supabase.co")!
    static let defaultSupabaseAnonKey = "sb_publishable_EdSvJBhFbGEtFCI6GFg2yQ_DuVU71hS"

    static var gmailOAuthConfiguration: GmailOAuthConfiguration {
        GmailOAuthConfiguration(
            clientID: gmailOAuthClientID,
            redirectURI: "\(gmailOAuthRedirectScheme):/oauth2redirect"
        )
    }

    static var currentBuildEnvironment: BuildEnvironment {
        #if DEBUG
        return .debug
        #else
        return .release
        #endif
    }

    static var aiParsingEndpointURL: URL {
        bundledAIParsingEndpointURL ?? aiParsingEndpointURL(for: currentBuildEnvironment)
    }

    static var aiAssistanceEndpointURL: URL {
        bundledAIParsingEndpointURL ?? aiAssistanceEndpointURL(for: currentBuildEnvironment)
    }

    static var sharedPatternsBaseURL: URL {
        sharedPatternsBaseURL(for: currentBuildEnvironment)
    }

    static var featureFlagsEndpointURL: URL {
        featureFlagsEndpointURL(for: currentBuildEnvironment)
    }

    static var supabaseURL: URL {
        bundledSupabaseURL ?? defaultSupabaseURL
    }

    static var supabaseAnonKey: String {
        bundledSupabaseAnonKey ?? defaultSupabaseAnonKey
    }

    static func aiParsingEndpointURL(for environment: BuildEnvironment) -> URL {
        switch environment {
        case .debug:
            return debugAIParsingEndpointURL
        case .release:
            return productionAIParsingEndpointURL
        }
    }

    static func aiAssistanceEndpointURL(for environment: BuildEnvironment) -> URL {
        switch environment {
        case .debug:
            return debugAIAssistanceEndpointURL
        case .release:
            return productionAIAssistanceEndpointURL
        }
    }

    static func sharedPatternsBaseURL(for environment: BuildEnvironment) -> URL {
        switch environment {
        case .debug:
            return debugSharedPatternsBaseURL
        case .release:
            return productionSharedPatternsBaseURL
        }
    }

    static func featureFlagsEndpointURL(for environment: BuildEnvironment) -> URL {
        switch environment {
        case .debug:
            return debugFeatureFlagsEndpointURL
        case .release:
            return productionFeatureFlagsEndpointURL
        }
    }

    private static var bundledAIParsingEndpointURL: URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "BudgetPalAIParsingEndpointURL") as? String,
              !value.isEmpty,
              !value.contains("$(") else {
            return nil
        }
        return URL(string: value)
    }

    private static var bundledSupabaseURL: URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "BudgetPalSupabaseURL") as? String,
              !value.isEmpty,
              !value.contains("$(") else {
            return nil
        }
        return URL(string: value)
    }

    private static var bundledSupabaseAnonKey: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "BudgetPalSupabaseAnonKey") as? String,
              !value.isEmpty,
              !value.contains("$("),
              !value.contains("replace-with") else {
            return nil
        }
        return value
    }
}
