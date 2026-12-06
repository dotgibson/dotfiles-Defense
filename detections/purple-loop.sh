#!/usr/bin/env bash
# detections/purple-loop.sh — close the purple loop in one artifact: for every htpx ATTACK,
# trace attack → paired detection → the Sigma/network rule here that implements it → the
# replay fixture that PROVES that rule fires, and classify the chain as closed, claimed-but-
# unproven, or out-of-scope-by-design.
# ──────────────────────────────────────────────────────────────────────────────
# WHY THIS EXISTS. Three gates each prove ONE link of the purple loop, and nothing joined
# them:
#
#   1. htpx's own CI proves each red attack PAIRS with a blue detection (and back).
#   2. detections/gen-htpx-coverage.sh proves each blue detection is CLAIMED by real
#      detection content in THIS repo (a Sigma rule, a Zeek script, a Sentinel analytic…).
#   3. docker/validation/run-*-validation.sh proves a rule FIRES on an attack-shaped
#      fixture.
#
# A rule can satisfy (2) — it exists, it is claimed, coverage is green — while never being
# touched by (3): it has no fixture, so nothing has ever shown it fires. Golden/silver
# ticket, NTLM-relay and the device-code/valid-accounts analytics are exactly this: real,
# claimed, and unproven. Coverage reports them as COVERED, which is true and also not the
# whole truth. This harness is the join the roadmap's "purple loop" item asked for — the
# attack is the unit, and the question it answers is the one a purple team actually asks:
# "if I run THIS attack, is there a detection here, and has it been shown to fire?"
#
# IT INVENTS NO NEW NOTION OF A CLAIM. The repo already warns (see check-htpx-pairing.sh)
# that a third hand-rolled definition of "what counts as a claim" is how the readers start
# disagreeing. So this script does NOT re-scan detection files for claims. It consumes the
# already-canonical, already-drift-gated outputs:
#   • the red→blue pairing            from the pinned corpus (detections/htpx-corpus.sh)
#   • blue entry → detection(s)        from detections/HTPX-COVERAGE.md (gen-htpx-coverage)
#   • detection → proof-it-fires       from the three docker/validation manifests
# so a change to any of those three moves this report with it, caught by the same --check
# drift gate the siblings use. The only thing this file defines that is genuinely new is
# the PROOF leg: "does a validation manifest row exist for this detection?"
#
# DETERMINISM. Output is a function of the corpus at detections/htpx.pin, the committed
# HTPX-COVERAGE.md, and the committed manifests — all fixed by this repo's tree — so
# --check is meaningful, the same argument htpx.pin's header makes.
#
#   purple-loop.sh                 # (re)write detections/PURPLE-LOOP.md
#   purple-loop.sh --check         # exit 1 (with a diff) if the committed report is stale
#   purple-loop.sh --list          # TSV of every attack's classification (a data query)
#   purple-loop.sh --run [attack]  # actually fire the proof fixtures for one attack (or
#                                  #   every closed attack), through the REAL validation
#                                  #   runners — the executable form of the loop
#   purple-loop.sh --plan [attack] # print the manifest rows --run WOULD fire (plane + row
#                                  #   name), without running them — offline, no engines
#
# --list, --plan and --run are queries/actions, not gates: they print the join or execute
# it. --check is the gate. Pure stdlib Python for the join, like the other generators here.
# ──────────────────────────────────────────────────────────────────────────────
set -uo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_ROOT="$(cd -- "$HERE/.." && pwd)"
OUT="$HERE/PURPLE-LOOP.md"
COVERAGE="$HERE/HTPX-COVERAGE.md"
VALID="$REPO_ROOT/docker/validation"

MODE=generate
RUN_ATTACK=""
case "${1:-}" in
"") MODE=generate ;;
--check) MODE=check ;;
--list) MODE=list ;;
--run | --plan)
  MODE="${1#--}"
  RUN_ATTACK="${2:-}"
  if [[ $# -gt 2 ]]; then
    echo "purple-loop: $1 takes at most one attack id" >&2
    exit 2
  fi
  ;;
*)
  echo "purple-loop: unknown argument '$1'" >&2
  echo "usage: purple-loop.sh [--check | --list | --plan [attack-id] | --run [attack-id]]" >&2
  exit 2
  ;;
esac

CORPUS="$("$HERE/htpx-corpus.sh")" || exit 1

if [[ ! -f "$COVERAGE" ]]; then
  echo "purple-loop: $COVERAGE not found — run detections/gen-htpx-coverage.sh first" >&2
  exit 1
fi

# ──────────────────────────────────────────────────────────────────────────────
# The join. Emits one of: the markdown report (generate/check), a TSV classification
# (list), or a newline-separated set of "plane<TAB>name" manifest rows to fire (run).
# ──────────────────────────────────────────────────────────────────────────────
join() {
  local emit="$1"
  REPO_ROOT="$REPO_ROOT" CORPUS="$CORPUS" COVERAGE="$COVERAGE" VALID="$VALID" \
  EMIT="$emit" RUN_ATTACK="$RUN_ATTACK" python3 -I - <<'PY'
import os, re, glob, sys

repo     = os.environ["REPO_ROOT"]
corpus   = os.environ["CORPUS"]
coverage = os.environ["COVERAGE"]
valid    = os.environ["VALID"]
emit     = os.environ["EMIT"]
run_attack = os.environ.get("RUN_ATTACK", "")

TECHS = re.compile(r'T\d{4}(?:\.\d{3})?')

def frontmatter(path):
    t = open(path, encoding="utf-8").read()
    m = re.match(r'^---\n(.*?)\n---\n', t, re.S)
    return m.group(1) if m else ""

def scalar(fm, key):
    m = re.search(r'^%s:\s*(.*)$' % re.escape(key), fm, re.M)
    if not m:
        return None
    v = m.group(1).strip()
    return v if v != "" else None

def block(fm, key):
    m = re.search(r'^%s:\s*(?:[>|][-+]?)?\s*\n((?:[ \t]+.*\n?)+)' % re.escape(key), fm, re.M)
    if m:
        return " ".join(l.strip() for l in m.group(1).splitlines() if l.strip())
    return scalar(fm, key)

# ── the pinned htpx corpus: every red attack, plus a blue-id lookup ───────────
red, blue = {}, {}
for colour, store in (("red", red), ("blue", blue)):
    for path in sorted(glob.glob(os.path.join(corpus, "entries", colour, "*.md"))):
        fm = frontmatter(path)
        am = re.search(r'^attack:\s*\n((?:[ \t]+.*\n)+)', fm, re.M)
        stem = os.path.basename(path)[:-3]
        store[stem] = {
            "id": scalar(fm, "id") or stem,
            "title": scalar(fm, "title") or "",
            "pair": scalar(fm, "pair"),
            "pair_note": block(fm, "pair_note"),
            "phase": scalar(fm, "phase") or "",
            "techs": sorted(set(TECHS.findall(am.group(1)))) if am else [],
        }
if not red or not blue:
    print("::error::pinned corpus at %s has no entries — refusing to pass vacuously" % corpus,
          file=sys.stderr)
    sys.exit(1)

# ── blue entry → detection(s), read from the canonical generated coverage table ──
# HTPX-COVERAGE.md's first table IS the drift-gated map of "blue entry → what claims it".
# Reusing it (rather than re-scanning detection files) means this report cannot define a
# claim differently from the gate that produced it. A detection token is either a bare
# Sigma-rule stem (`asrep_roast_4768`) or a repo-relative path (a Zeek script, a Sentinel
# analytic, a Splunk correlation search).
CLAIM_ROW = re.compile(r'^\|\s*`([a-z0-9][a-z0-9-]*)`\s*\|\s*([^|]*?)\s*\|\s*(.+?)\s*\|\s*$')
NOCLAIM_HDR = "## htpx blue entries nothing here claims"
claimed = {}        # blue-stem -> [detection token, …]
cov_text = open(coverage, encoding="utf-8").read()
# Only the FIRST table (the claimed one) carries a detection column; stop at the next '## '.
head = cov_text.split(NOCLAIM_HDR, 1)[0]
for line in head.splitlines():
    m = CLAIM_ROW.match(line)
    if not m:
        continue
    bstem, _techs, dets = m.group(1), m.group(2), m.group(3)
    toks = [t.strip().strip('`') for t in dets.split(",")]
    claimed[bstem] = [t for t in toks if t]

# ── detection → is it PROVEN to fire? (the one new leg) ───────────────────────
# A detection is proven when a validation manifest row exercises it. Sigma rows name the
# rule by PATH (…/stem.yml); coverage names the same rule by its bare stem — so index the
# proof set both ways. Network rows name the detection script by the same repo-relative
# path coverage uses. Each proven key maps to the (plane, manifest-row-name) --run needs.
proven = {}   # detection-token (stem OR path) -> list of (plane, manifest-name)
def add_proven(token, plane, name):
    proven.setdefault(token, []).append((plane, name))

def rows(path):
    if not os.path.isfile(path):
        return
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if not line or line.lstrip().startswith("#"):
            continue
        yield line.split("\t")

# sigma host plane: name  pipeline  tp  rule-path  expected-id  tn
for c in rows(os.path.join(valid, "sigma-manifest.tsv")):
    if len(c) < 4:
        continue
    name, rule = c[0], c[3]
    stem = os.path.basename(rule)
    stem = stem[:-4] if stem.endswith(".yml") else stem
    add_proven(stem, "sigma", name)
    add_proven(rule, "sigma", name)
# cloud plane: name  rule-path  tp  tn  expected-id
for c in rows(os.path.join(valid, "sigma-cloud-manifest.tsv")):
    if len(c) < 2:
        continue
    name, rule = c[0], c[1]
    stem = os.path.basename(rule)
    stem = stem[:-4] if stem.endswith(".yml") else stem
    add_proven(stem, "cloud", name)
    add_proven(rule, "cloud", name)
# network plane: name  engine  generator  script-path  expected-signal
for c in rows(os.path.join(valid, "manifest.tsv")):
    if len(c) < 4:
        continue
    name, script = c[0], c[3]
    add_proven(script, "network", name)

def why_unproven(tok):
    """A short, honest reason a claimed detection has no replay proof."""
    if tok.endswith(".yaml") and "/sentinel/" in tok:
        return "Sentinel analytics rule — KQL, no replay plane in this repo"
    if tok.endswith(".conf") and "/splunk/" in tok:
        return "Splunk correlation search — no replay plane in this repo"
    if tok.endswith((".yml", ".yaml")):
        return "detection content with no validation fixture yet"
    return "no validation fixture yet"

# ── classify every attack ─────────────────────────────────────────────────────
# status ∈ closed | unproven | no-detection | hole
attacks = []
for stem in sorted(red):
    e = red[stem]
    pair = e["pair"]
    row = {"id": e["id"], "stem": stem, "title": e["title"], "techs": e["techs"],
           "phase": e["phase"], "pair": pair}
    if not pair or pair == "null":
        row["status"] = "hole"
        row["note"] = e["pair_note"] or "declared unpaired upstream"
        attacks.append(row)
        continue
    dets = claimed.get(pair)
    if not dets:
        # The pair exists in the corpus but nothing here implements it — the SaaS/CI-CD
        # breadth coverage calls out by design. Carry the blue title for the report.
        row["status"] = "no-detection"
        row["blue_title"] = blue.get(pair, {}).get("title", "")
        attacks.append(row)
        continue
    proven_dets, unproven_dets = [], []
    for d in dets:
        hits = proven.get(d)
        if hits:
            proven_dets.append((d, hits))
        else:
            unproven_dets.append((d, why_unproven(d)))
    row["proven"] = proven_dets
    row["unproven"] = unproven_dets
    row["status"] = "closed" if proven_dets else "unproven"
    attacks.append(row)

by = lambda s: [a for a in attacks if a["status"] == s]
closed, unproven, nodet, holes = by("closed"), by("unproven"), by("no-detection"), by("hole")
pairable = [a for a in attacks if a["status"] in ("closed", "unproven")]

# ── emit ───────────────────────────────────────────────────────────────────────
if emit == "run":
    # Which manifest rows prove this attack (or every closed attack)? Print plane<TAB>name.
    wanted = closed if not run_attack else [
        a for a in attacks if run_attack in (a["id"], a["stem"])]
    if run_attack and not wanted:
        print("::error::no htpx attack '%s' in the pinned corpus" % run_attack, file=sys.stderr)
        sys.exit(3)
    if run_attack and wanted and wanted[0]["status"] != "closed":
        st = wanted[0]["status"]
        msg = {"unproven": "has a detection here but no replay fixture proves it fires",
               "no-detection": "has no detection in this repo",
               "hole": "is declared unpaired upstream"}.get(st, st)
        print("::error::attack '%s' %s — nothing to run" % (run_attack, msg), file=sys.stderr)
        sys.exit(3)
    seen = set()
    for a in wanted:
        for _d, hits in a.get("proven", []):
            for plane, name in hits:
                if (plane, name) not in seen:
                    seen.add((plane, name))
                    print("%s\t%s" % (plane, name))
    sys.exit(0)

if emit == "list":
    for a in attacks:
        dets = ",".join(d for d, _ in a.get("proven", [])) or \
               ",".join(d for d, _ in a.get("unproven", [])) or (a["pair"] or "-")
        print("\t".join([a["status"], a["id"], a["pair"] or "-",
                          ",".join(a["techs"]) or "-", dets]))
    sys.exit(0)

# markdown report
pin = {}
pinfile = os.path.join(repo, "detections", "htpx.pin")
if os.path.isfile(pinfile):
    for line in open(pinfile, encoding="utf-8"):
        if line.startswith("#") or "\t" not in line:
            continue
        k, _, v = line.partition("\t")
        pin[k.strip()] = v.strip()

L = []
w = L.append
w("# Purple-loop closure — GENERATED by detections/purple-loop.sh. DO NOT EDIT")
w("")
w("One row per **htpx attack**, traced the whole way round the purple loop: the attack, the "
  "detection it pairs with, the rule in this repo that implements that detection, and the "
  "replay fixture that proves the rule actually fires. Regenerate with "
  "`detections/purple-loop.sh`; CI drift-gates it with `--check`. Fire the proof for an "
  "attack with `detections/purple-loop.sh --run <attack>`.")
w("")
w("This is the join of three things already true in the tree, not a fourth source: the "
  "red→blue pairing from the pinned corpus, the blue→rule claim from "
  "[`HTPX-COVERAGE.md`](HTPX-COVERAGE.md), and the rule→proof manifests under "
  "[`docker/validation/`](../docker/validation/). A **closed** loop is the whole chain: an "
  "attack whose paired detection is implemented here **and** proven to fire by a committed "
  "fixture. *Claimed but unproven* and *no detection here* are honest states, not defects — "
  "see the notes under each.")
w("")
w("Corpus: `%s` at `%s` (%s), pinned in `detections/htpx.pin`."
  % (pin.get("repo", "?"), pin.get("sha", "?")[:12], pin.get("tag", "?")))
w("")
n = len(attacks)
pct = (100 * len(closed) // len(pairable)) if pairable else 0
w("**%d htpx attacks · %d closed end-to-end · %d claimed but unproven · %d with no detection "
  "here (by design) · %d declared unpaired upstream.** Of the %d attacks that have a "
  "detection in this repo, **%d%% are proven to fire** by a replay fixture."
  % (n, len(closed), len(unproven), len(nodet), len(holes), len(pairable), pct))
w("")

def techcell(ts):
    return ", ".join("`%s`" % t for t in ts) if ts else "—"

w("## Closed loops")
w("")
w("The attack fires a detection that is implemented here and proven to fire. "
  "**Proven by** names the validation plane and manifest row — run it with "
  "`purple-loop.sh --run <attack>`.")
w("")
w("| htpx attack | ATT&CK | Paired detection | Rule(s) here | Proven by |")
w("| ----------- | ------ | ---------------- | ------------ | --------- |")
for a in sorted(closed, key=lambda x: x["id"]):
    rules = ", ".join("`%s`" % d for d, _ in a["proven"])
    pby = ", ".join("%s · `%s`" % (pl, nm)
                    for _d, hits in a["proven"] for pl, nm in hits)
    w("| `%s` | %s | `%s` | %s | %s |"
      % (a["id"], techcell(a["techs"]), a["pair"], rules, pby))
w("")

w("## Claimed but not yet proven")
w("")
w("The attack has a detection in this repo, but no replay fixture fires it — so coverage is "
  "green while nothing has shown the rule works on the telemetry it claims. Most are "
  "SIEM-platform analytics (Sentinel KQL, Splunk correlation searches) that this repo has no "
  "replay plane for; closing them means a fixture under `docker/validation/`, or capturing "
  "one from the real attack (Phase 3).")
w("")
if unproven:
    w("| htpx attack | ATT&CK | Paired detection | Rule(s) here | Why unproven |")
    w("| ----------- | ------ | ---------------- | ------------ | ------------ |")
    for a in sorted(unproven, key=lambda x: x["id"]):
        rules = ", ".join("`%s`" % d for d, _ in a["unproven"])
        whys = "; ".join(sorted({why for _d, why in a["unproven"]}))
        w("| `%s` | %s | `%s` | %s | %s |"
          % (a["id"], techcell(a["techs"]), a["pair"], rules, whys))
else:
    w("*None — every attack with a detection here is proven to fire.*")
w("")

w("## No detection here (out of scope by design)")
w("")
w("The attack pairs with a blue detection in the corpus, but this repo implements no rule "
  "for it — the SaaS / CI-CD breadth [`HTPX-COVERAGE.md`](HTPX-COVERAGE.md) documents as "
  "deliberately out of scope. A candidate, not a defect.")
w("")
if nodet:
    w("| htpx attack | ATT&CK | Paired detection |")
    w("| ----------- | ------ | ---------------- |")
    for a in sorted(nodet, key=lambda x: x["id"]):
        w("| `%s` | %s | `%s` |" % (a["id"], techcell(a["techs"]), a["pair"]))
else:
    w("*None.*")
w("")

w("## Declared unpaired upstream (`pair: null`)")
w("")
w("Attacks htpx ships deliberately unpaired; the reason is read from each entry's "
  "`pair_note:`, which htpx CI requires whenever `pair:` is null. Nothing to close here.")
w("")
if holes:
    w("| htpx attack | ATT&CK | Reason (`pair_note:`) |")
    w("| ----------- | ------ | --------------------- |")
    for a in sorted(holes, key=lambda x: x["id"]):
        w("| `%s` | %s | %s |" % (a["id"], techcell(a["techs"]), a["note"]))
else:
    w("*None.*")
w("")

sys.stdout.write("\n".join(L) + "\n")
PY
}

case "$MODE" in
list)
  join list
  ;;
plan)
  # The resolution --run uses, printed instead of executed. Same refusal exit codes.
  join run
  ;;
run)
  # Resolve which manifest rows prove the attack(s), then fire them through the REAL
  # runners with a filtered manifest — no evaluation logic is duplicated here.
  plan="$(join run)" || exit $?
  if [[ -z "$plan" ]]; then
    echo "purple-loop --run: nothing to fire" >&2
    exit 0
  fi
  # Collect the wanted manifest-row names per plane as newline-delimited strings — no
  # associative arrays or namerefs, which trip on empty-array + set -u across bash versions.
  sigma_names="" ; cloud_names="" ; net_names=""
  while IFS=$'\t' read -r plane name; do
    [[ -z "$plane" ]] && continue
    case "$plane" in
    sigma) sigma_names+="$name"$'\n' ;;
    cloud) cloud_names+="$name"$'\n' ;;
    network) net_names+="$name"$'\n' ;;
    esac
  done <<<"$plan"

  work="$(mktemp -d "${TMPDIR:-/tmp}/purpleloop.XXXXXX")"
  trap 'rm -rf "$work"' EXIT
  rc=0

  run_plane() {
    # $1 plane label, $2 newline-delimited wanted names, $3 source manifest,
    # $4 runner (relative to VALID), rest: runner args
    local plane="$1" names="$2" src="$3" runner="$4"; shift 4
    [[ -z "${names//[$'\n\t ']/}" ]] && return 0
    local filtered="$work/$plane-manifest.tsv"
    grep -E '^#' "$VALID/$src" >"$filtered" 2>/dev/null || true
    awk -F'\t' -v names="$names" '
      BEGIN{ n=split(names,a,"\n"); for(i=1;i<=n;i++) if(a[i]!="") keep[a[i]]=1 }
      /^#/ {next} NF && ($1 in keep)' "$VALID/$src" >>"$filtered"
    echo "── firing $plane plane ($(grep -cvE '^#|^$' "$filtered") row(s)) ──"
    MANIFEST="$filtered" "$VALID/$runner" "$@" || rc=1
  }

  run_plane sigma   "$sigma_names" sigma-manifest.tsv        run-sigma-validation.sh
  run_plane cloud   "$cloud_names" sigma-cloud-manifest.tsv  run-cloud-validation.sh
  run_plane network "$net_names"   manifest.tsv              run-validation.sh
  exit "$rc"
  ;;
check)
  new="$(join generate)" || exit 1
  if ! diff -u "$OUT" <(printf '%s\n' "$new") >/dev/null 2>&1; then
    echo "purple-loop: $OUT is stale — regenerate with detections/purple-loop.sh" >&2
    diff -u "$OUT" <(printf '%s\n' "$new") >&2 || true
    exit 1
  fi
  echo "purple-loop: PURPLE-LOOP.md is up to date"
  ;;
generate)
  new="$(join generate)" || exit 1
  printf '%s\n' "$new" >"$OUT"
  echo "purple-loop: wrote $OUT"
  ;;
esac
