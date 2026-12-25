#!/usr/bin/env bash
# pomodoro.sh — 25/5 work-break timer (PARITY.shared.md "Behaviour parity").
#   no arg   tick: print the current state (polybar polls this every second)
#   toggle   left click: start / pause
#   reset    right click: back to a fresh, paused work block
# Same state machine as dotfiles-MacBook's sketchybar/plugins/pomodoro.sh.
# shellcheck source=linux-desktop/polybar/scripts/palette
source "${BASH_SOURCE[0]%/*}/palette"
WORK=1500 BREAK=300
STATE="${XDG_RUNTIME_DIR:-/tmp}/polybar_pomodoro_${UID}"
MODE="" RUNNING="" REMAINING="" LAST=""
[[ -r "$STATE" ]] && read -r MODE RUNNING REMAINING LAST <"$STATE"
MODE="${MODE:-work}" RUNNING="${RUNNING:-0}" REMAINING="${REMAINING:-$WORK}" LAST="${LAST:-0}"
NOW="$(date +%s)"

case "${1:-tick}" in
reset) MODE=work RUNNING=0 REMAINING=$WORK LAST=0 ;;
toggle)
  if ((RUNNING)); then RUNNING=0 LAST=0; else RUNNING=1 LAST=$NOW; fi
  ;;
*)
  if ((RUNNING)); then
    if ((LAST > 0)); then
      elapsed=$((NOW - LAST))
      ((elapsed < 0)) && elapsed=0
      REMAINING=$((REMAINING - elapsed))
    fi
    LAST=$NOW
    while ((REMAINING <= 0)); do
      if [[ "$MODE" == work ]]; then MODE=break REMAINING=$((REMAINING + BREAK))
      else MODE=work REMAINING=$((REMAINING + WORK)); fi
    done
  fi
  ;;
esac
printf '%s %s %s %s\n' "$MODE" "$RUNNING" "$REMAINING" "$LAST" >"$STATE"

if ((!RUNNING)); then color="$GREY"
elif [[ "$MODE" == work ]]; then color="$GREEN"
else color="$BLUE"; fi
printf '%%{F%s}󰔛 %02d:%02d%%{F-}\n' "$color" $((REMAINING / 60)) $((REMAINING % 60))
