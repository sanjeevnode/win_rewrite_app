# Rewrite

Select text in **any** app, press a hotkey, and the Gemini API rewrites the
selection in plain English and pastes it back in place. The prompt follows
ASD-STE100 Simplified Technical English: short sentences, active voice,
common words, no fluff. Your original clipboard is restored after each
rewrite.

| Platform | Implementation | Get it |
|----------|----------------|--------|
| **Windows** | AutoHotkey v2 (compiled, no dependencies), source in [windows/](windows/) | `RewriteSetup.exe` from the [latest release](https://github.com/sanjeevnode/win_rewrite_app/releases/latest) — see below |
| **macOS** | [Hammerspoon](https://www.hammerspoon.org/) (Lua) | One-line Terminal install (see [macos/README.md](macos/README.md)); DMG also available but needs a quarantine workaround (unsigned) |
| **Linux (X11)** | bash + xdotool/xclip | `rewrite-linux.tar.gz` from the release, or [linux/](linux/) — see [linux/README.md](linux/README.md) |

The rest of this README covers the **Windows** version. It runs silently in
the system tray with the default hotkey **Ctrl + Win + Alt + C**.

## Install (recommended)

1. Download **RewriteSetup.exe** from the
   [latest release](https://github.com/sanjeevnode/win_rewrite_app/releases/latest).
2. Run it. Enter your Gemini API key (free at
   https://aistudio.google.com/apikey), pick a model and rewrite
   hotkey, and choose whether to start on login. The installer checks the
   chosen hotkey for conflicts with other applications live, and warns
   before installing over a conflicting combo. The model list loads live
   from your API key, so it always shows every text model that key can use.
3. Done — the tool installs to `%LocalAppData%\Rewrite` and starts
   immediately. No AutoHotkey installation required.

To change the API key, model, or hotkey later, **click the tray icon** —
a Settings window opens and loads the current model list for your key. The tray right-click menu also offers
**Restart**, **Uninstall**, and **Exit**.

## Uninstall

Either of:
- **Settings > Apps > Installed apps** (or Control Panel > Programs) →
  **Rewrite** → Uninstall, or
- right-click the tray icon → **Uninstall**.

Both stop the app and remove the installed files, settings, startup
shortcut, and the Apps entry.

## Setup from source (alternative)

1. Install [AutoHotkey v2](https://www.autohotkey.com/).
2. In [windows/](windows/), copy `config.example.ini` to `config.ini` and
   set your Gemini API key and preferred model:
   ```ini
   [Gemini]
   ApiKey=YOUR_API_KEY_HERE
   Model=gemini-3.1-flash-lite
   Hotkey=^#!c   ; ^ = Ctrl, ! = Alt, + = Shift, # = Win
   ```
   If the configured hotkey is invalid, the script falls back to
   Ctrl+Win+Alt+C and tells you. If another app has registered the same
   combo system-wide, you get a tray warning at startup (Rewrite
   intercepts the combo while it runs).
3. Double-click `rewrite.ahk` to run it. Keep `common.ahk` and
   `rewrite.ico` in the same folder.

## Usage

1. Highlight text in any app (Notepad, browser, Word, Slack, VS Code…).
2. Press **Ctrl + Win + Alt + C**.
3. The selection is replaced with the rewritten text within a few seconds.
   A tray notification shows success ("Rewritten ✓") or the error reason.

The API key is re-read from `config.ini` on every hotkey press, so you can
swap keys without restarting the script.

## Start

- Double-click `rewrite.ahk` — it starts silently with only a tray icon
  (a purple pencil icon, possibly behind the `^` tray overflow arrow).
- Running it again while already active simply restarts it; duplicates are
  prevented (`#SingleInstance Force`).

## Stop

- Right-click the tray icon → **Exit**.
- To disable temporarily without exiting, use **Suspend Hotkeys** or
  **Pause Script** in the same tray menu.
- After editing the script, use **Reload Script** from the tray menu.

## Auto-start on login

By default the tool does **not** survive a reboot. To start it automatically
at every login:

1. Press `Win + R`, type `shell:startup`, press Enter.
2. Place a shortcut to `rewrite.ahk` in the folder that opens.

To undo auto-start, delete that shortcut.

## Releases / versioning

GitHub Actions builds a release on every push to `master` that changes
`windows/`, `macos/`, `linux/` or the workflow. It compiles `rewrite.exe`
and `RewriteSetup.exe` with Ahk2Exe, tags the release
`v1.4.<run number>`, and publishes it with generated notes. Only
`RewriteSetup.exe` is published for Windows. It contains `rewrite.exe`, so
every Windows user gets a real install that Uninstall can remove.

## Known limitations

- Won't work in elevated/admin windows (AutoHotkey can't send keys to them
  unless the script itself runs as admin).
- Only works in apps that support standard Ctrl+C / Ctrl+V.
- If nothing is selected, you get a "No text selected" notification and
  nothing is changed.
