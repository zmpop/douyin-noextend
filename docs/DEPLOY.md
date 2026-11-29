# 安装、验证与排查

## 1. LSPosed 拦截层（主方案）

```bash
adb install -r DouyinNoExtend-v1.0.0-signed.apk
```

LSPosed 管理器 → 模块 → 勾选「抖音大屏扩展拦截」→ 作用域**仅** `com.ss.android.ugc.aweme` →
**强制停止抖音再重新打开**。

验证：

```bash
adb shell dumpsys window windows | grep -c 'ty=PRESENTATION'   # 期望 0
```

LSPosed 管理器 → 日志，TAG=DNXE，依次应出现：

```
Loading legacy module com.workbuddy.dnxe.lsposed
Loading class com.workbuddy.dnxe.lsposed.HookEntry
[DNXE] 抖音进程已注入，生效钩子层数=4 (L1=true L1B=true L2=true L3=true)
[DNXE] L1 隐藏副屏：原 2 屏 -> 只上报主屏
```

`dumpsys display` 中外接 HDMI 屏仍应被系统识别（本模块只屏蔽 App 侧的枚举与副屏窗口，不改系统显示拓扑）。

## 2. Magisk 守护层（兜底，见 `magisk-module` 分支）

```bash
adb push douyin_noextend_v1.0.0_magisk.zip /sdcard/
adb shell su -c 'magisk --install-module /sdcard/douyin_noextend_v1.0.0_magisk.zip'
adb reboot
```

Magisk 28.1 的 CLI 安装会把完整文件放到 `/data/adb/modules_update/douyin_noextend/`，
**重启后**才搬到 `/data/adb/modules/douyin_noextend/`；安装当期 `modules/` 里只有
`module.prop` + `update` 两个文件属正常，不是安装失败。

模块「操作」按钮（`action.sh`）支持：`status` / `on` / `off` / `calib` / `close` / `test`。

```bash
adb shell su -c 'sh /data/adb/modules/douyin_noextend/action.sh status'
adb shell su -c 'sh /data/adb/modules/douyin_noextend/action.sh calib'   # 换分辨率/换机型后重新标定
adb shell su -c 'sh /data/adb/modules/douyin_noextend/action.sh close'   # 立即关一次
```

## 3. 故障排查

### 模块已启用，抖音还是进扩展模式

LSPosed 日志每个抖音进程都报：

```
This class doesn't implement any sub-interface of XposedModule, skipping it
```

根因：APK 里同时放了 `assets/xposed_init`（传统入口）与 `META-INF/xposed/java_init.list`
（LibXposed 现代 API 入口）。LSPosed 1.9.x 见到 `java_init.list` 就按现代模块加载，
要求入口类实现 `XposedModule` 的子接口；而 `HookEntry` 实现的是
`de.robv.android.xposed.IXposedHookLoadPackage`，于是整类被跳过，四层钩子一个都没挂上。

修复：

1. 只保留 `assets/xposed_init`，删除 `META-INF/xposed/java_init.list`
2. `module.prop` 用 `minApiVersion=82 / targetApiVersion=82`
3. `:app:clean` 后用**同一 keystore** 重编、覆盖安装
4. **强制停止抖音**再打开（旧进程不会重新加载钩子）

### 其它

| 现象 | 处理 |
|---|---|
| 守护 `status` 显示标定失败 | 跑 `calib.sh` / `action.sh calib`；`inject.sh` 缺 map 会拒绝注入，不会乱点 |
| 点击后扩展仍在 | 提高 `MAX_ATTEMPTS`；检查 `CLOSE_X/Y` 是否随抖音版本漂移；`FALLBACK` 可加 `reclose` |
| 触摸注入无效 | 确认 `TOUCH_DEV=/dev/input/event10`、`TOUCH_NAME="ELAN Touchscreen"`（含空格必须加引号）与 root 权限 |
| `touch EXTERNAL` 外接触摸 | 本模块只读 abs 范围换算，不修改系统 absinfo |
| 修改 LSP 配置不生效 | 必须强停抖音；确认文件在 `/data/local/tmp/dnxe_lsp.conf`（不是 `/data/adb`） |
