; 特殊操作：固定的切换行，加上每页两条尺寸绑定。
class WindowShortcutEditor {
    static Rows := []
    static Slots := []
    static Page := 1
    static Recent := ""
    static RecentCaption := ""

    static Create(g, controls, y, addBindRow) {
        this.Slots := []
        this.RecentCaption := ""
        line := Theme.Add(g, "Text", "x" GuiManager.GuiXMargin " y" y " w" (GuiManager.GuiWidth-2*GuiManager.GuiXMargin) " h1 BackgroundBorder")
        title := Theme.Add(g, "Text", "x70 y" (y-9) " cMuted", I18n.T("  游戏窗口  "))
        GuiManager._SetOverlayZ(title, 0)
        controls.Push(line, title)
        choices := []
        for option in WindowSizeBindings.Options {
            if option.id = "recent"
                choices.Push(I18n.T("最近窗口：{1}", "—"))
            else
                choices.Push(option.HasOwnProp("size") ? option.size[1] "×" option.size[2] : I18n.T("自定义尺寸"))
        }
        loop 3 {
            slot := A_Index-1, top := y+8+slot*23, prefix := "WindowSlot" slot
            name := slot ? prefix "Key" : "ToggleWindowMode"
            hint := slot ? "设置直达目标尺寸的快捷键" : HotkeySchema.GetItem(name).descKey
            row := addBindRow(slot ? "" : I18n.T("切换全屏与窗口"), name, 0, hint, "", "y" (top+3))
            row[1].Opt("-Right +Left"), row[1].Move(30, top+3, 124)
            row[2].Move(160, top, 90, 21)
            select := Theme.Add(g, "DropDownList", "x258 y" top " w172 v" prefix "Target", choices)
            select.OnEvent("Change", ObjBindMethod(this, "_TargetChanged", slot))
            input := slot ? prefix : "WindowCustom"
            width := Theme.Add(g, "Edit", "x438 y" top " w64 h21 Center Number Limit5 v" input "Width")
            cross := Theme.Add(g, "Text", "x504 y" (top+3) " w14 Center v" prefix "Cross", "×")
            height := Theme.Add(g, "Edit", "x520 y" top " w64 h21 Center Number Limit5 v" input "Height")
            onChange := ObjBindMethod(this, "_SizeChanged", slot)
            width.OnEvent("Change", onChange), height.OnEvent("Change", onChange)
            button := Theme.Add(g, "Button", "x438 y" top " w90 h21 v" prefix "Button", slot ? I18n.T("删除") : I18n.T("固定"))
            if slot
                button.OnEvent("Click", ObjBindMethod(this, "_Remove", slot))
            else
                button.OnEvent("Click", (*) => this._Pin())
            this.Slots.Push({Label:row[1], Key:row[2], Target:select, Width:width, Cross:cross, Height:height, Button:button})
            controls.Push(row[1], row[2], select, width, cross, height, button)
        }
        top := y+77
        prev := Theme.Add(g, "Button", "x160 y" top " w28 h20 vWindowPrev", "‹")
        page := Theme.Add(g, "Text", "x190 y" (top+2) " w55 Center vWindowPage")
        next := Theme.Add(g, "Button", "x247 y" top " w28 h20 vWindowNext", "›")
        add := Theme.Add(g, "Button", "x281 y" top " w149 h20", I18n.T("添加快捷键"))
        prev.OnEvent("Click", (*) => this.Render(this.Page-1)), next.OnEvent("Click", (*) => this.Render(this.Page+1))
        add.OnEvent("Click", (*) => this._Add())
        controls.Push(prev, page, next, add)
        this.Page := 1
    }

    static PageCount => Ceil(this.Rows.Length/2)
    static Index(slot) => (this.Page-1)*2+slot

    static Load() {
        if GuiManager.CurrentTab != "specialOps"
            return
        this.Rows := WindowSizeBindings.Read(Config.GetImportant("WindowQuickLayout"))
        this.RefreshRecent()
        this.Render()
    }

    static RefreshRecent() {
        g := GuiManager.MainGui
        if GuiManager.CurrentTab != "specialOps" || !IsObject(g) || this.Slots.Length != 3 || !DllCall("IsWindowVisible", "Ptr", g.Hwnd)
            return
        pinned := Config.GetImportant("WindowPinnedSize")
        this.Recent := HotkeyActions.ReadRecentSize()
        size := StrLen(pinned) ? pinned : this.Recent
        size := StrLen(size) ? StrReplace(size, "x", "×") : "—"
        caption := StrLen(pinned) ? I18n.T("已固定：{1}", size) : I18n.T("最近窗口：{1}", size)
        if caption = this.RecentCaption
            return
        index := WindowSizeBindings.Index("recent")
        for view in this.Slots {
            select := view.Target, selected := select.Value
            ; CB_INSERTSTRING 用零起始下标。在原项之后插入新文字，再删除原项。
            if SendMessage(0x14A, index, StrPtr(caption), , select.Hwnd) != index
                throw Error("无法更新最近窗口尺寸")
            select.Delete(index)
            if selected && select.Value != selected
                select.Value := selected
        }
        button := this.Slots[1].Button
        button.Text := StrLen(pinned) ? I18n.T("取消固定") : I18n.T("固定")
        button.Enabled := StrLen(pinned) || StrLen(this.Recent)
        this.RecentCaption := caption
    }

    static Render(page?) {
        if GuiManager.CurrentTab != "specialOps" || !this.Rows.Length
            return
        g := GuiManager.MainGui, pages := this.PageCount
        this.Page := Max(1, Min(page ?? this.Page, pages))
        for position, view in this.Slots {
            slot := position-1, i := this.Index(slot)
            exists := !slot || i <= this.Rows.Length
            if slot {
                KeyBinder.CancelRecording(view.Key)
                view.Key.Visible := exists, view.Label.Visible := exists
                if exists {
                    row := this.Rows[i], view.Key.Value := KeyFormat.VirtualNewkeyFormat(row.key)
                    view.Label.Text := I18n.T("自定义尺寸 {1}", i)
                }
                view.Button.Visible := exists && this.Rows.Length > 2
            } else {
                row := WindowSizeBindings.Row(Config.GetImportant("WindowRestoreTarget"), "",
                    Config.GetImportant("WindowCustomWidth") "x" Config.GetImportant("WindowCustomHeight"))
            }
            custom := exists && row.target = "custom"
            view.Width.Visible := custom, view.Height.Visible := custom, view.Cross.Visible := custom
            view.Target.Visible := exists
            if !exists
                continue
            view.Target.Value := Max(1, WindowSizeBindings.Index(row.target))
            view.Button.Move(custom ? 592 : 438)
            if custom || !slot {
                parts := StrSplit(row.size, "x")
                view.Width.Value := parts.Length ? parts[1] : ""
                view.Height.Value := parts.Length > 1 ? parts[2] : ""
            }
        }
        g["WindowPrev"].Enabled := this.Page > 1, g["WindowNext"].Enabled := this.Page < pages
        g["WindowPage"].Text := this.Page " / " pages
        this.MarkConflicts(GuiManager._PrevConflictedControls)
    }

    static MarkConflicts(conflicts) {
        if GuiManager.CurrentTab != "specialOps"
            return
        for position, view in this.Slots
            if position > 1
                Theme.SetFont(view.Key, conflicts.Has("WindowDirect" this.Index(position-1) "Key") ? "cError" : "cText")
    }

    static Store() => GuiManager.SetWindowDraft("WindowQuickLayout", WindowSizeBindings.Write(this.Rows))

    static RecordKey(slot, key) {
        this.Rows[this.Index(slot)].key := key
        this.Store()
    }

    static _TargetChanged(slot, ctrl, *) {
        id := WindowSizeBindings.Options[ctrl.Value].id
        if id = "custom" {
            this.RefreshRecent()
            size := this.Recent
            if !StrLen(size)
                size := Config.GetImportant("WindowCustomWidth") "x" Config.GetImportant("WindowCustomHeight")
        }
        if slot {
            row := this.Rows[this.Index(slot)], row.target := id
            if id = "custom"
                row.size := size
            this.Store()
        } else {
            if id = "custom" {
                parts := StrSplit(size, "x")
                Config.SetImportant("WindowCustomWidth", parts[1]), Config.SetImportant("WindowCustomHeight", parts[2])
            }
            GuiManager.SetWindowDraft("WindowRestoreTarget", id)
        }
        this.Render()
    }

    static _SizeChanged(slot, ctrl, *) {
        if !slot {
            GuiManager.TrackChange(ctrl.Name)
            return
        }
        view := this.Slots[slot+1]
        this.Rows[this.Index(slot)].size := view.Width.Value "x" view.Height.Value
        this.Store()
    }

    static _Pin() {
        pinned := Config.GetImportant("WindowPinnedSize")
        if !StrLen(pinned) {
            if !StrLen(this.Recent)
                return
            Config.SetImportant("WindowRestoreTarget", "recent")
        }
        GuiManager.SetWindowDraft("WindowPinnedSize", StrLen(pinned) ? "" : this.Recent)
        this.RefreshRecent()
        this.Render()
    }

    static _Add() {
        this.Rows.Push(WindowSizeBindings.Row())
        this.Store(), this.Render(this.PageCount)
    }

    static _Remove(slot, *) {
        if this.Rows.Length <= 2
            return
        this.Rows.RemoveAt(this.Index(slot))
        this.Store(), this.Render(), GuiManager.RefreshHotkeyConflicts()
    }
}
