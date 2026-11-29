# DouyinNoExtend v1.0.0

抖音大屏扩展拦截首个正式版本：LSPosed 四层进程内拦截（主）+ Magisk 守护轮询点「关闭扩展」（兜底）。

## 交付资产

| 文件 | 用途 | 安装方式 |
|---|---|---|
| `DouyinNoExtend-v1.0.0-signed.apk` | LSPosed 拦截模块（已签名，同 keystore 升级覆盖安装） | `adb install -r`，LSPosed 勾选模块 + 作用域仅 `com.ss.android.ugc.aweme`，强停抖音重开 |
| `douyin_noextend_v1.0.0_magisk.zip` | Magisk 守护兜底模块（刷入即用，无需编译） | Magisk → 模块 → 从本地安装 → 重启；或 `magisk --install-module <zip>` |
| `douyin_noextend_lsposed_src_v1.0.0.zip` | LSPosed 模块完整 Gradle 源码，便于自行重编 | 解压后见 `README-build.txt` / `docs/BUILD.md` |

> 三个文件同时保存在本仓库 `main` 分支的 `dist/` 目录，可直接下载。

## 本版内容

- L1 `DisplayManager#getDisplays()` / L1B `DisplayManagerGlobal#getDisplayIds()`：只上报 DEFAULT_DISPLAY，抖音枚举不到外接屏
- L2 `WindowManagerGlobal/Impl#addView()`：拦截 `TYPE_PRESENTATION`(2037) 窗口添加
- L3 `Presentation/Dialog#show()`：最后兜底，不破坏 Dialog 生命周期
- Magisk 守护：`detect.awk` 精确判定「同 Window 块内 包名 + PRESENTATION + 副屏 displayId」，
  `inject.sh` 用 MT 协议 B 原生触摸点「关闭扩展」，复查 + 冷却 + 回退链 `back,forcestop`
- 单实例锁、日志滚动、标定失败不注入、卸载清理、LSP 配置读取失败时 fail-open 到全层启用

## 验证记录

- 本机单元测试 70/70，设备端 `deploy_test.sh` 38/38
- Magisk 28.1 `magisk --install-module` EXIT=0，`modules_update/` 文件齐全、权限 0755
- 修复版 APK 覆盖安装后日志：`Loading legacy module` → `[DNXE] 生效钩子层数=4` → `[DNXE] L1 隐藏副屏：原 2 屏 -> 只上报主屏`
- `ty=PRESENTATION` 计数 0；外接 HDMI 屏仍被系统识别；进入直播间无「大屏扩展播放中」浮层

## 已知事项

- 传统入口与 `META-INF/xposed/java_init.list` 互斥，本版只保留 `assets/xposed_init`；覆盖安装后必须强停抖音
- 守护层的「关闭扩展」坐标基于 2560x1600 / 抖音 41.1.0 标定，换环境用 `action.sh calib` 重新标定
- Magisk CLI 安装后文件先落在 `/data/adb/modules_update/douyin_noextend/`，**重启后**才搬到 `modules/`，属正常行为
- 签名 keystore 为本地自签测试密钥，自行重编时请保留同一 keystore，否则无法覆盖安装
