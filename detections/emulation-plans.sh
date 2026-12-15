#!/usr/bin/env bash
# detections/emulation-plans.sh — the per-plan detection pack. For every htpx emulation
# PLAN (an ordered chain of red attacks mapped to a threat actor), trace each step round
# the purple loop and report whether a detection HERE catches it and has been proven to
# fire — so the question a purple team asks of an actor ("if I run this whole chain, which
# steps am I blind to?") is answered from the tree, not by hand.
# ──────────────────────────────────────────────────────────────────────────────
# IT INVENTS NO NEW CLASSIFICATION. purple-loop.sh already classifies every htpx attack as
# closed / claimed-but-unproven / no-detection-here / declared-unpaired, and that verdict
# is itself the drift-gated join of the pinned corpus, HTPX-COVERAGE.md and the validation
# manifests. This script consumes `purple-loop.sh --list` (the TSV form of that verdict)
# and the plans/ directory from the SAME pinned corpus, and does exactly one new thing:
# walk each plan's step order and attach the step's existing verdict. A plan step that
# cannot be found in the corpus is a hard error — htpx's own CI already guarantees every
# step id resolves, so a miss here means the pin is behind the plan.
#
# DETERMINISM. Output is a function of the corpus at detections/htpx.pin (which carries the
# plans) and purple-loop's verdict (a function of the same tree) — so --check is a
# meaningful drift gate, the same argument htpx.pin's header and purple-loop.sh both make.
#
#   emulation-plans.sh            # (re)write detections/EMULATION-PLANS.md
#   emulation-plans.sh --check    # exit 1 (with a diff) if the committed report is stale
#   emulation-plans.sh --list     # TSV: plan <TAB> step# <TAB> phase <TAB> attack <TAB> status
#
# --list is a query; --check is the gate. Pure stdlib Python for the join, like the other
# generators here.
# ──────────────────────────────────────────────────────────────────────────────
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)"
REPO_ROOT="$(cd -- "$HERE/.." && pwd)"
OUT="$HERE/EMULATION-PLANS.md"
PURPLE="$HERE/purple-loop.sh"

MODE=generate
case "${1:-}" in
"") MODE=generate ;;
--check) MODE=check ;;
--list) MODE=list ;;
*)
  echo "emulation-plans: unknown argument '$1'" >&2
  echo "usage: emulation-plans.sh [--check | --list]" >&2
  exit 2
  ;;
esac

CORPUS="$("$HERE/htpx-corpus.sh")" || exit 1
if [[ ! -d "$CORPUS/plans" ]]; then
  echo "emulation-plans: the pinned corpus has no plans/ — bump detections/htpx.pin to an" >&2
  echo "  htpx commit that carries plans/ (dotgibson/htpx#155 or later)." >&2
  exit 1
fi

# The verdict, from the one place that defines it. --list is a pure query (no artifact
# write), so this is safe to call every run; it shares the corpus fetch cache with us.
CLASS="$("$PURPLE" --list)" || exit 1

join() {
  local emit="$1"
  CORPUS="$CORPUS" REPO_ROOT="$REPO_ROOT" EMIT="$emit" CLASS="$CLASS" python3 -I - <<'PY'
import os, re, glob, sys

corpus = os.environ["CORPUS"]
repo   = os.environ["REPO_ROOT"]
emit   = os.environ["EMIT"]
cls    = os.environ["CLASS"]

# ── the verdict, keyed by attack id: status / pair / techs (from purple-loop --list) ──
# TSV columns: status  id  pair  techs  dets
verdict = {}
for line in cls.splitlines():
    if not line.strip():
        continue
    c = line.split("\t")
    if len(c) < 5:
        continue
    status, aid, pair, techs, _dets = c[0], c[1], c[2], c[3], c[4]
    verdict[aid] = {"status": status, "pair": pair, "techs": techs}

# ── read the plans from the pinned corpus ─────────────────────────────────────
def frontmatter(path):
    t = open(path, encoding="utf-8").read()
    m = re.match(r'^---\n(.*?)\n---\n', t, re.S)
    return (m.group(1) if m else ""), t

def scalar(fm, key):
    m = re.search(r'^%s:\s*(.*)$' % re.escape(key), fm, re.M)
    if not m:
        return None
    v = m.group(1).strip()
    return v if v != "" else None

STEP = re.compile(r'^\s*\d+\.\s+(.*)$')           # a numbered chain line
PHASE = re.compile(r'\*\*(.+?)\*\*')              # **Phase**
IDTOK = re.compile(r'`([^`]+)`')                  # the first `backtick` token = the red id

plans = []
for path in sorted(glob.glob(os.path.join(corpus, "plans", "*.md"))):
    fm, _text = frontmatter(path)
    stem = os.path.basename(path)[:-3]
    steps = []
    for line in open(path, encoding="utf-8"):
        m = STEP.match(line.rstrip("\n"))
        if not m:
            continue
        body = m.group(1)
        pm = PHASE.search(body)
        im = IDTOK.search(body)
        if not im:
            print("::error::plan %s has a numbered step with no `attack-id`: %s"
                  % (stem, body), file=sys.stderr)
            sys.exit(1)
        steps.append({"phase": pm.group(1) if pm else "", "id": im.group(1)})
    plans.append({
        "stem": stem,
        "id": scalar(fm, "id") or stem,
        "title": scalar(fm, "title") or stem,
        "actor": scalar(fm, "actor") or "",
        "scope": scalar(fm, "scope") or "",
        "steps": steps,
    })

if not plans:
    print("::error::no plans/*.md in the pinned corpus — nothing to report", file=sys.stderr)
    sys.exit(1)

# Each plan step must resolve to a known attack verdict — htpx CI guarantees the step id
# resolves to a red entry, so a miss here means the pin is behind the plans.
for p in plans:
    for s in p["steps"]:
        if s["id"] not in verdict:
            print("::error::plan %s step `%s` is not in the pinned corpus verdict — "
                  "is detections/htpx.pin behind the plans?" % (p["id"], s["id"]),
                  file=sys.stderr)
            sys.exit(1)

# status -> (short label for the step table, bucket key for the headline)
LABEL = {
    "closed":       "closed",
    "unproven":     "claimed, unproven",
    "no-detection": "no detection here",
    "hole":         "unpaired upstream",
}

def techcell(ts):
    ts = [t for t in ts.split(",") if t and t != "-"]
    return ", ".join("`%s`" % t for t in ts) if ts else "—"

# ── emit: list ────────────────────────────────────────────────────────────────
if emit == "list":
    for p in plans:
        for i, s in enumerate(p["steps"], 1):
            v = verdict[s["id"]]
            print("\t".join([p["id"], str(i), s["phase"], s["id"], v["status"]]))
    sys.exit(0)

# ── emit: markdown report ─────────────────────────────────────────────────────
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
w("# Emulation-plan detection packs — GENERATED by detections/emulation-plans.sh. DO NOT EDIT")
w("")
w("One section per **htpx emulation plan** — an ordered chain of red attacks mapped to a "
  "threat actor. Each step is traced round the purple loop: the attack, the ATT&CK "
  "technique, the detection it pairs with, and whether a rule here is **proven to fire** on "
  "it. This is the per-plan *detection pack*: run the actor's whole chain and see, step by "
  "step, where you would catch it and where you are blind.")
w("")
w("It invents no new verdict. The status of each step is read from "
  "[`PURPLE-LOOP.md`](PURPLE-LOOP.md)'s classification (`purple-loop.sh --list`), which is "
  "itself the drift-gated join of the pinned corpus, [`HTPX-COVERAGE.md`](HTPX-COVERAGE.md) "
  "and the validation manifests. The plans come from the same pinned corpus. Regenerate "
  "with `detections/emulation-plans.sh`; CI drift-gates it with `--check`.")
w("")
w("Corpus: `%s` at `%s` (%s), pinned in `detections/htpx.pin`."
  % (pin.get("repo", "?"), pin.get("sha", "?")[:12], pin.get("tag", "?")))
w("")
w("**Status** — `closed`: a detection here is proven to fire by a replay fixture. "
  "`claimed, unproven`: a detection exists but no fixture fires it yet. `no detection here`: "
  "the pair exists upstream but this repo implements no rule (out of scope by design — the "
  "cloud/SaaS slice has companion-only analytics and no replay plane). `unpaired upstream`: "
  "htpx ships the attack with no detection pair.")
w("")

# per-plan sections
for p in plans:
    buckets = {"closed": 0, "unproven": 0, "no-detection": 0, "hole": 0}
    for s in p["steps"]:
        buckets[verdict[s["id"]]["status"]] += 1
    total = len(p["steps"])
    w("## %s" % p["title"])
    w("")
    meta = []
    if p["actor"]:
        meta.append("**Actor:** %s" % p["actor"])
    if p["scope"]:
        meta.append("**Scope:** `%s`" % p["scope"])
    if meta:
        w("  ·  ".join(meta))
        w("")
    # headline
    parts = ["**%d of %d steps closed end-to-end**" % (buckets["closed"], total)]
    if buckets["unproven"]:
        parts.append("%d claimed but unproven" % buckets["unproven"])
    if buckets["no-detection"]:
        parts.append("%d blind here (by design)" % buckets["no-detection"])
    if buckets["hole"]:
        parts.append("%d unpaired upstream" % buckets["hole"])
    w(" · ".join(parts) + ".")
    w("")
    w("| # | Phase | Attack step | ATT&CK | Paired detection | Status |")
    w("| - | ----- | ----------- | ------ | ---------------- | ------ |")
    for i, s in enumerate(p["steps"], 1):
        v = verdict[s["id"]]
        pair = v["pair"] if v["pair"] and v["pair"] != "-" else "—"
        paircell = ("`%s`" % pair) if pair != "—" else "—"
        w("| %d | %s | `%s` | %s | %s | %s |"
          % (i, s["phase"] or "—", s["id"], techcell(v["techs"]), paircell,
             LABEL.get(v["status"], v["status"])))
    w("")

sys.stdout.write("\n".join(L) + "\n")
PY
}

case "$MODE" in
list)
  join list
  ;;
check)
  new="$(join generate)" || exit 1
  if ! diff -u "$OUT" <(printf '%s\n' "$new") >/dev/null 2>&1; then
    echo "emulation-plans: $OUT is stale — regenerate with detections/emulation-plans.sh" >&2
    diff -u "$OUT" <(printf '%s\n' "$new") >&2 || true
    exit 1
  fi
  echo "emulation-plans: EMULATION-PLANS.md is up to date"
  ;;
generate)
  new="$(join generate)" || exit 1
  printf '%s\n' "$new" >"$OUT"
  echo "emulation-plans: wrote $OUT"
  ;;
esac
