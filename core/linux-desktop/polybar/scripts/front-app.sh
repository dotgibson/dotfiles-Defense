#!/usr/bin/env bash
# linux-desktop/polybar/scripts/front-app.sh — the focused application's name, for the left
# island's front_app item (PARITY.shared.md): "Alacritty", "Firefox", not the window
# title. polybar's internal/xwindow can only show the title, which changes with every
# shell prompt and web page.
#
# Prints a line whenever the focused window changes (xprop -spy on the root window's
# _NET_ACTIVE_WINDOW), so polybar runs it with tail = true.
set -u
name_of() {
  local id="$1" class
  [[ "$id" =~ ^0x[0-9a-f]+$ && "$id" != 0x0 ]] || { echo; return; }
  # WM_CLASS = "instance", "Class": the second string is the application's name
  class="$(xprop -id "$id" WM_CLASS 2>/dev/null | sed -n 's/.*", "\(.*\)"$/\1/p')"
  class="${class%-esr}"       # Firefox-esr -> Firefox
  class="${class#org.}"       # reverse-DNS app ids: keep the last part
  class="${class##*.}"
  printf '%s\n' "${class^}"
}
xprop -spy -root _NET_ACTIVE_WINDOW 2>/dev/null | while read -r line; do
  name_of "${line##* }"
done
