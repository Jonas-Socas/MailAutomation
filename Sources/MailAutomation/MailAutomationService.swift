import AppKit
import Foundation

public struct DraftRequest: Sendable {
    public let sender: String
    public let to: [String]
    public let cc: [String]
    public let bcc: [String]
    public let subject: String
    public let htmlContent: String

    public init(sender: String, to: [String], cc: [String], bcc: [String], subject: String, htmlContent: String) {
        self.sender = sender
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.subject = subject
        self.htmlContent = htmlContent
    }
}

public struct StyledRun: Sendable {
    public let text: String
    public let fontName: String?
    public let fontSize: CGFloat?
    public let color: (Int, Int, Int)?

    public init(text: String, fontName: String?, fontSize: CGFloat?, color: (Int, Int, Int)?) {
        self.text = text
        self.fontName = fontName
        self.fontSize = fontSize
        self.color = color
    }
}

public enum MailError: LocalizedError, Sendable {
    case scriptFailed(String)

    public var errorDescription: String? {
        switch self {
        case .scriptFailed(let detail): return detail
        }
    }
}

public final class MailAutomationService: MailAutomationProtocol {

    public init() {}

    // MARK: - Fetch Mail Accounts

    public func fetchAccounts() -> [MailAccount] {
        let script = buildFetchAccountsScript()
        guard let output = try? executeAppleScript(script), !output.isEmpty else { return [] }

        var accountsDict: [String: [String]] = [:]
        for line in output.components(separatedBy: "\n") where !line.isEmpty {
            let parts = line.components(separatedBy: "||")
            guard parts.count == 2 else { continue }
            accountsDict[parts[0], default: []].append(parts[1])
        }

        return accountsDict.map { MailAccount(name: $0.key, emails: $0.value) }
            .sorted { $0.name < $1.name }
    }

    // MARK: - Create Draft

    public func createDraft(_ request: DraftRequest) throws {
        let runs = extractStyledRuns(from: request.htmlContent)
        let script = buildDraftScript(request, runs: runs)
        try executeAppleScript(script)
    }

    // MARK: - Script Generation (pure functions, testable)

    public func buildFetchAccountsScript() -> String {
        """
        set output to ""
        tell application "Mail"
            repeat with acct in accounts
                set acctName to name of acct
                set emails to email addresses of acct
                repeat with addr in emails
                    set output to output & acctName & "||" & addr & linefeed
                end repeat
            end repeat
        end tell
        return output
        """
    }

    public func buildDraftScript(_ request: DraftRequest, runs: [StyledRun]) -> String {
        let plainText = runs.map(\.text).joined()
        let escapedSubject = request.subject.escapedForAppleScript
        let escapedBody = plainText.escapedForAppleScript

        var lines: [String] = []
        lines.append("tell application \"Mail\"")
        lines.append("    activate")
        lines.append("    set newMsg to make new outgoing message with properties {subject:\"\(escapedSubject)\", content:\"\(escapedBody)\", visible:true}")

        if !request.sender.isEmpty {
            lines.append("    set sender of newMsg to \"\(request.sender.escapedForAppleScript)\"")
        }

        lines.append("    tell newMsg")

        for addr in request.to {
            lines.append("        make new to recipient at end of to recipients with properties {address:\"\(addr.escapedForAppleScript)\"}")
        }
        for addr in request.cc {
            lines.append("        make new cc recipient at end of cc recipients with properties {address:\"\(addr.escapedForAppleScript)\"}")
        }
        for addr in request.bcc {
            lines.append("        make new bcc recipient at end of bcc recipients with properties {address:\"\(addr.escapedForAppleScript)\"}")
        }

        lines.append("    end tell")

        var charIndex = 1
        for run in runs {
            let runLength = run.text.count
            guard runLength > 0 else { continue }

            let startIdx = charIndex
            let endIdx = charIndex + runLength - 1

            if let font = run.fontName {
                lines.append("    set font of characters \(startIdx) thru \(endIdx) of content of newMsg to \"\(font)\"")
            }
            if let size = run.fontSize {
                lines.append("    set size of characters \(startIdx) thru \(endIdx) of content of newMsg to \(Int(size))")
            }
            if let (r, g, b) = run.color {
                lines.append("    set color of characters \(startIdx) thru \(endIdx) of content of newMsg to {\(r), \(g), \(b)}")
            }

            charIndex += runLength
        }

        lines.append("end tell")
        lines.append("return \"OK\"")

        return lines.joined(separator: "\n")
    }

    // MARK: - HTML → Styled Runs

    public func extractStyledRuns(from html: String) -> [StyledRun] {
        guard let data = html.data(using: .utf8),
              let attrStr = NSAttributedString(html: data, documentAttributes: nil) else {
            return [StyledRun(text: html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression),
                              fontName: nil, fontSize: nil, color: nil)]
        }

        var runs: [StyledRun] = []
        let fullRange = NSRange(location: 0, length: attrStr.length)

        attrStr.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
            let text = (attrStr.string as NSString).substring(with: range)

            var fontName: String?
            var fontSize: CGFloat?
            var color: (Int, Int, Int)?

            if let font = attrs[.font] as? NSFont {
                let traits = NSFontManager.shared.traits(of: font)
                let isBold = traits.contains(.boldFontMask)
                let isItalic = traits.contains(.italicFontMask)

                if isBold || isItalic {
                    fontName = font.fontName
                }

                if font.pointSize != 12 {
                    fontSize = font.pointSize
                }
            }

            if let nsColor = attrs[.foregroundColor] as? NSColor {
                if let rgb = nsColor.usingColorSpace(.sRGB) {
                    let r = Int(rgb.redComponent * 65535)
                    let g = Int(rgb.greenComponent * 65535)
                    let b = Int(rgb.blueComponent * 65535)
                    if !(r == 0 && g == 0 && b == 0) {
                        color = (r, g, b)
                    }
                }
            }

            runs.append(StyledRun(text: text, fontName: fontName, fontSize: fontSize, color: color))
        }

        return runs
    }

    // MARK: - Execution

    @discardableResult
    private func executeAppleScript(_ source: String) throws -> String? {
        var error: NSDictionary?
        let script = NSAppleScript(source: source)
        let result = script?.executeAndReturnError(&error)

        if let error = error {
            let message = error[NSAppleScript.errorBriefMessage] as? String
                ?? error[NSAppleScript.errorMessage] as? String
                ?? "Error desconocido de AppleScript"
            throw MailError.scriptFailed(message)
        }

        return result?.stringValue
    }
}
