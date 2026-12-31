#!/usr/bin/env bash
# net.sh — the right island's network readout: 󰓅 ↓<down> ↑<up> in the contract's compact
# units (B/K/M per second), measured on the default-route interface since the last call.
if [[ "$OSTYPE" == freebsd* ]]; then
  dev="$(route -n get default 2>/dev/null | awk '$1 == "interface:" { print $2; exit }')"
  [[ -n "$dev" ]] || { echo; exit 0; }
  # Counted from the end: an interface with no hardware address (a VPN) has one column fewer.
  read -r rx tx < <(netstat -I "$dev" -bn 2>/dev/null | awk '$3 ~ /^<Link/ { print $(NF-4), $(NF-1); exit }')
  [[ "${rx:-}" =~ ^[0-9]+$ && "${tx:-}" =~ ^[0-9]+$ ]] || { echo; exit 0; }
else
  dev="$(awk '$2 == "00000000" { print $1; exit }' /proc/net/route 2>/dev/null)"
  [[ -n "$dev" && -r "/sys/class/net/$dev/statistics/rx_bytes" ]] || { echo; exit 0; }
  rx="$(<"/sys/class/net/$dev/statistics/rx_bytes")"
  tx="$(<"/sys/class/net/$dev/statistics/tx_bytes")"
fi
now="${EPOCHREALTIME/[.,]/}" # microseconds
cache="${XDG_RUNTIME_DIR:-/tmp}/polybar_net_${UID}"
prx=0 ptx=0 pnow=0
[[ -r "$cache" ]] && read -r prx ptx pnow <"$cache"
printf '%s %s %s\n' "$rx" "$tx" "$now" >"$cache"
compact() { # bytes/s → 812B · 24K · 3M
  if (($1 >= 1048576)); then echo "$(($1 / 1048576))M"
  elif (($1 >= 1024)); then echo "$(($1 / 1024))K"
  else echo "${1}B"; fi
}
dt=$((now - pnow)) down=0 up=0
if ((pnow > 0 && dt > 0 && rx >= prx && tx >= ptx)); then
  down=$(((rx - prx) * 1000000 / dt)) up=$(((tx - ptx) * 1000000 / dt))
fi
echo "󰓅 ↓$(compact "$down") ↑$(compact "$up")"
