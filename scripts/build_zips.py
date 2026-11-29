#!/usr/bin/env python3
"""生成两个可交付 zip，含完整性断言。

坑位记录：曾按「目录名 == lsposed」剪枝，误把 Java 包路径
app/src/main/java/com/workbuddy/dnxe/lsposed/ 一起排除，导致 HookEntry.java 丢失。
现改为按【相对于源码根的相对路径前缀】过滤，不做目录名剪枝。
"""
import os, sys, zipfile, stat

ROOT = 'douyin_noextend'
O1 = 'douyin_noextend_v1.0.0_magisk.zip'
O2 = 'douyin_noextend_lsposed_src_v1.0.0.zip'


def perm(arc):
    name = os.path.basename(arc)
    return 0o755 if (name.endswith('.sh') or name == 'update-binary') else 0o644


def write(z, arc, full):
    zi = zipfile.ZipInfo(arc)
    zi.external_attr = (stat.S_IFREG | perm(arc)) << 16
    zi.compress_type = zipfile.ZIP_DEFLATED
    with open(full, 'rb') as f:
        z.writestr(zi, f.read())


def collect(src, skip_prefixes=()):
    """返回 [(arc, full)]，只按相对路径前缀排除，不按目录名剪枝。"""
    out = []
    for dp, dns, fns in os.walk(src):
        dns[:] = [d for d in dns if d not in ('.git', '.gradle')]
        for fn in sorted(fns):
            full = os.path.join(dp, fn)
            rel = os.path.relpath(full, src).replace('\\', '/')
            if any(rel == p or rel.startswith(p + '/') for p in skip_prefixes):
                continue
            # 排除 Gradle 构建产物目录（按路径，不按目录名，避免误伤包路径）
            if '/build/' in '/' + rel or rel.startswith('build/'):
                continue
            out.append((rel, full))
    return out


def build(out, src, prefix='', skip=(), required=()):
    if os.path.exists(out):
        os.remove(out)
    items = collect(src, skip)
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
        for rel, full in items:
            arc = (os.path.join(prefix, rel) if prefix else rel).replace('\\', '/')
            write(z, arc, full)
    # 完整性断言
    with zipfile.ZipFile(out) as z:
        names = z.namelist()
        assert z.testzip() is None, f'{out}: CRC 失败'
        assert len(names) == len(set(names)), f'{out}: 存在重复条目'
        pfx = (prefix + '/') if prefix else ''
        for r in required:
            assert any((n[len(pfx):] if n.startswith(pfx) else n) == r for n in names), \
                f'{out}: 缺少必需文件 {r}'
    return len(items)


n1 = build(O1, ROOT, skip=('lsposed',), required=(
    'module.prop', 'customize.sh', 'service.sh', 'action.sh', 'uninstall.sh',
    'common/dnxe.sh', 'common/inject.sh', 'common/calib.sh', 'common/detect.awk',
    'common/config.default', 'common/lsp.default', 'README.txt',
    'META-INF/com/google/android/update-binary',
    'META-INF/com/google/android/updater-script',
))

n2 = build(O2, os.path.join(ROOT, 'lsposed'), prefix='DouyinNoExtend', required=(
    'build.gradle', 'settings.gradle', 'build.sh', 'setup_build.sh', 'README-build.txt',
    'app/build.gradle', 'app/src/main/AndroidManifest.xml',
    'app/src/main/assets/xposed_init',
    'app/src/main/java/com/workbuddy/dnxe/lsposed/HookEntry.java',
    'app/src/main/res/values/arrays.xml',
    'app/src/main/resources/META-INF/xposed/module.prop',
    'app/src/main/resources/META-INF/xposed/scope.list',
))

# 现代 API 入口声明会令 LSPosed 1.9.x 跳过传统入口类，必须确保包内不存在
n2_names = zipfile.ZipFile(O2).namelist()
assert not any(n.endswith('META-INF/xposed/java_init.list') for n in n2_names), \
    'LSPosed 源码包内含 java_init.list，LSPosed 会按现代 API 加载并跳过 HookEntry'

for o, n in ((O1, n1), (O2, n2)):
    print(f'{o}: {os.path.getsize(o)}B  条目={n}  CRC=OK  必需文件齐全')
print('打包断言全部通过')
