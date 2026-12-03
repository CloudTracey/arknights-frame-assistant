; == 特殊操作右列：每页两个可录制的尺寸快捷键 ==
class WindowShortcutEditor {
    static Rows := []
    static Page := 1
    static _Rendering := false

    static Create(g, controls, y) {
        line := Theme.Add(g, "Text", "x352 y" y " w338 h1 BackgroundBorder")
        title := Theme.Add(g, "Text", "x366 y" (y-9) " Center cMuted", I18n.T("  一键窗口尺寸  "))
        GuiManager._SetOverlayZ(title, 0)
        controls.Push(line, title)
        targets := [I18n.T("全屏"), "720p", "1080p", "2K", I18n.T("自定义尺寸"), I18n.T("已固定的尺寸")]
        loop 2 {
            slot := A_Index, rowY := y+9+(slot-1)*25, prefix := "WindowSlot" slot
            key := Theme.Add(g, "Edit", "x352 y" rowY " w92 h21 Center -TabStop Uppercase v" prefix "Key")
            select := Theme.Add(g, "DropDownList", "x449 y" rowY " w93 v" prefix "Target", targets)
            width := Theme.Add(g, "Edit", "x546 y" rowY " w46 h21 Number Limit5 Center v" prefix "Width")
            cross := Theme.Add(g, "Text", "x592 y" (rowY+3) " w12 Center v" prefix "Cross", "×")
            height := Theme.Add(g, "Edit", "x604 y" rowY " w46 h21 Number Limit5 Center v" prefix "Height")
            dim := Theme.Add(g, "Text", "x546 y" (rowY+3) " w106 Center v" prefix "Dim")
            remove := Theme.Add(g, "Button", "x655 y" rowY " w34 h21 v" prefix "Remove", "−")
            select.OnEvent("Change", ObjBindMethod(this, "_TargetChanged", slot))
            onSizeChange := ObjBindMethod(this, "_SizeChanged", slot)
            width.OnEvent("Change", onSizeChange)
            height.OnEvent("Change", onSizeChange)
            remove.OnEvent("Click", ObjBindMethod(this, "_Remove", slot))
            StatusBarHints.Register(key, "设置直达目标尺寸的快捷键")
            for ctrl in [width, height]
                StatusBarHints.Register(ctrl, "宽 {1}–{2}，高 {3}–{4} 像素，宽高比 {5}–{6}", (*) => GameWindowMode.LimitHintArgs())
            StatusBarHints.Register(remove, "删除这一条快捷键")
            controls.Push(key, select, width, cross, height, dim, remove)
        }
        prev := Theme.Add(g, "Button", "x352 y" (y+60) " w30 h21 vWindowSlotsPrev", "‹")
        page := Theme.Add(g, "Text", "x385 y" (y+63) " w52 Center vWindowSlotsPage")
        next := Theme.Add(g, "Button", "x441 y" (y+60) " w30 h21 vWindowSlotsNext", "›")
        add := Theme.Add(g, "Button", "x481 y" (y+60) " w125 h21", I18n.T("添加快捷键"))
        prev.OnEvent("Click", ObjBindMethod(this, "_TurnPage", -1))
        next.OnEvent("Click", ObjBindMethod(this, "_TurnPage", 1))
        add.OnEvent("Click", ObjBindMethod(this, "_Add"))
        controls.Push(prev, page, next, add)
        this.Page := 1
        this.Load()
    }

    static Load() {
        this.Rows := WindowSizeBindings.Read(Config.GetImportant("WindowSizeBindings"))
        this.Page := Min(this.Page, Ceil(this.Rows.Length/2))
        this.Render()
    }

    static _Index(slot) => (this.Page-1)*2+slot

    static Render(limits?) {
        if GuiManager.CurrentTab != "specialOps" || !this.Rows.Length
            return
        if IsObject(KeyBinder.LastEditObject) && RegExMatch(KeyBinder.LastEditObject.Name, "^WindowSlot[12]Key$")
            this.CancelRecording()
        g := GuiManager.MainGui, pages := Ceil(this.Rows.Length/2)
        this._Rendering := true
        try {
            loop 2 {
                i := this._Index(A_Index), prefix := "WindowSlot" A_Index
                exists := i <= this.Rows.Length
                for suffix in ["Key", "Target", "Remove"]
                    g[prefix suffix].Visible := exists
                custom := exists && this.Rows[i].target = "custom"
                for suffix in ["Width", "Cross", "Height"]
                    g[prefix suffix].Visible := custom
                g[prefix "Dim"].Visible := exists && !custom
                if !exists
                    continue
                row := this.Rows[i], index := WindowSizeBindings.TargetIndex(row.target)
                g[prefix "Key"].Value := KeyFormat.VirtualNewkeyFormat(row.key)
                g[prefix "Target"].Value := index
                if custom {
                    parts := StrSplit(row.size, ["×", "x", "X", "*"])
                    g[prefix "Width"].Value := parts.Length ? Trim(parts[1]) : ""
                    g[prefix "Height"].Value := parts.Length >= 2 ? Trim(parts[2]) : ""
                }
                if index >= 2 && index <= 4 {
                    dims := WindowSizeBindings.Presets[index-1]
                    g[prefix "Dim"].Text := dims[1] " × " dims[2]
                } else if index = 6 {
                    pinned := Config.GetImportant("WindowPinnedSize")
                    g[prefix "Dim"].Text := StrLen(pinned) ? StrReplace(pinned, "x", " × ") : I18n.T("请先固定窗口尺寸")
                } else
                    g[prefix "Dim"].Text := ""
                g[prefix "Remove"].Enabled := this.Rows.Length > 2
            }
            g["WindowSlotsPrev"].Enabled := this.Page > 1
            g["WindowSlotsNext"].Enabled := this.Page < pages
            g["WindowSlotsPage"].Text := this.Page " / " pages
            this.MarkConflicts(GuiManager._PrevConflictedControls)
            this.MarkSizeProblems(limits ?? GameWindowMode.EditorLimits())
        } finally {
            this._Rendering := false
        }
    }

    static MarkConflicts(conflicts) {
        if GuiManager.CurrentTab != "specialOps"
            return
        loop 2 {
            i := this._Index(A_Index)
            if i <= this.Rows.Length
                Theme.SetFont(GuiManager.MainGui["WindowSlot" A_Index "Key"], conflicts.Has("WindowDirect" i "Key") ? "cError" : "cText")
        }
    }

    static MarkSizeProblems(limits) {
        pinned := Config.GetImportant("WindowPinnedSize")
        loop 2 {
            i := this._Index(A_Index)
            if i > this.Rows.Length
                continue
            row := this.Rows[i], prefix := "WindowSlot" A_Index
            role := WindowSizeBindings.RowFits(row, limits, pinned) ? "cText" : "cError"
            Theme.SetFont(GuiManager.MainGui[prefix "Target"], role)
            if row.target = "custom" {
                for suffix in ["Width", "Height"]
                    Theme.SetFont(GuiManager.MainGui[prefix suffix], role)
            }
        }
    }

    static _Store() {
        GuiManager.SetWindowDraft("WindowSizeBindings", WindowSizeBindings.Write(this.Rows))
    }

    ; 尺寸输入框接回键盘输入，翻页时只撤销窗口功能的录制。
    static CancelRecording(sizeInput := false) {
        ctrl := KeyBinder.LastEditObject
        if !IsObject(ctrl) || (!sizeInput && !RegExMatch(ctrl.Name, "^(ToggleWindowMode|WindowSlot[12]Key)$"))
            return
        KeyBinder.ModifyHook.OnEnd := ""
        KeyBinder.ModifyHook.OnKeyUp := ""
        if KeyBinder.ModifyHook.InProgress
            KeyBinder.ModifyHook.Stop()
        try ctrl.Value := KeyBinder.OriginalValue
        KeyBinder.LastEditObject := ""
        KeyBinder.WaitingModify := false
        KeyBinder.ReleaseKey := ""
        KeyBinder.StopRecordHotkeys()
    }

    static RecordKey(slot, key) {
        i := this._Index(slot)
        if i <= this.Rows.Length {
            this.Rows[i].key := key
            this._Store()
        }
    }

    static _TargetChanged(slot, ctrl, *) {
        if this._Rendering
            return
        row := this.Rows[this._Index(slot)]
        row.target := WindowSizeBindings.Targets[ctrl.Value]
        if row.target = "custom"
            row.size := StrReplace(GameWindowMode.RecentSize(), "x", "×")
        this.Render()
        this._Store()
    }

    static _SizeChanged(slot, *) {
        if this._Rendering
            return
        g := GuiManager.MainGui, prefix := "WindowSlot" slot
        width := g[prefix "Width"].Value, height := g[prefix "Height"].Value
        this.Rows[this._Index(slot)].size := StrLen(width) || StrLen(height) ? width "×" height : ""
        this._Store()
    }

    static _TurnPage(direction, *) {
        this.Page := Max(1, Min(Ceil(this.Rows.Length/2), this.Page+direction))
        this.Render()
    }
    static _Add(*) {
        this.Rows.Push(WindowSizeBindings.NewRow())
        this.Page := Ceil(this.Rows.Length/2)
        this.Render()
        this._Store()
    }
    static _Remove(slot, *) {
        if this.Rows.Length <= 2
            return
        this.Rows.RemoveAt(this._Index(slot))
        this.Page := Min(this.Page, Ceil(this.Rows.Length/2))
        this.Render()
        this._Store()
        GuiManager.RefreshHotkeyConflicts()
    }
}
