# 从 `dumpsys window windows` 中找出「指定包 + PRESENTATION + 非主屏」的窗口
# 输出：命中打印一行 WINDOW_HIT，未命中不输出（调用方用 grep -q 判定）
# 用法：awk -v pkg=com.ss.android.ugc.aweme -v dmin=1 -f detect.awk
#
# 块结构说明：每个窗口以 "  Window #N ..." 开头，紧跟一行 "mDisplayId=<id> mSession=..."
# 该行才是窗口真实所属 display。块内/块尾还会出现 CustomLetterboxEnhancedController
# (mDisplayId=0/6) 等统计行，必须只认块内【首个】 mDisplayId，否则会被覆盖成 0 而漏判。
function flush_block() {
    if (found) return
    if (ispkg && ispres && disp != "" && (disp + 0) >= (dmin + 0)) {
        print "WINDOW_HIT"
        found = 1
    }
}
/^  Window #[0-9]+ / {
    flush_block()
    if (found) exit
    ispkg = 0; ispres = 0; disp = ""; locked = 0
    next
}
{
    if (index($0, "package=" pkg) > 0) ispkg = 1
    if (index($0, "ty=PRESENTATION") > 0) ispres = 1
    if (index($0, "mDisplayId=") > 0) {
        line = $0
        sub(/.*mDisplayId=/, "", line)
        sub(/[^0-9].*$/, "", line)
        if (line != "") {
            # 窗口属性行（"    mDisplayId=8 mSession=..."）是权威来源，直接定案并加锁；
            # 其它统计行只在尚未定案时兜底，且永不再覆盖已锁定的值。
            if (index($0, "mSession=") > 0) { disp = line; locked = 1 }
            else if (!locked && disp == "") { disp = line }
        }
    }
}
END {
    # exit 会跳到 END，flush_block 内的 found 守卫保证不会重复打印
    if (!found) flush_block()
}
