"""Generate the isolated Godot 4.4.1 custom Android template from the local official zip."""
import argparse, os, re, shutil, tempfile, zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
VERSION = "4.4.1.stable"
OUT = ROOT / "android" / "yumori_test"
DEFAULT = Path(os.getenv("APPDATA", ".")) / "Godot" / "export_templates" / VERSION / "android_source.zip"

def change(file, pattern, value):
    src = file.read_text(encoding="utf-8")
    result, count = re.subn(pattern, lambda m: value, src, flags=re.M)
    if count != 1:
        raise SystemExit("Unexpected Godot template layout: " + str(file) + " pattern " + pattern)
    file.write_text(result, encoding="utf-8")

def generate(src, dest):
    build = dest / "build"
    with zipfile.ZipFile(src) as z:
        if not {"AndroidManifest.xml","build.gradle","gradlew.bat","config.gradle","gradle/wrapper/gradle-wrapper.properties"}.issubset(z.namelist()):
            raise SystemExit("Expected official android_source.zip for Godot 4.4.1.stable")
        if not any(p.startswith("libs/debug/") and p.endswith(".aar") for p in z.namelist()):
            raise SystemExit("Missing debug Godot AAR")
        z.extractall(build)
    (dest / ".build_version").write_text(VERSION, encoding="utf-8")
    (build / ".gdignore").touch()
    if (build / "gradlew").is_file():
        (build / "gradlew").chmod(0o755)
    cfg = build / "config.gradle"
    for name, val in {"compileSdk":"36","buildTools":"'35.0.0'","androidGradlePlugin":"'8.13.2'","kotlinVersion":"'2.3.0'"}.items():
        change(cfg, r"^\s*" + name + r"\s*:[^,]+,", "    " + name + ": " + val + ",")
    change(build / "gradle/wrapper/gradle-wrapper.properties", r"^distributionUrl=.*$", r"distributionUrl=https\://services.gradle.org/distributions/gradle-8.13-bin.zip")
    gradle = build / "build.gradle"
    change(gradle, r"^dependencies\s*\{", """dependencies {
    debugImplementation 'com.google.android.gms:play-services-ads:25.6.0'""")
    change(gradle, r"(?s:    kotlinOptions\s*\{[^}]*\})", "")
    with gradle.open("a",encoding="utf-8") as f:
        f.write("""
kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }
androidComponents {
    beforeVariants(selector().all()) { v ->
        if (v.buildType != 'debug') v.enable = false
    }
}
""")
    manifest = build / "AndroidManifest.xml"
    change(manifest, "</application>", """    <meta-data android:name="org.godotengine.plugin.v2.YumoriTestAds" android:value="com.yumori.adtest.YumoriTestAds" />
        <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="ca-app-pub-3940256099942544~3347511713" />
    </application>""")
    ET.parse(manifest)
    target = build / "src/com/yumori/adtest"
    target.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(HERE / "YumoriTestAds.java", target / "YumoriTestAds.java")

if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--template",type=Path,default=DEFAULT)
    opts=parser.parse_args()
    if not opts.template.is_file():
        raise SystemExit("Install matching Godot export templates or pass --template PATH: " + str(opts.template))
    if not (ROOT / "project.godot").exists() or 'name="Android AdMob Test"' not in (ROOT / "export_presets.cfg").read_text(encoding="utf-8"):
        raise SystemExit("Apply the kit to the Yumori project first.")
    if OUT.exists():
        raise SystemExit("Existing template preserved. Reuse it or move it aside before regenerating: "+str(OUT))
    OUT.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT.parent) as tmp:
        dest=Path(tmp) / "template"
        generate(opts.template, dest)
        dest.rename(OUT)
    print("Prepared", OUT)
