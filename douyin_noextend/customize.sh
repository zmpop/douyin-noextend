#!/sbin/sh
# 安装期配置释放。自包含：不依赖 Magisk 私有函数 set_perm*/ui_print（recovery 路径下可能没有）。
[ -n "$MODPATH" ] || MODPATH=${0%/*}
[ -n "$OUTFD" ]   || OUTFD=1
# 不覆盖 Magisk 安装器注入的 ui_print；未提供时用容错 fallback。
# 打印失败绝对不能让安装流程返回非 0（否则 Magisk 判定安装失败）。
if ! type ui_print >/dev/null 2>&1; then
  ui_print() { { echo -e "ui_print $1\nui_print" >> /proc/self/fd/$OUTFD; } 2>/dev/null || echo "$1"; }
fi

# 自带权限函数：Magisk 未注入同名函数时生效
if ! type set_perm >/dev/null 2>&1; then
  set_perm() { chown "$2:$3" "$1" 2>/dev/null; chmod "$4" "$1" 2>/dev/null; }
fi
if ! type set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive() {
    find "$1" -type d -exec chmod "$4" {} \; 2>/dev/null
    find "$1" -type f -exec chmod "$5" {} \; 2>/dev/null
    chown -R "$2:$3" "$1" 2>/dev/null
  }
fi

# 本文件刻意不声明「跳过自动解压」：Magisk 会 grep customize.sh 全文来决定是否
# 跳过解压模块文件，一旦命中就跳过，而 CLI(--install-module) 路径下拿不到 ZIPFILE，
# 结果就是模块目录只剩 module.prop。标准流程交给 Magisk 解压；
# recovery 路径由 META-INF/.../update-binary 自行解压并 cp 到 MODPATH。

set_perm_recursive "$MODPATH" 0 0 0755 0644
for f in service.sh action.sh uninstall.sh customize.sh \
         common/dnxe.sh common/inject.sh common/calib.sh lsposed/build.sh lsposed/setup_build.sh; do
  [ -f "$MODPATH/$f" ] && set_perm "$MODPATH/$f" 0 0 0755
done
[ -f "$MODPATH/META-INF/com/google/android/update-binary" ] && \
  set_perm "$MODPATH/META-INF/com/google/android/update-binary" 0 0 0755

mkdir -p /data/adb/dnxe
if [ ! -f /data/adb/dnxe/config ]; then
  cp "$MODPATH/common/config.default" /data/adb/dnxe/config
  chmod 0644 /data/adb/dnxe/config
  ui_print "- 已写入守护配置 /data/adb/dnxe/config"
else
  ui_print "- 保留已有守护配置 /data/adb/dnxe/config"
fi
touch /data/adb/dnxe/log /data/adb/dnxe/map
chmod 0644 /data/adb/dnxe/log /data/adb/dnxe/map

# LSPosed 拦截层配置：必须放 app 可读位置，抖音进程（untrusted_app）读不到 /data/adb
if [ ! -f /data/local/tmp/dnxe_lsp.conf ]; then
  cp "$MODPATH/common/lsp.default" /data/local/tmp/dnxe_lsp.conf
  chmod 0644 /data/local/tmp/dnxe_lsp.conf
  ui_print "- 已写入拦截层配置 /data/local/tmp/dnxe_lsp.conf"
else
  ui_print "- 保留已有拦截层配置 /data/local/tmp/dnxe_lsp.conf"
fi
ui_print "- 安装完成，重启生效；点模块「操作」可查看状态"
ui_print "- 拦截层(LSPosed APK)需单独编译安装并在管理器勾选抖音作用域"
