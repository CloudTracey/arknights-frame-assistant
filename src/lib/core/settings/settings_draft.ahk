; == 设置草稿 ==
; 设置窗口会话的待提交值集；每个实例持有独立副本，不修改已提交配置。

class SettingsDraft {
    _Hotkeys := Map()
    _Important := Map()
    _Custom := Map()
    _CustomHotkeys := []

    __New(hotkeys := "", important := "", custom := "", customHotkeys := "") {
        if IsObject(hotkeys)
            this._Hotkeys := hotkeys.Clone()
        if IsObject(important)
            this._Important := important.Clone()
        if IsObject(custom)
            this._Custom := custom.Clone()
        if IsObject(customHotkeys)
            this._CustomHotkeys := SettingsDraft._CloneCustomHotkeys(customHotkeys)
        if (this._Important.Has("Frame") && this._Important.Has("Frame155"))
            this._Important["Frame155"] := this._Important["Frame"]
    }

    ; 从已提交配置的完整只读视图建立独立草稿
    static FromCommitted(committed) {
        return SettingsDraft(
            committed.GetHotkeys(),
            committed.GetImportantSettings(),
            committed.GetCustomSettings(),
            committed.GetCustomHotkeys()
        )
    }

    Clone() {
        return SettingsDraft(this._Hotkeys, this._Important, this._Custom, this._CustomHotkeys)
    }

    GetHotkey(key) {
        return this._Hotkeys.Has(key) ? this._Hotkeys[key] : ""
    }

    GetImportant(key) {
        return this._Important.Has(key) ? this._Important[key] : ""
    }

    GetCustom(key) {
        return this._Custom.Has(key) ? this._Custom[key] : ""
    }

    GetHotkeys() {
        return this._Hotkeys.Clone()
    }

    GetImportantSettings() {
        return this._Important.Clone()
    }

    GetCustomSettings() {
        return this._Custom.Clone()
    }

    GetCustomHotkeys() {
        return SettingsDraft._CloneCustomHotkeys(this._CustomHotkeys)
    }

    ; 草稿与已提交配置是否存在真实差异
    HasUnsavedChanges(committed) {
        if !SettingsDraft._MapsEqual(this._Hotkeys, committed.GetHotkeys())
            return true
        if !SettingsDraft._MapsEqual(this._Important, committed.GetImportantSettings())
            return true
        if !SettingsDraft._MapsEqual(this._Custom, committed.GetCustomSettings())
            return true
        return !SettingsDraft._CustomHotkeysEqual(this._CustomHotkeys, committed.GetCustomHotkeys())
    }

    ; 存储值与控件值的比较：统一转字符串并区分大小写
    static ValuesEqual(a, b) {
        return StrCompare(String(a), String(b), true) = 0
    }

    AllHotkeys => this._Hotkeys

    AllImportant => this._Important

    AllCustom => this._Custom

    AllCustomHotkeys => this._CustomHotkeys

    SetHotkey(key, value) {
        this._Hotkeys[key] := Config._NormalizeHotkeyValue(value)
    }

    SetImportant(key, value) {
        if (key = "ThemeMode")
            value := Constants.NormalizeThemeMode(value)
        this._Important[key] := value
        if (key = "Frame" || key = "Frame155") {
            this._Important["Frame"] := value
            this._Important["Frame155"] := value
        }
    }

    SetCustom(key, value) {
        this._Custom[key] := Config._IsHotkeyValuedKey(key) ? Config._NormalizeHotkeyValue(value) : value
    }

    AddCustomHotkey() {
        this._CustomHotkeys.Push({Key: "", Name: "", Func: "click", Arg: "", Type: "global"})
    }

    RemoveCustomHotkeyAt(index) {
        if index < 1 || index > this._CustomHotkeys.Length
            return
        this._CustomHotkeys.RemoveAt(index)
    }

    SetCustomHotkeyField(index, field, value) {
        if index < 1 || index > this._CustomHotkeys.Length
            return
        entry := this._CustomHotkeys[index]
        switch field {
            case "Key", "Name", "Arg":
                entry.%field% := value
            case "Func":
                if Config._IsValidFunc(value)
                    entry.Func := value
            case "Type":
                if HotkeySchema.CustomTypeProfiles.Has(value)
                    entry.Type := value
        }
    }

    CustomHotkeyCount() {
        return this._CustomHotkeys.Length
    }

    static _CloneCustomHotkeys(entries) {
        result := []
        for entry in entries
            result.Push(entry.Clone())
        return result
    }

    static _MapsEqual(a, b) {
        if a.Count != b.Count
            return false
        for key, value in a {
            if !b.Has(key) || !SettingsDraft.ValuesEqual(value, b[key])
                return false
        }
        return true
    }

    static _CustomHotkeysEqual(a, b) {
        if a.Length != b.Length
            return false
        loop a.Length {
            if !SettingsDraft.ValuesEqual(a[A_Index].Key, b[A_Index].Key)
                || !SettingsDraft.ValuesEqual(a[A_Index].Name, b[A_Index].Name)
                || !SettingsDraft.ValuesEqual(a[A_Index].Func, b[A_Index].Func)
                || !SettingsDraft.ValuesEqual(a[A_Index].Arg, b[A_Index].Arg)
                || !SettingsDraft.ValuesEqual(a[A_Index].Type, b[A_Index].Type)
                return false
        }
        return true
    }
}
