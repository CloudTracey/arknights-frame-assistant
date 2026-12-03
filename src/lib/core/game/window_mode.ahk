; == 游戏窗口模式 ==
class GameWindowMode {
    static Presets := WindowSizeBindings.Presets
    static _Windows := Map()
    static _Recent := ""
    static _Busy := false
    static _Watching := false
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

    static _GameWindow() {
        hwnd := GameTarget.Hwnd()
        if !hwnd {
            clients := GameClientRegistry.GetClients()
            if clients.Length = 1
                hwnd := clients[1].hwnd
        }
        return hwnd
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
            hwnd := this._GameWindow(), normal := 0
            current := 0
            if hwnd && !DllCall("IsIconic", "Ptr", hwnd) {
                current := this._Read(hwnd), normal := current
                if !this._Framed(current) && this._Windows.Has(hwnd)
                    normal := this._Windows[hwnd].original
            } else if !hwnd
                hwnd := WinExist("A")
            limits := this._Limits(this._Monitor(hwnd), normal), recent := ""
            if readRecent {
                if !this._Busy && IsObject(current) && this._Framed(current) && WindowSizeBindings.Fits([current.client.w,current.client.h], limits)
                    this._Recent := current.client.w "x" current.client.h
                recent := StrLen(this._Recent) ? this._Recent : Config.GetImportant("WindowLastSize")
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
        if IsInteger(mode) && mode >= 2 && mode <= 4
            size := this.Presets[Integer(mode)-1]
        else if mode = 5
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
        if mode = 5
            return Config.GetImportant("WindowCustomWidth") == Config.ReadImportantFromIni("WindowCustomWidth")
                && Config.GetImportant("WindowCustomHeight") == Config.ReadImportantFromIni("WindowCustomHeight")
        return mode != 1 || pinned == Config.ReadImportantFromIni("WindowPinnedSize")
    }

    static _Size(current) {
        mode := Config.ReadImportantFromIni("WindowSizeMode")
        if IsInteger(mode) && mode >= 2 && mode <= 4
            return this.Presets[Integer(mode) - 1]
        if mode = 5 {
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

    static _Switch(hwnd, pid, target, full, nativeStart := false) {
        if !WinExist("ahk_id " hwnd " ahk_pid " pid)
            throw TargetError()
        if !full && !nativeStart && !this._Framed(this._Read(hwnd)) {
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
            if !full && !nativeStart {
                if !this._Framed(current) && !this._Same(current.client, target.client) {
                    this._Sizing(hwnd, true)
                    try this._Move(hwnd, target.client, false)
                    finally this._Sizing(hwnd, false)
                    Sleep delay
                    continue
                }
            }
            if !full
                this._Sizing(hwnd, true)
            try {
                if !full && !nativeStart && !this._Framed(current)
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

    static _RegistryRoot(pid) {
        client := GameClientRegistry.GetByPid(pid)
        return IsObject(client) ? client.displayPrefsRoot : ""
    }

    static _SafeSize(root, limits) {
        fromGame := [RegRead(root, "Screenmanager Resolution Window Width_h2524650974", 0),
            RegRead(root, "Screenmanager Resolution Window Height_h1684712807", 0)]
        for size in [WindowSizeBindings.Dimensions(this._Recent), WindowSizeBindings.Dimensions(Config.ReadImportantFromIni("WindowLastSize")),
            fromGame, this.Presets[2], this.Presets[1], [640,480]] {
            if WindowSizeBindings.Fits(size, limits)
                return size
        }
        w := Min(limits.maxW, Floor(limits.maxH*16/9)), size := [w, Round(w*9/16)]
        if WindowSizeBindings.Fits(size, limits)
            return size
        throw ValueError("当前工作区没有可用的小窗尺寸")
    }

    ; 新进程或失效的旧快照使用已校验的尺寸重建外框。
    static _WindowFromFullscreen(mon, size) {
        work := mon.work, frame := this._FrameAtDpi(mon.dpi)
        o := {w:size[1]+frame.w, h:size[2]+frame.h}
        o.x := work.x + Max(0, (work.w-o.w)//2), o.y := work.y + Max(0, (work.h-o.h)//2)
        return {outer:o, client:{x:o.x-frame.x, y:o.y-frame.y, w:size[1], h:size[2]}, style:0xCE0000, ex:0x100, basis:mon}
    }

    static Toggle() => this._Change("toggle")

    static Direct(row, *) {
        index := WindowSizeBindings.TargetIndex(row.target)
        if index = 1
            this._Change("full")
        else {
            size := index >= 2 && index <= 4 ? this.Presets[index-1]
                : WindowSizeBindings.Dimensions(row.target = "pinned" ? Config.ReadImportantFromIni("WindowPinnedSize") : row.size)
            if IsObject(size)
                this._Change("window", size)
        }
    }

    static _Change(action, requested := 0) {
        if this._Busy || !GameTarget.IsForegroundCached()
            return
        this._Busy := true
        hwnd := GameTarget.Hwnd(), pid := GameTarget.Pid(), preview := 0, dpi := 0
        try {
            dpi := DllCall("SetThreadDpiAwarenessContext", "Ptr", -4, "Ptr")
            if !this._Watching {
                EventBus.Subscribe("GameClientsChanged", ObjBindMethod(this, "_CleanClosed"))
                this._Watching := true
            }
            this._CleanClosed()
            before := this._Read(hwnd), mon := this._Monitor(hwnd)
            before.basis := mon
            framed := this._Framed(before), full := action = "toggle" ? framed : action = "full"
            nativeStart := !framed && !this._Windows.Has(hwnd)
            root := this._RegistryRoot(pid)
            if !StrLen(root)
                throw Error(I18n.T("未能确认当前客户端的分辨率配置。"))
            if before.client.w < 1 || before.client.h < 1 || DllCall("IsIconic", "Ptr", hwnd)
                return
            original := framed ? before : (nativeStart ? 0 : this._NormalAtMonitor(this._Windows[hwnd].original, mon))
            limits := this._Limits(mon, original)
            if IsObject(requested) && !WindowSizeBindings.Fits(requested, limits)
                throw ValueError("快捷键目标不在当前显示器的可用尺寸范围内")
            validOriginal := IsObject(original) && WindowSizeBindings.Fits([original.client.w, original.client.h], limits)
                && original.outer.w <= mon.work.w && original.outer.h <= mon.work.h
            if !validOriginal
                original := this._WindowFromFullscreen(mon, this._SafeSize(root, limits))
            if full {
                target := {outer:mon.full, client:mon.full, style:this.POPUP, ex:0}
                startupClient := original.client
            } else {
                size := IsObject(requested) ? requested : this._Size(original.client)
                if !WindowSizeBindings.Fits(size, limits) {
                    if action != "toggle"
                        throw ValueError("还原目标不在当前显示器的可用尺寸范围内")
                    size := [original.client.w, original.client.h]
                }
                target := this._Target(original, size, mon.work)
                startupClient := target.client
            }
            move := !this._AtTarget(before, target)
            UnityPlayerPrefs.PrepareWindowedDisplay(root, startupClient)
            if move && (full || this._Same(before.client, mon.full))
                preview := WindowTransitionPreview.Freeze(hwnd, before.client, mon.full)
            try {
                if move
                    this._Switch(hwnd, pid, target, full, nativeStart)
                if !WinExist("ahk_id " hwnd " ahk_pid " pid)
                    throw TargetError()
                changes := UnityPlayerPrefs.PrepareWindowedDisplay(root, startupClient)
                SettingsService.WriteGameWindowMode(root, changes)
            } catch Error as e {
                if move && WinExist("ahk_id " hwnd " ahk_pid " pid) {
                    safeBefore := framed ? validOriginal : this._Same(before.outer, mon.full)
                    try this._Switch(hwnd, pid, safeBefore ? before : original, safeBefore && !framed)
                    catch Error as rollbackError {
                        Logger.Warn("WindowMode", "窗口回滚失败：" rollbackError.Message)
                        if full && framed
                            this._Windows[hwnd] := {pid:pid, original:original}
                    }
                }
                throw e
            }
            if full && framed
                this._Windows[hwnd] := {pid:pid, original:original}
            else if !full && this._Windows.Has(hwnd)
                this._Windows.Delete(hwnd)
            this._Recent := startupClient.w "x" startupClient.h
            if (Config.ReadImportantFromIni("WindowLastSize") != this._Recent) {
                save := SettingsService.UpdatePersistedValue("WindowLastSize", this._Recent)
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
                this._Busy := false
                if dpi
                    DllCall("SetThreadDpiAwarenessContext", "Ptr", dpi, "Ptr")
            }
        }
    }

    static _CleanClosed(*) {
        for hwnd, entry in this._Windows.Clone() {
            pid := 0
            DllCall("GetWindowThreadProcessId", "Ptr", hwnd, "UInt*", &pid)
            if pid != entry.pid
                this._Windows.Delete(hwnd)
        }
    }
}
