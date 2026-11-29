#!/bin/bash
# 编译 LSPosed 模块 APK 并签名。需要：JDK 17 + Android SDK(platforms/android-33 + build-tools) + Gradle 8.x
# 用法：ANDROID_HOME=/path/to/sdk [GRADLE_BIN=/opt/gradle-8.5/bin/gradle] bash build.sh
# 产物：lsposed/dist/DouyinNoExtend-v<versionName>-signed.apk（已签名，可直接 adb install / LSPosed 加载）
# 一键搭环境（Ubuntu/Debian）：见同目录 setup_build.sh
set -e
SDK=${ANDROID_HOME:-$ANDROID_SDK_ROOT}
[ -n "$SDK" ] || { echo "请设置 ANDROID_HOME" >&2; exit 1; }
[ -f "$SDK/platforms/android-33/android.jar" ] || { echo "缺少 platforms/android-33" >&2; exit 1; }
[ -n "$JAVA_HOME" ] || export JAVA_HOME=$(dirname $(dirname $(readlink -f "$(command -v java)")) 2>/dev/null || echo "")
[ -x "$JAVA_HOME/bin/java" ] || { echo "缺少 JDK 17（JAVA_HOME=$JAVA_HOME）" >&2; exit 1; }

HERE=$(cd "$(dirname "$0")" && pwd)
cd "$HERE"

# 定位 Gradle：GRADLE_BIN > PATH 中的 gradle > /opt/gradle-*/bin/gradle
GRADLE=${GRADLE_BIN:-$(command -v gradle 2>/dev/null || true)}
[ -x "$GRADLE" ] || GRADLE=$(ls -d /opt/gradle-8.*/bin/gradle 2>/dev/null | sort -V | tail -1 || true)
[ -x "$GRADLE" ] || { echo "找不到 Gradle，请设置 GRADLE_BIN（AGP 8.1.4 需 Gradle 8.0~8.5）" >&2; exit 2; }

echo "== Gradle 构建（$GRADLE） =="
"$GRADLE" --no-daemon -q :app:assembleRelease

UNSIGNED=app/build/outputs/apk/release/app-release-unsigned.apk
[ -f "$UNSIGNED" ] || { echo "未生成 $UNSIGNED" >&2; exit 1; }

# 定位 build-tools（取最新版本）
BT=$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -1)
[ -d "$BT" ] || { echo "缺少 build-tools" >&2; exit 1; }

# 签名密钥：首次生成，之后复用（同包名升级安装必须同签名）
KS_DIR=$HERE/keystore; KS=$KS_DIR/dnxe.jks
KS_PASS=dnxe123456; KS_ALIAS=dnxe
mkdir -p "$KS_DIR"
if [ ! -f "$KS" ]; then
  echo "== 生成自签名密钥 $KS =="
  "$JAVA_HOME/bin/keytool" -genkeypair -v -keystore "$KS" -storepass "$KS_PASS" -keypass "$KS_PASS" \
      -alias "$KS_ALIAS" -keyalg RSA -keysize 2048 -validity 10000 \
      -dname "CN=DouyinNoExtend, OU=workbuddy, O=workbuddy, L=NA, ST=NA, C=CN" >/dev/null 2>&1
fi

# 版本号 -> 文件名
VER=$(grep -o 'versionName *"[^"]*"' app/build.gradle | sed 's/.*"\(.*\)"/\1/')
mkdir -p dist
OUT=dist/DouyinNoExtend-v$VER-signed.apk
ALIGNED=build/aligned.apk
mkdir -p build
echo "== zipalign + apksigner =="
"$BT/zipalign" -f -p 4 "$UNSIGNED" "$ALIGNED"
"$BT/apksigner" sign --ks "$KS" --ks-pass "pass:$KS_PASS" --key-pass "pass:$KS_PASS" --out "$OUT" "$ALIGNED"
"$BT/apksigner" verify --print-certs "$OUT" | head -3

echo "产物: $HERE/$OUT  ($(stat -c %s "$OUT") bytes)"
echo "安装: adb install -r $HERE/$OUT   （LSPosed 管理器勾选模块，作用域仅 com.ss.android.ugc.aweme，重启抖音）"
