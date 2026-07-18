import AppKit
import Foundation

/// A request to create a new draft in Apple Mail.
public struct DraftRequest: Sendable {
    /// Sender address. Pass an empty string to let Mail use the default account.
    public let sender: String
    public let to: [String]
    public let cc: [String]
    public let bcc: [String]
    public let subject: String
    /// Body as HTML. It is converted to styled text (font, size, color) in the draft.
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

/// An RGB color using AppleScript's 16-bit component scale (0–65535 per channel).
public struct RGBColor: Hashable, Sendable {
    public let red: Int
    public let green: Int
    public let blue: Int

    public init(red: Int, green: Int, blue: Int) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

/// A contiguous piece of text sharing the same styling attributes.
public struct StyledRun: Hashable, Sendable {
    public let text: String
    /// PostScript font name, only set when the run is bold or italic.
    public let fontName: String?
    /// Point size, only set when it differs from the default body size.
    public let fontSize: CGFloat?
    /// Foreground color, only set when it differs from plain black.
    public let color: RGBColor?

    public init(text: String, fontName: String?, fontSize: CGFloat?, color: RGBColor?) {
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

/// Automates Apple Mail through AppleScript: lists configured accounts and
/// creates rich-text drafts from HTML content.
///
/// - Important: Call this service from the main thread. Both `NSAppleScript`
///   and the HTML importer used by ``extractStyledRuns(from:)`` are not
///   thread-safe off the main thread.
/// - Note: The first AppleScript call triggers macOS's automation consent
///   prompt ("wants to control Mail"). If the user denies it, calls throw
///   ``MailError/scriptFailed(_:)``.
public final class MailAutomationService: MailAutomationProtocol {

    /// Default body size assumed by Mail; runs at this size don't emit a size command.
    private static let defaultFontSize: CGFloat = 12

    public init() {}

    // MARK: - Fetch Mail Accounts

    /// Returns the accounts configured in Mail, grouped by account name.
    /// - Throws: ``MailError/scriptFailed(_:)`` if the script fails
    ///   (e.g. automation permission was denied).
    public func fetchAccounts() throws -> [MailAccount] {
        let output = try executeAppleScript(buildFetchAccountsScript()) ?? ""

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

    /// Creates a new draft in Mail from the given request.
    /// - Parameter visible: When `true` (the default), the compose window opens
    ///   and Mail comes to the foreground. When `false`, Mail stays in the
    ///   background and the draft is saved directly to the Drafts mailbox.
    /// - Throws: ``MailError/scriptFailed(_:)`` if the script fails.
    public func createDraft(_ request: DraftRequest, visible: Bool = true) throws {
        let runs = extractStyledRuns(from: request.htmlContent)
        let script = buildDraftScript(request, runs: runs, visible: visible)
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

    public func buildDraftScript(_ request: DraftRequest, runs: [StyledRun], visible: Bool) -> String {
        // Normalize line endings so the character offsets computed below match
        // the characters Mail ends up with in the message content.
        let runs = runs.map {
            StyledRun(text: $0.text.normalizedLineEndings,
                      fontName: $0.fontName, fontSize: $0.fontSize, color: $0.color)
        }

        let plainText = runs.map(\.text).joined()
        let escapedSubject = request.subject.escapedForAppleScript
        let escapedBody = plainText.escapedForAppleScript

        var lines: [String] = []
        lines.append("tell application \"Mail\"")
        if visible {
            lines.append("    activate")
        }
        lines.append("    set newMsg to make new outgoing message with properties {subject:\"\(escapedSubject)\", content:\"\(escapedBody)\", visible:\(visible.description)}")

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
                lines.append("    set size of characters \(startIdx) thru \(endIdx) of content of newMsg to \(Int(size.rounded()))")
            }
            if let color = run.color {
                lines.append("    set color of characters \(startIdx) thru \(endIdx) of content of newMsg to {\(color.red), \(color.green), \(color.blue)}")
            }

            charIndex += runLength
        }

        // An invisible outgoing message is discarded when the script ends
        // unless it is explicitly saved to the Drafts mailbox.
        if !visible {
            lines.append("    save newMsg")
        }

        lines.append("end tell")
        lines.append("return \"OK\"")

        return lines.joined(separator: "\n")
    }

    // MARK: - HTML → Styled Runs

    /// Converts HTML into a flat list of styled runs (text + font/size/color).
    ///
    /// Falls back to a tag-stripped plain-text run if the HTML can't be parsed.
    public func extractStyledRuns(from html: String) -> [StyledRun] {
        guard let data = html.data(using: .utf8),
              let attrStr = NSAttributedString(html: data, documentAttributes: nil) else {
            let plain = html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            return [StyledRun(text: plain, fontName: nil, fontSize: nil, color: nil)]
        }

        var runs: [StyledRun] = []
        let fullRange = NSRange(location: 0, length: attrStr.length)

        attrStr.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
            let text = (attrStr.string as NSString).substring(with: range)

            var fontName: String?
            var fontSize: CGFloat?
            var color: RGBColor?

            if let font = attrs[.font] as? NSFont {
                let traits = NSFontManager.shared.traits(of: font)
                let isBold = traits.contains(.boldFontMask)
                let isItalic = traits.contains(.italicFontMask)

                if isBold || isItalic {
                    fontName = font.fontName
                }

                if font.pointSize != Self.defaultFontSize {
                    fontSize = font.pointSize
                }
            }

            if let nsColor = attrs[.foregroundColor] as? NSColor,
               let rgb = nsColor.usingColorSpace(.sRGB) {
                let r = Int((rgb.redComponent * 65535).rounded())
                let g = Int((rgb.greenComponent * 65535).rounded())
                let b = Int((rgb.blueComponent * 65535).rounded())
                if !(r == 0 && g == 0 && b == 0) {
                    color = RGBColor(red: r, green: g, blue: b)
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
                ?? "Unknown AppleScript error"
            throw MailError.scriptFailed(message)
        }

        return result?.stringValue
    }
}
