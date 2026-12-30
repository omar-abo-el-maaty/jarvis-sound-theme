#!/bin/bash
# JARVIS sound theme: one-file installer.
#   ./install.sh                    install the theme and helpers, and turn them on
#   ./install.sh --system-sounds    also replace 3 GNOME Shell sounds (needs sudo, reversible)
#   ./install.sh uninstall          remove everything and restore your previous sound theme
#   ./install.sh status             show what is installed
set -eu

ACTION=install
SYSTEM=no
for a in "$@"; do
  case "$a" in
    install|uninstall|status) ACTION="$a" ;;
    --system-sounds) SYSTEM=yes ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) echo "unknown option: $a"; exit 1 ;;
  esac
done

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_SRC="$HERE/theme/jarvis"
BIN="$HOME/.local/bin"
UNITS="$HOME/.config/systemd/user"
THEME_DST="$HOME/.local/share/sounds/jarvis"
CONF="$HOME/.config/jarvis-sounds"
SYS_TOOL=/usr/local/sbin/jarvis-shell-sounds
SYS_UNITS=/etc/systemd/system
USER_UNITS="jarvis-end-hold jarvis-end-watch jarvis-net-watch jarvis-trash-watch"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing required tool: $1"; exit 1; }; }

write_tools() {
  mkdir -p "$BIN"

  cat > "$BIN/jarvis-sounds" <<'JS_EOF'
#!/bin/bash
# Turn the JARVIS sound theme on or off without touching your other themes.
set -u
SCHEMA=org.gnome.desktop.sound
CONF="$HOME/.config/jarvis-sounds"
PREV="$CONF/previous-theme"
FLAG="$CONF/enabled"
THEME_DST="$HOME/.local/share/sounds/jarvis"
mkdir -p "$CONF"
case "${1:-status}" in
  on)
    [ -d "$THEME_DST/stereo" ] || { echo "theme not installed: run install.sh"; exit 1; }
    cur="$(gsettings get $SCHEMA theme-name | tr -d "'")"
    [ "$cur" = "jarvis" ] || [ "$cur" = "__custom" ] || echo "$cur" > "$PREV"
    [ -f "$FLAG" ] || gsettings get $SCHEMA event-sounds > "$CONF/previous-event-sounds"
    gsettings set $SCHEMA theme-name jarvis
    gsettings set $SCHEMA event-sounds true
    touch "$FLAG"
    echo "JARVIS sounds: ON (your previous theme was: $(cat "$PREV" 2>/dev/null || echo freedesktop))"
    ;;
  off)
    prev="$(cat "$PREV" 2>/dev/null || echo freedesktop)"
    gsettings set $SCHEMA theme-name "$prev"
    [ -f "$CONF/previous-event-sounds" ] && gsettings set $SCHEMA event-sounds "$(cat "$CONF/previous-event-sounds")"
    rm -f "${FLAG:?}"
    echo "JARVIS sounds: OFF (theme restored to: $prev)"
    ;;
  status)
    echo "theme: $(gsettings get $SCHEMA theme-name)  helpers flag: $([ -f "$FLAG" ] && echo on || echo off)  previous theme: $(cat "$PREV" 2>/dev/null || echo none)"
    ;;
  play)
    [ -f "$FLAG" ] || exit 0
    f="$THEME_DST/stereo/${2:?event name}.oga"
    if [ -f "$f" ]; then
      tries=15
      case "$2" in desktop-logout|system-*) tries=1 ;; esac
      for i in $(seq "$tries"); do
        pw-play "$f" && exit 0
        sleep 1
      done
      exit 1
    fi
    ;;
  *)
    echo "usage: jarvis-sounds on|off|status|play EVENT"
    exit 1
    ;;
esac
JS_EOF

  cat > "$BIN/jarvis-net-watch" <<'NW_EOF'
#!/bin/bash
# Plays a sound when the internet connection comes up or goes down.
SND="$HOME/.local/bin/jarvis-sounds"
last=""
LC_ALL=C nmcli monitor | while read -r line; do
  case "$line" in
    "Connectivity is now 'full'")
      [ "$last" = full ] || { "$SND" play network-connectivity-established & }
      last=full ;;
    "Connectivity is now 'none'")
      [ "$last" = none ] || { "$SND" play network-connectivity-lost & }
      last=none ;;
    "Connectivity is now "*) last=other ;;
  esac
done
NW_EOF

  cat > "$BIN/jarvis-trash-watch" <<'TW_EOF'
#!/bin/bash
# Plays a sound when the trash becomes empty.
SND="$HOME/.local/bin/jarvis-sounds"
cnt() { gio info -a trash::item-count trash:/// 2>/dev/null | awk '/trash::item-count/ {print $2}'; }
prev=$(cnt); prev=${prev:-0}
gio monitor trash:/// | while read -r _; do
  now=$(cnt); now=${now:-0}
  if [ "$now" = 0 ] && [ "$prev" -gt 0 ]; then
    "$SND" play trash-empty &
  fi
  prev=$now
done
TW_EOF

  cat > "$BIN/jarvis-end-watch" <<'EW_EOF'
#!/bin/bash
# Plays a goodbye as soon as GNOME confirms logout, restart or power off.
# The delay lock makes shutdown wait until the sound has finished.
SND="$HOME/.local/bin/jarvis-sounds"
DIR="$HOME/.local/share/sounds/jarvis/stereo"
say() {
  ev="$1"
  [ -f "$DIR/$ev.oga" ] || ev=desktop-logout
  # the lock is held exactly as long as the sound plays; the units wait on it
  flock "${XDG_RUNTIME_DIR:?}/jarvis-goodbye.lock" \
  systemd-inhibit --what=shutdown --mode=delay --who=jarvis --why=goodbye "$SND" play "$ev"
}
gdbus monitor --session --dest org.gnome.Shell --object-path /org/gnome/SessionManager/EndSessionDialog |
while read -r line; do
  case "$line" in
    *.ConfirmedLogout*) say desktop-logout ;;
    *.ConfirmedShutdown*) say system-shutdown ;;
    *.ConfirmedReboot*) say system-reboot ;;
  esac
done
EW_EOF

  chmod +x "$BIN/jarvis-sounds" "$BIN/jarvis-net-watch" "$BIN/jarvis-trash-watch" "$BIN/jarvis-end-watch"
}

write_units() {
  mkdir -p "$UNITS"

  cat > "$UNITS/jarvis-end-watch.service" <<'EU_EOF'
[Unit]
Description=JARVIS logout, restart and power off sound
After=pipewire.service pipewire-pulse.service wireplumber.service
PartOf=pipewire.service pipewire-pulse.service wireplumber.service

[Service]
ExecStart=%h/.local/bin/jarvis-end-watch
ExecStop=-/usr/bin/flock -w 6 %t/jarvis-goodbye.lock /usr/bin/true
Restart=always
RestartSec=5

[Install]
WantedBy=default.target pipewire.service
EU_EOF

  # Keeps the graphical session open only until the goodbye has finished playing.
  cat > "$UNITS/jarvis-end-hold.service" <<'EH_EOF'
[Unit]
Description=JARVIS hold session for goodbye
After=graphical-session.target pipewire.service wireplumber.service
PartOf=graphical-session.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/true
ExecStop=-/usr/bin/flock -w 6 %t/jarvis-goodbye.lock /usr/bin/true

[Install]
WantedBy=graphical-session.target
EH_EOF

  cat > "$UNITS/jarvis-net-watch.service" <<'NU_EOF'
[Unit]
Description=JARVIS network sounds

[Service]
ExecStart=%h/.local/bin/jarvis-net-watch
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
NU_EOF

  cat > "$UNITS/jarvis-trash-watch.service" <<'TU_EOF'
[Unit]
Description=JARVIS trash emptied sound

[Service]
ExecStart=%h/.local/bin/jarvis-trash-watch
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
TU_EOF
}

install_theme() {
  [ -d "$THEME_SRC/stereo" ] || { echo "theme folder not found next to install.sh: $THEME_SRC"; exit 1; }
  n=$(find "$THEME_SRC/stereo" -name '*.oga' | wc -l)
  [ "$n" -gt 0 ] || { echo "no .oga files in $THEME_SRC/stereo"; exit 1; }
  rm -rf -- "${THEME_DST:?}"
  mkdir -p "$(dirname "$THEME_DST")"
  cp -r "$THEME_SRC" "$THEME_DST"
  echo "theme installed: $n sounds in $THEME_DST"
}

install_system() {
  echo "System part: replacing 3 GNOME Shell sounds (screenshot, device added/removed). Originals are backed up."
  sudo -v
  sudo tee "$SYS_TOOL" > /dev/null <<'ROOT_EOF'
#!/bin/bash
set -eu
DST="/usr/share/gnome-shell/sounds"
VAR="/var/lib/jarvis-shell-sounds"
SNAP="$VAR/snapshot"
BAK="$VAR/originals"
FLAG="$VAR/enabled"
FILES="screen-capture device-added device-removed"
HASHES="$VAR/jarvis-hashes"
[ "$(id -u)" -eq 0 ] || { echo "run with sudo"; exit 1; }

# Record every JARVIS file we ever installed, so one is never backed up as an "original".
remember() {
  for n in $FILES; do
    [ -f "$SNAP/$n.oga" ] && sha256sum "$SNAP/$n.oga" | cut -d' ' -f1 >> "$HASHES"
  done
  return 0
}

apply() {
  for n in $FILES; do
    [ -f "$SNAP/$n.oga" ] && [ -f "$DST/$n.oga" ] || { echo "missing $n.oga"; return 1; }
  done
  mkdir -p "$BAK"
  for n in $FILES; do
    if ! cmp -s "$SNAP/$n.oga" "$DST/$n.oga"; then
      h="$(sha256sum "$DST/$n.oga" | cut -d' ' -f1)"
      grep -qxF "$h" "$HASHES" 2>/dev/null || cp -p "$DST/$n.oga" "$BAK/$n.oga"
      install -m 644 "$SNAP/$n.oga" "$DST/$n.oga"
      command -v restorecon >/dev/null && restorecon "$DST/$n.oga" || true
      echo "applied: $n.oga"
    fi
  done
}

case "${1:-status}" in
  on)
    SRC="${2:?usage: jarvis-shell-sounds on <folder with the .oga files>}"
    for n in $FILES; do
      f="$SRC/$n.oga"
      [ -f "$f" ] && [ ! -L "$f" ] && [ "$(readlink -f "$f")" = "$f" ] || { echo "bad or missing source: $f"; exit 1; }
    done
    install -d -m 755 -o root -g root "$VAR" "$SNAP"
    remember
    for n in $FILES; do install -m 644 -o root -g root "$SRC/$n.oga" "$SNAP/$n.oga"; done
    remember
    touch "$FLAG"
    apply
    echo "shell sounds: JARVIS (auto re-apply after updates: on)"
    ;;
  apply)
    [ -f "$FLAG" ] || exit 0
    apply
    ;;
  off)
    for n in $FILES; do
      [ -f "$BAK/$n.oga" ] || { echo "no backup for $n.oga; use: sudo dnf reinstall gnome-shell"; exit 1; }
    done
    rm -f "${FLAG:?}"
    for n in $FILES; do
      install -m 644 "$BAK/$n.oga" "$DST/$n.oga"
      command -v restorecon >/dev/null && restorecon "$DST/$n.oga" || true
    done
    echo "shell sounds: original (auto re-apply: off)"
    ;;
  status)
    echo "auto re-apply: $([ -f "$FLAG" ] && echo on || echo off)"
    for n in $FILES; do
      if cmp -s "$SNAP/$n.oga" "$DST/$n.oga" 2>/dev/null; then s=jarvis; else s=original; fi
      echo "$n: $s  (backup: $([ -f "$BAK/$n.oga" ] && echo yes || echo no))"
    done
    ;;
  *) echo "usage: jarvis-shell-sounds on <folder>|off|status"; exit 1;;
esac
ROOT_EOF
  sudo chmod 755 "$SYS_TOOL"

  sudo tee "$SYS_UNITS/jarvis-shell-sounds.service" > /dev/null <<'SU_EOF'
[Unit]
Description=Apply JARVIS shell sounds
StartLimitIntervalSec=0

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/jarvis-shell-sounds apply

[Install]
WantedBy=multi-user.target
SU_EOF

  sudo tee "$SYS_UNITS/jarvis-shell-sounds.path" > /dev/null <<'SP_EOF'
[Unit]
Description=Re-apply JARVIS shell sounds after gnome-shell updates

[Path]
PathChanged=/usr/share/gnome-shell/sounds
Unit=jarvis-shell-sounds.service

[Install]
WantedBy=multi-user.target
SP_EOF

  sudo "$SYS_TOOL" on "$(readlink -f "$THEME_DST/stereo")"
  sudo systemctl daemon-reload
  sudo systemctl enable --now jarvis-shell-sounds.path jarvis-shell-sounds.service
}

uninstall_system() {
  [ -x "$SYS_TOOL" ] || return 0
  echo "Restoring the original GNOME Shell sounds..."
  if ! sudo "$SYS_TOOL" off; then
    echo "Could not restore from the backup, so the system part was left in place."
    echo "To restore by hand: sudo dnf reinstall gnome-shell"
    return 0
  fi
  sudo systemctl disable --now jarvis-shell-sounds.path jarvis-shell-sounds.service 2>/dev/null || true
  sudo rm -f "${SYS_UNITS:?}/jarvis-shell-sounds.service" "${SYS_UNITS:?}/jarvis-shell-sounds.path" "${SYS_TOOL:?}"
  sudo rm -rf /var/lib/jarvis-shell-sounds
  sudo systemctl daemon-reload
}

do_install() {
  need pw-play; need gsettings; need systemctl; need gdbus; need systemd-inhibit; need flock
  install_theme
  write_tools
  write_units
  systemctl --user daemon-reload
  # versions before this one played the logout sound from this service
  if [ -f "$UNITS/jarvis-session-sounds.service" ]; then
    systemctl --user disable --now jarvis-session-sounds.service 2>/dev/null || true
    rm -f "${UNITS:?}/jarvis-session-sounds.service"
    systemctl --user daemon-reload
  fi
  rm -rf -- "${UNITS:?}/jarvis-end-watch.service.d"
  systemctl --user daemon-reload
  systemctl --user enable --now jarvis-end-hold.service
  systemctl --user enable jarvis-end-watch.service && systemctl --user restart jarvis-end-watch.service
  if command -v nmcli >/dev/null 2>&1; then
    systemctl --user enable jarvis-net-watch.service && systemctl --user restart jarvis-net-watch.service
  else
    echo "nmcli not found: skipping network sounds"
  fi
  if command -v gio >/dev/null 2>&1; then
    systemctl --user enable jarvis-trash-watch.service && systemctl --user restart jarvis-trash-watch.service
  else
    echo "gio not found: skipping trash sound"
  fi
  [ "$SYSTEM" = yes ] && install_system
  "$BIN/jarvis-sounds" on
  case ":$PATH:" in *":$BIN:"*) ;; *) echo "note: add $BIN to your PATH to use the jarvis-sounds command" ;; esac
  echo
  echo "Done. Turn it off any time with: jarvis-sounds off   (and back on with: jarvis-sounds on)"
  echo "Remove everything with: ./install.sh uninstall"
}

do_uninstall() {
  if [ -x "$BIN/jarvis-sounds" ]; then "$BIN/jarvis-sounds" off || true; fi
  for u in $USER_UNITS; do
    systemctl --user disable --now "$u.service" 2>/dev/null || true
    rm -f "${UNITS:?}/${u:?}.service"
  done
  systemctl --user daemon-reload || true
  rm -f "${BIN:?}/jarvis-end-watch" "${BIN:?}/jarvis-sounds" "${BIN:?}/jarvis-net-watch" "${BIN:?}/jarvis-trash-watch"
  rm -rf -- "${THEME_DST:?}" "${CONF:?}"
  uninstall_system
  echo "Uninstalled."
}

do_status() {
  echo "theme folder: $([ -d "$THEME_DST/stereo" ] && echo "installed ($(find "$THEME_DST/stereo" -name '*.oga' | wc -l) sounds)" || echo "not installed")"
  [ -x "$BIN/jarvis-sounds" ] && "$BIN/jarvis-sounds" status || true
  for u in $USER_UNITS; do
    echo "$u: $(systemctl --user is-active "$u.service" 2>/dev/null || true) / $(systemctl --user is-enabled "$u.service" 2>/dev/null || true)"
  done
  if [ -x "$SYS_TOOL" ]; then sudo "$SYS_TOOL" status; else echo "system sounds: not installed"; fi
}

case "$ACTION" in
  install) do_install ;;
  uninstall) do_uninstall ;;
  status) do_status ;;
esac
