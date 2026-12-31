# shellcheck shell=bash
# core/lib/home-lib.sh — the home-folder install: `./bootstrap.sh --home-only`
# ──────────────────────────────────────────────────────────────────────────────
# For a box whose system is not yours to change: SteamOS and Bazzite, where the system is a
# read-only image, and a work or school machine where you have no admin rights. Everything
# lands under $HOME and nothing here can ask for a password:
#
#   ~/.local/bin                    the tools
#   ~/.local/opt/<name>-<version>   Neovim and zsh, which need files beside the binary
#   ~/.local/state/dotfiles-core/   home-only (the marker) and home-tools/ (what we installed)
#   ~/.bashrc                       one marked block that starts zsh
#
# `./bootstrap.sh --home-remove` undoes it (blib_home_remove, below).
#
# SOURCED by blib_main (lib/bootstrap-lib.sh) on that flag, or on the marker a run with it
# left behind. Never executed.

_BLIB_HOME_TOOLS_DEFAULT="${_BLIB_TOOL_ASSETS_DEFAULT%/*}/home-tools.tsv"
_BLIB_HOME_RECORDS="${_BLIB_HOME_MARKER%/*}/home-tools"

# Every privileged helper in bootstrap-lib.sh goes through this one function, so replacing it
# is the guarantee: a step that wants root is refused out loud, never prompted for.
_blib_priv() {
  blib_warn "skipped, it needs admin rights: $*"
  return 1
}

# _blib_home_version <binary> — the first dotted number its --version prints, or nothing.
_blib_home_version() {
  "$1" --version 2>/dev/null </dev/null | grep -oE '[0-9]+(\.[0-9]+)+' | head -n 1
}

# _blib_home_wanted <name> <version> <binary> <min> — does this tool still need installing?
# A copy WE installed (it has a record) follows the pin, so a re-run upgrades it. Any other
# copy belongs to the system or to you and is left alone, unless it is older than <min>.
_blib_home_wanted() {
  local name="$1" ver="$2" bin="$3" min="$4" rec="" have path
  if [[ -r "$_BLIB_HOME_RECORDS/$name" && -x "$HOME/.local/bin/$bin" ]]; then
    IFS= read -r rec <"$_BLIB_HOME_RECORDS/$name" || true
    [[ "$rec" != "$ver" ]] || return 1
    return 0
  fi
  path="$(command -v "$bin" 2>/dev/null)" || return 0
  [[ -n "$min" ]] || return 1
  have="$(_blib_home_version "$path" || true)"
  if [[ -n "$have" ]] && ! _blib_ver_gt "$min" "$have"; then return 1; fi
  if [[ "$path" == "$HOME/.local/bin/$bin" ]]; then
    blib_note_fail "$name: your own ~/.local/bin/$bin is older than $min — move it away and re-run"
    return 1
  fi
  blib_say "$name: the system's ${have:-copy} is older than $min — installing $ver beside it"
  return 0
}

# _blib_home_install <name> <version> <bins> <sha256> <url> — fetch, verify, prove it starts
# on this box, and only then put it in place and record it.
_blib_home_install() {
  local name="$1" ver="$2" bins="$3" sha="$4" url="$5" tmp first tree="" root b found opt old=""
  url="${url//\{V\}/$ver}"
  if [[ "$bins" == @* ]]; then tree=1 bins="${bins#@}"; fi
  first="${bins%%,*}"
  if _blib_dry; then
    blib_say "(dry run) would install $name $ver from $url"
    return 0
  fi
  tmp="$(mktemp -d)" || return 0
  if ! _blib_tool_asset_fetch "$name" "$ver" "$sha" "$url" "$tmp" "$first"; then
    rm -rf "$tmp"
    return 0
  fi
  if [[ -n "$tree" ]]; then
    found="$(find "$tmp/x" -type f -path "*/$first" -print 2>/dev/null | head -n 1)"
  else
    found="$(find "$tmp/x" -type f -name "$first" -print 2>/dev/null | head -n 1)"
  fi
  if [[ -z "$found" ]]; then
    blib_note_fail "$name: no '$first' inside the asset — skipped"
    rm -rf "$tmp"
    return 0
  fi
  chmod +x "$found"
  # A prebuilt binary can need a newer libc than an old system has. 126/127 is "could not
  # start"; a tool that merely dislikes the flag has started, which is all this asks. The
  # loader's own failure is exit 1, so its message is what tells that one apart.
  local out rc=0
  out="$("$found" --version 2>&1 </dev/null)" || rc=$?
  if ((rc == 126 || rc == 127)) || [[ $rc -ne 0 && "$out" == *GLIBC_* ]]; then
    blib_note_fail "$name $ver does not start on this system (it is too old for this build) — skipped"
    rm -rf "$tmp"
    return 0
  fi
  mkdir -p "$HOME/.local/bin" "$_BLIB_HOME_RECORDS"
  if [[ -n "$tree" ]]; then
    root="${found%/"$first"}"
    opt="$HOME/.local/opt/$name-$ver"
    mkdir -p "${opt%/*}"
    # zsh-bin has its folder paths compiled in, and ships the script that rewrites them.
    for b in "$root"/share/zsh/*/scripts/relocate; do
      [[ -e "$b" ]] || continue
      if ! sh "$b" -s "$root" -d "$opt" >/dev/null 2>&1; then
        blib_note_fail "$name: could not set its folder to $opt — skipped"
        rm -rf "$tmp"
        return 0
      fi
    done
    rm -rf "$opt"
    mv "$root" "$opt"
    ln -sfn "$opt/$first" "$HOME/.local/bin/${first##*/}"
    # The version it replaces, by our own record. A folder you put there yourself stays.
    if [[ -r "$_BLIB_HOME_RECORDS/$name" ]]; then
      IFS= read -r old <"$_BLIB_HOME_RECORDS/$name" || true
      [[ ! "$old" =~ ^[0-9][0-9A-Za-z.]*$ || "$old" == "$ver" ]] || rm -rf "$HOME/.local/opt/$name-$old"
    fi
  else
    local IFS=,
    for b in $bins; do
      found="$(find "$tmp/x" -type f -name "$b" -print 2>/dev/null | head -n 1)"
      [[ -n "$found" ]] || continue
      # Beside, then renamed over: the old copy may be running (tmux, the shell itself).
      install -m 0755 "$found" "$HOME/.local/bin/.$b.new" &&
        mv -f "$HOME/.local/bin/.$b.new" "$HOME/.local/bin/$b"
    done
  fi
  printf '%s\n' "$ver" >"$_BLIB_HOME_RECORDS/$name"
  blib_ok "$name $ver"
  rm -rf "$tmp"
  return 0
}

# blib_home_zsh_terminfo — put zsh's terminal descriptions where it looks for them. zsh-bin ships
# each folder as `74.zsh-bin` and leaves the rename to its own installer, which we do not run.
# Without it zsh knows no terminal at all, cannot move the cursor, and what you type comes out
# garbled. Runs on every home-only run, so an install made before this is repaired by the daily
# update. Only our own copy, by its record.
blib_home_zsh_terminfo() {
  local ver="" d
  [[ -r "$_BLIB_HOME_RECORDS/zsh" ]] || return 0
  IFS= read -r ver <"$_BLIB_HOME_RECORDS/zsh" || true
  for d in "$HOME/.local/opt/zsh-$ver/share/terminfo"/*.zsh-bin; do
    [[ -d "$d" && ! -e "${d%.zsh-bin}" ]] || continue
    if _blib_dry; then
      blib_say "(dry run) would repair zsh's terminal descriptions"
      return 0
    fi
    mv -- "$d" "${d%.zsh-bin}" || {
      blib_note_fail "zsh: could not rename $d, so typing may look garbled"
      return 0
    }
  done
}

# blib_home_remember — leave the marker later runs read.
blib_home_remember() {
  if _blib_dry || [[ -e "$_BLIB_HOME_MARKER" ]]; then return 0; fi
  mkdir -p "${_BLIB_HOME_MARKER%/*}"
  printf 'made by bootstrap.sh --home-only; delete this file to go back to a normal install\n' >"$_BLIB_HOME_MARKER"
}

# blib_install_home_tools — every tool in lib/home-tools.tsv and lib/tool-assets.tsv that
# this box lacks. BLIB_HOME_TOOLS and BLIB_TOOL_ASSETS override the tables (the test suite).
blib_install_home_tools() {
  local arch musl=0 pass table name ver row_arch libc bins sha url min bin
  if ! command -v curl >/dev/null 2>&1; then
    blib_note_fail "the tools need curl to download, and this box has none — only the settings are linked"
    return 0
  fi
  arch="$(uname -m)"
  [[ "$arch" == arm64 ]] && arch=aarch64
  _blib_is_musl && musl=1
  blib_say "tools for this home folder (~/.local/bin; no admin rights)"
  _blib_dry || mkdir -p "$HOME/.local/bin" # first: only a directory that exists goes on PATH
  blib_user_bindirs_on_path
  # ouch first: it unpacks the .zip and .xz downloads on a box with no unzip or xz.
  for pass in ouch rest; do
    for table in "${BLIB_HOME_TOOLS:-$_BLIB_HOME_TOOLS_DEFAULT}" "${BLIB_TOOL_ASSETS:-$_BLIB_TOOL_ASSETS_DEFAULT}"; do
      while IFS=$'\t' read -r name ver row_arch libc bins sha url min <&3; do
        case "$name" in '' | '#'*) continue ;; esac
        if [[ "$pass" == ouch ]]; then [[ "$name" == ouch ]] || continue; else [[ "$name" != ouch ]] || continue; fi
        [[ "$row_arch" == "$arch" ]] || continue
        bin="${bins#@}" bin="${bin%%,*}" bin="${bin##*/}"
        _blib_home_wanted "$name" "$ver" "$bin" "$min" || continue
        if [[ "$libc" == gnu ]] && ((musl)); then
          blib_note_fail "$name: only a glibc build is pinned for $arch, and this box is musl"
          continue
        fi
        _blib_home_install "$name" "$ver" "$bins" "$sha" "$url"
      done 3<"$table"
    done
  done
  hash -r
  blib_user_bindirs_on_path
  return 0
}

_BLIB_HOME_RC_BEGIN='# >>> dotfiles home-only: start zsh >>>'
_BLIB_HOME_RC_END='# <<< dotfiles home-only: start zsh <<<'
_BLIB_HOME_PROFILE='[[ -f ~/.bashrc ]] && . ~/.bashrc'

# _blib_home_rc_strip <rc> — take our block out of <rc>; false when it is not there whole.
# Written through, not moved over, so a ~/.bashrc that is a link stays one.
_blib_home_rc_strip() {
  local rc="$1" text
  [[ -r "$rc" ]] && grep -qxF "$_BLIB_HOME_RC_BEGIN" "$rc" && grep -qxF "$_BLIB_HOME_RC_END" "$rc" || return 1
  text="$(awk -v b="$_BLIB_HOME_RC_BEGIN" -v e="$_BLIB_HOME_RC_END" \
    '$0 == b { skip = 1 } !skip { print } $0 == e { skip = 0 }' "$rc")" || return 1
  printf '%s' "${text:+$text
}" >"$rc"
}

# blib_home_start_zsh — open zsh from bash. The login shell lives in /etc/passwd, and chsh
# only accepts a shell listed in /etc/shells, so a zsh in $HOME can never be one. An
# interactive bash hands over instead. bash typed INSIDE zsh stays bash (the parent check),
# and a zsh that cannot start leaves you in bash (execfail) rather than locked out.
blib_home_start_zsh() {
  blib_want zsh || return 0
  local rc="$HOME/.bashrc" zsh_path login="" block old
  zsh_path="$(command -v zsh || true)"
  if [[ -z "$zsh_path" ]]; then
    _blib_dry || blib_note_fail "zsh is not installed, so the settings are linked but nothing reads them"
    return 0
  fi
  if command -v getent >/dev/null 2>&1; then
    login="$(getent passwd "$(id -un)" 2>/dev/null | cut -d: -f7 || true)"
  fi
  if [[ "${login##*/}" == zsh ]]; then return 0; fi
  if [[ -n "$login" && "${login##*/}" != bash && "${login##*/}" != sh ]]; then
    blib_warn "your login shell is $login — start zsh from it by hand: $zsh_path -l"
    return 0
  fi
  block="$_BLIB_HOME_RC_BEGIN
# Start a bash without it: DOTFILES_NO_ZSH=1 bash
if [[ \$- == *i* && -z \"\${DOTFILES_NO_ZSH:-}\" && -x \"$zsh_path\" ]] &&
  [[ \"\$(cat /proc/\$PPID/comm 2>/dev/null)\" != zsh ]]; then
  shopt -s execfail
  if shopt -q login_shell; then SHELL=\"$zsh_path\" exec \"$zsh_path\" -l; else SHELL=\"$zsh_path\" exec \"$zsh_path\"; fi
fi
$_BLIB_HOME_RC_END"
  if [[ -r "$rc" ]]; then
    old="$(<"$rc")"
    if [[ "$old" == *"$block"* ]]; then return 0; fi
  fi
  if _blib_dry; then
    blib_say "(dry run) would add a block to ~/.bashrc that starts zsh"
    return 0
  fi
  _blib_home_rc_strip "$rc" || true
  printf '\n%s\n' "$block" >>"$rc"
  blib_ok "bash starts zsh from now on (undo: delete the marked block at the end of ~/.bashrc)"
  if [[ ! -e "$HOME/.bash_profile" && ! -e "$HOME/.bash_login" && ! -e "$HOME/.profile" ]]; then
    printf '%s\n' "$_BLIB_HOME_PROFILE" >"$HOME/.bash_profile"
    blib_ok "created ~/.bash_profile, so a login bash reads ~/.bashrc"
  fi
  return 0
}

# ── undo: bootstrap.sh --home-remove ──────────────────────────────────────────
# Removes only what an install can be shown to have made: links into this checkout, tools with
# a record of ours, files still identical to what was copied in. Everything else is named and
# kept. Files the install moved aside come back.

# _blib_home_rm <path> — remove one file or folder, or say what the real run would remove.
_blib_home_rm() {
  if _blib_dry; then
    blib_say "would remove: $1"
  elif rm -rf -- "$1"; then
    blib_say "removed: $1"
  else
    blib_note_fail "could not remove $1"
    return 1
  fi
}

# _blib_home_restore <path> — put the newest backup of <path> back. The backup's name ends in
# a sortable stamp (_blib_backup_suffix), so the last match is the newest.
_blib_home_restore() {
  local b newest=""
  for b in "$1".pre-dotfiles.*; do
    [[ ! -e "$b" && ! -L "$b" ]] || newest="$b"
  done
  [[ -n "$newest" ]] || return 0
  if _blib_dry; then
    blib_say "would put back: $1 (from ${newest##*/})"
  elif [[ -e "$1" || -L "$1" ]]; then
    blib_warn "$1 is still there, so your older copy stays at $newest"
  elif mv -- "$newest" "$1"; then
    blib_ok "put back: $1"
  else
    blib_note_fail "could not put $1 back; your copy is at $newest"
  fi
}

# _blib_home_remove_schedule — the daily maintenance job, when it runs from this checkout.
_blib_home_remove_schedule() {
  local dir="$CONFIG/systemd/user" root="$1"
  grep -qF -e "$DOTFILES/" -e "$root/" "$dir/dotfiles-maint.service" 2>/dev/null || return 0
  if ! _blib_dry && command -v systemctl >/dev/null 2>&1; then
    systemctl --user disable --now dotfiles-maint.timer >/dev/null 2>&1 || true
  fi
  _blib_home_rm "$dir/dotfiles-maint.service" || true
  [[ ! -e "$dir/dotfiles-maint.timer" ]] || _blib_home_rm "$dir/dotfiles-maint.timer" || true
  if ! _blib_dry && command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload >/dev/null 2>&1 || true
  fi
}

# _blib_home_remove_links — every link into this checkout, in the places a bootstrap links to.
_blib_home_remove_links() {
  local root="$1" link target
  while IFS= read -r -d '' link; do
    target="$(readlink "$link")"
    [[ "$target" == "$DOTFILES"/* || "$target" == "$root"/* ]] || continue
    _blib_home_rm "$link" || continue
    # The loader compiles each zsh file to a .zwc beside its link.
    [[ ! -f "$link.zwc" ]] || _blib_home_rm "$link.zwc" || true
    _blib_home_restore "$link"
  done < <(
    find "$HOME" -maxdepth 1 -name '.*' -type l -print0 2>/dev/null
    find "$CONFIG/" "$HOME/.ssh/" "$HOME/.local/bin/" -maxdepth 3 -path "$DOTFILES" -prune -o -type l -print0 2>/dev/null
  )
}

# _blib_home_remove_copies — the files an install writes or copies in instead of linking.
_blib_home_remove_copies() {
  local rc="$HOME/.zshrc" zrc="${ZDOTDIR:-$CONFIG/zsh}/.zshrc" src dst
  if [[ -L "$zrc" && "$(readlink "$zrc")" == "$rc" ]]; then
    _blib_home_rm "$zrc" && _blib_home_restore "$zrc"
  fi
  if [[ -f "$rc" ]] && grep -q 'dotfiles-managed v4' "$rc"; then
    _blib_home_rm "$rc" && _blib_home_restore "$rc"
  fi
  while IFS='|' read -r src dst; do
    [[ -f "$dst" && ! -L "$dst" ]] || continue
    # In bash itself: a bare Arch has no cmp.
    if [[ -r "$DOTFILES/core/$src" && "$(<"$DOTFILES/core/$src")" == "$(<"$dst")" ]]; then
      _blib_home_rm "$dst" || true
    else
      blib_say "kept, it differs from the copy we ship: $dst"
    fi
  done <<EOF
git/local.gitconfig.example|$CONFIG/git/local.gitconfig
mise/config.toml|$CONFIG/mise/config.toml
sesh/sesh.toml.example|$CONFIG/sesh/sesh.toml
EOF
}

# _blib_home_remove_tools — the tools with a record, by the binaries their table row names.
_blib_home_remove_tools() {
  local rec name ver bins b opt bin="$HOME/.local/bin" ok
  for rec in "$_BLIB_HOME_RECORDS"/*; do
    [[ -f "$rec" ]] || continue
    name="${rec##*/}" ver="" ok=1
    IFS= read -r ver <"$rec" || true
    bins="$(awk -F'\t' -v n="$name" '$1 == n { print $5; exit }' \
      "${BLIB_HOME_TOOLS:-$_BLIB_HOME_TOOLS_DEFAULT}" "${BLIB_TOOL_ASSETS:-$_BLIB_TOOL_ASSETS_DEFAULT}")"
    [[ -n "$bins" ]] || bins="$name" # a tool a later release stopped shipping
    opt="$HOME/.local/opt/$name-$ver"
    for b in $(tr , ' ' <<<"${bins#@}"); do
      b="$bin/${b##*/}"
      if [[ -L "$b" ]]; then
        [[ "$(readlink "$b")" == "$opt"/* ]] || continue
      else
        [[ -f "$b" ]] || continue
      fi
      _blib_home_rm "$b" || ok=0
    done
    if [[ "$ver" =~ ^[0-9][0-9A-Za-z.]*$ && -d "$opt" ]]; then _blib_home_rm "$opt" || ok=0; fi
    if ((ok)) && ! _blib_dry; then rm -f -- "$rec"; fi
  done
}

# blib_home_remove — the whole of --home-remove. The marker goes last and only after a clean
# run, so one that failed halfway can simply be run again.
blib_home_remove() {
  local root rc="$HOME/.bashrc" profile="$HOME/.bash_profile" state="${_BLIB_HOME_MARKER%/*}" d kept="" other
  root="$(cd "$DOTFILES" && pwd -P)"
  blib_say "removing the home-folder install"
  _blib_home_remove_schedule "$root"
  _blib_home_remove_links "$root"
  _blib_home_remove_copies
  _blib_home_remove_tools

  if _blib_dry; then
    if grep -qxF "$_BLIB_HOME_RC_BEGIN" "$rc" 2>/dev/null; then blib_say "would take the block that starts zsh out of $rc"; fi
  elif _blib_home_rc_strip "$rc"; then
    blib_say "took the block that starts zsh out of $rc"
    [[ -s "$rc" || -L "$rc" ]] || rm -f -- "$rc"
  elif grep -qxF "$_BLIB_HOME_RC_BEGIN" "$rc" 2>/dev/null; then
    blib_note_fail "the block that starts zsh in $rc has lost its end line; delete it by hand"
  fi
  if [[ -f "$profile" && ! -L "$profile" && "$(<"$profile")" == "$_BLIB_HOME_PROFILE" ]]; then
    _blib_home_rm "$profile" || true
  fi

  if ! _blib_dry; then
    # Only folders left empty go: rmdir refuses any other.
    for d in "$CONFIG"/{zsh,tmux,git,mise,sesh,jj,atuin,lazygit,tealdeer,systemd/user,systemd} \
      "$HOME/.ssh/sockets" "$HOME/.ssh/config.d" "$HOME/.ssh" "$HOME/.local/opt" "$HOME/.local/bin"; do
      rmdir -- "$d" 2>/dev/null || true
    done
  fi

  other="$(readlink "$CONFIG/zsh/loader.zsh" 2>/dev/null || true)"
  [[ "$other" != "$DOTFILES"/* && "$other" != "$root"/* ]] || other="" # ours, on a dry run
  if [[ -n "$other" ]]; then
    blib_warn "these settings are still linked from another checkout: ${other%/core/zsh/loader.zsh}"
  fi
  for d in "$CONFIG"/{tmux/plugins,carapace} "$HOME/.atuin" "$HOME"/.local/share/{nvim,zsh,atuin,mise,viddy} \
    "$HOME"/.local/state/{nvim,zsh,gh,mise}; do
    [[ ! -e "$d" ]] || kept="$kept
    $d"
  done
  [[ -z "$kept" ]] || blib_say "kept, because they can hold your own history and data (delete them if you want):$kept"

  if _blib_dry; then
    blib_say "would remove: $state"
    blib_ok "dry run complete — nothing was changed; re-run without --dry-run to apply"
    return 0
  fi
  if ! blib_failures_report; then
    blib_warn "not finished: fix the above and run --home-remove again"
    return 1
  fi
  rm -rf -- "$state"
  [[ -n "$other" ]] || rm -rf -- "${state%/*}/dotfiles-maint"
  blib_ok "removed. Open a new terminal. This folder is no longer used, so you can delete it: $DOTFILES"
}
