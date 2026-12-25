#!/usr/bin/env bash
# workspaces.sh — the left island's workspace strip, drawn the way sketchybar draws it:
# workspaces 1-5 are ALWAYS there (aerospace persistent-workspaces), unfocused numbers
# grey, the focused one a blue pill. polybar's internal/i3 module only lists workspaces
# that exist, so on a fresh login it showed a lone "1". Any extra workspace (6+) that
# exists is appended. Clicking a number switches to it. Runs tailed: one line per change.
# shellcheck source=linux-desktop/polybar/scripts/palette
source "${BASH_SOURCE[0]%/*}/palette"
# pixels: inside the pill either side of the number, and between neighbouring numbers
# (measured on the Mac: a 16pt pill every 22pt); i3/display-setup scales both
PAD="%{O${POLYBAR_WS_PAD:-3}}" GAP="%{O${POLYBAR_WS_GAP:-6}}"
# extra room after the logo, on top of the cell of air in config.ini
LEAD="%{O${POLYBAR_WS_LEAD:-1}}"

draw() {
  # an %{O} offset is painted in the CURRENT background, which before any %{B} is the
  # (transparent) bar's, so open with the island colour or the gaps show through
  local json focused names n line="%{B$ISLAND}$LEAD" urgent
  json="$(i3-msg -t get_workspaces 2>/dev/null)" || return
  focused="$(jq -r '.[] | select(.focused) | .name' <<<"$json")"
  urgent=" $(jq -r '[.[] | select(.urgent) | .name] | join(" ")' <<<"$json") "
  names="$( { printf '%s\n' 1 2 3 4 5; jq -r '.[].name' <<<"$json"; } | awk '!seen[$0]++')"
  while IFS= read -r n; do
    [[ -n "$n" ]] || continue
    if [[ "$n" == "$focused" ]]; then
      line+="$GAP%{A1:i3-msg -q workspace number $n:}%{B$BLUE}%{F$BG}$PAD$n$PAD%{F-}%{B$ISLAND}%{A}"
    elif [[ "$urgent" == *" $n "* ]]; then
      line+="$GAP%{A1:i3-msg -q workspace number $n:}%{F$RED}$PAD$n$PAD%{F-}%{A}"
    else
      line+="$GAP%{A1:i3-msg -q workspace number $n:}%{F$GREY}$PAD$n$PAD%{F-}%{A}"
    fi
  done <<<"$names"
  printf '%s\n' "$line$GAP"
}

draw
# redraw on every workspace event; if i3 goes away, exit and let polybar restart us
i3-msg -t subscribe -m '["workspace","output"]' 2>/dev/null | while read -r _; do draw; done
