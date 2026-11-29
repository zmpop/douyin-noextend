# DouyinNoExtend · 抖音大屏扩展拦截

> 目标：三星 Galaxy Tab S7 通过 USB-C DP Alt Mode 一线通外接 HDMI 触摸屏时，
> 让抖音（com.ss.android.ugc.aweme）**永远进不了「大屏扩展播放」**。

## 设计

两层，优先治本、兜底治标，可同时启用：

| 层 | 形态 | 手段 | 特点 |
|---|---|---|---|
| A · LSPosed 拦截层（主） | 独立 APK，进程内 Hook | `DisplayManager#getDisplays` / `DisplayManagerGlobal#getDisplayIds` 只上报主屏；`WindowManagerGlobal/Impl#addView` 拦 `TYPE_PRESENTATION`；`Presentation/Dialog#show` 最后兜底 | 无坐标依赖、无触摸注入、无轮询、零延迟，抖音枚举不到外接屏，压根进不去扩展态 |
| B · Magisk 守护层（兜底） | 刷入式模块，shell 守护 | 每 1200ms 轮询 `dumpsys window windows`，命中「指定包 + `ty=PRESENTATION` + 副屏 displayId >= 1」后，用 MT 协议 B 原生触摸点「关闭扩展」，复查并支持多级回退 | 不依赖 LSPosed、无需编译、刷入即用，覆盖 A 被绕过/未安装的路径 |

绝大多数场景由 A 直接拦住，B 静默无事；抖音改版绕过 A 时，B 保证「出现即关」。

## 实测环境

| 项 | 值 |
|---|---|
| 机型 | SM-T970 / gts7xlwifi，Galaxy Tab S7 |
| 系统 | Android 13 / API 33 |
| Root | Magisk 28.1（Zygisk） |
| 框架 | LSPosed v1.9.2 Zygisk |
| 外接屏 | USB-C DP Alt Mode 一线通，HDMI 屏幕 `displayId=8`，2560x1600@60，`type EXTERNAL`、`touch EXTERNAL`（非 DeX） |
| 抖音 | 41.1.0，`com.ss.android.ugc.aweme/.live.LivePlayActivity` |
| 结论 | 修复版 APK 装机后日志出现 `[DNXE] 生效钩子层数=4`、`L1 隐藏副屏：原 2 屏 -> 只上报主屏`；`ty=PRESENTATION` 计数为 0；主动进直播间无扩展浮层；外接屏仍被系统正常识别 |

## 快速开始

1. 从 [Releases](https://github.com/zmpop/douyin-noextend/releases) 下载 `DouyinNoExtend-v1.0.0-signed.apk`，`adb install -r` 安装。
2. LSPosed 管理器 → 模块 → 勾选「抖音大屏扩展拦截」，作用域**仅** `com.ss.android.ugc.aweme`。
3. **强制停止抖音再重新打开**（旧进程不会重新加载钩子）。
4. 可选：需要兜底时刷入 `douyin_noextend_v1.0.0_magisk.zip`（Magisk → 模块 → 从本地安装 → 重启）。
5. 验证：`adb shell dumpsys window windows | grep -c 'ty=PRESENTATION'` 为 0；LSPosed 日志 TAG=DNXE。

> 重要（实测踩过的坑）：传统 `IXposedHookLoadPackage` 模块**只能**保留 `assets/xposed_init`，
> 不能同时放 `META-INF/xposed/java_init.list`。否则 LSPosed 1.9.x 会按现代模块加载，
> 报 `This class doesn't implement any sub-interface of XposedModule, skipping it`，
> 四层钩子一个都挂不上。详见 `docs/DEPLOY.md`。

## 分支与目录

| 分支 | 内容 |
|---|---|
| `main` | LSPosed Gradle 工程 `lsposed/`、完整文档 `docs/`、构建/测试脚本 `scripts/`、`dist/`（三个交付包原件）、Release 重发 workflow |
| `magisk-module` | **完整 Magisk 面具模块** `douyin_noextend/`（可直接打包刷入）、可直接刷入的 `douyin_noextend_v1.0.0_magisk.zip`、模块专说明 |

`dist/` 直接存放三个交付包原件，Release 资产即由该目录上传。
`.github/workflows/publish-release.yml` 用于后续手动重发 / 覆盖资产（`workflow_dispatch`）。

## 文档索引

- `docs/ARCHITECTURE.md` — 两层架构、四层钩子、精确触发条件、异常回退链
- `docs/CONFIG.md` — 两处配置文件的全部配置项与用途
- `docs/BUILD.md` — 编译环境与重编命令（Ubuntu / JDK17 / SDK33 / Gradle 8.5）
- `docs/DEPLOY.md` — 安装、验证、故障排查（含 legacy 入口修复）
- `RELEASE_NOTES.md` — v1.0.0 发布说明与交付物清单

## 适用范围与边界

只处理「App 自己在非主屏创建 `TYPE_PRESENTATION` 窗口」这一类扩展播放；
不影响 DeX 桌面模式、无线 Smart View 投屏、系统级镜像。
坐标类配置基于 2560x1600 内屏与抖音 41.1.0 面板布局，换分辨率/换版本需重新标定
（Magisk 模块 `action.sh calib` 或 `common/calib.sh`）。
