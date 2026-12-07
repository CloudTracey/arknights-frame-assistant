; == 按键绑定 ==
class KeyBinder {
    ; 按键绑定状态
    static ModifyHook := InputHook("L0")
    static LastEditObject := ""
    static OriginalValue := ""
    static WaitingModify := false
    static ReleaseKey := ""

    ; 创建Hook
    static CreateHook() {
        ; 创建HookA
        this.ReleaseKey :=  ""
        this.ModifyHook := InputHook("L0")
        this.ModifyHook.VisibleNonText := false
        this.ModifyHook.KeyOpt("{All}", "E")
        this.ModifyHook.KeyOpt("{LCtrl}{RCtrl}{LAlt}{RAlt}{LShift}{RShift}", "-E +N")
        this.ModifyHook.OnKeyUp := (ih, vk, sc) => this.OnKeyUp(ih, vk, sc)
        this.ModifyHook.OnEnd := (ih) => this.EndChange(ih, ih.EndMods . this.ReleaseKey . ih.EndKey)
        this.ModifyHook.Start()
        ; 录制会话开始：注册鼠标/滚轮录制热键
        this.StartRecordHotkeys()
    }
    ; 释放Hook
    static StopHook(focusCancel := true) {
        this.ModifyHook.OnEnd := ""
        this.ModifyHook.OnKeyUp := ""
        if(this.ModifyHook.InProgress) {
            this.ModifyHook.Stop()
            if focusCancel
                EventBus.Publish("KeyBindFocusCancel")
        }
        this.StopRecordHotkeys()
    }

    ; 调整焦点或重绘时恢复旧值。传入控件时只撤销该控件的录制。
    static CancelRecording(ctrl?, focusCancel := false) {
        if !IsObject(this.LastEditObject) || (IsSet(ctrl) && ctrl != this.LastEditObject)
            return
        try this.LastEditObject.Value := this.OriginalValue
        this.LastEditObject := ""
        this.WaitingModify := false
        this.ReleaseKey := ""
        this.StopHook(focusCancel)
    }

    ; 处理指定按键释放
    static OnKeyUp(ih, vk, sc) {
        if ih != KeyBinder.ModifyHook || !KeyBinder.WaitingModify
            return
        KeyBinder.ReleaseKey := GetKeyName(Format("vk{:x}sc{:x}", vk, sc))
        KeyBinder.ReleaseKey := RegExReplace(KeyBinder.ReleaseKey, "i)^L", "<")
        KeyBinder.ReleaseKey := RegExReplace(KeyBinder.ReleaseKey, "i)^R", ">")
        KeyBinder.ReleaseKey := RegExReplace(KeyBinder.ReleaseKey, "i)CONTROL$", "^")
        KeyBinder.ReleaseKey := RegExReplace(KeyBinder.ReleaseKey, "i)ALT$", "!")
        KeyBinder.ReleaseKey := RegExReplace(KeyBinder.ReleaseKey, "i)SHIFT$", "+")
        KeyBinder.ModifyHook.Stop()
    }

    ; 处理设置保存前事件
    static HandleSettingsSaveStarting(*) {
        KeyBinder.CancelRecording()
    }

    ; 改绑按键
    static EndChange(ih, Newkey) {
        if ih != KeyBinder.ModifyHook || !IsObject(KeyBinder.LastEditObject)
            return
        ctrl := KeyBinder.LastEditObject
        virtualNewkey := KeyFormat.VirtualNewkeyFormat(Newkey)        ; 在GUI上显示的键值
        realNewkey := KeyFormat.RealNewkeyFormat(Newkey)              ; 触发热键的实际键值
        ; 若没有输入按键
        if(Newkey == "") {
            if(KeyBinder.WaitingModify == true)
                return
            if(KeyBinder.ModifyHook.InProgress) {
                KeyBinder.ModifyHook.Stop()
            }
            KeyBinder.WaitingModify := false
            KeyBinder.StopRecordHotkeys()  ; 录制会话结束（该路径不经过 StopHook）
            EventBus.Publish("KeyBindFocusCancel")
            return
        }
        ; 若有输入按键且不是鼠标左键
        if(Newkey != "") {
            pureNewkey := RegExReplace(Newkey, "^[~*$!^+#&<>()]+")
            if(pureNewkey == "LWin" OR pureNewkey == "RWin") {
                ctrl.Value := KeyBinder.OriginalValue
            } else {
                if(pureNewkey == "Backspace" || pureNewkey == "Delete")
                    realNewkey := "", virtualNewkey := ""
                Logger.Info("KeyBind", "改键：" ctrl.Name " → " realNewkey)
                ctrl.Value := virtualNewkey
                if(ctrl.Name == "SwitchHotkey")
                    Config.SetCustom(ctrl.Name, realNewkey)
                else if RegExMatch(ctrl.Name, "^WindowSlot([12])Key$", &slot)
                    WindowShortcutEditor.RecordKey(Integer(slot[1]), realNewkey)
                else if RegExMatch(ctrl.Name, "^CustomHotkey(\d+)Key$", &cmKey)
                    Config.SetCustomHotkeyField(Integer(cmKey[1]), "Key", realNewkey)
                else
                    Config.SetHotkey(ctrl.Name, realNewkey)
                KeyBinder.NotifyBindingChanged(ctrl.Name)
            }
        }
        KeyBinder.LastEditObject := ""
        KeyBinder.WaitingModify := false
        KeyBinder.ReleaseKey :=  ""
        KeyBinder.StopHook()
        EventBus.Publish("KeyBindFocusCancel")
    }

    ; 通知 GUI 重新计算热键冲突，并更新修改状态。
    static NotifyBindingChanged(controlName) {
        GuiManager.TrackChange(controlName)
        EventBus.Publish("HotkeyBindingsChanged")
    }

    ; 启动按键绑定
    static Start() {
        OnMessage(0x0201, WM_LBUTTONDOWN)
        EventBus.Subscribe("SettingsSaveStarting", KeyBinder.HandleSettingsSaveStarting)
    }

    ; 鼠标录制热键注册状态
    static _RecordHotkeysOn := false
    static _RecordGate := (*) => KeyBinder.WaitingModify

    ; 录制会话开始
    static StartRecordHotkeys() {
        if (this._RecordHotkeysOn)
            return
        HotIf(this._RecordGate)
        Hotkey("*RButton", KeyBinder.HandleModifyMouseHotkey.Bind(KeyBinder), "On")
        Hotkey("*MButton", KeyBinder.HandleModifyMouseHotkey.Bind(KeyBinder), "On")
        Hotkey("*XButton1", KeyBinder.HandleModifyMouseHotkey.Bind(KeyBinder), "On")
        Hotkey("*XButton2", KeyBinder.HandleModifyMouseHotkey.Bind(KeyBinder), "On")
        Hotkey("*WheelUp", KeyBinder.HandleModifyMouseHotkey.Bind(KeyBinder), "On")
        Hotkey("*WheelDown", KeyBinder.HandleModifyMouseHotkey.Bind(KeyBinder), "On")
        Hotkey("~LAlt", KeyBinder.HandleModifyAlt.Bind(KeyBinder), "On")
        Hotkey("~RAlt", KeyBinder.HandleModifyAlt.Bind(KeyBinder), "On")
        HotIf
        this._RecordHotkeysOn := true
    }

    ; 录制会话结束：注销录制热键（幂等）
    static StopRecordHotkeys() {
        if (!this._RecordHotkeysOn)
            return
        HotIf(this._RecordGate)
        Hotkey("*RButton", , "Off")
        Hotkey("*MButton", , "Off")
        Hotkey("*XButton1", , "Off")
        Hotkey("*XButton2", , "Off")
        Hotkey("*WheelUp", , "Off")
        Hotkey("*WheelDown", , "Off")
        Hotkey("~LAlt", , "Off")
        Hotkey("~RAlt", , "Off")
        HotIf
        this._RecordHotkeysOn := false
    }

    ; 鼠标录制热键回调
    static HandleModifyMouseHotkey(ThisHotkey) {
        pureKey := RegExReplace(ThisHotkey, "^[~*$!^+#&<>()]+")
        KeyBinder.ModifyHook.OnEnd := (ih) => KeyBinder.EndChange(ih, ih.EndMods . pureKey)
        KeyBinder.ModifyHook.Stop()
    }

    ; 避免触发 GUI 菜单导致卡死
    static HandleModifyAlt(ThisHotkey) {
        Send "{Blind}{vkE8}"
    }
}


; 左键点击判定
WM_LBUTTONDOWN(wParam, lParam, msg, hwnd) {
    MouseGetPos ,,, &ctrlHwnd, 2
    try ctrl := GuiCtrlFromHwnd(ctrlHwnd)
    catch
        ctrl := 0
    if !ctrl || ctrl.Type != "Edit" {
        KeyBinder.CancelRecording(, true)
        if IsObject(GuiManager.MainGui) && hwnd = GuiManager.MainGui.Hwnd
            GuiManager.FocusCancelButton()
        return
    }
    if ctrl.Gui != GuiManager.MainGui || ctrl = KeyBinder.LastEditObject
        return
    KeyBinder.CancelRecording()
    name := ctrl.Name
    if !Constants.KeyNames.Has(name) && name != "SwitchHotkey"
        && !RegExMatch(name, "^(?:CustomHotkey\d+|WindowSlot[12])Key$")
        return
    KeyBinder.OriginalValue := ctrl.Value
    KeyBinder.LastEditObject := ctrl
    ctrl.Value := I18n.T("请按键")
    KeyBinder.WaitingModify := true
    KeyBinder.CreateHook()
}

; 窗口活动监控
WatchActiveWindow(){
    ; 重建期间 MainGui 可能暂时为空，避免访问已销毁窗口
    if (GuiManager.MainGui = "")
        return
    ; 当窗口失去焦点时
    if(WinActive("ahk_id " GuiManager.MainGui.Hwnd) == 0) {
        ; 如果上次点击的是edit控件
        if(KeyBinder.LastEditObject != "") {
            KeyBinder.CancelRecording()
            EventBus.Publish("KeyBindFocusCancel")
        }
    }
}
