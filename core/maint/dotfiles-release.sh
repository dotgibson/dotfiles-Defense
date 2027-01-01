#!/usr/bin/env bash
# core/maint/dotfiles-release.sh — move this box's dotfiles to their newest release, or back.
# ──────────────────────────────────────────────────────────────────────────────
#   dotfiles-release.sh update   install a newer release, if there is one
#   dotfiles-release.sh undo     put back what the last update replaced
#
# The daily runner calls `update` first when automatic updates are on (`maint-install --auto`);
# `maint-run --undo` calls `undo`. Nothing else runs this.
#
# WHAT IT UPDATES: every checkout the live zsh links point into, so a box with an OS repo and
# a role repo (Debian + Offense) moves both. The checkout that owns the Core links goes last,
# which leaves Core linked from where it was.
#
# WHAT COUNTS AS A RELEASE: the newest vX.Y.Z tag, and only if it is on origin's main. Work
# merged but not yet tagged is never installed.
#
# WHEN IT REFUSES, and says so: a checkout off main, with edited files, or with commits of its
# own. This only ever fast-forwards, so it cannot lose work.
#
# IT UNDOES ITSELF. After the move it relinks and starts a real interactive zsh. If either
# fails, the old release goes back and that tag is not tried again; the next one is.
#
# WHAT IT DOES NOT DO: install packages. That is the full ./bootstrap.sh, which needs root for
# far more than a scheduled job should hold. A release that changes the package lists leaves a
# note for the shell to show instead ($PENDING below).
#
# Exit: 0 fine (updated, or nothing to do) · 1 something was refused or put back.
# ──────────────────────────────────────────────────────────────────────────────
set -uo pipefail

: "${XDG_CONFIG_HOME:=$HOME/.config}"
: "${XDG_STATE_HOME:=$HOME/.local/state}"
: "${MAINT_GIT_TIMEOUT:=300}"   # seconds EACH fetch may block
: "${MAINT_LINK_TIMEOUT:=300}"  # seconds the relink may block
: "${MAINT_SHELL_TIMEOUT:=120}" # seconds the test shell may take
STATE="$XDG_STATE_HOME/dotfiles-maint"
CHANGED="$STATE/release-changed" # tells the runner to restart as its new self
PENDING="$STATE/bootstrap-pending" # one command per line; zsh/60-update.zsh shows it, and
# a full bootstrap drops its own line (lib/bootstrap-lib.sh, blib_write_relink_stamp)
PREV=refs/dotfiles/before-update # the commit an update replaced
NEXT=refs/dotfiles/after-update  # the commit it installed

# Neither git nor ssh may stop to ask a question nobody will see.
export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes}"

say() { printf '%s\n' "$*"; }
_to() {
  local secs="$1"
  shift
  if [[ "$OSTYPE" == freebsd* ]] && command -v timeout >/dev/null 2>&1; then
    timeout --foreground "$secs" "$@" # why: _to in dotfiles-maint.sh
  elif command -v timeout >/dev/null 2>&1; then
    timeout "$secs" "$@"
  elif command -v gtimeout >/dev/null 2>&1; then
    gtimeout "$secs" "$@"
  else "$@"; fi
}

# repos — the checkouts behind the live links, one per line, the Core owner last.
repos() {
  local l t top owner="" seen=" "
  for l in "$XDG_CONFIG_HOME"/zsh/loader.zsh "$XDG_CONFIG_HOME"/zsh/[78][0-9]-*.zsh "$XDG_CONFIG_HOME"/zsh/9[0-4]-*.zsh; do
    [[ -L "$l" ]] || continue
    t="$(readlink "$l")"
    top="$(git -C "$(dirname "$t")" rev-parse --show-toplevel 2>/dev/null)" || continue
    [[ -f "$top/bootstrap.sh" ]] || continue
    if [[ "$l" == */loader.zsh ]]; then
      owner="$top"
      continue
    fi
    case "$seen" in *" $top "*) continue ;; esac
    seen="$seen$top "
    [[ "$top" == "$owner" ]] || printf '%s\n' "$top"
  done
  [[ -z "$owner" ]] || printf '%s\n' "$owner"
}

# detached <seconds> <cmd...> — bounded, and with no terminal at all where setsid exists.
# From `maint-run` there is one, and both callers would use it: sudo would ask there for a
# password, and an interactive zsh would try to take it over and be stopped by job control.
detached() {
  local secs="$1" own=()
  shift
  command -v setsid >/dev/null 2>&1 && own=(setsid)
  _to "$secs" ${own[@]+"${own[@]}"} "$@" </dev/null
}

# relink <repo> — the same command an operator would type, desktop included where it is in use.
relink() {
  local args=(--links-only)
  case "$(readlink "$HOME/.xsession" 2>/dev/null)" in
  */core/linux-desktop/*) grep -q '^bootstrap_desktop()' "$1/bootstrap.sh" && args+=(--desktop) ;;
  esac
  BOOTSTRAP_LOGIN_SHELL=0 detached "$MAINT_LINK_TIMEOUT" "$1/bootstrap.sh" "${args[@]}"
}

# shell_ok — does a real interactive zsh still load, all the way to the last Core fragment?
shell_ok() {
  local f
  command -v zsh >/dev/null 2>&1 || return 0
  # A syntax error in one fragment leaves the others loading, so the shell below would pass.
  for f in "$XDG_CONFIG_HOME"/zsh/[0-9][0-9]-*.zsh; do
    [[ ! -L "$f" ]] || zsh -n "$f" || return 1
  done
  DOTFILES_NO_AUTOTMUX=1 detached "$MAINT_SHELL_TIMEOUT" \
    zsh -i -c 'whence -w maint-run up core >/dev/null' >/dev/null 2>&1
}

# on_clean_main <repo> <name> — nothing here may be sitting on someone's work.
on_clean_main() {
  if [[ "$(git -C "$1" symbolic-ref -q --short HEAD)" != main ]]; then
    say "$2: NOT updated: the checkout is not on main"
    return 1
  fi
  if [[ -n "$(git -C "$1" status --porcelain --untracked-files=no 2>/dev/null)" ]]; then
    say "$2: NOT updated: the checkout has edited files (see: git -C $1 status)"
    return 1
  fi
}

# note_pending <repo> <old> <new> — remember that a release changed what a full run installs.
note_pending() {
  local cmd
  [[ -n "$(git -C "$1" diff --name-only "$2" "$3" -- install nix core/lib/tool-assets.tsv core/lib/home-tools.tsv 2>/dev/null)" ]] || return 0
  cmd="$1/bootstrap.sh"
  grep -qxF "$cmd" "$PENDING" 2>/dev/null || printf '%s\n' "$cmd" >>"$PENDING"
  say "${1##*/}: this release also changes the package list. When you have a minute, run: $cmd"
}

update_one() {
  local repo="$1" name="${1##*/}" tag old new held
  on_clean_main "$repo" "$name" || return 1
  tag="$(_to "$MAINT_GIT_TIMEOUT" git -C "$repo" ls-remote --tags --refs --sort=-v:refname origin 'v*' 2>/dev/null |
    sed -nE 's#^.*refs/tags/(v[0-9]+\.[0-9]+\.[0-9]+)$#\1#p' | awk 'NR == 1')"
  if [[ -z "$tag" ]]; then
    say "$name: could not read the list of releases (offline?)"
    return 1
  fi
  if ! _to "$MAINT_GIT_TIMEOUT" git -C "$repo" fetch -q --no-tags origin \
    '+refs/heads/main:refs/remotes/origin/main' "+refs/tags/$tag:refs/tags/$tag"; then
    say "$name: could not download $tag"
    return 1
  fi
  old="$(git -C "$repo" rev-parse HEAD)"
  new="$(git -C "$repo" rev-parse "$tag^{commit}")" || return 1
  if git -C "$repo" merge-base --is-ancestor "$new" "$old"; then
    say "$name: already on the newest release ($tag)"
    return 0
  fi
  held="$(git -C "$repo" config --local --get dotfiles.heldRelease 2>/dev/null)"
  if [[ "$held" == "$tag" ]]; then
    say "$name: $tag was put back before, so it is skipped. The next release will be tried."
    return 0
  fi
  if ! git -C "$repo" merge-base --is-ancestor "$new" refs/remotes/origin/main; then
    say "$name: NOT updated: $tag is not on origin's main"
    return 1
  fi
  if ! git -C "$repo" merge-base --is-ancestor "$old" "$new"; then
    say "$name: NOT updated: the checkout has commits that $tag does not"
    return 1
  fi

  git -C "$repo" update-ref "$PREV" "$old" || return 1
  if ! git -C "$repo" merge -q --ff-only "$new"; then
    git -C "$repo" update-ref -d "$PREV"
    say "$name: NOT updated: git could not move to $tag"
    return 1
  fi
  git -C "$repo" update-ref "$NEXT" "$new"
  if relink "$repo" && shell_ok; then
    say "$name: updated to $tag (undo with: maint-run --undo)"
    : >"$CHANGED"
    moved="$moved$repo"$'\n'
    note_pending "$repo" "$old" "$new"
    return 0
  fi
  say "$name: $tag did not start cleanly, putting the previous release back"
  put_back "$repo" "$tag"
  return 1
}

# put_back <repo> <tag> — the previous commit, its links, and a note not to try <tag> again.
# --keep, never --hard: it refuses rather than discard an edit made since the check above.
put_back() {
  local repo="$1" name="${1##*/}"
  if ! git -C "$repo" reset -q --keep "$PREV"; then
    say "$name: could NOT go back, because files changed meanwhile. By hand: git -C $repo reset --keep $PREV"
    # That command needs the ref, so the cleanup at the end leaves this checkout's alone.
    git -C "$repo" config --local dotfiles.stuckAt "$(git -C "$repo" rev-parse HEAD)"
    return 1
  fi
  git -C "$repo" config --local dotfiles.heldRelease "$2"
  git -C "$repo" config --local --unset dotfiles.stuckAt
  git -C "$repo" update-ref -d "$PREV"
  git -C "$repo" update-ref -d "$NEXT" 2>/dev/null
  relink "$repo" || say "$name: relinking reported a problem (above)"
  say "$name: back on $(git -C "$repo" describe --tags --always 2>/dev/null)"
}

undo_one() {
  local repo="$1" name="${1##*/}" next tag
  if ! git -C "$repo" rev-parse -q --verify "$PREV" >/dev/null; then
    say "$name: no automatic update to undo"
    return 0
  fi
  on_clean_main "$repo" "$name" || return 1
  next="$(git -C "$repo" rev-parse -q --verify "$NEXT")"
  if [[ "$(git -C "$repo" rev-parse HEAD)" != "$next" ]]; then
    say "$name: NOT undone: the checkout has moved since the automatic update"
    return 1
  fi
  tag="$(git -C "$repo" tag --points-at "$next" --sort=-v:refname 'v*' | awk 'NR == 1')"
  put_back "$repo" "$tag"
}

command -v git >/dev/null 2>&1 || {
  say "git is not installed"
  exit 1
}
mkdir -p "$STATE"
rm -f "$CHANGED"

case "${1:-}" in
update) ;;
undo)
  # `update` runs inside the daily run, which holds this. An undo under one would pull the
  # files out from beneath it.
  if [[ -d "${XDG_RUNTIME_DIR:-/tmp}/dotfiles-maint.lock" ]]; then
    say "the daily run is going right now; try again when it is done (maint-log -f)"
    exit 1
  fi
  ;;
*)
  say "usage: ${0##*/} update|undo" >&2
  exit 2
  ;;
esac

list="$(repos)"
if [[ -z "$list" ]]; then
  say "no dotfiles checkout found behind the links in $XDG_CONFIG_HOME/zsh"
  exit 1
fi
rc=0
moved="" # the checkouts this run updated, one per line
while IFS= read -r r; do
  if [[ "$1" == undo ]]; then undo_one "$r" || rc=1; else update_one "$r" || rc=1; fi
done <<<"$list"
# Undo means the LAST update. Where this run moved one checkout and not another, the other's
# refs are from an older run, and keeping them would let one undo take back both. The exception
# is a checkout still on a release that could not be put back: its refs are the way out.
if [[ -n "$moved" ]]; then
  while IFS= read -r r; do
    case $'\n'"$moved" in *$'\n'"$r"$'\n'*) continue ;; esac
    [[ "$(git -C "$r" config --local --get dotfiles.stuckAt)" != "$(git -C "$r" rev-parse HEAD)" ]] || continue
    git -C "$r" update-ref -d "$PREV"
    git -C "$r" update-ref -d "$NEXT"
  done <<<"$list"
fi
exit "$rc"
