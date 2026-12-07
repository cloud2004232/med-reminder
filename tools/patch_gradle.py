#!/usr/bin/env python3
"""يضيف إعداد core library desugaring المطلوب لمكتبة الإشعارات.

الاستخدام:  python3 tools/patch_gradle.py <مجلد مشروع Flutter>
يدعم build.gradle.kts و build.gradle. آمن لو شغّلته أكثر من مرة.
"""
import pathlib
import re
import sys

DESUGAR = "2.1.4"


def patch_kts(path: pathlib.Path) -> None:
    s = path.read_text(encoding="utf8")
    if "isCoreLibraryDesugaringEnabled" in s:
        print("kts: already patched")
        return
    if "compileOptions" in s:
        s = re.sub(r"(compileOptions\s*\{)", lambda m: m.group(1) + "\n        isCoreLibraryDesugaringEnabled = true", s, count=1)
    else:
        s = s.replace("android {", "android {\n    compileOptions {\n        isCoreLibraryDesugaringEnabled = true\n    }", 1)
    s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:%s")\n}\n' % DESUGAR
    path.write_text(s, encoding="utf8")
    print("kts: patched")


def patch_groovy(path: pathlib.Path) -> None:
    s = path.read_text(encoding="utf8")
    if "coreLibraryDesugaringEnabled" in s:
        print("groovy: already patched")
        return
    if "compileOptions" in s:
        s = re.sub(r"(compileOptions\s*\{)", lambda m: m.group(1) + "\n        coreLibraryDesugaringEnabled true", s, count=1)
    else:
        s = s.replace("android {", "android {\n    compileOptions {\n        coreLibraryDesugaringEnabled true\n    }", 1)
    s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:%s'\n}\n" % DESUGAR
    path.write_text(s, encoding="utf8")
    print("groovy: patched")


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: patch_gradle.py <flutter project dir>")
    app = pathlib.Path(sys.argv[1]) / "android" / "app"
    kts, groovy = app / "build.gradle.kts", app / "build.gradle"
    if kts.exists():
        patch_kts(kts)
    elif groovy.exists():
        patch_groovy(groovy)
    else:
        sys.exit("android/app/build.gradle(.kts) not found in " + str(app))


if __name__ == "__main__":
    main()
