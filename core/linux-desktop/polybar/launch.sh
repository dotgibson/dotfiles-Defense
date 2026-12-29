#!/usr/bin/env bash
# linux-desktop/polybar/launch.sh — (re)launch the three bar islands. i3 runs this through
# exec_always, so every `alt-shift-r` replaces the bars instead of stacking new ones.
command -v polybar >/dev/null 2>&1 || exit 0

# The left island's end caps are a font that ships in this directory; fontconfig only
# looks in its own font dirs, so link it there once (a no-op on every later launch). The link
# is checked, not only fc-list: after a checkout moves, the cache still lists the dead one.
caps="$(cd "$(dirname "$0")" && pwd -P)/fonts/dotgibson-caps.otf"
link="$HOME/.local/share/fonts/dotgibson-caps.otf"
if [ -f "$caps" ] && [ "$(readlink -f "$link" 2>/dev/null)" != "$caps" ]; then
  mkdir -p "${link%/*}"
  ln -sf "$caps" "$link"
  fc-cache -f "$HOME/.local/share/fonts" >/dev/null 2>&1
fi
polybar-msg cmd quit >/dev/null 2>&1 || pkill -u "$UID" -x polybar 2>/dev/null
while pgrep -u "$UID" -x polybar >/dev/null 2>&1; do sleep 0.1; done
for bar in left center right; do
  polybar --reload "$bar" >/dev/null 2>&1 &
done
disown -a
