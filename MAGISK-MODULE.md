# magisk-module 分支 · 面具模块（Magisk 通用结构）

本分支从 `main` 切出，**完整包含 Magisk 面具模块源码** `douyin_noextend/`，
用于兜底：当 LSPosed 拦截层未安装、被绕过或尚未生效时，检测到抖音出现
「大屏扩展播放」副屏窗口就自动点「关闭扩展」。

## 直接获取可刷 zip

仓库根目录已放置 **`douyin_noextend_v1.0.0_magisk.zip`**，可直接刷入：

```bash
adb push douyin_noextend_v1.0.0_magisk.zip /sdcard/
adb shell su -c 'magisk --install-module /sdcard/douyin_noextend_v1.0.0_magisk.zip'
adb reboot
```

也可从 [Releases](https://github.com/zmpop/douyin-noextend/releases) 下载同名资产（`main` 分支 `dist/` 下亦有副本）。

## 从源码自行打包

```bash
cd douyin_noextend
zip -r -0 ../douyin_noextend_custom.zip META-INF module.prop customize.sh \
    service.sh action.sh uninstall.sh common README.txt lsposed
# 注意：module.prop 与 META-INF/ 必须在 zip 根目录
```

Magisk 28.1 的 CLI 安装会先落到 `/data/adb/modules_update/douyin_noextend/`，
**重启后**才搬到 `/data/adb/modules/douyin_noextend/`，属正常行为。

## 目录

| 文件 | 用途 |
|---|---|
| `module.prop` | 模块标识 / 版本 / 说明 |
| `META-INF/com/google/android/update-binary` | Magisk 刷入引导，调用 `customize.sh` |
| `META-INF/com/google/android/updater-script` | 占位脚本 |
| `customize.sh` | 刷入时释放默认配置、设权限、生成两份配置 |
| `service.sh` | `late_start` 等 boot_completed 后标定并拉起守护 |
| `action.sh` | 模块「操作」按钮：`status/on/off/calib/close/test` |
| `uninstall.sh` | 卸载清理（停守护、清 pid/map，保留日志） |
| `common/config.default` | 守护默认配置 → `/data/adb/dnxe/config` |
| `common/lsp.default` | LSPosed 层默认配置 → `/data/local/tmp/dnxe_lsp.conf` |
| `common/detect.awk` | 窗口表检测器：包名 + PRESENTATION + 副屏 displayId |
| `common/dnxe.sh` | 主守护：轮询 / 检测 / 关闭 / 复查 / 回退 / 日志滚动 |
| `common/calib.sh` | 内屏逻辑坐标 → 触摸屏 abs 原始坐标映射标定 |
| `common/inject.sh` | MT 协议 B 原生触摸注入（等效真实手指） |
| `lsposed/` | LSPosed 拦截层完整 Gradle 工程（需单独编译 APK，见 `main` 分支） |
| `README.txt` | 模块内完整中文说明：适用范围 / 架构 / 触发条件 / 回退 / 配置项 |

配置与排错详见 `main` 分支的 `docs/CONFIG.md` 与 `docs/DEPLOY.md`。
