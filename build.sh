#!/bin/zsh
# Builds and signs "build/Fan Curve.app".
set -euo pipefail
cd "${0:A:h}"

swift build -c release --arch arm64
bin=$(swift build -c release --arch arm64 --show-bin-path)
app="build/Fan Curve.app"
identity="Developer ID Application: Alexander Korte (KSH6P6Y39N)"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Library/LaunchDaemons"
cp Resources/Info.plist "$app/Contents/"
mkdir "$app/Contents/Resources"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp Resources/com.ghentilabs.fancurve.helper.plist "$app/Contents/Library/LaunchDaemons/"
cp "$bin/FanCurve" "$bin/FanCurveHelper" "$app/Contents/MacOS/"

codesign --force --options runtime --timestamp=none --identifier com.ghentilabs.fancurve.helper \
	--sign "$identity" "$app/Contents/MacOS/FanCurveHelper"
codesign --force --options runtime --timestamp=none --sign "$identity" "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
