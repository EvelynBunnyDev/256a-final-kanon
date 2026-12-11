#!/bin/bash
# package.sh — build the 花音 web folder from the code folder.
#   web/assets/screenshots   <- code/shots (the autopilot's screenshots)
#   web/code/                <- the .ck files, font, README (browsable)
#   web/kanon-code.zip       <- project files, no intermediates
#   web/kanon-macos.zip      <- kanon.app: chuck + ChuGL + the code
#   web/media/kanon.mp4      <- the film (full quality); kanon-web.mp4 (smaller)
# usage: tools/package.sh   (from the project root, after the film is made)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CODE="$ROOT/code"; WEB="$ROOT/web"; BUILD="$ROOT/build"
mkdir -p "$WEB/assets/screenshots" "$WEB/assets/sketches" "$WEB/media" "$BUILD"

SRC=(main.ck acoustics.ck sound.ck flower.ck garden.ck levels.ck util.ck README.md fonts/ShipporiMincho-Regular.ttf fonts/OFL.txt tools/film.swift sketches/sketches.ck)

# screenshots (png -> smaller jpg-quality png via sips resize to 1600 wide)
for f in "$CODE"/shots/*.png; do
  sips -Z 1600 "$f" --out "$WEB/assets/screenshots/$(basename "$f")" >/dev/null
done

# browsable code
rm -rf "$WEB/code"; mkdir -p "$WEB/code/fonts" "$WEB/code/tools" "$WEB/code/sketches"
for f in "${SRC[@]}"; do cp "$CODE/$f" "$WEB/code/$f"; done

# kanon-code.zip
STAGE="$BUILD/kanon"; rm -rf "$STAGE"; mkdir -p "$STAGE/fonts" "$STAGE/tools" "$STAGE/sketches" "$STAGE/keepsakes" "$STAGE/shots" "$STAGE/film"
for f in "${SRC[@]}"; do cp "$CODE/$f" "$STAGE/$f"; done
touch "$STAGE/keepsakes/.keep" "$STAGE/shots/.keep" "$STAGE/film/.keep"
(cd "$BUILD" && rm -f "$WEB/kanon-code.zip" && zip -qr "$WEB/kanon-code.zip" kanon -x '*.DS_Store')

# kanon.app — a tiny launcher around the bundled chuck + ChuGL
APP="$BUILD/kanon.app"; rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/chugins"
cp /usr/local/bin/chuck "$APP/Contents/MacOS/chuck"
cp /usr/local/lib/chuck/ChuGL.chug "$APP/Contents/Resources/chugins/"
# GLFW chdirs into Resources and ImGui writes imgui.ini there, which would break the
# signature after the first launch; a sealed symlink sends it outside the bundle instead
ln -s /tmp/kanon-imgui.ini "$APP/Contents/Resources/imgui.ini"
cp -R "$STAGE" "$APP/Contents/Resources/code"
cat > "$APP/Contents/MacOS/kanon" <<'SH'
#!/bin/bash
# 花音 kanon launcher: run the bundled chuck on the bundled code.
DIR="$(cd "$(dirname "$0")" && pwd)"
RES="$DIR/../Resources"
# keepsakes, screenshots and recordings go somewhere you can find them
OUT="$HOME/Documents/kanon"
mkdir -p "$OUT/keepsakes" "$OUT/shots"
CODE="$OUT/.app-code"
rm -rf "$CODE"; cp -R "$RES/code" "$CODE"
rm -rf "$CODE/keepsakes" "$CODE/shots"; ln -s "$OUT/keepsakes" "$CODE/keepsakes"; ln -s "$OUT/shots" "$CODE/shots"
cd "$CODE"
exec "$DIR/chuck" --chugin-path:"$RES/chugins" main.ck
SH
chmod +x "$APP/Contents/MacOS/kanon"
cat > "$APP/Contents/Info.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>kanon</string>
  <key>CFBundleDisplayName</key><string>花音 kanon</string>
  <key>CFBundleIdentifier</key><string>edu.stanford.ccrma.256a.kanon</string>
  <key>CFBundleExecutable</key><string>kanon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSMicrophoneUsageDescription</key><string>chuck opens the audio device; kanon never records the microphone.</string>
</dict></plist>
PL
codesign --force --deep -s - "$APP" 2>/dev/null || echo "(codesign skipped)"
(cd "$BUILD" && rm -f "$WEB/kanon-macos.zip" && ditto -c -k --keepParent kanon.app "$WEB/kanon-macos.zip")

# the film (made by: chuck main.ck:auto:rec, chuck main.ck:film, then tools/film.swift)
if [ -f "$CODE/kanon.mp4" ]; then
  cp "$CODE/kanon.mp4" "$WEB/media/kanon.mp4"
  if [ ! -f "$WEB/media/kanon-web.mp4" ] || [ "$CODE/kanon.mp4" -nt "$WEB/media/kanon-web.mp4" ]; then
    [ -f "$CODE/kanon-take.m4a" ] || afconvert -f m4af -d aac -b 192000 "$CODE/kanon-take.wav" "$CODE/kanon-take.m4a"
    (cd "$CODE" && swift tools/film.swift film/frames.txt kanon-take.m4a "$WEB/media/kanon-web.mp4" 30 3 1280 2>/dev/null | tail -1)
  fi
fi
echo "packaged:"; ls -la "$WEB" "$WEB/media"; du -sh "$WEB"
