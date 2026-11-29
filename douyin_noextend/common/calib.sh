#!/system/bin/sh
# 标定：把「内屏逻辑坐标」映射到触摸屏原始 abs 坐标
# 结果写入 /data/adb/dnxe/map，供 inject.sh 使用
QUIET=0
[ "$1" = "quiet" ] && QUIET=1
MAP=/data/adb/dnxe/map
CFG=/data/adb/dnxe/config
[ -f "$CFG" ] && . "$CFG"
TOUCH_NAME=${TOUCH_NAME:-ELAN Touchscreen}
[ -f "$MAP" ] && . "$MAP"

# 屏幕逻辑尺寸（优先 override）
SZ=$(wm size 2>/dev/null | grep -o 'Override size: [0-9]*x[0-9]*' | head -1 | sed 's/.*: //')
[ -z "$SZ" ] && SZ=$(wm size 2>/dev/null | grep -o 'Physical size: [0-9]*x[0-9]*' | head -1 | sed 's/.*: //')
W=${SZ%x*}
H=${SZ#*x}

# 从 getevent -pl 解析该触摸屏的 ABS_MT_POSITION_X/Y 范围
ABS=$(getevent -pl 2>/dev/null | awk -v name="$TOUCH_NAME" '
  /add device/ { keep = 0 }
  /^  name:/ { n = $0; sub(/.*name:[ \t]*/, "", n); gsub(/"/, "", n);
               if (index(n, name) > 0) keep = 1; else keep = 0 }
  keep && /ABS_MT_POSITION_X/ { s = $0; sub(/.*min /, "", s); sub(/,.*/, "", s); xmin = s + 0;
                                t = $0; sub(/.*max /, "", t); sub(/,.*/, "", t); xmax = t + 0 }
  keep && /ABS_MT_POSITION_Y/ { s = $0; sub(/.*min /, "", s); sub(/,.*/, "", s); ymin = s + 0;
                                t = $0; sub(/.*max /, "", t); sub(/,.*/, "", t); ymax = t + 0 }
  END { if (xmax != "" && ymax != "") printf "%d %d %d %d\n", xmin, xmax, ymin, ymax }
')

if [ -z "$ABS" ]; then
  echo "标定失败：未找到触摸设备 \"$TOUCH_NAME\" 的坐标范围" >&2
  exit 1
fi

set -- $ABS
XMIN=$1; XMAX=$2; YMIN=$3; YMAX=$4

cat > "$MAP" <<MAPEOF
# 自动生成：$(date '+%Y-%m-%d %H:%M:%S')
# 触摸设备=$TOUCH_NAME  逻辑尺寸=${W}x${H}
ABS_X_MIN=$XMIN
ABS_X_MAX=$XMAX
ABS_Y_MIN=$YMIN
ABS_Y_MAX=$YMAX
DISP_W=$W
DISP_H=$H
MAPEOF

rawx() { awk -v x="$1" -v a="$XMIN" -v b="$XMAX" -v w="$W" 'BEGIN{printf "%d", a + x*(b-a)/w}'; }
rawy() { awk -v y="$1" -v a="$YMIN" -v b="$YMAX" -v h="$H" 'BEGIN{printf "%d", a + y*(b-a)/h}'; }

if [ "$QUIET" = "0" ]; then
  echo "触摸设备 : $TOUCH_NAME"
  echo "abs 范围  : X[$XMIN,$XMAX]  Y[$YMIN,$YMAX]"
  echo "逻辑尺寸  : ${W}x${H}"
  echo "--- 关键点原始坐标 ---"
  echo "  屏幕镜像标题 (1280,570)  -> raw($(rawx 1280),$(rawy 570))"
  echo "  切换设备     (1263,636)  -> raw($(rawx 1263),$(rawy 636))"
  echo "  弹幕格       (1115,800)  -> raw($(rawx 1115),$(rawy 800))"
  echo "  投屏设置     (1161,945)  -> raw($(rawx 1161),$(rawy 945))"
  echo "  关闭扩展     (1427,945)  -> raw($(rawx 1427),$(rawy 945))"
  echo "已写入 $MAP"
fi
