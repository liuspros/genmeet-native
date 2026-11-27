"""Run once after `flutter create` and `flutterfire configure`.
Adds the Google services plugin, desugaring (needed by notifications) and minSdk 23.
Safe to run twice. Works with both the Kotlin (.kts) and Groovy Gradle files."""
import pathlib, re

root = pathlib.Path("android")
GS = "4.4.2"

def edit(rel, fn):
    p = root / rel
    if not p.exists():
        return
    s = p.read_text()
    n = fn(s)
    if n != s:
        p.write_text(n)
        print("patched", rel)

def settings_kts(s):
    if "google-services" in s: return s
    return re.sub(r"(plugins\s*\{)", r'\1\n    id("com.google.gms.google-services") version "%s" apply false' % GS, s, count=1)

def settings_groovy(s):
    if "google-services" in s: return s
    return re.sub(r"(plugins\s*\{)", r'\1\n    id "com.google.gms.google-services" version "%s" apply false' % GS, s, count=1)

def app_kts(s):
    if "google-services" not in s:
        s = re.sub(r"(plugins\s*\{[^}]*)\}", r'\1    id("com.google.gms.google-services")\n}', s, count=1)
    if "isCoreLibraryDesugaringEnabled" not in s:
        s = re.sub(r"(compileOptions\s*\{)", r"\1\n        isCoreLibraryDesugaringEnabled = true", s, count=1)
    if "coreLibraryDesugaring(" not in s:
        dep = '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n'
        if re.search(r"^dependencies\s*\{", s, re.M):
            s = re.sub(r"(^dependencies\s*\{\n)", r"\1" + dep, s, count=1, flags=re.M)
        else:
            s += "\ndependencies {\n" + dep + "}\n"
    return s.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")

def app_groovy(s):
    if "google-services" not in s:
        s = re.sub(r"(plugins\s*\{[^}]*)\}", r'\1    id "com.google.gms.google-services"\n}', s, count=1)
    if "coreLibraryDesugaringEnabled" not in s:
        s = re.sub(r"(compileOptions\s*\{)", r"\1\n        coreLibraryDesugaringEnabled true", s, count=1)
    if "coreLibraryDesugaring '" not in s:
        dep = "    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n"
        if re.search(r"^dependencies\s*\{", s, re.M):
            s = re.sub(r"(^dependencies\s*\{\n)", r"\1" + dep, s, count=1, flags=re.M)
        else:
            s += "\ndependencies {\n" + dep + "}\n"
    return s.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 23")

edit("settings.gradle.kts", settings_kts)
edit("settings.gradle", settings_groovy)
edit("app/build.gradle.kts", app_kts)
edit("app/build.gradle", app_groovy)
print("done")
