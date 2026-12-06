#!/usr/bin/env bash
# tests/test-purple-loop.sh — behavioural tests for detections/purple-loop.sh, the harness
# that closes the purple loop: htpx attack → paired detection → rule here → proof it fires.
# ──────────────────────────────────────────────────────────────────────────────
# WHY THIS EXISTS. purple-loop.sh is a JOIN of three artifacts (the pinned corpus,
# HTPX-COVERAGE.md, the validation manifests). A join is exactly the kind of code that
# keeps parsing cleanly while silently classifying wrong — a regex that stops matching the
# coverage table, a manifest column index off by one, and every attack quietly lands in the
# wrong bucket with the report still looking plausible. The --check drift gate proves the
# committed report matches today's inputs; it does NOT prove the classifier is right. These
# tests pin the classifier's behaviour against invariants and a handful of known anchors.
#
# OFFLINE. Everything here runs through --list and --plan, which are pure stdlib and need no
# zircolite/scapy/engine. The one corpus fetch is whatever detections/htpx-corpus.sh has
# cached; CI caches it for the sigma job already. No network beyond that, no docker, no sudo.
# ──────────────────────────────────────────────────────────────────────────────
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SH="$REPO/detections/purple-loop.sh"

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
contains() { case "$2" in *"$3"*) ok "$1" ;; *) no "$1" "expected to find [$3]" ;; esac; }

# status_of <attack-id> — the first column of its --list row, or empty if absent.
status_of() { "$SH" --list 2>/dev/null | awk -F'\t' -v a="$1" '$2==a{print $1; exit}'; }

# Fetch the corpus once up front; a fetch failure here is a skip, not a wall of red —
# nothing in this repo can be tested against a corpus it could not pull.
if ! "$REPO/detections/htpx-corpus.sh" >/dev/null 2>&1; then
  echo "SKIP test-purple-loop: the pinned htpx corpus is unavailable (offline?)" >&2
  exit 0
fi
LIST="$("$SH" --list 2>/dev/null)" || { echo "purple-loop --list failed" >&2; exit 1; }

group "the report is deterministic and in step with the tree"
out1="$(mktemp)"; out2="$(mktemp)"
trap 'rm -f "$out1" "$out2"' EXIT
# --check must pass against the committed report (the same gate CI runs).
if "$SH" --check >/dev/null 2>&1; then ok "--check passes against the committed PURPLE-LOOP.md"
else no "--check passes against the committed PURPLE-LOOP.md" "run: make purple-loop"; fi
# Generation is idempotent: two consecutive regenerations are byte-identical. Safe for the
# tree — --check passed above, so the generator reproduces the committed file exactly, and
# these writes put back what is already there.
"$SH" >/dev/null 2>&1; cp "$REPO/detections/PURPLE-LOOP.md" "$out1"
"$SH" >/dev/null 2>&1; cp "$REPO/detections/PURPLE-LOOP.md" "$out2"
if diff -q "$out1" "$out2" >/dev/null 2>&1; then ok "regeneration is idempotent"
else no "regeneration is idempotent" "two consecutive generates differed"; fi

group "every attack is classified, into exactly the known vocabulary"
total="$(printf '%s\n' "$LIST" | grep -c .)"
bad="$(printf '%s\n' "$LIST" | awk -F'\t' '$1!="closed" && $1!="unproven" && $1!="no-detection" && $1!="hole"' | wc -l | tr -d ' ')"
is "no attack carries an unknown status" "0" "$bad"
# Every row has 5 tab-separated fields (status, id, pair, techs, detections).
shape="$(printf '%s\n' "$LIST" | awk -F'\t' 'NF!=5' | wc -l | tr -d ' ')"
is "every --list row has 5 fields" "0" "$shape"
# The report's summary counts must equal the --list tallies — the two must not disagree.
rep="$REPO/detections/PURPLE-LOOP.md"
summ_closed="$(sed -n 's/^\*\*\([0-9]*\) htpx attacks · \([0-9]*\) closed.*/\2/p' "$rep")"
list_closed="$(printf '%s\n' "$LIST" | awk -F'\t' '$1=="closed"' | wc -l | tr -d ' ')"
is "report 'closed' count matches --list" "$list_closed" "$summ_closed"
summ_total="$(sed -n 's/^\*\*\([0-9]*\) htpx attacks.*/\1/p' "$rep")"
is "report total matches --list total" "$total" "$summ_total"

group "known anchors land in the right bucket"
# These four are stable, documented cases — if one moves, the classifier changed and the
# test should be read, not silently updated. asreproast is the canonical closed loop (AS-REP
# roast → 4768 rule → committed fixture); golden-ticket is Sentinel/Splunk-only (unproven);
# gcp-enum-recon ships pair:null upstream (hole); dns-tunnel-c2 pairs with a Sysmon-22 blue
# entry this repo implements no rule for (no-detection, by design).
is "asreproast-getnpusers is a closed loop"     "closed"       "$(status_of asreproast-getnpusers)"
is "golden-ticket is claimed-but-unproven"      "unproven"     "$(status_of golden-ticket)"
is "gcp-enum-recon is a declared hole"           "hole"         "$(status_of gcp-enum-recon)"
is "dns-tunnel-c2 has no detection here"         "no-detection" "$(status_of dns-tunnel-c2)"

group "--plan resolves proofs for closed attacks and refuses the rest"
# A closed attack resolves at least one plane+row to fire.
plan="$("$SH" --plan asreproast-getnpusers 2>/dev/null)"
contains "--plan names a sigma row for asreproast" "$plan" "sigma	asrep-roast-4768"
# A multi-plane attack resolves every plane it touches.
cplan="$("$SH" --plan coerce-petitpotam 2>/dev/null)"
contains "--plan spans sigma for coercion"   "$cplan" "sigma	coercion-5145"
contains "--plan spans network for coercion" "$cplan" "network	coercion-efsrpc-suri"
# An unproven attack has nothing to fire → exit 3, not a silent empty pass.
"$SH" --plan golden-ticket >/dev/null 2>&1; is "--plan refuses an unproven attack (rc 3)" "3" "$?"
# A no-detection attack likewise.
"$SH" --plan dns-tunnel-c2 >/dev/null 2>&1; is "--plan refuses a no-detection attack (rc 3)" "3" "$?"
# A bogus id is an error, not an empty success.
"$SH" --plan definitely-not-an-attack >/dev/null 2>&1; is "--plan rejects an unknown attack (rc 3)" "3" "$?"
# Bad invocation is rc 2.
"$SH" --wat >/dev/null 2>&1; is "an unknown flag is rc 2" "2" "$?"

group "every proof row --plan names is a real manifest row"
# The whole value of the proof leg is that the row it points at exists and can be fired. A
# row name that no manifest carries would make --run fail with an empty filter — catch that
# here instead. Collect every plane+name --plan emits across all closed attacks and confirm
# each is present in the matching manifest.
missing=0
while IFS=$'\t' read -r plane name; do
  [ -z "${plane:-}" ] && continue
  case "$plane" in
  sigma)   mf="$REPO/docker/validation/sigma-manifest.tsv" ;;
  cloud)   mf="$REPO/docker/validation/sigma-cloud-manifest.tsv" ;;
  network) mf="$REPO/docker/validation/manifest.tsv" ;;
  *) no "unknown plane in --plan output" "$plane"; missing=$((missing+1)); continue ;;
  esac
  if ! awk -F'\t' -v n="$name" '!/^#/ && NF && $1==n{found=1} END{exit !found}' "$mf"; then
    no "proof row exists in its manifest" "$plane row '$name' not in $(basename "$mf")"
    missing=$((missing+1))
  fi
done < <("$SH" --plan 2>/dev/null | sort -u)
is "every --plan proof row resolves to a manifest row" "0" "$missing"

printf '\n'
if [ "$FAIL" -gt 0 ]; then
  printf '\033[31m%d passed, %d FAILED\033[0m\n' "$PASS" "$FAIL" >&2
  exit 1
fi
printf '\033[32mall %d purple-loop checks passed\033[0m\n' "$PASS"
