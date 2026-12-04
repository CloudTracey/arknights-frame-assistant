; == 一键窗口尺寸的配置格式 ==
class WindowSizeBindings {
    ; id 是直达键的存储值；mode 是旧版 INI 的还原模式编号，不随直达菜单排序改变。
    static Follow := {id:"recent", label:"跟随最近窗口", mode:1}
    static Targets := [
        {id:"full", label:"全屏"},
        {id:"720", label:"720p", size:[1280, 720], mode:2},
        {id:"1080", label:"1080p", size:[1920, 1080], mode:3},
        {id:"1440", label:"2K", size:[2560, 1440], mode:4},
        {id:"custom", label:"自定义尺寸", mode:5},
        {id:"pinned", label:"已固定的尺寸"}
    ]

    static NewRow(target := "full") => {key:"", target:target, size:""}

    static Dimensions(text) {
        if RegExMatch(text, "i)^\s*(\d{1,5})\s*[x×*]\s*(\d{1,5})\s*$", &m)
            && Integer(m[1]) >= 1 && Integer(m[1]) <= 32767 && Integer(m[2]) >= 1 && Integer(m[2]) <= 32767
            return [Integer(m[1]), Integer(m[2])]
        return 0
    }

    static TargetIndex(target) {
        for i, option in this.Targets {
            if option.id = target
                return i
        }
        return 0
    }

    static RestoreTarget(mode) {
        for option in this.Targets {
            if option.HasOwnProp("mode") && option.mode = mode
                return option
        }
        return this.Follow
    }

    static Labels(restore := false) {
        labels := restore ? [I18n.T(this.Follow.label)] : []
        for option in this.Targets {
            if restore && !option.HasOwnProp("mode")
                continue
            if option.HasOwnProp("size")
                label := restore ? option.size[1] " × " option.size[2] : option.label
            else
                label := I18n.T(option.label)
            if restore {
                labels.Length := Max(labels.Length, option.mode)
                labels[option.mode] := label
            } else
                labels.Push(label)
        }
        return labels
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

    static ResolveSize(row, pinned) {
        if row.target = "custom"
            return this.Dimensions(row.size)
        if row.target = "pinned"
            return this.Dimensions(pinned)
        index := this.TargetIndex(row.target)
        return index && this.Targets[index].HasOwnProp("size") ? this.Targets[index].size : 0
    }

    static RowFits(row, limits, pinned) {
        if row.target = "full" || (row.target = "pinned" && !StrLen(pinned))
            return true
        if !StrLen(row.key) && (row.target != "custom" || !StrLen(row.size))
            return true
        return this.Fits(this.ResolveSize(row, pinned), limits)
    }
}
