; == 游戏窗口模式 ==
class GameWindowMode {
    static WindowSnapshots := Map()
    static RecentWindowSize := ""
    static Switching := false
    static WatchingClients := false
    static FRAME := 0x00CF0000
    static EDGES := 0x00020301
    static POPUP := 0x80000000

    static _Rect(buf, offset := 0) {
        x := NumGet(buf, offset, "Int"), y := NumGet(buf, offset + 4, "Int")
        return {x: x, y: y, w: NumGet(buf, offset + 8, "Int") - x, h: NumGet(buf, offset + 12, "Int") - y}
    }

    static _Read(hwnd) {
        r := Buffer(16, 0), origin := Buffer(8, 0)
        if !DllCall("GetWindowRect", "Ptr", hwnd, "Ptr", r)
            throw OSError()
        outer := this._Rect(r)
        if !DllCall("GetClientRect", "Ptr", hwnd, "Ptr", r) || !DllCall("ClientToScreen", "Ptr", hwnd, "Ptr", origin)
            throw OSError()
        client := this._Rect(r)
        client.x := NumGet(origin, 0, "Int"), client.y := NumGet(origin, 4, "Int")
        return {outer: outer, client: client, style: WinGetStyle("ahk_id " hwnd), ex: WinGetExStyle("ahk_id " hwnd)}
    }

    static _Monitor(hwnd) {
        mon := DllCall("MonitorFromWindow", "Ptr", hwnd, "UInt", 2, "Ptr")
        info := Buffer(40, 0), NumPut("UInt", info.Size, info)
        if !DllCall("GetMonitorInfoW", "Ptr", mon, "Ptr", info)
            throw OSError()
        dpi := DllCall("GetDpiForWindow", "Ptr", hwnd, "UInt")
        return {id: mon, dpi: dpi ? dpi : 96, full: this._Rect(info, 4), work: this._Rect(info, 20)}
    }

    static _Same(a, b) {
        return a.x = b.x && a.y = b.y && a.w = b.w && a.h = b.h
    }

    static _Framed(s) {
        return (s.style & 0x00C40000) != 0
    }

    static _FrameAtDpi(dpi, normal := 0) {
        framed := IsObject(normal) && this._Framed(normal)
        if framed && (!normal.HasOwnProp("basis") || normal.basis.dpi = dpi) {
            o := normal.outer, c := normal.client
            return {x:o.x-c.x, y:o.y-c.y, w:o.w-c.w, h:o.h-c.h}
        }
        r := Buffer(16, 0)
        if !DllCall("AdjustWindowRectExForDpi", "Ptr", r, "UInt", framed ? normal.style : 0xCE0000,
            "Int", 0, "UInt", framed ? normal.ex : 0x100, "UInt", dpi)
            throw OSError()
        return this._Rect(r)
    }

    static _Limits(mon, normal := 0) {
        frame := this._FrameAtDpi(mon.dpi, normal), borderW := frame.w, borderH := frame.h
        ratio := mon.full.w/mon.full.h
        ; 范围包含游戏窗口预设的 4:3 至 2048:1080，以及本屏幕的原生比例。
        return {minW:Max(1,DllCall("GetSystemMetricsForDpi","Int",34,"UInt",mon.dpi)-borderW),
                minH:Max(1,DllCall("GetSystemMetricsForDpi","Int",35,"UInt",mon.dpi)-borderH),
                maxW:Min(32767,mon.work.w-Max(0,borderW)), maxH:Min(32767,mon.work.h-Max(0,borderH)),
                minRatio:Min(4/3,ratio), maxRatio:Max(2048/1080,ratio)}
    }

    static EditorSnapshot(readRecent := true) {
        ctx := 0
        try {
            ctx := DllCall("SetThreadDpiAwarenessContext", "Ptr", -4, "Ptr")
            hwnd := GameClientRegistry.GetSettingsHwnd(), normal := 0
            current := 0
            if hwnd && !DllCall("IsIconic", "Ptr", hwnd) {
                current := this._Read(hwnd), normal := current
                if !this._Framed(current) && this.WindowSnapshots.Has(hwnd)
                    normal := this.WindowSnapshots[hwnd].original
            } else if !hwnd && GameClientRegistry.HasClients()
                return {limits:0, recent:""}
            else if !hwnd
                hwnd := WinExist("A")
            limits := this._Limits(this._Monitor(hwnd), normal), recent := ""
            if readRecent {
                if !this.Switching && IsObject(current) && this._Framed(current) && WindowSizeBindings.Fits([current.client.w,current.client.h], limits)
                    this.RecentWindowSize := current.client.w "x" current.client.h
                recent := StrLen(this.RecentWindowSize) ? this.RecentWindowSize : Config.GetImportant("WindowLastSize")
                if !WindowSizeBindings.Fits(WindowSizeBindings.Dimensions(recent), limits)
                    recent := ""
            }
            return {limits:limits, recent:recent}
        } catch Error {
            return {limits:0, recent:""}
        } finally {
            if ctx
                DllCall("SetThreadDpiAwarenessContext", "Ptr", ctx, "Ptr")
        }
    }

    static EditorLimits() => this.EditorSnapshot(false).limits
    static RecentSize() => this.EditorSnapshot().recent

    static LimitHintArgs() {
        l := this.EditorLimits()
        return IsObject(l) ? [l.minW, l.maxW, l.minH, l.maxH, Round(l.minRatio,2), Round(l.maxRatio,2)]
            : ["–","–","–","–","–","–"]
    }

    static _ValidShortcutDraft(rows, limits, pinned) {
        for row in rows {
            if WindowSizeBindings.RowFits(row, limits, pinned)
                continue
            ; 行可被删除或翻页。按保存的内容逐条匹配，避免把移位当作编辑。
            if !IsSet(savedCounts) {
                savedCounts := Map()
                savedPin := Config.ReadImportantFromIni("WindowPinnedSize")
                for saved in WindowSizeBindings.Read(Config.ReadImportantFromIni("WindowSizeBindings")) {
                    record := WindowSizeBindings.Record(saved)
                    savedCounts[record] := savedCounts.Get(record, 0) + 1
                }
            }
            record := WindowSizeBindings.Record(row)
            if !savedCounts.Get(record, 0) || (row.target = "pinned" && pinned != savedPin)
                return false
            savedCounts[record] -= 1
        }
        return true
    }

    static ValidDraft(rows, limits) {
        pinned := Config.GetImportant("WindowPinnedSize")
        if !this._ValidShortcutDraft(rows, limits, pinned)
            return false
        mode := Config.GetImportant("WindowSizeMode")
        option := WindowSizeBindings.RestoreTarget(mode)
        if option.HasOwnProp("size")
            size := option.size
        else if option.id = "custom"
            size := WindowSizeBindings.Dimensions(Config.GetImportant("WindowCustomWidth") "x" Config.GetImportant("WindowCustomHeight"))
        else if StrLen(pinned)
            size := WindowSizeBindings.Dimensions(pinned)
        else
            return true
        if WindowSizeBindings.Fits(size, limits)
            return true
        ; 旧目标在当前屏幕上放不下时，仅拦截对该目标的新设置或新绑定。
        key := Config.GetHotkey("ToggleWindowMode")
        if mode != Config.ReadImportantFromIni("WindowSizeMode")
            || (StrLen(key) && key != Config.ReadHotkeyFromIni("ToggleWindowMode"))
            return false
        if option.id = "custom"
            return Config.GetImportant("WindowCustomWidth") == Config.ReadImportantFromIni("WindowCustomWidth")
                && Config.GetImportant("WindowCustomHeight") == Config.ReadImportantFromIni("WindowCustomHeight")
        return option.id != "recent" || pinned == Config.ReadImportantFromIni("WindowPinnedSize")
    }

    static _Size(current) {
        option := WindowSizeBindings.RestoreTarget(Config.ReadImportantFromIni("WindowSizeMode"))
        if option.HasOwnProp("size")
            return option.size
        if option.id = "custom" {
            w := Config.ReadImportantFromIni("WindowCustomWidth"), h := Config.ReadImportantFromIni("WindowCustomHeight")
            return WindowSizeBindings.Dimensions(w "x" h)
        }
        pin := WindowSizeBindings.Dimensions(Config.ReadImportantFromIni("WindowPinnedSize"))
        return IsObject(pin) ? pin : [current.w, current.h]
    }

    ; 保留客户区的物理像素大小，在当前显示器工作区内还原位置。
    static _NormalAtMonitor(s, mon) {
        old := s.basis, work := mon.work
        if old.id = mon.id && old.dpi = mon.dpi && this._Same(old.work, work)
            return s
        frame := this._FrameAtDpi(mon.dpi, s), c := s.client
        w := c.w+frame.w, h := c.h+frame.h
        x := Max(work.x, Min(work.x+s.outer.x-old.work.x, work.x+work.w-w))
        y := Max(work.y, Min(work.y+s.outer.y-old.work.y, work.y+work.h-h))
        return {outer:{x:x,y:y,w:w,h:h}, client:{x:x-frame.x,y:y-frame.y,w:c.w,h:c.h},
            style:s.style, ex:s.ex, basis:mon}
    }

    static _Target(s, size, work) {
        c := s.client, o := s.outer, dw := size[1] - c.w, dh := size[2] - c.h
        w := o.w + dw, h := o.h + dh
        if w > work.w || h > work.h
            throw ValueError("目标窗口外框超出显示器工作区")
        if !dw && !dh && o.x < work.x+work.w && o.x+o.w > work.x && o.y >= work.y && o.y < work.y+work.h
            return s
        x := Max(work.x, Min(o.x - Round(dw / 2), work.x + work.w - w))
        y := Max(work.y, Min(o.y - Round(dh / 2), work.y + work.h - h))
        return {outer: {x:x, y:y, w:w, h:h}, client: {x:x+c.x-o.x, y:y+c.y-o.y, w:size[1], h:size[2]}, style:s.style, ex:s.ex}
    }

    static _Move(hwnd, r, frame := true) {
        if !DllCall("SetWindowPos", "Ptr", hwnd, "Ptr", 0, "Int", r.x, "Int", r.y, "Int", r.w, "Int", r.h, "UInt", frame ? 0x434 : 0x414)
            throw OSError()
    }

    static _Style(hwnd, index, value) {
        DllCall("SetLastError", "UInt", 0)
        old := DllCall("SetWindowLongW", "Ptr", hwnd, "Int", index, "UInt", value, "UInt")
        if !old && A_LastError
            throw OSError()
    }

    static _Sizing(hwnd, begin) {
        result := 0
        if !DllCall("SendMessageTimeoutW", "Ptr", hwnd, "UInt", begin ? 0x231 : 0x232,
            "Ptr", 0, "Ptr", 0, "UInt", 0x22, "UInt", 650, "Ptr*", &result, "Ptr")
            throw OSError()
    }

    static _Apply(hwnd, target) {
        s := this._Read(hwnd)
        this._Style(hwnd, -16, (s.style & ~(this.FRAME | this.POPUP)) | (target.style & (this.FRAME | this.POPUP)))
        this._Style(hwnd, -20, (s.ex & ~this.EDGES) | (target.ex & this.EDGES))
        this._Move(hwnd, target.outer)
    }

    static _MatchesStyle(s, target) {
        return ((s.style ^ target.style) & (this.FRAME | this.POPUP)) = 0 && ((s.ex ^ target.ex) & this.EDGES) = 0
    }

    static _AtTarget(s, target) {
        return this._MatchesStyle(s, target) && this._Same(s.client, target.client) && this._Same(s.outer, target.outer)
    }

    static _Switch(hwnd, pid, target, full) {
        if !WinExist("ahk_id " hwnd " ahk_pid " pid)
            throw TargetError()
        if !full && !this._Framed(this._Read(hwnd)) {
            this._Sizing(hwnd, true)
            try this._Move(hwnd, target.client, false)
            finally this._Sizing(hwnd, false)
            Sleep 80
        }
        ; 布局通知到达 Unity 后再回读，避免将第一帧的临时尺寸当作结果。
        for delay in [80, 120, 200] {
            if !WinExist("ahk_id " hwnd " ahk_pid " pid)
                throw TargetError()
            current := this._Read(hwnd)
            if !full && !this._Framed(current) && !this._Same(current.client, target.client) {
                this._Sizing(hwnd, true)
                try this._Move(hwnd, target.client, false)
                finally this._Sizing(hwnd, false)
                Sleep delay
                continue
            }
            if !full
                this._Sizing(hwnd, true)
            try {
                if !full && !this._Framed(current)
                    this._Move(hwnd, target.client, false)
                if !full && this._MatchesStyle(current, target)
                    this._Move(hwnd, target.outer, false)
                else
                    this._Apply(hwnd, target)
            } finally {
                if !full
                    this._Sizing(hwnd, false)
            }
            Sleep delay
            s := this._Read(hwnd)
            if this._AtTarget(s, target) {
                Sleep 65
                s := this._Read(hwnd)
                if this._AtTarget(s, target)
                    return
            }
        }
        throw Error(I18n.T("游戏未接受目标窗口尺寸。"))
    }

    ; 换屏后优先还原实测尺寸，只有超出当前范围时才按原窗口比例适配工作区。
    static _FitRecordedSize(client, limits) {
        size := [client.w, client.h]
        if WindowSizeBindings.Fits(size, limits)
            return size
        ratio := Max(limits.minRatio, Min(client.w/client.h, limits.maxRatio))
        h := Min(client.h, limits.maxH, Floor(limits.maxW/ratio))
        h := Max(h, limits.minH, Ceil(limits.minW/ratio))
        size := [Round(h*ratio), h]
        if !WindowSizeBindings.Fits(size, limits)
            throw ValueError("原窗口尺寸无法适配当前工作区")
        return size
    }

    static Toggle() => this._Change("toggle")

    static Fullscreen(*) => this._Change("full")

    static Resize(size, *) => this._Change("window", size)

    static _ProcessStamp(pid) {
        return ComObjGet("winmgmts:").Get("Win32_Process.Handle='" pid "'").CreationDate
    }

    static _RectText(r) => r.x "," r.y "," r.w "," r.h

    static _SavedRect(text) {
        if !RegExMatch(text, "^(-?\d{1,10}),(-?\d{1,10}),([1-9]\d{0,8}),([1-9]\d{0,8})$", &m)
            throw ValueError("窗口记录中的矩形无效")
        return {x:Integer(m[1]), y:Integer(m[2]), w:Integer(m[3]), h:Integer(m[4])}
    }

    ; 正常退出时仅向 AFA 自身的配置交接本次实际捕获的窗口记录。
    static _SaveSession(*) {
        records := ""
        this._CleanClosed()
        for hwnd, entry in this.WindowSnapshots {
            try {
                stamp := this._ProcessStamp(entry.pid)
                if !StrLen(stamp) || this._Framed(this._Read(hwnd))
                    continue
                s := entry.original, m := s.basis
                records .= (StrLen(records) ? ";" : "") hwnd "|" entry.pid "|" stamp "|" s.style "|" s.ex
                    . "|" m.id "|" m.dpi "|" this._RectText(m.work) "|" this._RectText(s.outer) "|" this._RectText(s.client)
            } catch Error as e {
                Logger.Warn("WindowMode", "跳过已失效的窗口记录：" e.Message)
            }
        }
        if records != Config.ReadImportantFromIni("WindowRestoreSession") {
            result := SettingsService.UpdatePersistedValue("WindowRestoreSession", records)
            if !result.success
                Logger.Warn("WindowMode", "窗口记录交接失败：" result.message)
        }
        return 0
    }

    static _LoadSession() {
        records := Config.ReadImportantFromIni("WindowRestoreSession")
        if !StrLen(records)
            return
        result := SettingsService.UpdatePersistedValue("WindowRestoreSession", "")
        if !result.success {
            Logger.Warn("WindowMode", "窗口记录未能取出：" result.message)
            return
        }
        for record in StrSplit(records, ";") {
            try {
                f := StrSplit(record, "|")
                if f.Length != 10
                    continue
                hwnd := Integer(f[1]), pid := Integer(f[2])
                if !WinExist("ahk_id " hwnd " ahk_pid " pid) || this._ProcessStamp(pid) != f[3]
                    continue
                basis := {id:Integer(f[6]), dpi:Integer(f[7]), work:this._SavedRect(f[8])}
                s := {style:Integer(f[4]), ex:Integer(f[5]), basis:basis, outer:this._SavedRect(f[9]), client:this._SavedRect(f[10])}
                if basis.dpi > 0 && this._Framed(s) && s.outer.w >= s.client.w && s.outer.h >= s.client.h
                    this.WindowSnapshots[hwnd] := {pid:pid, original:s}
            } catch Error as e {
                Logger.Warn("WindowMode", "忽略失效的窗口记录：" e.Message)
            }
        }
    }

    static _Change(action, requested := 0) {
        if this.Switching || !GameTarget.IsForegroundCached()
            return
        this.Switching := true
        hwnd := GameTarget.Hwnd(), pid := GameTarget.Pid(), preview := 0, dpi := 0
        try {
            dpi := DllCall("SetThreadDpiAwarenessContext", "Ptr", -4, "Ptr")
            if !this.WatchingClients {
                EventBus.Subscribe("GameClientsChanged", ObjBindMethod(this, "_CleanClosed"))
                OnExit(ObjBindMethod(this, "_SaveSession"), -1)
                this.WatchingClients := true
                this._LoadSession()
            }
            this._CleanClosed()
            before := this._Read(hwnd), mon := this._Monitor(hwnd)
            before.basis := mon
            framed := this._Framed(before), full := action = "toggle" ? framed : action = "full"
            if before.client.w < 1 || before.client.h < 1 || DllCall("IsIconic", "Ptr", hwnd)
                return
            if framed {
                if this.WindowSnapshots.Has(hwnd)
                    this.WindowSnapshots.Delete(hwnd)
                original := before
            } else if this.WindowSnapshots.Has(hwnd) && this._AtTarget(before, {outer:mon.full, client:mon.full, style:this.POPUP, ex:0})
                original := this._NormalAtMonitor(this.WindowSnapshots[hwnd].original, mon)
            else {
                if this.WindowSnapshots.Has(hwnd)
                    this.WindowSnapshots.Delete(hwnd)
                return
            }
            limits := this._Limits(mon, original)
            if IsObject(requested) && !WindowSizeBindings.Fits(requested, limits)
                throw ValueError("快捷键目标不在当前显示器的可用尺寸范围内")
            if full {
                target := {outer:mon.full, client:mon.full, style:this.POPUP, ex:0}
                recentClient := original.client
            } else {
                size := IsObject(requested) ? requested : this._Size(original.client)
                if !WindowSizeBindings.Fits(size, limits) {
                    if action != "toggle"
                        throw ValueError("还原目标不在当前显示器的可用尺寸范围内")
                    size := this._FitRecordedSize(original.client, limits)
                }
                target := this._Target(original, size, mon.work)
                recentClient := target.client
            }
            move := !this._AtTarget(before, target)
            if move && (full || this._Same(before.client, mon.full))
                preview := WindowTransitionPreview.Freeze(hwnd, before.client, mon.full)
            try {
                if move
                    this._Switch(hwnd, pid, target, full)
                if !WinExist("ahk_id " hwnd " ahk_pid " pid)
                    throw TargetError()
            } catch Error as e {
                if move && WinExist("ahk_id " hwnd " ahk_pid " pid) {
                    try {
                        if !this._AtTarget(this._Read(hwnd), before)
                            this._Switch(hwnd, pid, before, !framed)
                    }
                    catch Error as rollbackError {
                        Logger.Warn("WindowMode", "窗口回滚失败：" rollbackError.Message)
                        if full && framed
                            this.WindowSnapshots[hwnd] := {pid:pid, original:original}
                    }
                }
                throw e
            }
            if full && framed
                this.WindowSnapshots[hwnd] := {pid:pid, original:original}
            else if !full && this.WindowSnapshots.Has(hwnd)
                this.WindowSnapshots.Delete(hwnd)
            this.RecentWindowSize := recentClient.w "x" recentClient.h
            if (Config.ReadImportantFromIni("WindowLastSize") != this.RecentWindowSize) {
                save := SettingsService.UpdatePersistedValue("WindowLastSize", this.RecentWindowSize)
                if !save.success
                    Logger.Warn("WindowMode", "最近窗口尺寸未写入 INI：" save.message)
            }
            Logger.Info("WindowMode", (full ? "无边框" : "窗口") "，客户区 " target.client.w "×" target.client.h)
        } catch Error as e {
            Logger.Warn("WindowMode", e.Message " (line " e.Line ")")
        } finally {
            try {
                if IsObject(preview)
                    preview.Hide()
            } finally {
                this.Switching := false
                if dpi
                    DllCall("SetThreadDpiAwarenessContext", "Ptr", dpi, "Ptr")
            }
        }
    }

    static _CleanClosed(*) {
        for hwnd, entry in this.WindowSnapshots.Clone() {
            pid := 0
            DllCall("GetWindowThreadProcessId", "Ptr", hwnd, "UInt*", &pid)
            if pid != entry.pid
                this.WindowSnapshots.Delete(hwnd)
        }
    }
}
