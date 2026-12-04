; == Unity PlayerPrefs 注册表读写 ==
; 游戏把 PlayerPrefs 以 REG_BINARY 存入 HKCU\Software\{Company}\{Product}，
; 提供通用解码和值名查找，以及窗口模式切换使用的显示配置写入。

class UnityPlayerPrefs {
    ; display_meta_table.resolutionSettingList 的游戏窗口预设，与 AFA 的快捷选项独立。
    static WindowPresets := Map(
        "640x480", 1, "720x480", 1, "800x600", 1, "1024x768", 1, "1152x864", 1,
        "1176x664", 1, "1280x720", 1, "1280x768", 1, "1280x800", 1, "1280x960", 1,
        "1360x768", 1, "1440x1080", 1, "1600x900", 1, "1600x1024", 1, "1600x1200", 1,
        "1680x1050", 1, "1920x1080", 1, "1920x1200", 1, "2048x1080", 1, "2560x1440", 1,
        "3840x2160", 1)
    ; 只替换分辨率对象，保留 JSON 的其他字节和末尾的 NUL。
    static _DisplayBlob(raw, client) {
        if !IsObject(raw) || !raw.Size
            throw ValueError("缺少游戏分辨率配置")
        data := StrGet(raw, raw.Size, "UTF-8")
        pattern := '"resolutionSetting"\s*:\s*\{[^{}]*\}'
        if !RegExMatch(data, pattern, &m) || RegExMatch(data, pattern,, m.Pos + m.Len)
            throw ValueError("resolutionSetting 对象缺失或不唯一")
        updated := m[0]
        for field, value in Map("width", client.w, "height", client.h, "isFullScreen", 0, "isBorderless", 0) {
            keyPattern := '"' field '"\s*:\s*(-?\d+)(?=\s*[,}])'
            if !RegExMatch(updated, keyPattern, &part) || RegExMatch(updated, keyPattern,, part.Pos + part.Len)
                throw ValueError("resolutionSetting 字段缺失或重复：" field)
            updated := SubStr(updated, 1, part.Pos(1)-1) value SubStr(updated, part.Pos(1)+part.Len(1))
        }

        start := StrPut(SubStr(data, 1, m.Pos-1), "UTF-8")-1
        old := Buffer(StrPut(m[0], "UTF-8")), oldLen := StrPut(m[0], old, "UTF-8")-1
        tail := start+oldLen
        if tail > raw.Size || DllCall("msvcrt\memcmp", "Ptr", raw.Ptr+start, "Ptr", old, "UPtr", oldLen, "Int")
            throw ValueError("resolutionSetting 字节位置无法确认")
        replacement := Buffer(StrPut(updated, "UTF-8")), newLen := StrPut(updated, replacement, "UTF-8")-1
        out := Buffer(raw.Size-oldLen+newLen)
        DllCall("ntdll\RtlMoveMemory", "Ptr", out, "Ptr", raw, "UPtr", start)
        DllCall("ntdll\RtlMoveMemory", "Ptr", out.Ptr+start, "Ptr", replacement, "UPtr", newLen)
        DllCall("ntdll\RtlMoveMemory", "Ptr", out.Ptr+start+newLen, "Ptr", raw.Ptr+tail, "UPtr", raw.Size-tail)
        return out
    }

    static _DisplayName(key) {
        name := "", buf := Buffer(32768) ; 注册表值名最多 16383 个 UTF-16 字符。
        loop {
            chars := buf.Size//2
            rc := DllCall("Advapi32\RegEnumValueW", "Ptr", key, "UInt", A_Index-1, "Ptr", buf,
                "UInt*", &chars, "Ptr", 0, "Ptr", 0, "Ptr", 0, "Ptr", 0)
            if rc = 259 ; ERROR_NO_MORE_ITEMS
                break
            if rc
                throw OSError(rc)
            candidate := StrGet(buf, chars, "UTF-16")
            if InStr(candidate, "common_setting_") = 1 {
                if StrLen(name)
                    throw ValueError("common_setting 配置项不唯一")
                name := candidate
            }
        }
        if !StrLen(name)
            throw ValueError("未找到 common_setting 配置项")
        return name
    }

    static _ReadValue(key, name, kind) {
        length := 0, actualKind := 0
        rc := DllCall("Advapi32\RegQueryValueExW", "Ptr", key, "Str", name, "Ptr", 0, "UInt*", &actualKind, "Ptr", 0, "UInt*", &length)
        if rc = 2 ; ERROR_FILE_NOT_FOUND
            return 0
        if rc
            throw OSError(rc)
        data := Buffer(length)
        rc := DllCall("Advapi32\RegQueryValueExW", "Ptr", key, "Str", name, "Ptr", 0, "UInt*", &actualKind, "Ptr", data, "UInt*", &length)
        if rc
            throw OSError(rc)
        if length > data.Size || actualKind != kind || (kind = 4 && length != 4)
            throw ValueError("分辨率项类型异常：" name)
        data.Size := length
        return data
    }

    static _EqualValue(a, b) {
        if !IsObject(a) || !IsObject(b)
            return !IsObject(a) && !IsObject(b)
        return a.Size = b.Size && !DllCall("msvcrt\memcmp", "Ptr", a, "Ptr", b, "UPtr", a.Size, "Int")
    }

    static _SetValue(key, item, data) {
        if IsObject(data)
            rc := DllCall("Advapi32\RegSetValueExW", "Ptr", key, "Str", item.name, "UInt", 0, "UInt", item.kind,
                "Ptr", data, "UInt", data.Size)
        else
            rc := DllCall("Advapi32\RegDeleteValueW", "Ptr", key, "Str", item.name)
        if rc
            throw OSError(rc)
    }

    static _WriteWindowed(key, client, transacted) {
        name := this._DisplayName(key), blob := this._ReadValue(key, name, 3)
        updated := this._DisplayBlob(blob, client)
        preset := this.WindowPresets.Has(client.w "x" client.h)
        values := Map("Screenmanager Fullscreen mode_h3630240806", 3,
            "Screenmanager Resolution Use Native_h1405027254", 0,
            "Screenmanager Resolution Width_h182942802", client.w,
            "Screenmanager Resolution Height_h2627697771", client.h,
            "Screenmanager Resolution Window Width_h2524650974", client.w,
            "Screenmanager Resolution Window Height_h1684712807", client.h,
            "Screenmanager Window Drag Resized_h3884422640", preset ? 0 : 1)
        items := []
        for valueName, number in values {
            data := Buffer(4), NumPut("UInt", number, data)
            items.Push({name:valueName, kind:4, old:this._ReadValue(key, valueName, 4), value:data})
        }
        items.Push({name:name, kind:3, old:blob, value:updated})
        done := []
        try {
            for item in items {
                if !transacted {
                    if item.kind = 3 && this._DisplayName(key) != name
                        throw Error(I18n.T("游戏配置已变化，请重试。"))
                    if !this._EqualValue(this._ReadValue(key, item.name, item.kind), item.old)
                        throw Error(I18n.T("游戏配置已变化，请重试。"))
                }
                if this._EqualValue(item.value, item.old)
                    continue
                this._SetValue(key, item, item.value)
                if !transacted
                    done.Push(item)
            }
        } catch Error as e {
            while done.Length {
                item := done.Pop()
                try {
                    if this._EqualValue(this._ReadValue(key, item.name, item.kind), item.value)
                        this._SetValue(key, item, item.old)
                } catch Error as rollbackError {
                    Logger.Error("WindowMode", "回滚失败：" item.name "：" rollbackError.Message)
                }
            }
            throw e
        }
    }

    static CommitDisplay(root, client) {
        static reportedFallback := false
        if InStr(root, "HKCU\Software\") != 1
            throw ValueError("无法确认游戏配置路径")
        subkey := SubStr(root, 6), key := 0, hkcu := -2147483647
        tx := DllCall("KtmW32\CreateTransaction", "Ptr", 0, "Ptr", 0, "UInt", 0, "UInt", 0,
            "UInt", 0, "UInt", 0, "Ptr", 0, "Ptr")
        try {
            if tx = -1
                rc := A_LastError
            else
                rc := DllCall("Advapi32\RegOpenKeyTransactedW", "Ptr", hkcu, "Str", subkey, "UInt", 0, "UInt", 3,
                    "Ptr*", &key, "Ptr", tx, "Ptr", 0)
            transacted := rc = 0
            ; 不支持事务或当前配置单元没有活动资源管理器时，保留逐项复核与回滚。
            if rc = 50 || rc = 120 || rc = 6801 {
                if !reportedFallback {
                    Logger.Info("WindowMode", "当前配置单元不支持注册表事务，使用逐项校验与回滚。错误码=" rc)
                    reportedFallback := true
                }
                rc := DllCall("Advapi32\RegOpenKeyExW", "Ptr", hkcu, "Str", subkey, "UInt", 0, "UInt", 3, "Ptr*", &key)
            }
            if rc
                throw OSError(rc)
            this._WriteWindowed(key, client, transacted)
            if transacted && !DllCall("KtmW32\CommitTransaction", "Ptr", tx)
                throw OSError()
        } finally {
            if key
                DllCall("Advapi32\RegCloseKey", "Ptr", key)
            if tx != -1
                DllCall("CloseHandle", "Ptr", tx)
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
