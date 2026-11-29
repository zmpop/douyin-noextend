#!/system/bin/sh
# 点 Magisk 模块「操作」时执行：状态查询 / 开关 / 标定 / 立即关闭
CFG=/data/adb/dnxe/config
MAP=/data/adb/dnxe/map
LOG=/data/adb/dnxe/log
PIDF=/data/adb/dnxe/daemon.pid
MODDIR=${0%/*}
. "$CFG" 2>/dev/null
[ -f "$MAP" ] && . "$MAP"

status() {
  echo "===== 抖音大屏扩展拦截 ====="
  echo "配置       : $CFG"
  echo "启用       : $ENABLED   MODE=$MODE   POLL=${POLL_MS}ms   副屏下限=mDisplayId>=$DISPLAY_MIN"
  if [ -f "$PIDF" ]; then
    p=$(cat "$PIDF" 2>/dev/null)
    if [ -n "$p" ] && [ -d "/proc/$p" ]; then echo "守护进程   : 运行中 pid=$p"; else echo "守护进程   : 未运行（pid 文件陈旧，重启后自恢复）"; fi
  else
    echo "守护进程   : 未运行"
  fi
  echo "触摸设备   : ${TOUCH_DEV:-未设置}"
  if [ -n "$DISP_W" ]; then
    echo "标定       : X[$ABS_X_MIN,$ABS_X_MAX] Y[$ABS_Y_MIN,$ABS_Y_MAX] -> ${DISP_W}x${DISP_H}"
  else
    echo "标定       : 未标定（执行 action.sh calib）"
  fi
  echo "关闭坐标   : 逻辑($CLOSE_X,$CLOSE_Y)   先唤出=$REVEAL_FIRST   重试=$MAX_ATTEMPTS"
  echo "回退链     : ${FALLBACK:-back,forcestop}   (每级复查)"
  echo "当前是否命中:"
  dumpsys window windows 2>/dev/null | awk -v pkg="$PKG" -v dmin="$DISPLAY_MIN" -f "$MODDIR/common/detect.awk" | grep -q WINDOW_HIT \
    && echo "  ★ 正在大屏扩展播放（守护会处理）" || echo "  未检测到扩展播放窗口"
  echo "----- 最近 12 条日志 -----"
  tail -n 12 "$LOG" 2>/dev/null
  echo "--------------------------"
  echo "用法: action.sh [status|on|off|calib|close|test]"
}

case "$1" in
  on)  sed -i 's/^ENABLED=.*/ENABLED=1/' "$CFG"; echo "已启用（下一轮轮询生效）" ;;
  off) sed -i 's/^ENABLED=.*/ENABLED=0/' "$CFG"; echo "已停用（守护仍运行，但不动作）" ;;
  calib) sh "$MODDIR/common/calib.sh" ;;
  close)
    echo "立即尝试关闭一次…"
    sh -c ". $CFG; sh $MODDIR/common/inject.sh $REVEAL_X $REVEAL_Y $HOLD_MS; sleep 0.3; sh $MODDIR/common/inject.sh $CLOSE_X $CLOSE_Y $HOLD_MS"
    sleep 1
    dumpsys window windows 2>/dev/null | awk -v pkg="$PKG" -v dmin="$DISPLAY_MIN" -f "$MODDIR/common/detect.awk" | grep -q WINDOW_HIT \
      && echo "结果: 仍在扩展播放" || echo "结果: 已退出扩展播放"
    ;;
  test)
    echo "在 (1280,570) 注入一次触摸（作用：唤出屏幕镜像面板，无副作用）"
    sh "$MODDIR/common/inject.sh" 1280 570 90 && echo "注入完成"
    ;;
  *) status ;;
esac
