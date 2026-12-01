#Requires AutoHotkey v2.0
#SingleInstance Force
;@Ahk2Exe-SetMainIcon %A_ScriptDir%\rewrite.ico
;@Ahk2Exe-SetDescription Rewrite Setup
;@Ahk2Exe-SetProductName Rewrite

; ---------------------------------------------------------------
; Rewrite — Setup
; Compiled with Ahk2Exe; embeds rewrite.exe via FileInstall.
; Prompts for the Gemini API key, model and hotkey, installs to
; %LocalAppData%\Rewrite, optional auto-start, launches app.
; ---------------------------------------------------------------

#Include common.ahk

VERSION := "0.0.0-dev"  ; replaced with the tag version by the release workflow
loadedKey := ""         ; the key the model list was last loaded for

g := Gui("+AlwaysOnTop", APP_NAME " Setup")
g.SetFont("s10", "Segoe UI")
g.AddText(, "Rewrite selected text anywhere with one hotkey.")
g.AddText("xm y+12", "Gemini API key (get one free at aistudio.google.com/apikey):")
edKey := g.AddEdit("xm w360 Password")
edKey.OnEvent("LoseFocus", LoadModels)
g.AddText("xm y+10", "Model:")
ddModel := g.AddDropDownList("xm w360 Choose1", [DEFAULT_MODEL])
modelStatus := g.AddText("xm y+4 w360 cGray", "Enter your key to list the models it can use.")
g.AddText("xm y+10", "Rewrite hotkey:")
ddHotkey := g.AddDropDownList("xm w360 Choose1", HOTKEY_LABELS)
hkStatus := g.AddText("xm y+4 w360 cGray", "")
ddHotkey.OnEvent("Change", CheckHotkeyConflict)
CheckHotkeyConflict()
cbStart := g.AddCheckbox("xm y+12 Checked", "Start automatically when I log in")
btn := g.AddButton("xm y+16 w120 Default", "Install")
status := g.AddText("x+12 yp+4 w220", "")
btn.OnEvent("Click", DoInstall)
g.OnEvent("Close", (*) => ExitApp())
g.Show()

CheckHotkeyConflict(*) {
    global
    hkStatus.Value := IsHotkeyTaken(HOTKEYS[ddHotkey.Text])
        ? "⚠ This combo is already used by another application."
        : "✓ Available — no conflict detected."
}

; Load the models for the typed key. A successful load also proves the key works.
LoadModels(*) {
    global loadedKey
    key := Trim(edKey.Value)
    if (key != "" && key != loadedKey) {
        modelStatus.Value := "Loading models…"
        loadedKey := FillModels(ddModel, key, ddModel.Text) ? key : ""
        modelStatus.Value := loadedKey ? "" : "Could not load models with this key."
    }
    return key != "" && key = loadedKey
}

DoInstall(*) {
    global
    key := Trim(edKey.Value)
    if (key = "") {
        MsgBox("Please enter your Gemini API key.", APP_NAME " Setup", "Iconx")
        return
    }
    if IsHotkeyTaken(HOTKEYS[ddHotkey.Text]) {
        res := MsgBox("The hotkey " ddHotkey.Text " is already registered by another application.`n`n" APP_NAME " will intercept it while running, and the other app will stop receiving it.`n`nUse it anyway? (Choose No to pick a different hotkey.)", "Hotkey conflict", "YesNo Icon!")
        if (res = "No")
            return
    }
    status.Value := "Validating key…"
    btn.Enabled := false
    if !LoadModels() {
        res := MsgBox("The API key could not be validated (its model list did not load).`n`nInstall anyway?", APP_NAME " Setup", "YesNo Icon!")
        if (res = "No") {
            status.Value := ""
            btn.Enabled := true
            return
        }
    }
    status.Value := "Installing…"
    try {
        DirCreate(INSTALL_DIR)
        ; Stop a running instance so the exe can be overwritten
        try RunWait('taskkill /f /im rewrite.exe', , "Hide")
        Sleep(500)          ; let Windows release the killed exe's file locks
        RemoveOldInstall()  ; an install from before the rename to "Rewrite"
        FileInstall("rewrite.exe", INSTALL_DIR "\rewrite.exe", 1)
        IniWrite(key, INSTALL_DIR "\config.ini", "Gemini", "ApiKey")
        IniWrite(ddModel.Text, INSTALL_DIR "\config.ini", "Gemini", "Model")
        IniWrite(HOTKEYS[ddHotkey.Text], INSTALL_DIR "\config.ini", "Gemini", "Hotkey")

        if cbStart.Value
            FileCreateShortcut(INSTALL_DIR "\rewrite.exe", STARTUP_LNK, INSTALL_DIR)
        else if FileExist(STARTUP_LNK)
            FileDelete(STARTUP_LNK)

        ; Register in Control Panel / Settings > Apps (per-user, no admin needed)
        RegWrite(APP_NAME, "REG_SZ", UNINST_REG, "DisplayName")
        RegWrite(VERSION, "REG_SZ", UNINST_REG, "DisplayVersion")
        RegWrite("sanjeevnode", "REG_SZ", UNINST_REG, "Publisher")
        RegWrite(INSTALL_DIR, "REG_SZ", UNINST_REG, "InstallLocation")
        RegWrite(INSTALL_DIR "\rewrite.exe", "REG_SZ", UNINST_REG, "DisplayIcon")
        RegWrite('"' INSTALL_DIR '\rewrite.exe" /uninstall', "REG_SZ", UNINST_REG, "UninstallString")
        RegWrite("https://github.com/sanjeevnode/win_rewrite_app", "REG_SZ", UNINST_REG, "URLInfoAbout")
        RegWrite(1, "REG_DWORD", UNINST_REG, "NoModify")
        RegWrite(1, "REG_DWORD", UNINST_REG, "NoRepair")
        RegWrite(1300, "REG_DWORD", UNINST_REG, "EstimatedSize")  ; KB

        Run(INSTALL_DIR "\rewrite.exe", INSTALL_DIR)
    } catch Error as e {
        MsgBox("Install failed: " e.Message, APP_NAME " Setup", "Iconx")
        btn.Enabled := true
        status.Value := ""
        return
    }
    MsgBox("Installed and running!`n`nSelect text anywhere and press " ddHotkey.Text ".`n`nInstalled to: " INSTALL_DIR, APP_NAME " Setup", "Iconi")
    ExitApp()
}
