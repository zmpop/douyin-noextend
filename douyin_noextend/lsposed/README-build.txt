编译 LSPosed 拦截层 APK
==========================================================
【编译环境需求】（由 app/build.gradle 的 AGP 8.1.4 + compileSdk 33 推出）
  - JDK 17            （AGP 8.x 强制；apt install openjdk-17-jdk-headless）
  - Gradle 8.0 ~ 8.5  （AGP 8.1.4 兼容区间；实测 8.5）
  - Android SDK：platforms/android-33 + build-tools/33.x（aapt2/d8/zipalign/apksigner）
  - 网络：需能访问 dl.google.com、maven.google.com、repo1.maven.org、services.gradle.org
          以及 Xposed 官方仓库 https://api.xposed.info/
  - 磁盘约 3 GB，无需显示器/模拟器；Ubuntu 22.04 x86_64 4 核实测首编 3 分 39 秒

【最快路径 · Ubuntu/Debian root，两条命令】
  bash setup_build.sh        # 装 JDK17 + cmdline-tools + android-33 + build-tools + Gradle 8.5 到 /opt
  export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64 ANDROID_HOME=/opt/android-sdk GRADLE_BIN=/opt/gradle-8.5/bin/gradle
  bash build.sh              # 编译 -> zipalign -> apksigner 自签名 -> dist/DouyinNoExtend-v1.0.0-signed.apk
  签名密钥 keystore/dnxe.jks（口令 dnxe123456，别名 dnxe），首次生成后务必保留：同包名升级安装必须同签名。

以下为其它环境的方式：

方式 A · Android Studio（推荐）
  1) 用 Android Studio 打开 lsposed/ 目录（它识别 settings.gradle + build.gradle）
  2) 等待 Gradle Sync 自动下载 com.android.tools.build:gradle:8.1.4 与 Xposed API 82
  3) Build -> Build Bundle(s)/APK(s) -> Build APK(s)
  4) 产物 app/build/outputs/apk/debug/app-debug.apk，adb install 安装
  5) LSPosed 管理器 -> 模块 -> 勾选「抖音大屏扩展拦截」，作用域仅 com.ss.android.ugc.aweme
  6) 强制停止抖音并重开；管理器「日志」里以 TAG=DNXE 过滤可看每层命中

方式 B · 命令行
  export ANDROID_HOME=/path/to/android-sdk      # 需包含 platforms/android-33、build-tools/33.x
  cd lsposed && bash build.sh                   # 内部调用 gradle :app:assembleRelease
  # 若系统无 gradle，可先 `gradle wrapper` 生成 wrapper，或直接用 Android Studio 带的那份

方式 C · 纯 SDK 手工编译（无 Gradle，最精简）
  # 需要：android.jar、Xposed API 82 jar（XposedBridgeApi-82.jar）、aapt2、d8、zipalign、apksigner
  javac -source 11 -target 11 \
        -cp "$SDK/platforms/android-33/android.jar:XposedBridgeApi-82.jar" \
        -d build/classes \
        app/src/main/java/com/workbuddy/dnxe/lsposed/HookEntry.java
  d8 --lib "$SDK/platforms/android-33/android.jar" --output build/dex build/classes/**/*.class
  # 再用 aapt2 打包 res/AndroidManifest/assets/xposed_init/resources/META-INF/xposed/*
  # 成未签名 APK，塞入 classes.dex，zipalign + apksigner 签名即可。
  # 注意：只打 assets/xposed_init（传统入口）；不要打 META-INF/xposed/java_init.list，
  # 否则 LSPosed 1.9.x 会把模块当现代 API 模块加载并跳过 IXposedHookLoadPackage 入口类。

依赖说明
  compileOnly 'de.robv.android.xposed:api:82' —— 仅编译期用，运行期由 LSPosed 框架提供，
  不要把 Xposed API 打进 APK（会冲突）。minSdk 26 / compileSdk 33 / targetSdk 33。
  该坐标只存在于 Xposed 官方仓库 https://api.xposed.info/（Google Maven / Maven Central 查不到），
  settings.gradle 的 dependencyResolutionManagement 必须声明该仓库，否则报
  "Could not find de.robv.android.xposed:api:82"。

作用域
  scope.list 与 arrays.xml 均只声明 com.ss.android.ugc.aweme。
  LSPosed 新版支持 staticScope=true，模块无需 UI 即可生效。

故障排查：模块已启用却不生效（实测踩过）
  现象：LSPosed 日志每个抖音进程都报
        "This class doesn't implement any sub-interface of XposedModule, skipping it"
        （/data/adb/lspd/log/modules_*.log），扩展模式照常出现。
  根因：APK 里同时放了 assets/xposed_init（传统入口）与
        META-INF/xposed/java_init.list（LibXposed 现代 API 入口）。LSPosed 1.9.x 见到
        java_init.list 就按现代模块加载，要求入口类实现 XposedModule 的子接口；
        HookEntry 实现的是传统 de.robv.android.xposed.IXposedHookLoadPackage，
        于是整类被跳过，四层钩子一个都没挂上。
  修法：只保留 assets/xposed_init；module.prop 用 minApiVersion=82 / targetApiVersion=82。
        本工程的 test_module.sh 第 13 节与 build_zips.py 都有对应断言，防止回归。
  验证：覆盖安装后必须【强制停止抖音】再打开（旧进程不会重新加载钩子）。
        日志应依次出现
          Loading legacy module com.workbuddy.dnxe.lsposed
          [DNXE] 抖音进程已注入，生效钩子层数=4 (L1=true L1B=true L2=true L3=true)
          [DNXE] L1 隐藏副屏：原 2 屏 -> 只上报主屏
        并且 dumpsys window windows 里 ty=PRESENTATION 计数为 0、直播间无扩展浮层。
  参照：设备上 com.liu.insetfix 是现代模块（java_init.list + minApiVersion=100），
        com.omarea.vtools 是传统模块（仅 assets/xposed_init），两者入口形态互斥。
