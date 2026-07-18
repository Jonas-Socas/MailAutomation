import Foundation

public protocol MailAutomationProtocol {
    /// Returns the accounts configured in Mail.
    func fetchAccounts() throws -> [MailAccount]
    /// Creates a new draft in Mail.
    /// - Parameter visible: Whether to open the compose window and bring Mail
    ///   to the foreground; when `false` the draft is saved to Drafts instead.
    func createDraft(_ request: DraftRequest, visible: Bool) throws
}

public extension MailAutomationProtocol {
    /// Creates a new visible draft, bringing Mail to the foreground.
    func createDraft(_ request: DraftRequest) throws {
        try createDraft(request, visible: true)
    }
}
