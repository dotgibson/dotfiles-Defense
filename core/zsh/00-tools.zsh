# core/zsh/00-tools.zsh
# ──────────────────────────────────────────────────────────────────────────────
# Tool detection + the single place every shell-hook tool is initialised. Load
# this FIRST (before options/history/aliases/fzf/bindings/plugins/op).
#
# Why this file exists: the modern CLI stack (eza, bat, fd, ...) is not present
# on every box, and package names differ per distro (fd -> `fdfind` on Debian,
# bat -> `batcat`). We detect what's installed, set HAVE_* flags + canonical
# binary names, and degrade gracefully instead of erroring on a bare box.
#
# This is also the ONE place zoxide/starship/atuin/mise are initialised. Their
# `init`/`activate zsh` scripts are static text for a given binary version, so we
# CACHE all four: generate once and `source` the cache (one cheap read) instead
# of spawning a subprocess on every shell start. The per-shell/per-dir variation
# lives in the RUNTIME hooks those scripts register, not in the generated text,
# so caching the generation changes nothing about behaviour. _cache_eval re-runs
# the generator whenever the binary is newer than its cache. Measure with:
#     hyperfine 'zsh -i -c exit'
# ──────────────────────────────────────────────────────────────────────────────

# Interactive shells only. Scripts get raw POSIX.
[[ $- == *i* ]] || return 0

# The per-user bindirs language installers write into must be on PATH BEFORE the probes
# below, or nothing installed there gets a HAVE_* flag on a fresh shell (#425).
# ~/.local/bin was always here (mise/starship/atuin/clip/carapace land there); the other
# three are new. `cargo install` writes $CARGO_HOME/bin, which reached PATH only via the
# OS layer at band 80 — 200 lines and a whole load-order band AFTER detection — so
# `cargo install procs` set no HAVE_PROCS and created no `ps` alias, while core-doctor
# (which probes live, later, against the finished PATH) reported ✓ for a tool Core had
# never wired. atuin's own installer writes ~/.atuin/bin and had the same hole, which is
# worse than cosmetic: no HAVE_ATUIN means `atuin init zsh` below never runs, so Ctrl+E is
# dead and NOTHING IS RECORDED — silent history loss behind a green doctor row.
#
# RELOCATABLE, hence resolved through their env vars rather than hard-coded: `cargo
# install` honours $CARGO_HOME, `go install` honours $GOBIN and then $GOPATH. GOPATH is a
# path LIST and go writes to the FIRST entry's bin/, so expanding "$GOPATH/bin" against
# /a:/b would probe a nonexistent "/a:/b/bin" and quietly miss. Hard-coding ~/.cargo/bin
# does not fix this bug, it just moves it somewhere less obvious.
#
# Same dirs, same resolution, same order as lib/bootstrap-lib.sh's
# blib_user_bindirs_on_path, deliberately: bootstrap's `command -v` guards and this
# shell's HAVE_* probes must not be able to disagree about where a tool lives. Change one,
# change the other.
#
# ORDER: each existing dir is PREPENDED, so the front of PATH ends up in reverse list
# order — ~/.atuin/bin, then go, cargo, ~/.local/bin, then mise's shims. That matches the
# rest of the fleet rather than inverting it (examples/atuin-daemon.service and the OS
# layers both put ~/.atuin/bin ahead of ~/.local/bin), and a test pins it so it stays a
# decision.
#
# MISE'S SHIMS (#1257): a tool installed with `mise use -g` lives in a per-tool,
# per-version install dir that `mise activate` (below) rewrites on every cd, so those dirs
# cannot sit in this list — and detection ran before activation, so every mise-installed
# tool came up unwired: no HAVE_* flag, no alias, no init, while core-doctor's "not wired"
# block could only suggest a fix that does not exist. The shims dir is the one FIXED path
# mise keeps, one entry per installed tool, so it is what detection reads. It goes LAST in
# PATH order (first in the list) on purpose: `mise activate` still puts the real install
# dirs ahead of it, so which binary runs is unchanged — the shims are here for the probes
# to find, nothing more. Relocatable like the others: $MISE_DATA_DIR, then $XDG_DATA_HOME.
#
# The zero-fork contract holds: the nested ${...%%:*} is a parameter expansion, not a
# subshell, and each candidate costs one -d stat.
# Kept as a global, not unset with _d: _cache_eval / _cache_completion below read it to
# tell a shim from the binary it fronts.
typeset -g _CORE_MISE_DATA="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}"
for _d in "$_CORE_MISE_DATA/shims" \
  "$HOME/.local/bin" \
  "${CARGO_HOME:-$HOME/.cargo}/bin" \
  "${GOBIN:-${${GOPATH:-$HOME/go}%%:*}/bin}" \
  "$HOME/.atuin/bin"; do
  [[ -d "$_d" && ":$PATH:" != *":$_d:"* ]] && export PATH="$_d:$PATH"
done
unset _d  # file top level — no function scope to contain it

# ── The detection LEDGER (#545) ───────────────────────────────────────────────
# Every HAVE_* flag below is decided against the PATH as it stands HERE, at band 00. That
# PATH is not final and never can be: `mise activate` registers a chpwd hook that rewrites
# it on every cd, 80-os.zsh loads at band 80, an 85-* role fragment at 85, and 99-local.zsh
# — the user's own escape hatch — at 99. A tool contributed by any of them gets no flag, no
# alias and no shell init.
#
# core-doctor, meanwhile, probes LIVE against the finished PATH, and so reported such a tool
# `✓`. That disagreement is not itself the bug (#425 is the standing note that it IS one);
# the bug is that it was SILENT, and that a `✓` reads as "Core wired this" when all it ever
# meant was "this is on PATH right now".
#
# So record the verdict where it is produced. _CORE_PROBED[<tool>] is 1 when band-00
# detection SAW the tool and 0 when it looked and did not — and the difference matters:
# without the 0, "Core probed this and said no" is indistinguishable from "Core does not
# probe this tool at all", and every row the doctor knows but Core does not would
# false-positive as unwired.
#
# WHY HERE AND NOT A PARSER. The obvious alternative is to have core-doctor parse this
# file's `_have <tool> && HAVE_<X>=1` lines at runtime. That handles only the flag-NAME
# irregulars (git-absorb→HAVE_GIT_ABSORB, where the dash becomes an underscore) and is
# blind to every probe that does not take that shape — the fd/bat ladder below, the
# derived flags, the git-absorb exec-path backfill. It would need those special cases
# anyway, plus a parser, plus logic to find this file at runtime in a vendored tree. Keyed
# on the argument to _have, which is the canonical tool name in every case, none of that
# arises.
#
# COST: ~45 associative-array stores at startup. No forks, no stats — the zero-fork
# contract this file is built on is untouched.
#
# The `if`/`return` form, not `command -v … && …`: the one-liner inverts the exit status on
# the else branch, which would break every `_have x && HAVE_X=1` line at once. No count is
# quoted here on purpose — #694 cut fourteen of those lines to bare probes, and a number in
# this sentence would have been the thing that rotted.
typeset -gA _CORE_PROBED=()
_have() {
  if command -v "$1" >/dev/null 2>&1; then _CORE_PROBED[$1]=1; return 0; fi
  _CORE_PROBED[$1]=0
  return 1
}

# ── Cache helper: source a tool's init script, regenerate only when the binary
# is newer than the cache (or the cache is missing). Turns an eval-of-subprocess
# into a plain source. Used for the tools whose init output is deterministic. ──
#
# CACHE-INVALIDATION: the cache is rebuilt when the *binary* is newer than it (the
# mtime check below). A tool whose init output ALSO depends on env read at generation
# time — ATUIN_NOBIND for atuin, CARAPACE_BRIDGES for carapace — passes that env via
# `_cache_eval --salt`, which folds it into the cache FILENAME, so flipping the env
# selects a different cache and regenerates. (Salt-free callers — starship/zoxide/mise,
# whose output doesn't vary on env here — keep the plain mtime-only behaviour.)
#
# A MISE SHIM IS NOT THE BINARY (#1257, a review catch). With the shims dir on the band-00
# PATH, a tool that only mise provides resolves to `<mise data>/shims/<tool>`, a file mise
# does not rewrite when the tool it fronts is upgraded — so keying on its mtime would keep
# a stale init (or a negative cache) forever. Behind a shim the key is
# `<mise data>/installs/<tool>`, whose mtime changes whenever a version of the tool is
# installed or removed, and the shims dir itself when no install dir exists yet. One or
# two -d stats, no fork, and the ordinary binary path is untouched. The four lines are
# inlined in _cache_eval and _cache_completion rather than shared, because the suite
# lifts each function out of this file on its own (60-loader.sh) and drives it alone.
_cache_eval() { # _cache_eval [--salt <sig>] <name> <command...>
  # --salt folds an env SIGNATURE into the cache filename, so changing env the generator
  # reads at generation time (ATUIN_NOBIND, CARAPACE_BRIDGES) selects a DIFFERENT cache
  # and regenerates — closing the "flip the env, keep the stale cache" caveat above for
  # those callers. Sanitised to a path-safe token. Salt-free callers are unchanged.
  local salt=""
  if [[ "$1" == --salt ]]; then salt="$2"; shift 2; fi
  local name="$1"
  shift
  local dir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
  local sig="${salt//[^A-Za-z0-9]/_}"
  local cache="$dir/${name}${sig:+.$sig}.zsh"
  # Resolve the binary via zsh's $commands hash (name -> absolute path) instead of
  # $(command -v ...): the builtin lookup is fork-free, where the command-substitution
  # forks a subshell on EVERY _cache_eval call (~8/shell across starship/zoxide/mise/
  # atuin/carapace, plus direnv below and gh/uv/ty in 45-plugins.zsh). The tools cached here
# are all external binaries,
  # so $commands is populated for them; an absent tool yields "" and we bail as before.
  local bin="${commands[$1]}"
  [[ -z "$bin" ]] && return 0
  local key="$bin" # a mise shim is not the binary: key on what moves on an upgrade
  if [[ -n ${_CORE_MISE_DATA:-} && "$bin" == "$_CORE_MISE_DATA/shims/"* ]]; then
    key="$_CORE_MISE_DATA/shims"
    [[ -d "$_CORE_MISE_DATA/installs/$1" ]] && key="$_CORE_MISE_DATA/installs/$1"
  fi
  if [[ ! -s "$cache" || "$key" -nt "$cache" ]]; then
    [[ -d "$dir" ]] || mkdir -p "$dir"
    # GENERATE TO A TEMP FILE, INSTALL ONLY ON SUCCESS (#580). The obvious shape —
    # `"$@" >|"$cache"` — truncates the destination BEFORE the generator runs and never
    # looks at its exit status, which produced two failure modes, both SILENT. The
    # silence is not incidental: `2>/dev/null` is deliberate and correct, because a
    # generator's chatter must never be sourced into the shell, so the
    # "command not found"-shaped signal is discarded by design and the file is all
    # that is left to judge by.
    #
    #   * Generator exits 0 and prints nothing -> a 0-byte cache. `-s` above then fails
    #     FOREVER, so the next shell regenerates, and the next: the cache never
    #     converges and every interactive shell pays a fork for a tool that is
    #     permanently un-cached. No error, no output, nothing in the prompt.
    #   * Generator prints a partial script and then dies -> the cache is non-empty AND
    #     newer than $bin, so BOTH halves of the test above go false and a TRUNCATED
    #     init is sourced on every subsequent shell. That one never self-heals.
    #
    # The trigger is a renamed or removed generator subcommand, which is exactly the
    # shape a pre-1.0 CLI ships (`ty generate-shell-completion` is one of the callers).
    #
    # `zsh -n` before installing is the same "prove it parses before you keep it"
    # discipline update-plugins.sh applies to a rolled plugin pin, and it is what makes
    # the truncated-cache case impossible rather than merely unlikely. It costs one
    # fork — but only here, on the regeneration path, which runs once per tool per
    # upgrade, not once per shell. Resolved through $commands so a box without zsh on
    # PATH skips the check instead of failing every regeneration.
    local tmp="$cache.$$" zn="${commands[zsh]}"
    if "$@" >|"$tmp" 2>/dev/null && [[ -s "$tmp" ]] \
      && { [[ -z "$zn" ]] || "$zn" -n "$tmp" 2>/dev/null; }; then
      # `>|` on the temp file for the same reason the destination needed it: 10-options.zsh
      # sets NO_CLOBBER, under which a plain `>` onto an existing file raises a
      # shell-level redirection error that 2>/dev/null does NOT suppress. It surfaced
      # only for the band-45 callers (carapace, gh/uv/ty) because they run AFTER
      # 10-options.zsh; the 00-tools.zsh callers run before it.
      mv -f "$tmp" "$cache"
    elif [[ -s "$cache" ]]; then
      # A generator that broke AFTER a good cache existed. Keep the last good cache
      # rather than degrade a working shell — but TOUCH it, or the `-nt` half of the
      # test above keeps firing and we are back to a fork per shell, which is the very
      # defect this block exists to fix.
      rm -f "$tmp"
      touch "$cache"
    else
      # Nothing good to fall back on. Write a comment-only NEGATIVE cache: valid zsh,
      # sources to a no-op, and — the point — non-empty, so `-s` converges and the
      # per-shell fork stops. It regenerates when the binary's mtime moves, which an
      # upgrade does. Caching a failure is a real cost; paying it silently forever is
      # a worse one.
      rm -f "$tmp"
      print -r -- "# _cache_eval: '$1' produced no usable output — negative cache (#580).
# Sources to a no-op so this shell stops re-forking a generator that cannot succeed.
# Retry by upgrading the binary (its mtime invalidates this; behind a mise shim, a
# version installed or removed does) or deleting this file." >|"$cache"
    fi
  fi
  # Guard the source: a cache dir that could not be created (read-only $HOME, a full
  # disk) leaves no file, and an unguarded `source` would print a shell error on every
  # startup — noisier than the missing completion it is reporting.
  [[ -s "$cache" ]] && source "$cache"
}

# ── _cache_completion <tool> <command...> — the same cache, WITHOUT the source ──
# A completion generator is not an init script, and treating it as one is what made `uv`
# the single most expensive thing in Core's startup. `_cache_eval` ends in `source`, so a
# cached completion is read into EVERY interactive shell: 6,976 lines for uv, against 212
# for gh and 325 for ty. Measured with hyperfine against a 12.9 ms baseline, sourcing the
# cached uv+ty inits costs +37 ms per shell — to serve a completion most shells never
# invoke (#579). direnv+gh together are +0.6 ms, i.e. noise; essentially all of it is uv.
#
# clap_complete's output is ALREADY built for this: it opens with `#compdef <tool>` and
# closes with the standard autoload shim. Dropped into an fpath directory as `_<tool>`, zsh
# autoloads it lazily on the first `uv <TAB>` and the per-shell cost goes to zero. Measured:
# 49.8 ms ± 1.7 sourcing → 12.8 ms ± 0.7 autoloading, a 3.9x improvement that returns the
# whole 37 ms.
#
# Two invariants are kept verbatim from _cache_eval, because they are the reason that
# function is trusted: ${commands[…]} for a fork-free probe that stays SILENT on a box
# without the tool, and the `$bin -nt` mtime key so an upgrade regenerates. The atomic
# tmp -> `zsh -n` -> `mv -f` install is kept for the same reason too — a truncated
# completion in fpath is worse than none, because it never self-heals.
#
# WHY THE CACHE DIR AND NOT zsh/completions/: that directory is Core's AUTHORED completions
# and is listed per-file in core.manifest precisely so an added or removed one is caught.
# A generated file there fails the audit, correctly.
#
# THE NEGATIVE CACHE IS A DOTFILE, NOT AN `_<tool>` STUB. _cache_eval writes a comment-only
# no-op when a generator cannot succeed, so `-s` converges and the shell stops re-forking it
# (#580). The same convergence is needed here, but the same TRICK would be a bug: any file
# named `_uv` in fpath is a completion function, so a stub would register an empty completion
# for uv and SHADOW the carapace bridge that would otherwise have served it. The marker is
# `.<tool>.failed` instead — compinit only scans names beginning with `_`, so it is invisible
# to the completion system while still giving the mtime comparison something to converge on.
_cache_completion() { # _cache_completion <tool> <command...>
  local tool="$1"
  shift
  local dir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/completions"
  local cache="$dir/_$tool" fail="$dir/.$tool.failed"
  # Same fork-free resolution, and the same silence, as _cache_eval: $1 after the shift is
  # the generator's own command word, so a box without the tool writes nothing and says
  # nothing. This is why these callers need no HAVE_* flag.
  local bin="${commands[$1]}"
  [[ -z "$bin" ]] && return 0
  local key="$bin" # a mise shim is not the binary: key on what moves on an upgrade
  if [[ -n ${_CORE_MISE_DATA:-} && "$bin" == "$_CORE_MISE_DATA/shims/"* ]]; then
    key="$_CORE_MISE_DATA/shims"
    [[ -d "$_CORE_MISE_DATA/installs/$1" ]] && key="$_CORE_MISE_DATA/installs/$1"
  fi
  # Converge on whichever record we have — a good completion, or a recorded failure. Either
  # way the binary's mtime (or, behind a mise shim, the install dir's) is the only thing
  # that re-opens the question.
  local stamp="$cache"
  [[ -s "$cache" ]] || stamp="$fail"
  [[ -e "$stamp" && ! "$key" -nt "$stamp" ]] && return 0
  [[ -d "$dir" ]] || mkdir -p "$dir"
  local tmp="$cache.$$" zn="${commands[zsh]}"
  if "$@" >|"$tmp" 2>/dev/null && [[ -s "$tmp" ]] \
    && { [[ -z "$zn" ]] || "$zn" -n "$tmp" 2>/dev/null; }; then
    mv -f "$tmp" "$cache"
    rm -f "$fail"
    # INVALIDATE THE COMPDUMP, or the new file is invisible for up to 24 hours.
    # 10-options.zsh takes `compinit -C` when the dump is under a day old, and -C skips the
    # scan for new completion functions entirely — so a freshly written _uv would simply not
    # be seen. This works because of the band order and nothing else: generation is band 00,
    # compinit is band 10, so THIS shell pays one full compinit and every later shell keeps
    # the fast path. Deleting the dump here rather than testing mtimes there also keeps the
    # cost on the regeneration path, which runs once per tool per upgrade.
    local zcd="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompdump"
    rm -f "$zcd" "$zcd.zwc"
  elif [[ -s "$cache" ]]; then
    # Generator broke after a good completion existed: keep it, but touch it so the `-nt`
    # test stops firing and we do not fork once per shell forever.
    rm -f "$tmp"
    touch "$cache"
  else
    # Nothing good to keep. Record the failure OUTSIDE fpath — see the note above on why a
    # stub `_<tool>` would be actively harmful — so this converges without shadowing anything.
    rm -f "$tmp"
    : >|"$fail"
  fi
}

# ── WSL predicate: is this Linux userland hosted by Windows? ───────────────────
# THE ONE Core→OS API for that question, alongside _cache_eval above. Six os/*.zsh
# layers each carried a byte-identical copy of this probe to gate their Windows-interop
# niceties, and Core had the same fact implemented twice more — in bash (blib_is_wsl,
# lib/bootstrap-lib.sh) and privately inside bin/clip — with none of the three reachable
# from an interactive zsh. Eight copies of one predicate, in two languages (#449).
#
# WHY NOT A `command -v` PROBE, which PORTABILITY.md §3 otherwise insists on: that rule
# answers "can I run X?", and probing for the tool you are about to run is more precise than
# inferring it from an OS name. This is not a capability question. It is an ENVIRONMENT FACT
# — "what am I running inside?" — that no binary's presence implies, and the things gated on
# it are interop reach-arounds rather than one verb with N backends. bin/clip is the same
# documented exception and says so; this is its zsh sibling.
#
# FORK-FREE, deliberately. `$(<file)` is zsh's read-a-file-into-a-word form, which the shell
# services itself: no subshell, no `cat`, and no `grep` — which is what the bash sibling
# forks. That is fine there (bootstrap runs once); this runs on every interactive shell,
# under ci.yml's startup budget, and a caller may put it in a hook, so it has to stay free.
#
# MEMOISED into _CORE_IS_WSL, LAZILY. Detecting eagerly at source time — what the six OS
# copies did — makes every shell pay the read, including the macOS and desktop ones that
# never ask. The lazy memo charges the first caller once and every later caller nothing.
# WSL-ness cannot change within a process, so the memo can never go stale; it deliberately
# survives `core reload` re-sourcing this file, and a caller wanting a re-probe anyway can
# `unset _CORE_IS_WSL`.
#
# $CORE_PROC_VERSION overrides the file read and exists ONLY as a test seam. It is not
# decoration: without it a "this box is NOT WSL" assertion cannot be written at all on a WSL
# development host, and the reverse cannot be written on a non-WSL CI runner — the suite
# would silently prove one direction on each machine and both nowhere. bin/clip's older
# CLIP_PROC_VERSION is the same seam for the same reason; the two are deliberately SEPARATE
# names because bin/clip is a separate PROCESS, not sourced, and one knob quietly steering
# two programs is worse than two knobs that each say what they steer.
#
# NOT unfunctioned at the end of this file, unlike _have: the OS layer calls it at band 80.
_core_is_wsl() {
  if [[ -z ${_CORE_IS_WSL:-} ]]; then
    typeset -g _CORE_IS_WSL=0
    local _pvf=${CORE_PROC_VERSION:-/proc/version} _pv=""
    # The env var WSL sets itself is authoritative and free. The file is the fallback for a
    # login that never inherited it — `su -`, a systemd unit, a bare `ssh host cmd`.
    if [[ -n ${WSL_DISTRO_NAME:-} ]]; then
      _CORE_IS_WSL=1
    elif [[ -r "$_pvf" ]]; then
      # ${_pv:l} lowercases in the shell: the marker's case differs across builds (WSL1 tags
      # "-Microsoft", WSL2 "-microsoft-standard-WSL2"), and folding once beats carrying two
      # spellings of each pattern.
      _pv="$(<"$_pvf")"
      _pv=${_pv:l}
      [[ $_pv == *microsoft* || $_pv == *wsl* ]] && _CORE_IS_WSL=1
    fi
  fi
  ((_CORE_IS_WSL))
}

# ── Resolve binaries that ship under alternate names on some distros ──────────
# Debian/Ubuntu ship fd as `fdfind` and bat as `batcat` to avoid name clashes.
if _have fd; then
  FD_BIN=fd
elif _have fdfind; then FD_BIN=fdfind; fi

if _have bat; then
  BAT_BIN=bat
elif _have batcat; then BAT_BIN=batcat; fi

# Terminal web browser: prefer w3m (the one we package fleet-wide), but fall back
# to any other text browser already on the box so a bare machine still gets one.
for _b in w3m lynx links2 links elinks; do
  if _have "$_b"; then BROWSER_BIN=$_b; break; fi
done
unset _b

# ── Detection ────────────────────────────────────────────────────────────────
# TWO KINDS OF LINE LIVE HERE, and the difference between them is the contract
# PORTABILITY.md §5 declares.
#
#   `_have <tool> && HAVE_<X>=1`   probes AND sets a flag. A flag exists only where
#                                  something reads it: a Core module below, or — for the
#                                  names §5 declares — an OS or role layer downstream.
#   `_have <tool>`                 probes and sets nothing. The CALL is the whole point:
#                                  it writes the _CORE_PROBED[<tool>] ledger row, which is
#                                  what core-doctor reads and all these tools ever needed.
#
# Every line here used to be the first kind. Fourteen of those flags had no reader anywhere
# in the fleet — set on every interactive shell, consumed by nothing (#694) — so they are
# now the second kind. core-doctor is unaffected: it keys on _CORE_PROBED, never on a flag
# (see `_core_doctor_stale`, 30-functions.zsh), so the probe is the part that mattered.
#
# TO ADD A FLAG BACK, add `&& HAVE_<X>=1` when a reader appears. If that reader is an OS or
# role layer rather than a Core module, declare the name in PORTABILITY.md §5 in the same
# change — audit-core.sh §5j fails a downstream read of a flag Core has not declared, and
# fails a declared flag this file does not set.
_have eza && HAVE_EZA=1
_have rg && HAVE_RG=1
_have zoxide && HAVE_ZOXIDE=1
_have fzf && HAVE_FZF=1
_have starship && HAVE_STARSHIP=1
_have atuin && HAVE_ATUIN=1
_have yazi && HAVE_YAZI=1
_have btop && HAVE_BTOP=1
_have dust && HAVE_DUST=1
_have procs && HAVE_PROCS=1
_have mise && HAVE_MISE=1
_have uv && HAVE_UV=1              # Astral project-Python manager (20-aliases.zsh: uvr/uvs; 45-plugins.zsh caches its completion)
_have carapace && HAVE_CARAPACE=1 # completion engine — init in 45-plugins.zsh
# 2026 additions (20-aliases.zsh guards each):
_have xh && HAVE_XH=1
_have glow && HAVE_GLOW=1
_have doggo && HAVE_DOGGO=1
_have viddy && HAVE_VIDDY=1         # modern watch (20-aliases.zsh: watch → viddy)
_have gping && HAVE_GPING=1         # graphical ping (20-aliases.zsh: ping → gping)
_have tldr  && HAVE_TLDR=1          # tealdeer binary (20-aliases.zsh: help → tldr)
# mid-2026 additions — data / disk / dev tooling (see PORTING-MATRIX package table):
_have duf && HAVE_DUF=1             # modern df (20-aliases.zsh: df → duf, with df -h fallback)
_have ouch && HAVE_OUCH=1           # one-binary archive (un)packer (30-functions.zsh: extract prefers it)
_have jj && HAVE_JJ=1               # jujutsu — OPT-IN, colocated git companion (20-aliases.zsh: jjs/jjl/jjd)
_have difft && HAVE_DIFFT=1         # difftastic — AST/structural diff; OPT-IN companion to delta (git dft), never the default pager (20-aliases.zsh: gdft)

_have git-absorb && HAVE_GIT_ABSORB=1 # routes staged hunks into the earlier commit each belongs to, as fixup!s (git/gitconfig already sets rebase.autosquash). Installs as the `git absorb` SUBCOMMAND, so it shadows nothing and needs no alias.
# …and when it is NOT on PATH, look where git itself looks (#424). The Debian family
# packages git subcommands into git's exec-path — its `lib/git-core`, `libexec/git-core`
# elsewhere — and keeps that directory off PATH on purpose, because git dispatches
# `git absorb` by looking there itself. So `command -v git-absorb` misses on a box where
# the tool is installed and the only supported way to call it works. This line used to say
# no mainstream package did that; Kali's git-absorb 0.6.17-2+b4 ships the exec-path binary
# and a man page and nothing else, and the wrong claim cost us #424.
# THE ZERO-FORK CONTRACT HOLDS, which is why this can live in the interactive hot path at
# all: $commands is zsh's builtin PATH hash (no `command -v` subshell), the candidate dirs
# are DERIVED from where git itself resolves rather than spelling a distro path (audit §5c:
# name the prefix, don't spell it), and the whole block is skipped when the PATH probe
# already hit — so a non-Debian shell pays nothing and a Debian one pays a hash lookup and
# at most three stats. $GIT_EXEC_PATH, when set, is consulted EXCLUSIVELY, because that is
# what it means to git: it REPLACES the compiled-in exec-path rather than adding to it.
# Verified — with the override pointed at an empty directory, `git absorb` answers "'absorb'
# is not a git command" even though the default exec-path still holds the binary. Treating it
# as one more candidate therefore set the flag for a subcommand git could no longer dispatch,
# while core-doctor (which asks `git --exec-path`, and so inherits the override) correctly
# said absent — re-creating on a new axis the very flag-vs-doctor disagreement this block
# exists to remove. Shipped that way in #503 and corrected here.
# core-doctor remains the AUTHORITY: it asks `git --exec-path` outright — one fork, once per
# report, which a one-off command can afford — so it is also right about a git built with
# its libexec outside its own prefix, where this approximation is not. The two are kept in
# step deliberately: #425 is the reminder that a HAVE_* flag and the doctor disagreeing
# about the same box is itself a bug.
# EXPORTED, not merely set: git reads GIT_EXEC_PATH from its ENVIRONMENT, so an unexported
# shell parameter of that name is invisible to it. `${(t)…}` is zsh's type string — a plain
# assignment gives `scalar`, `export` (or an inherited environment entry) gives
# `scalar-export` — and it is a parameter-flag lookup, so the no-fork rule survives. Without
# this the mirror of the bug above appears: the flag would honour an override git ignores and
# report absent while `git absorb` and core-doctor both work.
if [[ -z ${HAVE_GIT_ABSORB:-} && -n ${commands[git]:-} ]]; then
  if [[ -n ${GIT_EXEC_PATH:-} && ${(t)GIT_EXEC_PATH} == *export* ]]; then
    [[ -x $GIT_EXEC_PATH/git-absorb ]] && HAVE_GIT_ABSORB=1
  else
    for _gx in "${commands[git]:h:h}"/{lib,libexec}/git-core; do
      [[ -x $_gx/git-absorb ]] && { HAVE_GIT_ABSORB=1; break; }
    done
    unset _gx  # file top level — no function scope to contain it
  fi
fi
# Both branches above can set the flag without _have ever having returned true for
# `git-absorb` (the exec-path hit is invisible to `command -v`), and the PATH-hit case set
# it via _have. One idempotent line covers all three, so the ledger agrees with the flag.
[[ -n ${HAVE_GIT_ABSORB:-} ]] && _CORE_PROBED[git-absorb]=1
# The ledger entries use the CANONICAL row name, which is what core-doctor keys on. On
# Debian the ladder above probed `fd` (0, absent) and then `fdfind` (1) — so without this,
# the canonical `fd` row would carry the ladder's 0 and read as "installed but not wired"
# on every Debian-family box, which is exactly backwards.
[[ -n ${FD_BIN:-} ]] && { HAVE_FD=1; _CORE_PROBED[fd]=1; }
[[ -n ${BAT_BIN:-} ]] && { HAVE_BAT=1; _CORE_PROBED[bat]=1; }
# BROWSER needs no ledger entry: there is no single canonical name to probe (w3m/lynx/
# links2/links/elinks all qualify), which is exactly why the doctor has no browser row.
[[ -n ${BROWSER_BIN:-} ]] && HAVE_BROWSER=1  # terminal web browser (20-aliases.zsh: web + headless BROWSER)

# ── Probed, deliberately unflagged — the ledger is the whole record (#694) ────
# Each line below is a tool Core detects for core-doctor's benefit and nothing else. The
# reason is per-tool and stated per-tool; the shared half is that a flag nobody reads is a
# global in every interactive shell that can only ever go stale.
_have delta                         # git's pager, wired in git/gitconfig — a CONFIG file, which
                                    # cannot read a shell parameter, so the flag never had a reader
_have gron                          # greppable JSON — own command, no alias. Its flag's only
                                    # reader was ever a TEST fixture, which is not a consumer;
                                    # that assertion reads the ledger directly now (#694 review)
_have gum                           # 05-ui.zsh's helpers probe gum LIVE with `command -v`, on
                                    # purpose (they must work before band 00 has run), so they
                                    # never read a flag — see the note at the top of that file
_have jq                            # JSON processor (gron greps; jq transforms — complements).
                                    # No Core module gates on it; dotfiles-Defense probes jq
                                    # itself, in its own role-layer namespace
_have jc                            # command output -> JSON (`ps aux | jc --ps`, `jc dig …`) — own
                                    # command, no alias: the "structure" verb ahead of jq's
                                    # "transform". Nothing reads a flag, so none is set (#1208)
_have sd                            # regex find/replace — own command, no alias (the regex
                                    # complement to rg=text, ast-grep=syntax, gron=JSON)
_have ast-grep                      # AST-aware structural search/rewrite — own command, no alias.
                                    # Opt-in; inert without the binary
_have yq                            # YAML/JSON/XML processor (the jq of YAML)
_have jnv                           # interactive jq-filter editor + collapsible JSON viewer — own
                                    # command, no alias (the "explore" verb to jq's "transform"
                                    # and gron's "grep"). Opt-in; inert without the binary
_have lnav                          # log reader — merges timelines, autodetects formats, runs SQL
                                    # over records; own command, no alias (bat/rg read lines,
                                    # jq/gron read JSON; nothing else reads a log AS a log)
_have hyperfine                     # benchmarking (the perf note at the top of this file uses it;
                                    # scripts/bench-core.sh probes the binary directly)
_have watchexec                     # run a command when files change — own command, no alias (the
                                    # EVENT-driven sibling to viddy's time-driven watch and
                                    # hyperfine's measured repeat). Opt-in; inert without the binary
_have shellcheck                    # shell linter (own command — no alias)
_have shfmt                         # shell formatter (own command — no alias)
_have sesh                          # smart tmux session manager — drives Ctrl-G (35-fzf.zsh) and
                                    # prefix+f (tmux/scripts/tmux-sesh.sh). BOTH probe `sesh` with
                                    # `command -v` themselves and fall back to find+fzf, so neither
                                    # ever read the flag this line used to set

# The PATH the flags above were decided against. Kept ONLY so core-doctor can name which
# directory joined late when it reports an unwired tool — the ledger, not this, is what
# says whether detection ran. One assignment, no fork.
typeset -g _CORE_PROBE_PATH=$PATH

# ── Tool env — set BEFORE the init evals below ────────────────────────────────
# starship reads its theme from the default ~/.config/starship.toml (bootstrap
# symlinks core/starship/starship.toml there), so no STARSHIP_CONFIG is needed — except on a
# home-folder install, just below.
# starship already renders the active venv, so silence Python's own prefix.
export VIRTUAL_ENV_DISABLE_PROMPT=1
# atuin binds NOTHING automatically — 40-bindings.zsh owns Ctrl+E (atuin TUI) and
# keeps Ctrl+R on the custom fzf history widget. (Replaces --disable-up-arrow.)
export ATUIN_NOBIND=true

# starship's [sudo] marker runs `sudo -Nnv` at every prompt. A home-folder install is for people
# who may not use sudo, and there each prompt is a "command not allowed" line in the admin's log.
# So it reads a copy of the same theme with that one module off, rebuilt when the theme changes.
# The marker file is bootstrap's (_BLIB_HOME_MARKER, lib/bootstrap-lib.sh).
_core_home_starship() {
  emulate -L zsh
  local src="${XDG_CONFIG_HOME:-$HOME/.config}/starship.toml" dir="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
  local out="$dir/starship-home.toml" text on=$'\n[sudo]\ndisabled = false'
  [[ -r "$src" ]] || return 0
  if [[ ! -s "$out" || "$src" -nt "$out" ]]; then
    text="$(<"$src")"
    [[ "$text" == *"$on"* ]] || return 0 # already off, or a theme of the user's own
    [[ -d "$dir" ]] || mkdir -p "$dir"
    print -r -- "${text/"$on"/${on/false/true}}" >|"$out.$$" 2>/dev/null && mv -f -- "$out.$$" "$out" || return 0
  fi
  export STARSHIP_CONFIG="$out"
}
[[ -z ${STARSHIP_CONFIG:-} && -e "${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-core/home-only" ]] && _core_home_starship
unfunction _core_home_starship

# ── Initialise shell-hook tools ───────────────────────────────────────────────
# All CACHED via _cache_eval: the `init`/`activate` scripts these emit are static
# *text* (function defs + hook registration) for a given binary version — the
# per-shell/per-dir variation happens at RUNTIME inside the sourced hooks, not in
# the generated script — so caching the generation is safe and removes the last
# two per-shell subprocess spawns. _cache_eval regenerates whenever the binary is
# newer than the cache (e.g. after an upgrade). See the invalidation caveat above.
[[ -n ${HAVE_STARSHIP:-} ]] && _cache_eval starship starship init zsh

# Keep starship's right prompt alive. 45-plugins.zsh (loaded after this file) pulls
# in romkatv/zsh-defer to async-load the heavy plugins; zsh-defer's prompt-reset
# path blanks RPS1 (== RPROMPT), which silently wipes the right prompt starship
# just set — left prompt survives, right vanishes. Rather than depend on the
# installed zsh-defer version (current master only blanks RPS1 when it's unset,
# but older builds do it unconditionally), capture starship's RPROMPT now and
# re-assert it on every precmd so it survives the deferred-plugin load.
if [[ -n ${HAVE_STARSHIP:-} && -n ${RPROMPT:-} ]]; then
  typeset -g _STARSHIP_RPROMPT=$RPROMPT
  typeset -gi _STARSHIP_RPROMPT_TRIES=0
  autoload -Uz add-zsh-hook
  # B13: harden the workaround so it can't misbehave if zsh-defer's internals change.
  #  (1) RESTORE ONLY WHEN BLANKED — re-assert only if RPROMPT is currently empty, so we
  #      fix zsh-defer's reset but never clobber a non-empty RPROMPT an OS/local layer set
  #      on purpose (the old unconditional assignment would stomp it on every precmd).
  #  (2) SELF-REMOVE — the blank happens right after the FIRST prompt (the deferred-plugin
  #      load); a few precmds past that the guard's job is done, so it unhooks itself
  #      instead of running forever. If a future zsh-defer stops blanking RPS1 entirely,
  #      this then simply no-ops a couple of times and detaches — no lingering side effect.
  _starship_keep_rprompt() {
    [[ -z ${RPROMPT:-} ]] && RPROMPT=$_STARSHIP_RPROMPT
    ((++_STARSHIP_RPROMPT_TRIES >= 3)) && add-zsh-hook -d precmd _starship_keep_rprompt
  }
  add-zsh-hook precmd _starship_keep_rprompt
fi

# ── Command blocks: OSC 133 prompt marks + the separator rule ─────────────────
# ONE preexec/precmd pair with two jobs, because both need the SAME state — "did a
# command run" and that command's true exit code. (The A mark is the one piece that
# cannot live in a hook at all; it has its own block below, and its own reason.)
#
# (1) OSC 133 SEMANTIC PROMPT MARKS. tmux has parsed these since 3.4 and exposes
#     next-prompt / previous-prompt in copy mode (bound to ] / [ in tmux.reset.conf),
#     so "scroll up hunting for where that command started" becomes a keypress. The
#     capability is already paid for fleet-wide (the floor is Gentoo's 3.6a) and was
#     simply unused: Core emitted no OSC at all.
#
#     Only A and C are emitted, and the SUBSET is the point. `man tmux` documents a
#     dependence on exactly those two — A (\e]133;A\e\\) for previous/next-prompt, C for
#     the -o "jump to command output" variant. B (end-of-prompt) is skipped: nothing
#     documented consumes it, and it would be a second thing to keep in PROMPT.
#     D;<exit> is emitted anyway: it is free from the exit code captured below, and is
#     what non-tmux OSC 133 consumers read for per-command status.
#
#     C and D are HOOK OUTPUT — `print` is a builtin, so emission is fork-free; -rn,
#     since a trailing newline would open a blank line above every prompt; ST terminator
#     (\e\\), which is what tmux documents, not BEL; and NOT wrapped in %{…%}, because
#     this is output and not a prompt string. A is the exception and lives in $PROMPT —
#     see the block below for why that is measured rather than preferred. No ZLE widget
#     anywhere, so none of this can collide with zsh-vi-mode.
#
# (2) The SEPARATOR RULE (Pass 2, P12): a thin full-width rule above each prompt that
#     FOLLOWED a command, colored by its exit status — the muted rule tone on success,
#     the error tone on failure (role_rule / role_err in theme/palette.toml; the line
#     itself is generated). Scan the left edge for red to find what broke. STARSHIP-ONLY
#     (it is a prompt cosmetic), where the marks must work on a bare box and over SSH —
#     so the hooks live OUTSIDE the HAVE_STARSHIP gate and only the rule stays inside it.
#     One code path, two independently-gated outputs.
#
# A bare Enter is still a jump target (the A mark is in PROMPT, so every prompt carries
# it) but emits no D and draws no rule — those describe a command that actually ran.
#
# WHERE THE MARKS STAND DOWN — decided ONCE here, so the per-prompt cost is one
# parameter test:
typeset -g _CORE_OSC133=1
# Ghostty auto-injects its own shell integration, which already marks prompts — but into
# the INITIAL shell ONLY, while GHOSTTY_SHELL_FEATURES is EXPORTED and therefore reaches
# the tmux server and every pane it spawns. Standing down on the variable alone would
# silence Core's marks in exactly the place they are used, with nothing else marking
# there. So stand down only OUTSIDE tmux, where Ghostty's marks really are present to be
# doubled; inside tmux Core is the only emitter and keeps the job.
[[ -n ${GHOSTTY_SHELL_FEATURES:-} && -z ${TMUX:-} ]] && _CORE_OSC133=
# A consumer that does not parse OSC (TERM=dumb — Emacs M-x shell) would render the
# sequence as literal `]133;A` garbage above every prompt.
[[ ${TERM:-} == dumb ]] && _CORE_OSC133=

# ── The A mark lives in $PROMPT, not in a hook — MEASURED, not preference ─────
# zsh's prompt preamble is \r, SGR resets, then ED (\e[J — "erase from the cursor to the
# end of the screen"), and tmux drops a line's prompt flag when that line is cleared. An A
# emitted from precmd lands on the very line the prompt is about to be drawn on, so the ED
# that follows wipes the mark before the prompt is even visible: measured on tmux 3.7b,
# previous-prompt then does not move AT ALL — the feature looks implemented and does
# nothing. Embedding it in PROMPT as a ZERO-WIDTH %{…%} escape means it is re-emitted on
# every prompt DRAW, after that ED, so the flag survives; it is also why every other shell
# integration marks prompts this way. C and D are unaffected and stay in the hooks:
# nothing reads them back off the grid, so being cleared costs them nothing.
#
# The companion half is in 45-plugins.zsh: zsh-transient-prompt REDRAWS each finished
# prompt as a collapsed ❖, which is a fresh ED over the line that carried the mark — so
# the transient string carries $_CORE_OSC133_MARK too, or scrollback (the thing you jump
# THROUGH) would lose every mark the moment its command finished.
typeset -g _CORE_OSC133_MARK=
if [[ -n ${_CORE_OSC133:-} ]]; then
  _CORE_OSC133_MARK=$'%{\e]133;A\e\\%}'
  # APPENDED, so it runs AFTER starship_precmd: starship re-sets PROMPT wholesale on every
  # precmd, so a mark applied before it would be discarded again each time. Idempotent —
  # the compare is QUOTED, matching the mark as a literal string rather than as a pattern —
  # because on a box without starship PROMPT is static and would otherwise grow one mark
  # per prompt, forever.
  _core_osc133_prompt() {
    local -i rc=$? # transparent to $?, like _core_atuin_daemon_guard below
    [[ $PROMPT == "$_CORE_OSC133_MARK"* ]] || PROMPT=${_CORE_OSC133_MARK}${PROMPT}
    return $rc
  }
  precmd_functions=(${precmd_functions:#_core_osc133_prompt} _core_osc133_prompt)
fi

# ── Never draw a prompt on the alternate screen (inside tmux) ─────────────────
# A full-screen program that dies without restoring the terminal (a killed TUI, a pager
# whose cleanup never ran) leaves the pane on the ALTERNATE screen, and the shell carries
# on there. Nothing written on the alternate screen enters tmux's history, so every
# command after it scrolls away for good; and tmux 3.8's default WheelUpPane hands the
# wheel to an alternate-screen pane instead of entering copy mode, so it cannot even be
# scrolled. A prompt is proof no full-screen program owns the pane, so leave the
# alternate screen before drawing one. `?1047l`, not `?1049l`: it switches back WITHOUT
# restoring a saved cursor, and tmux ignores it on a pane already on the main screen, so
# on a healthy pane it is a no-op. tmux-only: there the behaviour was measured.
if [[ -n ${TMUX:-} && ${TERM:-} != dumb ]]; then
  _core_altscreen_guard() {
    local -i rc=$?
    print -rn -- $'\e[?1047l'
    return $rc
  }
  # FIRST, so the command-block rule below lands on the main screen too.
  precmd_functions=(_core_altscreen_guard ${precmd_functions:#_core_altscreen_guard})
fi

# Register only when the pair has work to do: marks stood down AND no starship means a
# box must not carry the hooks at all.
if [[ -n ${HAVE_STARSHIP:-} || -n ${_CORE_OSC133:-} ]]; then
  typeset -gi _CMD_BLOCK_RAN=0
  _cmd_block_preexec() {
    [[ -n ${_CORE_OSC133:-} ]] && print -rn -- $'\e]133;C\e\\' # command output starts here
    _CMD_BLOCK_RAN=1                                           # last, so the hook returns 0
  }
  _cmd_block_precmd() {
    local ec=$?                               # captured FIRST — real command exit code
    if (( _CMD_BLOCK_RAN )); then
      _CMD_BLOCK_RAN=0
      [[ -n ${_CORE_OSC133:-} ]] && print -rn -- $'\e]133;D;'"$ec"$'\e\\'
      if [[ -n ${HAVE_STARSHIP:-} ]]; then
        local w=${COLUMNS:-80} col
        # core:theme:gen sep-rule-colors
        if (( ec == 0 )); then col='%F{#414868}'; else col='%F{#f7768e}'; fi
        # core:theme:end sep-rule-colors
        print -rP -- "${col}${(l:w::─:)}%f"
      fi
    fi
    # Hand back the command's status rather than the last print's. BELT AND BRACES, and
    # measured as such rather than assumed: zsh saves and restores $? around EACH hook in
    # precmd_functions, so on 5.9 a later hook (starship_precmd included) sees the command's
    # code no matter what this one returns, a non-zero return does NOT stop the rest of the
    # chain, and it does not reach the prompt's own %(?..) either. So this fixes nothing
    # today — it states the contract the D;<exit> mark above depends on, in the same shape
    # _core_atuin_daemon_guard already uses, and costs one integer.
    return $ec
  }
  # Registered by editing the hook arrays DIRECTLY rather than via add-zsh-hook: the
  # precmd line already had to, for ORDER, and now that this block runs on a box with no
  # starship, autoloading add-zsh-hook for the preexec line would be the ~1ms of startup
  # the atuin guard below refuses to pay for a single registration.
  preexec_functions=(${preexec_functions:#_cmd_block_preexec} _cmd_block_preexec)
  # Our precmd runs FIRST. The reason this line has always given — "so $? is the command's
  # exit code, not starship_precmd's" — does not survive measurement: zsh restores $? around
  # every hook, so position buys nothing there. What it does buy is OUTPUT order — the rule
  # and the D mark belong above whatever a later hook prints, not interleaved with it.
  # NB "FIRST" is first among the hooks Core registers HERE: direnv (initialised below)
  # PREPENDS its own, so on a box with direnv _direnv_hook sits ahead of this one. That is
  # unchanged from when direnv was hooked at band 80, and it is harmless — _direnv_hook
  # prints nothing on the common path, so the rule and the D mark still lead the output.
  precmd_functions=(_cmd_block_precmd ${precmd_functions:#_cmd_block_precmd})
fi

[[ -n ${HAVE_ZOXIDE:-} ]] && _cache_eval zoxide zoxide init zsh
# mise: the chpwd-hook activation, now cached. The hook still resolves tools live
# per-dir; only the activation script's *generation* is cached. The shims dir is
# ALREADY on PATH, behind ~/.local/bin, from the band-00 bindir list above — for
# detection only (#1257): this activation puts the real install dirs ahead of it, so
# the shims never decide which binary runs. (If you'd rather run THROUGH the shims —
# mise/config.toml has experimental=true — switch to `mise activate zsh --shims` and
# drop this line; pick ONE deliberately.)
[[ -n ${HAVE_MISE:-} ]] && _cache_eval mise mise activate zsh
# atuin: init script is static text; ATUIN_NOBIND (set above) is read at generation, so
# salt the cache on it — flipping ATUIN_NOBIND now busts the cache instead of serving stale.
[[ -n ${HAVE_ATUIN:-} ]] && _cache_eval --salt "${ATUIN_NOBIND:-}" atuin atuin init zsh

# direnv: `direnv hook zsh` emits a static `_direnv_hook` plus its hook registration —
# deterministic for a given binary — so it caches exactly like the three lines above. Seven
# os/*.zsh copies carried this until #449; nothing in it is OS-specific, and the copies had
# already drifted (one suppressed the generator's stderr in its fallback arm, the others did
# not, and two carried only half the block).
#
# HERE, at band 00, and NOT with the gh/uv/ty completions in 45-plugins.zsh. Not a
# preference: this registers a HOOK, not a compdef, so it gains nothing from waiting for
# 10-options.zsh's compinit, and it belongs beside the three hook inits above — one file
# that owns "the shell's per-directory hooks", which is the whole content of #449. It had a
# louder reason until v5: band 45 was profile-gated (the loader ceilinged `minimal` at 30),
# so filing it there stopped .envrc files loading outright on every lean host. #677 deleted
# CORE_PROFILE, so that half is gone — the placement is unchanged, the argument is not, and
# scripts/test-core.sh says so where it asserts this.
#
# LAST of the four inits, also on purpose. direnv PREPENDS _direnv_hook to precmd_functions
# AND chpwd_functions, and mise's activation prepends its own hook the same way — so
# whichever is sourced LAST runs FIRST. Sourcing direnv after mise/atuin therefore
# reproduces the exact order these hooks had while direnv was hooked from the OS layer at
# band 80: direnv's per-dir env resolves before mise's, which is what an .envrc that pins
# tool versions expects. Moving this line above the mise line inverts that with no visible
# symptom until a project disagrees with its own .envrc — so scripts/test-core.sh asserts
# the relative line order outright.
#
# No HAVE_DIRENV guard, unlike the three lines above: _cache_eval already bails on an absent
# binary via ${commands[…]}, so a flag would be a second guard on the same fact, checked in
# the only place that consumes it — and nothing else would read it.
#
# INHERITED CAVEAT, unchanged from the os-layer copies and worth knowing when a prompt turns
# noisy: the generated hook bakes in direnv's RESOLVED path, and the cache is invalidated by
# binary mtime (see the note on _cache_eval above). Move direnv to a prefix whose binary is
# OLDER than the cache and the stale hook evals a path that no longer exists, once per
# prompt. `unset` the cache file to recover.
_cache_eval direnv direnv hook zsh

# ── tool-native completions: gh / uv / ty, GENERATED here and autoloaded from fpath ──
# These used to sit in 45-plugins.zsh as `_cache_eval`, which sourced them into every shell.
# They are here now for one reason: the fpath directory must be POPULATED BEFORE compinit
# scans it, and compinit runs in 10-options.zsh. Band 00 is the only band that is guaranteed
# to precede it.
#
# Nothing here calls compdef, so the old objection to band 00 — compdef does not exist until
# compinit has run — no longer applies: generation writes a file, and the completion system
# picks it up on its own. The compdef that IS still needed, to keep these in front of
# carapace's bridged versions, stays at band 45 where carapace is; see the note there.

_cache_completion gh gh completion -s zsh
_cache_completion uv uv generate-shell-completion zsh
_cache_completion ty ty generate-shell-completion zsh

# ── atuin daemon (OPT-IN) — degrade to direct writes when it isn't reachable ───
# atuin's daemon owns the SQLite writes and shells talk to it over a unix socket, which
# relieves the DB-lock contention every shell and every tmux pane otherwise pays. On the
# systemd path with the history DB on a local disk that is now MEASURED, not borrowed:
# p50 ~1.55x and p95 ~2.3x faster on `history start` — the call the prompt actually blocks
# on — across three runs, with p99 faster in every one but by an unstable 1.4-3.3x, so quote
# the tail as a direction and not a figure (dotgibson/dotfiles-core#352). Two caveats that
# change what may be quoted. Storage decides whether the tail is even visible: on tmpfs
# the same harness gives coin-flip noise, and the win grows with how slow the filesystem
# is. And figures that time `history start` + `history end` together are TOTAL WRITE WORK,
# not latency — the hook backgrounds `end` — and their p99 remains unresolved. Say which
# metric a number is (scripts/research/bench-atuin-daemon.sh reports the two separately; full
# numbers, hosts and what is still unmeasured in the config). Core
# ships the [daemon] block OFF (core/atuin/config.toml); a machine opts IN from its OS
# layer (os/<os>.zsh) or host layer (99-local) with atuin's own env overrides —
# ATUIN_DAEMON__ENABLED=true, plus ATUIN_DAEMON__AUTOSTART=true where nothing else
# supervises the daemon (Alpine/macOS). The LAUNCHER is OS-native and lives there too.
#
# What this guards, precisely — the distinction matters, so no overclaiming: with the
# daemon enabled and its socket ABSENT or STALE (the file survived a crashed daemon,
# nothing listening), atuin does NOT fall back to a direct write. Measured on 18.19.0:
# `atuin history start` exits 0, prints a well-formed history id, writes nothing to
# stderr — and DISCARDS the entry. No error, no fallback, no row. Verified for an absent
# socket, a stale socket file, and with and without --hook; the daemon-off control writes
# every row. (It also makes the dead-socket path benchmark FASTER than a direct write,
# 4.17 ms vs 8.27 ms mean, because it is timing a no-op.) Upstream: atuinsh/atuin#3561 —
# and note the direction of travel, because everything below is premised on this ONE fact:
# 18.16.1 failed LOUDLY (empty ATUIN_HISTORY_ID, which then crashed `history end`), 18.19.0
# fails silently. It has moved once, so it can move again, so it is MEASURED rather than
# assumed: scripts/research/verify-atuin-guard.sh measures it, and
# .github/workflows/atuin-guard-verify.yml runs that against whatever atuin upstream ships,
# filing an issue when the answer changes: weekly, but only once upstream has released past
# the anchors below (it re-asked a settled question every week until #687, then waited on a
# manual dispatch nobody made). /tool-scout carries the judgment half.
#
# The line below is the MACHINE-READABLE anchor both of them compare against — one line, at
# column 0, with nothing but the value after the `=`. It exists because grepping the prose
# above is how a detector silently starts comparing against the wrong number: that paragraph
# also names 18.16.1, and a re-verification that measures against the wrong version is worse
# than one that never runs. Editing it is a CLAIM that the premise was re-measured at that
# version — not a version bump. Last re-measured 2026-09-24: one atuin-guard-verify dispatch
# against upstream's then-latest 18.23.0 (run 35956975589, checksum + build-provenance
# verified), `holds` — the report job skipped, which is that verdict (#1158; 18.22.0 was #1045).
#
# 18.22.0 RAISES THE STAKES; it does not lower them. That release moves history DELETION into
# the daemon (atuin #4045), moves SYNC into it (#4055), and adds command-output capture with a
# periodic flush (#4070). More function behind the socket means a dead-socket window costs more
# than the one history row it cost on 18.19.0 — so the guard is worth more now, not less.
# It also adds a SECOND socket under /tmp/atuin-$UID (pty-proxy), in the same directory as this
# guard's first candidate. That is not a collision: the candidate list below names `atuin.sock`
# explicitly, so it probes the history daemon's socket and no other. Stated because the next
# reader will otherwise have to re-derive it from the candidate list.
#
# 18.23.0 goes further the same way: an FTS index over captured command output, and a sync
# engine in place of the event bus, both behind the socket. It adds no client-side spool and no
# fallback to a direct write (the one PR that would have changed the client's connect shape,
# atuin #4168, closed unmerged), so a dead socket still discards, and this guard is still the
# only thing that notices. atuin #3382 (accept-but-silent) is still open too, so the steer away
# from socket activation below stands.
# CORE_ATUIN_GUARD_VERIFIED_AGAINST=18.23.0
#
# ...AND THEN, AT 18.28.0, THE DISCARD PREMISE MOVED. The atuin-guard-verify dispatch against
# 18.28.0 (2026-12-12) came back `moved` and filed dotgibson/dotfiles-core#1326: with the daemon
# enabled and its socket unreachable, atuin no longer discards — it WRITES THE ROW LOCALLY and, in
# plain mode, warns on stderr. So above some release between 18.23.0 (last measured discarding) and
# 18.28.0 (first measured keeping), the data-loss window this watchdog exists to close is gone, and
# worse than redundant: its degrade path exports ATUIN_DAEMON__ENABLED=false, which under autostart
# deletes the only launcher Alpine/macOS have (see that branch). So the guard is now VERSION-GATED —
# it stands down on an atuin new enough that losing the daemon loses no history. The anchor above is
# unchanged on purpose: it records the last version the discard premise was measured to HOLD at, and
# it still does hold there. The line below is the SEPARATE boundary the gate reads — the version at
# or above which discard was measured GONE. The 18.24–18.27 gap is unmeasured, so the gate is
# conservative: it keeps the guard active below this boundary and stands down only at/above it,
# failing toward keeping history. The real source of truth the code compares against is the
# _CORE_ATUIN_DISCARD_FIXED_AT typeset in the guard; this comment mirrors it for the scout, and the
# two must carry the same value.
# CORE_ATUIN_DISCARD_FIXED_AT=18.28.0
#
# ONE ANCHOR PER PREMISE. The autostart handling below rests on a DIFFERENT upstream fact,
# measured by a different mode (`--premise autostart`) and reported under its own issue title,
# so it gets its own line rather than borrowing this one — otherwise re-measuring either
# premise would silently re-date the claim about the other.
#
# AND AT 18.23.0 THAT PREMISE STILL DOES NOT HOLD, which is why this anchor and the one above
# carry the same version and opposite verdicts. First measured on 18.22.0 with the `wedged` arms
# the harness had been missing (#1091, run 35171886253); re-measured 2026-09-24 on 18.23.0 (run
# 35956975589, #1177), unchanged: `absent` and `stale` both spawn a daemon
# and land their row, and `wedged` — a daemon alive but not serving — does not, blocking on the
# pidfile lock and exiting 1 (atuinsh/atuin#4114, #1102). The anchor still records what was last
# measured, which is what it is for; the verdict lives in the code below, which no longer stands
# down under autostart.
# CORE_ATUIN_AUTOSTART_VERIFIED_AGAINST=18.23.0
#
# So this guard is DATA-LOSS PREVENTION, not a latency optimisation: keep probing (see the
# throttle below) and, the first time nothing is listening, force the daemon off for THIS shell
# so atuin really does write SQLite directly. Mostly silent by design — but what a missing daemon
# would otherwise cost is the history itself, not milliseconds.
#
# What it does NOT guard: an ACCEPT-BUT-SILENT socket — something is listening (systemd
# socket activation holding the socket while the daemon behind it is dead or wedged) and
# the connect succeeds, so no cheap shell-side probe can tell it from a healthy daemon.
# That is the shape of upstream atuinsh/atuin#3382's indefinite freeze, and it is why
# core/atuin/config.toml recommends the plain always-running unit over the .socket
# variant, and `autostart = true` (atuin health-checks its own daemon) where there is no
# service manager. Proving liveness would mean a bounded application-level request on the
# startup path — a fork and a timeout per shell, which this file exists to avoid.
#
# It is a WATCHDOG, not merely a startup probe — because the silent-discard behaviour above is
# what makes that difference load-bearing. A daemon that dies mid-session costs that shell not
# latency but EVERY command it runs afterwards, unrecorded and unannounced; on a long-lived tmux
# session (especially with Linger=no, where the daemon stops with the last login session) that is
# how a day of history disappears with no symptom until you go looking for a command you know you
# ran — dotgibson/dotfiles-core#366. So the hook STAYS on precmd and re-probes, THROTTLED: a real
# connect(2) at most once every $_CORE_ATUIN_DAEMON_INTERVAL seconds, behind a clock comparison,
# so the per-prompt cost in the healthy case is one arithmetic expression over three integers.
# That is the honest version of this file's startup-cost discipline: what it forbids on the prompt
# path is an UNCONDITIONAL syscall, not the compare that decides whether to make one. Measured
# here, the probe itself is ~0.06-0.10ms against a local unix socket (the zmodload after the first
# is ~8us), so the window could be far shorter than it is. It is 60s because precmd fires per
# PROMPT, not per second — an idle pane pays nothing and records nothing, so the probe rate is
# already bounded by how fast you type — and because the throttle's real job is the case where
# connect(2) is NOT cheap: a socket path on a networked or wedged filesystem, where it can block
# with no timeout available to us. CORE_ATUIN_PROBE_INTERVAL is the escape hatch for that box.
#
# DEGRADATION IS ONE-WAY. The first failed connect disables the daemon for this shell and unhooks
# the guard for good; it never re-enables. Direct writes always work, so a false positive costs
# only the lock relief until the next shell — the same asymmetry the zsh/net/socket fallback below
# is decided on. That is also why a probe landing in the shipped unit's RestartSec=3 gap is allowed
# to degrade a shell that would have recovered: during that gap atuin IS discarding, so degrading
# is the right answer even when it is early. Re-enabling would mean trusting, on the prompt path
# and for the rest of the session, a socket we just watched lie. Note what that rests on: DISCARDING,
# not merely "the row does not land now". An atuin that SPOOLED the entries and replayed them on the
# next successful write would leave the same absence behind and invert this reasoning — one-way would
# then be the wrong default. verify-atuin-guard.sh's closing daemon-off arm is what watches for that
# (a delta above one), and it is the cheapest half: a spool only a live daemon would drain is out of
# reach without spawning one, so /tool-scout carries the rest as an upstream question (#383).
#
# IT WARNS EXACTLY ONCE, AND ONLY MID-SESSION. A shell already degraded at its first prompt says
# nothing — nothing changed under the user, and the machines that simply do not run the daemon
# must not learn a new line of startup noise. A shell that HAD a working daemon and lost it prints
# one _core_warn line, because its history plumbing changed under a session that is still open.
# _CORE_ATUIN_DAEMON_WAS_UP is the entire discriminator on the DEGRADE path, and "once" is
# structural (that path unhooks before it warns), not a second flag to keep in sync.
#
# The AUTOSTART path warns once too, and structurally for the same reason, but its discriminator
# has to be a different one. A shell under autostart legitimately finds the socket unreachable at
# its first prompt — nothing has run yet, so nothing has spawned the daemon — and WAS_UP would
# stay unset through exactly the wedge that needs announcing. It reads the pidfile instead; see
# the branch itself for why that is both precise and fork-free.
#
# THE CLOCK, at load position 00. $EPOCHSECONDS is a zsh/datetime parameter and 60-update.zsh —
# fragment 60 — is what loads that module, AFTER this file. It does not matter: the hook's BODY
# first runs at the first precmd, by which point every fragment has been sourced, so in a normal
# shell EPOCHSECONDS is already there and costs this file nothing. Loading zsh/datetime here
# instead would be a module load on every interactive shell to buy an answer that is already free.
# Where it is genuinely absent — the unit tests source this file alone, with no fragment 60 to
# load the module — ${EPOCHSECONDS:-SECONDS} falls back to $SECONDS (seconds since this
# shell started, a builtin parameter, no module). Both are fork-free integers that only go up,
# which is all a throttle needs; the guard's gate handles the fact that they share no epoch.
#
# NOT gated: `atuin init zsh` above. That script is daemon-agnostic — the daemon is used
# at COMMAND time by the hooks it registers — so gating it would only cost the Ctrl+E TUI.
# Runs at the FIRST precmd, not at source time — and then, throttled, for the life of the
# shell: the OS (80) and host (99) fragments load
# AFTER this file, so the opt-in env isn't set yet while 00-tools.zsh is being sourced.
# A named function (not an inline hook body) so scripts/test-core.sh can drive it directly.
# precmd_functions is edited DIRECTLY (the same idiom as the _cmd_block_precmd reorder
# above) rather than via add-zsh-hook: on a box with atuin but no starship, autoloading
# add-zsh-hook for this one registration is a measurable ~1ms of shell startup — the exact
# cost this file exists to avoid — and APPEND is all we need. Appending also keeps the
# `$?`-sensitive hooks (_cmd_block_precmd, starship_precmd) first, where they must be.
# The guard's whole state — grepping _CORE_ATUIN_DAEMON_ returns all of it. Declared
# unconditionally, like the function itself; only the precmd REGISTRATION below is
# HAVE_ATUIN-gated, because scripts/test-core.sh drives the guard on a box with no atuin and a
# test that has to construct the state it then asserts on proves nothing. Two typesets, ~1us
# each: the entire startup cost of turning the probe into a watchdog.
#   _INTERVAL  seconds between real connects — and, in the gate below, the largest clock jump the
#              throttle will believe. Seeded with the DEFAULT here and re-resolved from
#              CORE_ATUIN_PROBE_INTERVAL inside the guard, NOT read from the environment at this
#              point: os/<os>.zsh (80) and 99-local.zsh (99) load AFTER this file, so a
#              per-machine knob is not set yet while 00-tools.zsh is being sourced — the same
#              load-order fact that puts the whole probe on the first precmd. Reading it here
#              would silently ignore every override written in the layer that would actually
#              write one. A garbage or negative value evaluates to <= 0 under `typeset -gi`,
#              which means "probe every prompt": fail-safe, in the direction that keeps history.
#   _NEXT      earliest clock value at which the next connect may happen. 0 = due now, which is
#              why the FIRST precmd probes undelayed. The tests back-date it to time-travel.
typeset -gi _CORE_ATUIN_DAEMON_INTERVAL=60
typeset -gi _CORE_ATUIN_DAEMON_NEXT=0
_core_atuin_daemon_guard() {
  local -i _rc=$? # FIRST line: emulate resets $?. The hook is PERSISTENT now, so a precmd an OS
                  # (80) or host (99) fragment appends AFTER it would otherwise see our return
                  # value instead of the user's command status. Two integer ops buys that
                  # transparency for good; the one-shot never had to care.
  emulate -L zsh
  # THROTTLE — the whole per-prompt cost of the healthy case: one arithmetic expression over three
  # integers. No fork, no subshell, no syscall, and no parameter EXPANSION beyond the clock read
  # (inside (( )) a bare name IS the parameter). The second conjunct is the one that matters:
  # honour the deadline only while it is at most one interval away. A deadline further out than
  # that does not mean we are early, it means the CLOCK moved under us — a backwards NTP step, a
  # resume from suspend, or the EPOCHSECONDS/SECONDS fallback changing source mid-shell (they
  # share no epoch) — and honouring it would park the watchdog for the length of the jump,
  # silently, which is the exact failure this hook exists to end. Every skew case therefore falls
  # through to a probe: wrong in the cheap direction, never in the expensive one.
  local -i now=${EPOCHSECONDS:-SECONDS} # ${:-} yields the literal NAME; -i evaluates it
  (( now < _CORE_ATUIN_DAEMON_NEXT &&
     _CORE_ATUIN_DAEMON_NEXT - now <= _CORE_ATUIN_DAEMON_INTERVAL )) && return $_rc
  # STAND-DOWN, permanently. Both conditions are settled by the time the first precmd runs (80 and
  # 99 have been sourced), and a machine that never opted in must not carry even the compare above
  # for the life of the shell — so this UNHOOKS rather than returning.
  # The truthy set is config-rs's (the crate atuin parses this env with), not just "true":
  # someone who writes ATUIN_DAEMON__ENABLED=1 has opted in as far as atuin is concerned,
  # so the guard must agree or it silently sits out exactly when it is needed. AUTOSTART means
  # atuin supervises the daemon itself, so an absent socket there is a cue to start one, not a fault.
  # That last clause covers Alpine and macOS — two of the eight machines, for whom it is the ONLY
  # mitigation — and it is now MEASURED rather than assumed (#402). It has its own mode, its own
  # anchor above and its own issue title, because its remedy is nothing like the discard premise's:
  # `scripts/research/verify-atuin-guard.sh --premise autostart` spawns a real daemon and owns its teardown,
  # and the (dispatch-only) atuin-guard-verify workflow runs it as a separate job. On 18.19.0, again on
  # 18.21.0 (2026-09-03) and again on 18.22.0 (2026-09-16) — all four arms spawn and land a
  # row, INCLUDING over the stale socket a crashed daemon leaves — the client unlinks it first,
  # which `atuin daemon start` on its own does not.
  #
  # ...AND THE STAND-DOWN THOSE FOUR ARMS USED TO JUSTIFY IS GONE, because a fifth and sixth
  # arm measured the shape they could not reach. A daemon whose PID is ALIVE but which is not
  # serving its socket is neither `absent` (no socket) nor `stale` (a socket file with no
  # process): atuin decides whether to autostart from the PIDFILE alone, so a live-but-wedged
  # pid blocks its own replacement indefinitely. Measured on 18.22.0 (#1091, run 35171886253),
  # and it is worse than upstream's own report: the client does not merely decline to spawn, it
  # BLOCKS on the pidfile lock and then exits 1 —
  #     ERROR error=timed out waiting for lock at …/atuin/atuin-daemon.pid
  # while `absent` and `stale` both still spawn and land their row. So autostart heals every
  # shape except the one where nothing else is watching, and on Alpine and macOS the old
  # stand-down meant nothing was.
  #
  # WHAT REPLACED IT, and why it is not simply "stop standing down". The degrade path below
  # exports ATUIN_DAEMON__ENABLED=false, and under autostart that removes the SPAWN ITSELF —
  # permanently defeating the only launcher those two machines have, which is worse than the
  # failure it would be reacting to. That trap is still live and still the reason this is not a
  # one-line deletion. The guard now PROBES under autostart and, when it finds the wedged
  # shape, WARNS without disabling anything (#1102). Nothing else about the autostart path
  # changes: a socket that is merely absent is still a cue, not a fault.
  if [[ ${ATUIN_DAEMON__ENABLED:l} != (1|t|true|y|yes|on) ]]; then
    precmd_functions=(${precmd_functions:#_core_atuin_daemon_guard})
    return $_rc
  fi
  # VERSION GATE — stand down on an atuin new enough that a lost daemon loses no history.
  # The discard premise this whole watchdog rests on MOVED at 18.28.0 (#1326, anchor above):
  # atuin now writes the row locally when the socket is unreachable, so there is no window left
  # to close — and the degrade path below would export ATUIN_DAEMON__ENABLED=false, which under
  # autostart deletes the only launcher Alpine/macOS have. So on a new-enough atuin this unhooks
  # and exports NOTHING, exactly like the opt-out and wedged paths.
  #
  # COST: one `atuin --version` fork, ONCE per shell, CACHED in _CORE_ATUIN_VERSION, and only on
  # the boxes that opted the daemon IN (the opt-out above already unhooked everyone else fork-free,
  # at the first precmd). atuin exposes its version no cheaper than this — there is no env or file
  # to read — and version does not change under a running shell, so the fork never repeats. A box
  # with no atuin on PATH, or a version we cannot parse, FALLS THROUGH to the guard: fail toward
  # keeping history, the same direction as every other branch here. The boundary is a typeset, not
  # the comment anchor, so the gate has one source of truth; they must carry the same value.
  typeset -g _CORE_ATUIN_DISCARD_FIXED_AT=18.28.0
  if [[ -z ${_CORE_ATUIN_VERSION:-} ]]; then
    local _at_vline
    _at_vline="$(atuin --version 2>/dev/null)" && typeset -g _CORE_ATUIN_VERSION=${_at_vline##* }
  fi
  if [[ -n ${_CORE_ATUIN_VERSION:-} ]]; then
    autoload -Uz is-at-least
    if is-at-least $_CORE_ATUIN_DISCARD_FIXED_AT $_CORE_ATUIN_VERSION; then
      precmd_functions=(${precmd_functions:#_core_atuin_daemon_guard})
      typeset -g _CORE_ATUIN_GUARD_STOOD_DOWN=$_CORE_ATUIN_VERSION  # core-doctor reports it
      return $_rc
    fi
  fi
  # Read ONCE per probe, beside the interval below, for the same load-order reason: 80 and 99
  # are sourced after this file, so a machine that opts into autostart in its OS layer has not
  # done so yet while 00-tools.zsh is being read. Local, not global — every consumer is inside
  # this function call.
  local -i _at_autostart=0
  [[ ${ATUIN_DAEMON__AUTOSTART:l} == (1|t|true|y|yes|on) ]] && _at_autostart=1
  # Resolve the window HERE rather than at source time, for the same load-order reason the whole
  # probe is deferred to the first precmd: 80/99 have not been sourced yet while this file is,
  # so a per-machine CORE_ATUIN_PROBE_INTERVAL would be invisible to a source-time read. Once per
  # PROBE (not per prompt), immediately before a zmodload and a connect(2) — so one parameter
  # expansion is free here, while the throttle gate above stays expansion-free. Re-resolving each
  # probe also means the knob can be changed mid-session and takes effect at the next window.
  typeset -gi _CORE_ATUIN_DAEMON_INTERVAL=${CORE_ATUIN_PROBE_INTERVAL:-60}
  # WHERE THE DAEMON LISTENS — a CANDIDATE LIST, not one expression, because upstream moved
  # the default and the old shape had no way to follow it.
  #
  # atuin PR #3910 (merged 2026-08-12, ships in 18.20.0) changes the default for
  # `systemd_socket = false` — the shape Core recommends — from
  #   $XDG_RUNTIME_DIR/atuin.sock  (→ $XDG_DATA_HOME/atuin/atuin.sock where that is unset)
  # to
  #   $TMPDIR/atuin-$UID/atuin.sock   ($TMPDIR defaulting to /tmp)
  # `systemd_socket = true` is unchanged. The atuin CLIENT got a legacy search list so it can
  # still reach an older daemon; this guard had none, and resolved exactly one path.
  #
  # The consequence of leaving it: on 18.20.0 with the plain always-running unit Core
  # recommends, the daemon binds the new path, zsocket fails, and every shell exports
  # ATUIN_DAEMON__ENABLED=false at its first precmd and unhooks the watchdog — permanently.
  # _CORE_ATUIN_DAEMON_WAS_UP is never set, so NO WARNING FIRES. It fails in the cheap
  # direction (history still lands; only the lock relief is lost), which is precisely why it
  # would go unnoticed on every systemd machine at once.
  #
  # Same shape as the git-absorb exec-path loop above: an explicit env override wins
  # outright, otherwise try each plausible location and stop at the first that answers.
  # Zero forks — every candidate is parameter expansion, and the loop body is a connect.
  #
  # STATING THE COST rather than hiding it: a genuinely-absent daemon now pays N failed
  # connects per PROBE instead of one. Each is a connect(2) to a non-existent path at
  # ~0.06-0.10ms (measured in this file's own bench), the probe is throttled to once per
  # _INTERVAL, and the degrade path is one-way — so a box with no daemon pays it at most
  # twice before unhooking for good.
  #
  # Re-resolved on EVERY probe, never cached: if XDG_RUNTIME_DIR is torn down mid-session
  # (systemd removes /run/user/$UID at the last logout — the SAME event that stops the daemon
  # under Linger=no) we must follow atuin to the path it will actually use, not keep probing
  # one nobody binds any more.
  #
  # ORDER mirrors upstream's own resolution: the 18.20.0 default first, then the two legacy
  # locations a daemon predating it would still be holding.
  #
  # ...plus a SECOND /tmp candidate, from 18.21.0 (atuin PR #4036, merged 2026-08-31): the
  # client now tries $TMPDIR/atuin-$UID/atuin.sock and THEN /tmp/atuin-$UID/atuin.sock, even
  # when $TMPDIR is set — because the daemon and the shell need not agree on $TMPDIR. A
  # systemd user unit starts with no $TMPDIR and binds /tmp; a shell that exports one (a
  # 99-local, a tmux server started under a different env, a unit with PrivateTmp=) resolved
  # only its own $TMPDIR here, probed a path nobody binds, and took the same silent one-way
  # degrade the paragraph above describes — while atuin's own client, one candidate later,
  # would have connected. Added only when $TMPDIR is set AND is not /tmp, so the common case
  # still pays one connect, and the order is upstream's (#941).
  local -a socks
  if [[ -n ${ATUIN_DAEMON__SOCKET_PATH:-} ]]; then
    socks=("$ATUIN_DAEMON__SOCKET_PATH")   # explicit config wins outright — probe nothing else
  else
    socks=("${TMPDIR:-/tmp}/atuin-${UID}/atuin.sock")
    [[ -n ${TMPDIR:-} && ${TMPDIR%/} != /tmp ]] && socks+=("/tmp/atuin-${UID}/atuin.sock")
    [[ -n ${XDG_RUNTIME_DIR:-} ]] && socks+=("$XDG_RUNTIME_DIR/atuin.sock")
    socks+=("${XDG_DATA_HOME:-$HOME/.local/share}/atuin/atuin.sock")
  fi
  # A real connect, because a stale socket FILE passes a plain -S test — which is exactly
  # the case that hangs. zsocket returns non-zero immediately when nothing is listening;
  # on success it hands back an open fd in $REPLY that we close right away. REPLY is
  # LOCAL: zsocket writes it, and clobbering the caller's REPLY from a precmd hook would
  # be a nasty little cross-talk bug — which matters MORE now than it did as a one-shot, because
  # this runs between every pair of commands for the life of the shell and read/vared/zsocket/
  # completion all live in $REPLY. `--` because the path comes from the environment.
  #
  # The daemon stays on ONLY when a connect actually succeeded. If zsh/net/socket is
  # missing (it ships with zsh everywhere the fleet runs, so this is near-dead code), we
  # fall through to the disable path rather than settling for `[[ -S $sock ]]` — trusting
  # the existence test would leave the daemon enabled on exactly the stale socket this
  # guard exists to catch. Cost of being wrong that way is the lock relief, and
  # core-doctor says so; cost of the other way is the failure mode itself.
  local REPLY sock
  if zmodload -F zsh/net/socket +b:zsocket 2>/dev/null; then
    for sock in $socks; do
      zsocket -- "$sock" 2>/dev/null || continue
      exec {REPLY}>&-
      typeset -g _CORE_ATUIN_DAEMON_WAS_UP=1 # "a connect worked here, at least once"
      typeset -gi _CORE_ATUIN_DAEMON_NEXT=$((now + _CORE_ATUIN_DAEMON_INTERVAL))
      return $_rc
    done
  fi
  # ── AUTOSTART: WARN, NEVER DISABLE ──────────────────────────────────────────────────────
  # Taken before the degrade path below, because that path's first act — exporting
  # ATUIN_DAEMON__ENABLED=false — is the one thing this branch must never do. Under autostart
  # it deletes the launcher, and these are the machines with no other one.
  #
  # AND IT MUST NOT WARN ON EVERY FRESH SHELL. precmd runs before the first command, so on a
  # box where the daemon simply has not been spawned yet the socket is legitimately unreachable
  # at this exact moment — autostart will create it on the first `history start`, which is the
  # behaviour the `absent` arms measure as healthy. Warning there would put a new line of
  # startup noise on precisely the two machines this is meant to help.
  #
  # So the discriminator is upstream's OWN broken test, read the other way round. atuin asks "is
  # the recorded pid alive" and treats yes as health; here, a live pid recorded in the pidfile
  # while nothing answers the socket is the DEFINITION of the wedge, because that is the process
  # blocking the respawn. No pidfile, or a dead pid, means autostart is simply about to do its
  # job, and this stays quiet.
  #
  # FORK-FREE, like everything else on this path: a `[[ -r ]]`, a `read` from a redirect and a
  # `kill -0` are all builtins. The numeric-glob guard is load-bearing rather than defensive —
  # `kill -0 0` signals the whole PROCESS GROUP and always succeeds, so an empty or garbage
  # pidfile would otherwise read as "wedged" on every box that has one.
  if ((_at_autostart)); then
    # Measured at the data-dir path on 18.22.0 (the socket moved in 18.20.0; the pidfile did
    # not). A path that does not exist simply yields no pid, which is the quiet direction.
    local _at_pidf="${XDG_DATA_HOME:-$HOME/.local/share}/atuin/atuin-daemon.pid" _at_praw=""
    [[ -r "$_at_pidf" ]] && read -r _at_praw <"$_at_pidf" 2>/dev/null
    local -i _at_dpid=0
    [[ "$_at_praw" == <-> ]] && _at_dpid=$_at_praw
    if ! ((_at_dpid > 0)) || ! kill -0 $_at_dpid 2>/dev/null; then
      # NOT wedged: autostart has simply not spawned yet, or the daemon is between lives. Stay
      # hooked and stay silent — but ARM THE THROTTLE before leaving. Every other exit from
      # this function either sets the deadline or unhooks, and this is the first that does
      # neither: without it a box with no daemon yet would fall through the gate and pay a full
      # candidate-list connect sweep on EVERY prompt, which is exactly the unconditional
      # syscall this file's whole startup-cost discipline forbids.
      typeset -gi _CORE_ATUIN_DAEMON_NEXT=$((now + _CORE_ATUIN_DAEMON_INTERVAL))
      return $_rc
    fi
    # Wedged. Unhook FIRST so "once" stays structural, exactly as the degrade path does — but
    # export NOTHING. The daemon setting is left exactly as the user wrote it, so the moment
    # that pid is gone the next command spawns a healthy daemon with no further help from us.
    precmd_functions=(${precmd_functions:#_core_atuin_daemon_guard})
    typeset -g _CORE_ATUIN_DAEMON_WEDGED=$_at_dpid  # core-doctor reports it, and names the pid
    local _at_msg="atuin daemon is WEDGED — pid ${_at_dpid} is alive but not serving its socket, and autostart will not replace it"
    if (($+functions[_core_warn])); then
      _core_warn "$_at_msg"
      _core_hint "kill ${_at_dpid} — the next command then starts a fresh daemon (upstream atuinsh/atuin#4114)"
    else
      print -u2 -r -- "! $_at_msg"
    fi
    return $_rc
  fi
  # DEGRADE — one way, and terminal. Unhook FIRST, so nothing below can leave the hook armed to
  # warn a second time; "once" is structural, not a fourth flag to keep in sync.
  precmd_functions=(${precmd_functions:#_core_atuin_daemon_guard})
  export ATUIN_DAEMON__ENABLED=false                           # degrade to direct SQLite writes
  typeset -g _CORE_ATUIN_DAEMON_DEGRADED=1                     # core-doctor reports it
  # Warn ONLY if this shell ever had a working daemon. Already-down-at-startup stays as silent as
  # it has always been — nothing changed under the user.
  [[ -n ${_CORE_ATUIN_DAEMON_WAS_UP:-} ]] || return $_rc
  local msg="atuin daemon went away — this shell now writes history directly (no lock relief)"
  # 05-ui.zsh is fragment 05 and this body runs at precmd, so _core_warn/_core_hint are always
  # there in a real shell. The fallback is for this file sourced STANDALONE (the unit tests, an OS
  # repo poking at it): a message this shell only ever gets one chance to deliver is not worth
  # losing to a missing helper. Plain ASCII, because 05-ui.zsh is also where the non-UTF-8 glyph
  # degradation lives.
  if (($+functions[_core_warn])); then
    _core_warn "$msg"
    _core_hint "restart the daemon, then open a new shell to use it again; core-doctor shows the state"
  else
    print -u2 -r -- "! $msg"
  fi
  return $_rc
}
[[ -n ${HAVE_ATUIN:-} ]] &&
  precmd_functions=(${precmd_functions:#_core_atuin_daemon_guard} _core_atuin_daemon_guard)

unfunction _have 2>/dev/null
