import XCTest
@testable import MailAutomation

final class ScriptGenerationTests: XCTestCase {

    private let service = MailAutomationService()

    // MARK: - buildDraftScript

    func testScriptContainsSubjectAndBody() {
        let request = DraftRequest(
            sender: "me@test.com",
            to: ["to@test.com"],
            cc: [], bcc: [],
            subject: "Test Subject",
            htmlContent: ""
        )
        let runs = [StyledRun(text: "Hello body", fontName: nil, fontSize: nil, color: nil)]
        let script = service.buildDraftScript(request, runs: runs)

        XCTAssertTrue(script.contains("Test Subject"))
        XCTAssertTrue(script.contains("Hello body"))
        XCTAssertTrue(script.contains("tell application \"Mail\""))
        XCTAssertTrue(script.contains("return \"OK\""))
    }

    func testScriptEscapesSpecialCharacters() {
        let request = DraftRequest(
            sender: "me@test.com",
            to: ["to@test.com"],
            cc: [], bcc: [],
            subject: "He said \"hello\"",
            htmlContent: ""
        )
        let runs = [StyledRun(text: "Line1\nLine2", fontName: nil, fontSize: nil, color: nil)]
        let script = service.buildDraftScript(request, runs: runs)

        // Quotes should be escaped
        XCTAssertTrue(script.contains("He said \\\"hello\\\""))
        // Newlines in body should be escaped
        XCTAssertTrue(script.contains("Line1\\nLine2"))
    }

    func testScriptWithMultipleRecipients() {
        let request = DraftRequest(
            sender: "me@test.com",
            to: ["a@test.com", "b@test.com"],
            cc: ["c@test.com"],
            bcc: ["d@test.com"],
            subject: "Multi",
            htmlContent: ""
        )
        let runs = [StyledRun(text: "body", fontName: nil, fontSize: nil, color: nil)]
        let script = service.buildDraftScript(request, runs: runs)

        XCTAssertTrue(script.contains("to recipient"))
        XCTAssertTrue(script.contains("a@test.com"))
        XCTAssertTrue(script.contains("b@test.com"))
        XCTAssertTrue(script.contains("cc recipient"))
        XCTAssertTrue(script.contains("c@test.com"))
        XCTAssertTrue(script.contains("bcc recipient"))
        XCTAssertTrue(script.contains("d@test.com"))
    }

    func testScriptWithStyledRuns() {
        let request = DraftRequest(
            sender: "me@test.com",
            to: ["to@test.com"],
            cc: [], bcc: [],
            subject: "Styled",
            htmlContent: ""
        )
        let runs = [
            StyledRun(text: "Bold", fontName: "Helvetica-Bold", fontSize: nil, color: nil),
            StyledRun(text: " normal", fontName: nil, fontSize: 16, color: (65535, 0, 0)),
        ]
        let script = service.buildDraftScript(request, runs: runs)

        // Font styling for first run (chars 1-4)
        XCTAssertTrue(script.contains("set font of characters 1 thru 4 of content of newMsg to \"Helvetica-Bold\""))
        // Size and color for second run (chars 5-11)
        XCTAssertTrue(script.contains("set size of characters 5 thru 11 of content of newMsg to 16"))
        XCTAssertTrue(script.contains("set color of characters 5 thru 11 of content of newMsg to {65535, 0, 0}"))
    }

    func testScriptWithoutSender() {
        let request = DraftRequest(
            sender: "",
            to: ["to@test.com"],
            cc: [], bcc: [],
            subject: "No sender",
            htmlContent: ""
        )
        let runs = [StyledRun(text: "body", fontName: nil, fontSize: nil, color: nil)]
        let script = service.buildDraftScript(request, runs: runs)

        XCTAssertFalse(script.contains("set sender of newMsg"))
    }

    func testScriptWithEmptyRuns() {
        let request = DraftRequest(
            sender: "me@test.com",
            to: ["to@test.com"],
            cc: [], bcc: [],
            subject: "Empty",
            htmlContent: ""
        )
        let runs: [StyledRun] = []
        let script = service.buildDraftScript(request, runs: runs)

        XCTAssertTrue(script.contains("tell application \"Mail\""))
        XCTAssertTrue(script.contains("return \"OK\""))
        XCTAssertFalse(script.contains("set font of characters"))
    }

    func testScriptWithBackslashes() {
        let request = DraftRequest(
            sender: "me@test.com",
            to: ["to@test.com"],
            cc: [], bcc: [],
            subject: "Path: C:\\Users\\test",
            htmlContent: ""
        )
        let runs = [StyledRun(text: "body", fontName: nil, fontSize: nil, color: nil)]
        let script = service.buildDraftScript(request, runs: runs)

        XCTAssertTrue(script.contains("C:\\\\Users\\\\test"))
    }
}
