import Foundation

public protocol MailAutomationProtocol {
    func fetchAccounts() -> [MailAccount]
    func createDraft(_ request: DraftRequest) throws
}
