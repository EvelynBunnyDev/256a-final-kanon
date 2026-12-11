#!/bin/bash
# package.sh: build the 花音 web folder from the code folder.
#   web/assets/screenshots   <- code/shots (the autopilot's screenshots)
#   web/code/                <- the .ck files, font, README (browsable)
#   web/kanon-code.zip       <- project files, no intermediates
#   web/kanon-macos.zip      <- kanon.app: chuck + ChuGL + the code
#   web/media/kanon.mp4      <- the film (full quality); kanon-web.mp4 (smaller)
# usage: tools/package.sh   (from the project root, after the film is made)
# author: Evelyn Song, Music 256A, fall 2026
#
# build/ holds staging copies and the app; it can be deleted at any time.
#
# stop on the first failed command, on an unset variable, or on a failure
# anywhere in a pipe, so a half-built web folder never looks finished
set -euo pipefail
# the project root, found from where this script lives (so it works from any cwd)
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CODE="$ROOT/code"; WEB="$ROOT/web"; BUILD="$ROOT/build"
mkdir -p "$WEB/assets/screenshots" "$WEB/assets/sketches" "$WEB/media" "$BUILD"

# the files that make up the project, relative to code/. one list feeds both
# the browsable copy and the zip, so they can't drift apart.
SRC=(main.ck acoustics.ck sound.ck flower.ck garden.ck levels.ck util.ck README.md fonts/ShipporiMincho-Regular.ttf fonts/OFL.txt tools/film.swift sketches/sketches.ck)

# screenshots (png -> smaller jpg-quality png via sips resize to 1600 wide)
for f in "$CODE"/shots/*.png; do
  sips -Z 1600 "$f" --out "$WEB/assets/screenshots/$(basename "$f")" >/dev/null
done

# browsable code
rm -rf "$WEB/code"; mkdir -p "$WEB/code/fonts" "$WEB/code/tools" "$WEB/code/sketches"
for f in "${SRC[@]}"; do cp "$CODE/$f" "$WEB/code/$f"; done

# kanon-code.zip
# stage a clean copy under build/kanon, with empty keepsakes/, shots/ and film/
# folders (a .keep file each, since zip skips empty folders) so the program
# has somewhere to write. zipping from build/ puts kanon/ at the top level.
STAGE="$BUILD/kanon"; rm -rf "$STAGE"; mkdir -p "$STAGE/fonts" "$STAGE/tools" "$STAGE/sketches" "$STAGE/keepsakes" "$STAGE/shots" "$STAGE/film"
for f in "${SRC[@]}"; do cp "$CODE/$f" "$STAGE/$f"; done
touch "$STAGE/keepsakes/.keep" "$STAGE/shots/.keep" "$STAGE/film/.keep"
(cd "$BUILD" && rm -f "$WEB/kanon-code.zip" && zip -qr "$WEB/kanon-code.zip" kanon -x '*.DS_Store')

# kanon.app: a tiny launcher around the bundled chuck + ChuGL
# bundle layout:
#   Contents/Info.plist                    tells macOS the name, id and executable
#   Contents/MacOS/kanon                   the launcher script (CFBundleExecutable)
#   Contents/MacOS/chuck                   a copy of the installed chuck binary
#   Contents/Resources/chugins/ChuGL.chug  the graphics chugin
#   Contents/Resources/code/               the staged project from above
#   Contents/Resources/imgui.ini           symlink out of the bundle (see below)
APP="$BUILD/kanon.app"; rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/chugins"
cp /usr/local/bin/chuck "$APP/Contents/MacOS/chuck"
cp /usr/local/lib/chuck/ChuGL.chug "$APP/Contents/Resources/chugins/"
# GLFW chdirs into Resources and ImGui writes imgui.ini there, which would break the
# signature after the first launch; a sealed symlink sends it outside the bundle instead
# (a symlink is part of the sealed bundle as a link, so writes through it
# don't change anything codesign checked. /tmp is fine: it is only window state.)
ln -s /tmp/kanon-imgui.ini "$APP/Contents/Resources/imgui.ini"
cp -R "$STAGE" "$APP/Contents/Resources/code"
# the launcher. the bundle must stay read-only (writing inside it breaks the
# signature), but main.ck saves keepsakes and screenshots next to itself. so
# the launcher copies the code to ~/Documents/kanon/.app-code on every start,
# points its keepsakes/ and shots/ at visible folders in ~/Documents/kanon,
# and runs the bundled chuck there with the bundled chugin folder.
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
# Info.plist: the bundle metadata. the microphone line is there because chuck
# opens the audio device (input too), and macOS asks for a reason.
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
# ad-hoc signature ("-s -": no developer id). apple silicon refuses to run
# unsigned code, and --deep also signs chuck and ChuGL.chug inside. it is not
# notarized, so a downloaded copy still has to be opened with right-click > open.
codesign --force --deep -s - "$APP" 2>/dev/null || echo "(codesign skipped)"
# ditto, not zip: it keeps the symlink and the extended attributes, which is
# where codesign keeps the signature of a script like the launcher.
# --keepParent puts kanon.app itself at the top of the archive.
(cd "$BUILD" && rm -f "$WEB/kanon-macos.zip" && ditto -c -k --keepParent kanon.app "$WEB/kanon-macos.zip")

# the film (made by: chuck main.ck:auto:rec, chuck main.ck:film, then tools/film.swift)
if [ -f "$CODE/kanon.mp4" ]; then
  cp "$CODE/kanon.mp4" "$WEB/media/kanon.mp4"
  # the smaller web copy is rebuilt only when it is missing or older than the film
  if [ ! -f "$WEB/media/kanon-web.mp4" ] || [ "$CODE/kanon.mp4" -nt "$WEB/media/kanon-web.mp4" ]; then
    # convert the wav to AAC (192 kbps) once. mp4 can't hold PCM, so with an
    # m4a film.swift can pass the audio straight through without re-encoding.
    # then 30 fps, 3 Mbps, 1280 px wide; only film.swift's last line is shown.
    [ -f "$CODE/kanon-take.m4a" ] || afconvert -f m4af -d aac -b 192000 "$CODE/kanon-take.wav" "$CODE/kanon-take.m4a"
    (cd "$CODE" && swift tools/film.swift film/frames.txt kanon-take.m4a "$WEB/media/kanon-web.mp4" 30 3 1280 2>/dev/null | tail -1)
  fi
fi
# show what was made and how big the web folder is
echo "packaged:"; ls -la "$WEB" "$WEB/media"; du -sh "$WEB"
