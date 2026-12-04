; == 窗口切换期间保持上一帧，图像仅驻留在内存 ==
class WindowTransitionPreview {
    static ULW_OPAQUE := 0x4
    static Freeze(hwnd, source, rect) {
        if DllCall("GetForegroundWindow", "Ptr") != hwnd || source.w < 1 || source.h < 1
            return 0
        if source.x < rect.x || source.y < rect.y || source.x+source.w > rect.x+rect.w || source.y+source.h > rect.y+rect.h
            return 0
        p := WindowTransitionPreview()
        screen := DllCall("GetDC", "Ptr", 0, "Ptr"), dc := 0, bmp := 0, old := 0
        if !screen
            return 0
        try {
            dc := DllCall("gdi32\CreateCompatibleDC", "Ptr", screen, "Ptr")
            bmp := DllCall("gdi32\CreateCompatibleBitmap", "Ptr", screen, "Int", rect.w, "Int", rect.h, "Ptr")
            if !dc || !bmp
                throw OSError()
            old := DllCall("gdi32\SelectObject", "Ptr", dc, "Ptr", bmp, "Ptr")
            if !old || old = -1
                throw OSError()
            if GameWindowMode._Same(source, rect) {
                if !DllCall("gdi32\BitBlt", "Ptr", dc, "Int", 0, "Int", 0, "Int", rect.w, "Int", rect.h,
                    "Ptr", screen, "Int", source.x, "Int", source.y, "UInt", 0xCC0020)
                    throw OSError()
            } else {
                scale := Min(rect.w/source.w, rect.h/source.h)
                w := Max(1, Round(source.w*scale)), h := Max(1, Round(source.h*scale))
                if (w != rect.w || h != rect.h)
                    && !DllCall("gdi32\PatBlt", "Ptr", dc, "Int", 0, "Int", 0, "Int", rect.w, "Int", rect.h, "UInt", 0x42)
                    throw OSError()
                DllCall("gdi32\SetStretchBltMode", "Ptr", dc, "Int", 4)
                DllCall("gdi32\SetBrushOrgEx", "Ptr", dc, "Int", 0, "Int", 0, "Ptr", 0)
                if !DllCall("gdi32\StretchBlt", "Ptr", dc, "Int", (rect.w-w)//2, "Int", (rect.h-h)//2, "Int", w, "Int", h,
                    "Ptr", screen, "Int", source.x, "Int", source.y, "Int", source.w, "Int", source.h, "UInt", 0xCC0020)
                    throw OSError()
            }
            if DllCall("GetForegroundWindow", "Ptr") != hwnd
                return 0
            p.game := hwnd
            p.cover := Gui("+Owner" hwnd " -Caption +ToolWindow +E0x080800A0 -DPIScale", "AFA Window Transition")
            id := p.cover.Hwnd, pos := Buffer(8), sz := Buffer(8), origin := Buffer(8, 0)
            NumPut("Int", rect.x, "Int", rect.y, pos), NumPut("Int", rect.w, "Int", rect.h, sz)
            flag := Buffer(4), NumPut("Int", 1, flag)
            DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", id, "UInt", 3, "Ptr", flag, "UInt", 4)
            if !DllCall("UpdateLayeredWindow", "Ptr", id, "Ptr", screen, "Ptr", pos, "Ptr", sz,
                "Ptr", dc, "Ptr", origin, "UInt", 0, "Ptr", 0, "UInt", this.ULW_OPAQUE)
                throw OSError()
            if DllCall("GetForegroundWindow", "Ptr") != hwnd {
                p.Hide()
                return 0
            }
            if !DllCall("SetWindowPos", "Ptr", id, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x253)
                throw OSError()
            p.started := A_TickCount
            p.guard := ObjBindMethod(p, "_CheckFocus")
            SetTimer(p.guard, 30)
            DllCall("dwmapi\DwmFlush")
            return p
        } catch Error as e {
            Logger.Warn("WindowMode", "过渡画面不可用：" e.Message)
            p.Hide()
            return 0
        } finally {
            if old && old != -1
                DllCall("gdi32\SelectObject", "Ptr", dc, "Ptr", old)
            if bmp
                DllCall("gdi32\DeleteObject", "Ptr", bmp)
            if dc
                DllCall("gdi32\DeleteDC", "Ptr", dc)
            DllCall("ReleaseDC", "Ptr", 0, "Ptr", screen)
        }
    }

    _CheckFocus() {
        if DllCall("GetForegroundWindow", "Ptr") != this.game || A_TickCount - this.started > 650
            this.Hide()
    }

    Hide() {
        try {
            if this.HasOwnProp("guard")
                SetTimer(this.DeleteProp("guard"), 0)
        } finally {
            if this.HasOwnProp("cover")
                this.DeleteProp("cover").Destroy()
        }
    }
}
