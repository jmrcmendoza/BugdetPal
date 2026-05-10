import BudgetPalCore
import Foundation

enum BudgetPalConfiguration {
    static let gmailOAuthClientID = "340380836955-g5b8gi3ur4gere6v8f78vqg10fifvqnu.apps.googleusercontent.com"
    static let gmailOAuthRedirectScheme = "com.googleusercontent.apps.340380836955-g5b8gi3ur4gere6v8f78vqg10fifvqnu"
    static let bundleIdentifier = "com.jmrcmendoza.dev.BudgetPal"

    static var gmailOAuthConfiguration: GmailOAuthConfiguration {
        GmailOAuthConfiguration(
            clientID: gmailOAuthClientID,
            redirectURI: "\(gmailOAuthRedirectScheme):/oauth2redirect"
        )
    }
}
