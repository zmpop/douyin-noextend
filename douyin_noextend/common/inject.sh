#!/system/bin/sh
# 原生触摸注入：按传入的「内屏逻辑坐标」换算成 abs 原始值后，直接写触摸屏设备节点
# 用 MT 协议 B 完整触点序列，与真实手指事件在系统侧无法区分
# 用法：inject.sh <逻辑X> <逻辑Y> [按住毫秒] [raw]
X=$1; Y=$2; HOLD=${3:-90}; MODE=$4
MAP=/data/adb/dnxe/map
CFG=/data/adb/dnxe/config
[ -f "$CFG" ] && . "$CFG"
[ -f "$MAP" ] && . "$MAP"
DEV=${TOUCH_DEV:-/dev/input/event10}

if [ "$MODE" = "raw" ]; then
  RX=$X; RY=$Y
else
  if [ -z "$DISP_W" ] || [ -z "$ABS_X_MAX" ]; then
    echo "缺少标定数据，请先执行 calib.sh" >&2
    exit 1
  fi
  RX=$(awk -v x="$X" -v a="$ABS_X_MIN" -v b="$ABS_X_MAX" -v w="$DISP_W" 'BEGIN{printf "%d", a + x*(b-a)/w}')
  RY=$(awk -v y="$Y" -v a="$ABS_Y_MIN" -v b="$ABS_Y_MAX" -v h="$DISP_H" 'BEGIN{printf "%d", a + y*(b-a)/h}')
fi

[ -w "$DEV" ] || { echo "无写权限: $DEV（需 root）" >&2; exit 1; }

# tracking id 必须在同一次按下内唯一、且相邻两次点击不同。
# 只用秒级时间戳会在 1 秒内的多次点击间重复（内核把它们合并成同一触点）。
# 每次 inject.sh 都是独立进程，$$ 天然不同；再叠加秒数防止 pid 回绕后撞车。
SEC=$(date +%s 2>/dev/null); case "$SEC" in ''|*[!0-9]*) SEC=0 ;; esac
TID=$(( ( $$ * 31 + SEC ) % 65535 + 1 ))
HOLD_S=$(awk -v ms="$HOLD" 'BEGIN{printf "%.3f", ms/1000}')

sendevent "$DEV" 3 47 0          # ABS_MT_SLOT
sendevent "$DEV" 3 57 "$TID"     # ABS_MT_TRACKING_ID
sendevent "$DEV" 3 53 "$RX"      # ABS_MT_POSITION_X
sendevent "$DEV" 3 54 "$RY"      # ABS_MT_POSITION_Y
sendevent "$DEV" 3 48 60         # ABS_MT_TOUCH_MAJOR
sendevent "$DEV" 1 330 1         # BTN_TOUCH DOWN
sendevent "$DEV" 0 0 0           # SYN_REPORT
sleep "$HOLD_S"
sendevent "$DEV" 3 57 -1         # 抬笔
sendevent "$DEV" 1 330 0
sendevent "$DEV" 0 0 0           # SYN_REPORT
exit 0
