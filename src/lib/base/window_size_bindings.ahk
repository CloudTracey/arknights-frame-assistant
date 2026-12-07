; 快捷键行使用稳定目标标识，界面顺序与预设尺寸由同一张表给出。
class WindowSizeBindings {
    static Options := [{id:"recent"}, {id:"720", size:[1280,720]}, {id:"1080", size:[1920,1080]},
        {id:"1440", size:[2560,1440]}, {id:"custom"}]

    static Index(id) {
        for i, option in this.Options
            if option.id = id
                return i
        return 0
    }

    static Row(target := "recent", key := "", size := "") => {target:target, key:key, size:size}

    static Read(text) {
        rows := []
        for entry in StrSplit(text, ";") {
            f := StrSplit(entry, "|")
            if f.Length = 3 && this.Index(f[1])
                rows.Push(this.Row(f[1], StrReplace(StrReplace(StrReplace(f[2], "%3B", ";"), "%7C", "|"), "%25", "%"), f[3]))
        }
        while rows.Length < 2
            rows.Push(this.Row(rows.Length ? "1080" : "720"))
        return rows
    }

    static Write(rows) {
        text := ""
        for row in rows {
            key := StrReplace(StrReplace(StrReplace(row.key, "%", "%25"), "|", "%7C"), ";", "%3B")
            size := row.target = "custom" ? row.size : ""
            text .= (StrLen(text) ? ";" : "") row.target "|" key "|" size
        }
        return text
    }

    static Dimensions(text) {
        parts := StrSplit(text, "x")
        return parts.Length = 2 && Config.ValidWindowSize(parts[1], parts[2]) ? [Integer(parts[1]), Integer(parts[2])] : 0
    }

    static ValidDraft() {
        if Config.GetImportant("WindowRestoreTarget") = "custom"
            && !Config.ValidWindowSize(Config.GetImportant("WindowCustomWidth"), Config.GetImportant("WindowCustomHeight"))
            return false
        for row in this.Read(Config.GetImportant("WindowQuickLayout"))
            if row.target = "custom" && !this.Dimensions(row.size)
                return false
        return true
    }
}
