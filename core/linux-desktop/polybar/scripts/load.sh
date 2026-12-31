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
  # (FreeBSD: kern.cp_time, the same counters as user nice system interrupt idle)
  w=0 y=0 z=0
  if [[ "$OSTYPE" == freebsd* ]]; then read -r u n s x i < <(sysctl -n kern.cp_time)
  else read -r _ u n s i w x y z _ </proc/stat; fi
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
  if [[ "$OSTYPE" == freebsd* ]]; then
    # What Linux calls available: free, and what the kernel gives back when asked, which on
    # ZFS is mostly its cache (counted as wired, so a healthy box would read as full).
    v=vm.stats.vm.v_
    pct="$({ sysctl -n ${v}page_count hw.pagesize ${v}free_count ${v}inactive_count ${v}laundry_count
      sysctl -n kstat.zfs.misc.arcstats.size 2>/dev/null; } |
      awk 'NR==1{t=$1} NR==2{p=$1} NR>2&&NR<6{a+=$1} NR==6{a+=$1/p} END{if(t) printf "%d", (t-a)*100/t; else print 0}')"
  else
    pct="$(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2} END{if(t) printf "%d", (t-a)*100/t; else print 0}' /proc/meminfo)"
  fi
  out "$(rise "$pct" 70 88)" "󰍛" "$pct"
  ;;
disk)
  # the label is the space left (68G), as sketchybar's disk.sh shows it; the colour is
  # still the used-% threshold
  read -r avail pct < <(df -H / | awk 'NR==2{sub(/%/,"",$5); print $4, $5}')
  printf '%%{F%s}%s %s%%{F-}\n' "$(rise "${pct:-0}" 80 90)" "󰋊" "${avail:-?}"
  ;;
battery)
  if [[ "$OSTYPE" == freebsd* ]]; then
    # state is a bit set: 1 discharging, 2 charging, 4 critical, and all three for "no battery"
    { read -r pct && read -r state; } < <(sysctl -n hw.acpi.battery.life hw.acpi.battery.state 2>/dev/null)
    [[ "${pct:-}" =~ ^[0-9]+$ && "${state:-7}" != 7 ]] || { echo; exit 0; }
    status=""
    ((state & 2)) && status=Charging
  else
    bat="$(find /sys/class/power_supply -maxdepth 1 -name 'BAT*' 2>/dev/null | head -1)"
    [[ -n "$bat" && -r "$bat/capacity" ]] || { echo; exit 0; }
    pct="$(<"$bat/capacity")" status="$(<"$bat/status")"
  fi
  if [[ "$status" == Charging ]]; then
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
