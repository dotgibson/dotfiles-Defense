#!/usr/bin/env bash
# weather.sh — temperature + condition glyph from wttr.in, orange (PARITY.shared.md).
# Prints nothing when offline, which hides the module — the same "drawing=off" the
# Mac bar does. Same condition → glyph table as sketchybar/plugins/weather.sh.
# shellcheck source=linux-desktop/polybar/scripts/palette
source "${BASH_SOURCE[0]%/*}/palette"
resp="$(curl -sf --max-time 10 'https://wttr.in/?format=%t|%C&u' 2>/dev/null)" || { echo; exit 0; }
temp="$(printf '%s' "${resp%%|*}" | tr -d '+°F ')"
cond="$(printf '%s' "${resp#*|}" | tr '[:upper:]' '[:lower:]')"
[[ -n "$temp" ]] || { echo; exit 0; }
hour="$(date +%-H)"
day=0; ((hour >= 6 && hour < 18)) && day=1
# shellcheck disable=SC2059  # the glyphs are octal escapes, expanded on purpose
g() { ((day)) && printf "$1" || printf "$2"; } # day glyph / night glyph (octal UTF-8)
case "$cond" in
*thunder* | *storm*) icon="$(g '\356\214\205' '\356\214\242')" ;;
*snow* | *sleet* | *blizzard* | *ice*) icon="$(g '\356\214\212' '\356\214\247')" ;;
*heavy*rain* | *torrential* | *"heavy shower"*) icon="$(g '\356\214\210' '\356\214\245')" ;;
*rain* | *drizzle* | *shower*) icon="$(g '\356\214\213' '\356\214\250')" ;;
*cloud* | *overcast* | *fog* | *mist*) icon="$(g '\356\214\202' '\356\215\276')" ;;
*) icon="$(g '\356\214\215' '\356\214\253')" ;; # clear / sunny
esac
printf '%%{F%s}%s %s°F%%{F-}\n' "$ORANGE" "$icon" "$temp"
