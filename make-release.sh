#!/bin/bash
# make-release.sh: builds the public zip from an allow-list only. Nothing else can get in.
set -eu
P="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NAME=jarvis-sound-theme-1.0
command -v zip >/dev/null || { echo "missing tool: zip (sudo dnf install zip)"; exit 1; }
for f in install.sh EVENTS.md README.md LICENSE theme/jarvis/index.theme; do
  [ -f "$P/$f" ] && [ ! -L "$P/$f" ] || { echo "missing or not a regular file: $f"; exit 1; }
done
n=$(find "$P/theme/jarvis/stereo" -type f -name '*.oga' | wc -l)
[ "$n" -eq 67 ] || { echo "expected 67 sounds, found $n"; exit 1; }
STAGE="$(mktemp -d)"
trap 'rm -rf -- "${STAGE:?}"' EXIT
D="$STAGE/$NAME"
mkdir -p "$D/theme/jarvis/stereo"
cp "$P/install.sh" "$P/EVENTS.md" "$P/README.md" "$P/LICENSE" "$D/"
cp "$P/theme/jarvis/index.theme" "$D/theme/jarvis/"
cp "$P"/theme/jarvis/stereo/*.oga "$D/theme/jarvis/stereo/"
chmod 755 "$D/install.sh"
mkdir -p "$P/release"
rm -f "$P/release/$NAME.zip"
(cd "$STAGE" && zip -qr "$P/release/$NAME.zip" "$NAME")
echo "built: $P/release/$NAME.zip"
unzip -Z1 "$P/release/$NAME.zip" | grep -v '\.oga$'
echo "sounds in zip: $(unzip -Z1 "$P/release/$NAME.zip" | grep -c '\.oga$')"
