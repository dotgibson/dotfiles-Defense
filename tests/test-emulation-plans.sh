#!/usr/bin/env bash
# tests/test-emulation-plans.sh — behavioural tests for detections/emulation-plans.sh, the
# per-plan detection pack: for each htpx emulation PLAN, each step's purple-loop verdict.
# ──────────────────────────────────────────────────────────────────────────────
# WHY THIS EXISTS. emulation-plans.sh is a JOIN — plans/ from the pinned corpus against
# purple-loop.sh --list — and like its sibling it can keep rendering plausibly while a
# step-parsing regex or a verdict lookup has quietly gone wrong. --check proves the
# committed report matches today's inputs; it does not prove the walker reads the chain or
# attaches the verdict correctly. These tests pin that behaviour against invariants and the
# two shipped plans as anchors.
#
# OFFLINE. Everything runs through --list and --check, pure stdlib, on whatever corpus
# detections/htpx-corpus.sh has cached (CI caches it for the sigma job). No engine, no
# network beyond that one fetch, no docker, no sudo.
# ──────────────────────────────────────────────────────────────────────────────
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SH="$REPO/detections/emulation-plans.sh"
PURPLE="$REPO/detections/purple-loop.sh"

PASS=0
FAIL=0
ok() {
  printf '  \033[32m✓\033[0m %s\n' "$1"
  PASS=$((PASS + 1))
}
no() {
  printf '  \033[31m✗\033[0m %s\n' "$1" >&2
  [ $# -gt 1 ] && printf '      %s\n' "$2" >&2
  FAIL=$((FAIL + 1))
}
group() { printf '\n\033[36m%s\033[0m\n' "$1"; }
is() { if [ "$2" = "$3" ]; then ok "$1"; else no "$1" "expected [$2], got [$3]"; fi; }

# steps_of <plan-id> — its --list rows; status_at <plan-id> <step#> — that step's status.
steps_of() { "$SH" --list 2>/dev/null | awk -F'\t' -v p="$1" '$1==p'; }
status_at() { "$SH" --list 2>/dev/null | awk -F'\t' -v p="$1" -v n="$2" '$1==p && $2==n{print $5; exit}'; }

# Fetch the corpus once; a fetch failure (offline) is a skip, not a wall of red.
if ! "$REPO/detections/htpx-corpus.sh" >/dev/null 2>&1; then
  echo "SKIP test-emulation-plans: the pinned htpx corpus is unavailable (offline?)" >&2
  exit 0
fi
LIST="$("$SH" --list 2>/dev/null)" || { echo "emulation-plans --list failed" >&2; exit 1; }

group "the report is deterministic and in step with the tree"
if "$SH" --check >/dev/null 2>&1; then ok "--check passes against the committed EMULATION-PLANS.md"
else no "--check passes against the committed EMULATION-PLANS.md" "run: make emulation-plans"; fi
out1="$(mktemp)"; out2="$(mktemp)"
trap 'rm -f "$out1" "$out2"' EXIT
"$SH" >/dev/null 2>&1; cp "$REPO/detections/EMULATION-PLANS.md" "$out1"
"$SH" >/dev/null 2>&1; cp "$REPO/detections/EMULATION-PLANS.md" "$out2"
if diff -q "$out1" "$out2" >/dev/null 2>&1; then ok "regeneration is idempotent"
else no "regeneration is idempotent" "two consecutive generates differed"; fi

group "every step is shaped and classified into the known vocabulary"
shape="$(printf '%s\n' "$LIST" | awk -F'\t' 'NF!=5' | wc -l | tr -d ' ')"
is "every --list row has 5 fields (plan, step#, phase, attack, status)" "0" "$shape"
bad="$(printf '%s\n' "$LIST" | awk -F'\t' '$5!="closed" && $5!="unproven" && $5!="no-detection" && $5!="hole"' | wc -l | tr -d ' ')"
is "no step carries an unknown status" "0" "$bad"

group "no step references an attack the purple-loop verdict does not know"
# Every plan step must resolve to a real attack verdict — otherwise the pack is citing an id
# the corpus/pin no longer carries. (The generator already hard-errors on this; prove it.)
known="$("$PURPLE" --list 2>/dev/null | cut -f2 | sort -u)"
orphans=0
while IFS=$'\t' read -r _plan _n _phase attack _status; do
  [ -z "$attack" ] && continue
  printf '%s\n' "$known" | grep -qxF "$attack" || { echo "    orphan step: $attack" >&2; orphans=$((orphans + 1)); }
done <<<"$LIST"
is "every step id is in purple-loop --list" "0" "$orphans"

group "the two shipped plans are present with their full chains"
is "ransomware-affiliate has 13 steps" "13" "$(steps_of ransomware-affiliate | grep -c .)"
is "entra-azure-intrusion has 8 steps" "8" "$(steps_of entra-azure-intrusion | grep -c .)"

group "anchor verdicts match the purple loop (closed vs blind-by-design)"
# dcsync is a proven on-prem detection; the AzureHound tenant sweep is cloud, no replay plane.
is "ransomware step 7 (dcsync-secretsdump) is closed" "closed" "$(status_at ransomware-affiliate 7)"
is "entra step 2 (azuread-azurehound) is no-detection" "no-detection" "$(status_at entra-azure-intrusion 2)"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
