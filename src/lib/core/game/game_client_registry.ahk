; == 游戏客户端实例注册表 ==
; 枚举运行中的 Arknights.exe 实例、维护 PID→区服缓存、仲裁前台客户端并发布事实事件；
; 前台是游戏内嵌网页窗口时按归属登记为对应客户端的附加窗口；
; 枚举/路径查询是慢路径，热键路径不得进入本模块的 IO 方法。

class GameClientRegistry {

    ; pid -> {pid, hwnd, exePath, serverId}
    static Clients := Map()
    static ClientList := []
    static ForegroundPid := 0
    static LastActiveServerId := ""
    static _LastForegroundPid := 0
    static _LastClientsSignature := ""
    static _Initialized := false
    static _RefreshScheduled := false
    static _RefreshInProgress := false

    ; 游戏内嵌网页窗口（平台进程）：可归属到某个游戏客户端，作为该客户端的附加窗口
    static ADDITIONAL_WINDOW := "ahk_exe PlatformProcess.exe"

    ; 返回内嵌网页窗口归属的游戏客户端 pid（不属于任何游戏客户端时返回 0）
    static AdditionalWindowGamePid(hwnd) {
        if !hwnd
            return 0
        owner := DllCall("GetAncestor", "Ptr", hwnd, "UInt", 3, "Ptr")  ; GA_ROOTOWNER
        if (!owner || owner = hwnd)
            return 0
        try parentPid := ProcessGetParent(WinGetPID(hwnd))
        catch TargetError
            return 0
        client := this.GetByPid(parentPid)
        return IsObject(client) && client.hwnd = owner ? parentPid : 0
    }

    ; 初始化
    static Init() {
        if (this._Initialized)
            return
        this._Initialized := true
        this.Refresh()
    }

    ; 是否有受管客户端在运行
    static HasClients() {
        return this.Clients.Count > 0
    }

    ; 客户端数组（副本）
    static GetClients() {
        result := []
        for client in this.ClientList
            result.Push(client)
        return result
    }

    ; 按 pid 查找客户端
    static GetByPid(pid) {
        if (this.Clients.Has(pid))
            return this.Clients[pid]
        return ""
    }

    ; 按 hwnd 查找客户端
    static GetByHwnd(hwnd) {
        for _, client in this.Clients {
            if (client.hwnd = hwnd)
                return client
        }
        return ""
    }

    ; 当前前台客户端
    static GetForegroundClient() {
        return this.GetByPid(this.ForegroundPid)
    }

    ; 当前前台区服 id
    static GetForegroundServerId() {
        client := this.GetForegroundClient()
        return client = "" ? "" : client.serverId
    }

    ; 本次运行中最近一次前台游戏的区服
    static GetLastActiveServerId() {
        return this.LastActiveServerId
    }

    ; 热键路径缓存未命中时投递一次异步补识别
    static ScheduleRefresh() {
        if (this._RefreshScheduled)
            return
        this._RefreshScheduled := true
        SetTimer ObjBindMethod(GameClientRegistry, "_DelayedRefresh"), -1
    }

    static _DelayedRefresh() {
        this._RefreshScheduled := false
        this.Refresh()
    }

    ; 刷新客户端列表与前台客户端（重入保护）
    static Refresh() {
        if (this._RefreshInProgress)
            return
        this._RefreshInProgress := true
        try {
            newClients := Map()
            try {
                hwnds := WinGetList("ahk_class UnityWndClass ahk_exe Arknights.exe")
                for hwnd in hwnds {
                    try pid := WinGetPID("ahk_id " hwnd)
                    catch Error
                        continue
                    if (pid = 0 || newClients.Has(pid))
                        continue
                    exePath := this._GetProcessPath(pid)
                    info := ServerProfile.FromExePath(exePath)
                    newClients[pid] := {
                        pid: pid,
                        hwnd: hwnd,
                        exePath: exePath,
                        serverId: info.serverId
                    }
                }
            } catch Error as e {
                Logger.Warn("GameClientRegistry", "枚举游戏客户端失败：" e.Message)
            }

            if (this._ClientsChanged(newClients)) {
                this.Clients := newClients
                this.ClientList := []
                for _, client in this.Clients
                    this.ClientList.Push(client)
                EventBus.Publish("GameClientsChanged", {clients: this.GetClients()})
                Logger.Info("GameClientRegistry", "客户端集合变化，当前数量=" this.ClientList.Length)
            } else {
                this.Clients := newClients
                this.ClientList := []
                for _, client in this.Clients
                    this.ClientList.Push(client)
            }

            this._RefreshForeground()
        } finally {
            this._RefreshInProgress := false
        }
    }

    ; 比较两个客户端集合是否一致
    static _ClientsChanged(newClients) {
        if (this.Clients.Count != newClients.Count)
            return true
        for pid, client in newClients {
            old := this.GetByPid(pid)
            if (old = "")
                return true
            if (old.hwnd != client.hwnd || old.exePath != client.exePath || old.serverId != client.serverId)
                return true
        }
        return false
    }

    ; 仲裁前台客户端并更新 GameTarget；内嵌网页窗口按归属视为其客户端的附加窗口
    static _RefreshForeground() {
        fgHwnd := DllCall("GetForegroundWindow", "Ptr")
        fgPid := 0
        DllCall("GetWindowThreadProcessId", "Ptr", fgHwnd, "UInt*", &fgPid)
        client := this.GetByPid(fgPid)

        surfacePid := 0
        if (fgHwnd && WinActive(this.ADDITIONAL_WINDOW) = fgHwnd) {
            try surfacePid := this.AdditionalWindowGamePid(fgHwnd)
            catch OSError as e
                Logger.Debug("GameClientRegistry", "查询内嵌窗口归属失败：" e.Message)
            if (surfacePid)
                client := this.GetByPid(surfacePid)
        }

        previousPid := this.ForegroundPid
        previousClient := this.GetByPid(previousPid)
        previousServerId := previousClient = "" ? "" : previousClient.serverId

        if (client != "") {
            this.ForegroundPid := client.pid
            GameTarget.Bind(client.hwnd, client.pid, client.exePath, client.serverId)
            if (surfacePid)
                GameTarget.SetAdditionalSurface(fgHwnd, surfacePid)
            else
                GameTarget.ClearAdditionalSurface()
        } else {
            this.ForegroundPid := 0
            GameTarget.Unbind()
        }

        if (client != "" && client.serverId != "" && client.serverId != "Unknown")
            this.LastActiveServerId := client.serverId
        if (this.ForegroundPid != previousPid) {
            EventBus.Publish("ForegroundClientChanged", {
                pid: this.ForegroundPid,
                hwnd: client = "" ? "" : client.hwnd,
                serverId: client = "" ? "" : client.serverId,
                previousServerId: previousServerId
            })
        }
    }

    ; 获取进程路径（ProcessGetPath 失败降级 WMI）
    static _GetProcessPath(pid) {
        try {
            path := ProcessGetPath(pid)
            if (path != "")
                return path
        } catch Error as e {
            Logger.Warn("GameClientRegistry", "ProcessGetPath 异常 (pid=" pid "): " e.Message)
        }
        return this._GetProcessPathByWmi(pid)
    }

    ; WMI 降级查询
    static _GetProcessPathByWmi(pid) {
        try {
            wmi := ComObject("winmgmts:{impersonationLevel=impersonate}!\\.\root\cimv2")
            query := "SELECT ExecutablePath FROM Win32_Process WHERE ProcessId = " pid
            for process in wmi.ExecQuery(query) {
                path := Trim(process.ExecutablePath)
                if (path != "")
                    return path
            }
            return ""
        } catch Error as e {
            Logger.Error("GameClientRegistry", "WMI 查询失败: " e.Message)
            return ""
        }
    }
}
