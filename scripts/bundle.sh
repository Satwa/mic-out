#!/bin/zsh
# Builds "build/Mic Out.app". macOS only gives access to microphones to a signed app bundle.
set -e
cd ${0:a:h}/..
swift build -c release --product MicOut
products=$(swift build -c release --show-bin-path)
app="build/Mic Out.app/Contents"
rm -rf "build/Mic Out.app"
mkdir -p "$app/MacOS" "$app/Resources"
cp Support/Info.plist "$app/"
cp -R Support/en.lproj Support/fr.lproj "$app/Resources/"
# It works from a folder of its own, so it needs full paths.
xcrun actool "$PWD/Support/AppIcon.icon" --compile "$PWD/$app/Resources" --app-icon AppIcon --platform macosx \
  --minimum-deployment-target 26.0 --output-partial-info-plist /dev/null \
  --output-format human-readable-text --errors --warnings
cp "$products/MicOut" "$app/MacOS/"
cp -R "$products"/*.bundle "$app/Resources/"
# A stable identity keeps the permissions between builds; ad hoc signing asks again each time.
identity=$(security find-identity -v -p codesigning | grep -oE '[0-9A-F]{40}' | head -1)
codesign --force --sign "${identity:--}" "build/Mic Out.app"
echo "build/Mic Out.app"
