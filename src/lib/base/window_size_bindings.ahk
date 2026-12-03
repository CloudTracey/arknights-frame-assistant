; == 一键窗口尺寸的配置格式 ==
class WindowSizeBindings {
    static Targets := ["full", "720", "1080", "1440", "custom", "pinned"]
    static Presets := [[1280, 720], [1920, 1080], [2560, 1440]]

    static NewRow(target := "full") => {key:"", target:target, size:""}

    static Dimensions(text) {
        if RegExMatch(text, "i)^\s*(\d{1,5})\s*[x×*]\s*(\d{1,5})\s*$", &m)
            && Integer(m[1]) >= 1 && Integer(m[1]) <= 32767 && Integer(m[2]) >= 1 && Integer(m[2]) <= 32767
            return [Integer(m[1]), Integer(m[2])]
        return 0
    }

    static TargetIndex(target) {
        for i, id in this.Targets {
            if id = target
                return i
        }
        return 0
    }

    static _Escape(s) => StrReplace(StrReplace(StrReplace(s, "%", "%25"), "|", "%7C"), ";", "%3B")
    static _Unescape(s) => StrReplace(StrReplace(StrReplace(s, "%3B", ";"), "%7C", "|"), "%25", "%")

    static Read(text) {
        rows := []
        if StrLen(text) {
            for record in StrSplit(text, ";") {
                fields := StrSplit(record, "|")
                if fields.Length = 3 && this.TargetIndex(fields[1])
                    rows.Push({target:fields[1], key:this._Unescape(fields[2]), size:this._Unescape(fields[3])})
            }
        }
        while rows.Length < 2
            rows.Push(this.NewRow(rows.Length ? "1080" : "full"))
        return rows
    }

    static Record(row) => row.target "|" this._Escape(row.key) "|" this._Escape(row.size)

    static Write(rows) {
        text := ""
        for row in rows
            text .= (StrLen(text) ? ";" : "") this.Record(row)
        return text = "full||;1080||" ? "" : text
    }

    static Fits(size, limits) {
        if !IsObject(size) || !IsObject(limits) || size.Length != 2
            return false
        w := size[1], h := size[2]
        return IsInteger(w) && IsInteger(h) && w >= limits.minW && h >= limits.minH && w <= limits.maxW && h <= limits.maxH
            && w+1 >= h*limits.minRatio && w-1 <= h*limits.maxRatio
    }

    static RowFits(row, limits, pinned) {
        if row.target = "custom"
            return (!StrLen(row.key) && !StrLen(row.size)) || this.Fits(this.Dimensions(row.size), limits)
        if !StrLen(row.key) || row.target = "full"
            return true
        if row.target = "pinned"
            return !StrLen(pinned) || this.Fits(this.Dimensions(pinned), limits)
        index := this.TargetIndex(row.target)
        return index >= 2 && index <= 4 && this.Fits(this.Presets[index-1], limits)
    }

}
