# 配置项用途

## 1. 守护层 `/data/adb/dnxe/config`

由 `common/config.default` 在刷入时释放。被 `/system/bin/sh` 以 `.` 方式 source，
**所有值必须符合 POSIX sh 赋值语法：含空格的值必须加引号**。改完下一轮轮询即生效，无需重启。

| 键 | 默认 | 用途 |
|---|---|---|
| `ENABLED` | `1` | 1 启用守护 / 0 停用（守护仍在跑，但不做任何动作） |
| `PKG` | `com.ss.android.ugc.aweme` | 被监控包名，换成其它 App 同样可用 |
| `POLL_MS` | `1200` | 轮询间隔(ms)，响应速度与耗电折中 |
| `MODE` | `close` | `close`=点关闭 / `notify`=仅记录 / `force-stop`=强停 |
| `DISPLAY_MIN` | `1` | 窗口 `mDisplayId >=` 此值视为副屏；本机外接屏实测 displayId=8 |
| `REVEAL_FIRST` | `0` | 关闭前是否先轻点唤出浮层；浮层常驻时设 0 避免误触直播画面 |
| `REVEAL_X` / `REVEAL_Y` | `1280` / `570` | 唤出坐标（内屏逻辑坐标，2560x1600） |
| `CLOSE_X` / `CLOSE_Y` | `1427` / `945` | 「关闭扩展」按钮中心，逐像素标定 + 原始触摸注入反解验证 |
| `MAX_ATTEMPTS` | `3` | 每次命中最多点几次 |
| `VERIFY_MS` | `900` | 每次点击后等待多久复查 |
| `RETRY_GAP_MS` | `700` | 两次点击间隔 |
| `COOLDOWN_S` | `8` | 关闭成功后的冷却秒数 |
| `FALLBACK` | `back,forcestop` | 回退链，逗号分隔、从左到右，每级执行后复查，扩展窗口消失即停。可选 `back`(返回键，会退出直播间) / `forcestop`(强停抖音) / `reclose`(换坐标再点) / `notify`(仅通知) / `none`(仅日志) |
| `FALLBACK_VERIFY_MS` | `1200` | 每级回退动作后等待多久再复查 |
| `TOUCH_NAME` | `"ELAN Touchscreen"` | 触摸屏 name（`getevent -pl`），含空格必须加引号 |
| `TOUCH_DEV` | `/dev/input/event10` | 触摸屏事件节点 |
| `HOLD_MS` | `90` | 按下保持时长(ms) |
| `LOG_MAX_KB` | `512` | 日志上限(KB)，超限保留尾部 300 行 |

## 2. LSPosed 层 `/data/local/tmp/dnxe_lsp.conf`

由 `common/lsp.default` 释放。**必须放在 App 可读路径**（`/data/adb` 普通 App 读不到）。
修改后**强制停止抖音再重开**才生效（钩子在进程启动时读取）。全部 `1=启用 / 0=关闭`；
文件不存在或读取失败时模块默认四层全开（fail-open 到拦截）。

| 键 | 默认 | 用途 |
|---|---|---|
| `ENABLED` | `1` | 总开关 |
| `L1` | `1` | `DisplayManager#getDisplays()` 只上报主屏（最干净、零副作用） |
| `L1B` | `1` | `DisplayManagerGlobal#getDisplayIds()` 兜底，覆盖绕过 DisplayManager 的路径 |
| `L2` | `1` | `WindowManagerGlobal/Impl#addView()` 拦 `TYPE_PRESENTATION` |
| `L3` | `1` | `Presentation/Dialog#show()` 最后兜底 |
| `LOG` | `1` | 输出 XposedBridge 日志（LSPosed 管理器 → 日志，TAG=DNXE） |

## 3. 其它路径

| 路径 | 用途 |
|---|---|
| `/data/adb/dnxe/log` | 守护日志（滚动） |
| `/data/adb/dnxe/map` | `calib.sh` 生成的内屏逻辑坐标 → 触摸屏 abs 原始坐标映射 |
| `/data/local/tmp/dnxe_lsp.conf` | LSPosed 层配置 |
| `/data/adb/modules/douyin_noextend/` | 模块安装目录（CLI 安装后重启才从 `modules_update/` 搬入） |
