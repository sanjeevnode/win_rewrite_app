#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent
;@Ahk2Exe-SetMainIcon %A_ScriptDir%\rewrite.ico
;@Ahk2Exe-SetDescription Rewrite
;@Ahk2Exe-SetProductName Rewrite

; ---------------------------------------------------------------
; Rewrite: select text anywhere, press the hotkey, and Gemini
; rewrites it in plain English (ASD-STE100 style) in place.
; ---------------------------------------------------------------

#Include common.ahk

CONFIG_FILE := A_ScriptDir "\config.ini"
DEFAULT_HOTKEY := "^#!c"  ; Ctrl+Win+Alt+C
HTTP_TIMEOUT_S := 15
CURRENT_HOTKEY := ""
; Keep in sync with macos/rewrite.lua and linux/rewrite.sh
REWRITE_PROMPT := "
(
Rewrite the text below in plain, natural English. Follow the ASD-STE100 Simplified Technical English rules:
- Use short sentences (20 words or fewer). Put one idea in each sentence.
- Use the active voice and simple verb tenses.
- Use common, simple words. Use the same word for the same thing every time.
- Do not use phrasal verbs, idioms, jargon, or semicolons.
- Remove fluff: filler words, repetition, and marketing words.
- Correct the grammar, spelling, and punctuation.
Keep the original meaning and every fact, name, number, and condition. Keep hedges such as may, might, and could. Do not add information.
Keep the paragraphs, line breaks, and lists of the original. Do not put each sentence on a new line.
Return only the rewritten text. Do not add comments, quotation marks, or markdown.
)"

if (A_Args.Length && A_Args[1] = "/uninstall") {
    DoUninstall()
    ExitApp
}

if !A_IsCompiled
    TraySetIcon(A_ScriptDir "\rewrite.ico")  ; the compiled exe uses its embedded icon

; --- Tray menu: Settings / Restart / Uninstall / Exit ---
A_TrayMenu.Delete()
A_TrayMenu.Add("Settings…", ShowSettings)
A_TrayMenu.Add("Restart", (*) => Reload())
A_TrayMenu.Add()
A_TrayMenu.Add("Uninstall", TrayUninstall)
A_TrayMenu.Add("Exit", (*) => ExitApp())
A_TrayMenu.Default := "Settings…"
OnMessage(0x404, TrayClick)  ; single left-click on tray icon opens Settings

TrayClick(wParam, lParam, *) {
    if (lParam = 0x202)  ; WM_LBUTTONUP
        SetTimer(() => ShowSettings(), -50)
}

RegisterRewriteHotkey()

; --- Settings window ---
ShowSettings(*) {
    global
    static sg := ""
    if (sg is Gui) {
        sg.Show()
        return
    }
    sg := Gui("+AlwaysOnTop", APP_NAME " — Settings")
    sg.SetFont("s10", "Segoe UI")
    sg.AddText(, "Gemini API key:")
    edKey := sg.AddEdit("xm w340", ReadApiKey())
    sg.AddText("xm y+10", "Model (loaded from your API key):")
    curModel := ReadModel()
    ddModel := sg.AddDropDownList("xm w340 Choose1", [curModel])
    sg.AddText("xm y+10", "Hotkey:")
    hkList := HOTKEY_LABELS.Clone()
    idx := 0
    for i, lbl in hkList
        if (HOTKEYS[lbl] = CURRENT_HOTKEY)
            idx := i
    if !idx {
        hkList.Push(HotkeyToText(CURRENT_HOTKEY)), idx := hkList.Length
    }
    ddHotkey := sg.AddDropDownList("xm w340 Choose" idx, hkList)
    btnSave := sg.AddButton("xm y+16 w100 Default", "Save")
    btnCancel := sg.AddButton("x+10 w100", "Cancel")
    btnSave.OnEvent("Click", SaveSettings)
    btnCancel.OnEvent("Click", (*) => CloseSettings())
    sg.OnEvent("Close", (*) => CloseSettings())
    sg.Show()
    ; Replace the single entry with every model the key can use (kept as-is if loading fails)
    FillModels(ddModel, ReadApiKey(), curModel)
    edKey.OnEvent("LoseFocus", (*) => FillModels(ddModel, Trim(edKey.Value), ddModel.Text))

    SaveSettings(*) {
        k := Trim(edKey.Value)
        if (k = "") {
            MsgBox("API key cannot be empty.", APP_NAME, "Iconx")
            return
        }
        IniWrite(k, CONFIG_FILE, "Gemini", "ApiKey")
        IniWrite(ddModel.Text, CONFIG_FILE, "Gemini", "Model")
        hk := HOTKEYS.Has(ddHotkey.Text) ? HOTKEYS[ddHotkey.Text] : CURRENT_HOTKEY
        IniWrite(hk, CONFIG_FILE, "Gemini", "Hotkey")
        RegisterRewriteHotkey()
        CloseSettings()
        Notify("Settings saved ✓")
    }
    CloseSettings() {
        sg.Destroy()
        sg := ""
    }
}

TrayUninstall(*) {
    res := MsgBox("Uninstall " APP_NAME "?`n`nThis removes the app, its settings, the startup shortcut, and the Control Panel entry.", APP_NAME, "YesNo Icon?")
    if (res = "Yes")
        DoUninstall()
}

DoUninstall() {
    ; Kill any other running instance of the app (not this process)
    myPid := DllCall("GetCurrentProcessId")
    try RunWait('taskkill /f /im rewrite.exe /fi "PID ne ' myPid '"', , "Hide")
    ; Remove the startup shortcut, the Control Panel entry, and any pre-rename install
    DeleteStartupShortcut(STARTUP_LNK)
    try RegDeleteKey(UNINST_REG)
    RemoveOldInstall()
    ; Delete the install folder after this process exits (an exe can't delete itself
    ; while running). Always INSTALL_DIR, never A_ScriptDir: a copy of rewrite.exe
    ; run from Downloads must not delete the Downloads folder.
    ; Start cmd in A_Temp: by default it inherits this script's working directory
    ; (INSTALL_DIR), and Windows cannot remove a folder that is a current directory,
    ; so rd deleted the files but left an empty folder.
    if DirExist(INSTALL_DIR)
        Run(A_ComSpec ' /c timeout /t 2 /nobreak >nul & rd /s /q "' INSTALL_DIR '"', A_Temp, "Hide")
    ExitApp
}

ReadModel() {
    m := Trim(IniRead(CONFIG_FILE, "Gemini", "Model", DEFAULT_MODEL))
    return m = "" ? DEFAULT_MODEL : m
}

; Read API key at startup (re-read on each use too, so key swaps work live)
if (ReadApiKey() = "")
    Notify("No API key found. Click the tray icon to add it.", "warn")

ReadApiKey() {
    key := Trim(IniRead(CONFIG_FILE, "Gemini", "ApiKey", ""))
    if (key = "" || key = "YOUR_API_KEY_HERE")
        return ""
    return key
}

Notify(msg, kind := "info") {
    opts := kind = "error" ? 3 : kind = "warn" ? 2 : 1
    TrayTip(msg, APP_NAME, opts + 16)  ; +16 = don't play sound
}

RegisterRewriteHotkey() {
    global CURRENT_HOTKEY
    hk := Trim(IniRead(CONFIG_FILE, "Gemini", "Hotkey", DEFAULT_HOTKEY))
    if (hk = "")
        hk := DEFAULT_HOTKEY
    if (CURRENT_HOTKEY != "" && CURRENT_HOTKEY != hk)
        try Hotkey(CURRENT_HOTKEY, "Off")
    try {
        Hotkey(hk, (*) => RewriteSelection())
    } catch {
        Notify("Invalid hotkey '" hk "' in config.ini — using default Ctrl+Win+Alt+C.", "warn")
        hk := DEFAULT_HOTKEY
        Hotkey(hk, (*) => RewriteSelection())
    }
    ; Conflict check: is this combo already registered system-wide by another app?
    if IsHotkeyTaken(hk)
        Notify("Note: " HotkeyToText(hk) " is also registered by another application. " APP_NAME " will intercept it while running.", "warn")
    CURRENT_HOTKEY := hk
    A_IconTip := APP_NAME " (" HotkeyToText(hk) ")"
}

HotkeyToText(hk) {
    out := ""
    key := hk
    while InStr("^!+#", SubStr(key, 1, 1)) {
        c := SubStr(key, 1, 1)
        out .= (c = "^") ? "Ctrl+" : (c = "!") ? "Alt+" : (c = "+") ? "Shift+" : "Win+"
        key := SubStr(key, 2)
    }
    return out StrUpper(key)
}

RewriteSelection(*) {
    apiKey := ReadApiKey()
    if (apiKey = "") {
        Notify("Missing API key. Click the tray icon to add your Gemini API key.", "warn")
        return
    }

    ; 1. Save current clipboard (full, all formats)
    savedClip := ClipboardAll()

    ; 2. Copy the current selection
    A_Clipboard := ""
    Send("^c")
    if !ClipWait(1.5) {
        A_Clipboard := savedClip
        Notify("No text selected.", "warn")
        return
    }

    text := A_Clipboard
    if (Trim(text) = "") {
        A_Clipboard := savedClip
        Notify("Clipboard doesn't contain text.", "warn")
        return
    }

    Notify("Rewriting…")

    try {
        rewritten := CallGemini(apiKey, text)
    } catch Error as e {
        A_Clipboard := savedClip
        Notify(e.Message, "error")
        return
    }

    rewritten := Sanitize(rewritten)
    if (rewritten = "") {
        A_Clipboard := savedClip
        Notify("Empty response from Gemini.", "error")
        return
    }

    ; 3. Paste the rewritten text over the selection
    A_Clipboard := rewritten
    if !ClipWait(1.5) {
        A_Clipboard := savedClip
        Notify("Failed to set clipboard.", "error")
        return
    }
    Send("^v")

    ; 4. Restore original clipboard after paste completes
    SetTimer(() => (A_Clipboard := savedClip), -600)
    Notify("Rewritten ✓")
}

CallGemini(apiKey, text) {
    static noThinking := Map()  ; models that reject thinkingBudget 0 (newer ones accept only thinkingLevel)
    model := ReadModel()
    req := '{"contents":[{"parts":[{"text":' JsonStr(REWRITE_PROMPT "`n`nText:`n" text) '}]}]'
    if !noThinking.Has(model) {
        whr := GeminiPost(apiKey, model, req ',"generationConfig":{"thinkingConfig":{"thinkingBudget":0}}}')
        ; A 400 that is not a key error means the model rejects the budget: remember it, retry without
        if (whr.Status = 400 && !InStr(whr.ResponseText, "API_KEY_INVALID"))
            noThinking[model] := true
    }
    if noThinking.Has(model)
        whr := GeminiPost(apiKey, model, req "}")

    status := whr.Status
    resp := whr.ResponseText
    if (status = 401 || status = 403 || InStr(resp, "API_KEY_INVALID"))
        throw Error("Invalid API key (HTTP " status "). Check Settings.")
    if (status = 429)
        throw Error("Quota or rate limit hit for " model " (HTTP 429). Wait, or pick another model in Settings.")
    if (status != 200)
        throw Error("Gemini API error (HTTP " status "): " SubStr(ExtractText(resp, "message"), 1, 150))

    out := ExtractText(resp)
    if (out = "")
        throw Error("Couldn't parse Gemini response.")
    return out
}

GeminiPost(apiKey, model, body) {
    whr := ComObject("WinHttp.WinHttpRequest.5.1")
    t := HTTP_TIMEOUT_S * 1000
    whr.SetTimeouts(t, t, t, t)
    try {
        whr.Open("POST", API_BASE "/" model ":generateContent", false)
        whr.SetRequestHeader("Content-Type", "application/json")
        whr.SetRequestHeader("x-goog-api-key", apiKey)
        whr.Send(body)
    } catch Error as e {
        throw Error("Network error or timeout — check your internet connection. (" e.Message ")")
    }
    return whr
}

; Minimal JSON string encoder
JsonStr(s) {
    s := StrReplace(s, "\", "\\")
    s := StrReplace(s, '"', '\"')
    s := StrReplace(s, "`r", "\r")
    s := StrReplace(s, "`n", "\n")
    s := StrReplace(s, "`t", "\t")
    out := ""
    Loop Parse s {
        c := Ord(A_LoopField)
        out .= (c < 0x20) ? Format("\u{:04x}", c) : A_LoopField
    }
    return '"' out '"'
}

; Extract the first string value of `key` from a JSON response, then JSON-unescape it.
; "text" holds the rewrite in a 200 reply; "message" holds the reason in an error reply.
ExtractText(json, key := "text") {
    pos := RegExMatch(json, 's)"' key '"\s*:\s*"((?:[^"\\]|\\.)*)"', &m)
    if !pos
        return ""
    s := m[1]
    out := ""
    i := 1
    len := StrLen(s)
    while (i <= len) {
        ch := SubStr(s, i, 1)
        if (ch = "\" && i < len) {
            nxt := SubStr(s, i + 1, 1)
            switch nxt {
                case "n": out .= "`n", i += 2
                case "r": out .= "`r", i += 2
                case "t": out .= "`t", i += 2
                case '"': out .= '"', i += 2
                case "\": out .= "\", i += 2
                case "/": out .= "/", i += 2
                case "b": out .= Chr(8), i += 2
                case "f": out .= Chr(12), i += 2
                case "u":
                    hex := SubStr(s, i + 2, 4)
                    out .= Chr("0x" hex), i += 6
                default: out .= nxt, i += 2
            }
        } else {
            out .= ch
            i += 1
        }
    }
    return out
}

; Defensive cleanup: strip markdown code fences and wrapping quotes
Sanitize(s) {
    s := Trim(s, " `t`r`n")
    ; strip ```lang ... ``` fences
    if RegExMatch(s, 's)^\x60{3}[a-zA-Z]*\R(.*?)\R?\x60{3}$', &m)
        s := Trim(m[1], " `t`r`n")
    ; strip one pair of wrapping quotes
    if (StrLen(s) >= 2) {
        first := SubStr(s, 1, 1), last := SubStr(s, -1)
        if ((first = '"' && last = '"') || (first = "'" && last = "'")
            || (first = Chr(0x201C) && last = Chr(0x201D)))
            s := Trim(SubStr(s, 2, StrLen(s) - 2), " `t`r`n")
    }
    return s
}
