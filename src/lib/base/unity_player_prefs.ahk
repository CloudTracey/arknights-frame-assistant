; == Unity PlayerPrefs 注册表读写 ==
; 游戏把 PlayerPrefs 以 REG_BINARY 存入 HKCU\Software\{Company}\{Product}，
; 提供通用解码和值名查找，以及窗口模式切换使用的显示配置写入。

class UnityPlayerPrefs {
    ; display_meta_table.resolutionSettingList 的游戏窗口预设，与 AFA 的快捷选项独立。
    static _WindowPresets := Map(
        "640x480", 1, "720x480", 1, "800x600", 1, "1024x768", 1, "1152x864", 1,
        "1176x664", 1, "1280x720", 1, "1280x768", 1, "1280x800", 1, "1280x960", 1,
        "1360x768", 1, "1440x1080", 1, "1600x900", 1, "1600x1024", 1, "1600x1200", 1,
        "1680x1050", 1, "1920x1080", 1, "1920x1200", 1, "2048x1080", 1, "2560x1440", 1,
        "3840x2160", 1)
    static _Missing := {}

    static _Utf8Hex(text) {
        buf := Buffer(StrPut(text, "UTF-8"))
        StrPut(text, buf, "UTF-8")
        result := ""
        loop buf.Size - 1
            result .= Format("{:02X}", NumGet(buf, A_Index-1, "UChar"))
        return result
    }

    ; 只替换分辨率对象内的四个数值；保留其他 JSON 字节及末尾的 NUL。
    static _DisplayBlob(hex, client) {
        data := this.DecodeHexUtf8(hex)
        pattern := '"resolutionSetting"\s*:\s*\{[^{}]*\}'
        if !RegExMatch(data, pattern, &m) || RegExMatch(data, pattern,, m.Pos + m.Len)
            throw ValueError("resolutionSetting 对象缺失或不唯一")
        block := m[0], updated := block
        for field, value in Map("width", client.w, "height", client.h, "isFullScreen", 0, "isBorderless", 0) {
            keyPattern := '"' field '"\s*:\s*(-?\d+)(?=\s*[,}])'
            if !RegExMatch(updated, keyPattern, &part) || RegExMatch(updated, keyPattern,, part.Pos + part.Len)
                throw ValueError("resolutionSetting 字段缺失或重复：" field)
            updated := SubStr(updated, 1, part.Pos(1)-1) value SubStr(updated, part.Pos(1)+part.Len(1))
        }
        ; 在字节边界定位，避免 HEX 文本奇数半字节匹配。
        old := this._Utf8Hex(block)
        pos := InStr(hex, old, false)
        if !Mod(pos, 2) || InStr(hex, old, false, pos+StrLen(old))
            throw ValueError("resolutionSetting 字节位置无法确认")
        return SubStr(hex, 1, pos-1) this._Utf8Hex(updated) SubStr(hex, pos+StrLen(old))
    }

    static _ReadDisplay(root, name, kind) {
        value := RegRead(root, name, this._Missing)
        if IsObject(value)
            return value
        if kind = "REG_DWORD" {
            if Type(value) != "Integer"
                throw ValueError("分辨率项类型异常：" name)
        } else {
            ; REG_BINARY 的返回值同 REG_SZ 一样是字符串，须另行核对注册表类型。
            Loop Reg, root, "V" {
                if A_LoopRegName = name {
                    if A_LoopRegType = kind
                        return value
                    throw ValueError("分辨率项类型异常：" name)
                }
            }
            throw Error(I18n.T("游戏配置已变化，请重试。"))
        }
        return value
    }

    static PrepareWindowedDisplay(root, client) {
        name := "common_setting_h2012961537"
        blob := this._ReadDisplay(root, name, "REG_BINARY")
        if IsObject(blob) {
            names := this.FindValueNames(root, "common_setting_")
            if names.Length != 1
                throw ValueError("找不到唯一的 common_setting 键：" root)
            name := names[1], blob := this._ReadDisplay(root, name, "REG_BINARY")
            if IsObject(blob)
                throw Error(I18n.T("游戏配置已变化，请重试。"))
        }
        updated := this._DisplayBlob(blob, client)
        preset := this._WindowPresets.Has(client.w "x" client.h)
        values := Map("Screenmanager Fullscreen mode_h3630240806", 3,
            "Screenmanager Resolution Use Native_h1405027254", 0,
            "Screenmanager Resolution Width_h182942802", client.w,
            "Screenmanager Resolution Height_h2627697771", client.h,
            "Screenmanager Resolution Window Width_h2524650974", client.w,
            "Screenmanager Resolution Window Height_h1684712807", client.h,
            "Screenmanager Window Drag Resized_h3884422640", preset ? 0 : 1)
        changes := []
        for key, value in values {
            old := this._ReadDisplay(root, key, "REG_DWORD")
            if IsObject(old) || old != value
                changes.Push({key:key, kind:"REG_DWORD", old:old, value:value})
        }
        if StrCompare(blob, updated, false)
            changes.Push({key:name, kind:"REG_BINARY", old:blob, value:updated})
        return changes
    }

    static CommitDisplay(root, changes) {
        done := []
        try {
            for item in changes {
                if !(this._ReadDisplay(root, item.key, item.kind) == item.old)
                    throw Error(I18n.T("游戏配置已变化，请重试。"))
                RegWrite(item.value, item.kind, root, item.key)
                done.Push(item)
            }
        } catch Error as e {
            while done.Length {
                item := done.Pop()
                try {
                    if this._ReadDisplay(root, item.key, item.kind) == item.value {
                        if IsObject(item.old)
                            RegDelete(root, item.key)
                        else
                            RegWrite(item.old, item.kind, root, item.key)
                    }
                } catch Error as rollbackError {
                    Logger.Error("WindowMode", "回滚失败：" item.key "：" rollbackError.Message)
                }
            }
            throw e
        }
    }

    ; REG_BINARY 的 hex 字符串 → UTF-8 文本；空值、非法长度或非 hex 内容返回 ""
    static DecodeHexUtf8(hexStr) {
        if (StrLen(hexStr) = 0 || Mod(StrLen(hexStr), 2) != 0)
            return ""
        if !RegExMatch(hexStr, "^[0-9A-Fa-f]+$")
            return ""
        bufSize := StrLen(hexStr) // 2
        buf := Buffer(bufSize)
        Loop bufSize {
            byteHex := SubStr(hexStr, (A_Index - 1) * 2 + 1, 2)
            NumPut("UChar", Integer("0x" byteHex), buf, A_Index - 1)
        }
        return StrGet(buf, bufSize, "UTF-8")
    }

    ; 查找值名：优先返回所有前缀匹配项（按注册表枚举顺序）；
    ; 一个匹配都没有时退回 knownNames 中实际可读取的名字
    static FindValueNames(root, prefix, knownNames := []) {
        names := []
        if (root = "")
            return names

        try {
            Loop Reg, root, "V" {
                if (InStr(A_LoopRegName, prefix) = 1)
                    names.Push(A_LoopRegName)
            }
        } catch Error as e {
            Logger.Warn("UnityPlayerPrefs", "注册表枚举失败：" root " - " e.Message)
        }

        if (names.Length = 0) {
            for name in knownNames {
                try {
                    if (RegRead(root, name, "") != "")
                        names.Push(name)
                }
            }
        }
        return names
    }
}
