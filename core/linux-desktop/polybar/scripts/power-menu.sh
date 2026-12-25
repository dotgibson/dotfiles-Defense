#!/usr/bin/env bash
# linux-desktop/polybar/scripts/power-menu.sh — the power dropdown under the bar.
#   toggle                        open [bar/power-menu], or close it if it is open
#   lock|logout|reboot|poweroff   close the dropdown, then do it
# The dropdown is its own polybar bar, so its pid is all the state there is.
pidf="${XDG_RUNTIME_DIR:-/tmp}/polybar-power-menu.$(id -u).pid"

is_open() { [ -f "$pidf" ] && kill -0 "$(cat "$pidf")" 2>/dev/null; }
close() {
  is_open && kill "$(cat "$pidf")" 2>/dev/null
  rm -f "$pidf"
}

# systemd's systemctl, or elogind's loginctl on an OpenRC box (Alpine, Gentoo)
power() {
  if command -v systemctl >/dev/null 2>&1; then systemctl "$1"; else loginctl "$1"; fi
}

case "${1:-toggle}" in
  toggle)
    if is_open; then
      close
    else
      polybar power-menu >/dev/null 2>&1 &
      echo $! >"$pidf"
      disown
    fi
    ;;
  close) close ;;
  # xss-lock answers the session lock; with no logind (or no xss-lock) lock directly
  lock) close; { pgrep -u "$(id -u)" -x xss-lock && loginctl lock-session; } >/dev/null 2>&1 || i3lock ;;
  logout) close; i3-msg -q exit ;;
  reboot) close; power reboot ;;
  poweroff) close; power poweroff ;;
  *) echo "usage: ${0##*/} [toggle|close|lock|logout|reboot|poweroff]" >&2; exit 2 ;;
esac
