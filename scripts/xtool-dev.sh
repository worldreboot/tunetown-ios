#!/usr/bin/env bash
# Build (and by default install + run) TuneTown with xtool from WSL/Linux.
#
#   scripts/xtool-dev.sh            # build, install and launch on the USB iPhone
#   scripts/xtool-dev.sh build      # build only
#   scripts/xtool-dev.sh run -c debug   # unoptimized build (for debugging only)
#
# Builds default to the release configuration. The rhythm renderer rebuilds its
# meshes on the CPU every frame, which is ~20x slower unoptimized and drops
# frames badly on device.
#
# The repo is mirrored into the Linux filesystem first ($XTOOL_WORKDIR), because
# building over /mnt/c is slow and SwiftPM's .build symlinks misbehave on NTFS.
#
# Device connection on Windows/WSL: USB passthrough (usbipd) drops large
# uploads, so leave the iPhone attached to Windows (Apple Devices app running)
# and relay WSL's usbmuxd socket to Apple's service on port 27015:
#   sudo systemctl stop usbmuxd
#   sudo socat UNIX-LISTEN:/var/run/usbmuxd,fork,mode=777 TCP:127.0.0.1:27015
# (needs WSL mirrored networking so 127.0.0.1 reaches Windows; apt install socat)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="${XTOOL_WORKDIR:-$HOME/tunetown-xtool}"
XTOOL="${XTOOL:-$(command -v xtool || echo "$HOME/.local/bin/xtool")}"

if [ -f "$HOME/.local/share/swiftly/env.sh" ]; then
  # shellcheck disable=SC1091
  . "$HOME/.local/share/swiftly/env.sh"
fi

echo "==> Syncing $REPO -> $WORK"
mkdir -p "$WORK"
# Leading "/" anchors a pattern to the repo root. Unanchored names match at any
# depth, and a bare 'assets/' used to strip TuneTown/Resources/RhythmNative/assets
# (every rhythm texture and sound) from the build.
rsync -a --delete \
  --exclude '.git/' --exclude '.build/' --exclude '/xtool/Info.plist' \
  --exclude '/xtool/resources/' --exclude '/TuneTown.xcodeproj/' \
  --exclude '/attestation-server/' --exclude '/docs/' --exclude '/assets/' \
  --exclude '/tune64/' --exclude '/.agents/' \
  "$REPO/" "$WORK/"

echo "==> Generating xtool/Info.plist from TuneTown/Info.plist"
python3 - "$WORK/TuneTown/Info.plist" "$WORK/xtool/Info.plist" <<'PY'
import os, plistlib, re, sys
src, dst = sys.argv[1], sys.argv[2]
with open(src, "rb") as f:
    info = plistlib.load(f)
# xtool sets these itself; the Xcode $(VAR) placeholders would otherwise be
# copied literally. xtool also forces UIRequiredDeviceCapabilities/LSRequiresIPhoneOS.
for key in ["CFBundleExecutable", "CFBundleIdentifier", "CFBundleName",
            "CFBundlePackageType", "UIRequiredDeviceCapabilities", "LSRequiresIPhoneOS"]:
    info.pop(key, None)
info["CFBundleDevelopmentRegion"] = "en"
# Distinguish the dev build from the App Store/TestFlight app on the home screen.
info["CFBundleDisplayName"] = info.get("CFBundleDisplayName", "Tune64") + " Dev"
# Drop empty placeholder dicts (e.g. a trailing <dict/> in CFBundleURLTypes).
if "CFBundleURLTypes" in info:
    info["CFBundleURLTypes"] = [t for t in info["CFBundleURLTypes"] if t]
# SENTRY_DSN is an Xcode build setting. Here it comes from the environment; left
# empty, CrashReporting sees no DSN and keeps crash reporting off.
if "SentryDSN" in info:
    info["SentryDSN"] = os.environ.get("SENTRY_DSN", "")
def leftovers(v, path=""):
    if isinstance(v, str) and re.search(r"\$\(", v):
        yield path
    elif isinstance(v, dict):
        for k, x in v.items():
            yield from leftovers(x, f"{path}.{k}")
    elif isinstance(v, list):
        for i, x in enumerate(v):
            yield from leftovers(x, f"{path}[{i}]")
bad = list(leftovers(info))
if bad:
    sys.exit(f"Unexpanded $(VAR) placeholders left in Info.plist: {bad}")
with open(dst, "wb") as f:
    plistlib.dump(info, f)
PY

echo "==> Rasterizing asset-catalog SVGs"
command -v rsvg-convert >/dev/null || { echo "rsvg-convert missing: sudo apt-get install librsvg2-bin" >&2; exit 1; }
mkdir -p "$WORK/xtool/resources"
# Largest on-screen use is 48pt; render a 64pt base at @2x/@3x.
for pair in discord-icon.imageset/discord.svg:discord-icon \
            instagram-icon.imageset/instagram.svg:instagram-icon; do
  svg="$WORK/TuneTown/Assets.xcassets/${pair%%:*}"; name="${pair##*:}"
  rsvg-convert -w 128 -h 128 -a "$svg" -o "$WORK/xtool/resources/$name@2x.png"
  rsvg-convert -w 192 -h 192 -a "$svg" -o "$WORK/xtool/resources/$name@3x.png"
done

cd "$WORK"
echo "==> Resolving packages and patching Linux-incompatible resources"
command -v pdftoppm >/dev/null || { echo "pdftoppm missing: sudo apt-get install poppler-utils" >&2; exit 1; }
swift package resolve
python3 "$WORK/scripts/xtool_patch_deps.py" "$WORK/.build/checkouts"

if [ "${1:-run}" != "build" ] && command -v idevice_id >/dev/null && [ -z "$(timeout 15 idevice_id -l 2>/dev/null)" ]; then
  echo "No iPhone visible to usbmuxd. Start the Windows relay (see the top of this script)." >&2
  exit 1
fi

# No arguments: install over USB. The relay also exposes the phone over the
# network, and with both visible xtool stops at an interactive device prompt.
ARGS=("$@")
[ ${#ARGS[@]} -eq 0 ] && ARGS=(run --usb)
if [ "${ARGS[0]}" = run ] || [ "${ARGS[0]}" = build ]; then
  case " ${ARGS[*]} " in
    *" -c "*|*" --configuration "*|*" --configuration="*) ;;
    *) ARGS+=(--configuration release) ;;
  esac
fi

echo "==> xtool dev ${ARGS[*]}"
exec "$XTOOL" dev "${ARGS[@]}"
