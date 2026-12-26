; == 更新公告界面 ==

class ChangelogUI {
    static GuiObj := ""
    static CurrentVersion := ""

    ; 订阅公告可用事件（由 bootstrap 调用，避免顶层副作用）
    static Init() {
        EventBus.Subscribe("ChangelogAvailable", (data) => this.Show(data.version, data.body))
    }

    static Show(version, body) {
        this.CurrentVersion := version
        Logger.Info("ChangelogUI", "展示更新公告，版本=" version)

        this.GuiObj := Gui("+AlwaysOnTop", I18n.T("更新公告"))
        this.GuiObj.MarginX := 25
        this.GuiObj.MarginY := 20
        Theme.Attach(this.GuiObj)
        this.GuiObj.Opt("+Owner")
        hWnd := this.GuiObj.Hwnd
        Theme.SetWindowAttribute(hWnd, Theme.DWMWA_SYSTEMBACKDROP_TYPE, Theme.DWMSBT_NONE)

        Theme.SetFont(this.GuiObj, "s16 bold", Metrics.FontFor(I18n.GetCurrent()))
        Theme.Add(this.GuiObj, "Text", "y10 w450 Center", I18n.T("AFA版本更新公告"))

        ; Edit 控件显示 Markdown 原文
        Theme.SetFont(this.GuiObj, "s10 Norm", Metrics.FontFor(I18n.GetCurrent()))
        Theme.Add(this.GuiObj, "Edit", "xs y+15 w450 h350 ReadOnly +VScroll", body)

        chkDontShowAgain := Theme.Add(this.GuiObj, "Checkbox", "xs y+20", I18n.T("直到下次更新前不再弹出"))

        btnConfirm := Theme.Add(this.GuiObj, "Button", "x375 yp-12 w100 Default", I18n.T("确定"))
        btnConfirm.OnEvent("Click", (*) => this._OnConfirm(chkDontShowAgain))

        this.GuiObj.OnEvent("Close", (*) => this._OnConfirm(chkDontShowAgain))

        this.GuiObj.Show()

        btnConfirm.Focus
    }

    static _OnConfirm(chkBox) {
        Logger.Info("ChangelogUI", "关闭更新公告，版本=" this.CurrentVersion "，不再提示=" (chkBox.Value ? "是" : "否"))
        if chkBox.Value {
            result := SettingsService.UpdatePersistedValue("DismissedChangelogVersion", this.CurrentVersion)
            if (!result.committed) {
                Logger.Warn("Changelog", "忽略版本保存失败：" result.message)
                MessageBox.Warning(I18n.T("更新公告已关闭，但忽略状态未能保存。下次启动可能会再次显示，请检查 Settings.ini 的写入权限。"), I18n.T("配置未保存"))
            }
        }
        Theme.Destroy(this.GuiObj)
    }
}
