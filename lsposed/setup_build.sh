#!/bin/bash
# 在 Ubuntu/Debian 上搭建 Android 编译环境（需 root）：
#   JDK 17 + Android cmdline-tools + platforms;android-33 + build-tools;33.0.2 + Gradle 8.5
# 之后编译：export ANDROID_HOME=/opt/android-sdk GRADLE_BIN=/opt/gradle-8.5/bin/gradle; bash build.sh
set -e
export DEBIAN_FRONTEND=noninteractive
echo "== 1. JDK 17 =="
apt-get update -qq
apt-get install -y -qq openjdk-17-jdk-headless unzip zip curl >/dev/null
java -version 2>&1
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
echo "JAVA_HOME=$JAVA_HOME"

echo "== 2. Android cmdline-tools =="
mkdir -p /opt/android-sdk/cmdline-tools
if [ ! -f /opt/cmdline-tools.zip ]; then
  curl -fL --retry 3 -o /opt/cmdline-tools.zip https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
fi
mkdir -p /opt/ctmp
unzip -q -o /opt/cmdline-tools.zip -d /opt/ctmp
mkdir -p /opt/android-sdk/cmdline-tools/latest
cp -r /opt/ctmp/cmdline-tools/. /opt/android-sdk/cmdline-tools/latest/
export ANDROID_HOME=/opt/android-sdk
export PATH=$PATH:/opt/android-sdk/cmdline-tools/latest/bin

echo "== 3. sdkmanager 安装 platform / build-tools =="
yes | sdkmanager --licenses >/dev/null 2>&1 || true
sdkmanager "platforms;android-33" "build-tools;33.0.2" "platform-tools"

echo "== 4. Gradle 8.5 =="
if [ ! -f /opt/gradle-8.5-bin.zip ]; then
  curl -fL --retry 3 -o /opt/gradle-8.5-bin.zip https://services.gradle.org/distributions/gradle-8.5-bin.zip
fi
unzip -q -o /opt/gradle-8.5-bin.zip -d /opt
chmod +x /opt/gradle-8.5/bin/gradle
/opt/gradle-8.5/bin/gradle -v 2>&1 | head -4

echo "== 环境就绪 =="
ls /opt/android-sdk/platforms /opt/android-sdk/build-tools
ls -l /opt/android-sdk/platforms/android-33/android.jar
for t in aapt2 d8 zipalign apksigner; do ls /opt/android-sdk/build-tools/33.0.2/$t >/dev/null && echo "  ok $t"; done
