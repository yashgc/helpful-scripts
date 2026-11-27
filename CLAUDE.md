# Helpful Scripts

## Project Structure

```
helpful-scripts/
├── scripts/
│   └── <script-name>.sh     # Fully commented source (or .swift, .py, … for other languages)
├── CLAUDE.md
└── README.md
```

## Conventions

- Each script is a single, self-contained file directly in `scripts/`.
- The file name is short and descriptive, and clearly conveys what the script does.
- Shell, Python and other languages: name the file in that language's usual style (e.g. `<script-name>.sh`, `script_name.py`). For scripts that run on macOS or Linux, start the file with a shebang and make it executable (`chmod +x`).
- Swift (macOS): name the file in PascalCase (e.g. `ScriptName.swift`) and use top-level code (no `@main`). Compile it into `~/bin/` under the kebab-case form of that name: `mkdir -p ~/bin && swiftc -O scripts/ScriptName.swift -o ~/bin/script-name`. Put this exact command in the file's header comment and in its README setup steps.

## Adding a New Script

1. Create `scripts/<file>` with fully commented code.
2. For Swift, compile it with its build command and make sure it compiles with no warnings.
3. Add a section to `README.md` following the same structure as existing entries: what it does, platform, setup, usage, and a link to the source. Do not duplicate the code inline.

## Code Style

- Start each file with a header comment saying what the script does, how to build or install it, and how to trigger it.
- Declare settings (model names, timeouts, sizes, names of stored secrets) as constants at the top of the file, before any helpers or logic, so they're easy to find and tweak. In Swift these are `let` constants in `lowerCamelCase`.
- Short, linear scripts (e.g. a simple `.sh`) can just run top to bottom. When a script is split into functions, define each one before the code that uses it.
- Add clear, concise comments explaining the purpose of each logical block.
- Keep secrets (API keys, tokens) out of the code. Store them in the platform's credential store and document how to add them in the README. On macOS that's the Keychain: read with `/usr/bin/security find-generic-password -s <service> -w`, add with `security add-generic-password`.
- Handle failures gracefully: show the user a clear message (in the script's window or its output) rather than crashing or failing silently. Cancelling (e.g. pressing Esc) exits quietly.

## Commits

- Commit messages are a single short title line (e.g. `Add helpful-script script`). Add a short description (a sentence or two) only when the title doesn't make clear *why* the change was made.
