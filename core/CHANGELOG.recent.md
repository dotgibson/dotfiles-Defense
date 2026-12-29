# Changelog — recent releases

GENERATED FILE — do not edit by hand. `scripts/gen-changelog-recent.sh` rewrites it
wholesale, `scripts/release.sh` runs that generator on every release, and
`scripts/audit-core.sh` §9e fails when this file is not byte-identical to a fresh
render. To fix a conflict or a stray edit, re-run the generator — never patch it.

The last 8 released sections of `CHANGELOG.md` (v7.24.0 … v7.19.0), vendored into every OS repo's
`core/` by `core.vendor` so `core whatsnew` can answer offline. The full changelog is
repo-meta and stays upstream:
[dotgibson/dotfiles-core/CHANGELOG.md](https://github.com/dotgibson/dotfiles-core/blob/main/CHANGELOG.md).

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

## [v7.20.1] - 2026-12-14

### Fixed

- **A fleet with no community-maintained repo no longer stops every release fan-out**
  (`.github/workflows/sync-fanout.yml`). The step that reads the `# community` markers from
  `scripts/os-repos.txt` ran `grep` under `set -euo pipefail`, and `grep` exits 1 when
  nothing matches: removing the last marker would have aborted the fan-out before a single
  repo was cloned, on every release. No match now means "no auto-merge repos"; only a real
  `grep` error (an unreadable list) still stops the step.

- **Making a pane or window on your own box mid-ssh no longer needs F12 first**
  (`tmux/tmux.conf`). Nested-tmux passthrough sends every key, C-a included, to the remote
  tmux, so a split beside the ssh meant fn+F12, split, and F12 again on the way back.
  While passthrough is on, C-b is now this tmux's prefix: `C-b |` / `C-b c` act here, the
  new pane drops passthrough by itself, and returning to the ssh pane restores it.
  `C-b C-b` sends a literal C-b through. C-a still goes to the remote box.

- **The v7.20.0 fan-out was refused by its own audit** (`scripts/gen-porting-matrix.sh`).
  dotfiles-Debian's Kali Mac-parity tier (dotgibson/dotfiles-Debian#108) now installs
  `gping`, `lnav`, `shellcheck`, `shfmt` and `git-absorb` from apt, but the package table
  still asserted each Kali cell as "available, not installed", so `gen-porting-matrix
  --check` failed and `sync-fanout` opened no PRs. The five cells are now derived (`=`).

## [v7.20.0] - 2026-12-13

### Added

- **Nested tmux over ssh: one bar, one prefix, a depth pill** (`tmux/scripts/tmux-nest.sh`).
  With tmux on every box, `ssh host` from a tmux pane used to mean two status bars and an
  outer tmux eating `C-a`; the workaround was to skip tmux over ssh, which threw away the
  live session a dropped link should leave behind. Now a zsh `ssh` wrapper puts the OUTER
  session in passthrough for the length of an interactive login (prefix None, key table
  `off`, status hidden) and restores it when ssh returns, Ctrl-C and dropped links included.
  **F12** toggles passthrough by hand, and moving to another pane or window re-syncs it. The
  inner bar grows a cyan `󰒋 host · L2` pill when it runs over ssh or more than one tmux layer
  deep; the count travels as `LC_DOTFILES_DEPTH` (new `SendEnv` in `ssh/config`, accepted by
  the stock `AcceptEnv LANG LC_*` on Debian/Ubuntu/Kali/macOS). Remote commands, `-N`/`-f`/
  `-T`/`-W`, non-ttys and shells outside tmux go straight to `command ssh`;
  `DOTFILES_TMUX_NEST=0` turns the automatic half off. OS layers that skip tmux over ssh
  (dotfiles-Debian, dotfiles-Windows) can drop that skip once this release lands.

### Fixed

- **Mouse scrolling and drag-to-copy in tmux** (`tmux/tmux.conf`, `tmux/tmux.reset.conf`).
  Nested-tmux passthrough swapped the session's key table for `off`, which held only F12,
  so while ssh'd out the mouse wheel and drag were dropped unless the far side asked for
  the mouse: an ssh to a box without tmux could not be scrolled back or selected at all.
  The `off` table now carries tmux's own wheel/drag/click defaults. Separately, dragging a
  selection now copies it to the system clipboard (through `clip`) on release and keeps
  it highlighted; before, the drag only selected and the copy needed a `y`.
- **Shell output vanishing from tmux scrollback** (`zsh/00-tools.zsh`). A full-screen
  program that dies without restoring the terminal leaves the pane on the alternate screen,
  and the shell carried on there: nothing written on the alternate screen enters tmux's
  history, and tmux 3.8's default wheel binding hands the wheel to an alternate-screen pane
  instead of entering copy mode, so the output could neither be scrolled nor recovered with
  `capture-pane`. Inside tmux, every prompt now switches the pane back to the main screen
  first (`?1047l`, a no-op on a healthy pane).
- **starship: the Kali dragon no longer touches the user name.** The glyph draws wider
  than its cell and swallowed the one space after it; `[os.symbols] Kali` now has two.

## [v7.19.0] - 2026-12-11

### Added

- **`make fleet-health`** (`scripts/fleet-health.sh`): one live table of every fleet repo
  (the vendoring fleet plus Core, Windows, htpx, dotfiles-nvim and dotfiles-web) with its
  release, vendored Core vs the latest Core release, the CI verdict on the head of `main`
  (every check run on that commit folded into passing / failing / pending), and its open
  PRs, open issues and stale issues (untouched for 30 days, `--stale-days N`). Reads
  everything from the GitHub API through `gh`, so it needs no cloned fleet and runs in a few
  seconds. Exits 1 when a repo is failing CI or behind Core. The terminal twin of
  dotfiles-web's `/status` board, which reads the same signals the same way.

### Changed

- **The editor moves to dotfiles-nvim v1.1.0** (`nvim.lock`, was v1.0.0). On Neovim 0.13,
  `<Esc>` also clears built-in multicursors, put text flashes like yanked text, and
  `scrolloffpad=1` holds the `scrolloff` margin at end of file; on every version, fzf-lua is
  the `vim.ui.select` provider (lazy-loaded, skipped when `fzf` is absent). Every 0.13 feature
  is version-gated, so the fleet floor stays Neovim 0.12. Also carries the editor gate's
  async-`:checkhealth` fix and no undo file for secret-bearing buffers
  ([dotfiles-nvim v1.1.0](https://github.com/dotgibson/dotfiles-nvim/releases/tag/v1.1.0)).

### Fixed

- **`verify-atuin-guard.sh` measures again on atuin 18.24.0 and later** (#1308, #1309).
  atuin 18.24.0 (upstream #4380) moved its default data dir to `~/.atuin/data`, falling back
  to `$XDG_DATA_HOME/atuin` only when that dir already exists. The detector's fresh sandbox
  had none, so the seed DB landed where the script never looked and every scheduled run of
  both premises reported `unmeasurable`. The sandbox now pre-creates the legacy data dir, and
  a seed that lands under `~/.atuin/data` anyway is named as such. `bench-atuin-daemon.sh`
  had the same hole (it would have skipped silently) and gets the same fix. The daemon socket
  default does not depend on the data dir, so `_core_atuin_daemon_guard` is unaffected.
