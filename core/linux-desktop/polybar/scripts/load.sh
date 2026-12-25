#!/usr/bin/env bash
# load.sh <cpu|memory|disk|battery> — one right-island readout, glyph AND value coloured
# by the shared thresholds in desktop/PARITY.shared.md:
#   cpu      green 0-49   yellow 50-79  red 80+
#   memory   green <70    yellow 70-87  red 88+
#   disk     green <80    yellow 80-89  red 90+   (used %, of /; the label is free space)
#   battery  green >40    yellow 21-40  red ≤20   (charge %; hidden when there is none)
# shellcheck source=linux-desktop/polybar/scripts/palette
source "${BASH_SOURCE[0]%/*}/palette"

out() { printf '%%{F%s}%s %s%%%%{F-}\n' "$1" "$2" "$3"; }
rise() { # <value> <yellow-at> <red-at> → colour, for metrics where high is bad
  if (($1 >= $3)); then echo "$RED"; elif (($1 >= $2)); then echo "$YELLOW"; else echo "$GREEN"; fi
}

case "${1:-}" in
cpu)
  # delta of /proc/stat's aggregate line since the last call
  read -r _ u n s i w x y z _ </proc/stat
  busy=$((u + n + s + x + y + z)) total=$((busy + i + w))
  cache="${XDG_RUNTIME_DIR:-/tmp}/polybar_cpu_${UID}"
  pb=0 pt=0
  [[ -r "$cache" ]] && read -r pb pt <"$cache"
  printf '%s %s\n' "$busy" "$total" >"$cache"
  dt=$((total - pt)) pct=0
  ((dt > 0 && pt > 0)) && pct=$(((busy - pb) * 100 / dt))
  out "$(rise "$pct" 50 80)" "󰻠" "$pct"
  ;;
memory)
  pct="$(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{if(t) printf "%d", (t-a)*100/t; else print 0}' /proc/meminfo)"
  out "$(rise "$pct" 70 88)" "󰍛" "$pct"
  ;;
disk)
  # the label is the space left (68G), as sketchybar's disk.sh shows it; the colour is
  # still the used-% threshold
  read -r avail pct < <(df -H / | awk 'NR==2{sub(/%/,"",$5); print $4, $5}')
  printf '%%{F%s}%s %s%%{F-}\n' "$(rise "${pct:-0}" 80 90)" "󰋊" "${avail:-?}"
  ;;
battery)
  bat="$(find /sys/class/power_supply -maxdepth 1 -name 'BAT*' 2>/dev/null | head -1)"
  [[ -n "$bat" && -r "$bat/capacity" ]] || { echo; exit 0; }
  pct="$(<"$bat/capacity")"
  if [[ "$(<"$bat/status")" == Charging ]]; then
    out "$BLUE" "󰚥" "$pct"; exit 0
  fi
  if ((pct <= 20)); then c=$RED; elif ((pct <= 40)); then c=$YELLOW; else c=$GREEN; fi
  if ((pct >= 90)); then g='\357\211\200'; elif ((pct >= 65)); then g='\357\211\201'
  elif ((pct >= 40)); then g='\357\211\202'; elif ((pct >= 15)); then g='\357\211\203'
  else g='\357\211\204'; fi
  # shellcheck disable=SC2059  # g is an octal escape, expanded on purpose
  g="$(printf "$g")"
  out "$c" "$g" "$pct"
  ;;
*) echo "usage: load.sh cpu|memory|disk|battery" >&2; exit 2 ;;
esac
