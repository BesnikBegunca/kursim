#!/usr/bin/env bash
# Generates the ios/ and android/ folders (if missing) and applies Kursim's settings.
# Safe to run many times. Used by CI and locally:   bash tool/setup_platforms.sh
set -euo pipefail
cd "$(dirname "$0")/.."

ORG="com.besnikbegunca"
NAME="kursim"            # bundle id / applicationId = com.besnikbegunca.kursim
DISPLAY_NAME="Kursim"

if [ ! -d ios ] || [ ! -d android ]; then
  flutter create --org "$ORG" --project-name "$NAME" --platforms ios,android .
fi
flutter pub get

python3 - "$DISPLAY_NAME" <<'PY'
import pathlib, plistlib, re, sys
display = sys.argv[1]

# ---------- iOS ----------
info_p = pathlib.Path("ios/Runner/Info.plist")
info = plistlib.loads(info_p.read_bytes())
info.update({
    "CFBundleDisplayName": display,
    "CFBundleName": display,
    "ITSAppUsesNonExemptEncryption": False,          # no export-compliance question in TestFlight
    "LSApplicationQueriesSchemes": ["https", "http", "mailto"],
    "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
    "UIRequiresFullScreen": True,
    "NSAppTransportSecurity": {"NSAllowsLocalNetworking": True},  # http://localhost while developing
})
info.pop("UISupportedInterfaceOrientations~ipad", None)
info_p.write_bytes(plistlib.dumps(info))

pbx_p = pathlib.Path("ios/Runner.xcodeproj/project.pbxproj")
pbx = pbx_p.read_text()
pbx = re.sub(r'TARGETED_DEVICE_FAMILY = "?[0-9,]+"?;', 'TARGETED_DEVICE_FAMILY = 1;', pbx)   # iPhone only
pbx = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 13.0;', pbx)
pbx_p.write_text(pbx)

podfile = pathlib.Path("ios/Podfile")
if podfile.exists():
    t = podfile.read_text()
    t = re.sub(r"^#?\s*platform :ios, '[0-9.]+'", "platform :ios, '13.0'", t, flags=re.M)
    podfile.write_text(t)

# ---------- Android ----------
man_p = pathlib.Path("android/app/src/main/AndroidManifest.xml")
man = man_p.read_text()
man = re.sub(r'android:label="[^"]*"', f'android:label="{display}"', man, count=1)
if "android.permission.INTERNET" not in man:
    man = man.replace("<application", '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)
if 'android:scheme="https"' not in man:
    queries = """
    <queries>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
        <intent><action android:name="android.intent.action.SENDTO"/><data android:scheme="mailto"/></intent>
        <intent><action android:name="android.intent.action.PROCESS_TEXT"/><data android:mimeType="text/plain"/></intent>
    </queries>"""
    man = re.sub(r"<queries>.*?</queries>", "", man, flags=re.S)
    man = man.replace("</manifest>", queries + "\n</manifest>")
man_p.write_text(man)

dbg = pathlib.Path("android/app/src/debug/AndroidManifest.xml")
dbg.write_text("""<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <!-- debug builds may talk to http://10.0.2.2:8000 -->
    <application android:usesCleartextTraffic="true"/>
</manifest>
""")
# ---------- iOS push notifications ----------
ad = pathlib.Path("ios/Runner/AppDelegate.swift")
code = ad.read_text()
if "KursimPushPlugin" not in code:
    m = re.search(r"GeneratedPluginRegistrant\.register\(with: ([^)]+)\)", code)
    if not m:
        raise SystemExit("AppDelegate.swift: plugin registration line not found")
    reg = m.group(1)
    code = code.replace(m.group(0), m.group(0) +
        f'\n    KursimPushPlugin.register(with: {reg}.registrar(forPlugin: "KursimPushPlugin")!)', 1)
    code = code.replace("import UIKit", "import UIKit\nimport UserNotifications", 1)
    code += pathlib.Path("ios_native/KursimPush.swift").read_text()
    ad.write_text(code)

ent = pathlib.Path("ios/Runner/Runner.entitlements")
ent.write_text('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>aps-environment</key><string>development</string>
</dict></plist>
''')
pbx = pbx_p.read_text()
if "CODE_SIGN_ENTITLEMENTS" not in pbx:
    pbx = re.sub(r"(\n(\s*)PRODUCT_BUNDLE_IDENTIFIER = com\.besnikbegunca\.kursim;)",
                 r"\n\2CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;\1", pbx)
    pbx_p.write_text(pbx)
# ---------- Android release signing (android/key.properties, written by CI) ----------
for gradle in [pathlib.Path("android/app/build.gradle.kts"), pathlib.Path("android/app/build.gradle")]:
    if not gradle.exists():
        continue
    g = gradle.read_text()
    if "key.properties" in g:
        break
    if gradle.suffix == ".kts":
        g = "import java.util.Properties\nimport java.io.FileInputStream\n\n" + g
        g = g.replace("android {", '''val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {''', 1)
        g = g.replace("    buildTypes {", '''    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {''', 1)
        g = g.replace('signingConfig = signingConfigs.getByName("debug")',
                      'signingConfig = if (keystorePropertiesFile.exists()) signingConfigs.getByName("release") '
                      'else signingConfigs.getByName("debug")')
    else:
        g = g.replace("android {", '''def keystoreProperties = new Properties()
def keystorePropertiesFile = rootProject.file('key.properties')
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
}

android {''', 1)
        g = g.replace("    buildTypes {", '''    signingConfigs {
        release {
            keyAlias keystoreProperties['keyAlias']
            keyPassword keystoreProperties['keyPassword']
            storeFile keystoreProperties['storeFile'] ? file(keystoreProperties['storeFile']) : null
            storePassword keystoreProperties['storePassword']
        }
    }

    buildTypes {''', 1)
        g = g.replace("signingConfig = signingConfigs.debug",
                      "signingConfig = keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug")
        g = g.replace("signingConfig signingConfigs.debug",
                      "signingConfig keystorePropertiesFile.exists() ? signingConfigs.release : signingConfigs.debug")
    gradle.write_text(g)
    break
print("platform settings applied")
PY

dart run flutter_launcher_icons
dart run flutter_native_splash:create
echo "✓ ios/ and android/ are ready"
