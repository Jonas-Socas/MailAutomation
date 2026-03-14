import Foundation

public struct MailAccount: Codable, Identifiable, Hashable, Sendable {
    public var id: String { name }
    public var name: String
    public var emails: [String]

    public init(name: String, emails: [String]) {
        self.name = name
        self.emails = emails
    }
}
