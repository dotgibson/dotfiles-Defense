#!/usr/bin/env bash
# core/maint/dotfiles-maint.sh — the daily "update everything (that's safe)" runner.
# ──────────────────────────────────────────────────────────────────────────────
# Invoked by a scheduler (systemd user timer / launchd / cron) at a fixed time —
# install it with `maint-install` (see core/zsh/55-maint.zsh). Designed to run
# UNATTENDED and NON-INTERACTIVE: every step is guarded, time-limited, and failure
# of one step never aborts the rest. Updates the USER-SPACE stack (brew, plugin
# managers, editor) automatically — those are low-risk. SYSTEM packages are only
# *checked* (the shell nudge cache is refreshed); applying them stays manual via
# `up`, unless you explicitly opt in AND this box's OS repo declares that unattended
# upgrades are sane for it (Arch, Gentoo and Kali declare no MAINT_UNATTENDED_UPGRADE).
#
# `maint-install --auto` is that opt-in, kept in ~/.config/dotfiles/auto-update. With it, every
# run (the scheduled one and `maint-run`) first installs a newer dotfiles release if there is
# one (dotfiles-release.sh), then does everything below, system packages included.
#
# Env knobs (set in the scheduler unit or your shell before a manual run):
#   MAINT_RELEASE=0          # 1 = first install a newer dotfiles release (1 under --auto)
#   MAINT_SYSTEM_UPGRADE=0   # 1 = also apply system pkgs, where the OS repo declares it
#                            #     (1 under --auto)
#   ZPLUGINDIR=~/.local/share/zsh/plugins
#   MAINT_NVIM_TIMEOUT=600    MAINT_BREW_TIMEOUT=900    MAINT_TS_TIMEOUT=300
#   MAINT_MASON_TIMEOUT=2700 # seconds upgrading Mason's tools may block, all together
#   MAINT_RUSTUP_TIMEOUT=600 # seconds `rustup update` may block
#   MAINT_MISE_TIMEOUT=2700  # seconds EACH mise step may block (source builds — see below)
#   MAINT_GIT_TIMEOUT=300    # seconds EACH zsh-plugin git fetch/pull may block
#   MAINT_TPM_TIMEOUT=600    # seconds EACH tmux-plugin (TPM) step may block
#   MAINT_ENABLED=1          # 0 = no-op (e.g. drop a guard on a Kali engagement box)
# ──────────────────────────────────────────────────────────────────────────────

# Fail on unset vars and broken pipes. `-e` is deliberately omitted: an unattended
# runner must let one failed step continue to the next (step() handles per-step rc),
# but nounset catches typo'd env knobs and pipefail surfaces mid-pipe failures.
set -uo pipefail

# A scheduler hands us a minimal environment: validate HOME first, then build a sane
# PATH — append any inherited PATH only when it's set, so a stripped cron/systemd env
# (which may omit PATH entirely) doesn't trip nounset before we've built one.
export HOME="${HOME:?}"
# ${CARGO_HOME:-$HOME/.cargo}/bin is where rustup drops the `rustup`/`cargo` shims
# (mise's rust backend installs rustup there too). A scheduler's minimal PATH omits
# it, so without this the `have rustup` guard below is false and the rust step
# silently skips — the exact unattended case it exists to cover. `:-` default keeps
# it nounset-safe when CARGO_HOME is unset.
# NO OS-specific prefix belongs here: this file is portable Core, vendored into every
# OS repo. The scheduler unit written by `maint-install` bakes in the LIVE PATH of the
# shell that installed it (zsh/55-maint.zsh), which is where a Homebrew/pkgsrc/Nix
# prefix legitimately enters — supplied by the OS, not hardcoded by Core. What remains
# below is only the POSIX floor for a hand-wired scheduler that supplies no PATH at all.
# ORDER IS LOAD-BEARING: intentional prepends, then the CAPTURED PATH, then the floor.
# The captured PATH must outrank the floor — an Apple-Silicon shell puts the Homebrew bin
# ahead of a legacy /usr/local/bin, and appending it last would silently run the legacy
# brew instead. The floor is a last resort for a hand-wired scheduler, not a preference.
export PATH="$HOME/.local/bin:${CARGO_HOME:-$HOME/.cargo}/bin${PATH:+:$PATH}:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
: "${XDG_CACHE_HOME:=$HOME/.cache}"
# CONFIG too, as of #665: the capability declaration lives under it, and an unset
# XDG_CONFIG_HOME would otherwise resolve the file to a bare `/zsh/os.capabilities` —
# unreadable, so the runner would silently behave as though the box declared nothing.
: "${XDG_CONFIG_HOME:=$HOME/.config}"
: "${XDG_STATE_HOME:=$HOME/.local/state}"
: "${XDG_DATA_HOME:=$HOME/.local/share}"
# v4: plugins are DATA (under $XDG_DATA_HOME), no longer in the $ZDOTDIR config tree.
: "${ZPLUGINDIR:=${XDG_DATA_HOME}/zsh/plugins}"
: "${MAINT_ENABLED:=1}"
# The operator's standing opt-in. The file's presence is the switch; an explicit env knob wins.
_auto=0
[[ -f "$XDG_CONFIG_HOME/dotfiles/auto-update" ]] && _auto=1
: "${MAINT_RELEASE:=$_auto}"
: "${MAINT_SYSTEM_UPGRADE:=$_auto}"
: "${MAINT_NVIM_TIMEOUT:=600}"
: "${MAINT_TS_TIMEOUT:=300}" # seconds the headless TS parser update may block (see below)
: "${MAINT_MASON_TIMEOUT:=2700}" # several tools can be due at once, and some compile
: "${MAINT_BREW_TIMEOUT:=900}"
# Deliberately the largest knob here, because a mise step is the one that COMPILES.
# On musl (Alpine) mise defaults `all_compile` to true — every precompiled runtime it
# would otherwise fetch is glibc-linked — so node/python/ruby are built from source on
# every version bump, and node alone is tens of minutes. 2700s is sized for that build, not
# for a download: a cold node 24 build on a 32-core musl box was still in V8 past 21 minutes,
# so 1800 left too little headroom on a slower or busier machine — and a ceiling that trips
# on the healthy path would turn every LTS bump into a logged failure. Applies PER STEP,
# matching MAINT_BREW_TIMEOUT's shape.
: "${MAINT_MISE_TIMEOUT:=2700}"
# The upgradable-count probe below refreshes package metadata over the network. It is a
# nudge, not a transaction — a slow mirror must cost us an accurate number, never the run.
: "${MAINT_PKGCOUNT_TIMEOUT:=180}"
# The zsh-plugin loop's fetch/pull and TPM's per-plugin clones are the runner's remaining
# network calls, and until #899 they were the only ones with NO ceiling at all — a stalled
# remote held the whole run for as long as it cared to. Sized as downloads, not builds: a
# shallow single-commit fetch and a handful of small plugin repos.
: "${MAINT_GIT_TIMEOUT:=300}"
: "${MAINT_TPM_TIMEOUT:=600}"

# NO GIT INVOCATION IN THIS RUNNER MAY ASK A QUESTION (#899, out of #820).
# step()'s `</dev/null` is the runner's answer to a prompting step, and for dnf or ssh it is
# the right one. It does NOT cover git: git asks for credentials on `/dev/tty`, not stdin, so
# an EOF on stdin leaves the prompt — and the block — exactly where it was. `maint-run` from a
# terminal is precisely where a controlling tty exists to be blocked on. The variable that
# actually answers is this one, and it is set for the whole runner rather than per call site
# because the git calls are not all ours: TPM shells out to git for every plugin it clones.
#
# Under a scheduler there is no controlling tty and git already fails fast, so this changes
# nothing there — it exists for the foreground run, which is the case that hangs.
#
# NOT COVERED, and left honest rather than half-fixed: a plugin on an SSH remote whose key
# needs a passphrase. That prompt is ssh's, not git's, and GIT_TERMINAL_PROMPT does not reach
# it. The MAINT_GIT_TIMEOUT ceiling below bounds it — a wait, then a logged ✗ — which is the
# same treatment every other network call in this file gets.
export GIT_TERMINAL_PROMPT=0
# Log rotation bound (B6): trim to MAINT_LOG_KEEP lines once the log passes
# MAINT_LOG_MAX, so an append-only daily log can't grow without limit. Configurable so
# a noisy box can keep more history (or a tiny one less); KEEP < MAX or trimming churns.
: "${MAINT_LOG_MAX:=800}"
: "${MAINT_LOG_KEEP:=600}"

[[ "$MAINT_ENABLED" == 1 ]] || exit 0

LOG_DIR="$XDG_STATE_HOME/dotfiles-maint"
LOG="$LOG_DIR/maint.log"
LOCK="${XDG_RUNTIME_DIR:-/tmp}/dotfiles-maint.lock"
mkdir -p "$LOG_DIR"

# ── single-instance lock (mkdir is atomic) ───────────────────────────────────
# A run that has just installed a new release restarts as the new version of this file while
# still holding the lock it took (the release step below), so it must not try to take it twice.
if [[ "${MAINT_RESTARTED:-0}" != 1 ]] && ! mkdir "$LOCK" 2>/dev/null; then
  echo "$(date '+%F %T')  another run holds the lock ($LOCK) — exiting" >>"$LOG"
  exit 0
fi
trap 'rmdir "$LOCK" 2>/dev/null' EXIT

# ── keep the log from growing forever (B6: trim to KEEP once past MAX) ─────────
if [[ -f "$LOG" ]] && [[ "$(wc -l <"$LOG" 2>/dev/null || echo 0)" -gt "$MAINT_LOG_MAX" ]]; then
  # script scope, not a function — `local` is illegal here and prints an error.
  tmp="$(mktemp "${LOG}.XXXXXX")" && tail -n "$MAINT_LOG_KEEP" "$LOG" >"$tmp" && mv "$tmp" "$LOG"
fi

# A RECORD'S POSITION MUST NOT DEPEND ON THE PREVIOUS WRITER (#919).
# `echo` emits a trailing newline but no LEADING one, so a record only began on a fresh line
# if whatever wrote last happened to end with one — and step() pipes each command's RAW
# output into $LOG (through `tee` on the tty arm, `>>` on the scheduled one), neither of
# which can promise that. A step ending without a newline therefore swallowed the front of
# the next record: `Successfully updated 1 registry.2026-09-07 12:17:26  ✓ neovim: …` was
# observed on a live box. Harmless for a ✓; for a ✗ it moves the ONLY record that anything
# failed out of column 0, where a timestamp-anchored scan and an operator's eye both miss it.
# step() deliberately continues past a failure and the process still exits 0, so that log
# line is the whole error contract.
#
# FIXED HERE RATHER THAN IN step(), because step() is not the only writer — the mise bump
# probe and the zsh-plugin loop also append to $LOG — and log() is the one place every
# record passes through.
#
# THE NEWLINE GOES TO THE FILE ONLY, never to stdout. What is known here is the FILE's last
# byte; the terminal's column is not knowable and the two are not in sync — at the start of a
# run the log may end mid-line from a PREVIOUS run while the terminal is fresh, and emitting
# to both would print a spurious blank line every time.
#
# `$(…)` strips trailing newlines, so a last byte that IS a newline yields the empty string
# and a last byte that is not yields itself: the test needs no `wc -l`, whose leading-space
# output differs between GNU and BSD anyway.
log() {
  [ -s "$LOG" ] && [ -n "$(tail -c1 "$LOG" 2>/dev/null)" ] && printf '\n' >>"$LOG"
  echo "$(date '+%F %T')  $*" | tee -a "$LOG"
}
have() { command -v "$1" >/dev/null 2>&1; }

# portable timeout (GNU `timeout` / macOS `gtimeout`; else run unbounded)
# FreeBSD's own `timeout` waits for every process the command left running, not only the
# command, so a tmux server started by a TPM step held it until the limit. `--foreground`
# is its way to wait for the command alone.
_to() {
  local secs="$1"
  shift
  if [[ "$OSTYPE" == freebsd* ]] && have timeout; then
    timeout --foreground "$secs" "$@"
  elif have timeout; then
    timeout "$secs" "$@"
  elif have gtimeout; then
    gtimeout "$secs" "$@"
  else "$@"; fi
}

# ── the OS layer's capability declaration, read from bash ────────────────────
# The same file zsh/02-capabilities.zsh reads, read the same way: EXTRACTED, never sourced.
# That is the whole reason #663 chose flat KEY=value over a shell fragment — sourcing a
# per-repo file into a privileged unattended runner is a code-execution surface, and this
# runner is the one process in the system that may call `sudo -n`. Extraction cannot
# execute anything.
#
# Parsed once into a pair of parallel arrays rather than re-sed'ing per lookup: bash 3.2 is
# the floor here (macOS ships it, and audit-core.sh holds every gate to it), so there are no
# associative arrays to reach for.
#
# Deliberately the same strictness as the zsh reader: a line must be KEY=value with KEY
# matching [A-Z][A-Z0-9_]*, and anything else is skipped in SILENCE. The audit is what
# reports a malformed declaration (scripts/check-capabilities.sh); an unattended runner's
# job is to not be confused by one at 3am.
CAP_FILE="${CORE_CAPABILITIES_FILE:-${ZSH_CFG:-$XDG_CONFIG_HOME/zsh}/os.capabilities}"
CAP_KEYS="" CAP_VALS=""
if [[ -r "$CAP_FILE" ]]; then
  while IFS= read -r _cl || [[ -n "$_cl" ]]; do
    case "$_cl" in
    [A-Z]*=*) ;;
    *) continue ;;
    esac
    _ck="${_cl%%=*}"
    case "$_ck" in *[!A-Z0-9_]*) continue ;; esac
    _cv="${_cl#*=}"
    # Trim trailing whitespace only, exactly as the zsh reader does — a leading space is
    # part of a command prefix and the author's business; a trailing one is always an
    # accident, and the two readers must not disagree about the same file.
    while [[ "$_cv" == *[[:space:]] ]]; do _cv="${_cv%?}"; done
    CAP_KEYS="$CAP_KEYS $_ck"
    CAP_VALS="$CAP_VALS$_ck	$_cv
"
  done <"$CAP_FILE"
  unset _cl _ck _cv
fi

# cap_declared — does this box have a declaration AT ALL? The all-or-nothing test, and the
# same rule `up` applies: a declaration is authoritative, so an OMITTED optional key means
# what its absence says (refuse, never, none) rather than falling through to a Core default
# for whatever manager happens to be installed.
cap_declared() { [[ -n "$CAP_KEYS" ]]; }

# cap <key> — the declared value, empty when absent. NO PIPE, for the reason audit-core.sh
# §5d gates against: under `set -o pipefail` an awk that exits on its match makes the
# producer take EPIPE and the pipeline report failure on the SUCCESS path. A read loop has
# neither the hazard nor a fork.
cap() {
  local _k _v
  while IFS='	' read -r _k _v; do
    if [[ "$_k" == "$1" ]]; then printf '%s' "$_v"; return 0; fi
  done <<EOF
$CAP_VALS
EOF
  return 1
}

# _pkgcount_decl <secs> <ere> <field> <fs> <cmd...> — THE counter, and since #763 the only
# one. It counts matching lines from a network-touching package probe while distinguishing
# "0 upgradable" from "we never got an answer", and the archive's output shape arrives as
# DATA (an ERE, a field index, a separator) rather than as a hand-written pattern per
# manager. It had a twin, `_pkgcount`, feeding a seven-arm `have brew / checkupdates /
# pacman / dnf / zypper / apt-get / apk` ladder for a box with no declaration; that ladder
# went with the rest of the fallbacks and took its counter with it.
#
# WHY THE -1 SENTINEL EXISTS. A bare `count=$(_to … <mgr> | grep -c …)` cannot make the
# distinction: when timeout SIGTERMs a stalled manager there is no output, `grep -c` prints
# 0, and grep's non-zero status — the pipeline's, since grep is the last stage — is discarded
# by the assignment. So the sentinel would be bypassed on the exact failure the timeout
# exists to survive (a mirror that accepts the connection and then stalls), and the daily log
# would assert the box is up to date when nothing was measured.
#
# CAPTURE FIRST, THEN GATE ON HOW THE PROBE DIED — deliberately not on the manager's own
# status, which these archives overload to MEAN things (see PKG_COUNT_EXIT_TRUSTED below).
# Two shapes count as "no answer", because `timeout` does not report one way everywhere:
#   · 124 — GNU coreutils (and macOS gtimeout) on expiry.
#   · >=128 — killed by a signal (128+n). BUSYBOX timeout reports its SIGTERM this way, as
#     143, NOT as 124; Alpine's audit caught exactly that, having reported a stalled manager
#     as 0 upgradable with the 124-only test. 137 is the same story if it escalates to KILL.
# The >=128 arm is safe to be broad: no package manager exits anywhere near there on its own
# (dnf tops out at 100, zypper ~107, apk 99), and a probe that any signal cut short genuinely
# did not answer, whoever sent it.
#
# When neither timeout nor gtimeout is installed _to runs the command bare; nothing can then
# expire, and only a real signal reaches the >=128 arm — which is still the honest answer.
_pkgcount_decl() {
  local secs="$1" pat="$2" field="$3" fs="$4" out rc
  shift 4
  out="$(_to "$secs" "$@" 2>/dev/null)"
  rc=$?
  if ((rc == 124 || rc >= 128)); then
    echo -1
    return 0
  fi
  # PKG_COUNT_EXIT_TRUSTED: most archives overload this status (dnf exits 100 when updates
  # EXIST; pacman -Qu and checkupdates exit non-zero when there are NONE), so it is ignored
  # unless the declaration says it means what it says. Gentoo declares it — an emerge
  # --pretend that cannot resolve must read as unknown, never as "nothing to do".
  if [[ -n "$(cap PKG_COUNT_EXIT_TRUSTED)" ]] && ((rc != 0)); then
    echo -1
    return 0
  fi
  if [[ -n "$fs" ]]; then
    printf '%s\n' "$out" | awk -F"$fs" -v m="$pat" -v f="$field" \
      '$0 ~ m { v = $f; gsub(/^[ \t]+|[ \t]+$/, "", v); if (v != "") print v }' | grep -c .
  else
    printf '%s\n' "$out" | awk -v m="$pat" -v f="$field" \
      '$0 ~ m { v = $f; gsub(/^[ \t]+|[ \t]+$/, "", v); if (v != "") print v }' | grep -c .
  fi
}

# _pkg_apply_pending_write — the STAGED question, asked once per run, AFTER the optional
# apply below (docs/archive/NON-MUTABLE-HOST-PROPOSAL.md §4.2, #1049). On an atomic (bootc) or
# transactional (MicroOS) host an upgrade does not apply, it STAGES, and PKG_APPLY (a reboot)
# makes it live; PKG_APPLY_PENDING (+ _EXIT, default 0) is the declared verb that says
# whether one is waiting. The verdict goes into the nudge cache as a THIRD line
# (`staged` / `idle`) with the kernel's boot id as a FOURTH — the same four lines
# zsh/60-update.zsh's _pkgup_refresh writes, for the same reason: the nudge renders a cached
# `staged` only while its boot id is the running one, so a reboot silences it at the next
# shell rather than at the next run. Undeclared (the nine mutable repos, NixOS) writes
# nothing and the cache keeps its two lines exactly.
#
# ASKED AFTER THE APPLY, deliberately: the unattended `rpm-ostree upgrade` above is what
# stages, and a verdict taken before it would say `idle` over the deployment it just queued.
# Bounded and gated like _pkgcount_decl (124 / >=128 = no answer): a stalled probe must not
# assert idle, so it leaves the two-line cache alone and logs UNAVAILABLE.
_pkg_apply_pending_write() {
  local _ap _want _rc _verdict _boot _c _e
  _ap="$(cap PKG_APPLY_PENDING)"
  [[ -n "$_ap" ]] || return 0
  _want="$(cap PKG_APPLY_PENDING_EXIT)"
  : "${_want:=0}"
  # shellcheck disable=SC2086  # deliberate word-split: the declared value is a command
  _to "$MAINT_PKGCOUNT_TIMEOUT" $_ap >/dev/null 2>&1 </dev/null
  _rc=$?
  if ((_rc == 124 || _rc >= 128)); then
    log "system packages: staged-state probe UNAVAILABLE (rc=${_rc} — the probe exceeded ${MAINT_PKGCOUNT_TIMEOUT}s) — nudge keeps the last verdict"
    return 0
  fi
  if [[ "$_rc" == "$_want" ]]; then _verdict=staged; else _verdict=idle; fi
  _boot=""
  [[ -r /proc/sys/kernel/random/boot_id ]] && read -r _boot </proc/sys/kernel/random/boot_id
  # Keep the count and epoch the chain above wrote; only lines 3–4 are this function's.
  _c=-1 _e=""
  { read -r _c && read -r _e; } <"$PKG_CACHE" 2>/dev/null
  printf '%s\n%s\n%s\n%s\n' "${_c:--1}" "${_e:-$(date +%s)}" "$_verdict" "$_boot" >"$PKG_CACHE"
  if [[ "$_verdict" == staged ]]; then
    log "system packages: update STAGED — reboot to apply (never run by this runner): $(cap PKG_APPLY)"
  else
    log "system packages: nothing staged (cache refreshed)"
  fi
}

# _priv_decl <word...> — rewrite a declared verb's privilege prefix for UNATTENDED use.
# A declaration says `sudo dnf upgrade`, naming the intent; this runner needs `sudo -n`, so
# a verb that would stop at a password prompt fails fast and is logged rather than blocking
# the daily run forever. `doas` takes -n for the same purpose. A verb with no prefix (brew)
# is emitted unchanged — Homebrew must never be privileged.
# Sets PRIV_ARGV rather than echoing, so the caller passes a real argument vector to step()
# instead of re-splitting a string — the difference between a command and a rumour about one.
PRIV_ARGV=()
_priv_decl() {
  case "${1:-}" in
  sudo)
    shift
    PRIV_ARGV=(sudo -n "$@")
    ;;
  doas)
    shift
    PRIV_ARGV=(doas -n "$@")
    ;;
  *) PRIV_ARGV=("$@") ;;
  esac
}

# run a labeled step, capture rc, never abort the script
#
# </dev/null is load-bearing, not tidiness. This runner is unattended by design, but it
# inherits whatever stdin it was started with — a terminal, when invoked via `maint-run`.
# Every step's output goes to $LOG, so a step that decides to PROMPT (dnf asking to import
# a repo signing key, git asking for credentials on an expired token, ssh asking to trust a
# host key, tpm's per-plugin clones) writes the question to the log where nobody sees it and
# then blocks on the tty forever. The run appears to stop dead after the last ✓ with no
# error — the exact shape of dotfiles-Fedora's "maint-run never completes". Handing every
# step an EOF turns each of those into a fast, logged failure that the ✗ path reports and
# continues past, which is the behaviour this runner already promises.
#
# A FOREGROUND run (maint-run) MIRRORS each step's output to the terminal; the scheduled run
# has no tty and keeps writing to $LOG alone, so the unattended job behaves exactly as before.
# The tty arm is not a nicety. Without it `maint-run` prints "▶ mise upgrade" and then shows
# NOTHING until the step ends — and on musl mise compiles node/python/ruby from source
# (`all_compile` is ITS default there, every prebuilt runtime being glibc-linked), so that is a
# dead terminal for TENS OF MINUTES against a MAINT_MISE_TIMEOUT ceiling of 45 of them PER STEP.
# An operator cannot distinguish that from a wedged run, so they interrupt it; mise throws the
# partial build away, nothing is installed, and the NEXT run starts the same compile over. The
# invisibility is the defect, and the interrupt is only its symptom — dotfiles-Alpine sat in
# exactly that loop, re-building node 24.20.0 from scratch every day and never finishing it.
step() {
  local label="$1" rc
  shift
  log "▶ ${label}"
  # stdout is a PIPE in the tty arm and a FILE in the other — never a terminal in either. So a
  # step that colourizes on `isatty` still sees false and the log keeps the same clean text it
  # always had; mirroring buys visibility without inviting escape sequences into $LOG.
  if [[ -t 1 ]]; then
    # THE TTY ARM COUPLES THIS STEP TO ANYTHING HOLDING ITS STDOUT (#899, out of #820).
    # `>>"$LOG"` in the other arm returns the moment the command does. A pipe does not: `tee`
    # sees EOF only when EVERY writer has closed it, so a step that leaves a background
    # process inheriting stdout — a tmux server, a daemon a package manager restarts — keeps
    # tee, and therefore `maint-run`, blocked after the step's own work is finished. It is
    # foreground-only; the scheduled run takes the else arm and never enters this shape, which
    # is a poor trade: the tty arm exists to make the interactive run LESS likely to look
    # wedged. Every step that could plausibly do it is `_to`-wrapped, so the coupling costs a
    # bounded wait and a logged ✗ rather than a run that never returns. That is a ceiling, not
    # a cure — the cure is a redesign of the mirror, and nobody has reproduced a specific step
    # leaking the fd to justify one.
    "$@" </dev/null 2>&1 | tee -a "$LOG"
    # The COMMAND's status, never tee's. `pipefail` (set at the top) reports the LAST non-zero
    # stage, which would blame the step for a tee that died on a full disk; PIPESTATUS[0] names
    # the one status this line is about.
    rc=${PIPESTATUS[0]}
  else
    "$@" </dev/null >>"$LOG" 2>&1
    rc=$?
  fi
  if ((rc == 0)); then log "  ✓ ${label}"; else log "  ✗ ${label} (rc=${rc}) — continuing"; fi
}

# _mise_upgrade_installed — upgrade the runtimes this box HAS, never install the ones it lacks.
# A bare `mise upgrade` treats a declared-but-missing tool as outdated and INSTALLS it
# (measured on 2026.12.20: `upgrade --dry-run` says "Would install ruby@4.0.10" on a box with
# no ruby), and auto_install=false does not stop it. Installing is a separate decision in
# every OS repo. On Alpine it is guarded: bootstrap leaves the runtimes out unless asked,
# because ruby has no musl build and compiling it hangs a VM under ~2 GiB. The daily run
# walked straight past that guard and started the compile anyway.
#
# So name the installed tools. By NAME, not by requested version: `ruby 3.4` installed under a
# `ruby = "4.0"` request must still move to 4.0. An installed tool no config requests is a no-op.
#
# A runtime this box COMPILES is reported, not upgraded. `<tool>.compile = true` is how a box
# says so (Alpine's /etc/mise/config.toml, for ruby), and one ruby patch release there held
# maint-run for 20 of its 25 minutes, printing nothing, on a 1-CPU VM with 1 GiB of RAM.
_mise_upgrade_installed() {
  local _ls _name _rest _seen=" " _new
  local -a _tools=() _compiled=()
  if ! _ls="$(_to "$MAINT_MISE_TIMEOUT" mise ls --installed --no-header </dev/null 2>/dev/null)"; then
    log "  ✗ mise upgrade (could not list the installed runtimes) — continuing"
    return 0
  fi
  while read -r _name _rest; do
    [[ -n "$_name" && "$_seen" != *" $_name "* ]] || continue
    _seen+="$_name "
    # An unset key, and a tool with no such setting, both exit non-zero with nothing on stdout.
    if [[ "$(_to 30 mise settings get "$_name.compile" </dev/null 2>/dev/null)" == true ]]; then
      _compiled+=("$_name")
    else
      _tools+=("$_name")
    fi
  done <<<"$_ls"
  if ((${#_tools[@]} + ${#_compiled[@]} == 0)); then
    log "mise: no runtimes installed — nothing to upgrade (install them with: mise install)"
    return 0
  fi
  # Each count is tested before its array is expanded: bash 3.2 calls an empty one unbound.
  if ((${#_tools[@]})); then
    step "mise upgrade" _to "$MAINT_MISE_TIMEOUT" mise upgrade --yes "${_tools[@]}"
  fi
  ((${#_compiled[@]})) || return 0
  for _name in "${_compiled[@]}"; do
    if ! _new="$(_to "$MAINT_MISE_TIMEOUT" mise outdated --no-header "$_name" </dev/null 2>/dev/null)"; then
      log "mise: ${_name} update check UNAVAILABLE — it compiles from source here, so this run never upgrades it"
    elif [[ -n "$_new" ]]; then
      log "mise: ${_name} has an update, NOT applied: it compiles from source here and can take 20+ minutes. When you have the time: mise upgrade ${_name}"
      printf '%s\n' "$_new" | tee -a "$LOG"
    fi
  done
}

_here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── the dotfiles themselves: install a newer release, if there is one ─────────
# FIRST, so the rest of the run is the new release's. DOTFILES_OFFLINE is the engagement-box
# switch the editor already honours; a box that sets it stays on the release it has.
#
# It is exported by a zsh startup file, and no scheduler reads those: systemd, cron and launchd
# all start this with it unset. So where it is unset, ask the shell that sets it. A shell that
# does not answer counts as not offline, which is what unset always meant. A login shell, so
# that .zprofile and .zlogin count too, and answering on fd 3, so nothing those files print is
# taken for the answer.
_ask_offline() {
  local _own=() _ans
  if [[ -n "${DOTFILES_OFFLINE+x}" ]] || ! have zsh; then return 0; fi
  have setsid && _own=(setsid)
  # shellcheck disable=SC2016  # for that shell to expand, not this one
  _ans="$(DOTFILES_NO_AUTOTMUX=1 _to 60 ${_own[@]+"${_own[@]}"} \
    zsh -l -i -c 'print -r -u3 -- "${DOTFILES_OFFLINE:-0}"' 3>&1 </dev/null >/dev/null 2>&1)"
  [[ "$_ans" != 1 ]] || export DOTFILES_OFFLINE=1
}
if [[ "${MAINT_RESTARTED:-0}" != 1 ]]; then
  log "═══════════ dotfiles-maint start ($(uname -s) $(hostname 2>/dev/null)) ═══════════"
fi
# After a restart too: the runner that restarted this one may be older than the question.
_ask_offline
[[ "${DOTFILES_OFFLINE:-0}" != 1 ]] || log "DOTFILES_OFFLINE is set: no dotfiles release and no Mason upgrades"
if [[ "${MAINT_RESTARTED:-0}" != 1 ]]; then
  if [[ "$MAINT_RELEASE" == 1 && "${DOTFILES_OFFLINE:-0}" != 1 ]]; then
    # No _to here: the script bounds each of its own steps, and killing it between the move
    # and the relink would leave the box half updated.
    step "dotfiles: newest release" bash "$_here/dotfiles-release.sh" update
    if [[ -f "$LOG_DIR/release-changed" && -f "$_here/dotfiles-maint.sh" ]]; then
      rm -f "$LOG_DIR/release-changed"
      log "restarting as the new release's dotfiles-maint.sh"
      # exec keeps this process and skips the EXIT trap, so the lock stays held.
      MAINT_RESTARTED=1 exec bash "$_here/dotfiles-maint.sh"
    fi
  fi
fi
unset MAINT_RESTARTED

# ── Homebrew ──────────────────────────────────────────────────────────────────
# `have brew` is the whole test. The two Homebrew prefixes this used to probe by
# absolute path were the last OS-specific literals in portable Core; the scheduler unit
# now carries the installing shell's PATH, so a box with brew resolves it here without
# Core naming a prefix. A unit written before that change carries no PATH — re-run
# `maint-install` once to refresh it (maint-status reports when that is pending).
if have brew; then
  step "brew update" _to "$MAINT_BREW_TIMEOUT" brew update
  step "brew upgrade" _to "$MAINT_BREW_TIMEOUT" brew upgrade
  step "brew cleanup" _to "$MAINT_BREW_TIMEOUT" brew cleanup -s
fi

# ── mise (runtime/tool versions per your config) ──────────────────────────────
if have mise; then
  step "mise plugins update" _to "$MAINT_MISE_TIMEOUT" mise plugins update
  _mise_upgrade_installed
  # `mise upgrade` keeps each tool current WITHIN its configured constraint
  # (python="3.12" tracks 3.12.x) but never crosses a pin — moving 3.12→3.13 is a
  # deliberate call (breakage risk for pinned tooling), so it stays manual. Surface
  # the cross-pin bumps that are available so they don't go unnoticed: `--bump`
  # compares against the latest version BEYOND the pin (plain `outdated` only shows
  # within-constraint staleness, which the upgrade just cleared). Report-only, like
  # the `up` nudge for system packages below — apply with `mise up --bump <tool>`.
  #
  # Bounded and rc-gated for the reason _pkgcount_decl documents at length: this probe hits the
  # network to resolve "latest beyond the pin", and a registry that accepts the connection
  # and then stalls yields EMPTY output. A bare `[[ -n "$bump" ]]` reads that emptiness as
  # the happy path and logs "all runtimes current" — asserting a fact nothing measured.
  #
  # The GATE HERE IS STRICTER THAN _pkgcount_decl's, and deliberately so — do not "fix" the
  # inconsistency. _pkgcount_decl cannot test `rc != 0` by default because the managers it
  # wraps OVERLOAD exit status to mean things: `dnf check-update` exits 100 when updates
  # EXIST, `pacman -Qu` and `checkupdates` exit non-zero when there are NONE, so a general
  # non-zero gate would report "unknown" on their healthy path. (PKG_COUNT_EXIT_TRUSTED is
  # how an archive opts INTO that gate; Gentoo is the only one that does.) That forced it
  # down to testing only how the probe DIED (124 = GNU or gtimeout expiry; >=128 = killed by
  # a signal, which is how busybox timeout reports its own SIGTERM as 143), leaving a fast
  # hard failure to fall through as "0 upgradable".
  #
  # `mise outdated` overloads nothing: 0 whether or not bumps exist, non-zero only on a real
  # failure. So ANY non-zero is honestly "we did not get an answer" — a stall, a 500 from the
  # registry, a mise that died on a broken config — and all of them belong in the same third
  # state rather than masquerading as good news. rc is logged so the daily log can tell them
  # apart after the fact (124/143 = the timeout fired; anything else = mise itself failed).
  # </dev/null for the reason step() states at length: this probe is NOT a step() call, so it
  # inherits the caller's stdin. Under `maint-run` that is a terminal, while its stderr goes to
  # /dev/null — so a mise that decides to PROMPT here (an untrusted config path, a credential)
  # asks a question NOBODY CAN SEE and blocks on the tty until MAINT_MISE_TIMEOUT expires. EOF
  # turns that into the fast rc!=0 the gate below reports. It is the only site where the
  # question is invisible as well as blocking, since its stderr is discarded too.
  #
  # This used to claim it was "the one command in the run that inherits the caller's stdin".
  # It never was (#899): the zsh-plugin loop below is not a step() call either, and its git
  # calls put stdout AND stderr into $LOG — invisible and blocking, the shape this file names
  # as its worst. They are answered by GIT_TERMINAL_PROMPT and a ceiling rather than by an
  # EOF, for the reason given where that export is set; the count here was simply wrong.
  bump="$(_to "$MAINT_MISE_TIMEOUT" mise outdated --bump --no-header </dev/null 2>/dev/null)"
  bump_rc=$?
  if ((bump_rc != 0)); then
    log "mise: bump check UNAVAILABLE (rc=${bump_rc} — mise failed, or the probe exceeded ${MAINT_MISE_TIMEOUT}s) — nudge stays silent"
  elif [[ -n "$bump" ]]; then
    log "mise: bumps available beyond your pins (apply manually: mise up --bump <tool>):"
    printf '%s\n' "$bump" | tee -a "$LOG"
  else
    log "mise: all runtimes current within their pins (no cross-pin bumps available)"
  fi
fi

# ── rust toolchains (mise delegates rolling channels to rustup) ───────────────
# mise's rust support doesn't install a standalone toolchain — it sets
# RUSTUP_TOOLCHAIN and hands off to rustup. So a rolling channel (stable/beta/
# nightly, as in mise/config.toml's `rust = "stable"`) is ALWAYS "satisfied" from
# mise's view: `mise upgrade` above is a no-op for it and never advances the
# toolchain. Moving stable forward (1.88 → 1.89 …) is rustup's job, so do it here
# — otherwise rust silently falls behind until someone runs `rustup update` by
# hand. Guarded on `have rustup`: no-op on boxes where the package manager owns
# rust (the distro note in mise/config.toml) and rustup isn't installed.
if have rustup; then
  step "rustup update" _to "${MAINT_RUSTUP_TIMEOUT:-600}" rustup update
fi

# ── zsh plugins (mirrors your zplugin-update) ─────────────────────────────────
# Pin-aware, keyed off the CONFIG, not the on-disk checkout state. plugins.zsh pins
# each plugin to a commit in ZPLUGIN_PINS; the intent is that a pinned plugin is held
# AT its pin and never floats. An earlier version used "is HEAD detached?" as the
# proxy for "is it pinned?" — but those diverge: a plugin cloned BEFORE pinning was
# introduced (or by the old floating `--depth=1` path) sits on a branch even though
# it IS pinned in config, so it was wrongly treated as unpinned and `pull --ff-only`'d
# every run — floating it off its pin, and logging a false "pull failed" for any whose
# branch can't fast-forward (upstream rebased / shallow clone). So decide by pin
# MEMBERSHIP instead: for a pinned plugin, re-assert the recorded SHA (fetch + detach,
# exactly like zplugin-update) so a branch checkout is reconciled back onto its pin and
# a rolled pin is actually applied here; only genuinely unpinned plugins fast-forward.
# Pins are read from plugins.zsh (the sourced Core module in $ZDOTDIR) with the same
# grep update-plugins.sh uses — no bash-4 assoc array, so this stays macOS bash-3.2 safe.
PLUGINS_ZSH="${ZDOTDIR:-$HOME/.config/zsh}/45-plugins.zsh"
# _pin_for <plugin-dir-name> → prints the 40-hex pin for owner/<name>, or nothing.
# The trailing whitespace+sha in the pattern anchors the match to a full pin row, so a
# name can't partial-match a longer sibling slug.
_pin_for() {
  [[ -f "$PLUGINS_ZSH" ]] || return 0
  grep -oE "[A-Za-z0-9_.-]+/$1[[:space:]]+[0-9a-f]{40}" "$PLUGINS_ZSH" 2>/dev/null |
    awk 'NR==1{print $2}'
}
if [[ -d "$ZPLUGINDIR" ]]; then
  log "▶ zsh plugins ($ZPLUGINDIR)"
  [[ -f "$PLUGINS_ZSH" ]] || log "  – $PLUGINS_ZSH not found — cannot read pins; unpinned fast-forward only"
  for d in "$ZPLUGINDIR"/*/; do
    [[ -d "$d/.git" ]] || continue
    name="$(basename "$d")"
    pin="$(_pin_for "$name")"
    if [[ -n "$pin" ]]; then
      # Pinned: hold at the recorded SHA. Already there → no network, just note it.
      # Otherwise fetch exactly that commit and detach onto it (reproducible, and the
      # way plugins.zsh installs a pin); verify HEAD landed on the pin before claiming it.
      if [[ "$(git -C "$d" rev-parse HEAD 2>/dev/null)" == "$pin" ]]; then
        log "  • ${name} pinned (${pin:0:7}) — held"
      elif _to "$MAINT_GIT_TIMEOUT" git -C "$d" fetch -q --depth 1 origin "$pin" >>"$LOG" 2>&1 &&
        git -C "$d" checkout -q --detach FETCH_HEAD >>"$LOG" 2>&1 &&
        [[ "$(git -C "$d" rev-parse HEAD 2>/dev/null)" == "$pin" ]]; then
        log "  ✓ ${name} → pinned ${pin:0:7}"
      else
        log "  ✗ ${name} (could not set pin ${pin:0:7}) — continuing"
      fi
    elif ! git -C "$d" symbolic-ref -q HEAD >/dev/null 2>&1; then
      log "  • ${name} detached (unpinned) — held"
    elif _to "$MAINT_GIT_TIMEOUT" git -C "$d" pull --ff-only >>"$LOG" 2>&1; then
      log "  ✓ ${name}"
    else
      log "  ✗ ${name} (pull failed) — continuing"
    fi
  done
fi

# ── byte-compile zsh modules + plugins (.zwc) ─────────────────────────────────
# Mirrors the compile-on-source loop in .zshrc, but pre-warms the cache here so
# the first shell after a dotfiles/plugin update doesn't pay the compile, AND
# additionally compiles the (deferred, heavy) plugin sources the .zshrc loop
# never touches — which is why this runs right AFTER the plugin pull above, so a
# freshly-updated plugin gets recompiled. Each file is compiled only when its
# source is newer than its .zwc (or the .zwc is missing); `source`/autoload then
# load the wordcode and skip re-parsing. zcompile is a zsh builtin, so shell out
# to zsh (-f: skip rc files; $1: the resolved ZDOTDIR). Failures are non-fatal.
if have zsh; then
  ZDOTDIR_RESOLVED="${ZDOTDIR:-$HOME/.config/zsh}"
  ZCOMPDUMP_RESOLVED="${XDG_CACHE_HOME}/zsh/zcompdump"
  # v4: the compdump moved to $XDG_CACHE_HOME and plugins to $XDG_DATA_HOME, so pass all
  # three paths as args rather than deriving them from $zd (the config dir) inside.
  # shellcheck disable=SC2016  # single quotes are intentional: $zd/$cd/$pd/$f are expanded
  # by the INNER `zsh -f -c` (with $1/$2/$3 passed as args below), not by this outer bash.
  step "zsh: byte-compile fragments + plugins" zsh -f -c '
    emulate -L zsh
    setopt extended_glob null_glob
    local zd=$1 cd=$2 pd=$3 f
    local -a targets=(
      $zd/<->-*.zsh             # numbered Core fragments (what .zshrc sources each shell)
      $cd                       # completion dump (10-options.zsh compiles at start; pre-warm)
      $pd/**/*.zsh              # plugin sources (heavy; deferred — loop skips these)
    )
    for f in $targets; do
      [[ -f $f ]] || continue
      [[ -s $f.zwc && ! $f -nt $f.zwc ]] || zcompile -R -- $f 2>/dev/null
    done
  ' dotfiles-maint-zcompile "$ZDOTDIR_RESOLVED" "$ZCOMPDUMP_RESOLVED" "$ZPLUGINDIR"
fi

# ── tmux plugins (TPM) ────────────────────────────────────────────────────────
# `_to`-wrapped for both halves of #899: these clone and pull over the network with no
# ceiling of their own, and they are the likeliest steps in the file to leave a tmux server
# holding the tty arm's pipe open after the step itself has finished.
TPM="$HOME/.config/tmux/plugins/tpm/bin"
if [[ -x "$TPM/update_plugins" ]]; then
  if [[ -e "${TPM%/bin}/.git" ]]; then
    step "tmux: install new plugins" _to "$MAINT_TPM_TIMEOUT" "$TPM/install_plugins"
  else
    # TPM counts itself as a plugin, and calls one installed only when `git remote` works in
    # its folder. Where a package manager supplies it (NixOS links it in from the store) there
    # is no .git, so it tries to clone itself over that folder and exits 1 on every run. It is
    # running, so it is plainly installed: forgive that one line, and nothing else. A file and
    # not a pipe, because a tmux server the installer starts would hold a pipe open.
    # shellcheck disable=SC2016  # expanded by the inner bash, on purpose
    step "tmux: install new plugins" _to "$MAINT_TPM_TIMEOUT" bash -c '
      out="$(mktemp)" || exec "$1"
      trap "cat \"\$out\"; rm -f \"\$out\"" EXIT
      "$1" >"$out" 2>&1
      rc=$?
      if [ "$rc" = 1 ] && grep -q "\"tpm\" download fail" "$out" &&
        ! grep -v "\"tpm\" download fail" "$out" | grep -qE "download fail|not writable|FATAL"; then
        echo "tpm comes from the package manager here, so there is nothing to download" >>"$out"
        rc=0
      fi
      exit "$rc"' dotfiles-maint-tpm "$TPM/install_plugins"
  fi
  step "tmux: update plugins" _to "$MAINT_TPM_TIMEOUT" "$TPM/update_plugins" all
fi

# ── Neovim: lazy.nvim sync + treesitter parsers + Mason registry ──────────────
if have nvim; then
  # One headless session: Lazy! sync (bang = synchronous), then update treesitter parsers,
  # then refresh the Mason registry, then quit.
  #
  # WHY EVERY ARM IS A pcall THAT RECORDS, AND WHY THE LAST -c CAN :cq (#829)
  # `nvim --headless` exits 0 when a `-c` command FAILS — the error goes to stderr and the
  # process still succeeds. step() reads that 0 and logs a green ✓ over a session in which
  # nothing ran, so a box whose config aborts at load (an option its nvim is too old for, a
  # plugin that never loaded, a renamed command) reports a healthy maintenance run forever
  # while plugins, parsers and the Mason registry silently go un-updated. Nothing else in the
  # run has this shape: every other step is a real process whose exit status means something.
  # `:cq` is the documented way to make nvim exit NON-zero, so the arms record their failures
  # in one table and the final -c turns a non-empty table into an rc step() can see.
  # The sentinel is FAIL-CLOSED: __maint_fail unset means the setup -c itself never ran, which
  # is also a failure — a check that can only fire when the run got far enough to set it up is
  # the same false green in a smaller box.
  #
  # TREESITTER (main branch): there is NO :TSUpdateSync — that was a master-branch command, and
  # `+silent! ...` would have swallowed the "not an editor command" error, so parsers never
  # updated. On main, update is the async Lua API require('nvim-treesitter').update(); it returns
  # a task we must :wait() on, or a bare +qa! quits before parsers finish compiling. We update
  # only the INSTALLED parsers (a no-arg update resolves to 'all' and would try to pull every
  # parser). A require() that FAILS is now recorded rather than shrugged off: the plugin is in
  # Core's lazy-lock, so a headless session that cannot require it is a broken install, not a
  # box that opted out. A parser that does not BUILD raises nothing either: the task returns
  # false. It must fail the step, because the highlight rules were updated and the old parser
  # may reject them, which breaks the `:` line.
  # A parser whose install was cut off (nvim closed mid-build) has no parser-info/<lang>.revision,
  # and update() ERRORS on the first such file, so one of them stopped every parser updating, every
  # day. Those are reinstalled first. So are the parsers they NEED: update() adds C to a list that
  # has C++, and throws on C if the editor is still building it, as on a machine's first run.
  # norm_languages makes the same list. One with no install_info is only rules, with no such file.
  # User TSUpdate is how a config adds parsers of its own, so it is fired after the table is reread.
  #
  # BUILDS NOBODY WAITS FOR. Loading nvim-treesitter runs the editor config, which starts an
  # install for every parser that is MISSING and does not wait. +qa! then closed nvim over them:
  # the compilers ran on with no parent, their parsers were never installed, and the next run
  # started them all again. So the "parser builds" arm waits until nvim has no download or
  # compile left as a child (1 s of quiet, because one install is several processes in a row).
  # Out of time, it stops them, compiler included, and fails the step.
  #
  # CFLAGS: `tree-sitter build` adds -Wall unless CFLAGS is set, and with -Wall gcc 13 and 15 use
  # memory without limit on the gitcommit parser (past 3 GB and climbing, against 0.6 GB without).
  # -O2 is what tree-sitter passes anyway. Set inside this session, so no other step inherits it.
  #
  # MASON needs the require() too, and that is a FIX, not ceremony. mason.nvim is a dependency
  # of nvim-lspconfig/conform/nvim-lint, all of which load on buffer events that never fire in a
  # headless session — so :MasonUpdate did not exist here and `+silent! MasonUpdate` swallowed
  # the E492 every single run. The registry has never actually been refreshed by this step.
  # require("mason") pulls it in through lazy's require shim first, so the command exists.
  step "neovim: Lazy sync / TSUpdate / MasonUpdate" \
    _to "$MAINT_NVIM_TIMEOUT" nvim --headless \
    -c 'lua if (vim.env.CFLAGS or "") == "" then vim.env.CFLAGS = "-O2" end; _G.__maint_fail = {}; _G.__maint_try = function(n, f) local ok, e = pcall(f); if not ok then table.insert(_G.__maint_fail, n .. ": " .. tostring(e)) end end' \
    -c 'lua __maint_try("Lazy sync", function() vim.cmd("Lazy! sync") end)' \
    -c 'lua __maint_try("TSUpdate", function() local ts = require("nvim-treesitter"); local p = require("nvim-treesitter.config").get_installed("parsers"); local ms = (tonumber(vim.env.MAINT_TS_TIMEOUT) or 300) * 1000; if #p == 0 then return end; local info = require("nvim-treesitter.config").get_install_dir("parser-info"); package.loaded["nvim-treesitter.parsers"] = nil; vim.api.nvim_exec_autocmds("User", { pattern = "TSUpdate" }); local known = require("nvim-treesitter.parsers"); local half = vim.tbl_filter(function(l) return known[l] and known[l].install_info and not vim.uv.fs_stat(vim.fs.joinpath(info, l .. ".revision")) end, require("nvim-treesitter.config").norm_languages(p, { unsupported = true })); if #half > 0 and ts.install(half, { force = true }):wait(ms) == false then error("could not repair: " .. table.concat(half, ", "), 0) end; if ts.update(p):wait(ms) == false then error("a parser did not build", 0) end end)' \
    -c 'lua __maint_try("parser builds", function() local s = tonumber(vim.env.MAINT_TS_TIMEOUT) or 300; local kids = vim.api.nvim_get_proc_children; local function builds() return vim.tbl_filter(function(c) local p = vim.api.nvim_get_proc(c); return type(p) == "table" and vim.tbl_contains({ "curl", "tar", "tree-sitter" }, p.name) end, kids(vim.fn.getpid())) end; local quiet; if vim.wait(s * 1000, function() if #builds() > 0 then quiet = nil; return false end; quiet = quiet or vim.uv.hrtime(); return vim.uv.hrtime() - quiet >= 1e9 end, 200) then return end; local function stop(pid) for _, c in ipairs(kids(pid)) do stop(c) end; vim.uv.kill(pid, "sigterm") end; vim.tbl_map(stop, builds()); error("still building after " .. s .. "s, stopped", 0) end)' \
    -c 'lua __maint_try("MasonUpdate", function() require("mason"); vim.cmd("MasonUpdate") end)' \
    -c 'lua local f = _G.__maint_fail; if f == nil or #f > 0 then io.stderr:write("maint: neovim: " .. (f and table.concat(f, " | ") or "the setup -c never ran") .. "\n"); vim.cmd("cq") end' \
    "+qa!"

  # MasonUpdate above refreshes Mason's catalogue and upgrades nothing. A session of its own,
  # so a slow tool build cannot use up the time the plugins and parsers get.
  [[ "${DOTFILES_OFFLINE:-0}" == 1 ]] || step "neovim: upgrade Mason's tools" _to "$MAINT_MASON_TIMEOUT" nvim --headless -S "$_here/mason-upgrade.lua"
fi

# ── System packages: refresh the shell-nudge cache (NON-ROOT count) ───────────
# THE /etc/os-release READ THAT USED TO OPEN THIS SECTION IS GONE (#763). It set $OS_ID for
# a Kali check in the apply guard below — a distro STRING decision inside portable Core,
# which is precisely what os.capabilities exists to replace, and the last such read Core
# carried. Kali now declines by declaring no MAINT_UNATTENDED_UPGRADE, which is a claim its
# own repo makes about itself rather than one Core infers about it.
PKG_CACHE="$XDG_CACHE_HOME/zsh/pkg-updates"
mkdir -p "${PKG_CACHE%/*}"
count=-1
# This chain does NOT go through step(), so it gets step()'s stdin discipline explicitly:
# the `</dev/null` on `fi` below covers every branch (command substitutions inherit the
# compound statement's stdin). Without it these are the worst-shaped calls in the runner —
# stdout is swallowed by $(...), stderr by 2>/dev/null, so a manager that stops to ask a
# question is both invisible AND blocking. dnf5 is the live case: it verifies repo metadata
# against a PER-USER keyring (<cachedir>/<repo>/pubring), so a repo with repo_gpgcheck=1
# whose key only ever reached root's keyring makes every non-root --refresh prompt to import
# it — and since the answer never arrives it is never persisted, so it prompts again forever.
# EOF makes that a declined key and a slightly-low count instead of a dead run.
#
# _pkgcount_decl bounds the probe (via _to) for the other failure: a mirror that accepts the
# connection and then stalls — and, unlike a bare `… | grep -c`, reports -1 rather than 0
# when the bound actually fires (see its comment above).
# ONE PROBE, WHATEVER THE ARCHIVE. The seven-arm `have brew / checkupdates / pacman / dnf /
# zypper / apt-get / apk` ladder that used to sit behind this was the SECOND copy of the one
# in zsh/60-update.zsh, and it had already drifted from it: it grew no emerge arm at all, so
# a Gentoo box's daily run never counted anything, and its zypper apply said `up` where the
# interactive one said `dup` on Tumbleweed. #665 made the declared path the primary and left
# the ladder for a box that had not re-bootstrapped; #763 deleted it. An undeclared box now
# logs "count UNAVAILABLE" — which is the truth, and which the nudge already renders as
# silence.
if cap_declared; then
  _cmd="$(cap PKG_COUNT_PENDING)"
  if [[ -n "$_cmd" ]]; then
    _refresh="$(cap PKG_COUNT_REFRESH)"
    # shellcheck disable=SC2086  # deliberate word-split: the declared value is a command
    [[ -n "$_refresh" ]] && _to "$MAINT_PKGCOUNT_TIMEOUT" $_refresh >/dev/null 2>&1
    _match="$(cap PKG_PENDING_MATCH)"; : "${_match:=.}"
    _field="$(cap PKG_PENDING_FIELD)"; : "${_field:=1}"
    _fs="$(cap PKG_PENDING_FS)"
    # shellcheck disable=SC2086  # same deliberate split
    count=$(_pkgcount_decl "$MAINT_PKGCOUNT_TIMEOUT" "$_match" "$_field" "$_fs" $_cmd)
  fi
fi </dev/null
printf '%s\n%s\n' "${count:--1}" "$(date +%s)" >"$PKG_CACHE"
# Log the sentinel as UNKNOWN, not as "-1 upgradable". -1 is how the cache spells "we did
# not get an answer" — no declaration linked, an archive that declares no PKG_COUNT_PENDING,
# or a probe that hit MAINT_PKGCOUNT_TIMEOUT — and the whole point of keeping it distinct
# from 0 is that the daily log must not assert the box is up to date when nothing was
# measured. The nudge stays silent either way — it needs a positive count — so this is the
# only place the difference is visible, and since #763 it is also where an unlinked
# declaration first shows up in an unattended run. Hence naming --links-only here.
if [[ "${count:--1}" == -* ]]; then
  if cap_declared && [[ -z "$(cap PKG_COUNT_PENDING)" && -n "$(cap PKG_APPLY_PENDING)" ]]; then
    # A staged host may declare no count verb at all (bootc: the AVAILABLE question is
    # root-only, measured) — that is the design, not a gap, and the log should not read as
    # one. What it reports instead is the STAGED state, after the apply below.
    log "system packages: no count verb — this host stages; the staged state is recorded below"
  elif cap_declared; then
    log "system packages: count UNAVAILABLE (no PKG_COUNT_PENDING declared, or the probe exceeded ${MAINT_PKGCOUNT_TIMEOUT}s) — nudge stays silent"
  else
    log "system packages: count UNAVAILABLE (no os.capabilities linked — run ./bootstrap.sh --links-only) — nudge stays silent"
  fi
else
  log "system packages: ${count} upgradable (cache refreshed; apply with \`up\`)"
fi

# ── Optional system apply (opt-in, and only where unattended is sane) ─────────
# TWO GATES, AND BOTH MUST BE TRUE. MAINT_SYSTEM_UPGRADE is the OPERATOR's (an env var on
# this run); MAINT_UNATTENDED_UPGRADE is the REPO's (a declared value). Neither can enable
# unattended upgrades alone, which is the property the distro-string checks below were
# reaching for by hand.
if [[ "$MAINT_SYSTEM_UPGRADE" == 1 ]]; then
  if cap_declared; then
    # THE DECLARED PATH — and the direction of the default is the whole point. A repo that
    # declares nothing REFUSES; permitting is the thing you have to write down. That is why
    # this is not `!= 0`: a fail-open here silently applies full system upgrades on an
    # engagement box, unattended, on a schedule nobody is watching.
    #
    # The three refusals this replaces were Kali (read out of /etc/os-release, OS knowledge
    # in Core) and Arch/Gentoo (inferred from `have pacman || have emerge`, which is a probe
    # for a BINARY standing in for a claim about a DISTRO — true on any box with pacman
    # installed for other reasons). Each repo now says so itself, and a repo Core has never
    # heard of refuses by default instead of being waved through.
    if [[ -z "$(cap MAINT_UNATTENDED_UPGRADE)" ]]; then
      log "system upgrade SKIPPED: this OS repo does not declare MAINT_UNATTENDED_UPGRADE — apply with \`up\`"
    else
      _pre="$(cap PKG_UPGRADE_PRE)"
      _up="$(cap PKG_UPGRADE)"
      _yes="$(cap PKG_ASSUME_YES)"
      _clean="$(cap PKG_CLEANUP)"
      if [[ -z "$_up" ]]; then
        log "system upgrade SKIPPED: no PKG_UPGRADE declared"
      else
        # sudo -n, NOT the declared prefix: unattended means non-interactive, so a verb that
        # would sit at a password prompt must fail fast and be logged instead. The declared
        # `sudo`/`doas` names the INTENT (this needs root); -n is how an unattended runner
        # spells it. A box without passwordless sudo logs the failure and moves on, which is
        # what it has always done.
        #
        # `${a[@]+"${a[@]}"}` on the assume-yes vector, not a bare `"${a[@]}"`: expanding an
        # EMPTY array under `set -u` is an unbound-variable ERROR on bash 3.2, which macOS
        # still ships and which every gate in this repo is held to. An archive that declares
        # no PKG_ASSUME_YES (Arch, Gentoo, Alpine) is exactly the empty case.
        _yes_argv=()
        [[ -n "$_yes" ]] && _yes_argv=("$_yes")
        # What only an UNATTENDED upgrade needs. dpkg stops to ask about a config file you
        # edited, and with nobody there it fails and leaves the package half installed.
        _un="$(cap PKG_UNATTENDED_ARGS)"
        # shellcheck disable=SC2206  # deliberate word-split: the declared value is arguments
        _un_argv=($_un)
        if [[ -n "$_pre" ]]; then
          # shellcheck disable=SC2086  # deliberate word-split: a declared value IS a command
          _priv_decl $_pre
          step "system: refresh" "${PRIV_ARGV[@]}"
        fi
        # shellcheck disable=SC2086  # same deliberate split
        _priv_decl $_up
        # KEEP THIS ARGUMENT ORDER: zsh/55-maint.zsh's sudo rule allows exactly these words.
        step "system: upgrade" "${PRIV_ARGV[@]}" ${_un_argv[@]+"${_un_argv[@]}"} ${_yes_argv[@]+"${_yes_argv[@]}"}
        # THE STAGED HOST: under PROVISIONER=atomic the step above ran `rpm-ostree upgrade`
        # exactly as declared, and the box is unchanged until PKG_APPLY (a reboot). Unattended
        # means STAGE ONLY — this runner prints the verb and never runs it; the operator does.
        # (`transactional` is named for completeness — MicroOS ships its own timer and
        # rollback and declares no MAINT_UNATTENDED_UPGRADE; `declarative` activates in place
        # and is mutable for this runner's purposes.)
        case "$(cap PROVISIONER)" in
        atomic | transactional) log "  staged — reboot to apply (never run by this runner): $(cap PKG_APPLY)" ;;
        esac
        if [[ -n "$_clean" ]]; then
          # shellcheck disable=SC2086  # same deliberate split
          _priv_decl $_clean
          step "system: cleanup" "${PRIV_ARGV[@]}" ${_yes_argv[@]+"${_yes_argv[@]}"}
        fi
      fi
    fi
  else
    # NO DECLARATION, NO UNATTENDED UPGRADE — and refusing is the only safe default here.
    # What used to sit in this arm was the pre-declaration path: a Kali check read out of
    # /etc/os-release, an Arch/Gentoo refusal inferred from `have pacman || have emerge`
    # (a probe for a BINARY standing in for a claim about a DISTRO — true on any box with
    # pacman installed for other reasons), and a four-arm `sudo -n` apply ladder behind
    # them. #763 deleted all of it. Every one of those judgements now belongs to the repo
    # that can actually make it, and a box that cannot read its repo's judgement must not
    # apply a full system upgrade unattended on a guess.
    log "system upgrade SKIPPED: no os.capabilities linked — run ./bootstrap.sh --links-only, then apply with \`up\`"
  fi
fi

# ── Staged host: record whether a change waits for a reboot (after the apply) ─
# Not a step() call — nothing here may fail the run, and the write is its own record.
if cap_declared; then
  _pkg_apply_pending_write
fi </dev/null

log "═══════════ dotfiles-maint done ═══════════"
