; == 窗口工具 ==

; 获取游戏窗口 Client 区域尺寸
SafeWinGetClientPos(&ww, &wh) {
    try {
        WinGetClientPos ,, &ww, &wh, GameTarget.WinTitle()
        return true
    } catch TargetError {
        return false
    }
}

; 安全像素搜索
SafePixelSearch(&FoundX, &FoundY, LX, UY, RX, DY, ColorID, Variation := 0) {
    if !_GetGameClientOrigin(&ox, &oy) {
        FoundX := "", FoundY := ""
        return false
    }
    LX += ox, RX += ox, UY += oy, DY += oy
    prevMode := CoordMode("Pixel", "Screen")
    try {
        if _SearchRectOffScreen(LX, UY, RX, DY) {
            FoundX := "", FoundY := ""
            _LogSearchError("PixelSearch", "搜索区域完全在可见桌面之外")
            return false
        }
        if PixelSearch(&FoundX, &FoundY, LX, UY, RX, DY, ColorID, Variation) {
            FoundX -= ox, FoundY -= oy
            return true
        }
        return false
    } catch OSError as e {
        FoundX := "", FoundY := ""
        _LogSearchError("PixelSearch", e.Message, e.Number)
        return false
    } finally {
        CoordMode("Pixel", prevMode)
    }
}

; 安全图像搜索
SafeImageSearch(&FoundX, &FoundY, LX, UY, RX, DY, ImageFile) {
    if !_GetGameClientOrigin(&ox, &oy) {
        FoundX := "", FoundY := ""
        return false
    }
    LX += ox, RX += ox, UY += oy, DY += oy
    prevMode := CoordMode("Pixel", "Screen")
    try {
        if _SearchRectOffScreen(LX, UY, RX, DY) {
            FoundX := "", FoundY := ""
            _LogSearchError("ImageSearch", "搜索区域完全在可见桌面之外")
            return false
        }
        if ImageSearch(&FoundX, &FoundY, LX, UY, RX, DY, ImageFile) {
            FoundX -= ox, FoundY -= oy
            return true
        }
        return false
    } catch OSError as e {
        FoundX := "", FoundY := ""
        _LogSearchError("ImageSearch", e.Message, e.Number)
        return false
    } catch ValueError as e {
        FoundX := "", FoundY := ""
        _LogSearchError("ImageSearch", e.Message)
        return false
    } finally {
        CoordMode("Pixel", prevMode)
    }
}

; 获取游戏窗口客户区左上角的屏幕坐标
_GetGameClientOrigin(&ox, &oy) {
    try {
        WinGetClientPos &ox, &oy,,, GameTarget.WinTitle()
        return true
    } catch TargetError {
        return false
    }
}

; 判断屏幕坐标的搜索矩形是否完全在虚拟屏幕之外
_SearchRectOffScreen(FX1, FY1, FX2, FY2) {
    try {
        x1 := Min(FX1, FX2), x2 := Max(FX1, FX2)
        y1 := Min(FY1, FY2), y2 := Max(FY1, FY2)
        vx := DllCall("GetSystemMetrics", "Int", 76)  ; SM_XVIRTUALSCREEN
        vy := DllCall("GetSystemMetrics", "Int", 77)  ; SM_YVIRTUALSCREEN
        vr := vx + DllCall("GetSystemMetrics", "Int", 78)  ; SM_CXVIRTUALSCREEN
        vb := vy + DllCall("GetSystemMetrics", "Int", 79)  ; SM_CYVIRTUALSCREEN
        return (x2 < vx || x1 > vr || y2 < vy || y1 > vb)
    } catch OSError {
        return false
    }
}

; 搜索失败日志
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
