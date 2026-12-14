#!/usr/bin/env bash
# tmux-nest.sh — nested-tmux-over-ssh support: passthrough mode + depth tracking.
#
# The problem it solves: tmux on the box you sit at, ssh to a box that also runs tmux,
# and you get two status bars and a prefix the OUTER tmux eats. Skipping tmux over ssh
# fixes the look but loses the reason tmux is there — a dropped link no longer leaves a
# live session behind. So both run, and the outer one gets out of the way:
#
#   PASSTHROUGH  the outer session's prefix becomes None, its key table becomes `off`
#                (a table holding only F12) and its status bar is hidden. Every key,
#                C-a included, reaches the inner tmux; the inner bar is the only bar.
#   DEPTH        each tmux records how many tmux layers deep it is in @dot_depth. The
#                zsh `ssh` wrapper hands that to ssh as LC_DOTFILES_DEPTH (an LC_* name,
#                because stock sshd configs AcceptEnv LANG LC_* on Debian/Ubuntu/Kali/
#                macOS, and Core's ssh/config SendEnvs it); the remote tmux copies the
#                attaching client's value in (update-environment) and adds one, so it can
#                say "L2". No var arriving over ssh means the client ran no tmux (or
#                the ssh was not wrapped): depth 1, still marked remote.
#
# Subcommands (all take the pane the action is about; tmux passes #{pane_id}):
#   on|off|toggle <pane>   switch that pane's session into / out of passthrough
#   mark <pane>            the zsh `ssh` wrapper (zsh/30-functions.zsh): flag the pane as
#                          running an interactive ssh, then `on`
#   unmark <pane>          ssh returned: clear the flag, then `off`
#   sync <pane>            focus moved (hooks in tmux.conf): `on` for a marked pane,
#                          `off` otherwise — so leaving the ssh window with F12 and coming
#                          back to it puts you straight back into the remote session
#   depth [session]        recompute @dot_depth / @dot_remote from the session environment
#                          (no session = every session: the session-created and
#                          client-attached hooks in tmux.conf, and once at config load)
#
# Every tmux call is best-effort: a status-path helper that errors must never break the
# caller (the ssh wrapper runs it around a live connection).
set -u

cmd="${1:-}"
target="${2:-${TMUX_PANE:-}}"
command -v tmux >/dev/null 2>&1 || exit 0

_t() { tmux "$@" 2>/dev/null; }

_session() { # the session id that owns $target ('' if none)
  if [[ -n "$target" ]]; then _t display-message -p -t "$target" '#{session_id}'
  else _t display-message -p '#{session_id}'; fi
}

_on() {
  local s
  s="$(_session)" || return 0
  [[ -n "$s" ]] || return 0
  _t set-option -t "$s" prefix None \; \
    set-option -t "$s" key-table off \; \
    set-option -t "$s" status off \; \
    set-option -t "$s" @dot_nest on
}

_off() {
  local s
  s="$(_session)" || return 0
  [[ -n "$s" ]] || return 0
  # -u drops the session's own value so the global one (C-a, root, 2 lines) shows through.
  _t set-option -u -t "$s" prefix \; \
    set-option -u -t "$s" key-table \; \
    set-option -u -t "$s" status \; \
    set-option -u -t "$s" @dot_nest
}

_is_on() { [[ "$(_t show-option -qv -t "$(_session)" @dot_nest)" == on ]]; }

_depth_all() { # hooks cannot name their session on tmux 3.4 (#{session_id} and
  # #{hook_session} both expand empty in session-created), so recompute every session:
  # a handful of show/set calls, only on session creation and attach.
  local s
  for s in $(_t list-sessions -F '#{session_id}'); do target="$s" _depth; done
}

_depth() { # $target is a session here
  local s="$target" raw parent ssh depth remote=0
  [[ -n "$s" ]] || return 0
  # show-environment prints NAME=value, or -NAME when update-environment removed it.
  raw="$(_t show-environment -t "$s" LC_DOTFILES_DEPTH)"
  parent="${raw#LC_DOTFILES_DEPTH=}"
  [[ "$raw" == LC_DOTFILES_DEPTH=* && "$parent" =~ ^[0-9]+$ ]] || parent=0
  ssh="$(_t show-environment -t "$s" SSH_CONNECTION)"
  [[ "$ssh" == SSH_CONNECTION=?* ]] && remote=1
  # Over ssh with no depth sent, the client ran no tmux of ours: this is layer 1.
  depth=$((parent + 1))
  # The session environment is left as the client sent it, deliberately: writing the
  # computed depth back there would make the next recompute read it as the PARENT and
  # count up on every attach. The depth reaches the next hop through the ssh wrapper,
  # which reads @dot_depth, not through the pane environment.
  _t set-option -t "$s" @dot_depth "$depth" \; \
    set-option -t "$s" @dot_remote "$remote"
}

case "$cmd" in
  on) _on ;;
  off) _off ;;
  toggle) if _is_on; then _off; else _on; fi ;;
  mark)
    [[ -n "$target" ]] && _t set-option -p -t "$target" @dot_nested 1
    _on
    ;;
  unmark)
    [[ -n "$target" ]] && _t set-option -p -u -t "$target" @dot_nested
    _off
    ;;
  sync)
    if [[ -n "$target" && "$(_t show-option -pqv -t "$target" @dot_nested)" == 1 ]]; then _on; else _off; fi
    ;;
  depth) if [[ -n "${2:-}" ]]; then _depth; else _depth_all; fi ;;
  *)
    printf 'usage: tmux-nest.sh on|off|toggle|mark|unmark|sync <pane> | depth [session]\n' >&2
    exit 2
    ;;
esac
exit 0
