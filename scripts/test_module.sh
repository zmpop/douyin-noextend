#!/bin/bash
cd /d/WorkBuddy_temp/2026-11-27-20-01-19
M=douyin_noextend
PASS=0; FAIL=0
chk() { if [ "$1" = "0" ]; then echo "PASS  $2"; PASS=$((PASS+1)); else echo "FAIL  $2"; FAIL=$((FAIL+1)); fi; }

echo "=== 1) 全部 shell 语法检查 ==="
for f in $(find $M -name '*.sh' -o -name 'update-binary' | sort); do
  if sh -n "$f" 2>err.txt; then chk 0 "$f"; else chk 1 "$f -> $(cat err.txt)"; fi
done

echo "=== 2) 配置语法与取值（含空格值必须可 source） ==="
CFG=$M/common/config.default
if sh -n "$CFG" 2>err.txt; then chk 0 "config.default 语法"; else chk 1 "config.default 语法 -> $(cat err.txt)"; fi
# 用纯 sh source，检查 TOUCH_NAME 是否为完整带空格值且无报错
OUT=$(sh -c ". ./$CFG; echo \"[\$TOUCH_NAME]|\$PKG|\$FALLBACK|\$REVEAL_FIRST\"" 2>srcerr.txt)
SRCERR=$(cat srcerr.txt)
echo "  source 结果: $OUT"
[ "$OUT" = "[ELAN Touchscreen]|com.ss.android.ugc.aweme|back,forcestop|0" ] && chk 0 "TOUCH_NAME 带空格值完整" || chk 1 "TOUCH_NAME 取值错误: $OUT"
[ -z "$SRCERR" ] && chk 0 "source 无 stderr（曾报 Touchscreen: inaccessible）" || chk 1 "source 有 stderr: $SRCERR"
OUT2=$(sh -c ". ./$M/common/lsp.default; echo \"\$ENABLED\$L1\$L1B\$L2\$L3\$LOG\"" 2>srcerr2.txt)
[ "$OUT2" = "111111" ] && chk 0 "lsp.default 六键全开" || chk 1 "lsp.default 取值: $OUT2"
[ -z "$(cat srcerr2.txt)" ] && chk 0 "lsp.default source 无报错" || chk 1 "lsp.default 报错"

echo "=== 3) 检测器 · 阳性样本（真实 dump，aweme PRESENTATION / mDisplayId=8） ==="
OUT=$(awk -v pkg=com.ss.android.ugc.aweme -v dmin=1 -f $M/common/detect.awk win.txt)
[ "$OUT" = "WINDOW_HIT" ] && chk 0 "阳性命中且只输出一行" || chk 1 "阳性: [$OUT]"
LINES=$(awk -v pkg=com.ss.android.ugc.aweme -v dmin=1 -f $M/common/detect.awk win.txt | wc -l)
[ "$LINES" -eq 1 ] && chk 0 "无 exit->END 重复输出" || chk 1 "输出 $LINES 行"

echo "=== 4) 检测器 · 阴性A：阈值 dmin=9（display 8 不算副屏） ==="
OUT=$(awk -v pkg=com.ss.android.ugc.aweme -v dmin=9 -f $M/common/detect.awk win.txt)
[ -z "$OUT" ] && chk 0 "未命中（符合预期）" || chk 1 "误报: $OUT"

echo "=== 5) 检测器 · 阴性B：PRESENTATION 改普通窗口类型 ==="
sed 's/ty=PRESENTATION/ty=BASE_APPLICATION/' win.txt > win_neg.txt
OUT=$(awk -v pkg=com.ss.android.ugc.aweme -v dmin=1 -f $M/common/detect.awk win_neg.txt)
[ -z "$OUT" ] && chk 0 "未命中（符合预期）" || chk 1 "误报: $OUT"

echo "=== 6) 检测器 · 阴性C：换成别的包名 ==="
OUT=$(awk -v pkg=com.tencent.mm -v dmin=1 -f $M/common/detect.awk win.txt)
[ -z "$OUT" ] && chk 0 "未命中（符合预期）" || chk 1 "误报: $OUT"

echo "=== 7) 检测器 · 抗干扰：块内注入 mDisplayId=0 统计行，仍须命中 ==="
# 在 PRESENTATION 窗口块内、窗口属性行之后插入一行干扰，验证 locked 逻辑
python3 - <<'PY'
d=open('win.txt',encoding='utf-8',errors='replace').read().splitlines()
out=[]; inp=False
for l in d:
    out.append(l)
    if 'ty=PRESENTATION' in l: inp=True
    if inp and 'WindowStateAnimator' in l:
        out.append('    CustomLetterboxEnhancedController(mDisplayId=0)')
        out.append('    CustomLetterboxEnhancedController(mDisplayId=6)')
        inp=False
open('win_noise.txt','w',encoding='utf-8').write('\n'.join(out)+'\n')
PY
OUT=$(awk -v pkg=com.ss.android.ugc.aweme -v dmin=1 -f $M/common/detect.awk win_noise.txt)
[ "$OUT" = "WINDOW_HIT" ] && chk 0 "干扰行未覆盖 displayId=8" || chk 1 "被干扰覆盖: [$OUT]"

echo "=== 8) 检测器 · 阴性D：主屏(displayId=0)的 PRESENTATION 不算命中 ==="
# 把窗口属性行的 mDisplayId=8 改成 0，其余保留
sed 's/mDisplayId=8 mSession=/mDisplayId=0 mSession=/' win.txt > win_main.txt
OUT=$(awk -v pkg=com.ss.android.ugc.aweme -v dmin=1 -f $M/common/detect.awk win_main.txt)
[ -z "$OUT" ] && chk 0 "主屏 PRESENTATION 未命中" || chk 1 "主屏误报: $OUT"

echo "=== 9) 检测器耗时（真实 dump 486 行，5 次） ==="
t0=$(date +%s%N)
for i in 1 2 3 4 5; do awk -v pkg=com.ss.android.ugc.aweme -v dmin=1 -f $M/common/detect.awk win.txt >/dev/null; done
t1=$(date +%s%N)
echo "  5 次解析共 $(( (t1-t0)/1000000 )) ms"

echo "=== 10) Java 源码静态检查（括号配平 / 关键符号） ==="
J=$M/lsposed/app/src/main/java/com/workbuddy/dnxe/lsposed/HookEntry.java
python3 - <<PY
s=open("$J",encoding='utf-8').read()
o=s.count('{'); c=s.count('}')
print("  { =",o," } =",c)
raise SystemExit(0 if o==c else 1)
PY
chk $? "HookEntry.java 花括号配平"
for kw in 'IXposedHookLoadPackage' 'handleLoadPackage' 'TYPE_PRESENTATION = 2037' 'hookDisplayManager' 'hookDisplayManagerGlobal' 'hookWindowManager' 'hookPresentation' 'getDisplayIds' 'WindowManagerGlobal' 'lsp.conf' 'dnxe_lsp.conf'; do
  grep -q "$kw" "$J" && chk 0 "含 $kw" || chk 1 "缺 $kw"
done
# 配置路径一致性：Java 与 customize.sh 必须是同一个路径
JP=$(grep -o '/data/local/tmp/dnxe_lsp.conf' "$J" | head -1)
CP=$(grep -o '/data/local/tmp/dnxe_lsp.conf' "$M/customize.sh" | head -1)
[ -n "$JP" ] && [ "$JP" = "$CP" ] && chk 0 "Java/customize.sh 配置路径一致" || chk 1 "配置路径不一致: [$JP] vs [$CP]"

echo "=== 11) 关键工程文件齐备 ==="
for f in module.prop customize.sh service.sh uninstall.sh action.sh README.txt \
         common/config.default common/lsp.default common/detect.awk common/calib.sh common/inject.sh common/dnxe.sh \
         lsposed/build.gradle lsposed/settings.gradle lsposed/build.sh lsposed/setup_build.sh lsposed/README-build.txt \
         lsposed/app/build.gradle lsposed/app/src/main/AndroidManifest.xml \
         lsposed/app/src/main/assets/xposed_init \
         lsposed/app/src/main/java/com/workbuddy/dnxe/lsposed/HookEntry.java \
         lsposed/app/src/main/res/values/arrays.xml \
         lsposed/app/src/main/resources/META-INF/xposed/scope.list \
         META-INF/com/google/android/update-binary META-INF/com/google/android/updater-script; do
  [ -s "$M/$f" ] && chk 0 "存在且非空 $f" || chk 1 "缺失/空 $f"
done

echo "=== 12) Gradle 脚本必须纯 ASCII 且无 '#' 行注释（Groovy 不支持 # 注释；非 UTF-8 locale 下中文注释也会炸） ==="
for f in lsposed/build.gradle lsposed/settings.gradle lsposed/app/build.gradle; do
  if LC_ALL=C grep -qP '[^\x00-\x7F]' "$M/$f"; then chk 1 "$f 含非 ASCII 字符"; else chk 0 "$f 纯 ASCII"; fi
  if grep -q '^[[:space:]]*#' "$M/$f"; then chk 1 "$f 含 Groovy 非法的 # 行注释"; else chk 0 "$f 无 # 行注释"; fi
done
grep -q "api.xposed.info" "$M/lsposed/settings.gradle" && chk 0 "settings.gradle 声明 Xposed 官方仓库" || chk 1 "settings.gradle 缺 api.xposed.info 仓库"

echo "=== 13) 传统 Xposed 模块入口（禁止 java_init.list） ==="
JI=$M/lsposed/app/src/main/resources/META-INF/xposed/java_init.list
[ ! -e "$JI" ] && chk 0 "无 META-INF/xposed/java_init.list（否则 LSPosed 按现代 API 加载并跳过入口类）" || chk 1 "存在 java_init.list：模块会被 LSPosed 跳过"
XI=$M/lsposed/app/src/main/assets/xposed_init
[ "$(tr -d '\r' < "$XI")" = "com.workbuddy.dnxe.lsposed.HookEntry" ] && chk 0 "xposed_init 指向 HookEntry" || chk 1 "xposed_init 内容错误"
grep -q '^minApiVersion=82' "$M/lsposed/app/src/main/resources/META-INF/xposed/module.prop" && chk 0 "module.prop minApiVersion=82（与 Xposed API 82 一致）" || chk 1 "module.prop API 版本不符"

echo ""
echo "========== 合计 PASS=$PASS  FAIL=$FAIL =========="
[ "$FAIL" -eq 0 ]
