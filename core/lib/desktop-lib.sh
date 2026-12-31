# shellcheck shell=bash
# lib/desktop-lib.sh — install and link the opt-in Linux desktop (linux-desktop/).
# ──────────────────────────────────────────────────────────────────────────────
# Sourced by lib/bootstrap-lib.sh :: blib_main, and only when a run asked for `--desktop`,
# so a headless bootstrap never reads it. The split of the work:
#
#   the OS repo   declares bootstrap_desktop(), which installs the packages: their names
#                 differ on every distro. Declaring it is what turns `--desktop` on.
#   this file     everything that is the same on every distro (and FreeBSD): the bar's font, xrdp and the
#                 SPICE agent as services, and the links under $CONFIG + ~/.xsession.
#
# A sourced library: no shebang, mode 100644, bash 3.2-safe, uses bootstrap-lib.sh's helpers.
# Nothing here aborts the run: a miss lands in the closing report (blib_note_fail).
# ──────────────────────────────────────────────────────────────────────────────

_BLIB_DESKTOP_SRC="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../linux-desktop" 2>/dev/null && pwd)"

# The bar names CaskaydiaCove and the terminal JetBrainsMono, as on the Mac; without them every
# icon is a box. Each hash is of the release asset, so bump the version and both together:
#   curl -fsSL <url> | sha256sum
_BLIB_NERDFONT_VERSION=3.4.0
_BLIB_NERDFONT_SHA256=804b3d311665a059140466fe142cc76cf14ef0695b7c4d3a174f7f8fba46b6e3
_BLIB_NERDFONT_MONO_SHA256=ef552a3e638f25125c6ad4c51176a6adcdce295ab1d2ffacf0db060caf8c1582

# xrdp from source, for a distro that packages none (blib_build_xrdp). The commits the release
# tags point at, so git itself checks what was fetched, submodules included:
#   git ls-remote --tags https://github.com/neutrinolabs/xrdp    # the ^{} line
_BLIB_XRDP_COMMIT=2e444715dca4b909a16690f0d810601c8ce91c62     # v0.10.7
_BLIB_XORGXRDP_COMMIT=c2d3cbafebe00be3221f985c06ef6b97f1c63790 # v0.10.5

# blib_link_desktop <config_dir> — link the desktop's configs. Each directory is linked
# whole, as nvim/ is, so a file added upstream needs no relink.
blib_link_desktop() {
  local config="$1" d
  if [[ -z "$_BLIB_DESKTOP_SRC" ]]; then
    blib_note_fail "desktop: linux-desktop/ is missing from this Core — nothing linked"
    return 0
  fi
  blib_say "desktop: i3, polybar, picom, alacritty, ghostty, ~/.xsession"
  for d in i3 polybar picom alacritty ghostty; do
    blib_link "$_BLIB_DESKTOP_SRC/$d" "$config/$d"
  done
  blib_link "$_BLIB_DESKTOP_SRC/xsession" "$HOME/.xsession"
}

# blib_install_nerd_font — the desktop's two patched families into ~/.local/share/fonts.
blib_install_nerd_font() {
  _blib_nerd_font CaskaydiaCove CascadiaCode "$_BLIB_NERDFONT_SHA256" "the bar's icons will be boxes"
  _blib_nerd_font JetBrainsMono JetBrainsMono "$_BLIB_NERDFONT_MONO_SHA256" "the terminal falls back to another font"
}

# _blib_nerd_font <family> <asset> <sha256> <consequence> — one family, e.g. JetBrainsMono.
# Presence is asked of fontconfig, so a distro package or an earlier run is a no-op.
_blib_nerd_font() {
  local dest="$HOME/.local/share/fonts/${1}NerdFont" tmp got rc=0
  local url="https://github.com/ryanoasis/nerd-fonts/releases/download/v${_BLIB_NERDFONT_VERSION}/${2}.tar.xz"
  # Captured, not piped into grep -q: under the caller's pipefail, grep closing the pipe
  # early fails fc-list with SIGPIPE and an installed font reads as missing.
  got="$(fc-list 2>/dev/null || true)"
  [[ "$got" == *"$1 Nerd Font"* ]] && return 0
  tmp="$(mktemp -d)" || return 0
  blib_say "$1 Nerd Font $_BLIB_NERDFONT_VERSION (pinned download, sha256-checked)"
  curl -fsSL --retry 3 --retry-delay 2 -o "$tmp/font.tar.xz" "$url" || rc=$?
  if ((rc != 0)); then
    blib_note_fail "nerd font $1: download failed (curl exit $rc) — $4"
  elif got="$(sha256sum "$tmp/font.tar.xz" | cut -d' ' -f1)" && [[ "$got" != "$3" ]]; then
    blib_note_fail "nerd font $1: SHA-256 mismatch (expected $3, got $got) — refused to install"
  elif ! { mkdir -p "$tmp/x" "$dest" && tar -xf "$tmp/font.tar.xz" -C "$tmp/x" 2>/dev/null &&
    cp "$tmp/x/"*.ttf "$dest/"; }; then
    blib_note_fail "nerd font $1: could not unpack it (is xz installed?) — $4"
  else
    if command -v fc-cache >/dev/null 2>&1; then fc-cache -f "$dest" >/dev/null 2>&1 || true; fi
    blib_ok "$1 Nerd Font → ~${dest#"$HOME"}"
  fi
  rm -rf "$tmp"
  return 0
}

# _blib_xrdp_source <repo> <commit> <dir> — one neutrinolabs repo at exactly <commit>.
_blib_xrdp_source() {
  git init -q "$3/$1" &&
    git -C "$3/$1" fetch -q --depth 1 "https://github.com/neutrinolabs/$1" "$2" &&
    git -C "$3/$1" checkout -q FETCH_HEAD &&
    git -C "$3/$1" submodule -q update --init --recursive --depth 1
}

# _blib_xrdp_compile <dir> — build + install both into /usr/local, config in /etc. xorgxrdp
# finds xrdp's headers through pkg-config, which does not search /usr/local everywhere.
_blib_xrdp_compile() {
  local jobs unit=no
  jobs="$(nproc 2>/dev/null || echo 2)"
  [[ -d /run/systemd/system ]] && unit=/etc/systemd/system
  (cd "$1/xrdp" && ./bootstrap && ./configure --prefix=/usr/local --sysconfdir=/etc \
    --localstatedir=/var --with-systemdsystemunitdir="$unit" --enable-ibus=no &&
    make -j"$jobs" && _blib_priv make install) &&
    (cd "$1/xorgxrdp" && ./bootstrap &&
      PKG_CONFIG_PATH="/usr/local/lib/pkgconfig:/usr/local/lib64/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}" \
        ./configure --prefix=/usr/local --sysconfdir=/etc &&
      make -j"$jobs" && _blib_priv make install)
}

# _blib_xrdp_configure — what a distro package's install script would have done: the account
# xrdp drops to, keys that account can read, and the real Xorg binary. The `Xorg` on PATH is a
# wrapper that refuses a session started off the console.
_blib_xrdp_configure() {
  local x ini=/etc/xrdp/sesman.ini
  grep -q '^xrdp:' /etc/passwd ||
    _blib_priv useradd --system --user-group --no-create-home --home-dir / --shell /sbin/nologin xrdp || return 1
  _blib_priv chgrp xrdp /etc/xrdp/rsakeys.ini /etc/xrdp/cert.pem /etc/xrdp/key.pem &&
    _blib_priv chmod 0640 /etc/xrdp/rsakeys.ini /etc/xrdp/cert.pem /etc/xrdp/key.pem || return 1
  for x in /usr/lib/Xorg /usr/libexec/Xorg /usr/lib/xorg/Xorg; do
    [[ -x "$x" ]] || continue
    _blib_priv sed -i "s|^param=Xorg\$|param=$x|" "$ini"
    return
  done
}

# _blib_xrdp_runit — the two services for runit (Void), which upstream ships no scripts for.
# Both keep their own logs in /var/log, so only what they say before that opens is passed on.
_blib_xrdp_runit() {
  local s
  [[ -d "${_BLIB_RUNIT:-}/etc/runit/runsvdir" ]] || return 0
  for s in xrdp-sesman xrdp; do
    printf '%s\n' '#!/bin/sh' '# written by dotfiles-core lib/desktop-lib.sh' \
      "exec /usr/local/sbin/$s --nodaemon >/dev/null" |
      _blib_desktop_put 0755 "${_BLIB_RUNIT:-}/etc/sv/$s/run" || return 1
  done
}

# blib_build_xrdp — xrdp + its Xorg driver from pinned source. For bootstrap_desktop() on a
# distro with no package (Arch has one only in the AUR, Gentoo none), after it has installed
# the build tools. An xrdp from anywhere else is left alone. The driver is tied to the X
# server's version, so the stamp records that too: re-run --desktop after an Xorg upgrade.
blib_build_xrdp() {
  local tmp log want stamp=/usr/local/share/xrdp/dotgibson-build
  want="$_BLIB_XRDP_COMMIT $_BLIB_XORGXRDP_COMMIT xorg-$(pkg-config --modversion xorg-server 2>/dev/null || echo unknown)"
  if [[ -r "$stamp" ]]; then
    [[ "$(<"$stamp")" == "$want" ]] && return 0
  elif command -v xrdp >/dev/null 2>&1 || [[ -x /usr/sbin/xrdp ]]; then
    return 0
  fi
  tmp="$(mktemp -d)" || return 0
  log="$tmp/build.log"
  blib_say "xrdp + xorgxrdp from source (pinned commits; a few minutes)"
  if { _blib_xrdp_source xrdp "$_BLIB_XRDP_COMMIT" "$tmp" &&
    _blib_xrdp_source xorgxrdp "$_BLIB_XORGXRDP_COMMIT" "$tmp" &&
    _blib_xrdp_compile "$tmp" && _blib_xrdp_configure && _blib_xrdp_runit &&
    printf '%s\n' "$want" | _blib_desktop_put 0644 "$stamp"; } >"$log" 2>&1; then
    [[ -d /run/systemd/system ]] && _blib_priv systemctl daemon-reload
    blib_ok "xrdp built and installed into /usr/local"
    rm -rf "$tmp"
  else
    blib_note_fail "xrdp: the source build failed — see $log"
  fi
  return 0
}

# _blib_desktop_put <mode> <dst> — install stdin at a root-owned path. Returns 1 on failure.
_blib_desktop_put() {
  local tmp rc=0
  tmp="$(mktemp)" || return 1
  cat >"$tmp"
  _blib_priv mkdir -p "$(dirname "$2")" && _blib_priv cp "$tmp" "$2" && _blib_priv chmod "$1" "$2" || rc=1
  rm -f "$tmp"
  return "$rc"
}

# _blib_runit_up <service dir> — runit looks for new links every five seconds, so give it time
# to notice this one; then the service has to be up, and still up a moment later.
_blib_runit_up() {
  local i
  for ((i = 0; i < 15; i++)); do
    _blib_priv sv start "$1" >/dev/null 2>&1 && break
    sleep 1
  done
  sleep 1
  [[ "$(_blib_priv sv status "$1" 2>/dev/null)" == run:* ]]
}

# _blib_desktop_service <name>… — enable + start each service this box has, on systemd,
# OpenRC, runit or FreeBSD's rc.d (whose rc.conf names use _ where the script has -). A name
# with no unit is skipped; one that will not start is reported. Off a live init (a container, a
# chroot) there is nothing to start; runit's link is made anyway, and works from the next boot. OpenRC calls a daemon started once it
# has forked, so ask again a moment later whether it is still up.
_blib_desktop_service() {
  local s rt="${_BLIB_RUNIT:-}"
  for s in "$@"; do
    if [[ -d /run/systemd/system ]]; then
      systemctl cat "$s" >/dev/null 2>&1 || continue
      _blib_priv systemctl enable --now "$s" >/dev/null 2>&1 ||
        blib_note_fail "$s: could not enable the service — sudo systemctl status $s"
    elif [[ -d /run/openrc && -x "/etc/init.d/$s" ]]; then
      { _blib_priv rc-update add "$s" default && _blib_priv rc-service --ifstopped "$s" start &&
        sleep 1 && _blib_priv rc-service "$s" status; } >/dev/null 2>&1 ||
        blib_note_fail "$s: could not enable the service — rc-service $s status"
    elif [[ -x "$rt/etc/sv/$s/run" && -d "$rt/etc/runit/runsvdir/default" ]]; then
      if ! { [[ -L "$rt/etc/runit/runsvdir/default/$s" ]] ||
        _blib_priv ln -s "/etc/sv/$s" "$rt/etc/runit/runsvdir/default/$s"; } ||
        { [[ -d "$rt/run/runit/runsvdir/current" ]] && ! _blib_runit_up "$rt/run/runit/runsvdir/current/$s"; }; then
        blib_note_fail "$s: could not enable the service — sudo sv status $s"
      fi
    elif command -v sysrc >/dev/null 2>&1 && [[ -x "${_BLIB_RCD:-/usr/local/etc/rc.d}/$s" ]]; then
      { _blib_priv sysrc "${s//-/_}_enable=YES" &&
        { _blib_priv service "$s" status || { _blib_priv service "$s" start && sleep 1 &&
          _blib_priv service "$s" status; }; }; } >/dev/null 2>&1 ||
        blib_note_fail "$s: could not enable the service — sudo service $s start"
    fi
  done
}

# _blib_desktop_xrdp_dir — where this box keeps xrdp's settings: FreeBSD's package uses
# /usr/local/etc, everything else (the source build above too) /etc.
_blib_desktop_xrdp_dir() {
  if [[ ! -d /etc/xrdp && -d /usr/local/etc/xrdp ]]; then echo /usr/local/etc/xrdp; else echo /etc/xrdp; fi
}

# _blib_desktop_xrdp_session <confdir> — make an RDP login run ~/.xsession.
# Debian's xrdp hands the session to /etc/X11/Xsession, which runs ~/.xsession already.
# Elsewhere xrdp's startwm.sh picks its own default (Arch and Alpine never look at the file),
# so point sesman at a small wrapper that does, and falls back to startwm.sh for a user who
# has no ~/.xsession.
_blib_desktop_xrdp_session() {
  local ini="$1/sesman.ini" wm=/usr/local/libexec/dotgibson-startwm new
  [[ -e /etc/X11/Xsession ]] && return 0
  if [[ ! -r "$ini" ]] || ! grep -q '^DefaultWindowManager=' "$ini"; then
    blib_note_fail "xrdp: no DefaultWindowManager in $ini — RDP will open the distro's own session, not i3"
    return 0
  fi
  _blib_desktop_put 0755 "$wm" <<'WM' || { blib_note_fail "xrdp: could not write $wm"; return 0; }
#!/bin/sh
# written by dotfiles-core lib/desktop-lib.sh (./bootstrap.sh --desktop)
# An RDP session is not a login shell: read the system profile, find or start a session bus,
# then run the user's ~/.xsession, or xrdp's own default when there is none.
[ -r /etc/profile ] && . /etc/profile
# No language, or one that is not installed, turns every symbol in the terminal into "?".
if command -v locale >/dev/null 2>&1; then
  [ "$(locale charmap 2>/dev/null)" = UTF-8 ] || export LANG=C.UTF-8
else
  export LANG="${LANG:-C.UTF-8}"
fi
if [ -z "$DBUS_SESSION_BUS_ADDRESS" ] && [ -S "${XDG_RUNTIME_DIR:-/nonexistent}/bus" ]; then
  export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
fi
start=/etc/xrdp/startwm.sh
[ -x "$start" ] || start=/usr/local/etc/xrdp/startwm.sh
[ -x "$HOME/.xsession" ] && start="$HOME/.xsession"
if [ -z "$DBUS_SESSION_BUS_ADDRESS" ] && command -v dbus-run-session >/dev/null 2>&1; then
  exec dbus-run-session -- "$start"
fi
exec "$start"
WM
  grep -qx "DefaultWindowManager=$wm" "$ini" && return 0
  new="$(sed "s|^DefaultWindowManager=.*|DefaultWindowManager=$wm|" "$ini")"
  blib_install_system_file "$new" "$ini"
}

# _blib_desktop_xrdp_ready <confdir> — what xrdp needs before a login can work. It starts, and
# answers on 3389, without either: a TLS certificate (Alpine's package makes one only if openssl
# was already there) and the X server sesman runs (Alpine's driver package does not pull it in).
_blib_desktop_xrdp_ready() {
  local d="$1" x g tmp
  if [[ -r "$d/xrdp.ini" ]] && grep -q '^certificate=[[:space:]]*$' "$d/xrdp.ini" &&
    ! _blib_priv test -s "$d/cert.pem"; then
    tmp="$(mktemp -d)" || return 0
    if openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=xrdp" \
      -keyout "$tmp/key.pem" -out "$tmp/cert.pem" >/dev/null 2>&1 &&
      _blib_desktop_put 0644 "$d/cert.pem" <"$tmp/cert.pem" &&
      _blib_desktop_put 0600 "$d/key.pem" <"$tmp/key.pem"; then
      # The daemon drops to this account where there is one, and has to read the key as it.
      for g in xrdp _xrdp; do # FreeBSD's is _xrdp
        grep -q "^$g:" /etc/group || continue
        { _blib_priv chgrp "$g" "$d/key.pem" && _blib_priv chmod 0640 "$d/key.pem"; } ||
          blib_note_fail "xrdp: could not let the $g group read $d/key.pem — RDP will drop at the TLS handshake"
      done
      blib_ok "xrdp: made a self-signed TLS certificate in $d"
    else
      blib_note_fail "xrdp: no TLS certificate in $d and could not make one (is openssl installed?) — RDP will not connect"
    fi
    rm -rf "$tmp"
  fi
  [[ -r "$d/sesman.ini" ]] || return 0
  # One awk that reads to the end, not `| head`: under pipefail the broken pipe ends the run.
  x="$(awk '/^\[/ { on = ($0 ~ /^\[Xorg\]/) } on && !n && sub(/^param=/, "") { print; n = 1 }' "$d/sesman.ini")"
  [[ -z "$x" ]] || command -v "$x" >/dev/null 2>&1 ||
    blib_note_fail "xrdp: $d/sesman.ini starts '$x', which is not installed — an RDP login will close at once"
}

# blib_desktop_services — the parts of the desktop that live outside $HOME: the SPICE agent
# daemon, lightdm's resolution hook, and xrdp with its firewall port.
blib_desktop_services() {
  local conf
  # The session half (i3/spice-agent) refuses to run without the daemon, which stays idle on
  # a VM with no SPICE channel. Socket-activated on systemd, a plain service on OpenRC.
  # OpenRC would report a failed start without the channel, so ask for the device first there.
  if systemctl cat spice-vdagentd.socket >/dev/null 2>&1; then
    _blib_desktop_service spice-vdagentd.socket
  elif [[ -e /dev/virtio-ports/com.redhat.spice.0 ]]; then
    _blib_desktop_service spice-vdagentd spice-vdagent
  fi
  # A VM display boots at 1280x800 and the greeter has no agent to resize it. A copy, not a
  # link: lightdm runs it as root and must not depend on a home directory.
  if [[ -d /etc/lightdm && -n "$_BLIB_DESKTOP_SRC" ]]; then
    { _blib_desktop_put 0755 /usr/local/libexec/dotgibson-display-mode <"$_BLIB_DESKTOP_SRC/i3/display-mode" &&
      printf '%s\n' '# written by dotfiles-core lib/desktop-lib.sh (linux-desktop/i3/display-mode)' \
        '[Seat:*]' 'display-setup-script=/usr/local/libexec/dotgibson-display-mode' |
      _blib_desktop_put 0644 /etc/lightdm/lightdm.conf.d/60-dotgibson-display.conf; } ||
      blib_note_fail "lightdm: could not install the display-setup script — the login screen stays at 1280x800"
  fi
  if ! command -v xrdp >/dev/null 2>&1 && [[ ! -x /usr/sbin/xrdp && ! -x /usr/local/sbin/xrdp ]]; then
    blib_note_fail "xrdp is not installed — the desktop works on the console, not over RDP"
    return 0
  fi
  # Debian's xrdp reads the snakeoil TLS key, which only ssl-cert can; without this the
  # client connects and then drops at the TLS handshake.
  if grep -q '^ssl-cert:' /etc/group && grep -q '^xrdp:' /etc/passwd; then
    _blib_priv usermod -aG ssl-cert xrdp >/dev/null 2>&1 || true
  fi
  conf="$(_blib_desktop_xrdp_dir)"
  _blib_desktop_xrdp_session "$conf"
  _blib_desktop_xrdp_ready "$conf"
  # On OpenRC and runit nothing pulls these in: the bar's lock and power menu need logind (elogind).
  # On FreeBSD the dbus service also writes the machine id that a session bus refuses to run without.
  if [[ -d /run/openrc || (! -d /run/systemd/system && -d /etc/runit/runsvdir) ]]; then _blib_desktop_service dbus elogind
  elif command -v sysrc >/dev/null 2>&1; then _blib_desktop_service dbus; fi
  _blib_desktop_service xrdp-sesman xrdp
  # Fedora and openSUSE run firewalld, which drops 3389 until told otherwise. Announced,
  # because it opens a port: --desktop means "reachable over RDP".
  if command -v firewall-cmd >/dev/null 2>&1 && _blib_priv firewall-cmd --state >/dev/null 2>&1 &&
    ! _blib_priv firewall-cmd --query-port=3389/tcp >/dev/null 2>&1; then
    if _blib_priv firewall-cmd --permanent --add-port=3389/tcp >/dev/null 2>&1 &&
      _blib_priv firewall-cmd --reload >/dev/null 2>&1; then
      blib_ok "firewalld: opened 3389/tcp for RDP"
    else
      blib_note_fail "firewalld: could not open 3389/tcp — RDP will time out"
    fi
  fi
  blib_ok "xrdp: an RDP login to this box opens i3 (the account needs a password)"
}
