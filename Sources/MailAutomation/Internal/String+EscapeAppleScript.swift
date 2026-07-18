import Foundation

extension String {
    /// Escapes the string so it can be embedded inside an AppleScript string literal.
    var escapedForAppleScript: String {
        self.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "")
    }

    /// Normalizes `\r\n` and `\r` line endings to `\n`.
    ///
    /// Styled-run character ranges are computed from Swift's `String.count`,
    /// so line endings must map 1:1 to the characters that end up in the
    /// message content — otherwise style ranges drift.
    var normalizedLineEndings: String {
        self.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }
}
