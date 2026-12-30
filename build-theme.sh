#!/bin/bash
# build-theme.sh: builds the sound theme folder inside the project (does not touch the system)
set -u
P="$(cd "$(dirname "$0")" && pwd)"
cd "$P" || exit 1
TMP=.tmp-build
TONES=tones-out
STEREO=theme/jarvis/stereo
rm -rf "$TMP" "$TONES" theme/jarvis
mkdir -p "$TMP" "$TONES" "$STEREO"

# make_tone NAME "len:freq len:freq ..."   (freq may be a sweep like 1400-300)
make_tone() {
  local name="$1" notes="$2" i=0 tok len freq f
  local files=()
  for tok in $notes; do
    len=${tok%%:*}
    freq=${tok#*:}
    f="$TMP/$name-$i.wav"
    sox -n -r 44100 -c 2 "$f" synth "$len" sine "$freq" fade q 0.004 "$len" 0.02 gain -14
    files+=("$f")
    i=$((i + 1))
  done
  sox "${files[@]}" "$TONES/$name.wav"
}

make_tone audio-volume-change   "0.04:1400"
make_tone bell                  "0.12:880 0.25:1320"
make_tone bell-window-system    "0.08:1000"
make_tone button-pressed        "0.03:1800"
make_tone button-pressed-modifier "0.03:1400"
make_tone camera-shutter        "0.03:2400 0.06:900"
make_tone dialog-information    "0.10:988 0.18:1319"
make_tone dialog-question       "0.10:659 0.20:988"
make_tone window-question       "0.08:740 0.12:932"
make_tone window-attention      "0.07:1175 0.07:1175"
make_tone message               "0.08:1047 0.14:1568"
make_tone message-contact-in    "0.08:880 0.12:1175"
make_tone message-contact-out   "0.08:1175 0.12:880"
make_tone message-sent-instant  "0.05:1568 0.07:2093"

for f in voice-out/*.wav; do
  n=$(basename "$f" .wav)
  sox "$f" -r 44100 -c 2 "$TMP/$n.wav" gain -n -3
  oggenc -Q -q 5 -o "$STEREO/$n.oga" "$TMP/$n.wav"
done

for f in "$TONES"/*.wav; do
  n=$(basename "$f" .wav)
  sox "$f" -b 16 "$TMP/$n.wav" && oggenc -Q -q 5 -o "$STEREO/$n.oga" "$TMP/$n.wav"
done

cat > theme/jarvis/index.theme <<'THEME'
[Sound Theme]
Name=JARVIS
Comment=Spoken and electronic sounds for GNOME
Inherits=freedesktop
Directories=stereo

[stereo]
OutputProfile=stereo
THEME

rm -rf "$TMP"
echo "sounds in theme: $(ls "$STEREO" | wc -l) (expected 67)"
