#!/usr/bin/env bash
# tmux-nest.sh — tmux and ssh: which server a pane is on, and tmux inside tmux.
#
# THE MODEL. The tmux on the machine you sit at stays in charge during an ssh: its bar
# never hides, C-a is always its prefix, and a new pane opens here. An ssh login is a plain
# shell on the far side; a session that must outlive the link is asked for by name (`keep`,
# zsh/30-functions.zsh). v7.20-v7.22 did the reverse: every login started tmux over there
# and THIS one hid its bar and gave up its keys, which cost the local bar, local panes, an
# extra exit and a wait for the remote session restore, on every ssh.
#
#   SERVER PILL  the zsh `ssh` wrapper names the far side in the pane option @dot_ssh, and
#                the left island shows it while that pane is the active one.
#   DEPTH        each tmux records how many tmux layers deep it is in @dot_depth. The
#                wrapper hands that to ssh as LC_DOTFILES_DEPTH (an LC_* name, because stock
#                sshd configs often AcceptEnv LC_*, and Core's ssh/config SendEnvs it); the
#                far tmux copies the attaching client's value in (update-environment) and
#                adds one. A tmux at depth 2 or more takes C-b as its prefix, so it never
#                competes for C-a, and hides its bar until it has a second window to list.
#
# Subcommands:
#   mark <pane> <host>     the `ssh` wrapper: this pane is now on <host>
#   unmark <pane>          ssh returned: clear that, and any F12 hand-over left on
#   on|off|toggle <pane>   F12: hand every key, C-a included, to the far side by hand (a
#                          box whose own tmux still wants C-a). The bar stays either way.
#   depth [session]        recompute @dot_depth / @dot_remote and what follows from them
#                          (no session = every session: the hooks in tmux.conf, and once at
#                          config load)
#   sync                   accepted and ignored: a server still running the v7.20-v7.22
#                          config calls it from its hooks until that config is reloaded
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
    set-option -t "$s" @dot_nest on
}

_off() {
  local s
  s="$(_session)" || return 0
  [[ -n "$s" ]] || return 0
  # -u drops the session's own value so the global one (C-a, root) shows through.
  _t set-option -u -t "$s" prefix \; \
    set-option -u -t "$s" key-table \; \
    set-option -u -t "$s" @dot_nest
  # A nested session's own prefix is C-b, not the global C-a: put that back.
  target="$s" _depth
}

_is_on() { [[ "$(_t show-option -qv -t "$(_session)" @dot_nest)" == on ]]; }

_depth_all() { # hooks cannot name their session on tmux 3.4 (#{session_id} and
  # #{hook_session} both expand empty in session-created), so recompute every session:
  # a handful of show/set calls, only on session creation, attach and window changes.
  local s
  for s in $(_t list-sessions -F '#{session_id}'); do target="$s" _depth; done
}

_depth() { # $target is a session here
  local s="$target" raw parent ssh depth remote=0 was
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

  # @dot_inner remembers that the prefix/status below are OURS, so a session that sets its
  # own (the scratch and Claude pop-ups hide their bar) is never touched.
  was="$(_t show-option -qv -t "$s" @dot_inner)"
  # A hidden bar plus @dot_nest that is not ours: v7.20-v7.22 hid it for an ssh. Undo that.
  if [[ -z "$was" && "$(_t show-option -qv -t "$s" @dot_nest)" == on && "$(_t show-option -qv -t "$s" status)" == off ]]; then
    _t set-option -u -t "$s" prefix \; set-option -u -t "$s" key-table \; \
      set-option -u -t "$s" status \; set-option -u -t "$s" @dot_nest
  fi
  if ((depth > 1)); then
    _t set-option -t "$s" @dot_inner 1
    [[ "$(_t show-option -qv -t "$s" @dot_nest)" == on ]] || _t set-option -t "$s" prefix C-b
    if (("$(_t display-message -p -t "$s" '#{session_windows}')" > 1)); then
      _t set-option -u -t "$s" status
    else
      _t set-option -t "$s" status off
    fi
  elif [[ -n "$was" ]]; then
    _t set-option -u -t "$s" prefix \; \
      set-option -u -t "$s" status \; \
      set-option -u -t "$s" @dot_inner
  fi
}

case "$cmd" in
  on) _on ;;
  off) _off ;;
  toggle) if _is_on; then _off; else _on; fi ;;
  mark)
    # Printed in the status bar, so keep it to what a host name can hold.
    host="${3:-}"
    host="${host//[^A-Za-z0-9._:-]/}"
    [[ -n "$target" && -n "$host" ]] && _t set-option -p -t "$target" @dot_ssh "$host"
    ;;
  unmark)
    [[ -n "$target" ]] && _t set-option -p -u -t "$target" @dot_ssh
    _is_on && _off
    ;;
  sync) ;;
  depth) if [[ -n "${2:-}" ]]; then _depth; else _depth_all; fi ;;
  *)
    printf 'usage: tmux-nest.sh on|off|toggle|unmark <pane> | mark <pane> <host> | depth [session]\n' >&2
    exit 2
    ;;
esac
exit 0
