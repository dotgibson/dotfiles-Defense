# shellcheck shell=bash
# core/lib/bootstrap-lib.sh — shared BASH provisioning scaffold for OS bootstraps.
# ──────────────────────────────────────────────────────────────────────────────
# ONE definition of the symlink/loader/login-shell scaffold that every OS repo's
# bootstrap.sh used to hand-roll. Before this, ~half of each of the seven Linux/role
# bootstrap.sh files was the SAME code — link(), read_pkgs(), WSL detection, the big
# Core-symlink loop, the .zshrc loader heredoc, the default-shell logic — copy-pasted
# and then independently reformatted (tabs vs spaces), so a fix to any of it had to be
# made seven times by hand. That is exactly the N-way drift the Core layer exists to
# kill, leaking back through the one file that can't be vendored. This is the fix:
# the shared half lives here, vendored under core/lib/, and each bootstrap.sh shrinks
# to its genuinely OS-specific part (the package install) plus calls into these helpers.
#
# zsh/05-ui.zsh is the zsh-runtime UX lib; lib/ux.sh is its bash sibling; this is the bash
# PROVISIONING sibling. Like ux.sh it IS vendored into every OS repo (it's in
# core.manifest) precisely so bootstrap.sh — which runs before any zsh config — can
# `source core/lib/bootstrap-lib.sh` instead of duplicating it.
#
# SOURCED, not run: no shebang, mode 100644 (the audit's exec-bit section asserts this
# for lib/*.sh, the bash sibling of the sourced zsh/*.zsh modules). bash 3.2-safe (macOS):
# no associative arrays, no mapfile, no ${x,,}.
#
# CHICKEN-AND-EGG: the core/ subtree presence check CANNOT move here — you can't source
# a lib out of core/ before confirming core/ exists. Each bootstrap.sh keeps that one
# guard inline (three lines), then sources lib/ux.sh + this file and calls in.
#
# Messaging uses lib/ux.sh's UX_* palette when it has been sourced first (the intended
# order), and degrades to plain/no-colour when it hasn't — so this file has no hard
# ordering dependency on ux.sh.
#
# Usage (in an OS bootstrap.sh) — the DRIVER form, since #976: declare, define hooks, call.
#   source "$DOTFILES/core/lib/ux.sh"
#   source "$DOTFILES/core/lib/bootstrap-lib.sh"
#   BOOTSTRAP_NAME=Fedora BOOTSTRAP_OS=fedora
#   bootstrap_provision() { blib_read_pkgs_into pkgs "$DOTFILES/install/packages.txt" || exit 1
#                           blib_priv dnf install -y "${pkgs[@]}"; }
#   blib_main "$@"        # flags, guard, escalator, probe, provision, wire, closing report
# The helpers below are also callable one by one (the pre-#976 form every repo still runs):
#   blib_is_wsl && IS_WSL=1
#   wire_links() {
#     blib_link_core      "$DOTFILES" "$CONFIG"
#     blib_link_os_layer  "$DOTFILES" "$CONFIG" fedora
#     blib_write_zshrc_loader        # param-less (v4): the loader globs the numbered fragments
#     blib_set_login_shell
#     blib_write_relink_stamp "$DOTFILES" full   # last, so an aborted run leaves the old stamp
#   }
#   provision() {
#     # Reads install/packages.txt into the caller's own array, so a missing or unreadable
#     # list is a REAL failure rather than an empty array with a success status (#460).
#     # Prefer this over `mapfile -t pkgs < <(blib_read_pkgs …)`, which discards the status.
#     blib_read_pkgs_into pkgs "$DOTFILES/install/packages.txt" || exit 1
#     ((${#pkgs[@]})) && dnf install -y "${pkgs[@]}"
#   }
# ──────────────────────────────────────────────────────────────────────────────

[[ -n "${_CORE_BOOTSTRAP_LIB_SH:-}" ]] && return 0
_CORE_BOOTSTRAP_LIB_SH=1

# ── dry-run + tallies ─────────────────────────────────────────────────────────
# BLIB_DRY=1 makes the mutating helpers (blib_link / blib_seed / blib_link_core /
# blib_write_zshrc_loader / blib_set_login_shell) PRINT what they WOULD do and change
# nothing — so a bootstrap's `--dry-run` previews the full plan. Default off, so every
# existing caller is byte-for-byte unaffected. The BLIB_* counters accumulate across a
# run; blib_wire_summary prints them. (MacBook adopts these so its --dry-run survives.)
BLIB_LINKED=0 BLIB_SEEDED=0 BLIB_BACKED=0 BLIB_RELINKED=0 BLIB_SKIPPED=0
_blib_dry() { [[ "${BLIB_DRY:-0}" != 0 ]]; }

# ── messages ──────────────────────────────────────────────────────────────────
# Thin wrappers over the UX_* palette (set by lib/ux.sh). When ux.sh wasn't sourced,
# UX_* expand empty and these stay plain — no hard dependency, no colour codes leak.
blib_say()  { printf '%s::%s %s\n'   "${UX_BLU:-}"  "${UX_RST:-}" "$*"; }
blib_ok()   { printf '%s%s%s %s\n'   "${UX_GRN:-}"  "${UX_OK:-+}"   "${UX_RST:-}" "$*"; }
blib_warn() { printf '%s%s%s %s\n'   "${UX_YEL:-}"  "${UX_WARN:-!}" "${UX_RST:-}" "$*" >&2; }

# ── WSL detection ─────────────────────────────────────────────────────────────
# Returns 0 on WSL (so callers do `blib_is_wsl && IS_WSL=1`). The same probe every
# bootstrap used: the WSL_DISTRO_NAME env first, then the microsoft/wsl marker in
# /proc/version (covers a login that didn't inherit the env).
# The zsh sibling is _core_is_wsl (core/zsh/00-tools.zsh), which is fork-free because it
# runs on every interactive shell; the grep here is fine because bootstrap runs once, in
# bash, before any shell layer exists to source. Keep the two rules in step — they answer
# the same question and a box where they disagree is a bug.
blib_is_wsl() {
  [[ -n "${WSL_DISTRO_NAME:-}" ]] && return 0
  grep -qiE 'microsoft|wsl' /proc/version 2>/dev/null
}

# ── displaced-file backup naming ──────────────────────────────────────────────
# _blib_backup_suffix — the ONE definition of the `.pre-dotfiles.*` suffix every writer
# in the fleet appends. It had been open-coded three times in two different formats:
# blib_link and the .zshrc loader used `date +%s`, while the `link()` helper
# scripts/new-os-repo.sh generates used `date +%Y%m%d-%H%M%S`.
#
# That broke an invariant an OS repo's `--uninstall` DOCUMENTS and depends on:
#
#     The backup suffix is a zero-padded YYYYMMDD-HHMMSS stamp, so a lexical sort IS
#     chronological — the LAST glob match is the newest.
#
# False across the pair. A 10-digit epoch (`17…`) always sorts BEFORE a `20…` datestamp,
# so a date-stamped backup wins "newest" regardless of its real age and --uninstall
# restores the OLDER file over the newer one, silently. It was latent only because the
# two writers happened to own disjoint destinations; one overlap — an OS repo wiring a
# path Core also wires — and it fires (#464).
#
# So: ONE format, and it is the sortable one. A datestamp also has the edge over an epoch
# for a file a human is meant to find and identify on disk.
#
# The `.$$` tail is the second half of #464: both formats resolved to one SECOND and both
# writers use a bare `mv`, so two backups of the same destination inside one second
# overwrote each other — unlikely by hand, easy in a test loop or a scripted re-run. The
# PID only ever tiebreaks WITHIN a second (the stamp differs otherwise), so it does not
# disturb the cross-second ordering the sort relies on.
_blib_backup_suffix() { printf 'pre-dotfiles.%s.%s' "$(date +%Y%m%d-%H%M%S)" "$$"; }

# ── mutate only what is not already right ─────────────────────────────────────
# A bootstrap is "idempotent" only if its SECOND run invokes no mutating command at all,
# and the scaffolded test/check-links.sh (scripts/new-os-repo.sh) holds it to exactly
# that: rm/ln/mv/cp/mkdir/chmod are shimmed on the second run and any invocation is red.
# An unconditional `chmod +x` or `mkdir -p` is a no-op on disk and a defect under that
# witness, so the wiring below asks first. `find -prune -perm 700` is the POSIX mode
# test (no `stat -c`, no `--printf`; this runs on the macOS lane too).
_blib_ensure_exec() { # _blib_ensure_exec <file>… — chmod +x only what lacks it
  local f
  for f in "$@"; do
    [[ -f "$f" && ! -x "$f" ]] || continue
    chmod +x "$f" 2>/dev/null || true
  done
}
_blib_private_dir() { # _blib_private_dir <dir>… — mkdir -p and chmod 700, each only when needed
  local d
  for d in "$@"; do
    [[ -d "$d" ]] || mkdir -p "$d"
    [[ -n "$(find "$d" -prune -perm 700 2>/dev/null)" ]] || chmod 700 "$d"
  done
}

# ── symlink with backup ───────────────────────────────────────────────────────
# blib_link <src> <dst> — replace an existing SYMLINK in place; back up a real file
# to <dst>.pre-dotfiles.<stamp>.<pid> first (see _blib_backup_suffix), ANNOUNCING the
# move on stderr. Idempotent (safe to re-run a bootstrap): an
# already-correct link is a no-op. A missing src is skipped (not a dangling link).
# Honors BLIB_DRY (plan only) and updates the BLIB_* counters.
#
# The two displacement cases are deliberately NOT symmetric, and both are RECORDED:
# a real file is moved aside (restorable from disk, counted in BLIB_BACKED); a symlink
# is removed and its old target is PRINTED and counted in BLIB_RELINKED. Keeping the
# symlink case a delete avoids littering ~/.config with one stray backup link per
# fragment per run — the repos being wired are symlink farms, so a role switch
# (Offense ↔ Defense) or a moved dotfiles tree relinks nearly everything. But deleting it
# unrecorded lost the one thing worth keeping: WHERE it used to point. The early return
# above means this branch is reached ONLY when the link points somewhere else, so every
# relink notice is real information, never re-run noise (issue #430).
blib_link() {
  local src="$1" dst="$2" was="" bak=""
  # A home-folder install must not carry package-manager verbs that need root. Swapped here
  # because three OS repos re-link this file from a hook of their own.
  if [[ "${BLIB_HOME_ONLY:-0}" != 0 && "$dst" == */zsh/os.capabilities ]]; then
    src="$_BLIB_HOME_CAPS"
  fi
  if [[ ! -e "$src" ]]; then
    blib_say "skip (missing): ${src##*/}"
    BLIB_SKIPPED=$((BLIB_SKIPPED + 1))
    return 0
  fi
  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    BLIB_LINKED=$((BLIB_LINKED + 1)) # already correct → no-op
    return 0
  fi
  # readlink, not realpath: a DANGLING link still reports the path it recorded, which is
  # exactly what someone migrating off a since-deleted tree needs to read afterwards.
  [[ -L "$dst" ]] && was="$(readlink "$dst")"
  if _blib_dry; then
    if [[ -L "$dst" ]]; then
      blib_say "would relink: $dst (currently -> $was)"
      BLIB_RELINKED=$((BLIB_RELINKED + 1))
    elif [[ -e "$dst" ]]; then
      blib_say "would back up + link: $dst"
      BLIB_BACKED=$((BLIB_BACKED + 1))
    else
      blib_say "would link: $dst"
    fi
    BLIB_LINKED=$((BLIB_LINKED + 1))
    return 0
  fi
  mkdir -p "$(dirname "$dst")"
  if [[ -L "$dst" ]]; then
    blib_say "relinking $dst (was -> $was)"
    rm -f "$dst"
    BLIB_RELINKED=$((BLIB_RELINKED + 1))
  elif [[ -e "$dst" ]]; then
    # ANNOUNCE it. The move itself was always correct — the file is preserved and
    # restorable, and --uninstall can put it back — but it happened MUTELY, and blib_link
    # wires roughly 34 of ~40 destinations in an OS-repo bootstrap, so silent clobbering
    # was the overwhelmingly common case rather than an edge one (#463). The only trace
    # was an aggregate `N backed up` in the closing summary, which says THAT something was
    # displaced and never WHAT or where it went.
    #
    # The audience for this path is precisely someone migrating an existing machine onto
    # the dotfiles — the person with the most to lose and the least context. From where
    # they sit, an unannounced move means their ~/.gitconfig simply stopped being theirs;
    # recovering it means already knowing the `.pre-dotfiles.` convention exists. That the
    # recovery path EXISTS is what made the silence expensive, not cheap.
    #
    # blib_warn (stderr) rather than blib_say: this is the one wiring outcome that touched
    # a file the user owned, so it should survive a caller that pipes stdout to a log.
    bak="$dst.$(_blib_backup_suffix)"
    mv "$dst" "$bak"
    blib_warn "backed up existing $dst -> $bak"
    BLIB_BACKED=$((BLIB_BACKED + 1))
  fi
  ln -s "$src" "$dst"
  BLIB_LINKED=$((BLIB_LINKED + 1))
}

# ── seed a starter file (copy, not symlink) ───────────────────────────────────
# blib_seed <src> <dst> <note> — COPY a starter file into place ONLY when dst is absent,
# for files the user edits locally and that must never be tracked back (git identity,
# sesh layout). A present dst is left untouched (never relinked/clobbered). Honors
# BLIB_DRY and counts. This is the one definition of the seed pattern blib_link_core
# previously inlined twice.
blib_seed() {
  local src="$1" dst="$2" note="$3"
  [[ -f "$src" && ! -e "$dst" ]] || return 0
  if _blib_dry; then
    blib_say "would seed: $dst ($note)"
    BLIB_SEEDED=$((BLIB_SEEDED + 1))
    return 0
  fi
  mkdir -p "$(dirname "$dst")"
  cp "$src" "$dst"
  blib_say "seeded $dst — $note"
  BLIB_SEEDED=$((BLIB_SEEDED + 1))
}

# ── adopt a config the TOOL ITSELF rewrites ───────────────────────────────────
# blib_adopt <src> <dst> <note> — like blib_seed, but it also MIGRATES an existing
# symlink at dst into a real file, and reports drift once Core moves on.
#
# Why this exists, in one sentence: a symlinked config is a WRITE PATH BACK INTO THE
# VENDORED TREE, and for a config whose own tool rewrites it, that path gets used.
#
# The case that produced this: ~/.config/mise/config.toml was symlinked to
# core/mise/config.toml, so `mise use -g ruby@4.0` — an ordinary, documented command,
# and the exact one mise's own header advertises — wrote straight THROUGH the symlink
# into vendored Core. That tree must byte-match upstream (core-integrity reports it as
# TAMPERED otherwise) and sync-core.sh refuses to fan out into a repo with a dirty tree,
# so one routine command silently took that repo out of the next fleet sync. The write
# also stripped the trailing comments explaining each pin, because mise rewrites the
# file rather than editing the line.
#
# blib_link is still right for the ~34 configs a tool only ever READS (tmux, starship,
# lazygit, vimrc): the symlink is what makes a Core edit reach every box for free, and
# nothing writes back through it. Reach for blib_adopt ONLY where the tool writes its
# own config. The `jj` config is the other live instance of that shape — `jj config set
# --user` rewrites it in place — and atuin/lazygit/tealdeer are worth re-checking.
#
# The trade this makes, stated plainly: dst stops tracking Core. A later Core edit no
# longer reaches an adopted box on its own. That is why drift is REPORTED rather than
# silently tolerated — the divergence becomes a visible, checkable condition instead of
# an invisible override, the same bargain fleet-drift.sh and core-integrity already make
# elsewhere in this repo. Reconciling is the user's call: theirs wins by default.
#
# Deliberately NOT conf.d. mise reads ~/.config/mise/conf.d/*.toml, which looks like the
# tidier home for a shared layer. It does not help, and it can REPRODUCE the bug above.
# Measured on mise 2026.5.16, isolated XDG_CONFIG_HOME, NEUTRAL cwd — mise walks up from
# the cwd, so run these from outside any repo or you will read a project config instead:
#   · conf.d OUTRANKS config.toml, in both directions. mise states this itself:
#       "lua is defined in …/conf.d/00-core.toml which overrides the global config"
#   · inside conf.d the LOWEST-numbered file wins — 00-core.toml beat 99-local.toml,
#     the REVERSE of the systemd conf.d convention almost everyone will assume
#   · read this with `mise current <tool>` or `mise which <tool>`, NOT `mise ls` /
#     `mise ls --current`: those print one line per config file, which is easy to misread
#     as a precedence answer — that misreading produced the first, wrong version of this note
#
# HOW VERIFYING THIS GOES WRONG. Both ways below were hit for real while establishing the
# above — by two people independently — so spend the two minutes:
#   · THE CWD IS THE WHOLE STORY. mise walks UP from the cwd and treats `mise/config.toml`
#     as a PROJECT config path, so a fixture root containing mise/config.toml loads that
#     file TWICE — once as the global config via XDG_CONFIG_HOME, once as a project config —
#     and PROJECT outranks global conf.d. config.toml then appears to win and the whole
#     conclusion inverts. Run from a directory with no `mise/config.toml` in ANY ancestor;
#     "a different directory" is not enough, and it looks completely fine when it is wrong.
#   · NEITHER `mise current` NOR `mise which` DETECTS THAT. Measured: under the confounded
#     cwd both report the project value and agree with each other, so cross-checking the two
#     proves nothing.
#   · `mise config ls` CATCHES ONLY THE LOUD SHAPE, so do not lean on it. There are two, and
#     only the second produced the wrong note here:
#       SHAPE 1  cwd sits in some OTHER project that has its own mise/config.toml. That file
#                is a distinct path, so `mise config ls` shows an extra entry — and in
#                practice mise refuses it outright until `mise trust`, so this shape
#                announces itself. A file-count check works here.
#       SHAPE 2  cwd sits UNDER the XDG tree itself, so the GLOBAL config.toml is ALSO
#                discovered as the project config. Same path, already trusted, no prompt —
#                `mise config ls` prints exactly your fixture count and exactly your fixture
#                paths. Nothing looks wrong, and the ordering is still inverted.
#     So the only safeguard that covers both is the cwd rule in the bullet above: no
#     `mise/config.toml` in ANY ancestor. Check that, not the file count.
#
# The hazard is WHERE `mise use -g` writes — the highest-precedence file that ALREADY
# EXISTS. With Core's pins in a conf.d file that gives two failures and no good case:
#   · fresh box, no ~/.config/mise/config.toml yet — `mise use -g lua@5.5.1` writes
#     straight INTO conf.d/00-core.toml. Where that is Core's symlink, this is the
#     original write-through bug, reproduced exactly.
#   · config.toml already present — the write lands there and is then SHADOWED by Core's
#     conf.d entry. mise does WARN, so it is not silent, but the user's global choice
#     does not take effect and the warning names two paths rather than the cause.
# A plain copy has neither failure. Verify with `mise current` before "fixing" this.
blib_adopt() {
  local src="$1" dst="$2" note="$3" was=""
  if [[ ! -f "$src" ]]; then
    blib_say "skip (missing): ${src##*/}"
    BLIB_SKIPPED=$((BLIB_SKIPPED + 1))
    return 0
  fi
  # A symlink here is a box provisioned by the OLDER layout. Migrate it: the content is
  # identical either way (it resolves to src), so this loses nothing and closes the write
  # path. readlink, not realpath — a DANGLING link still reports what it recorded, which
  # is what someone reading the log afterwards needs.
  if [[ -L "$dst" ]]; then
    was="$(readlink "$dst")"
    if _blib_dry; then
      blib_say "would adopt: $dst (currently -> $was) — $note"
      BLIB_SEEDED=$((BLIB_SEEDED + 1))
      return 0
    fi
    rm -f "$dst"
    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
    blib_say "adopted $dst — was a symlink -> $was; now a real file you own ($note)"
    BLIB_SEEDED=$((BLIB_SEEDED + 1))
    return 0
  fi
  if [[ ! -e "$dst" ]]; then
    if _blib_dry; then
      blib_say "would seed: $dst ($note)"
      BLIB_SEEDED=$((BLIB_SEEDED + 1))
      return 0
    fi
    mkdir -p "$(dirname "$dst")"
    cp "$src" "$dst"
    blib_say "seeded $dst — $note"
    BLIB_SEEDED=$((BLIB_SEEDED + 1))
    return 0
  fi
  # dst is a real file the user owns. NEVER clobber it — just say whether it still
  # matches Core. git hash-object rather than cmp/diff: byte-exact, needs no repository,
  # and removes the diffutils dependency instead of probing for it (the #572 box had git
  # but neither cmp nor diff).
  if [[ "$(git hash-object -- "$src" 2>/dev/null)" != "$(git hash-object -- "$dst" 2>/dev/null)" ]]; then
    blib_warn "drift: $dst differs from Core's ${src##*/} — yours is kept; reconcile by hand if you want Core's version"
  fi
  return 0
}

# ── read a package list ───────────────────────────────────────────────────────
# blib_read_pkgs <file> — print one clean package name per line, stripping inline
# (#...) comments and all whitespace (package names contain none).
#
# A MISSING OR UNREADABLE FILE IS NOW AN ERROR, not silence (#460). This read with a bare
# redirect and no existence check, and every caller reaches it through a process
# substitution:
#
#     mapfile -t pkgs < <(blib_read_pkgs "$DOTFILES/install/packages.txt")
#
# `mapfile` reports the exit status of ITSELF, not of the process inside `< <( … )`. So a
# missing file left the caller holding a zero-length array WITH A SUCCESS STATUS, and two
# very different situations became indistinguishable:
#
#   · packages.txt deliberately all-comments  → "lists no packages — skipping"
#   · packages.txt MISSING FROM THE CLONE     → "lists no packages — skipping"
#
# The second is a broken checkout — an incomplete clone, a bad sync, a typo'd path — and
# it provisioned NOTHING while reporting that as intended. On a fresh machine that is the
# difference between "no extras requested" and "none of your tooling was installed". Same
# class as #459: the status of the thing that actually failed never reaches the caller.
#
# `-r`, NOT `-f`, deliberately: dotfiles-Debian passes a PROCESS SUBSTITUTION here
# (`blib_read_pkgs <(pkg_filter_lines "$base_list" "$OS_ID")`) to drop the lines annotated
# for other distros. That argument is a `/dev/fd/N` pipe, which `-f` rejects — an existence
# check written the obvious way would break a working caller.
#
# Returning non-zero is NECESSARY BUT NOT SUFFICIENT for the process-substitution form,
# which discards it regardless. Callers that need the status must move to
# blib_read_pkgs_into below, which assigns in the caller's own frame; this guard makes the
# failure LOUD (stderr) even where the status is thrown away.
blib_read_pkgs() {
  local line
  [[ -r "$1" ]] || {
    blib_warn "package list not readable: $1"
    return 1
  }
  while IFS= read -r line; do
    line="${line%%#*}"           # drop everything from the first # onward
    line="${line//[[:space:]]/}" # package names contain no whitespace
    [[ -n "$line" ]] || continue
    printf '%s\n' "$line"
  done <"$1"
  # Explicit, now that the status MEANS something: this used to end on
  # `[[ -n "$line" ]] && printf …`, whose status is the loop's status, so a list whose
  # final line was blank or a comment — the common shape — returned 1. Harmless while
  # every caller discarded it; a landmine the moment one stops.
  return 0
}

# blib_read_pkgs_into <arrayname> <file> — parse a package list into the CALLER'S OWN
# array variable, so `|| die` actually works:
#
#     blib_read_pkgs_into pkgs "$DOTFILES/install/packages.txt" || exit 1
#
# This is the robust shape the process-substitution form cannot have. `mapfile -t pkgs
# < <(blib_read_pkgs …)` runs the reader in a SUBSHELL and reports mapfile's status, so
# the reader's failure is structurally unreachable. Assigning here — in the current shell,
# with the redirect on the `while` rather than a pipe — keeps both the data and the status.
#
# Returns 1 on a missing/unreadable file (after emptying the array, so no stale contents
# survive a failed read) and 2 on a malformed array name. Accepts a `/dev/fd/N` process
# substitution exactly like blib_read_pkgs, so Debian's pkg-filter shape still works.
#
# BASH 3.2-SAFE, which rules out the two obvious implementations: `local -n` namerefs are
# 4.3 and `mapfile` is 4.0, while lib/*.sh must run on the macOS system bash (PORTABILITY.md
# §1). Hence the index-append loop and the eval. Note that under `set -u` on bash 3.2 an
# EMPTY array expansion counts as unset, so callers still want the
# `"${pkgs[@]+"${pkgs[@]}"}"` idiom used elsewhere in this file.
blib_read_pkgs_into() {
  local _name="$1" _file="$2" _line _n=0
  # Validate BEFORE the eval below. The name is spliced into an assignment, so anything
  # but a plain shell identifier is a code-injection hole rather than a typo. Rejected:
  # empty, anything with a character outside [A-Za-z0-9_], and a leading digit.
  case "$_name" in
  '' | *[!A-Za-z0-9_]* | [0-9]*)
    blib_warn "blib_read_pkgs_into: not a valid array name: $_name"
    return 2
    ;;
  esac
  # Empty FIRST, so a failed read cannot leave the caller reading a previous run's list.
  eval "$_name=()"
  [[ -r "$_file" ]] || {
    blib_warn "package list not readable: $_file"
    return 1
  }
  while IFS= read -r _line; do
    _line="${_line%%#*}"
    _line="${_line//[[:space:]]/}"
    [[ -n "$_line" ]] || continue
    # `arr[i]=$v` — bash 3.2 has no `+=` for arrays, and an assignment RHS undergoes
    # neither word splitting nor globbing, so the unquoted $_line inside the eval is safe.
    # The braces are for shellcheck (SC1087): ${_name} is the array NAME being spliced in,
    # not an array element being read.
    eval "${_name}[\$_n]=\$_line"
    _n=$((_n + 1))
  done <"$_file"
  return 0
}

# ── module selection (Track B: --only / --skip) ───────────────────────────────
# Optional filtering of the wiring GROUPS so a bootstrap can re-link a subset (e.g.
# `--only zsh,nvim`). The groups and what each covers in the link helpers below:
#   zsh    — core/zsh/*.zsh, os/<os>.zsh, <role>/<role>.zsh + <role>/templates,
#            the managed ~/.zshrc loader, login shell
#   nvim   — core/nvim, the core/vim/vimrc fallback
#   tmux   — tmux.conf/reset/scripts + tpm, os/<os>.conf, <role>/<role>.conf
#   git    — core gitconfig, os/<os>.gitconfig, the once-seeded local identity
#   prompt — starship.toml
#   tools  — lazygit, mise, jujutsu, atuin, tealdeer, bin/clip*, core/ssh/config
#            (+ ssh/os.conf), the seeded sesh config
# Default (neither BLIB_ONLY nor BLIB_SKIP set) wires EVERYTHING, so every existing
# caller is byte-for-byte unaffected. A bootstrap's arg loop routes its --only/--skip
# to blib_select; the helpers consult blib_want. bash 3.2-safe (no arrays needed).
BLIB_ONLY="" BLIB_SKIP=""
BLIB_MODULES="zsh nvim tmux git prompt tools"

# blib_select <--only|--skip> <csv> — validate VALUE (comma-separated group names with
# no empty / leading / trailing / doubled commas and no whitespace, so `zsh,,nvim`,
# `zsh,`, ``, `*` all abort) against BLIB_MODULES and record it. Aborts on a malformed
# selector or an unknown group. Called (not in a subshell) from each bootstrap so its
# `exit 1` aborts the bootstrap.
blib_select() {
  local flag="$1" csv="$2" out="" tok
  [[ "$csv" =~ ^[A-Za-z]+(,[A-Za-z]+)*$ ]] || {
    blib_warn "$flag needs comma-separated module names (no empty/extra commas), e.g. $flag zsh,nvim (valid: $BLIB_MODULES)"
    exit 1
  }
  local IFS=,
  for tok in $csv; do
    case " $BLIB_MODULES " in
      *" $tok "*) ;;
      *) blib_warn "unknown module: $tok (valid: $BLIB_MODULES)"; exit 1 ;;
    esac
    out="${out:+$out }$tok"
  done
  case "$flag" in
    --only) BLIB_ONLY="$out" ;;
    --skip) BLIB_SKIP="$out" ;;
    *) blib_warn "blib_select: unknown flag '$flag' (expected --only or --skip)"; exit 1 ;;
  esac
}

# blib_want <group> — should GROUP be wired? --only is an allowlist (wins when set);
# otherwise everything except the --skip names. Used as `if blib_want X; then …`.
blib_want() {
  if [[ -n "$BLIB_ONLY" ]]; then
    case " $BLIB_ONLY " in *" $1 "*) return 0 ;; *) return 1 ;; esac
  fi
  case " $BLIB_SKIP " in *" $1 "*) return 1 ;; *) return 0 ;; esac
}

# blib_selected_note — " (only: …)" / " (skipped: …)" suffix for a final summary line,
# empty when nothing was filtered. Mirrors blib_want's precedence: --only is an allowlist
# that WINS when set, so a --skip alongside it is ignored — report only the active mode
# (never both) to keep the closing message honest about what was actually wired.
blib_selected_note() {
  if [[ -n "$BLIB_ONLY" ]]; then
    printf ' (only: %s)' "$BLIB_ONLY"
  elif [[ -n "$BLIB_SKIP" ]]; then
    printf ' (skipped: %s)' "$BLIB_SKIP"
  fi
}

# ── one-time pre-v4 → v4 layout migration ─────────────────────────────────────
# blib_migrate_v4 <config> — bring a host installed under the pre-v4 layout up to the
# numbered-fragment + XDG-state layout. Every step is idempotent (a no-op once done),
# so it is safe to run on every bootstrap:
#   • history is now mutable STATE: move ~/.config/zsh/.zsh_history → $XDG_STATE_HOME/zsh/history
#   • a host-local override is now a numbered fragment: rename local.zsh → 99-local.zsh so
#     the loader's NN-*.zsh glob picks it up (an un-renamed local.zsh would silently stop loading)
#   • plugins are now DATA: move ~/.config/zsh/plugins → $XDG_DATA_HOME/zsh/plugins so an
#     upgraded host keeps its existing checkouts (an offline host would otherwise re-clone
#     the whole stack — and, with no network, simply lose its plugins).
#   • Core modules are now NN-name.zsh and the OS layer is 80-os.zsh: drop the stale
#     unnumbered symlinks (tools.zsh … update.zsh, os.zsh) + their .zwc so they don't linger
#     as dangling links. blib_link_core/blib_link_os_layer relink the new names right after.
#   • drop the stale pre-v4 compdump that lived in the config tree (now under $XDG_CACHE_HOME).
blib_migrate_v4() {
  local config="$1" m
  local zdir="$config/zsh"
  local state="${XDG_STATE_HOME:-$HOME/.local/state}/zsh"
  local data="${XDG_DATA_HOME:-$HOME/.local/share}/zsh"
  # history → $XDG_STATE_HOME (only when the old file exists and the new one doesn't yet). If
  # BOTH exist (a partial migration), the v4 shell reads ONLY $state/history — do NOT clobber
  # it, and do NOT silently leave the pre-v4 file to rot: warn so its lines are merged, not lost.
  if [[ -f "$zdir/.zsh_history" && ! -e "$state/history" ]]; then
    if _blib_dry; then
      blib_say "would move .zsh_history → $state/history"
    else
      mkdir -p "$state" && mv "$zdir/.zsh_history" "$state/history" && blib_ok "history moved to $state/history"
    fi
  elif [[ -f "$zdir/.zsh_history" && -e "$state/history" ]]; then
    blib_warn "both $zdir/.zsh_history (pre-v4) and $state/history exist — the v4 shell reads ONLY the latter; the pre-v4 file is left in place to merge (e.g. cat it into $state/history), not discarded."
  fi
  # local.zsh → 99-local.zsh (preserve the host's overrides under the new glob). If BOTH
  # exist (a partial/manual migration), the v4 loader sources ONLY 99-local.zsh — do NOT
  # silently orphan the old file; warn so the operator merges it rather than losing overrides.
  if [[ -e "$zdir/local.zsh" && ! -e "$zdir/99-local.zsh" ]]; then
    if _blib_dry; then
      blib_say "would rename local.zsh → 99-local.zsh"
    else
      mv "$zdir/local.zsh" "$zdir/99-local.zsh" && blib_ok "local.zsh → 99-local.zsh"
    fi
  elif [[ -e "$zdir/local.zsh" && -e "$zdir/99-local.zsh" ]]; then
    blib_warn "both local.zsh and 99-local.zsh exist in $zdir — the v4 loader sources ONLY 99-local.zsh; merge your overrides from local.zsh into it (left in place, not removed)."
  fi
  # plugins dir → $XDG_DATA_HOME (v4 moved ZPLUGINDIR out of the config tree). Move the whole
  # checkout so an upgraded host keeps its cloned plugins instead of re-cloning them (which an
  # offline host cannot do). If BOTH exist, leave the pre-v4 one in place and warn.
  if [[ -d "$zdir/plugins" && ! -e "$data/plugins" ]]; then
    if _blib_dry; then
      blib_say "would move plugins/ → $data/plugins"
    else
      mkdir -p "$data" && mv "$zdir/plugins" "$data/plugins" && blib_ok "plugins moved to $data/plugins"
    fi
  elif [[ -d "$zdir/plugins" && -e "$data/plugins" ]]; then
    blib_warn "both $zdir/plugins (pre-v4) and $data/plugins exist — v4 uses the latter; remove the stale $zdir/plugins once you have confirmed the move."
  fi
  _blib_dry && return 0
  # stale unnumbered Core module symlinks (+ their .zwc) and the old flat os.zsh.
  for m in tools ui options history aliases git functions fzf bindings plugins op maint update os; do
    [[ -L "$zdir/$m.zsh" ]] && rm -f "$zdir/$m.zsh" "$zdir/$m.zsh.zwc"
  done
  # stale pre-v4 compdump in the config tree (10-options.zsh now writes it to $XDG_CACHE_HOME).
  # Only when one is there: an unconditional rm is a mutating command on every run, which
  # the scaffolded check-links.sh's second-run witness reads as a change (#999).
  for m in "$zdir/.zcompdump" "$zdir/.zcompdump.zwc"; do
    [[ -e "$m" ]] && rm -f "$m"
  done
  return 0
}

# ── symlink the vendored Core surface ─────────────────────────────────────────
# blib_link_core <dotfiles> <config> — link everything Core ships, identically on
# every OS: the zsh modules, tmux base + reset + popup scripts, starship, nvim (+ the
# core/vim/vimrc fallback), lazygit, mise, jujutsu, atuin, tealdeer, git config (+ a once-seeded
# local identity), the cross-OS bin/clip* helpers, the ssh client config, a once-seeded
# sesh config, and a one-time tpm clone. Keep this in step with BLIB_MODULES, near the
# top of this file — that is the canonical enumeration. OS-specific overlays
# (os/<os>.*, ssh/os.conf) are NOT here — call blib_link_os_layer for those.
blib_link_core() {
  local dotfiles="$1" config="$2" f s tpm_log

  # ── zsh — the Core module chain (os/<os>.zsh comes from blib_link_os_layer) ──
  if blib_want zsh; then
    blib_migrate_v4 "$config"   # one-time pre-v4 → v4 layout migration (idempotent)
    blib_say "symlinking Core zsh modules"
    # v4: Core modules are numbered fragments (core/zsh/NN-name.zsh). The glob still links
    # them by basename into $config/zsh flat; the loader globs NN-*.zsh there.
    for f in "$dotfiles"/core/zsh/*.zsh; do
      blib_link "$f" "$config/zsh/$(basename "$f")"
    done
  fi

  # ── nvim — the config tree + the stock-vim fallback (core/vim/vimrc -> ~/.vimrc) ─
  if blib_want nvim; then
    [[ -d "$dotfiles/core/nvim" ]] && blib_link "$dotfiles/core/nvim" "$config/nvim"
    [[ -f "$dotfiles/core/vim/vimrc" ]] && blib_link "$dotfiles/core/vim/vimrc" "$HOME/.vimrc"
  fi

  # ── tmux — base + reset + popup scripts + a one-time tpm clone ────────────────
  if blib_want tmux; then
    [[ -f "$dotfiles/core/tmux/tmux.conf" ]] && blib_link "$dotfiles/core/tmux/tmux.conf" "$config/tmux/tmux.conf"
    [[ -f "$dotfiles/core/tmux/tmux.reset.conf" ]] && blib_link "$dotfiles/core/tmux/tmux.reset.conf" "$config/tmux/tmux.reset.conf"
    # tmux popup + status scripts — symlink the DIR (not per-file) so a script added upstream
    # wires itself on the next sync, and ensure they're runnable. Deliberately not enumerating
    # the bindings here: this comment named "prefix w/T/f" and had already fallen behind `?`.
    if [[ -d "$dotfiles/core/tmux/scripts" ]]; then
      blib_link "$dotfiles/core/tmux/scripts" "$config/tmux/scripts"
      _blib_dry || _blib_ensure_exec "$dotfiles"/core/tmux/scripts/*.sh
    fi
    # tmux plugin manager (tpm) — clone once so the theme + resurrect/continuum load.
    # Plugins still need one install pass: `prefix + I` in tmux.
    if [[ ! -d "$config/tmux/plugins/tpm" ]]; then
      if _blib_dry; then
        blib_say "would clone tpm (tmux plugin manager)"
      else
        blib_say "cloning tpm (tmux plugin manager)"
        # Announce a FAILED clone as a failure, not as a status line. This branch used
        # blib_say — the same blue `::` on stdout as the "cloning tpm" line above — and
        # discarded git's error with `>/dev/null 2>&1`, so behind a proxy tmux ended up
        # with no plugin manager and nothing in the log stood out. blib_note_fail warns on
        # STDERR and records the step, so a bootstrap that folds in the tally can decline
        # to call the run clean (the caller's own --strict / exit-code policy decides).
        #
        # Capture combined output instead of dropping it: on success it is noise, on
        # failure it is the entire diagnosis (DNS, proxy, TLS, rate limit).
        if tpm_log="$(git clone --depth=1 https://github.com/tmux-plugins/tpm "$config/tmux/plugins/tpm" 2>&1)"; then
          blib_ok "tpm cloned — run prefix + I in tmux to install plugins"
        else
          blib_note_fail "tpm clone failed — tmux will start with no plugins; clone it by hand, then press prefix + I"
          printf '%s\n' "$tpm_log" | sed 's/^/    /' >&2 # git's own error, under the failure
        fi
      fi
    fi
  fi

  # ── prompt — starship theme at the DEFAULT path (00-tools.zsh inits starship against
  # ~/.config/starship.toml with no STARSHIP_CONFIG). ──────────────────────────
  if blib_want prompt; then
    [[ -f "$dotfiles/core/starship/starship.toml" ]] && blib_link "$dotfiles/core/starship/starship.toml" "$config/starship.toml"
  fi

  # ── git — Core gitconfig + the once-seeded local identity (os/<os>.gitconfig comes
  # from blib_link_os_layer). ──────────────────────────────────────────────────
  if blib_want git; then
    [[ -f "$dotfiles/core/git/gitconfig" ]] && blib_link "$dotfiles/core/git/gitconfig" "$HOME/.gitconfig"
    # seeded ONCE (copied, never tracked back, never relinked) via the shared blib_seed.
    blib_seed "$dotfiles/core/git/local.gitconfig.example" "$config/git/local.gitconfig" \
      "FILL IN your name & email"
  fi

  # ── tools — lazygit, mise, jujutsu, atuin, tealdeer, the cross-OS bin/clip*
  #    helpers, ssh, the seeded sesh config ──────────────────────────────────────
  if blib_want tools; then
    # lazygit tokyonight theme — DEFAULT path (reached via the `lg` alias + the
    # `prefix + g` tmux popup). In core.manifest, so it wires like starship above.
    [[ -f "$dotfiles/core/lazygit/config.yml" ]] && blib_link "$dotfiles/core/lazygit/config.yml" "$config/lazygit/config.yml"
    # mise — ADOPTED (real file), not symlinked, because mise REWRITES this file:
    # `mise use -g <tool>@<ver>` is documented in the config's own header, and through a
    # symlink it wrote into vendored core/ and stripped the pin comments on the way. See
    # blib_adopt for the full reasoning, the drift trade, and why conf.d is the wrong fix.
    [[ -f "$dotfiles/core/mise/config.toml" ]] && blib_adopt "$dotfiles/core/mise/config.toml" "$config/mise/config.toml" "mise rewrites this file; yours to edit"
    # jujutsu (jj) — OPT-IN colocated git companion. Linked unconditionally (like lazygit
    # above); the config is inert without the jj binary, and the zsh aliases are HAVE_JJ-gated.
    [[ -f "$dotfiles/core/jujutsu/config.toml" ]] && blib_link "$dotfiles/core/jujutsu/config.toml" "$config/jj/config.toml"
    # atuin — the config 00-tools.zsh's `atuin init zsh` never had. DEFAULT path (no
    # ATUIN_CONFIG_DIR needed), linked unconditionally like the two above; inert without
    # the binary. NOTE: a hand-written ~/.config/atuin/config.toml is BACKED UP by
    # blib_link (…pre-dotfiles.<stamp>.<pid>, and it says so) — re-apply anything local
    # via ATUIN_* env in the
    # OS/host layer, which is also how a machine turns the daemon on. CAVEAT: an ATUIN_*
    # override only reaches atuin for a key the Core config does NOT itself set (atuin adds
    # the config file as a source AFTER the environment, so the file wins). See that file's
    # header for the ten it sets; varying one of those means deleting it, not exporting.
    [[ -f "$dotfiles/core/atuin/config.toml" ]] && blib_link "$dotfiles/core/atuin/config.toml" "$config/atuin/config.toml"
    # tealdeer — the `tldr` binary's config, DEFAULT path. Linked unconditionally like the
    # three above and inert without the binary. It exists to turn ON auto_update, which
    # upstream ships OFF: `help` is a Core alias but nothing refreshes the page cache, so a
    # fresh box's `help` fails until someone runs `tldr --update` by hand.
    [[ -f "$dotfiles/core/tealdeer/config.toml" ]] && blib_link "$dotfiles/core/tealdeer/config.toml" "$config/tealdeer/config.toml"
    # portable sesh config, seeded ONCE (edited locally, never tracked back).
    blib_seed "$dotfiles/core/sesh/sesh.toml.example" "$config/sesh/sesh.toml" \
      "edit freely; not tracked from here"

    # cross-OS helper scripts from Core onto PATH (~/.local/bin).
    if [[ -d "$dotfiles/core/bin" ]]; then
      _blib_dry || [[ -d "$HOME/.local/bin" ]] || mkdir -p "$HOME/.local/bin"
      for s in clip clip-paste; do
        if [[ -f "$dotfiles/core/bin/$s" ]]; then
          blib_link "$dotfiles/core/bin/$s" "$HOME/.local/bin/$s"
          _blib_dry || _blib_ensure_exec "$dotfiles/core/bin/$s"
        fi
      done
    fi

    # ssh client config (keys are NEVER tracked — only ssh/config). Core's, from
    # core/, like every other file above: this used to read "$dotfiles/ssh/config" —
    # the OS repo's ROOT — so Core's shared library had a hard dependency on a file
    # each of nine repos had to happen to provide at exactly that path, and the
    # [[ -f ]] guard made "the repo forgot" and "the repo opted out" the same
    # outcome. Seven repos provided it, with byte-identical `Host *` blocks (#450).
    #
    # ssh is strict about permissions: ~/.ssh must be 0700, ControlMaster needs the
    # sockets dir to exist, and config.d is where the host-local overrides the
    # vendored config Includes live (see core/ssh/config's header for the
    # first-match-wins ordering that makes them win).
    #
    # NO chmod on the config file itself. ssh refuses a config that is group- or
    # world-WRITABLE; git checks out 0644, which already satisfies that. The old
    # `chmod 600 "$dotfiles/ssh/config"` reached into the consumer repo's working
    # tree to change a tracked file's mode — and now that the file lives in core/,
    # it would be Core chmod'ing its own vendored tree in nine repos. Don't restore it.
    if [[ -f "$dotfiles/core/ssh/config" ]]; then
      if _blib_dry; then
        blib_say "would link core/ssh/config into ~/.ssh (0700 ~/.ssh + sockets + config.d)"
      else
        blib_say "symlinking core/ssh/config"
        _blib_private_dir "$HOME/.ssh" "$HOME/.ssh/sockets" "$HOME/.ssh/config.d"
        blib_link "$dotfiles/core/ssh/config" "$HOME/.ssh/config"
        blib_ok "ssh/config linked into ~/.ssh (generate a key with: ssh-keygen -t ed25519)"
      fi
    fi
  fi
}

# ── symlink the OS-native overlays ────────────────────────────────────────────
# blib_link_os_layer <dotfiles> <config> <os> — link the five OS overlay files when
# present: os/<os>.conf → tmux/os.conf, os/<os>.zsh → zsh/80-os.zsh (the loader's OS
# band), os/<os>.gitconfig → git/os.gitconfig (included by Core's gitconfig),
# os/<os>.capabilities → zsh/os.capabilities (read by Core's 02-capabilities.zsh), and
# ssh/os.conf → ~/.ssh/config.d/50-os.conf (Included by Core's ssh/config).
#
# The ssh overlay is the ESCAPE HATCH for #450, and it is deliberately the only one
# whose source is NOT under os/: it is named ssh/os.conf, next to where each repo's
# ssh/config used to sit, so a repo that genuinely needs OS-specific ssh has an
# obvious place to put THAT — rather than re-forking the whole client config, which
# is how seven repos came to hand-maintain byte-identical copies of one file. No OS
# repo ships one today; the [[ -f ]] guard makes that the normal case, not a gap.
blib_link_os_layer() {
  local dotfiles="$1" config="$2" os="$3"
  # Each overlay rides with its Core group: os.conf→tmux, os.gitconfig→git, os.zsh→zsh,
  # ssh/os.conf→tools (the group that links Core's ssh/config in the first place).
  if blib_want tmux && [[ -f "$dotfiles/os/$os.conf" ]]; then
    blib_link "$dotfiles/os/$os.conf" "$config/tmux/os.conf"
  fi
  if blib_want git && [[ -f "$dotfiles/os/$os.gitconfig" ]]; then
    blib_link "$dotfiles/os/$os.gitconfig" "$config/git/os.gitconfig"
  fi
  if blib_want zsh && [[ -f "$dotfiles/os/$os.zsh" ]]; then
    blib_say "symlinking $os OS-native layer"
    # v4: the OS layer is the numbered fragment 80-os.zsh (band 70-84). The loader globs
    # it by NN prefix and sources it in order, like every other fragment.
    blib_link "$dotfiles/os/$os.zsh" "$config/zsh/80-os.zsh"
  fi
  # v5: the capability DECLARATION (#663) — the OS layer's package-manager verbs,
  # scheduler and opt-in tool list as KEY=value data, read (never sourced) by Core's
  # zsh/02-capabilities.zsh and by maint/dotfiles-maint.sh, which is bash.
  #
  # It rides with the zsh group and lands in $ZSH_CFG beside the fragments because that
  # is the one directory both readers already know how to find. It is NOT itself a
  # fragment: the loader globs [0-9][0-9]-*.zsh, so an un-numbered, un-.zsh file is
  # never sourced into your shell — which is the entire point of shipping it as data.
  #
  # UNNUMBERED DESTINATION, deliberately. os/<os>.zsh lands at 80- because it is ORDERED
  # against the rest of the chain; a declaration is read on demand by whoever wants it,
  # so a band number would only imply a load position it does not have.
  #
  # The [[ -f ]] guard was the migration path while no OS repo had authored a declaration.
  # #667 authored them, so on a synced repo this now links — and the guard keeps its second
  # job: it is what makes a Role repo (no os/ band) and a partially-synced checkout a no-op
  # rather than an error.
  #
  # THIS LINK IS NOW LOAD-BEARING, which it was not before #763. Core used to carry built-in
  # package-manager and scheduler tables behind the declaration, so a box with no symlink
  # kept working on those; they are gone. Without this link `up` has no upgrade verb,
  # `maint-install` refuses on systemd/launchd and core-doctor prints no install hint —
  # each saying so in its own voice, and each naming `--links-only` as the fix. Presence is
  # enforced by the audit (§9c), not by bootstrap: a bootstrap that hard-failed here would
  # be refusing to set up the very box that needs setting up.
  #
  # "warns once" is what this comment used to claim, and it was false twice over (#715):
  # there is no once-per-box state anywhere in that fragment, and the warning fired on
  # every shell. Silence is now the default there and the warning is opt-in via
  # CORE_CAP_LOUD — precisely because this guard makes absence the normal state.
  if blib_want zsh && [[ -f "$dotfiles/os/$os.capabilities" ]]; then
    blib_link "$dotfiles/os/$os.capabilities" "$config/zsh/os.capabilities"
  fi
  # ssh overlay → a config.d drop-in. Numbered 50- so a host-local file can sort either
  # side of it deliberately; Core's Include globs *.conf in lexical order, and ssh's
  # first-match-wins means a lower number beats this one. Directory created here rather
  # than relied upon: `--only zsh` skips blib_link_core, which is what creates it.
  if blib_want tools && [[ -f "$dotfiles/ssh/os.conf" ]]; then
    _blib_dry || _blib_private_dir "$HOME/.ssh" "$HOME/.ssh/config.d"
    blib_link "$dotfiles/ssh/os.conf" "$HOME/.ssh/config.d/50-os.conf"
  fi
}

# ── symlink the Role overlays ─────────────────────────────────────────────────
# blib_link_role_layer <dotfiles> <config> <role> — the Role-layer twin of
# blib_link_os_layer, for the repos that sit ON TOP of an OS-native layer rather than
# being one: dotfiles-Offense (role `offensive`) and dotfiles-Defense (role `defense`).
#
# <role> names BOTH the directory and the file stem, exactly as <os> does above, so
# no SOURCE file has to move: offensive/offensive.zsh and defense/defense.zsh are
# already where this expects them.
#
#   <role>/<role>.zsh   → zsh/85-<role>.zsh   (the loader's Role band, 85-94)
#   <role>/<role>.conf  → tmux/role.conf      (Core's tmux.conf sources this last)
#   <role>/templates/   → <config>/<role>/templates
#
# ONE DESTINATION MOVED, and this is the record of it. dotfiles-Defense always landed
# its templates at <config>/defense/templates, but the offensive repo hand-rolled
# <config>/kali/templates — named for the distro, which is exactly the naming the rename
# retired. Adopting this helper there relocated them to <config>/offensive/templates and
# updated the two shipped docs that quoted the old path by hand (offensive/hacktheplanet's
# pseudo-shell.py line, and offensive/ippsec). Kept as the reason the destination is named
# for the ROLE and not the distro. Deliberately NOT solved with a compat symlink (it would
# preserve a ~/.config/kali/ on a repo no longer called Kali) or a namespace parameter
# (an argument whose only job is to keep a retired name alive).
#
# BOTH ROLE REPOS CALL THIS. Offense adopted it first; Defense followed in #976 (its
# dotfiles-Defense#292), retiring the wire_defense_stage this comment, core.manifest and
# PORTING-MATRIX.md all used to describe as outstanding. Nothing hand-rolls the 85 band now.
#
# Defense takes TWO of the three links (85-defense.zsh and templates) and not the third:
# dotfiles-Defense/defense/ ships no defense.conf, whereas Offense does ship
# offensive.conf, so the tmux branch below is [[ -f ]]-guarded and simply no-ops there.
#
# This exists because both role repos hand-rolled the same links and had drifted while
# they did: Defense honoured BLIB_DRY directly rather than the library's _blib_dry() when
# dropping the stale pre-v4 link, and Offense did not — so a --dry-run in one repo mutated
# the box and in the other did not. Both now go through the _blib_dry() guard below, which
# is the divergence this helper existed to end.
#
# ONE ROLE PER BOX. Both roles land on band 85, so a machine that wired Offense and
# then Defense would have 85-offensive.zsh and 85-defense.zsh loading in glob order and
# a single tmux/role.conf that only the second one to run owns. That is not a supported
# configuration — an attacker station and an analyst station are different boxes — and
# spreading the roles across separate bands would only make the breakage quieter.
#
# NO role gitconfig hook, deliberately: Core's gitconfig [include]s os.gitconfig and
# local.gitconfig only, neither role repo has ever had one, and an unused include is a
# hook that rots. Add it here AND in git/gitconfig if a role ever needs one.
blib_link_role_layer() {
  local dotfiles="$1" config="$2" role="$3"

  if blib_want zsh && [[ -f "$dotfiles/$role/$role.zsh" ]]; then
    blib_say "symlinking $role role layer"
    # v4: the loader globs NUMBERED fragments ($ZSH_CFG/NN-*.zsh), so a pre-v4 unnumbered
    # link is not just stale — it is INERT, and it sits there looking wired. Drop it, via
    # the dry-run guard so a preview stays a preview.
    if [[ -L "$config/zsh/$role.zsh" ]]; then
      if _blib_dry; then
        blib_say "would drop stale pre-v4 link: $config/zsh/$role.zsh"
      else
        rm -f "$config/zsh/$role.zsh"
      fi
    fi
    blib_link "$dotfiles/$role/$role.zsh" "$config/zsh/85-$role.zsh"
  fi

  if blib_want tmux && [[ -f "$dotfiles/$role/$role.conf" ]]; then
    blib_link "$dotfiles/$role/$role.conf" "$config/tmux/role.conf"
  fi

  # Templates ride with the zsh group: they are the role's scaffolding (engagement /
  # case skeletons), surfaced under $config for discoverability. The role's own helpers
  # read them out of the checkout, not from here.
  if blib_want zsh && [[ -d "$dotfiles/$role/templates" ]]; then
    blib_link "$dotfiles/$role/templates" "$config/$role/templates"
  fi
}

# ── wiring summary ────────────────────────────────────────────────────────────
# blib_wire_summary — print the BLIB_* tallies accumulated by blib_link / blib_seed
# since the counters were last reset (they start at 0 on source). Optional: a caller
# that wants a one-line "N linked · M seeded · K backed up" footer calls this after
# its wire_links. Prefixes "(dry run) " under BLIB_DRY so a preview reads as a preview.
# "backed up" and "relinked" are separate on purpose: the first promises a restorable
# .pre-dotfiles.<stamp>.<pid> file on disk, the second only that the old target was
# printed. Both are now also announced individually as they happen (#463) — this footer
# is the tally, not the record.
blib_wire_summary() {
  local pre=""
  _blib_dry && pre="(dry run) "
  blib_ok "${pre}${BLIB_LINKED} linked · ${BLIB_SEEDED} seeded · ${BLIB_BACKED} backed up · ${BLIB_RELINKED} relinked · ${BLIB_SKIPPED} skipped"
}

# ── the host's relink stamp (#1154) ───────────────────────────────────────────
# blib_write_relink_stamp <dotfiles> <full|links-only> — record, ON THE HOST, which Core
# this box's symlinks were last wired against. core.lock says what a REPO vendored; nothing
# said what a BOX had relinked, so a contract change (#667 → #763) had to guess when the
# fleet had re-bootstrapped. core-doctor compares this stamp against the checkout's
# core.lock, and 60-update.zsh nudges on a mismatch.
#
# HOST STATE, NOT VENDORED: $XDG_STATE_HOME/dotfiles-core/, the directory the whatsnew and
# welcome stamps already live in. Same key=value shape as core.lock and os.capabilities —
# READ, NEVER SOURCED; the values are copied verbatim, so nothing in them is ever expanded.
#
# The caller decides WHETHER a run earned a stamp (blib_main: not on --dry-run, not on a
# --only/--skip partial wiring); this decides only what it says. Written to a temp file and
# renamed, so a run that dies mid-write leaves the previous stamp, never a torn one — and a
# run that aborts before it gets here leaves the previous stamp too, which is the point.
# No readable core.lock (Core itself, an unsynced checkout): nothing to compare against,
# so no stamp. Returns 0 either way — a stamp is a record, never a reason to fail a run.
blib_write_relink_stamp() {
  local dotfiles="$1" mode="$2" lock line k v sha="" tag="" ver="" libver="" dir stamp tmp body old pend rc=0
  lock="$dotfiles/core.lock"
  [[ -r "$lock" ]] || return 0
  # Physical path: the zsh reader derives the checkout from a :A-resolved symlink, so a
  # logical path through a symlinked parent would read as "another checkout".
  dotfiles="$(cd "$dotfiles" 2>/dev/null && pwd -P)" || dotfiles="$1"
  if _blib_dry; then
    blib_say "(dry run) would stamp this host's relink"
    return 0
  fi
  # An automatic update that needed this full run left a note asking for it; this was it.
  pend="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-maint/bootstrap-pending"
  if [[ "$mode" == full && -s "$pend" ]]; then
    # grep exits 1 when this was the note's only line, the usual case: caught here, or the
    # caller's `set -e` ends the run before the note is cleared or the stamp written. 2 is a
    # read error, where the note may name other checkouts and is left alone.
    body="$(grep -vxF "$dotfiles/bootstrap.sh" "$pend" 2>/dev/null)" || rc=$?
    if ((rc < 2)); then
      { printf '%s' "${body:+$body
}" >"$pend"; } 2>/dev/null || blib_warn "could not update $pend — it will keep asking for this run"
    fi
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in \#* | "") continue ;; esac
    k="${line%%=*}" v="${line#*=}"
    case "$k" in
    core_sha) [[ -n "$sha" ]] || sha="$v" ;;
    core_tag) [[ -n "$tag" ]] || tag="$v" ;;
    core_version) [[ -n "$ver" ]] || ver="$v" ;;
    esac
  done <"$lock"
  # The lib floor: the version of the lib that ACTUALLY RAN, which is the vendored tree's
  # core.version beside lib/ — not core.lock's claim about it.
  if [[ -r "${BASH_SOURCE[0]%/*}/../core.version" ]]; then
    IFS= read -r libver <"${BASH_SOURCE[0]%/*}/../core.version" || true
  fi
  dir="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-core"
  stamp="$dir/bootstrap.lock"
  tmp="$stamp.tmp.$$"
  body="$(printf 'core_sha=%s\ncore_tag=%s\ncore_version=%s\nlib_version=%s\nmode=%s\ndotfiles=%s' \
    "$sha" "$tag" "$ver" "$libver" "$mode" "$dotfiles")"
  # A SECOND IDENTICAL RUN TOUCHES NOTHING. The scaffolded test/check-links.sh shims mkdir/mv
  # on a bootstrap's second run and reads any call as a change (#999), so a stamp rewritten
  # every run would red every OS repo's idempotency witness. Compared WITHOUT linked_at —
  # which therefore records when this box FIRST wired this Core in this mode, not the
  # latest re-run — through builtins only (read, [[ ]]), never a shimmed command.
  if [[ -r "$stamp" ]]; then
    old=""
    while IFS= read -r line || [[ -n "$line" ]]; do
      case "$line" in \#* | linked_at=*) continue ;; esac
      old="${old:+$old
}$line"
    done <"$stamp"
    if [[ "$old" == "$body" ]]; then
      blib_ok "relink stamp current: ${tag:-${sha:0:12}} (${mode})"
      return 0
    fi
  fi
  [[ -d "$dir" ]] || mkdir -p "$dir" 2>/dev/null || {
    blib_warn "could not create $dir — this host's relink is not stamped"
    return 0
  }
  if {
    printf '# GENERATED by bootstrap.sh (core/lib/bootstrap-lib.sh) — this HOST last relinked here.\n'
    printf '# Read, never sourced, by core-doctor and the shell-start nudge. Never hand-edit.\n'
    printf '%s\nlinked_at=%s\n' "$body" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  } >"$tmp" 2>/dev/null && mv -f "$tmp" "$stamp" 2>/dev/null; then
    blib_ok "relink stamped: ${tag:-${sha:0:12}} (${mode})"
  else
    rm -f "$tmp" 2>/dev/null
    blib_warn "could not write $stamp — this host's relink is not stamped"
  fi
  return 0
}

# ── write the .zshrc entry loader ─────────────────────────────────────────────
# blib_write_zshrc_loader [ignored...] — write the managed ~/.zshrc that sets the env
# the Core fragments expect and sources the vendored v4 loader. v4 needs no module list:
# the loader globs the numbered fragments (Core NN-*.zsh + the OS 80-os.zsh + any role
# 85-*.zsh + host 99-local.zsh) itself, so a role repo just symlinks its fragment into
# the 85 band (no custom-list arg). Any legacy args are accepted and IGNORED so a
# pre-v4 caller does not break. Idempotent: a no-op if a "dotfiles-managed v4" loader is
# already in place; backs up any prior ~/.zshrc first (incl. a pre-v4 "v2" one, which no
# longer matches, so it is upgraded). The heredocs are single-quoted, so $HOME/$ZDOTDIR/
# etc. stay LITERAL in the written file (evaluated at shell start, not at write time).
#
# The entry file EXPORTS ZDOTDIR (see the heredoc below), so it must also exist AT
# $ZDOTDIR/.zshrc — see _blib_seed_zdotdir_rc.
blib_write_zshrc_loader() {
  blib_want zsh || return 0   # the .zshrc loader belongs to the zsh group
  local rc="$HOME/.zshrc" rc_bak=""

  if [[ -f "$rc" ]] && grep -q "dotfiles-managed v4" "$rc" 2>/dev/null; then
    # Already managed — but a box bootstrapped before the seeding below existed still
    # has no $ZDOTDIR/.zshrc, so reconcile that here rather than only on a fresh write.
    _blib_seed_zdotdir_rc "$rc"
    return 0
  fi
  if _blib_dry; then
    blib_say "would write managed ~/.zshrc loader (v4 numbered-fragment glob)"
    # Announce AND COUNT the displacement, in the order the real run performs it (#1057).
    # This is the one action in the whole wiring pass that touches a file the user owns,
    # and it was the only backup site whose dry branch hid it: the plan said "would write"
    # and the tally closed "0 backed up", then the real run warned that it had moved their
    # ~/.zshrc. blib_link (would back up + link) and blib_install_system_file (would back
    # up + write) have both always said it, and the phrase is deliberately theirs so the
    # library has ONE grep for "a backup was planned".
    if [[ -f "$rc" ]]; then
      blib_say "would back up + write: $rc"
      BLIB_BACKED=$((BLIB_BACKED + 1))
    fi
    # Preview the seeding too — BLIB_DRY's contract is the FULL plan, and this is a
    # second file the real run creates.
    _blib_seed_zdotdir_rc "$rc"
    return 0
  fi
  blib_say "writing .zshrc loader"
  # Same one format as blib_link, via the same helper (#464) — and announced, for the
  # same reason (#463). This one is a `cp` rather than a `mv` because the heredoc below
  # overwrites $rc in place; the user's prior ~/.zshrc is still displaced from the only
  # location that matters to them, so it is still worth saying out loud.
  if [[ -f "$rc" ]]; then
    rc_bak="$rc.$(_blib_backup_suffix)"
    cp "$rc" "$rc_bak"
    blib_warn "backed up existing $rc -> $rc_bak"
    # Counted like every other backup site, so the closing tally cannot say "0 backed up"
    # beside the warning above (#1026).
    BLIB_BACKED=$((BLIB_BACKED + 1))
  fi

  cat >"$rc" <<'ZRC'
# dotfiles-managed v4 — do not hand-edit; local tweaks go in ~/.config/zsh/99-local.zsh
# This entry file sets the env the Core fragments expect (no ~/.zshenv is assumed), then
# sources the vendored v4 loader, which globs the numbered fragments and sources them in
# NN order.

# ── XDG + env ─────────────────────────────────────────────────────────────────
: "${XDG_CONFIG_HOME:=$HOME/.config}"
: "${XDG_STATE_HOME:=$HOME/.local/state}"
: "${XDG_CACHE_HOME:=$HOME/.cache}"
: "${XDG_DATA_HOME:=$HOME/.local/share}"
export EDITOR=nvim VISUAL=nvim
export NOTES_DIR="${NOTES_DIR:-$HOME/Notes}"

# ── the vendored v4 loader ────────────────────────────────────────────────────
# 10-options.zsh owns the nav/glob setopts + compinit + completion zstyles; 15-history.zsh
# owns HISTFILE/HISTSIZE. v4 keeps mutable state OUT of the config tree: history →
# $XDG_STATE_HOME, compdump → $XDG_CACHE_HOME, plugins → $XDG_DATA_HOME. ZSH_CFG is the
# config dir where the numbered fragment symlinks (and their .zwc wordcode) live.
: "${ZDOTDIR:=$XDG_CONFIG_HOME/zsh}"
export ZDOTDIR
ZSH_CFG="$ZDOTDIR"

if [[ -r "$ZSH_CFG/loader.zsh" ]]; then
  source "$ZSH_CFG/loader.zsh"
else
  print -u2 -- "zshrc: Core loader not found at $ZSH_CFG/loader.zsh — re-run the dotfiles bootstrap to (re)link Core."
fi
ZRC
  _blib_seed_zdotdir_rc "$rc"
}

# _blib_seed_zdotdir_rc <managed-rc> — make the entry file reachable AT $ZDOTDIR too.
#
# The managed ~/.zshrc EXPORTS ZDOTDIR=$XDG_CONFIG_HOME/zsh. That is fine for the shell
# that reads ~/.zshrc (ZDOTDIR is unset at that point, so zsh looks in $HOME), but every
# zsh started from inside it INHERITS the export and looks in $ZDOTDIR instead — where,
# without this, there is no .zshrc/.zshenv/.zprofile/.zlogin at all. zsh then treats the
# user as brand new and runs zsh-newuser-install, and none of Core loads. `exec zsh` is
# the documented first step after a bootstrap (README "Getting Started"), so the very
# first thing a fresh box is told to do walked straight into the wizard.
#
# Worse than the wizard: on a non-TTY there is no wizard, just a shell with no Core.
# And the wizard's own option (0) writes a comment-only $ZDOTDIR/.zshrc, which silences
# it permanently while leaving the shell empty — the failure becomes invisible.
#
# Seed it as a LINK, not a copy, so it tracks ~/.zshrc when the loader is regenerated.
# Re-entrant by construction: the file resolves ZDOTDIR with := (a no-op when already
# exported) and loader.zsh globs [0-9][0-9]-*.zsh, which ".zshrc" cannot match — so being
# read via $ZDOTDIR sources the fragments exactly once, same as via $HOME.
_blib_seed_zdotdir_rc() {
  local rc="$1"
  # Resolve ZDOTDIR the same way the written entry file does.
  local zdot="${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}"
  # ZDOTDIR pointing at $HOME means ~/.zshrc IS the $ZDOTDIR entry — nothing to seed, and
  # linking would make it its own target.
  [[ -n "$zdot" && "$zdot" != "$HOME" ]] || return 0
  local dst="$zdot/.zshrc"
  # INVERTED LAYOUT: some setups point ~/.zshrc AT $ZDOTDIR/.zshrc rather than the other
  # way round. The two path STRINGS still differ, so a string compare sees nothing wrong,
  # but they are one file — and blib_link would move the real file aside and leave the two
  # symlinks referring to each other. That is an ELOOP on the next shell: zsh resolves
  # $ZDOTDIR/.zshrc → ~/.zshrc → $ZDOTDIR/.zshrc and gives up. Compare RESOLVED files
  # (-ef is dev+inode, symlinks followed), gated on rc actually being a link so the normal
  # layout — where dst is our own symlink back to a real rc — still reaches blib_link and
  # keeps its idempotent no-op accounting.
  if [[ -L "$rc" && "$rc" -ef "$dst" ]]; then
    blib_warn "$dst already resolves to $rc — leaving it alone (linking would make a symlink cycle)"
    return 0
  fi
  # On a FRESH dry run ~/.zshrc has not been written yet, so blib_link would report the
  # source missing rather than previewing the link. Say what the real run would do.
  if _blib_dry && [[ ! -e "$rc" ]]; then
    blib_say "would seed $dst -> ~/.zshrc"
    return 0
  fi
  blib_link "$rc" "$dst"
}

# ── privilege escalation ──────────────────────────────────────────────────────
# _blib_priv <cmd...> — run CMD under $BLIB_SU (default `sudo`), or directly when
# it's empty (already root). Keeps the escalator a single token and never invokes an
# empty-string command — so a doas-only box (BLIB_SU=doas) or a root box (BLIB_SU="")
# both work. A caller on Alpine sets BLIB_SU="$SU" before calling the helpers below.
_blib_priv() {
  local su="${BLIB_SU-sudo}"
  if [[ -n "$su" ]]; then "$su" "$@"; else "$@"; fi
}
# blib_priv is the PUBLIC name for the same thing — an OS bootstrap should call this for
# every privileged command instead of writing `sudo` inline. `_blib_priv` predates it and
# stays as the internal spelling the helpers in this file already use.
blib_priv() { _blib_priv "$@"; }

# ── non-destructive write of a ROOT-OWNED system file ─────────────────────────
# blib_install_system_file <rendered-content> <dst> — install CONTENT at DST under
# $BLIB_SU, backing up whatever was there first. The system-file counterpart to blib_link:
# same guarantee (nothing the user owned is destroyed unannounced), same backup naming, same
# BLIB_BACKED tally, same BLIB_DRY behaviour.
#
# WHY THIS EXISTS. blib_link has backed up a displaced real file since the beginning, but the
# other way a bootstrap writes to a machine — `_blib_priv tee` into /etc — had no equivalent,
# so every OS repo hand-rolled it, and one did not. `dotfiles-Arch` rendered /etc/wsl.conf and
# teed it over the top on every run of a script its own docs call idempotent. That was not a
# theoretical hazard: on a real box the pre-existing /etc/wsl.conf carried `[boot] systemd=true`
# and the run destroyed it (#475). A file under /etc is the one class where the user has the
# least ability to notice and the most to lose — it is not in their home, no editor has it
# open, and the loss surfaces at the next boot.
#
# THREE OUTCOMES, and the first is the common one:
#   • byte-identical  → nothing is written, nothing is counted, nothing is said. This is what
#     makes a second run genuinely idempotent rather than merely harmless-looking: without it
#     every re-run would produce another backup, and a directory of twenty identical
#     .pre-dotfiles copies is its own kind of damage.
#   • present and different → `cp -a` to <dst>.pre-dotfiles.<stamp>.<pid>, then write. `cp -a`,
#     NOT blib_link's `mv`: the original must stay in place with its owner, mode and timestamps
#     intact, because /etc entries are frequently read by something that must not see the file
#     briefly vanish, and because the backup should be root-owned like the original rather than
#     inheriting whoever ran the bootstrap. The stamp comes from _blib_backup_suffix, so a
#     system backup sorts and reads exactly like a dotfile one (#464) — one convention to know.
#   • absent → write it, and say so. No backup, nothing to count.
#
# COMPARISON IS A BASH STRING COMPARE, deliberately, and this is the one place it beats
# core_files_identical's `git hash-object`. This helper runs during provisioning, which on a
# fresh box can be BEFORE git is installed — and a comparison that errors is indistinguishable
# from "they differ", which would make every run take the backup-and-write branch: exactly the
# failure mode #572 documents for a missing `cmp`. A string compare needs no binary at all.
# Its one imprecision is that $(...) strips trailing newlines from both sides, so two renderings
# differing ONLY in trailing blank lines compare equal. That is the right direction: the quiet
# one. This helper always writes the same rendering, so the only way to reach that case is a
# human having touched the file, and treating that as "no change" leaves their file alone
# rather than backing it up and overwriting it to no visible purpose.
#
# The destination is read back through _blib_priv too — a 0600 root-owned file is not readable
# by the invoking user, and reading it directly would fail and be misread as "differs".
#
# Returns 0 on success or no-op. On failure it warns, records via blib_note_fail so
# blib_failures_report can surface it, and still returns 0 — a bootstrap must not die under
# `set -e` because one /etc write was refused, and the tally is what keeps that honest.
blib_install_system_file() {
  local content="${1-}" dst="${2-}" cur="" bak=""
  if [[ -z "$dst" ]]; then
    blib_warn "blib_install_system_file: no destination given"
    return 0
  fi
  # NORMALISE THE CONTENT ONCE, and compare and write the same normalised value. $(...) below
  # strips trailing newlines from what is on disk but nothing strips them from the argument, so
  # a caller passing a heredoc — the natural way to render a config file, and the way every
  # /etc writer in the fleet does it — would compare unequal against the file this helper
  # itself just wrote, and take the back-up-and-rewrite branch on EVERY run. That is precisely
  # the non-idempotence the helper exists to remove, reintroduced one layer up.
  while [[ "$content" == *$'\n' ]]; do content="${content%$'\n'}"; done
  # `_blib_priv test -e`, not `[[ -e ]]`: the path may live in a directory the invoking user
  # cannot traverse, where a plain test answers "absent" for a file that is very much there.
  if _blib_priv test -e "$dst" 2>/dev/null; then
    cur="$(_blib_priv cat "$dst" 2>/dev/null || true)"
    if [[ "$cur" == "$content" ]]; then
      BLIB_SKIPPED=$((BLIB_SKIPPED + 1))
      return 0 # already exactly this — say nothing, count nothing, write nothing
    fi
    if _blib_dry; then
      blib_say "would back up + write: $dst"
      BLIB_BACKED=$((BLIB_BACKED + 1))
      return 0
    fi
    bak="$dst.$(_blib_backup_suffix)"
    if ! _blib_priv cp -a "$dst" "$bak" 2>/dev/null; then
      blib_note_fail "could not back up $dst — leaving it untouched rather than overwriting it"
      return 0
    fi
    # blib_warn (stderr), matching blib_link: this is a file the machine owned, and the notice
    # must survive a caller that pipes stdout to a log.
    blib_warn "backed up existing $dst -> $bak"
    BLIB_BACKED=$((BLIB_BACKED + 1))
  else
    if _blib_dry; then
      blib_say "would write: $dst"
      return 0
    fi
    _blib_priv mkdir -p "$(dirname "$dst")" 2>/dev/null || true
  fi
  if printf '%s\n' "$content" | _blib_priv tee "$dst" >/dev/null 2>&1; then
    blib_say "wrote $dst"
  else
    blib_note_fail "could not write $dst${bak:+ — the original is preserved at $bak}"
  fi
  return 0
}

# blib_resolve_su [--require] [--prefer TOOL] — resolve the escalator ONCE into BLIB_SU,
# and export it.
#
# Every OS bootstrap.sh hard-codes `sudo` at a dozen call sites. That is wrong on every box
# where there is no sudo to call — and those are exactly the boxes a bootstrap meets first:
# a distro container (fedora:latest and alpine:3.20 both ship without sudo), a WSL distro's
# first boot (root, before /etc/wsl.conf installs the default user), and a minimal Server
# image. The script then died at its FIRST package-manager line with `sudo: command not
# found` — exit 127 under `set -e`, before doing anything at all. It is also why
# bootstrap-test.yml can exercise only --links-only, and must pass BLIB_SU= to do even that.
#
# Precedence: an explicitly set BLIB_SU always wins, INCLUDING an empty one (BLIB_SU= means
# "run directly"), which is why this tests ${BLIB_SU+x} and not emptiness. Otherwise root
# needs nothing, else sudo, else doas.
#
# --require makes "not root and no escalator" a hard error (returns 1). Without it the
# caller gets an empty BLIB_SU and a warning, which is the correct outcome for a
# links-only run — wiring symlinks needs no privileges at all.
#
# --prefer TOOL puts TOOL at the FRONT of that order, and exists because sudo-first is not a
# universal fact. `dotfiles-Alpine` is the case: its os/alpine.capabilities declares "DOAS,
# NOT SUDO — the Alpine fact this file exists to declare", and says so explicitly for "the
# rare Alpine box that installs sudo as well". Without this flag, adopting this helper there
# would silently invert a declared OS fact — so the repo would have kept its hand-rolled
# probe, which is how `[[ "$(id -u)" -eq 0 ]]` survived there (#867). A helper the fleet
# cannot adopt without a behaviour change is a helper the fleet does not adopt.
#
# TOOL is not restricted to sudo/doas: it is tried through the same _blib_su_path discipline
# as the defaults, so `--prefer pkexec` resolves an absolute, executable pkexec or moves on.
# A TOOL that is also a default is tried once, not twice.
# _blib_su_path <name> — set $_BLIB_SU_PATH to NAME's absolute executable path and return
# 0, or return 1. `command -v` alone is not enough: it also resolves aliases, builtins and
# shell functions, so a `sudo()` function in the environment makes it print `sudo`. Require
# a value that starts with / and is actually executable.
_BLIB_SU_PATH=""
_blib_su_path() {
  local p
  p="$(command -v "$1" 2>/dev/null || true)"
  [[ "$p" == /* && -x "$p" ]] || return 1
  _BLIB_SU_PATH="$p"
  return 0
}

blib_resolve_su() {
  # Declared up here, not inside the branch that fills them: the root arm skips that branch
  # entirely, and a `local` inside it would leave `_su_found` unset for the test below —
  # fine today only because `&&` short-circuits first, which is a fact about the current
  # line order rather than about the code being right.
  local require=0 prefer="" _su_t="" _su_seen="" _su_found=0
  while (($#)); do
    case "$1" in
    --require) require=1 ;;
    --prefer)
      prefer="${2:-}"
      shift
      ;;
    --prefer=*) prefer="${1#--prefer=}" ;;
    # A typo must not read as "no flags given" — that would silently drop a --require and
    # turn a hard requirement into a warning, which is the direction that hurts.
    *)
      blib_warn "blib_resolve_su: unknown argument '$1'"
      return 2
      ;;
    esac
    shift
  done
  if [[ -n "${BLIB_SU+x}" ]]; then
    export BLIB_SU
    return 0
  fi
  # STRING compare, and tolerate `id` itself being unavailable. `[[ "$(id -u)" -eq 0 ]]` is
  # an ARITHMETIC comparison, and bash evaluates an empty string there as 0 — so on a box
  # where `id` is missing or off PATH the old form concluded "we are root", skipped the
  # --require error, and then ran every privileged command unescalated.
  #
  # $EUID rather than `id -u`: it is a bash BUILTIN, so it needs no PATH lookup, no fork,
  # and cannot be shadowed. The previous fix only failed CLOSED to "not root" when `id` was
  # missing, which is safe against a wrong answer but wrong against a right one — a genuine
  # root shell with no id/sudo/doas then got a --require failure, breaking the exact
  # minimal-root bootstrap this helper exists to support.
  local uid="$EUID"
  # Pin the ABSOLUTE path, not the bare name. "Resolve once" has to mean once: this file
  # also ships blib_user_bindirs_on_path, which deliberately prepends user-writable dirs
  # (~/.local/bin, $CARGO_HOME/bin, $GOBIN) to PATH — so a bare `sudo` recorded here would
  # be re-resolved against a DIFFERENT PATH at every later call. A `sudo` dropped in one of
  # those dirs would then receive the password prompt, and the keepalive would prime one
  # binary while _blib_priv escalated with another.
  #
  # _blib_su_path resolves a REAL EXECUTABLE or nothing: `command -v` also reports aliases,
  # builtins and shell FUNCTIONS, so an exported `sudo()` makes it print the bare word
  # `sudo`. Recording that would defeat the pinning above (a bare name is re-resolved at
  # every call) and could hand privileged execution to the function itself.
  if [[ "$uid" == "0" ]]; then
    BLIB_SU=""
  else
    # $prefer first when named, then the defaults. `seen` keeps a --prefer that names one of
    # the defaults from being probed twice; the case-glob form is bash 3.2-safe (no
    # associative array), which this file must be — macOS ships 2007's bash.
    for _su_t in ${prefer:+"$prefer"} sudo doas; do
      case " $_su_seen " in *" $_su_t "*) continue ;; esac
      _su_seen="$_su_seen $_su_t"
      if _blib_su_path "$_su_t"; then
        BLIB_SU="$_BLIB_SU_PATH"
        _su_found=1
        break
      fi
    done
  fi
  if [[ "$uid" != "0" ]] && ((!_su_found)); then
    BLIB_SU=""
    if ((require)); then
      # Names the list actually probed. With --prefer that is no longer "sudo or doas", and a
      # message naming tools the caller never asked for sends the operator to install the
      # wrong one.
      blib_warn "not root, and none of:${_su_seen} is installed — cannot install packages"
      blib_warn "re-run as root, install one of them, or use --links-only (which needs no privileges)"
      export BLIB_SU
      return 1
    fi
    blib_warn "no privilege escalator found — privileged steps run directly and may fail"
  fi
  export BLIB_SU
  return 0
}

# ── keep the sudo timestamp warm ──────────────────────────────────────────────
# blib_sudo_keepalive_start / blib_sudo_keepalive_stop — prime sudo ONCE up front, then
# refresh it in the background for the life of the caller.
#
# The bug this exists for: a bootstrap's privileged calls are interleaved with package
# builds that take MINUTES (cargo/go from source), comfortably outliving sudo's 5-minute
# timestamp. sudo writes its prompt to STDERR and reads the password from the TTY — so a
# later call whose stderr is redirected (`>/dev/null 2>&1`, ubiquitous in these scripts)
# stops dead at a prompt nobody can see. No output, no progress, indistinguishable from a
# hang, and it reproduces only on a box slow enough to cross the timeout.
#
# Only meaningful for sudo: doas has no refreshable timestamp and root has nothing to
# prime. Returns non-zero if the initial authentication fails, so a caller can abort
# before doing half a provision.
BLIB_SUDO_KEEPALIVE_PID=""
blib_sudo_keepalive_start() {
  # Match on the BASENAME, then invoke the RESOLVED token. BLIB_SU is documented as a single
  # command token, and `BLIB_SU=/usr/bin/sudo` is a perfectly valid one — but comparing it to
  # the literal string `sudo` silently declined to prime it, so the timestamp expired mid-run
  # and the invisible-prompt hang came straight back. Calling a bare `sudo` below would have
  # been the same bug from the other end (priming one binary, escalating with another).
  local su="${BLIB_SU-sudo}"
  [[ "${su##*/}" == sudo ]] || return 0
  [[ -z "$BLIB_SUDO_KEEPALIVE_PID" ]] || return 0 # already running
  # The refresh INTERVAL, seconds. 50s is a comfortable fraction of the timestamp lifetime
  # described above, not a tuning knob — no caller should need to change it for a real run.
  #
  # It is a variable rather than a literal for the TEST SUITE's benefit. It was introduced to
  # bound a stall in the block asserting that this loop refreshes with `sudo -n -v`, which
  # cost one full interval — 50.02s against the shipped default.
  #
  # That stall is INTERMITTENT (2 in 16 instrumented runs, not the constant first reported)
  # and its cause is still UNKNOWN. What sampling during a stall does show is that the loop
  # below did not act on its TERM until its sleeper expired, while the caller sat in
  # blib_sudo_keepalive_stop's `wait` — so the suspect is this trap/teardown path, not the
  # test's output capture as previously written here. scripts/test-core.sh carries the full
  # measurement and the two explanations already ruled out; read it before changing the loop.
  #
  # That teardown stall is FIXED below (#529): the TERM is now followed by a KILL, which
  # cannot be lost or ignored. So the seam is no longer what caps the damage — it bounds
  # only the TEST, and no real run should ever set it. The lost-signal mechanism itself was
  # never isolated; the note on the trap says exactly what is measured and what is not.
  #
  # The `>/dev/null 2>&1` on the loop below is what keeps this helper's own sleeper out of a
  # caller's pipe, and is load-bearing for exactly that reason — see the stdio note further
  # down. Do not remove it because "the refresher prints nothing anyway".
  #
  # FAIL-SAFE, not fail-closed: a non-numeric or zero override falls back to 50 rather than
  # erroring. This is a test seam, and a typo in it must not turn a provisioning run into a
  # busy-loop hammering sudo (or into a hard failure) on someone's machine.
  local interval="${BLIB_SUDO_KEEPALIVE_INTERVAL:-50}"
  [[ "$interval" =~ ^[1-9][0-9]*$ ]] || interval=50
  _blib_dry && {
    blib_say "would prime sudo and keep its timestamp warm for the run"
    return 0
  }
  # THE PRIME, chosen by how this run can answer a prompt (#1018).
  #
  # `sudo -v` is the right PROMPT when a person is at a terminal: it authenticates once,
  # visibly, and refreshes nothing else. It is the WRONG probe for a run with no terminal —
  # and not only because it cannot read a password. sudoers' `verifypw` defaults to `all`:
  # `-v` prompts unless EVERY rule matching the user is NOPASSWD, and Fedora's stock
  # `%wheel ALL=(ALL) ALL` beside a NOPASSWD drop-in is exactly one passworded rule too
  # many. Measured on a booted bootc host (docs/archive/NON-MUTABLE-HOST-PROPOSAL.md, R1): `sudo -l`
  # listed NOPASSWD for every command and `sudo -n true` succeeded, and this helper still
  # died — "a terminal is required to read the password" — and the driver reported
  # "authentication failed" for a run that had never been asked for a password.
  #
  # So, without a terminal: `-n -v` first (validates non-interactively — a warm ticket, or
  # rules that satisfy verifypw), then `-n true` (a NOPASSWD user whom `-v` alone would
  # prompt — the case above; the refresher below then keeps failing its `-n -v` harmlessly,
  # since every command is passwordless anyway). `-n true` is a fallback, not the first
  # probe, for the same reason the refresher uses `-v`: a sudoers restricted to the
  # provisioning commands denies `true`. With SUDO_ASKPASS set, `-A -v` is sudo's own
  # documented non-interactive path. Each failure says which of the three it was; the
  # driver's line after it ("cannot provision packages") is the consequence, not the cause.
  # "A terminal" means a CONTROLLING terminal — sudo reads the password from /dev/tty, not
  # from stdin, so `curl … | bash` at a real terminal must still get the interactive prime.
  #
  # At a terminal the same two silent probes go first, and `-v` prompts only when both fail.
  # verifypw bites there too, and worse: openSUSE's stock sudoers pairs `ALL ALL=(ALL) ALL`
  # with `Defaults targetpw`, so a NOPASSWD user was asked for ROOT's password, which no
  # answer satisfies on a box whose root account is locked.
  if { : </dev/tty; } 2>/dev/null; then
    "$su" -n -v 2>/dev/null || "$su" -n true 2>/dev/null || "$su" -v || return 1
  elif [[ -n "${SUDO_ASKPASS:-}" ]]; then
    "$su" -A -v || {
      blib_warn "sudo: the askpass helper did not authenticate (SUDO_ASKPASS=$SUDO_ASKPASS)"
      return 1
    }
  else
    "$su" -n -v 2>/dev/null || "$su" -n true 2>/dev/null || {
      blib_warn "sudo needs a password and there is no terminal to ask on — run from a terminal, set SUDO_ASKPASS to a helper, or grant this user NOPASSWD for the run"
      return 1
    }
  fi
  # `kill -0 "$$"`: $$ is the PARENT shell's pid even inside this background subshell, so
  # the refresher stops when the bootstrap exits even if the caller's trap is missed.
  # stdio redirected on purpose: the refresher OUTLIVES the call that started it, and a
  # child holding the caller's stdout keeps a pipe or command substitution open. A caller
  # writing `out=$(step_that_primes_sudo)` would then block until the whole bootstrap
  # exits, rather than returning — a hang observed nowhere near its cause.
  #
  # `-n -v` (not `-n true`): -v is sudo's VALIDATION mode, which refreshes the timestamp and
  # nothing else. `sudo -n true` additionally requires the account to be authorised to run
  # `true`, so on a sudoers restricted to the provisioning commands the refresh is denied,
  # the failure is swallowed by `|| true`, and the timestamp quietly expires — putting back
  # the invisible-prompt hang this whole helper exists to prevent.
  #
  # The trap is what makes stop() able to REAP. Without it, `kill` signals only this loop
  # shell; the `sleep` it is blocked in is a separate process that survives, orphaned, for
  # up to its full duration. Trapping TERM lets us kill the current sleeper explicitly.
  #
  # It is armed ONCE, BEFORE the loop — i.e. before anything can fork. Arming it per
  # iteration (after `sleep &`) left a window in which a sleeper already existed but no
  # handler did: the parent records the loop pid the instant `&` returns, so a stop()
  # landing in that window killed the loop under the DEFAULT disposition and orphaned the
  # freshly forked sleep for its full duration — the exact leak this helper exists to
  # prevent, surviving inside its own fix. Measured with the window held open: orphaned
  # 5/5 with the trap inside the loop, 0/5 with it hoisted.
  #
  # The handler names the JOB (`%%`), not a pid — neither `$!` nor a saved copy. Both pid
  # forms are wrong, in opposite directions:
  #   • a copy (`_sleeper=$!`) is assigned one statement AFTER the fork, so a TERM landing
  #     in between fires the handler holding the PREVIOUS sleeper and orphans the new one —
  #     the same race as arming the trap late, just narrower.
  #   • `$!` closes that (the fork sets it) but never clears: after `wait` reaps the
  #     sleeper, `$!` still holds its dead pid, so a TERM during the next `sudo -n -v` —
  #     a 50-second window, every iteration — signals that pid anyway. Once the box has
  #     cycled through the pid space it belongs to an unrelated process, and this runs as
  #     root. Verified: after `wait "$p"`, `$!` still equals `$p`.
  # A job spec has both properties at once, which is the whole reason to use one: the job
  # table is updated BY the fork (so `%%` names a just-forked sleeper, keeping the orphan
  # window shut) and CLEARED by the reap (so `kill %%` matches nothing at all once the
  # sleeper is gone, rather than something else). Verified both ways.
  {
    # kill THEN wait: without the wait the handler exits the moment the signal is sent, so
    # the loop shell dies while its sleeper is still alive or unreaped — and stop()'s own
    # `wait` returns on the shell, not the sleeper. Teardown then only LOOKED synchronous
    # because the test slept afterwards. Reaping here is what makes stop()'s contract true.
    #
    # TERM then KILL, because one TERM is not enough. A signal aimed at the sleeper is
    # sometimes accepted by kill(2) — rc 0 — and simply never acted on: the sleeper runs
    # its FULL interval and exits 0, while this handler blocks in `wait` and stop() blocks
    # behind it. Measured in-loop: `TRAP kill rc=0` followed 30.003s later by `TRAP wait
    # rc=0`, with the sleeper showing no signal blocked, ignored or caught (SigBlk/SigIgn/
    # SigCgt all zero) — so it was killable and the signal was lost, not refused. That is
    # the whole of #529: an intermittent 50s hang in a helper whose job is to keep a
    # provisioning run from hanging.
    #
    # The mechanism was NOT isolated. It reproduces only inside the full behavioral suite
    # (roughly 1 run in 2–3 at a 30s interval) and never standalone — not with a plain
    # sleeper, not through the suite's own `sleep` shim, and not at any delay between
    # start() and stop() from 0 to 50ms. So this is a fix validated by measurement rather
    # than by explanation, and it is written that way on purpose.
    #
    # A follow-up KILL costs nothing and cannot be lost or ignored. It is safe precisely
    # because the target is a bare `sleep`: no state, nothing to flush, nothing to corrupt.
    # There is deliberately NO grace period between the two — which signal actually ends the
    # sleeper does not matter, and pausing to let TERM land first would put latency straight
    # back into teardown.
    #
    # Do NOT read the sleeper's exit status as evidence about any of this. With no gap
    # between the signals, a sleeper that merely was not scheduled in between dies of KILL
    # and reports 137 even though TERM was delivered perfectly normally — so 137 and 143 are
    # scheduler-dependent outcomes and separate nothing. (An earlier version of this comment
    # cited a count of 137s as "rescues"; it could not have meant that.)
    #
    # What IS measured is the outcome: zero stalls across 7 instrumented suite runs with
    # stop() steady at 2–3ms, against roughly one 30s stall every 2–3 runs without the KILL.
    # And the gate in scripts/test-core.sh does not depend on any of that — it forces the
    # lost-signal case with a sleeper that ignores SIGTERM, where removing this line blocks
    # teardown for the whole interval every single time.
    trap 'kill %% 2>/dev/null; kill -9 %% 2>/dev/null; wait %% 2>/dev/null; exit 0' TERM
    while true; do
      "$su" -n -v 2>/dev/null || true
      sleep "$interval" &
      wait %% 2>/dev/null
      kill -0 "$$" 2>/dev/null || exit 0
    done
  } >/dev/null 2>&1 &
  BLIB_SUDO_KEEPALIVE_PID=$!
}
blib_sudo_keepalive_stop() {
  [[ -n "$BLIB_SUDO_KEEPALIVE_PID" ]] || return 0
  kill "$BLIB_SUDO_KEEPALIVE_PID" 2>/dev/null || true
  # `wait` for the refresher so stop() is synchronous: it returns once the loop has run its
  # TERM trap and torn down its sleeper, rather than leaving both to be reaped whenever.
  # Redirected because bash reports a signal-terminated job on stderr.
  wait "$BLIB_SUDO_KEEPALIVE_PID" 2>/dev/null || true
  BLIB_SUDO_KEEPALIVE_PID=""
}

# ── user bindirs on PATH ──────────────────────────────────────────────────────
# blib_user_bindirs_on_path — prepend the per-user bindirs that language installers write
# into, so a bootstrap's `command -v <tool>` guards tell the TRUTH.
#
# Without this those guards are answered by the PATH of whatever shell launched the
# bootstrap — on a fresh box, bash, which has none of these entries. `cargo install` writes
# ~/.cargo/bin and `go install` writes $GOBIN (~/.local/bin by convention here), while
# ~/.cargo/bin reaches PATH only inside a Core shell, which does not exist yet. So every
# guard reported "missing" and every re-run rebuilt the whole from-source tool set: minutes
# of work, silently discarded, on every single bootstrap.
#
# zsh/00-tools.zsh now prepends this SAME four-dir list, resolved the same way, before it
# probes for HAVE_* flags (#425 — it used to add only ~/.local/bin, and cargo-installed
# tools reached PATH a whole load-order band too late to be detected). The duplication is
# deliberate and the two must stay in step: this file is bash and runs before any Core shell
# exists, that one is zsh and runs in every interactive shell, so neither can source the
# other. Change the dirs or their resolution here, change them there.
#
# Only directories that EXIST are added, and never twice, so this is safe to call more than
# once and cannot inject a bogus PATH entry.
#
# The cargo/go dirs are RELOCATABLE and must be resolved through their env vars, not
# hard-coded: `cargo install` honours $CARGO_HOME and `go install` honours $GOBIN, then
# $GOPATH. Hard-coding ~/.cargo/bin means a box with a custom CARGO_HOME keeps missing its
# installed crates and rebuilding them on every run — the very bug this fixes, just moved
# somewhere less obvious. maint/dotfiles-maint.sh already resolves cargo the same way.
#
# GOPATH is a PATH LIST, and that distinction matters: with GOBIN unset, `go install`
# writes to the bin/ of GOPATH's FIRST entry. Expanding "${GOPATH}/bin" against
# GOPATH=/a:/b would probe the nonexistent "/a:/b/bin" — so the Go tools stay off PATH and
# get rebuilt every run, which is precisely the failure this helper exists to prevent.
# CARGO_HOME, by contrast, IS a single directory, so `${CARGO_HOME:-…}/bin` is correct.
blib_user_bindirs_on_path() {
  local d gobin gopath
  if [[ -n "${GOBIN:-}" ]]; then
    gobin="$GOBIN"
  else
    gopath="${GOPATH:-$HOME/go}"
    gobin="${gopath%%:*}/bin" # first entry only
  fi
  # mise's shims dir leads the list (so it lands LAST in PATH order), as in 00-tools.zsh:
  # it is there so a `mise use -g` tool is seen by the presence guards, not to decide
  # which binary runs (#1257).
  for d in "${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims" \
    "$HOME/.local/bin" \
    "${CARGO_HOME:-$HOME/.cargo}/bin" \
    "$gobin" \
    "$HOME/.atuin/bin"; do
    [[ -d "$d" ]] || continue
    case ":$PATH:" in
    *":$d:"*) ;;
    *) PATH="$d:$PATH" ;;
    esac
  done
  export PATH
}

# ── deferred failures ─────────────────────────────────────────────────────────
# blib_note_fail / blib_failed_count / blib_failures_report — record a best-effort step
# that did not work, then report them together at the end.
#
# A bootstrap is full of steps that must NOT abort the run: a COPR that is down, a
# rate-limited API, a crate that fails to build. Every one is therefore written `|| true`
# or `|| warn` — and the script then finished with "bootstrap complete" and exit 0, so a
# box that got none of its extra tooling was indistinguishable from a good one, to CI and
# to the operator alike.
#
# blib_failures_report returns non-zero when anything was recorded, so a caller can map
# that onto its own --strict flag.
BLIB_FAILED=()
blib_note_fail() {
  BLIB_FAILED[${#BLIB_FAILED[@]}]="$1" # bash 3.2-safe append (arrays have no += there)
  blib_warn "$1"
}
blib_failed_count() { printf '%s' "${#BLIB_FAILED[@]}"; }
blib_failures_report() {
  ((${#BLIB_FAILED[@]})) || return 0
  printf '\n%s%s%s %s\n' "${UX_YEL:-}" "${UX_WARN:-!}" "${UX_RST:-}" \
    "${#BLIB_FAILED[@]} step(s) did not complete:"
  # `"${arr[@]+"${arr[@]}"}"`: on bash 3.2 `set -u` treats an empty array expansion as
  # unset. The count guard above makes it non-empty here, but keep the idiom so a later
  # edit that moves this line cannot reintroduce the crash.
  printf '    - %s\n' "${BLIB_FAILED[@]+"${BLIB_FAILED[@]}"}"
  printf '\n'
  return 1
}

# ── pinned tool downloads ─────────────────────────────────────────────────────
# blib_install_tool_assets [name…] — install Core's HAVE_*-probed tools that the distro
# does not package, from the pinned, SHA-256-verified release assets in
# lib/tool-assets.tsv. No arguments means every tool in the table.
#
# The package manager wins: a tool whose first binary is already on PATH is skipped, so
# calling this AFTER the OS repo's own package install only fills the gaps. Each binary
# lands in ~/.local/bin. Linux only (macOS has its Brewfile).
#
# Best-effort, like every extra in a bootstrap: a download failure, an unknown arch or a
# checksum mismatch is recorded with blib_note_fail and the run carries on. A checksum
# mismatch never installs anything. Honours BLIB_DRY (prints the plan, downloads nothing)
# and DOTFILES_TOOL_ASSETS=0 (skip entirely). BLIB_TOOL_ASSETS overrides the table path,
# which is how the behavioural suite feeds it a local fixture.
_BLIB_HOME_CAPS="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)/home.capabilities"
_BLIB_HOME_MARKER="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles-core/home-only"
_BLIB_TOOL_ASSETS_DEFAULT="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)/tool-assets.tsv"

# _blib_is_musl — true on a musl libc box (Alpine), where a glibc-linked asset cannot start.
_blib_is_musl() {
  local f
  for f in /lib/ld-musl-*.so.1; do [[ -e "$f" ]] && return 0; done
  return 1
}

# _blib_unpack_with_ouch <dir> <url> — unpack <dir>/asset with ouch, itself one of the pinned
# tools and a single static binary, where the system lacks unzip or xz. ouch reads the format
# off the file name.
_blib_unpack_with_ouch() {
  command -v ouch >/dev/null 2>&1 || return 1
  ln -f "$1/asset" "$1/${2##*/}" && ouch decompress --yes --quiet --dir "$1/x" "$1/${2##*/}" >/dev/null 2>&1 </dev/null
}

# _blib_tool_asset_fetch <name> <version> <sha256> <url> <dir> <raw-name> — download one
# asset into <dir>, verify it, and unpack it to <dir>/x. An asset that is not an archive (a
# bare binary, or one .gz) lands as <dir>/x/<raw-name>. Non-zero, with the reason recorded,
# when there is nothing safe to install.
_blib_tool_asset_fetch() {
  local name="$1" ver="$2" want="$3" url="$4" tmp="$5" raw="$6" got rc=0
  if [[ ! "$want" =~ ^[0-9a-f]{64}$ ]]; then
    blib_note_fail "$name: no valid SHA-256 pinned — skipped"
    return 1
  fi
  blib_say "$name $ver (pinned download, sha256-checked)"
  curl -fsSL --retry 3 --retry-delay 2 -o "$tmp/asset" "$url" || rc=$?
  if ((rc != 0)); then
    blib_note_fail "$name: download failed (curl exit $rc) — $url"
    return 1
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    got="$(sha256sum "$tmp/asset" | cut -d' ' -f1)"
  else
    got="$(shasum -a 256 "$tmp/asset" | cut -d' ' -f1)"
  fi
  if [[ "$got" != "$want" ]]; then
    blib_note_fail "$name: SHA-256 mismatch (expected $want, got $got) — refused to install"
    return 1
  fi
  mkdir -p "$tmp/x"
  case "$url" in
  *.zip)
    if command -v unzip >/dev/null 2>&1; then
      unzip -qo "$tmp/asset" -d "$tmp/x" >/dev/null 2>&1 || rc=$?
    elif command -v python3 >/dev/null 2>&1; then
      python3 -I -m zipfile -e "$tmp/asset" "$tmp/x" >/dev/null 2>&1 || rc=$?
    elif command -v ouch >/dev/null 2>&1; then
      _blib_unpack_with_ouch "$tmp" "$url" || rc=$?
    else
      blib_note_fail "$name: the asset is a .zip and unzip is not installed — skipped"
      return 1
    fi
    ;;
  *.tar.* | *.tbz | *.tgz)
    # tar runs xz or bzip2 for the packed ones, and a small system can lack either.
    tar -xf "$tmp/asset" -C "$tmp/x" >/dev/null 2>&1 || _blib_unpack_with_ouch "$tmp" "$url" || rc=$?
    ;;
  *.gz) gzip -dc "$tmp/asset" >"$tmp/x/$raw" 2>/dev/null || rc=$? ;;
  *) cp "$tmp/asset" "$tmp/x/$raw" || rc=$? ;;
  esac
  if ((rc != 0)); then
    blib_note_fail "$name: could not unpack $url — skipped"
    return 1
  fi
  return 0
}

# _blib_tool_asset_install <name> <version> <bins> <sha256> <url> — one row: fetch,
# verify, unpack, and copy each named binary into ~/.local/bin.
_blib_tool_asset_install() {
  local name="$1" ver="$2" bins="$3" want="$4" url="$5" tmp b found
  url="${url//\{V\}/$ver}"
  if _blib_dry; then
    blib_say "(dry run) would install $name $ver (${bins//,/ }) from $url"
    return 0
  fi
  tmp="$(mktemp -d)" || return 0
  if ! _blib_tool_asset_fetch "$name" "$ver" "$want" "$url" "$tmp" "${bins%%,*}"; then
    rm -rf "$tmp"
    return 0
  fi
  mkdir -p "$HOME/.local/bin"
  local IFS=,
  for b in $bins; do
    # Archives nest the binary at different depths, so find it by name. No -perm
    # filter: zips do not always keep the exec bit, and install -m 0755 sets it anyway.
    found="$(find "$tmp/x" -type f -name "$b" -print 2>/dev/null | head -n 1)"
    if [[ -z "$found" ]]; then
      blib_note_fail "$name: no '$b' inside the asset — skipped"
      continue
    fi
    install -m 0755 "$found" "$HOME/.local/bin/$b"
    blib_ok "$b → ~/.local/bin/$b"
  done
  rm -rf "$tmp"
  return 0
}

blib_install_tool_assets() {
  [[ "${DOTFILES_TOOL_ASSETS:-1}" == 0 ]] && return 0
  [[ "$(uname -s)" == Linux ]] || return 0
  local table="${BLIB_TOOL_ASSETS:-$_BLIB_TOOL_ASSETS_DEFAULT}"
  if [[ ! -r "$table" ]]; then
    blib_note_fail "tool-assets table not found: $table"
    return 0
  fi
  local arch musl=0 want=" $* " seen=" " name ver row_arch libc bins sha url first
  arch="$(uname -m)"
  [[ "$arch" == arm64 ]] && arch=aarch64
  _blib_is_musl && musl=1
  # A previous run's ~/.local/bin may not be on PATH yet in a fresh bootstrap shell; add
  # it first so the presence probe below sees what this helper installed last time.
  blib_user_bindirs_on_path
  # Read through a file descriptor other than stdin, so a curl or unzip inside the loop
  # cannot swallow the rest of the table.
  while IFS=$'\t' read -r name ver row_arch libc bins sha url <&3; do
    case "$name" in '' | '#'*) continue ;; esac
    [[ $# -eq 0 || "$want" == *" $name "* ]] || continue
    [[ "$row_arch" == "$arch" ]] || continue
    seen="$seen$name "
    first="${bins%%,*}"
    if command -v "$first" >/dev/null 2>&1; then
      blib_ok "$name already present — skipping"
      continue
    fi
    if [[ "$libc" == gnu ]] && ((musl)); then
      blib_note_fail "$name: only a glibc build is pinned for $arch, and this box is musl — install it by hand"
      continue
    fi
    _blib_tool_asset_install "$name" "$ver" "$bins" "$sha" "$url"
  done 3<"$table"
  # A name the caller asked for that has no row for this arch is worth a line, not silence.
  local n
  for n in "$@"; do
    [[ "$seen" == *" $n "* ]] || blib_note_fail "$n: no pinned download for $arch in tool-assets.tsv"
  done
  blib_user_bindirs_on_path
  return 0
}

# ── make zsh the default login shell ──────────────────────────────────────────
# blib_set_login_shell — set zsh as the user's LOGIN shell (a fresh WSL/login session
# starts the login shell, not `exec zsh`). Idempotent: acts only if it isn't already
# zsh. Reads the current shell via getent when present, else straight from /etc/passwd
# (busybox/Alpine has no getent).
blib_set_login_shell() {
  blib_want zsh || return 0   # the default-login-shell switch belongs to the zsh group
  local zsh_path user current
  # command -v also resolves aliases/functions; require a real executable path
  # before we hand it to chsh/usermod (an alias body is not a valid login shell).
  # `|| true`: when zsh is ABSENT (e.g. a links-only run in a bare container with no
  # zsh installed), command -v exits non-zero — and under the caller's `set -e` that
  # failing substitution aborts bootstrap BEFORE the guard below can handle it. Swallow
  # the rc so the empty-path guard is what decides, not errexit.
  zsh_path="$(command -v zsh || true)"
  [[ -n "$zsh_path" && -x "$zsh_path" ]] || return 0
  user="$(id -un)"
  if command -v getent >/dev/null 2>&1; then
    current="$(getent passwd "$user" | cut -d: -f7)"
  else
    # awk with the user as data, not a grep regex — a username containing a regex
    # metacharacter (legal under some NSS setups) would otherwise mis-match.
    current="$(awk -F: -v u="$user" '$1 == u { print $7 }' /etc/passwd)"
  fi
  [[ "$current" == "$zsh_path" ]] && return 0

  if _blib_dry; then
    blib_say "would set login shell to $zsh_path"
    return 0
  fi
  blib_say "setting zsh as default login shell"
  # NEITHER of the next two steps may abort the bootstrap. This runs at the very END of
  # wire_links, after every symlink is already in place, so a box where /etc/shells is
  # read-only or chsh is restricted (a hardened host, an LDAP/SSSD account, a container
  # with a read-only /etc) would throw away a COMPLETE and correct wiring over the one
  # cosmetic step left — and under `set -e` the failure surfaced as a bare `tee:
  # Permission denied` with no explanation of what had or hadn't been done.
  if ! grep -qxF "$zsh_path" /etc/shells 2>/dev/null; then
    printf '%s\n' "$zsh_path" | _blib_priv tee -a /etc/shells >/dev/null 2>&1 ||
      blib_warn "could not add $zsh_path to /etc/shells — chsh may refuse it; add that line by hand"
  fi
  # FreeBSD has no usermod; pw is its one.
  local by_hand="usermod -s $zsh_path $user"
  command -v pw >/dev/null 2>&1 && by_hand="pw usermod $user -s $zsh_path"
  if command -v chsh >/dev/null 2>&1; then
    if _blib_priv chsh -s "$zsh_path" "$user"; then
      blib_ok "default shell -> zsh (applies to NEW logins)"
    else
      blib_warn "chsh failed — set it by hand: $by_hand"
    fi
  else
    # blib_warn, not blib_say: the login shell was NOT changed, which is the same outcome
    # as the chsh-failed branch above — it must read like one, on stderr.
    blib_warn "chsh not found (Linux: install the 'shadow' package) — set it manually with $by_hand"
  fi
}

# ── guard the vendored core/ tree ─────────────────────────────────────────────
# blib_install_core_guard <repo_root> — install a local pre-commit hook that refuses
# commits touching the vendored core/ tree. That tree is overwritten on the next
# `make sync`, so a hand-edit there is silent drift (exactly how the nvim lockfile
# diverged). The hook lives in .git/hooks (untracked, per-machine); sync-core.sh
# (re)installs it on every fan-out, and a bootstrap can call it on a fresh clone.
# Idempotent: it (re)writes OUR hook but never clobbers a pre-existing unrelated one.
# Legitimate sync writes are exempt via $DOTFILES_ALLOW_CORE_EDIT (set by
# sync-core.sh) or the standard `git commit --no-verify`.
blib_install_core_guard() {
  local root="${1:-.}" hooks hook hookspath marker='dotfiles-core-guard'
  # Ask git, not a literal `.git`-dir test: in worktrees and submodules `.git` is a
  # FILE, not a directory, so `[[ -d $root/.git ]]` would wrongly skip the install.
  git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
    blib_warn "core-guard: $root is not a git working tree — skipped"; return 0; }
  # A configured core.hooksPath makes git IGNORE the per-repo hooks dir, so writing
  # into .git/hooks would be a silent no-op (false protection). Warn and skip.
  hookspath="$(git -C "$root" config --get core.hooksPath 2>/dev/null || true)"
  if [[ -n "$hookspath" ]]; then
    blib_warn "core-guard: $root sets core.hooksPath ($hookspath) — skipped; install the guard there yourself"
    return 0
  fi
  # Resolve the real hooks dir (handles worktrees/submodules, where it lives in the
  # common git dir). --git-path returns a path relative to $root, so absolutize it.
  hooks="$(git -C "$root" rev-parse --git-path hooks 2>/dev/null)" || {
    blib_warn "core-guard: $root — could not resolve the git hooks dir — skipped"; return 1; }
  [[ "$hooks" = /* ]] || hooks="$root/$hooks"
  hook="$hooks/pre-commit"
  if [[ -e "$hook" ]] && ! grep -q "$marker" "$hook" 2>/dev/null; then
    blib_warn "core-guard: $root already has a custom pre-commit hook — left as-is"
    return 0
  fi
  # Already installed, byte for byte, and executable: nothing to do — and nothing to
  # WRITE. Rewriting an identical hook on every run is invisible on disk but not to an
  # idempotency witness that logs every mkdir/chmod (the scaffolded check-links.sh).
  if [[ -x "$hook" ]] && [[ "$(cat "$hook" 2>/dev/null)" == "$_blib_core_guard_hook" ]]; then
    return 0
  fi
  # Surface a failure to create the hooks dir instead of silently returning success
  # (a returned 0 would leave the guard uninstalled with no signal to the caller).
  [[ -d "$hooks" ]] || mkdir -p "$hooks" || { blib_warn "core-guard: $root — could not create $hooks — skipped"; return 1; }
  printf '%s\n' "$_blib_core_guard_hook" >"$hook"
  _blib_ensure_exec "$hook"
  blib_ok "core-guard: pre-commit installed in ${root##*/}"
}

# The hook's text, held once so blib_install_core_guard can compare before it writes;
# a heredoc into a variable rather than straight into the file, for that reason only.
_blib_core_guard_hook="$(cat <<'HOOK'
#!/usr/bin/env bash
# dotfiles-core-guard — installed by dotfiles-core; do not edit by hand.
# Refuses commits that modify the vendored core/ tree, which is OVERWRITTEN on the
# next `make sync` — so a hand-edit there is silent drift. Edit Core upstream in
# dotfiles-core instead. Legitimate sync writes set DOTFILES_ALLOW_CORE_EDIT=1; or
# bypass once with `git commit --no-verify`.
[ -n "${DOTFILES_ALLOW_CORE_EDIT:-}" ] && exit 0
# No --diff-filter: catch EVERY staged change under core/ — adds/mods/renames AND
# deletions (git rm core/…) and type changes, which drift from canonical Core too.
staged=$(git diff --cached --name-only -- core/ 2>/dev/null) || exit 0
[ -z "$staged" ] && exit 0
{
  printf 'dotfiles-core-guard: refusing to commit edits to the vendored core/ tree:\n'
  printf '%s\n' "$staged" | sed 's/^/    /'
  printf '%s\n' \
    '' \
    'core/ is a vendored copy of dotfiles-core, overwritten on the next `make sync`.' \
    'Fix it upstream in dotfiles-core (make audit), then `make sync` to fan it out.' \
    'Override for a real sync:  DOTFILES_ALLOW_CORE_EDIT=1 git commit …   (or: git commit --no-verify)'
} >&2
exit 1
HOOK
)"

# ── the driver ────────────────────────────────────────────────────────────────
# blib_main "$@" — run a whole OS/Role bootstrap: the shared skeleton every bootstrap.sh in
# the fleet had hand-rolled, with a small set of NAMED hooks for what is genuinely that
# repo's (docs/archive/V8-PROPOSAL.md §4.2(3), §4.4; dotgibson/dotfiles-core#976). The repo keeps its
# core/ presence guard inline (the chicken-and-egg at the top of this file), sources
# lib/ux.sh and this file, declares what it is, defines the hooks it needs, and ends with
# `blib_main "$@"`. Nothing new is linked onto a host and nothing a host reads changes
# meaning: the driver calls the same helpers, in the same order, that the repos already
# call by hand — which is why §4.4 chose a repo-internal hook over a declared overlay.
#
# DECLARED by the repo (variables, before the call):
#   BOOTSTRAP_NAME         "Fedora", "Defense" — the closing lines say it
#   BOOTSTRAP_OS           fedora|alpine|… — wires the os/ overlays via blib_link_os_layer
#   BOOTSTRAP_ROLE         defense|offensive — wires the band-85 role via blib_link_role_layer
#   BOOTSTRAP_SU_PREFER    doas — blib_resolve_su --prefer, for a box whose declared
#                          escalator is not sudo (os/alpine.capabilities)
#   BOOTSTRAP_SU           lazy — the driver resolves NO escalator and runs NO sudo
#                          keepalive; a hook that needs them calls blib_resolve_su and
#                          blib_sudo_keepalive_start/_stop itself at the point of need
#                          (Offense: only --install, and only its apt route, does).
#                          Default: resolved up front, --require on a provisioning run,
#                          the keepalive wrapped around bootstrap_provision.
#   BOOTSTRAP_LOGIN_SHELL  0 to NOT call blib_set_login_shell (a role repo that installs
#                          nothing and declines to sudo — Defense, Offense); pair it with
#                          blib_login_shell_hint in bootstrap_closing to still say so
#   BOOTSTRAP_STRICT_DEFAULT 1 to make a non-empty failure tally exit non-zero WITHOUT
#                          --strict (Arch's contract: a package that did not install is
#                          exit 1, always)
#   BOOTSTRAP_FAIL_EXIT    the exit code for that case (default 1; openSUSE documents 2)
#   DOTFILES, CONFIG       the repo root and $XDG_CONFIG_HOME, as every bootstrap sets them
#
# HOOKS (functions; each optional — the driver checks with `declare -F`):
#   bootstrap_usage        print the repo's banner and its OWN flags; the driver prints the
#                          shared flags after it
#   bootstrap_flag <arg> [<next>]
#                          return 0 having consumed a repo-specific flag (set your own var),
#                          2 having consumed it AND the argument after it (the driver
#                          shifts twice), 1 to say "not mine" — then the driver reports it
#                          as unknown. `--x=VALUE` needs no second return code.
#   bootstrap_guard        refuse to run on the wrong box (exit 1 yourself); runs first
#   bootstrap_check        a report-only host probe; runs unless --links-only
#   bootstrap_provision    install packages — runs only on a full run (not --links-only,
#                          not --dry-run: provisioning is never faked), under a resolved
#                          escalator and the sudo keepalive. Best-effort steps record with
#                          blib_note_fail. Absent hook: no escalator is demanded at all.
#   bootstrap_desktop      install the packages the Linux desktop needs (their names differ
#                          per distro). Declaring it is what adds the `--desktop` flag; it
#                          runs after bootstrap_provision, on the runs that hook runs on,
#                          then lib/desktop-lib.sh adds the bar's font, xrdp and the links.
#                          BOOTSTRAP_DESKTOP_SERVICES=0 leaves the services to someone else.
#   bootstrap_wire_pre_loader
#                          links only this repo owns that must exist BEFORE the managed
#                          ~/.zshrc is written — a capability re-link for a distro tier
#                          (Debian, openSUSE), a script into ~/.local/bin (Gentoo)
#   bootstrap_wire_post_loader
#                          links that must come AFTER it — Alpine's ~/.zshenv ZDOTDIR shim.
#                          Both through blib_link, so --dry-run and --only/--skip are
#                          honoured for free.
#   bootstrap_closing <degraded 0|1>
#                          say what only this repo knows at the end (a "run mkcase" hint, a
#                          login-shell nudge). Set BLIB_NEXT_HINT to change the closing
#                          line's tail; return non-zero to say you have ALREADY described
#                          the run's state and the driver should print no closing line.
#
# THE DRIVER'S OWN FLAGS (one definition, one --help): --links-only, --dry-run/-n,
# --strict, --only=G,G / --only G,G, --skip=…, --force-core, --home-only / --home-remove (an OS repo only;
# lib/home-lib.sh), -h/--help, and --desktop where
# the repo declares bootstrap_desktop. --dry-run previews the wiring,
# runs the probe (report-only), and skips provisioning. --strict turns a non-empty failure
# tally into exit BOOTSTRAP_FAIL_EXIT (1); misses are listed either way. Unknown flag: 2.
#
# THE RELINK STAMP (#1154): a run that wired everything ends by writing
# $XDG_STATE_HOME/dotfiles-core/bootstrap.lock (blib_write_relink_stamp) — which Core this
# host last relinked against. Not on --dry-run, not on --only/--skip, not on an abort.
#
# EXPORTED for the hooks, always as 0 or 1 so a bare `((BLIB_DRY))` is safe under `set -u`:
# BLIB_DRY (the lib's own switch), BLIB_LINKS_ONLY, BLIB_STRICT, BLIB_DESKTOP, BLIB_HOME_ONLY; and BLIB_SU when resolved.
# Exit: 0 clean, 1 a hook refused or --strict with misses, 2 usage.
#
# NOT here, deliberately: --json, --uninstall, --quiet — MacBook's own surface, and the
# reason MacBook is the one bootstrap this driver does not aim to absorb (its report is
# the template for what a hook must be ABLE to express, not a target to flatten).
# ── Core downgrade guard (#1211) ──────────────────────────────────────────────
# A box can carry TWO checkouts that each vendor Core: an OS repo (dotfiles-Debian) and a role
# repo stacked on it (dotfiles-Offense). Both end in blib_main, and blib_link_core links the
# whole Core surface from ITS OWN core/, so whichever bootstrap ran last decided which Core
# the shell loads — and running the OS repo's after the role repo's could quietly swap in an
# OLDER Core, which the doctor then read as `current`. The rule is now "newest Core wins,
# whatever the run order": when the Core linked right now comes from ANOTHER checkout and
# that checkout's core/core.version is NEWER than this one's, blib_main leaves every Core
# link alone, still wires this repo's own layers, says so, and leaves the relink stamp as it
# was (it truthfully names the checkout the links still point into). --force-core overrides.
#
# Can't tell → proceed, as before: no linked loader, a link that is not <checkout>/core/zsh/
# loader.zsh, the same checkout, or either core.version missing (a pre-core.version Core, a
# since-deleted checkout). Equal versions proceed too — a same-release relink is no downgrade.
#
# _blib_ver_gt A B — true when dotted version A is NEWER than B. Numeric per field, the first
# three fields, a leading `v` and any non-digit tail (`-rc1`) ignored. bash 3.2-safe: no
# `sort -V` (BSD sort on older macOS lacks it), no associative arrays.
_blib_ver_gt() {
  local x y i
  local -a av bv
  IFS=. read -r -a av <<<"${1#v}"
  IFS=. read -r -a bv <<<"${2#v}"
  for ((i = 0; i < 3; i++)); do
    x="${av[i]:-0}" y="${bv[i]:-0}"
    x="${x%%[!0-9]*}" y="${y%%[!0-9]*}"
    x=$((10#${x:-0})) y=$((10#${y:-0}))
    ((x > y)) && return 0
    ((x < y)) && return 1
  done
  return 1
}

# _blib_core_downgrade <dotfiles> <config> — true when relinking Core from <dotfiles> would
# replace a NEWER Core linked from another checkout. On true, sets _BLIB_DG_DIR (that
# checkout, physical), _BLIB_DG_HAVE (its version) and _BLIB_DG_OWN (this one's).
_blib_core_downgrade() {
  local dotfiles="$1" config="$2" cur cur_dir own_dir cur_v="" own_v=""
  _BLIB_DG_DIR="" _BLIB_DG_HAVE="" _BLIB_DG_OWN=""
  [[ -L "$config/zsh/loader.zsh" ]] || return 1
  cur="$(readlink "$config/zsh/loader.zsh")" || return 1
  [[ "$cur" == /*/core/zsh/loader.zsh ]] || return 1
  cur_dir="${cur%/core/zsh/loader.zsh}"
  [[ -r "$cur_dir/core/core.version" && -r "$dotfiles/core/core.version" ]] || return 1
  own_dir="$(cd "$dotfiles" 2>/dev/null && pwd -P)" || return 1
  cur_dir="$(cd "$cur_dir" 2>/dev/null && pwd -P)" || return 1
  [[ "$cur_dir" != "$own_dir" ]] || return 1
  IFS= read -r cur_v <"$cur_dir/core/core.version" || [[ -n "$cur_v" ]] || return 1
  IFS= read -r own_v <"$dotfiles/core/core.version" || [[ -n "$own_v" ]] || return 1
  _blib_ver_gt "$cur_v" "$own_v" || return 1
  _BLIB_DG_DIR="$cur_dir" _BLIB_DG_HAVE="$cur_v" _BLIB_DG_OWN="$own_v"
  return 0
}

_blib_main_usage() {
  if declare -F bootstrap_usage >/dev/null 2>&1; then
    bootstrap_usage
    printf '\n'
  else
    printf 'usage: bootstrap.sh [flags]\n\n'
  fi
  if declare -F bootstrap_desktop >/dev/null 2>&1; then
    cat <<'USAGE'
  --desktop           also install + link the desktop layer: i3, polybar, picom, Alacritty,
                      reachable over RDP (core/linux-desktop/README.md)
USAGE
  fi
  cat <<'USAGE'
Shared flags (core/lib/bootstrap-lib.sh :: blib_main):
  --links-only        (re)create the symlinks only — no provisioning, no host probe
  --dry-run, -n       print every planned change and change nothing; provisioning is
                      skipped rather than faked
  --strict            exit 1 if any best-effort step did not complete (misses are
                      listed either way)
  --only=G,G          wire ONLY these Core module groups   (zsh nvim tmux git prompt tools)
  --skip=G,G          wire everything EXCEPT these groups
  --home-only         install everything inside your home folder and never use admin rights:
                      for SteamOS, Bazzite and machines you do not administer. Remembered
                      for later runs
  --home-remove       undo a --home-only install and put back the files it moved aside
                      (add --dry-run to see the list first)
  --force-core        relink Core from this checkout even when another checkout on
                      this box has a NEWER Core linked (default: keep the newer one)
  -h, --help          this text
USAGE
}

# _blib_main_desktop — the --desktop half of provisioning, after the repo's own packages: its
# desktop packages, then the shared font and services. BOOTSTRAP_DESKTOP_SERVICES=0 stands
# the services down where another owner declares them (NixOS modules).
_blib_main_desktop() {
  bootstrap_desktop
  blib_install_nerd_font
  if [[ "${BOOTSTRAP_DESKTOP_SERVICES:-1}" != 0 ]]; then blib_desktop_services; fi
}

blib_main() {
  local _bm_a _bm_links=0 _bm_dry=0 _bm_only="" _bm_skip="" _bm_degraded=0 _bm_rc=0
  local _bm_force_core=0 _bm_core=1 _bm_desktop=0 _bm_home=0 _bm_tools=0 _bm_remove=0
  local _bm_strict="${BOOTSTRAP_STRICT_DEFAULT:-0}" _bm_name="${BOOTSTRAP_NAME:-dotfiles}"
  : "${DOTFILES:?blib_main: DOTFILES (the repo root) must be set before the call}"
  : "${CONFIG:=${XDG_CONFIG_HOME:-$HOME/.config}}"
  while (($#)); do
    _bm_a="$1"
    case "$_bm_a" in
    --links-only) _bm_links=1 ;;
    --dry-run | -n) _bm_dry=1 ;;
    --strict) _bm_strict=1 ;;
    --force-core) _bm_force_core=1 ;;
    --home-only)
      if [[ -z "${BOOTSTRAP_OS:-}" ]]; then
        blib_warn "--home-only belongs to an OS repo's bootstrap; run this one after it, with no extra flag"
        return 2
      fi
      if [[ "$(uname -s)" != Linux ]]; then
        blib_warn "--home-only installs Linux builds, and this is $(uname -s): run it without that flag"
        return 2
      fi
      _bm_home=1
      ;;
    --home-remove) _bm_remove=1 ;;
    --only=*) _bm_only="${_bm_a#*=}" ;;
    --skip=*) _bm_skip="${_bm_a#*=}" ;;
    --only | --skip)
      # A value is required, and it must not itself look like a flag: `--only --strict`
      # would otherwise silently select a group named "--strict" (blib_select rejects it,
      # but with a message about groups rather than about the missing value).
      if [[ $# -lt 2 || "${2-}" == -* ]]; then
        blib_warn "$_bm_a requires module names, e.g. $_bm_a zsh,nvim"
        return 2
      fi
      if [[ "$_bm_a" == --only ]]; then _bm_only="$2"; else _bm_skip="$2"; fi
      shift
      ;;
    -h | --help)
      _blib_main_usage
      return 0
      ;;
    *)
      # --desktop is the driver's only where the repo declares bootstrap_desktop. Without the
      # hook it falls through, so a repo with its own --desktop keeps it and any other repo
      # rejects the flag instead of linking a desktop nothing installed.
      if [[ "$_bm_a" == --desktop ]] && declare -F bootstrap_desktop >/dev/null 2>&1; then
        _bm_desktop=1
        shift
        continue
      fi
      _bm_rc=1
      if declare -F bootstrap_flag >/dev/null 2>&1; then
        bootstrap_flag "$_bm_a" "${2-}" && _bm_rc=0 || _bm_rc=$?
      fi
      case "$_bm_rc" in
      0) ;;
      2) shift ;; # the hook consumed the value after the flag too
      *)
        printf 'unknown flag: %s\n' "$_bm_a" >&2
        _blib_main_usage >&2
        return 2
        ;;
      esac
      _bm_rc=0
      ;;
    esac
    shift
  done
  # Re-read after the parse: a bootstrap_flag may have declared the policy (a
  # `--tolerate-failures` that flips it off, say), and the declaration wins over the default.
  ((_bm_strict)) || _bm_strict="${BOOTSTRAP_STRICT_DEFAULT:-0}"
  # ── the home-folder install (--home-only, lib/home-lib.sh) ────────────────────
  # --home-remove undoes it, before any hook runs: nothing the repo does belongs in an undo.
  if ((_bm_remove)); then
    if ((_bm_home || _bm_links || _bm_desktop)) || [[ -n "$_bm_only$_bm_skip" ]]; then
      blib_warn "--home-remove goes with --dry-run and nothing else"
      return 2
    fi
    if [[ -z "${BOOTSTRAP_OS:-}" || ! -e "$_BLIB_HOME_MARKER" ]]; then
      blib_warn "--home-remove undoes a --home-only install, and there is none here ($_BLIB_HOME_MARKER)"
      return 2
    fi
    ((_bm_dry)) && BLIB_DRY=1
    # shellcheck source=lib/home-lib.sh
    source "${BASH_SOURCE[0]%/*}/home-lib.sh"
    blib_home_remove
    return
  fi
  # Remembered in a marker file, so the daily update's `--links-only` relink, or a plain
  # re-run months later, does not turn into an install that asks for root. To every hook it
  # IS a links-only run: the one state each repo already keeps free of package work.
  export BLIB_HOME_ONLY=0
  if [[ -n "${BOOTSTRAP_OS:-}" ]] && { ((_bm_home)) || [[ -e "$_BLIB_HOME_MARKER" ]]; }; then
    ((_bm_home)) || blib_say "this is a home-folder install ($_BLIB_HOME_MARKER) — no admin rights will be used"
    ((_bm_links)) || _bm_tools=1
    if ((_bm_desktop)); then
      blib_warn "--desktop needs admin rights — not available on a home-folder install"
      return 2
    fi
    _bm_home=1 _bm_links=1 BLIB_HOME_ONLY=1
    # shellcheck source=lib/home-lib.sh
    source "${BASH_SOURCE[0]%/*}/home-lib.sh"
  fi
  # Always exported as 0 or 1, never left unset: a hook written `((BLIB_DRY)) || return 0`
  # is valid bash and passes every linter, and under `set -u` it dies on the first REAL
  # run — the exact leg (a stubbed full provision in CI) the dry-run test cannot cover.
  # Found on dotgibson/dotfiles-Debian#78's first CI run; the driver now makes the knob
  # safe to read bare, and BLIB_LINKS_ONLY / BLIB_STRICT are 0/1 for the same reason.
  ((_bm_dry)) && BLIB_DRY=1
  export BLIB_DRY="${BLIB_DRY:-0}" BLIB_LINKS_ONLY="$_bm_links" BLIB_STRICT="$_bm_strict"
  # blib_select aborts the run itself on a malformed selector — called directly, never in
  # a subshell, so that exit is the bootstrap's.
  [[ -n "$_bm_only" ]] && blib_select --only "$_bm_only"
  [[ -n "$_bm_skip" ]] && blib_select --skip "$_bm_skip"

  if ((_bm_desktop)) && blib_is_wsl; then
    blib_warn "--desktop under WSL: the Windows host is the desktop here — skipping it"
    _bm_desktop=0
  fi
  if ((_bm_desktop)); then
    # shellcheck source=lib/desktop-lib.sh
    source "${BASH_SOURCE[0]%/*}/desktop-lib.sh"
  fi
  export BLIB_DESKTOP="$_bm_desktop" # 0/1, for a hook that needs to know

  if declare -F bootstrap_guard >/dev/null 2>&1; then bootstrap_guard; fi
  # The PATH prelude: user-local bindirs first, so presence guards in the hooks tell the
  # truth about what an earlier run installed (#748).
  blib_user_bindirs_on_path

  # ── escalator: demanded only when packages will actually be installed ──────────
  # And resolved at all only when something privileged CAN happen — a provisioning hook, or
  # the login-shell change (chsh + /etc/shells). A report-only role repo with neither must
  # not be told "no privilege escalator found" on a box that has none; it needs none.
  if ((_bm_home)); then
    : # never: home-lib.sh turns every privileged helper into a refusal
  elif [[ "${BOOTSTRAP_SU:-}" == lazy ]]; then
    : # a hook resolves it at the point of need (Offense: inside --install)
  elif declare -F bootstrap_provision >/dev/null 2>&1 && ((_bm_links == 0 && _bm_dry == 0)); then
    blib_resolve_su ${BOOTSTRAP_SU_PREFER:+--prefer "$BOOTSTRAP_SU_PREFER"} --require || return 1
  elif declare -F bootstrap_provision >/dev/null 2>&1 || [[ "${BOOTSTRAP_LOGIN_SHELL:-1}" != 0 ]]; then
    blib_resolve_su ${BOOTSTRAP_SU_PREFER:+--prefer "$BOOTSTRAP_SU_PREFER"} || true
  fi

  # ── probe, then provision ────────────────────────────────────────────────────
  if declare -F bootstrap_check >/dev/null 2>&1 && ((_bm_links == 0)); then bootstrap_check; fi
  if ((_bm_desktop && _bm_dry && _bm_links == 0)); then
    blib_say "(dry run) would install the desktop packages and the bar's font, and enable xrdp"
  fi
  if declare -F bootstrap_provision >/dev/null 2>&1 && ((_bm_links == 0 && _bm_dry == 0)); then
    if [[ "${BOOTSTRAP_SU:-}" == lazy ]]; then
      # The hook owns escalation end to end: priming sudo here would prompt for a
      # privilege the run may never use (Offense without --install, or on its pipx/go
      # route), and on a box whose escalator is not sudo it would fail outright.
      bootstrap_provision
      if ((_bm_desktop)); then _blib_main_desktop; fi
    else
      trap 'blib_sudo_keepalive_stop' EXIT
      blib_sudo_keepalive_start || {
        blib_warn "sudo authentication failed — cannot provision packages"
        return 1
      }
      bootstrap_provision
      if ((_bm_desktop)); then _blib_main_desktop; fi
      blib_sudo_keepalive_stop
    fi
  fi

  if ((_bm_home)); then blib_home_remember; fi
  if ((_bm_tools)); then blib_install_home_tools; fi
  if ((_bm_home)); then blib_home_zsh_terminfo; fi

  # ── wire ────────────────────────────────────────────────────────────────────
  # Newest Core wins on a box carrying two checkouts (#1211; the guard's header above).
  # Under --dry-run these read as a plan ("would …"), as blib_link's and the summary's do, so a
  # preview never sounds like something was already skipped or relinked.
  if _blib_core_downgrade "$DOTFILES" "$CONFIG"; then
    local _bm_pre="" _bm_relink="relinking" _bm_leave="leaving" _bm_wired="are still wired"
    _blib_dry && _bm_pre="(dry run) " _bm_relink="would relink" _bm_leave="would leave" _bm_wired="would still be wired"
    if ((_bm_force_core)); then
      blib_warn "${_bm_pre}--force-core: ${_bm_relink} Core ${_BLIB_DG_OWN} from this checkout over ${_BLIB_DG_HAVE} from ${_BLIB_DG_DIR}"
    else
      _bm_core=0
      blib_warn "${_bm_pre}Core ${_BLIB_DG_HAVE} is linked from ${_BLIB_DG_DIR}, newer than this checkout's ${_BLIB_DG_OWN} — ${_bm_leave} every Core link as it is"
      blib_say "${_bm_pre}this repo's own layers ${_bm_wired}; pull this checkout to catch up, or pass --force-core to relink Core from it anyway"
    fi
  fi
  ((_bm_core)) && blib_link_core "$DOTFILES" "$CONFIG"
  if [[ -n "${BOOTSTRAP_OS:-}" ]]; then blib_link_os_layer "$DOTFILES" "$CONFIG" "$BOOTSTRAP_OS"; fi
  if [[ -n "${BOOTSTRAP_ROLE:-}" ]]; then blib_link_role_layer "$DOTFILES" "$CONFIG" "$BOOTSTRAP_ROLE"; fi
  if ((_bm_desktop && _bm_core)); then blib_link_desktop "$CONFIG"; fi
  if declare -F bootstrap_wire_pre_loader >/dev/null 2>&1; then bootstrap_wire_pre_loader; fi
  blib_write_zshrc_loader
  if declare -F bootstrap_wire_post_loader >/dev/null 2>&1; then bootstrap_wire_post_loader; fi
  if ((_bm_home)); then
    blib_home_start_zsh
  elif [[ "${BOOTSTRAP_LOGIN_SHELL:-1}" != 0 ]]; then
    blib_set_login_shell
  fi
  # The local core/ guard writes .git/hooks unconditionally, so it is the one helper the
  # driver gates on dry-run by hand.
  if _blib_dry; then
    blib_say "(dry run) would install the core/ pre-commit guard"
  else
    blib_install_core_guard "$DOTFILES" || true
  fi
  blib_wire_summary
  # The host's relink stamp (#1154) — reached only by a run that wired everything: an abort
  # above never gets here, a dry run changed nothing, and a --only/--skip run relinked a
  # subset, which must not read as the box having caught up.
  if ((_bm_dry == 0)); then
    if ((_bm_core == 0)); then
      blib_say "Core stayed linked from ${_BLIB_DG_DIR} — this host's relink stamp is left as it was"
    elif [[ -n "$_bm_only$_bm_skip" ]]; then
      blib_say "partial wiring (--only/--skip) — this host's relink stamp is left as it was"
    elif ((_bm_links && _bm_tools == 0)); then
      blib_write_relink_stamp "$DOTFILES" links-only
    else
      blib_write_relink_stamp "$DOTFILES" full
    fi
  fi

  # ── close ───────────────────────────────────────────────────────────────────
  blib_failures_report || _bm_degraded=1
  if declare -F bootstrap_closing >/dev/null 2>&1; then
    bootstrap_closing "$_bm_degraded" || _bm_rc=1
  fi
  if ((_bm_rc == 0)); then
    if ((_bm_degraded)); then
      blib_warn "$_bm_name bootstrap finished WITH the misses above — ${BLIB_NEXT_HINT:-open a new shell, or: exec zsh}"
    elif _blib_dry; then
      blib_ok "$_bm_name dry run complete — nothing was changed; re-run without --dry-run to apply"
    else
      blib_ok "$_bm_name bootstrap complete — ${BLIB_NEXT_HINT:-open a new shell, or: exec zsh}"
    fi
  fi
  if ((_bm_degraded && _bm_strict)); then
    blib_warn "exiting non-zero (${BLIB_STRICT_WHY:---strict})"
    return "${BOOTSTRAP_FAIL_EXIT:-1}"
  fi
  return 0
}

# blib_login_shell_hint — the REPORT-ONLY counterpart to blib_set_login_shell, for a
# bootstrap whose contract is "installs nothing" (BOOTSTRAP_LOGIN_SHELL=0): say whether the
# config just wired will ever load. Everything above wires a zsh config; on a box with no
# zsh, or with zsh installed but not the login shell, every step still "succeeds" and
# nothing ever reads ~/.zshrc. Defense and Offense each carried this guard, near-identically
# (#976 folded them). Returns 1 when zsh is ABSENT — the wiring is inert and a closing hook
# should not let the driver say "complete" — and 0 otherwise, with a chsh nudge when zsh is
# present but not the login shell. Best-effort lookups, in descending order of trust
# (getent, /etc/passwd, $SHELL), each guarded: under `pipefail` a getent that exits 2 for a
# user outside the passwd DB would otherwise take the bootstrap down on its last line.
blib_login_shell_hint() {
  local user shell_field="" login_shell
  user="$(id -un 2>/dev/null || true)"
  if [[ -n "$user" ]]; then
    if command -v getent >/dev/null 2>&1; then
      shell_field="$(getent passwd "$user" 2>/dev/null | cut -d: -f7 || true)"
    fi
    if [[ -z "$shell_field" && -r /etc/passwd ]]; then
      shell_field="$(awk -F: -v u="$user" '$1 == u { print $7; exit }' /etc/passwd 2>/dev/null || true)"
    fi
  fi
  login_shell="${shell_field:-${SHELL:-}}"
  if ! command -v zsh >/dev/null 2>&1; then
    blib_warn "zsh is NOT installed — the config above is wired but inert; nothing reads ~/.zshrc"
    blib_warn "  your OS-native layer owns package installation"
    return 1
  fi
  if [[ "$login_shell" != *zsh ]]; then
    blib_warn "zsh is installed, but your login shell is ${login_shell:-unknown}"
    blib_warn "  fix: chsh -s $(command -v zsh)  — takes effect at next login"
    BLIB_NEXT_HINT="for this session: exec zsh"
  fi
  return 0
}
