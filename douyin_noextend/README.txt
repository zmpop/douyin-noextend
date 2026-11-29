抖音大屏扩展拦截 douyin_noextend v1.0.0
==========================================================

一、适用范围
----------------------------------------------------------
设备   实测机型 SM-T970 (Galaxy Tab S7, gts7xlwifi)，Android 13 / API 33
       Magisk 28.1 (Zygisk)；LSPosed Zygisk 版已装并运行（lspd 在跑）
       USB-C DP Alt Mode 一线通外接 HDMI 触摸屏，系统识别为「HDMI 屏幕」displayId=8
前提   root（Magisk）+ 可写 /dev/input/event10（ELAN Touchscreen）
目标   com.ss.android.ugc.aweme（抖音 41.1.0）；改 PKG 可适配其它 App
不适   DeX 桌面模式、无线 Smart View 投屏、系统级镜像不受本模块影响。
       本模块只处理「App 自己在非主屏创建 TYPE_PRESENTATION 窗口」这一类扩展播放。
共存   与设备上已有的 tabs7_ext_fix（旋转+触摸标定）、tab_dp_watchdog 不冲突：
       本模块只读 getevent 的 abs 范围做坐标换算，不修改系统触摸 absinfo。

二、两层架构（「优先拦截」+「兜底关闭」）
----------------------------------------------------------
[A] LSPosed 拦截层（优先，治本）—— 让抖音根本进不去扩展模式
    L1   DisplayManager#getDisplays()/getDisplays(category) 只返回 DEFAULT_DISPLAY
    L1B  DisplayManagerGlobal#getDisplayIds() 同样只返回主屏 id
    L2   WindowManagerGlobal/Impl#addView() 拦 type==TYPE_PRESENTATION(2037)
    L3   Presentation/Dialog#show() 最后兜底（不破坏 Dialog 生命周期）
    特点：无坐标依赖、无触摸注入、无轮询、零延迟。四层任一命中即不出现扩展。
    形态：独立 APK（源码在 lsposed/），需在管理器勾选抖音作用域并重启抖音。

[B] Magisk 守护层（兜底，治标）—— 检测到扩展出现就自动关闭
    service.sh 开机拉起 common/dnxe.sh，每 POLL_MS 轮询 dumpsys window windows，
    命中「PKG + ty=PRESENTATION + mDisplayId>=DISPLAY_MIN」后：
      1) 用原生触摸事件（MT 协议 B，直写触摸屏节点）点「关闭扩展」
      2) 复查窗口是否消失，最多 MAX_ATTEMPTS 次
      3) 仍不消失 → 按 FALLBACK 回退链逐级升级，每级复查，成功即停
    特点：不依赖 LSPosed、不需要编译、刷入即用；是 LSPosed 漏网路径的保险。

    两层可同时启用：绝大多数情况由 [A] 直接拦住，[B] 静默无事；
    若 [A] 未装/未生效/被抖音新版本绕过，[B] 保证「出现即关」。

三、触发条件（精确）
----------------------------------------------------------
守护命中需同时满足（detect.awk）：
  - 同一 Window # 块内出现  package=<PKG>
  - 且出现  ty=PRESENTATION
  - 且该块首个 mDisplayId（带 mSession 的窗口属性行）>= DISPLAY_MIN
  - 且 getprop sys.boot_completed=1、ENABLED=1、TOUCH_DEV 可写、pidof <PKG> 非空
LSPosed 层在抖音进程 handleLoadPackage 时即注入，无需轮询，进程内持续生效。

四、异常与回退处理
----------------------------------------------------------
1. 配置含空格值：全部加引号；历史 bug「TOUCH_NAME=ELAN Touchscreen」已修。
2. 未标定/标定失败：calib.sh 解析 getevent -pl 写 /data/adb/dnxe/map；
   inject.sh 缺 map 时报错退出，不会用错误坐标乱点。
3. 触摸节点不可写：守护跳过本轮并等待，不注入、不崩溃。
4. 点击无效（抖音版本改版 / 坐标漂移）：重试 MAX_ATTEMPTS 次仍失败，进入回退链
   back -> forcestop（可配置 reclose/notify/none），每级执行后复查，成功即停。
5. 回退动作全部失败：写日志，冷却 COOLDOWN_S 后下一轮重新尝试，不无限打点。
6. 单实例：pid 文件 + /proc/<pid>/cmdline 校验，防止 pid 复用误判导致守护不启动。
7. 日志滚动：超过 LOG_MAX_KB 自动保留尾部 300 行，不会撑爆 /data。
8. 卸载：uninstall.sh 停守护、清 pid/map，保留日志便于回溯。
9. LSPosed 配置读取失败：默认「全部层启用」，绝不因配置文件问题让拦截失效。

五、核心文件用途
----------------------------------------------------------
module.prop                 Magisk 模块标识（id/名称/版本/说明）
META-INF/.../update-binary  标准 Magisk 刷入引导，调用 customize.sh
customize.sh                刷入时释放配置、设权限、生成两份默认配置
service.sh                  late_start 开机等 boot_completed 后标定并拉起守护
uninstall.sh                卸载清理
action.sh                   模块「操作」按钮：status/on/off/calib/close/test
common/config.default       守护默认配置（拷到 /data/adb/dnxe/config）
common/lsp.default          LSPosed 默认配置（拷到 /data/local/tmp/dnxe_lsp.conf）
common/detect.awk           窗口表检测器：判「指定包+PRESENTATION+副屏」
common/calib.sh             内屏逻辑坐标 -> 触摸屏 abs 原始坐标的映射标定
common/inject.sh            MT 协议 B 原生触摸注入（等效真实手指）
common/dnxe.sh              主守护：轮询/检测/关闭/复查/回退/日志滚动
lsposed/                    LSPosed 模块 Gradle 工程（需自行编译 APK）
  app/.../HookEntry.java    四层拦截实现
  app/.../xposed_init       传统 Xposed 入口类声明（唯一入口；不得有 java_init.list）
  app/.../scope.list        作用域（com.ss.android.ugc.aweme）
  app/.../module.prop       staticScope=true / minApi=82

六、配置项用途（/data/adb/dnxe/config，改完下轮生效，无需重启）
----------------------------------------------------------
ENABLED       1 启用守护 / 0 停用（守护仍在但不动作）
PKG           被监控包名
POLL_MS       轮询间隔(ms)，默认 1200
MODE          close=点关闭 / notify=仅记录 / force-stop=强停
DISPLAY_MIN   视为副屏的 mDisplayId 下限，默认 1
REVEAL_FIRST  关闭前是否先轻点唤出浮层，默认 0（浮层常驻，避免误触）
REVEAL_X/Y    唤出坐标
CLOSE_X/Y     「关闭扩展」按钮逻辑坐标（2560x1600 内屏）
MAX_ATTEMPTS  点击重试次数
VERIFY_MS     每次点击后等待复查时间
RETRY_GAP_MS  两次点击间隔
COOLDOWN_S    成功后冷却秒数
FALLBACK      回退链（back,forcestop,reclose,notify,none 逗号分隔，每级复查）
FALLBACK_VERIFY_MS 每级回退后复查等待
TOUCH_NAME    触摸屏 name（含空格必须加引号）
TOUCH_DEV     触摸屏节点
HOLD_MS       按下保持时长
LOG_MAX_KB    日志上限(KB)

七、安装与使用
----------------------------------------------------------
1) 打包：把本目录压成 zip（保留 META-INF/、module.prop 在根），Magisk → 模块 →
   从本地安装 → 重启。或 adb push 后用 `magisk --install-module <zip>`。
   实测 Magisk 28.1：CLI 安装会把完整文件放到 /data/adb/modules_update/douyin_noextend/，
   重启后才搬到 /data/adb/modules/douyin_noextend/；安装当期 modules/ 里只有
   module.prop + update 两个文件属正常，不是安装失败。
   本机已用真实 `magisk --install-module` 验证：INSTALL_EXIT=0，暂存区 11 个文件齐全、
   脚本权限 0755、action.sh status 可正确读出标定/坐标/回退链。
2) 拦截层：lsposed/ 为完整 Gradle 工程。已预编译并签名的成品 APK 见
   DouyinNoExtend-v1.0.0-signed.apk（`adb install -r` 安装）；需自行重编时在 Ubuntu 上
   `bash lsposed/setup_build.sh` 装环境后 `bash lsposed/build.sh`（详见 lsposed/README-build.txt）。
   安装后在 LSPosed 管理器勾选「抖音大屏扩展拦截」+ 作用域仅 com.ss.android.ugc.aweme，
   重启抖音生效。
3) 验证：Magisk 模块点「操作」→ status 看守护/标定/命中状态；
   action.sh test 注入一次触摸；action.sh calib 重新标定；action.sh close 立即关一次。
4) 日志：/data/adb/dnxe/log（守护）、LSPosed 管理器日志（拦截层，TAG=DNXE）。
