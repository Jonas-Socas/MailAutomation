import XCTest
@testable import MailAutomation

final class MailAutomationServiceTests: XCTestCase {

    private let service = MailAutomationService()

    // MARK: - DraftRequest

    func testDraftRequestCreation() {
        let request = DraftRequest(
            sender: "me@example.com",
            to: ["to@example.com"],
            cc: ["cc@example.com"],
            bcc: [],
            subject: "Test Subject",
            htmlContent: "<p>Hello</p>"
        )

        XCTAssertEqual(request.sender, "me@example.com")
        XCTAssertEqual(request.to, ["to@example.com"])
        XCTAssertEqual(request.cc, ["cc@example.com"])
        XCTAssertTrue(request.bcc.isEmpty)
        XCTAssertEqual(request.subject, "Test Subject")
        XCTAssertEqual(request.htmlContent, "<p>Hello</p>")
    }

    func testMultipleRecipients() {
        let request = DraftRequest(
            sender: "me@example.com",
            to: ["a@test.com", "b@test.com"],
            cc: ["c@test.com", "d@test.com"],
            bcc: ["e@test.com"],
            subject: "Multi",
            htmlContent: "<p>Multi</p>"
        )

        XCTAssertEqual(request.to.count, 2)
        XCTAssertEqual(request.cc.count, 2)
        XCTAssertEqual(request.bcc.count, 1)
    }

    // MARK: - extractStyledRuns

    func testExtractStyledRunsPlainText() {
        let runs = service.extractStyledRuns(from: "<p>Hello world</p>")
        let text = runs.map(\.text).joined()
        XCTAssertTrue(text.contains("Hello world"))
    }

    func testExtractStyledRunsFallbackOnInvalidHTML() {
        let runs = service.extractStyledRuns(from: "plain text no html")
        XCTAssertFalse(runs.isEmpty)
        let text = runs.map(\.text).joined()
        XCTAssertTrue(text.contains("plain text no html"))
    }

    // MARK: - buildFetchAccountsScript

    func testBuildFetchAccountsScriptContainsTellMail() {
        let script = service.buildFetchAccountsScript()
        XCTAssertTrue(script.contains("tell application \"Mail\""))
        XCTAssertTrue(script.contains("email addresses"))
        XCTAssertTrue(script.contains("return output"))
    }
}
