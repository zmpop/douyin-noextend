package com.workbuddy.dnxe.lsposed;

import android.app.Dialog;
import android.hardware.display.DisplayManager;
import android.view.Display;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;

import java.io.File;
import java.util.Scanner;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage;

/**
 * 抖音大屏扩展拦截 · LSPosed 入口（「优先直接拦截」层）
 *
 * 目标：让抖音【根本进不去】大屏扩展模式，而不是等它出现后再去关。
 *       Magisk 模块 douyin_noextend 的守护是「检测->关闭」兜底层，二者可同时启用：
 *       LSPosed 拦住绝大多数路径，漏网的由守护关掉。
 *
 * 拦截点由浅入深，每层可独立开关（读 /data/adb/dnxe/lsp.conf）：
 *   L1  DisplayManager#getDisplays() / getDisplays(category)
 *       —— 只上报 DEFAULT_DISPLAY，抖音枚举不到外接屏，最干净、零副作用，优先命中。
 *   L1b DisplayManagerGlobal#getDisplayIds()（隐藏 API）
 *       —— 覆盖绕过 DisplayManager 包装类、直接走 Global 的路径。
 *   L2  WindowManagerGlobal#addView() / WindowManagerImpl#addView()
 *       —— 即便抖音拿到了副屏 Display，TYPE_PRESENTATION 窗口也加不进 WM。
 *   L3  android.app.Presentation#show() / Dialog#show()
 *       —— 最后兜底：Presentation 对象可以正常构造，但不真正显示，
 *          比在 addView 里 setResult(null) 更安全（不会破坏 Dialog 生命周期导致崩溃）。
 *
 * 开关键（不存在时全部默认开启）：L1=true  L1B=true  L2=true  L3=true  LOG=true
 * 作用域只需勾选 com.ss.android.ugc.aweme（见 scope.list / xposedscope）。
 */
public class HookEntry implements IXposedHookLoadPackage {

    private static final String TAG = "DNXE";
    private static final String TARGET_PKG = "com.ss.android.ugc.aweme";
    private static final int TYPE_PRESENTATION = 2037; // WindowManager.LayoutParams.TYPE_PRESENTATION
    // LSPosed 模块运行在抖音进程（untrusted_app），读不到 /data/adb(0700 root)。
    // 配置放 /data/local/tmp（0771 shell，全局可读），由 Magisk customize.sh 生成并 chmod 644。
    private static final String CONF = "/data/local/tmp/dnxe_lsp.conf";

    private boolean enabled, l1, l1b, l2, l3, verbose;

    @Override
    public void handleLoadPackage(final XC_LoadPackage.LoadPackageParam lp) {
        if (!TARGET_PKG.equals(lp.packageName)) return;
        readConf();
        if (!enabled) { log("模块已在 lsp.conf 中停用，不注入任何钩子"); return; }

        int n = 0;
        if (l1  && hookDisplayManager())      n++;
        if (l1b && hookDisplayManagerGlobal(lp)) n++;
        if (l2  && hookWindowManager(lp))     n++;
        if (l3  && hookPresentation(lp))      n++;
        log("抖音进程已注入，生效钩子层数=" + n + " (L1=" + l1 + " L1B=" + l1b + " L2=" + l2 + " L3=" + l3 + ")");
    }

    /** 读取纯文本配置，逐行 KEY=VALUE；任何异常都回退到「全开」，保证拦截不失效 */
    private void readConf() {
        enabled = true; l1 = true; l1b = true; l2 = true; l3 = true; verbose = true;
        File f = new File(CONF);
        if (!f.canRead()) return;
        Scanner sc = null;
        try {
            sc = new Scanner(f);
            while (sc.hasNextLine()) {
                String line = sc.nextLine().trim();
                if (line.startsWith("#") || line.isEmpty()) continue;
                int p = line.indexOf('=');
                if (p < 0) continue;
                String k = line.substring(0, p).trim();
                String v = line.substring(p + 1).trim();
                boolean on = v.equalsIgnoreCase("1") || v.equalsIgnoreCase("true");
                switch (k) {
                    case "ENABLED": enabled = on; break;
                    case "L1":      l1 = on; break;
                    case "L1B":     l1b = on; break;
                    case "L2":      l2 = on; break;
                    case "L3":      l3 = on; break;
                    case "LOG":     verbose = on; break;
                }
            }
        } catch (Throwable t) {
            // 配置读失败：保持默认全开，绝不因为一个配置文件就让拦截失效
            log("读配置失败，按默认全开处理: " + t);
        } finally {
            if (sc != null) try { sc.close(); } catch (Throwable ignored) {}
        }
    }

    /** L1：过滤 DisplayManager 返回的屏幕数组，只留主屏 */
    private boolean hookDisplayManager() {
        try {
            XC_MethodHook filter = new XC_MethodHook() {
                @Override
                protected void afterHookedMethod(MethodHookParam param) {
                    Object res = param.getResult();
                    if (!(res instanceof Display[])) return;
                    Display[] all = (Display[]) res;
                    int keep = 0;
                    for (Display d : all) if (d != null && d.getDisplayId() == Display.DEFAULT_DISPLAY) keep++;
                    if (keep == all.length) return; // 本来就只有主屏，不动
                    Display[] out = new Display[keep];
                    int i = 0;
                    for (Display d : all) if (d != null && d.getDisplayId() == Display.DEFAULT_DISPLAY) out[i++] = d;
                    param.setResult(out);
                    log("L1 隐藏副屏：原 " + all.length + " 屏 -> 只上报主屏");
                }
            };
            XposedHelpers.findAndHookMethod(DisplayManager.class, "getDisplays", filter);
            try {
                XposedHelpers.findAndHookMethod(DisplayManager.class, "getDisplays", String.class, filter);
            } catch (Throwable ignored) { /* 部分 ROM 无 category 重载 */ }
            return true;
        } catch (Throwable t) {
            log("L1 挂载失败: " + t);
            return false;
        }
    }

    /**
     * L1b：隐藏类 android.hardware.display.DisplayManagerGlobal#getDisplayIds()
     * 返回 int[]，只保留 DEFAULT_DISPLAY(0)。用 hookAllMethods 兼容不同签名。
     */
    private boolean hookDisplayManagerGlobal(XC_LoadPackage.LoadPackageParam lp) {
        try {
            final Class<?> cls = XposedHelpers.findClass(
                    "android.hardware.display.DisplayManagerGlobal", lp.classLoader);
            XposedBridge.hookAllMethods(cls, "getDisplayIds", new XC_MethodHook() {
                @Override
                protected void afterHookedMethod(MethodHookParam param) {
                    Object res = param.getResult();
                    if (!(res instanceof int[])) return;
                    int[] all = (int[]) res;
                    int keep = 0;
                    for (int id : all) if (id == Display.DEFAULT_DISPLAY) keep++;
                    if (keep == all.length) return;
                    int[] out = new int[keep];
                    int i = 0;
                    for (int id : all) if (id == Display.DEFAULT_DISPLAY) out[i++] = id;
                    param.setResult(out);
                    log("L1B 隐藏副屏 id：原 " + all.length + " 个 -> 只上报主屏");
                }
            });
            return true;
        } catch (Throwable t) {
            log("L1B 挂载失败（该 ROM 可能无此路径，可关）: " + t);
            return false;
        }
    }

    /**
     * L2：拦截 TYPE_PRESENTATION 窗口加入 WindowManager。
     * 同时挂 WindowManagerGlobal#addView（最终汇聚点）与 WindowManagerImpl#addView（包装层）。
     */
    private boolean hookWindowManager(XC_LoadPackage.LoadPackageParam lp) {
        boolean ok = false;
        XC_MethodHook block = new XC_MethodHook() {
            @Override
            protected void beforeHookedMethod(MethodHookParam param) {
                for (Object a : param.args) {
                    if (a instanceof WindowManager.LayoutParams) {
                        WindowManager.LayoutParams wp = (WindowManager.LayoutParams) a;
                        if (wp.type == TYPE_PRESENTATION) {
                            // setResult 会让 Xposed 跳过原方法；addView 为 void，不会破坏调用栈
                            param.setResult(null);
                            log("L2 拦截 TYPE_PRESENTATION 窗口添加");
                            return;
                        }
                    }
                }
            }
        };
        try {
            Class<?> global = XposedHelpers.findClass("android.view.WindowManagerGlobal", lp.classLoader);
            XposedBridge.hookAllMethods(global, "addView", block);
            ok = true;
        } catch (Throwable t) { log("L2/Global 挂载失败: " + t); }
        try {
            XposedHelpers.findAndHookMethod("android.view.WindowManagerImpl", lp.classLoader,
                    "addView", View.class, ViewGroup.LayoutParams.class, block);
            ok = true;
        } catch (Throwable t) { log("L2/Impl 挂载失败: " + t); }
        return ok;
    }

    /**
     * L3：拦截 Presentation/Dialog 的 show()。
     * 只在窗口 type 确为 TYPE_PRESENTATION 时拦截，普通弹窗不受影响。
     * 相比在 addView 里拦，这里拦不会导致 Dialog 内部状态机残缺。
     */
    private boolean hookPresentation(XC_LoadPackage.LoadPackageParam lp) {
        boolean ok = false;
        XC_MethodHook blockShow = new XC_MethodHook() {
            @Override
            protected void beforeHookedMethod(MethodHookParam param) {
                Object o = param.thisObject;
                if (!(o instanceof Dialog)) return;
                Dialog d = (Dialog) o;
                if (d.getWindow() == null) return;
                WindowManager.LayoutParams wp = d.getWindow().getAttributes();
                if (wp != null && wp.type == TYPE_PRESENTATION) {
                    param.setResult(null);
                    log("L3 拦截 Presentation.show()");
                }
            }
        };
        try {
            Class<?> pres = XposedHelpers.findClass("android.app.Presentation", lp.classLoader);
            XposedBridge.hookAllMethods(pres, "show", blockShow);
            ok = true;
        } catch (Throwable t) { log("L3/Presentation 挂载失败: " + t); }
        try {
            XposedHelpers.findAndHookMethod(Dialog.class, "show", blockShow);
            ok = true;
        } catch (Throwable t) { log("L3/Dialog 挂载失败: " + t); }
        return ok;
    }

    private void log(String msg) {
        if (verbose) XposedBridge.log("[" + TAG + "] " + msg);
    }
}
