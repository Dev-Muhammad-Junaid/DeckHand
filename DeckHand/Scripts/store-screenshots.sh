#!/usr/bin/env bash
#
# App Store screenshots for Pixel Hand, end to end (`AppStore/Screenshots.md`).
#
#   DeckHand/Scripts/store-screenshots.sh                 # iPhone, then iPad
#   DeckHand/Scripts/store-screenshots.sh --only iphone   # one device
#   DeckHand/Scripts/store-screenshots.sh --skip-build    # reuse the last build
#
# One simulator at a time (the Mac is short on disk): for each device it
# shuts the simulator down, erases it, boots it, sets light mode, the 9:41
# status bar and the keyboard preferences (no QuickPath intro over the Type
# panel), runs `StoreScreenshotTests` in the store demo (`PH_DEMO_STORE=1`,
# Debug), shuts it down again, then post-processes the PNGs: upright
# (landscape iPad shots 2752 × 2064), no `eXIf` or XMP chunks, sizes checked.
#
# Output (override the root with PH_STORE_OUT):
#   ~/Developer/DeckHand-review-notes/store-screenshots/
#     iphone-17-pro-max/, ipad-pro-13-inch--m5-/   raw test output
#     results/<device>.xcresult                     the test results
#     upload/iphone-6.9/01-trackpad.png …           what to upload, in order
#     upload/ipad-13/01-trackpad.png …
#     upload/subscription-review/paywall-terms.png  both subscriptions'
#                                                   review screenshot
#
# Other settings (environment): PH_STORE_IPHONE, PH_STORE_IPAD (simulator
# names), PH_STORE_DERIVED (derived data; default its own folder, so a
# build loop in ~/Developer/DeckHand-build/.derived isn't disturbed).
#
# Needs Xcode, xcodegen (unless DeckHand.xcodeproj is current) and python3
# (Xcode's command line tools have it). macOS only.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
app="$(cd "$here/.." && pwd)"

out="${PH_STORE_OUT:-$HOME/Developer/DeckHand-review-notes/store-screenshots}"
iphone_sim="${PH_STORE_IPHONE:-iPhone 17 Pro Max}"
ipad_sim="${PH_STORE_IPAD:-iPad Pro 13-inch (M5)}"
derived="${PH_STORE_DERIVED:-$HOME/Developer/DeckHand-build/.derived-store}"
only="all"
build=1

while [ $# -gt 0 ]; do
  case "$1" in
    --only) only="${2:?--only needs iphone or ipad}"; shift 2 ;;
    --skip-build) build=0; shift ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done
case "$only" in all|iphone|ipad) ;; *) echo "--only takes iphone or ipad" >&2; exit 2 ;; esac

log() { printf '\n==> %s\n' "$*"; }

# The simulator's folder name, as the test writes it (SIMULATOR_DEVICE_NAME,
# lower-cased, anything but letters and digits made "-").
folder_name() {
  python3 -c 'import sys; print("".join(c if c.isalnum() else "-" for c in sys.argv[1].lower()))' "$1"
}

# The UDID of the available simulator called "$1" (the first if several).
udid_for() {
  xcrun simctl list devices available -j | python3 -c '
import json, sys
name = sys.argv[1]
for runtime, devices in json.load(sys.stdin)["devices"].items():
    for device in devices:
        if device["name"] == name:
            print(device["udid"]); sys.exit(0)
sys.exit(1)' "$1"
}

# Rotates (sips) and cleans (python) one PNG into the upload folder, and
# checks its size. Prints a line per file; returns 1 on a wrong size.
#   process_png SRC DEST EXPECTED_W EXPECTED_H
process_png() {
  local src="$1" dest="$2" want_w="$3" want_h="$4" dir tmp rotation status=0
  dir="$(mktemp -d)"
  tmp="$dir/shot.png"
  cp "$src" "$tmp"
  rotation="$(png_tool rotation "$tmp" "$want_w" "$want_h")"
  if [ "$rotation" != "0" ]; then
    sips -r "$rotation" "$tmp" --out "$tmp" >/dev/null
  fi
  png_tool clean "$tmp" "$dest"
  rm -rf "$dir"
  png_tool check "$dest" "$want_w" "$want_h" || status=$?
  return "$status"
}

# The PNG helper: `rotation FILE W H` prints the clockwise degrees that make
# FILE upright at W × H (from its EXIF orientation, or 270 for a landscape
# shot stored portrait with no tag); `clean SRC DEST` copies SRC without its
# eXIf chunk and XMP text chunks; `check FILE W H` fails unless FILE is
# W × H with no orientation left.
png_tool() {
  python3 - "$@" <<'PY'
import struct, sys

def chunks(data):
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise SystemExit("not a PNG")
    pos = 8
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        yield kind, data[pos:pos + 12 + length]
        pos += 12 + length

def size(data):
    return struct.unpack(">II", data[16:24])

def exif_orientation(data):
    for kind, raw in chunks(data):
        if kind != b"eXIf":
            continue
        tiff = raw[8:-4]
        endian = "<" if tiff[:2] == b"II" else ">"
        ifd = struct.unpack(endian + "I", tiff[4:8])[0]
        count = struct.unpack(endian + "H", tiff[ifd:ifd + 2])[0]
        for i in range(count):
            entry = tiff[ifd + 2 + 12 * i: ifd + 14 + 12 * i]
            tag, typ, _ = struct.unpack(endian + "HHI", entry[:8])
            if tag == 0x0112:
                return struct.unpack(endian + "H", entry[8:10])[0]
    return 1

def is_xmp(kind, raw):
    if kind not in (b"iTXt", b"tEXt", b"zTXt"):
        return False
    return raw[8:-4].split(b"\0", 1)[0] == b"XML:com.adobe.xmp"

command, path = sys.argv[1], sys.argv[2]
data = open(path, "rb").read()
if command == "rotation":
    want_w, want_h = int(sys.argv[3]), int(sys.argv[4])
    width, height = size(data)
    turn = {3: 180, 6: 90, 8: 270}.get(exif_orientation(data), 0)
    if turn == 0 and (width, height) == (want_h, want_w) and want_w > want_h:
        turn = 270  # landscape stored portrait, tag lost: XCUIScreen's usual case
    print(turn)
elif command == "clean":
    kept = b"".join(raw for kind, raw in chunks(data) if kind != b"eXIf" and not is_xmp(kind, raw))
    open(sys.argv[3], "wb").write(data[:8] + kept)
elif command == "check":
    want = (int(sys.argv[3]), int(sys.argv[4]))
    got = size(data)
    tagged = any(kind == b"eXIf" or is_xmp(kind, raw) for kind, raw in chunks(data))
    name = path.rsplit("/", 1)[-1]
    if got != want or tagged:
        print(f"  ✗ {name}: {got[0]} × {got[1]}{' with orientation metadata' if tagged else ''}, expected {want[0]} × {want[1]}")
        sys.exit(1)
    print(f"  ✓ {name}: {got[0]} × {got[1]}")
PY
}

# Shut down, erase, boot and prepare simulator "$1" (a UDID).
prepare_simulator() {
  local udid="$1"
  xcrun simctl shutdown "$udid" 2>/dev/null || true
  xcrun simctl erase "$udid"
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl ui "$udid" appearance light
  xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi \
    --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 \
    --batteryState charged --batteryLevel 100
  # The QuickPath ("slide to type") introduction would cover the Type
  # panel the first time the keyboard shows.
  for domain in com.apple.Preferences com.apple.keyboard.preferences; do
    xcrun simctl spawn "$udid" defaults write "$domain" DidShowContinuousPathIntroduction -bool true
  done
}

# Runs the shots on simulator "$1" (name). Returns the test's status.
capture() {
  local name="$1" udid result skip=()
  udid="$(udid_for "$name")" || { echo "No available simulator named “$name” (xcrun simctl list devices)" >&2; return 1; }
  log "$name ($udid): erase, boot, preferences"
  prepare_simulator "$udid"
  # The paywall review shot is an iPhone shot.
  if [ "$name" = "$ipad_sim" ]; then
    skip=(-skip-testing:PixelHandUITests/StoreScreenshotTests/testStorePaywall)
  fi
  result="$out/results/$(folder_name "$name").xcresult"
  rm -rf "$result" "$out/$(folder_name "$name")"
  mkdir -p "$out/results"
  log "$name: StoreScreenshotTests"
  local status=0
  TEST_RUNNER_PH_STORE_OUT="$out" xcodebuild test-without-building \
    -project "$app/DeckHand.xcodeproj" -scheme DeckHandiOS -configuration Debug \
    -derivedDataPath "$derived" \
    -destination "platform=iOS Simulator,id=$udid" \
    -resultBundlePath "$result" \
    -only-testing:PixelHandUITests/StoreScreenshotTests ${skip[@]+"${skip[@]}"} \
    || status=$?
  xcrun simctl shutdown "$udid" 2>/dev/null || true
  return "$status"
}

# Copies device "$1"'s shots into upload folder "$2", upright and clean.
# Portrait W × H is "$3 $4". Returns 1 if a file has the wrong size.
upload_set() {
  local raw="$out/$(folder_name "$1")" dest="$out/upload/$2" w="$3" h="$4" bad=0 file base
  mkdir -p "$dest"
  rm -f "$dest"/*.png
  log "$1 → upload/$2"
  shopt -s nullglob
  for file in "$raw"/[0-9][0-9]-*.png; do
    base="$(basename "$file" .png)"
    case "$base" in
      *-landscape) process_png "$file" "$dest/${base%-landscape}.png" "$h" "$w" || bad=1 ;;
      *-portrait) process_png "$file" "$dest/${base%-portrait}.png" "$w" "$h" || bad=1 ;;
    esac
  done
  for file in "$raw"/missing-*.png; do
    echo "  ! $(basename "$file"): a step couldn't be reached; see the .xcresult" >&2
    bad=1
  done
  if [ -f "$raw/paywall-terms-portrait.png" ]; then
    mkdir -p "$out/upload/subscription-review"
    rm -f "$out/upload/subscription-review"/*.png
    process_png "$raw/paywall-terms-portrait.png" "$out/upload/subscription-review/paywall-terms.png" "$w" "$h" || bad=1
  fi
  shopt -u nullglob
  return "$bad"
}

cd "$app"
if [ "$build" = 1 ]; then
  if command -v xcodegen >/dev/null; then
    log "xcodegen"
    xcodegen generate --quiet
  fi
  log "Build for testing (Debug, simulator)"
  xcodebuild build-for-testing \
    -project "$app/DeckHand.xcodeproj" -scheme DeckHandiOS -configuration Debug \
    -derivedDataPath "$derived" \
    -destination "generic/platform=iOS Simulator" -quiet
fi

failed=0
if [ "$only" != "ipad" ]; then
  capture "$iphone_sim" || failed=1
  upload_set "$iphone_sim" iphone-6.9 1320 2868 || failed=1
fi
if [ "$only" != "iphone" ]; then
  capture "$ipad_sim" || failed=1
  upload_set "$ipad_sim" ipad-13 2064 2752 || failed=1
fi

log "Upload files: $out/upload"
if [ "$failed" != 0 ]; then
  echo "Some shots failed or have the wrong size (above). Look at the .xcresult in $out/results before uploading." >&2
  exit 1
fi
echo "All shots captured and checked. Look at every one before uploading."
