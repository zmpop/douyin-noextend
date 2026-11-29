#!/system/bin/sh
# late_start service：等待开机完成后拉起守护
MODDIR=${0%/*}
mkdir -p /data/adb/dnxe
if [ ! -f /data/adb/dnxe/config ]; then
  cp "$MODDIR/common/config.default" /data/adb/dnxe/config
fi
[ -f /data/adb/dnxe/map ] || : > /data/adb/dnxe/map

i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ $i -lt 150 ]; do
  sleep 2; i=$((i+1))
done
sleep 8
# 屏幕触摸相关设备就绪后再标定一次（absinfo 可能被其它模块改写）
sh "$MODDIR/common/calib.sh" quiet >/dev/null 2>&1
sh "$MODDIR/common/dnxe.sh" &
