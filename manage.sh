#!/usr/bin/env bash
# Manage the video -> MP3 watcher on Linux (systemd user service). See README.md.
# Usage: bash manage.sh <install|start|stop|restart|status|logs|uninstall> [folder]   (folder: install only)
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SVC=video-watcher
UNIT="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$SVC.service"
LOG="$DIR/video_watcher.log"
sc() { systemctl --user "$@"; }

case "${1:-status}" in
  install)
    WATCH="${2:-$HOME/Videos/Captures}"
    [ -d "$WATCH" ] || { echo "Folder not found: $WATCH  (pass it: bash manage.sh install <folder>)"; exit 1; }
    WATCH="$(cd "$WATCH" && pwd)"
    command -v python3 >/dev/null || { echo "Install Python 3 first (e.g. sudo apt install python3 python3-venv)"; exit 1; }
    # own venv: distro Pythons refuse a global pip install (PEP 668)
    python3 -m venv "$DIR/.venv" || { echo "Install python3-venv (e.g. sudo apt install python3-venv), then run install again."; exit 1; }
    "$DIR/.venv/bin/pip" install --quiet -r "$DIR/requirements.txt"
    mkdir -p "$(dirname "$UNIT")"
    cat > "$UNIT" <<EOF
[Unit]
Description=Converts new MP4s in $WATCH to MP3

[Service]
WorkingDirectory=$DIR
ExecStart="$DIR/.venv/bin/python" "$DIR/video_watcher.py" "$WATCH"
Restart=always
RestartSec=60

[Install]
WantedBy=default.target
EOF
    sc daemon-reload
    echo "Installed service '$SVC' watching $WATCH"
    bash "$DIR/manage.sh" start
    ;;
  start)
    sc enable --now "$SVC"
    sleep 3
    if sc is-active --quiet "$SVC"; then echo "Watcher running."; else echo "Watcher did not start - check $LOG or: journalctl --user -u $SVC"; fi
    ;;
  stop)
    sc disable --now "$SVC"   # disabled too, so it stays off after logon until "start"
    echo 'Watcher stopped (stays stopped, including after logon, until "start").'
    ;;
  restart) bash "$DIR/manage.sh" stop; bash "$DIR/manage.sh" start ;;
  status)
    [ -f "$UNIT" ] || { echo "Service '$SVC' not installed. Run: bash manage.sh install [folder]"; exit 0; }
    echo "Service    : $(sc is-active "$SVC" || true), $(sc is-enabled "$SVC" || true)"
    echo "Watching   : $(sed -n 's/^ExecStart=.* "\(.*\)"$/\1/p' "$UNIT")"
    if [ -f "$LOG" ]; then echo; echo "Last log lines:"; tail -n 8 "$LOG"; fi
    ;;
  logs) tail -n 50 -f "$LOG" ;;
  uninstall)
    sc disable --now "$SVC" 2>/dev/null || true
    rm -f "$UNIT"
    sc daemon-reload
    echo "Service '$SVC' removed. This folder can now be deleted."
    ;;
  *) echo "Usage: bash manage.sh <install|start|stop|restart|status|logs|uninstall> [folder]"; exit 1 ;;
esac
