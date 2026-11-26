#!/bin/zsh
set -euo pipefail
project_dir="${0:A:h}"
destination="${1:-$project_dir/build}"
app="$destination/函吉的小日子.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$project_dir/.build-cache"
swiftc -swift-version 5 -O -parse-as-library -target arm64-apple-macosx13.0 \
  -module-cache-path "$project_dir/.build-cache" \
  "$project_dir"/Sources/*.swift -o "$app/Contents/MacOS/HanjiCompanion" \
  -framework AppKit -framework SwiftUI -framework QuartzCore -framework ImageIO -framework AVFoundation
for old_asset in hanji hanji-life ganma olen tudou; do rm -f "$app/Contents/Resources/$old_asset.png"; done
for cat in hanji-smooth ganma-smooth olen-smooth tudou-smooth props paw-play meal-eating meal-drinking shop-jump shop-hug shop-nibble shop-push; do cp "$project_dir/Resources/$cat.png" "$app/Contents/Resources/$cat.png"; done
cp "$project_dir/Resources/CREDITS.txt" "$app/Contents/Resources/CREDITS.txt"
cp -R "$project_dir/Resources/Sounds" "$app/Contents/Resources/"
if [[ -f "$project_dir/Resources/Hanji.icns" ]]; then cp "$project_dir/Resources/Hanji.icns" "$app/Contents/Resources/Hanji.icns"; fi
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>family.hanji.companion</string>
<key>CFBundleName</key><string>函吉的小日子</string>
<key>CFBundleDisplayName</key><string>函吉的小日子</string>
<key>CFBundleExecutable</key><string>HanjiCompanion</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.3.2</string>
<key>CFBundleVersion</key><string>7</string>
<key>CFBundleIconFile</key><string>Hanji</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><false/>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>函吉的小日子 · 家庭離線陪伴版</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
printf '%s\n' "$app"
