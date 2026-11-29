# 架构与触发条件

## A · LSPosed 拦截层（优先，治本）

抖音进程 `handleLoadPackage` 时注入，进程内持续生效，无需轮询、无坐标、无触摸事件。

| 层 | Hook 点 | 行为 | 配置键 |
|---|---|---|---|
| L1 | `android.hardware.display.DisplayManager#getDisplays()` / `getDisplays(String)` | 结果只保留 `Display.DEFAULT_DISPLAY`(0)，抖音枚举不到外接屏 | `L1` |
| L1B | `android.hardware.display.DisplayManagerGlobal#getDisplayIds()` | 同样只返回 `{0}`，覆盖绕过 DisplayManager 直接调 Global 的路径 | `L1B` |
| L2 | `android.view.WindowManagerGlobal#addView()` / `WindowManagerImpl#addView()` | `LayoutParams.type == TYPE_PRESENTATION(2037)` 时直接替换参数为 null / 抛错前拦截 | `L2` |
| L3 | `android.app.Presentation#show()` / `android.app.Dialog#show()` | 最后兜底，阻止副屏 Presentation 真正显示，不破坏 Dialog 生命周期 | `L3` |

四层任一命中即不会出现扩展。日志 TAG=DNXE：
`[DNXE] 抖音进程已注入，生效钩子层数=4 (L1=true L1B=true L2=true L3=true)`、
`[DNXE] L1 隐藏副屏：原 2 屏 -> 只上报主屏`。

配置位于 `/data/local/tmp/dnxe_lsp.conf`（必须是 App 可读路径，普通 App 读不到 `/data/adb`）。
文件不存在或读取失败时**默认四层全开**（fail-open 到拦截），绝不因配置问题让拦截失效。
修改后需强制停止抖音再重开（钩子在进程启动时读取）。

## B · Magisk 守护层（兜底，治标）

`service.sh` 在 `late_start` 等 `sys.boot_completed=1` 后标定并拉起 `common/dnxe.sh` 主守护。

### 精确触发条件（`common/detect.awk`）

同一 `Window #` 块内**同时**满足：

1. 出现 `package=<PKG>`（默认 `com.ss.android.ugc.aweme`）
2. 出现 `ty=PRESENTATION`
3. 该块首个带 `mSession` 的窗口属性行 `mDisplayId >= DISPLAY_MIN`（默认 1，即所有非 0 屏）

另外要求：`getprop sys.boot_completed=1`、`ENABLED=1`、`TOUCH_DEV` 可写、`pidof <PKG>` 非空。
块尾 `CustomLetterbox...mDisplayId=0/6` 之类的覆盖值会被忽略（只锁首个带 `mSession` 的行）。

### 关闭动作

1. 可选先轻点浮层区域唤出面板（`REVEAL_FIRST=0` 时跳过，避免误触直播画面）
2. `inject.sh` 直写 `/dev/input/event10`（ELAN Touchscreen），MT 协议 B 发送原生按下/抬起，
   内屏逻辑坐标经 `calib.sh` 生成的 `/data/adb/dnxe/map` 换算为触摸屏 abs 原始坐标
   （实测映射 `raw_x = 1.0359*x - 14`，`raw_y = 1.16*y`）
3. 等待 `VERIFY_MS` 后复查窗口是否消失，最多 `MAX_ATTEMPTS` 次，间隔 `RETRY_GAP_MS`
4. 成功后冷却 `COOLDOWN_S` 秒，同一场直播不反复触发

### 异常与回退

| 情形 | 处理 |
|---|---|
| 配置值含空格 | 全部加引号；历史 bug `TOUCH_NAME=ELAN Touchscreen` 已修 |
| 未标定 / 标定文件缺失 | `inject.sh` 报错退出，**绝不用错误坐标乱点** |
| 触摸节点不可写 | 跳过本轮等待，不注入、不崩溃 |
| 点击无效（改版 / 坐标漂移） | 重试耗尽后按 `FALLBACK` 链逐级升级：`back,forcestop`（可选 `reclose/notify/none`），每级执行后复查，成功即停 |
| 回退链全失败 | 只写日志，冷却后下一轮重试，不无限打点 |
| 守护重复启动 | pid 文件 + `/proc/<pid>/cmdline` 校验，防 pid 复用误判 |
| 日志膨胀 | 超过 `LOG_MAX_KB` 自动截断保留尾部 300 行 |
| 卸载 | `uninstall.sh` 停守护、清 pid/map，保留日志便于回溯 |

两层同时启用时互不冲突：A 在进程内屏蔽副屏，B 只读窗口表与 `getevent -pl` 的 abs 范围做坐标换算，
不修改系统触摸 absinfo，与设备上其它显示/触摸修复模块（旋转标定、DP 看门狗）共存。
