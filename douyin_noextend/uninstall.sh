#!/system/bin/sh
# 卸载：停守护、清运行态（保留日志便于回溯）
PIDF=/data/adb/dnxe/daemon.pid
if [ -f "$PIDF" ]; then
  pid=$(cat "$PIDF" 2>/dev/null)
  if [ -n "$pid" ] && [ -d "/proc/$pid" ]; then
    kill -TERM "$pid" 2>/dev/null
    sleep 1
    kill -KILL "$pid" 2>/dev/null
  fi
fi
rm -f /data/adb/dnxe/daemon.pid /data/adb/dnxe/map
exit 0
