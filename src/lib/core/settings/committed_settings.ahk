; == 已提交配置 ==
; 运行时设置的只读快照；只由 SettingsService 在成功提交后整体替换。

class CommittedSettings {
    _Hotkeys := Map()
    _Important := Map()
    _Custom := Map()
    _CustomHotkeys := []

    __New(hotkeys, important, custom, customHotkeys) {
        this._Hotkeys := hotkeys.Clone()
        this._Important := important.Clone()
        this._Custom := custom.Clone()
        this._CustomHotkeys := CommittedSettings._CloneCustomHotkeys(customHotkeys)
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
        return CommittedSettings._CloneCustomHotkeys(this._CustomHotkeys)
    }

    ; 按设置键查询已提交值（未知键返回空字符串）
    GetValue(key) {
        if this._Hotkeys.Has(key)
            return this._Hotkeys[key]
        if this._Custom.Has(key)
            return this._Custom[key]
        if this._Important.Has(key)
            return this._Important[key]
        return ""
    }

    ; 仅替换本次已持久化的单个设置键
    WithValue(key, value) {
        next := this._Clone()
        if (next._Hotkeys.Has(key)) {
            next._Hotkeys[key] := value
            return next
        }
        if (next._Custom.Has(key)) {
            next._Custom[key] := value
            return next
        }
        if (next._Important.Has(key)) {
            next._Important[key] := value
            if (key = "Frame" || key = "Frame155") {
                next._Important["Frame"] := value
                next._Important["Frame155"] := value
            }
            return next
        }
        throw Error("未知配置键：" key)
    }

    ; 仅替换本次已持久化的热键绑定与切换键
    WithHotkeys(hotkeys, switchHotkey) {
        next := this._Clone()
        next._Hotkeys := hotkeys.Clone()
        next._Custom["SwitchHotkey"] := switchHotkey
        return next
    }

    _Clone() {
        return CommittedSettings(this._Hotkeys, this._Important, this._Custom, this._CustomHotkeys)
    }

    static _CloneCustomHotkeys(entries) {
        result := []
        for entry in entries
            result.Push(entry.Clone())
        return result
    }
}
