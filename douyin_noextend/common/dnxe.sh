#!/system/bin/sh
# 抖音大屏扩展拦截 · 主守护
# 逻辑：轮询 WindowManager 窗口表 -> 命中「PKG + PRESENTATION + 副屏」
#       -> 注入原生触摸点「关闭扩展」-> 复查 -> 未消失则重试
#       -> 仍失败按 FALLBACK 回退链逐级升级，每级执行后复查，成功即停
CFG=/data/adb/dnxe/config
MAP=/data/adb/dnxe/map
LOG=/data/adb/dnxe/log
PIDF=/data/adb/dnxe/daemon.pid
MODDIR=$(cd "$(dirname "$0")/.." && pwd)
AWK=$MODDIR/common/detect.awk
INJ=$MODDIR/common/inject.sh

[ -f "$CFG" ] || { echo "缺少配置 $CFG" >&2; exit 1; }
. "$CFG"
[ -f "$MAP" ] && . "$MAP"

# 配置容错：旧配置缺新键时用安全默认值，避免未定义变量导致误动作
[ -n "$PKG" ]          || PKG=com.ss.android.ugc.aweme
[ -n "$ENABLED" ]      || ENABLED=1
[ -n "$MODE" ]         || MODE=close
[ -n "$POLL_MS" ]      || POLL_MS=1200
[ -n "$DISPLAY_MIN" ]  || DISPLAY_MIN=1
[ -n "$REVEAL_FIRST" ] || REVEAL_FIRST=0
[ -n "$REVEAL_X" ]     || REVEAL_X=1280
[ -n "$REVEAL_Y" ]     || REVEAL_Y=570
[ -n "$CLOSE_X" ]      || CLOSE_X=1427
[ -n "$CLOSE_Y" ]      || CLOSE_Y=945
[ -n "$MAX_ATTEMPTS" ] || MAX_ATTEMPTS=3
[ -n "$VERIFY_MS" ]    || VERIFY_MS=900
[ -n "$RETRY_GAP_MS" ] || RETRY_GAP_MS=700
[ -n "$COOLDOWN_S" ]   || COOLDOWN_S=8
[ -n "$FALLBACK" ]     || FALLBACK=back,forcestop
[ -n "$FALLBACK_VERIFY_MS" ] || FALLBACK_VERIFY_MS=1200
[ -n "$TOUCH_DEV" ]    || TOUCH_DEV=/dev/input/event10
[ -n "$LOG_MAX_KB" ]   || LOG_MAX_KB=512
[ -n "$HOLD_MS" ]      || HOLD_MS=90

log() {
  echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG"
  sz=$(stat -c %s "$LOG" 2>/dev/null || echo 0)
  if [ "${sz:-0}" -gt $((LOG_MAX_KB * 1024)) ]; then
    tail -n 300 "$LOG" > "$LOG.tmp" 2>/dev/null && mv "$LOG.tmp" "$LOG"
  fi
}

# 毫秒级 sleep：不依赖 awk 的 system()（部分 ROM 的 toybox awk 无此函数）。
# 用 awk 仅做整数->小数换算，sleep 由 shell 内建/toybox 直接执行。
sleep_ms() {
  case "$1" in ''|*[!0-9]*) sleep 1; return ;; esac
  s=$(awk -v ms="$1" 'BEGIN{printf "%.3f", ms/1000}')
  sleep "$s"
}

detect() {
  dumpsys window windows 2>/dev/null | awk -v pkg="$PKG" -v dmin="$DISPLAY_MIN" -f "$AWK" | grep -q WINDOW_HIT
}

inject() { sh "$INJ" "$1" "$2" "$3" >/dev/null 2>&1; }

# 单点一次「关闭扩展」并复查，返回 0 表示扩展已消失
try_click() {
  if [ "$REVEAL_FIRST" = "1" ]; then
    inject "$REVEAL_X" "$REVEAL_Y" "$HOLD_MS"
    sleep_ms 300
  fi
  inject "$CLOSE_X" "$CLOSE_Y" "$HOLD_MS"
  sleep_ms "$VERIFY_MS"
  detect && return 1 || return 0
}

# 执行一级回退动作
run_fallback_action() {
  case "$1" in
    back)
      input keyevent 4 >/dev/null 2>&1 ;;
    forcestop)
      am force-stop "$PKG" >/dev/null 2>&1 ;;
    reclose)
      inject "$REVEAL_X" "$REVEAL_Y" "$HOLD_MS"; sleep_ms 300
      inject "$CLOSE_X" "$CLOSE_Y" "$HOLD_MS" ;;
    notify)
      cmd notification post -S bigtext -t '抖音大屏扩展' dnxe \
        "自动关闭失败，已尝试 $MAX_ATTEMPTS 次（详见 /data/adb/dnxe/log）" >/dev/null 2>&1 ;;
    none|'') : ;;
    *) log "未知回退动作: $1（忽略）" ;;
  esac
}

do_close() {
  n=0
  while [ "$n" -lt "$MAX_ATTEMPTS" ]; do
    n=$((n + 1))
    if try_click; then
      log "第 $n 次点击「关闭扩展」成功，扩展已退出"
      return 0
    fi
    log "第 $n 次点击未生效，继续重试"
    sleep_ms "$RETRY_GAP_MS"
  done

  # 点击阶段全败：按回退链逐级升级，每级执行后复查，扩展消失即收手
  log "连续 $MAX_ATTEMPTS 次点击失败，进入回退链: $FALLBACK"
  OLDIFS=$IFS; IFS=,
  set -- $FALLBACK
  IFS=$OLDIFS
  for act in "$@"; do
    [ -z "$act" ] && continue
    log "执行回退动作: $act"
    run_fallback_action "$act"
    sleep_ms "$FALLBACK_VERIFY_MS"
    if ! detect; then
      log "回退动作 $act 生效，扩展已退出"
      return 0
    fi
    log "回退动作 $act 后扩展仍在，继续下一级"
  done
  log "全部回退动作均未能确认关闭，本轮结束（下轮冷却后重试）"
  return 1
}

# 单实例锁：校验 pid 文件指向的进程确实是本守护，避免 pid 复用误判
if [ -f "$PIDF" ]; then
  old=$(cat "$PIDF" 2>/dev/null)
  if [ -n "$old" ] && [ -d "/proc/$old" ] && grep -q dnxe "/proc/$old/cmdline" 2>/dev/null; then
    echo "守护已在运行 (pid=$old)" >&2
    exit 0
  fi
fi
echo $$ > "$PIDF"
log "守护启动 pid=$$  MODE=$MODE  POLL=${POLL_MS}ms  DISPLAY_MIN=$DISPLAY_MIN  TOUCH_DEV=$TOUCH_DEV"
[ -w "$TOUCH_DEV" ] && log "触摸节点可写" || log "警告：触摸节点暂不可写 $TOUCH_DEV"

while :; do
  if [ "$(getprop sys.boot_completed)" != "1" ]; then sleep 3; continue; fi
  if [ "$ENABLED" != "1" ]; then sleep 5; continue; fi
  if [ ! -w "$TOUCH_DEV" ]; then sleep 10; continue; fi
  if [ -z "$(pidof "$PKG" 2>/dev/null)" ]; then sleep 3; continue; fi

  if detect; then
    log "命中：$PKG 在副屏创建了 PRESENTATION（大屏扩展播放）"
    case "$MODE" in
      close)      do_close ;;
      notify)     log "MODE=notify，仅记录不动作" ;;
      force-stop) am force-stop "$PKG"; log "MODE=force-stop，已强停 $PKG" ;;
      *)          log "未知 MODE=$MODE，按 notify 处理" ;;
    esac
    sleep_ms $((COOLDOWN_S * 1000))
  else
    sleep_ms "$POLL_MS"
  fi
done
