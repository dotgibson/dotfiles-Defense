#!/usr/bin/env bash
# linux-desktop/picom/start.sh — (re)start picom once per i3 (re)load. exec_always calls this
# on every `alt-shift-r`, so kill the old instance first rather than stacking a second
# compositor on the display.
command -v picom >/dev/null 2>&1 || exit 0
pkill -u "$UID" -x picom 2>/dev/null
while pgrep -u "$UID" -x picom >/dev/null 2>&1; do sleep 0.1; done
# GL session (SPICE + VirGL) → glx backend with blur; otherwise xrender (see picom.conf)
conf="$HOME/.config/picom/picom.conf"
[[ "$("$HOME/.config/i3/gl-mode")" == gl ]] && conf="$HOME/.config/picom/picom-gl.conf"
exec picom --config "$conf" >/dev/null 2>&1
