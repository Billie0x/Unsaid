#!/bin/bash
# Runs the text tests and takes pictures of the settings page. Usage: tools/sim/run.sh <output folder>
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="$1"; APP="$OUT/build/Host.app"; ID=com.unsaid.simhost
mkdir -p "$APP/UnsaidSettings.bundle"
CC="xcrun --sdk iphonesimulator clang -target $(uname -m)-apple-ios15.0-simulator -fobjc-arc -fmodules -Wall"
$CC -o "$APP/Host" tools/sim/main.m TextEngine.m RulerView.m Crumble.m Sounds.m Drawer.m Pet.m Boss.m -framework AudioToolbox -framework UIKit -framework QuartzCore
$CC -bundle -Wl,-undefined,dynamic_lookup -DUSDRulerView=USDSettingsRulerView -DUSDPetView=USDSettingsPetView -Itools/sim -o "$APP/UnsaidSettings.bundle/UnsaidSettings" \
    Settings/*.m -framework AudioToolbox -framework UIKit -framework QuartzCore
cp Settings/Resources/* "$APP/UnsaidSettings.bundle/"
cat > "$APP/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Host</string><key>CFBundleIdentifier</key><string>$ID</string>
<key>CFBundleName</key><string>Host</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1</string><key>MinimumOSVersion</key><string>15.0</string><key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/><key>UISceneConfigurations</key><dict>
<key>UIWindowSceneSessionRoleApplication</key><array><dict><key>UISceneConfigurationName</key><string>Main</string>
<key>UISceneDelegateClassName</key><string>Scene</string></dict></array></dict></dict></dict></plist>
EOF
codesign -s - -f "$APP/UnsaidSettings.bundle" && codesign -s - -f "$APP"

# The newest iOS that has an iPhone ready
PHONE=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
best = max((tuple(map(int, re.findall(r"\d+", k.split("iOS-")[1]))), d["udid"], d["name"]) for k, v in json.load(sys.stdin)["devices"].items()
           if "iOS-" in k for d in v if d["name"].startswith("iPhone") and "Duo" not in d["name"])
print(best[1]); print("Using", best[2], best[0], file=sys.stderr)')
xcrun simctl boot "$PHONE"
xcrun simctl bootstatus "$PHONE" -b > /dev/null
xcrun simctl install "$PHONE" "$APP"
status=0
xcrun simctl launch --console-pty "$PHONE" $ID test > "$OUT/tests.txt" 2>&1 & test=$!
( sleep 300; kill $test 2>/dev/null ) & 
wait $test || true
cat "$OUT/tests.txt"
grep -q "RESULT all passed" "$OUT/tests.txt" || status=1
for look in top middle bottom light purple custom picker reset dust vacuum shatter burn confetti blackhole glitch melt ink pixelate combo drawer katana dice sounds rulers rulerslight rulersnew pets petslight asleep petpage petrow boss ko; do
    xcrun simctl launch --terminate-running-process --stdout="$OUT/$look.log" "$PHONE" $ID $look
    sleep 6
    xcrun simctl io "$PHONE" screenshot "$OUT/$look.png"
done
rm -rf "$OUT/build"
exit $status
