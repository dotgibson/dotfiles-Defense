# Changelog — recent releases

GENERATED FILE — do not edit by hand. `scripts/gen-changelog-recent.sh` rewrites it
wholesale, `scripts/release.sh` runs that generator on every release, and
`scripts/audit-core.sh` §9e fails when this file is not byte-identical to a fresh
render. To fix a conflict or a stray edit, re-run the generator — never patch it.

The last 8 released sections of `CHANGELOG.md` (v7.26.1 … v7.21.0), vendored into every OS repo's
`core/` by `core.vendor` so `core whatsnew` can answer offline. The full changelog is
repo-meta and stays upstream:
[dotgibson/dotfiles-core/CHANGELOG.md](https://github.com/dotgibson/dotfiles-core/blob/main/CHANGELOG.md).

## [v7.26.1] - 2026-12-31

### Added

- **Void Linux joins the fleet** (`scripts/os-repos.txt`). `dotfiles-Void` gets every Core
  release from now on, as a community-maintained repo, and has its own columns in
  `PORTING-MATRIX.md`.

### Changed

- **Git's file-system monitor is off by default** (`git/gitconfig`). It leaves one background
  process running for every repo that is touched, including each tmux, zsh and Neovim plugin: 74
  of them, about 389 MB, on a new Bazzite machine. For one big repo, turn it on there with
  `git config core.fsmonitor true`. Processes already running stop at the next restart.

- **The editor moves to dotfiles-nvim v1.1.2** (`nvim.lock`, was v1.1.1). On a new machine it
  installs its language servers, formatters and linters by itself again, and leaves out the ones
  that cannot install there. Opening a file whose linter is not installed no longer stops on an
  error
  ([dotfiles-nvim v1.1.2](https://github.com/dotgibson/dotfiles-nvim/releases/tag/v1.1.2)).

### Fixed

- **Typing is no longer garbled on a home-folder install** (`lib/home-lib.sh`). The zsh it
  downloads could not find its terminal descriptions, so it could not move the cursor and `pwd`
  showed as `pwdpw`. New installs are right, and an existing one is repaired by its next
  daily update or `./bootstrap.sh` run.
- **A home-folder install no longer tries `sudo` at every prompt.** The prompt's sudo marker did,
  and for someone who may not use sudo each try was an error in the system log. The marker is
  off there (`zsh/00-tools.zsh`).
- **`core-doctor` on a home-folder install stops listing nine tools as missing** that such an
  install never brings, and stops naming a package manager that is not yours to use, such as
  Bazzite's `brew`.
- **`--home-remove` names every folder it keeps**, including `~/.atuin`, where your shell history
  and its key can be.

## [v7.26.0] - 2026-12-31

### Added

- **Install everything inside your home folder, with no admin rights**
  (`./bootstrap.sh --home-only`, `lib/home-lib.sh`). For SteamOS, Bazzite and machines you do
  not administer. zsh, Neovim, tmux and about 40 command-line tools come from pinned,
  SHA-256-checked downloads (`lib/home-tools.tsv`, x86-64 and ARM), bash hands over to zsh, and
  nothing can ask for a password. What the system already has is left alone unless it is too
  old. The choice is remembered, so the daily update and later runs stay in the home folder,
  and a re-run upgrades the tools. `up` says the system updates itself there. An OS repo gets
  the flag with this release.
- **FreeBSD joins the fleet** (`scripts/os-repos.txt`). `dotfiles-FreeBSD` gets every Core
  release from now on, as a community-maintained repo, and has its own columns in
  `PORTING-MATRIX.md`.
- **The desktop works on FreeBSD** (`linux-desktop/`, `lib/desktop-lib.sh`). The bar reads CPU,
  memory, battery and network without `/proc` or `/sys`, `--desktop` turns on xrdp and the
  session bus through `rc.conf`, and the bar and the prompt show FreeBSD's logo. The wallpaper
  is FreeBSD's own, when `wallpapers-freebsd-kde` is installed. Shutting down from the power
  menu asks for your password in a terminal, unless your account may already do it. An OS repo
  gets the desktop once it declares its packages.
- **The desktop works on Void Linux** (`linux-desktop/`, `lib/desktop-lib.sh`). `--desktop`
  enables dbus, elogind and xrdp as runit services, and writes the two xrdp ones, because Void
  has no xrdp package. The bar shows Void's logo. Void ships no wallpaper, so its
  logo is drawn in the middle of the dark background; that needs `void-artwork` and
  `librsvg-utils`. An OS repo gets the desktop once it declares its packages.
- **Undo a home-folder install with one command** (`./bootstrap.sh --home-remove`). It removes
  the tools, links and daily job that `--home-only` set up, takes its block out of
  `~/.bashrc`, and puts back the files it had moved aside. Files you have changed, shell
  history and plugin data are kept and named. `--dry-run` lists everything first.

### Changed

- **The editor moves to dotfiles-nvim v1.1.1** (`nvim.lock`, was v1.1.0). Opening Neovim can
  no longer fill a small machine's memory while it builds the `gitcommit` parser. A box that
  cannot build parsers skips them instead of showing an error for each one, the `:` line stops
  erroring on openSUSE, Mason stops retrying tools it cannot install, and snippets with regex
  transforms work on FreeBSD
  ([dotfiles-nvim v1.1.1](https://github.com/dotgibson/dotfiles-nvim/releases/tag/v1.1.1)).

### Fixed

- **Restart and shut down work over RDP** (`linux-desktop/polybar/scripts/power-menu.sh`). When
  the system lets only someone at the machine itself shut it down, the bar's power menu did
  nothing for a person signed in over RDP. It now asks for your password in a terminal.
- **The terminal draws its symbols over RDP, whatever the system's language**
  (`lib/desktop-lib.sh`). With no language set, or one that is not installed, the prompt showed
  question marks in place of its icons. The desktop now falls back to `C.UTF-8`.
- **`maint-install` no longer says ✓ when nothing was scheduled** (`zsh/55-maint.zsh`). On a
  machine without `crontab` it printed `command not found: crontab`, then a ✓, and turned
  automatic updates on, but nothing ever ran. It now stops with an error, and does the same when
  crontab, systemd or launchd refuses the job.
- **Signing in to GitHub no longer blocks automatic updates** (`git/gitconfig`). `gh auth login`
  wrote its settings into `~/.gitconfig`, which is a link into the dotfiles checkout, and the
  daily job skips every release while the checkout has an edited file. Git now uses `gh`'s
  login for GitHub out of the box, so `gh` has nothing to write. A machine that already has the
  edit needs `git restore core/git/gitconfig` once, before it can take this release.
- **`up` works on Alpine again** (`zsh/60-update.zsh`). Alpine's setup makes `sudo` an alias for
  `doas`. `up` took the alias for the real program, so every upgrade stopped with
  `command not found: sudo`.
- **`up` works on FreeBSD** (`zsh/60-update.zsh`). It only looked for the Linux and macOS package
  managers, so it stopped with "no supported package manager found", and the daily "updates
  available" line never appeared.
- **`up` works on Void Linux** (`zsh/60-update.zsh`). It did not know Void's package manager,
  xbps, so it stopped with "no supported package manager found". The prompt also shows Void's
  logo.
- **`maint-install --auto` no longer ends in a red `pkttyagent` error** on a box without polkit,
  such as a plain Debian. The setup had worked; loginctl was looking for a password helper that
  root does not need.
- **The Linux drop-down terminal no longer fills the window behind it with dots**
  (`linux-desktop/i3/term`). The two shared one tmux session, so opening the drop-down shrank
  the big window to its size. The drop-down has its own session, `dropdown`, now.
- **tmux 3.2 starts without an `invalid option: cursor-style` error** (`tmux/tmux.conf`). The
  option arrived in tmux 3.3, and Enterprise Linux 9 ships 3.2a.
- **The daily run says so when a Neovim syntax parser does not build** (`maint/dotfiles-maint.sh`).
  It logged a ✓ and left new highlight rules on an old parser, which can make Neovim's `:` line
  print an error on every key.
- **The daily run no longer reports a failed tmux plugin on NixOS** (`maint/dotfiles-maint.sh`).
  Nix supplies tmux's plugin manager as a read-only copy, which it took for missing, so it
  tried to download itself and the step ended in ✗ every day. A real plugin failure is still
  reported.
- **The daily run repairs a half-installed Neovim syntax parser** (`maint/dotfiles-maint.sh`).
  Closing Neovim while one was still building left it without its version file, and that one
  gap stopped every parser from updating, every day.
- **The daily run no longer leaves compilers running after it ends** (`maint/dotfiles-maint.sh`).
  It closed Neovim while missing syntax parsers were still building, so they were never
  installed and every run started them again. One of them, `gitcommit`, makes gcc use memory
  without limit, enough to fill the swap of a 4 GB machine. The run waits for the builds now,
  stops any that take too long, and builds with a setting that avoids the runaway.
- **The tmux bar shows your IP address on FreeBSD** (`tmux/scripts/tmux-netinfo.sh`). The
  segment asked `ip` or macOS's `ipconfig`, so it stayed blank where only `ifconfig` exists.
  Bootstrap's by-hand hint for the login shell names FreeBSD's `pw` there too.
- **The daily run no longer waits ten minutes on tmux plugins on FreeBSD**
  (`maint/dotfiles-maint.sh`). FreeBSD's `timeout` also waits for anything the command leaves
  running, and the plugin steps leave a tmux server.

## [v7.25.0] - 2026-12-29

### Added

- **A box can keep itself up to date** (`maint-install --auto`, `maint/dotfiles-release.sh`).
  Every day it installs the newest published release of its dotfiles, if there is one, then
  runs the usual maintenance and upgrades system packages, whether or not there was a release.
  A release that stops the shell from starting is put back by itself; `maint-run --undo` puts
  one back by hand. Off by default. System packages stay manual where the OS repo does not
  allow unattended upgrades (Kali, Arch, Gentoo, Alpine, NixOS, openSUSE Tumbleweed and
  MicroOS). Where it does, `--auto` adds a sudo rule for exactly those upgrade commands. New
  packages in a release still need `./bootstrap.sh`, and the shell says so.
- **`PKG_UNATTENDED_ARGS`**, an optional capability: extra arguments for the unattended system
  upgrade, so Debian can tell dpkg to keep edited config files instead of stopping to ask.

### Fixed

- **The Linux lock screen hides the desktop** (`linux-desktop/picom/`). picom treated i3lock as
  an unfocused window and made it 5% see-through, so open windows and their text showed
  behind it. It is solid now, up to the corners of the screen.
- **The Linux drop-down terminal no longer uses the CPU while hidden** (`linux-desktop/i3/`).
  It started at login, and a Ghostty window hidden before it was ever shown keeps repainting:
  without a GPU, about half of what a visible terminal costs, all day. The first `alt-space`
  starts it now, so that one press takes a moment longer.
- **Ghostty's stars stand still on Linux** (`linux-desktop/ghostty/shaders/space.glsl`). They
  were meant to, but every redraw moved them to a new place, so they jumped while typing.
- **`maint-run` upgrades the tools Mason installed in Neovim** (`maint/mason-upgrade.lua`). It
  only refreshed Mason's catalogue, so language servers and formatters stayed at the version
  they were first installed at.

## [v7.24.0] - 2026-12-28

### Changed

- **Ghostty on the Linux desktop looks like the Mac's** (`linux-desktop/ghostty/`,
  `linux-desktop/picom/`, `linux-desktop/i3/config`). Its corners are the Mac's 18px instead
  of 9, and the ring keeps its width round the curve: Ghostty draws it (`ring.css`), because
  i3's is square and picom only trimmed its outside away. The Mac's star field is behind the
  text too, standing still, because moving it costs two CPU cores without a graphics card.
- **The Linux bar and windows sit where the Mac's do** (`linux-desktop/polybar/`,
  `linux-desktop/i3/`). Measured on a Mac screenshot: the bar's islands have 9px corners
  instead of half-round ends and start 10px from the sides, and a window stops 2px above the
  bottom of the screen.

### Fixed

- **The right end of the Linux bar is no longer cut off on a narrow screen**
  (`linux-desktop/i3/display-setup`). At 1280px, where a VM starts, the power button and the
  island's round end were past its edge. Below 1400px the clock now gives up the space it
  does not use, and the free-disk readout is left out.

## [v7.23.0] - 2026-12-28

### Added

- **The Linux desktop can show the dotgibson mark in the bar, and open Ghostty without a
  graphics card** (`linux-desktop/i3/display-setup`, `linux-desktop/i3/term`). `dotgibson` in
  `~/.config/dotfiles/desktop-logo` puts the mark, gradient ring included, where the distro's
  logo is; `ghostty` or `alacritty` in `~/.config/dotfiles/desktop-terminal` picks the terminal
  instead of the OpenGL check. Both are off by default; dotfiles-Debian's bootable image is
  what they are for.
- **`make test-vm` puts a release or a branch on a test VM** (`scripts/test-vm.sh`), for the
  distros nobody has a physical machine for. `try fedora v7.22.1` installs that release and
  its desktop, `--core <branch>` tests Core before it is released, `--reset` first rolls the
  Proxmox VM back to its `ready` snapshot, and `save` makes that snapshot. The VMs are listed
  in `~/.config/dotfiles/test-vms`, not in the repo, and a reset is refused unless Proxmox's
  own name for the VM id matches.
- **CI restarts itself when GitHub has no Mac free** (`.github/workflows/rerun-unassigned.yml`,
  `scripts/rerun-unassigned.sh`). `audit (macos-latest)` is a required check, and a shortage of
  Mac runners cancelled it before a step had run, which blocked the merge until someone
  restarted it by hand. Only that case is retried, up to eight attempts; a real failure, a
  timeout or a run a newer push replaced is left alone.
- **`keep [name]` starts or rejoins a tmux session that survives a dropped ssh connection**
  (`zsh/30-functions.zsh`). Run it on the server, before the long job. Closing it or detaching
  from it ends the login too. An ssh login says so in one line when a session is still running,
  and Tab after `keep` lists them.

### Changed

- **`PORTING-MATRIX.md` says Arch installs every tool `core-doctor` checks for.** Its
  `ouch`, `jnv`, `lnav`, `gping`, `hyperfine`, `watchexec`, `shellcheck`, `shfmt` and
  `git-absorb` cells are now read from `dotfiles-Arch`'s package list, and viddy, carapace
  and op are pinned downloads there instead of a `paru -S` hint.
- **During ssh, the tmux on your own machine stays in charge** (`tmux/tmux.conf`,
  `tmux/scripts/tmux-nest.sh`, `zsh/30-functions.zsh`). Its bar no longer disappears, `C-a` is
  always its prefix, so new panes and windows open locally, and the bar names the server the
  active pane is on. An ssh login is now a plain shell: no tmux starts there, so there is no
  session restore to wait for and one exit leaves. `DOTFILES_SSH_TMUX=1` in a server's
  `~/.zshenv` brings the auto-attach back there. A tmux inside another one (`keep`) uses `C-b`
  and shows its bar once it has a second window. This replaces v7.20's hand-over, which hid the
  local bar and gave up its keys for every ssh; `F12` still does that by hand, bar included.
- **`scripts/test-vm.sh` keeps the repo in `~/code/dotgibson/` on the VM**, as on the other
  machines, instead of the home folder.

### Fixed

- **`maint-run` no longer compiles ruby on Alpine.** A runtime the box builds from source
  (`ruby.compile = true`) is now left out of the daily upgrade, and the run says when an update
  is waiting. One ruby patch release had held it for 20 minutes with nothing on screen.
- **`maint-run` no longer installs runtimes you never asked for.** A bare `mise upgrade` installs
  every missing tool the config declares. The run now upgrades only what is already installed;
  `mise install` is still how you add one.
- **tmux older than 3.7 no longer opens with `unknown command: new-pane`**
  (`tmux/tmux.reset.conf`). The check for floating panes passed on every version.
- **The Linux bar's round ends come back after a checkout moves.** `polybar/launch.sh` skipped
  the font link whenever fontconfig still listed the font, and its cache goes on listing a link
  that is dead. It now checks where the link points.
- **Gentoo's desktop shows a Gentoo wallpaper** when `x11-themes/gentoo10-backgrounds` is
  installed, instead of the drawn one.
- **`bootstrap.sh` no longer asks for a password when sudo doesn't need one.** At a terminal it
  always ran `sudo -v`, which prompts if any matching rule wants a password, even beside a
  password-free one. On openSUSE that prompt is for root's password. It now asks only when sudo
  really needs an answer.

## [v7.22.1] - 2026-12-25

### Changed

- **The Linux desktop looks like the Mac's** (`linux-desktop/`, `lib/desktop-lib.sh`). The
  terminal font is now JetBrainsMono Nerd Font at the Mac's letter and line size. The configs
  had copied `CaskaydiaCove Nerd Font` from the Mac's Ghostty config, but the Mac never showed
  it: the name was in single quotes, which Ghostty keeps as part of the name, so it fell back
  to its built-in JetBrains Mono. `--desktop` installs both families (pinned,
  SHA-256-checked); the bar keeps CaskaydiaCove, as sketchybar does. Alacritty is as
  see-through as Ghostty (0.75), the focused window's right edge is blue instead of purple, and
  the bar's logo and workspace numbers are spaced as on the Mac.

## [v7.22.0] - 2026-12-25

### Added

- **The Linux desktop is Core's, so every distro can have it** (`linux-desktop/`,
  `lib/desktop-lib.sh`, `blib_main` in `lib/bootstrap-lib.sh`). i3, the three-island polybar,
  picom and Alacritty over RDP were built for Kali in dotfiles-Debian; the configs move here,
  with the bar's logo and the wallpaper picked per distro and the colours generated from
  `theme/palette.toml`. An OS repo turns it on by declaring `bootstrap_desktop()`, which
  installs its own package names: `./bootstrap.sh --desktop` then also installs the
  CaskaydiaCove Nerd Font (pinned, SHA-256-checked), enables xrdp on systemd or OpenRC, makes
  an RDP login open i3 where the distro's xrdp would not, opens 3389 in firewalld, and links
  the configs. For a distro that packages no xrdp (Arch, Gentoo), `blib_build_xrdp` builds it
  and its Xorg driver from pinned commits. It makes the TLS certificate a package left out, and
  reports an xrdp that has no X server to start. A distro that ships no wallpaper gets one
  drawn from the palette, and one whose Xfce panel has no layout of its own gets a single menu
  bar, shown when the pointer touches the top edge. Without the hook the flag is unknown, exactly
  as before, and a headless box is untouched.

## [v7.21.0] - 2026-12-21

### Added

- **Core tools without compiling, on any Linux distro** (`lib/tool-assets.tsv`,
  `blib_install_tool_assets` in `lib/bootstrap-lib.sh`). yazi, viddy, ouch, jnv, ast-grep,
  hyperfine, watchexec and jj are probed by Core but not packaged everywhere: Kali has none
  of them, Fedora and Gentoo only hyperfine. An OS repo can now call
  `blib_install_tool_assets` after its own package install, and each tool that is still
  missing is fetched as a pinned release binary, checked against its SHA-256 and copied to
  `~/.local/bin`. A tool already on PATH is skipped, so the package manager always wins. A
  checksum mismatch installs nothing. x86_64 and aarch64 are pinned; a glibc-only build is
  skipped on a musl box. `DOTFILES_TOOL_ASSETS=0` turns it off, and
  `make update-tool-assets` refreshes the hashes after a version bump.
- **Ansible in the global mise tools** (`mise/config.toml`). `ansible = "latest"` installs the
  full community package into its own venv, so `ansible-playbook`, `ansible-galaxy` and
  `ansible-vault` are on PATH after `mise install`. It uses mise's registry short name on
  purpose: that entry exposes the ansible-core commands, which an explicit `pipx:ansible`
  would not. Installs through uv, which every OS layer already ships. A new box gets it from
  bootstrap. An already-provisioned box keeps its own `~/.config/mise/config.toml` (a copy,
  never overwritten; bootstrap only reports the drift), so run `mise use -g ansible` there.

### Fixed

- **lazygit no longer edits the vendored `core/` copy on first launch.** lazygit 0.66+
  migrates the deprecated `gui.branchColors` key and writes `~/.config/lazygit/config.yml`
  back — a symlink into `core/lazygit/config.yml` — so a box read as **TAMPERED** and its
  next sync stalled. The branch colours now sit at `gui.theme.branchColorPatterns`, the
  form lazygit itself writes, so there is nothing left for it to migrate. lazygit older
  than 0.66 ignores that key and simply shows `main`/`master` uncoloured.

### Changed

- **The atuin daemon guard version-gates itself off on atuin ≥ 18.28.0** (`zsh/00-tools.zsh`,
  `zsh/30-functions.zsh`, `atuin/config.toml`). The guard works around atuin silently
  discarding history when the daemon is enabled but unreachable — a premise the
  atuin-guard-verify dispatch measured GONE at 18.28.0 (dotgibson/dotfiles-core#1326): atuin
  now writes the row locally and warns on stderr. On an atuin at or above the fix the guard
  reads the version once (cached), unhooks, and leaves the daemon setting untouched, since its
  degrade (`ATUIN_DAEMON__ENABLED=false`) would otherwise delete the autostart launcher Alpine
  and macOS depend on. Below 18.28.0 it behaves exactly as before; the 18.24–18.27 gap is
  unmeasured, so the gate is conservative and keeps the guard active there. `core-doctor`
  reports the stood-down state and version. The anchor recording the last version the discard
  premise HELD at (18.23.0) is unchanged; a new boundary (`_CORE_ATUIN_DISCARD_FIXED_AT`) drives
  the gate.
- **Core releases have a weekly ceiling and four out-of-band triggers**
  (`RELEASE-STRATEGY.md` §2). Routine content batches into at most one release a week,
  cut after Monday's freshness PR; a security fix, a regression on a real box, a dead
  fan-out or a sync PR held red by a Core defect ships the same day as a patch. Changes
  that vendor nothing out never justify a release on their own. A new subsection says how
  a release reaches the two upkeep tiers: four hand-merged repos behind the canary, six
  community repos that auto-merge and are not, and `dotfiles-Windows` in neither. The
  stale "every 1–2 days" measurement is replaced with the pace the tags actually show.
- **Community-maintained repos take Core releases by auto-merge** (`sync-fanout.yml`,
  `scripts/os-repos.txt`). A trailing `# community` marker in the fleet list now marks
  dotfiles-Arch, -Fedora, -NixOS, -Alpine, -Gentoo and -openSUSE. Their sync PR is set to
  auto-merge (squash) and lands once that repo's required checks pass; MacBook, Debian and
  the role repos still merge by hand, canary first. Every reader of the list now strips a
  trailing comment with the whitespace before it, and `freshness.yml`'s clone loop, which
  only skipped whole-line comments, strips trailing ones too.
