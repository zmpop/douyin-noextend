# 编译 LSPosed 拦截层 APK

## 环境需求

由 `app/build.gradle` 的 AGP 8.1.4 + `compileSdk 33` 推出：

| 项 | 要求 |
|---|---|
| JDK | 17（AGP 8.x 强制） |
| Gradle | 8.0 ~ 8.5（实测 8.5） |
| Android SDK | `platforms/android-33` + `build-tools/33.x`（aapt2 / d8 / zipalign / apksigner） |
| 网络 | `dl.google.com`、`maven.google.com`、`repo1.maven.org`、`services.gradle.org`，以及 Xposed 官方仓库 `https://api.xposed.info/` |
| 资源 | 约 3 GB 磁盘，无需显示器/模拟器 |

`XposedBridgeApi-82.jar` 的坐标 `de.robv.android.xposed:api:82` **只存在于 `https://api.xposed.info/`**，
Google Maven / Maven Central 查不到，因此 `settings.gradle` 的 `dependencyResolutionManagement` 必须声明该仓库：

```groovy
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven { url 'https://api.xposed.info/' }
    }
}
```

`compileOnly` 引入，运行期由 LSPosed 框架提供，**不要把 Xposed API 打进 APK**。
`minSdk 26 / compileSdk 33 / targetSdk 33`。

## Ubuntu 服务器实测路径（本项目的构建机）

已在 Ubuntu 22.04 x86_64（root）装好 JDK17、`platforms;android-33`、`build-tools;33.0.2`、`/opt/gradle-8.5`，
源码位于 `/root/dnxe_build/lsposed`。首编约 3 分 39 秒。

```bash
bash setup_build.sh          # 首次：安装 JDK17 + cmdline-tools + SDK + Gradle 到 /opt
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export ANDROID_HOME=/opt/android-sdk
export GRADLE_BIN=/opt/gradle-8.5/bin/gradle
bash build.sh                # :app:clean -> assembleRelease -> zipalign -> apksigner -> dist/*.apk
```

`build.sh` 产出 `dist/DouyinNoExtend-v1.0.0-signed.apk`。
签名密钥 `keystore/dnxe.jks`（别名 `dnxe`）首次生成后务必保留：**同包名升级覆盖安装必须同签名**。

## 其它方式

- **Android Studio**：打开 `lsposed/` 目录 → Gradle Sync → Build APK(s) → `app/build/outputs/apk/debug/app-debug.apk`
- **纯 SDK 手工编译**：`javac -source 11 -target 11`（cp = android.jar + XposedBridgeApi-82.jar）→ `d8` →
  `aapt2` 打包 res/AndroidManifest/assets/xposed_init/resources/META-INF/xposed/* → 塞入 classes.dex →
  `zipalign` + `apksigner`
- **打包断言**：`scripts/build_zips.py` 与 `scripts/test_module.sh` 均断言
  「有 `assets/xposed_init` 且**无** `META-INF/xposed/java_init.list`」，防止 legacy 入口回归。

## 入口形态红线

传统 `IXposedHookLoadPackage` 模块只能保留 `assets/xposed_init`。
一旦 APK 里同时出现 `META-INF/xposed/java_init.list`，LSPosed 1.9.x 会按现代模块加载并跳过该入口类。
`module.prop` 用 `minApiVersion=82 / targetApiVersion=82 / staticScope=true`。
