# MailAutomation

A Swift package for automating Apple Mail on macOS via AppleScript. List the accounts configured in Mail and create rich-text drafts from HTML content — fonts, sizes, and colors included.

![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange)
![License](https://img.shields.io/badge/license-MIT-green)

## Features

- 📬 **Fetch Mail accounts** — account names and all their email addresses.
- ✍️ **Create drafts** — with sender, to/cc/bcc recipients, subject, and body.
- 🎨 **Rich text from HTML** — HTML body is converted to styled text (bold/italic fonts, point sizes, colors) in the draft.
- 🧪 **Testable by design** — AppleScript generation is exposed as pure functions, so it can be unit-tested without touching Mail.
- 🔌 **Protocol-based** — depend on `MailAutomationProtocol` and stub it in tests or SwiftUI previews.

## Requirements

- macOS 14+
- Swift 5.9+
- Apple Mail installed and configured

### Automation permission

The first AppleScript call makes macOS ask the user for permission to control Mail. In your app you must:

- Add `NSAppleEventsUsageDescription` to your `Info.plist`:

  ```xml
  <key>NSAppleEventsUsageDescription</key>
  <string>Needed to create email drafts in Apple Mail.</string>
  ```

- If your app is sandboxed, add the entitlement:

  ```xml
  <key>com.apple.security.automation.apple-events</key>
  <true/>
  ```

If the user denies permission, calls throw `MailError.scriptFailed`.

## Installation

Add the package in Xcode (**File → Add Package Dependencies…**) or in your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/Jonas-Socas/MailAutomation.git", from: "1.0.0")
]
```

Then add `"MailAutomation"` to your target's dependencies.

## Usage

### Fetch accounts

```swift
import MailAutomation

let service = MailAutomationService()

let accounts = try service.fetchAccounts()
for account in accounts {
    print(account.name, account.emails)
}
```

### Create a draft

```swift
let request = DraftRequest(
    sender: "me@example.com",       // "" to use Mail's default account
    to: ["someone@example.com"],
    cc: [],
    bcc: [],
    subject: "Monthly report",
    htmlContent: """
        <p>Hi,</p>
        <p><b>Here is the report.</b> The numbers in
        <span style="color: red;">red</span> need review.</p>
        """
)

try service.createDraft(request)
```

The package never sends email on its own — drafts are always left for the user to review.

By default the compose window opens and Mail comes to the foreground. To create the draft silently instead — Mail stays in the background and the draft is saved to the Drafts mailbox:

```swift
try service.createDraft(request, visible: false)
```

### Threading

Call the service from the **main thread**. Both `NSAppleScript` and the HTML importer it relies on are not safe to use from background threads.

## How it works

1. `extractStyledRuns(from:)` parses the HTML with `NSAttributedString` and flattens it into runs of text sharing the same font, size, and color.
2. `buildDraftScript(_:runs:)` generates an AppleScript that creates the outgoing message and applies each run's styling by character range.
3. The script is executed with `NSAppleScript`.

Steps 1–2 are pure functions and fully unit-tested; only step 3 talks to Mail.

## Limitations

- Only font (bold/italic), size, and foreground color survive the HTML conversion — no links, images, lists, or tables.
- Colors use AppleScript's 16-bit scale (0–65535 per channel).
- Requires Apple Mail; it does not work with third-party mail clients.

## Testing

```bash
swift test
```

The test suite covers script generation and HTML parsing without requiring Mail or automation permission.

## License

[MIT](LICENSE)
