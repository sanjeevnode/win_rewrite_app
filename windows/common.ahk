; Shared by rewrite.ahk and installer.ahk (Ahk2Exe inlines #Include at compile time)

APP_NAME := "Rewrite"
INSTALL_DIR := EnvGet("LOCALAPPDATA") "\Rewrite"
UNINST_REG := "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\Rewrite"
STARTUP_LNK := A_Startup "\Rewrite.lnk"
; Names used before the rename to "Rewrite". RemoveOldInstall() deletes them.
OLD_INSTALL_DIR := EnvGet("LOCALAPPDATA") "\GeminiRewrite"
OLD_UNINST_REG := "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\GeminiRewrite"
OLD_STARTUP_LNK := A_Startup "\Gemini Rewrite.lnk"
API_BASE := "https://generativelanguage.googleapis.com/v1beta/models"
DEFAULT_MODEL := "gemini-3.1-flash-lite"
; Friendly label -> AHK hotkey syntax
HOTKEYS := Map(
    "Ctrl + Win + Alt + C", "^#!c",
    "Ctrl + Alt + R",       "^!r",
    "Ctrl + Shift + Q",     "^+q",
    "Win + Shift + Z",      "#+z",
    "Ctrl + Alt + Space",   "^!Space")
HOTKEY_LABELS := ["Ctrl + Win + Alt + C", "Ctrl + Alt + R", "Ctrl + Shift + Q", "Win + Shift + Z", "Ctrl + Alt + Space"]

; Delete a startup shortcut and the enable/disable record Windows keeps for it
DeleteStartupShortcut(lnk) {
    try FileDelete(lnk)
    SplitPath(lnk, &name)
    try RegDelete("HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder", name)
}

; Delete what an install from before the rename left: folder, Apps entry, startup shortcut.
; Call it only after rewrite.exe is stopped, or the folder stays locked.
RemoveOldInstall() {
    DeleteStartupShortcut(OLD_STARTUP_LNK)
    try RegDeleteKey(OLD_UNINST_REG)
    try DirDelete(OLD_INSTALL_DIR, true)
}

; Probe via Win32 RegisterHotKey: failure means another app owns the combo.
IsHotkeyTaken(hk) {
    mods := 0
    key := hk
    while InStr("^!+#", SubStr(key, 1, 1)) {
        c := SubStr(key, 1, 1)
        mods |= (c = "^") ? 0x2 : (c = "!") ? 0x1 : (c = "+") ? 0x4 : 0x8
        key := SubStr(key, 2)
    }
    vk := GetKeyVK(key)
    if (!vk || !mods)
        return false
    if DllCall("RegisterHotKey", "ptr", 0, "int", 0xB33F, "uint", mods, "uint", vk) {
        DllCall("UnregisterHotKey", "ptr", 0, "int", 0xB33F)
        return false
    }
    return true
}

; Sorted ids of the text models this API key can call. Throws on network or HTTP error.
ListModels(key) {
    whr := ComObject("WinHttp.WinHttpRequest.5.1")
    whr.SetTimeouts(10000, 10000, 10000, 10000)
    whr.Open("GET", API_BASE "?pageSize=1000", false)
    whr.SetRequestHeader("x-goog-api-key", key)
    whr.Send()
    if (whr.Status != 200)
        throw Error("HTTP " whr.Status)
    ids := ""
    ; Each model object has exactly one "name" key, so split there and inspect each chunk.
    ; ponytail: name filter is a heuristic, a new non-text family may slip in (it fails with an API error, nothing breaks)
    for chunk in StrSplit(whr.ResponseText, '"name"')
        if RegExMatch(chunk, '^\s*:\s*"models/((?:gemini|gemma)-[^"]+)"', &m)
            && InStr(chunk, '"generateContent"')
            && !RegExMatch(m[1], "tts|image|banana|transcribe|robotics|computer-use|customtools")
            ids .= m[1] "`n"
    if (ids = "")
        throw Error("No text models available for this key.")
    return StrSplit(Sort(RTrim(ids, "`n"), "U"), "`n")
}

; Fill a model DropDownList from the API. Selects `want`, else DEFAULT_MODEL, else the first.
; Returns false (list unchanged) when the models could not be loaded.
FillModels(dd, key, want) {
    if (key = "")
        return false
    try models := ListModels(key)
    catch
        return false
    pick := 0, def := 1
    for i, m in models {
        if (m = want)
            pick := i
        if (m = DEFAULT_MODEL)
            def := i
    }
    dd.Delete()
    dd.Add(models)
    dd.Choose(pick || def)
    return true
}
