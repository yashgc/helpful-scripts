# Helpful Scripts

A collection of helpful scripts for everyday productivity.

## Scripts

### snip-to-text — Turn Any Part of the Screen into Text

Snip any part of the screen and get its text, ready to paste. Gemini reads the snip and keeps line breaks, lists and indentation, with tables as Markdown.

**Platform:** macOS

**Setup:**

1. Get a Gemini API key and save it to your Keychain (paste the key when asked):
   ```bash
   security add-generic-password -a "$USER" -s snip-to-text-gemini-api-key -w
   ```
2. From this repo's folder, build it (and rebuild after pulling changes):
   ```bash
   mkdir -p ~/bin && swiftc -O scripts/SnipToText.swift -o ~/bin/snip-to-text
   ```
3. Bind it to a keyboard shortcut with the Shortcuts app:
   - Create a shortcut (e.g. "Snip to Text") with a single **Run Shell Script** action containing `~/bin/snip-to-text`.
   - In the shortcut's details (ⓘ in the editor's sidebar), click **Add Keyboard Shortcut** and press your keys. Cmd+Shift+2 works well: macOS doesn't use it, and it sits next to the screenshot shortcuts (Cmd+Shift+3, 4 and 5).
   - If Shortcuts refuses to run the script, turn on **Allow Running Scripts** in Shortcuts → Settings → Advanced.
4. If macOS asks for Screen Recording permission the first time, allow it (System Settings → Privacy & Security → Screen & System Audio Recording).

**Usage:** Press your shortcut and drag over the text you want, as with Cmd+Shift+4 (Esc cancels). A second or two later the text appears in an editable window, already copied. The window stays on top while you paste elsewhere; Esc closes it.

**[Source](scripts/SnipToText.swift)**
