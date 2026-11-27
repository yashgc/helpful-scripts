// SnipToText.swift — Snip a screen region → Gemini reads it → a floating window shows the text.
//
// Build:    mkdir -p ~/bin && swiftc -O scripts/SnipToText.swift -o ~/bin/snip-to-text
// Hotkey:   a Shortcuts app shortcut with one "Run Shell Script" action: ~/bin/snip-to-text
// API key:  a Gemini API key stored in Keychain under `keychainService` below (see README).
//
// When the text arrives it is already copied to the clipboard. The window is editable, stays on top
// while you paste elsewhere, and closes with Esc.

import Cocoa

let model = "gemini-3.5-flash-lite"
let keychainService = "snip-to-text-gemini-api-key"
let maxImageSide = 2048                 // pixels. Bigger snips are scaled down to keep uploads small and fast.
let requestTimeout: TimeInterval = 90   // seconds
let prompt = """
Transcribe all text in this image exactly as written. Keep line breaks, lists and indentation. \
Render tables as Markdown tables. \
Output only the transcribed text, with no preamble or commentary.
"""

/// Runs a command-line tool and returns its standard output, or nil if it failed.
@discardableResult
func run(_ path: String, _ args: [String]) -> String? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    let output = Pipe()
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { return nil }
    return String(data: data, encoding: .utf8)
}

/// Reads the key with the `security` tool rather than the Security framework: an item added with
/// `security` trusts that tool, so this never shows a Keychain prompt, even after a rebuild.
func readAPIKey() -> String {
    let key = run("/usr/bin/security", ["find-generic-password", "-s", keychainService, "-w"])
    return key?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
}

/// Lets the user drag over a region with the same crosshair as Cmd+Shift+4. Returns the snip as PNG
/// data, or nil if they pressed Esc.
func captureRegion() -> Data? {
    let path = NSTemporaryDirectory() + "snip-to-text-\(ProcessInfo.processInfo.processIdentifier).png"
    defer { try? FileManager.default.removeItem(atPath: path) }

    run("/usr/sbin/screencapture", ["-i", "-x", path])     // -i: select a region, -x: no sound
    guard FileManager.default.fileExists(atPath: path) else { return nil }

    // Scale big snips down. Small ones are left alone (`sips -Z` would scale them up).
    if let image = NSImageRep(contentsOfFile: path), max(image.pixelsWide, image.pixelsHigh) > maxImageSide {
        run("/usr/bin/sips", ["-Z", String(maxImageSide), path])
    }
    return (try? Data(contentsOf: URL(fileURLWithPath: path))) ?? Data()   // unreadable: Gemini reports it
}

/// Turns Gemini's reply into the text to show, and whether it is a successful transcription.
func parseReply(_ data: Data?, _ response: URLResponse?, _ error: Error?) -> (text: String, ok: Bool) {
    if let error { return ("Network error: \(error.localizedDescription)", false) }
    guard let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return ("Unexpected response from the API (HTTP \(status)).", false)
    }
    if let error = json["error"] as? [String: Any] {
        return ("API error: \(error["message"] as? String ?? "unknown")", false)
    }
    if let reason = (json["promptFeedback"] as? [String: Any])?["blockReason"] as? String {
        return ("Gemini declined this image (\(reason)).", false)
    }

    let candidate = (json["candidates"] as? [[String: Any]])?.first
    let parts = (candidate?["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
    let text = parts.compactMap { $0["text"] as? String }.joined()
        .trimmingCharacters(in: .whitespacesAndNewlines)
    if !text.isEmpty { return (text, true) }

    // No text: either the image had none, or Gemini stopped for a reason worth showing.
    let finishReason = candidate?["finishReason"] as? String ?? "STOP"
    return (finishReason == "STOP" ? "No text found in the snip." : "Gemini returned no text (\(finishReason)).", false)
}

/// Sends the image to Gemini. Calls `completion` on the main thread with the text to show and
/// whether it is a successful transcription.
func askGemini(_ image: Data, apiKey: String, completion: @escaping (String, Bool) -> Void) {
    let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")!
    var request = URLRequest(url: url, timeoutInterval: requestTimeout)
    request.httpMethod = "POST"
    request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
    request.setValue("application/json", forHTTPHeaderField: "content-type")

    let body: [String: Any] = ["contents": [["parts": [
        ["inline_data": ["mime_type": "image/png", "data": image.base64EncodedString()]],
        ["text": prompt],
    ]]]]
    request.httpBody = try? JSONSerialization.data(withJSONObject: body)

    URLSession.shared.dataTask(with: request) { data, response, error in
        let reply = parseReply(data, response, error)
        DispatchQueue.main.async { completion(reply.text, reply.ok) }
    }.resume()
}

/// The result window: just an editable text area. Its title says when the text has been copied.
final class ResultWindow: NSObject, NSWindowDelegate {
    let window: NSWindow
    let textView: NSTextView

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 440),
                          styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "Snip to Text"
        window.level = .floating                 // stay above other apps' windows while you paste
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 320, height: 200)

        // The text area fills the window. Editable so you can trim before copying.
        let scroll = NSTextView.scrollableTextView()
        window.contentView = scroll
        textView = scroll.documentView as! NSTextView
        super.init()

        textView.string = "Reading text…"
        textView.isRichText = false
        textView.allowsUndo = true
        textView.font = NSFont.systemFont(ofSize: 14)
        textView.textColor = .secondaryLabelColor
        textView.textContainerInset = NSSize(width: 14, height: 12)
        // Don't let autocorrect mangle code or other exact text while you edit.
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false

        window.delegate = self
        window.center()
        handleKeyboardShortcuts()
    }

    func show() {
        // Take focus from the app you were in, so Esc and Cmd+C reach this window straight away.
        // (Plain `activate()` doesn't do that: macOS lets the app in front keep focus.)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Shows the result. A successful transcription is copied straight away.
    func showResult(_ text: String, ok: Bool) {
        textView.string = text
        textView.textColor = ok ? .labelColor : .systemRed
        if ok {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            window.title = "Snip to Text — copied"
        }
        window.makeFirstResponder(textView)
    }

    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }

    /// This app has no menu bar, so the usual keyboard shortcuts are wired up by hand.
    private func handleKeyboardShortcuts() {
        let editActions: [String: Selector] = [
            "c": #selector(NSText.copy(_:)),
            "x": #selector(NSText.cut(_:)),
            "v": #selector(NSText.paste(_:)),
            "a": #selector(NSText.selectAll(_:)),
            "z": Selector(("undo:")),
        ]
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [unowned self] event in
            if event.keyCode == 53 { window.close(); return nil }                   // Esc
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags.contains(.command), let key = event.charactersIgnoringModifiers?.lowercased() else {
                return event
            }
            if key == "w" { window.close(); return nil }
            if key == "z" && flags.contains(.shift) {
                NSApp.sendAction(Selector(("redo:")), to: nil, from: nil); return nil
            }
            if let action = editActions[key] { NSApp.sendAction(action, to: nil, from: nil); return nil }
            return event
        }
    }
}

/// Reads the key, lets the user snip, shows the window, then fills it in when Gemini replies.
func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)     // no Dock icon
    let window = ResultWindow()

    let apiKey = readAPIKey()
    if apiKey.isEmpty {
        // Say so straight away rather than after the user has snipped.
        window.showResult("No Gemini API key found in Keychain (service: \(keychainService)).\n"
                          + "See the setup steps in the README.", ok: false)
    } else {
        guard let image = captureRegion() else { return }   // Esc pressed: nothing to do
        askGemini(image, apiKey: apiKey) { text, ok in window.showResult(text, ok: ok) }
    }

    window.show()
    app.run()
}

main()
