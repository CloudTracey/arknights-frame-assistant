; == 窗口工具 ==

; 获取游戏窗口 Client 区域尺寸（窗口不存在返回 false）
SafeWinGetClientPos(&ww, &wh) {
    try {
        WinGetClientPos ,, &ww, &wh, GameTarget.WinTitle()
        return true
    } catch TargetError {
        return false
    }
}

; 安全像素搜索（GDI 失败按未命中处理，不打断调用方定时器）
SafePixelSearch(&FoundX, &FoundY, LX, UY, RX, DY, ColorID, Variation := 0) {
    if _SearchRectOffScreen(LX, UY, RX, DY) {
        FoundX := "", FoundY := ""
        _LogSearchError("PixelSearch", "搜索区域完全在可见桌面之外")
        return false
    }
    try {
        return PixelSearch(&FoundX, &FoundY, LX, UY, RX, DY, ColorID, Variation)
    } catch OSError as e {
        FoundX := "", FoundY := ""
        _LogSearchError("PixelSearch", e.Message, e.Number)
        return false
    }
}

; 安全图像搜索；选项（容差/缩放）前缀拼在 ImageFile 内（如 "*90 " path）
SafeImageSearch(&FoundX, &FoundY, LX, UY, RX, DY, ImageFile) {
    if _SearchRectOffScreen(LX, UY, RX, DY) {
        FoundX := "", FoundY := ""
        _LogSearchError("ImageSearch", "搜索区域完全在可见桌面之外")
        return false
    }
    try {
        return ImageSearch(&FoundX, &FoundY, LX, UY, RX, DY, ImageFile)
    } catch OSError as e {
        FoundX := "", FoundY := ""
        _LogSearchError("ImageSearch", e.Message, e.Number)
        return false
    } catch ValueError as e {
        FoundX := "", FoundY := ""
        _LogSearchError("ImageSearch", e.Message)
        return false
    }
}

; 判断搜索矩形是否完全在虚拟屏幕之外（不确定时返回 false，交 PixelSearch 自身兜底）
_SearchRectOffScreen(FX1, FY1, FX2, FY2) {
    try {
        x1 := Min(FX1, FX2), x2 := Max(FX1, FX2)
        y1 := Min(FY1, FY2), y2 := Max(FY1, FY2)
        ox := 0, oy := 0
        if (A_CoordModePixel != "Screen") {
            fg := DllCall("GetForegroundWindow", "Ptr")
            if (fg && !DllCall("IsIconic", "Ptr", fg)) {
                if (A_CoordModePixel = "Window") {
                    WinGetPos &wx, &wy,,, "ahk_id " fg
                } else { ; Client
                    WinGetClientPos &wx, &wy,,, "ahk_id " fg
                }
                ox := wx, oy := wy
            }
        }
        x1 += ox, x2 += ox, y1 += oy, y2 += oy
        vx := DllCall("GetSystemMetrics", "Int", 76)  ; SM_XVIRTUALSCREEN
        vy := DllCall("GetSystemMetrics", "Int", 77)  ; SM_YVIRTUALSCREEN
        vr := vx + DllCall("GetSystemMetrics", "Int", 78)  ; SM_CXVIRTUALSCREEN
        vb := vy + DllCall("GetSystemMetrics", "Int", 79)  ; SM_CYVIRTUALSCREEN
        return (x2 < vx || x1 > vr || y2 < vy || y1 > vb)
    } catch TargetError {
        return false
    } catch OSError {
        return false
    }
}

; 搜索失败日志（60 秒节流）
_LogSearchError(kind, message, code := "") {
    static _NextWarnTick := 0
    if (A_TickCount < _NextWarnTick)
        return
    _NextWarnTick := A_TickCount + 60000
    detail := kind " 失败：" message (code != "" ? "（错误码 " code "）" : "")
    Logger.Warn("ScreenSearch", detail)
}

; 判断鼠标是否在游戏 Client 区域内
IsMouseInClient() {
    MouseGetPos , &ypos, &hwnd
    gameHwnd := WinExist(GameTarget.WinTitle())
    if !(hwnd == gameHwnd)
        return false
    if ypos < 0
        return false
    return true
}

; 判断纯键名是否为鼠标键/滚轮（HotkeyContext 的悬停判定分支用）
IsMouseKey(pureKey) {
    return pureKey ~= "i)^(lbutton|rbutton|mbutton|xbutton1|xbutton2|wheel)"
}
