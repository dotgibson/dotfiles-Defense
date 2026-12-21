# Changelog — recent releases

GENERATED FILE — do not edit by hand. `scripts/gen-changelog-recent.sh` rewrites it
wholesale, `scripts/release.sh` runs that generator on every release, and
`scripts/audit-core.sh` §9e fails when this file is not byte-identical to a fresh
render. To fix a conflict or a stray edit, re-run the generator — never patch it.

The last 8 released sections of `CHANGELOG.md` (v7.21.0 … v7.16.0), vendored into every OS repo's
`core/` by `core.vendor` so `core whatsnew` can answer offline. The full changelog is
repo-meta and stays upstream:
[dotgibson/dotfiles-core/CHANGELOG.md](https://github.com/dotgibson/dotfiles-core/blob/main/CHANGELOG.md).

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

## [v7.18.1] - 2026-12-10

### Fixed

- **tmux status pills are evenly placed.** Every pill is separated by exactly one space and
  sits flush to the bar's edges (the right island had stacked a 4-cell gap before the OS
  segment). The session pill now leads with a state icon (console, prefix, copy mode)
  instead of reserving two blank cells after the name. Tabs use `absolute-centre`, and
  `window-status(-current)-style` is pinned to `default` so a stray `underscore` cannot
  pull the tab's underline a cell off centre. OS repos should append segments to
  `status-right` as `" #(script)"`, with a leading space only.

## [v7.18.0] - 2026-12-05

### Added

- **`claude-routines-call.yml` runs a caller's own routines.** Any `routine:` other than
  `os-package-availability` now runs the caller's `.claude/commands/<routine>.md`, with
  `issue-title`, and optional `fetch-depth`, `siblings` (repos cloned beside it, or
  `@<manifest>`) and `verify-script` inputs. `--allowedTools` is read from the routine's
  own `allowed-tools:` frontmatter rather than restated in YAML, and the CLI version comes
  from `scripts/tool-versions.env`. This lets Offense, Defense, Windows, web and htpx drop
  their bespoke 120–270-line `claude-routines.yml` for a short caller once it ships. `distro`
  is now optional, required only by `os-package-availability`.

- **`CLAUDE.fleet.md`: the agent rules every repo shares, authored once.** Nine OS and
  Role repos each carried the same ~20 lines in their `CLAUDE.md` — the layer model, the
  read-only `core/` rule and the `read-tree` sync mechanism — and the copies had started
  to drift. The file rides in `core/` as a `core.vendor` entry, so each repo can replace
  its copy with one `@core/CLAUDE.fleet.md` import once this release fans out. It lives
  in Core rather than `dotgibson/.github` because an `@` import only resolves to a file
  on disk, and `core/` is the one place every consumer already has.

### Changed

- **`atuin-guard-verify.yml` measures again, but only when atuin ships a release.** It was
  made dispatch-only in #687 because the weekly answer never changed, which left nothing
  re-checking the premise behind the atuin daemon guard: atuin is the one tool the fleet
  does not pin. A weekly `gate` job now compares upstream's latest release with the
  `CORE_ATUIN_*_VERIFIED_AGAINST` anchors in `zsh/00-tools.zsh` and runs the measurement
  only when upstream is newer. A dispatch still measures unconditionally.

- **`CLAUDE.fleet.md` carries the no-attribution rule for every repo.** dotfiles-web,
  dotfiles-Fedora and dotfiles-Debian each forbade co-author trailers, PR footers and
  tool-named branches in their own `CLAUDE.md`, while Core and the rest did not say. The
  rule is now fleet policy, authored once, so it reaches every repo with the next fan-out.

- **`GITHUB-APP-AUTH.md` names dotfiles-Windows' `vendor-sync.yml`.** The three Windows sync
  bots became one matrix workflow (dotgibson/dotfiles-Windows#304), which also carries the
  fail-when-no-App-token step. The doc also listed dotfiles-web's `fleet-sync.yml` as falling
  back silently, which it no longer does; every self-PR bot in the fleet now carries the step.

- **`CHANGELOG.md` keeps `v6.0.0` and newer; `v5.5.0` and older moved to
  `docs/archive/CHANGELOG-v5-and-older.md`.** The file had passed 16,000 lines, two thirds of
  it releases nothing reads: `CHANGELOG.recent.md`, the release tooling and the site's
  version switcher all take only the newest sections. The old entries are moved unedited.

- **The five closed design records moved to `docs/archive/`.** `V5-PROPOSAL.md`,
  `V8-PROPOSAL.md`, `NON-MUTABLE-HOST-PROPOSAL.md`, `NVIM-SPLIT-PROPOSAL.md` and
  `GITHUB-APP-MIGRATION.md` each already opened with a "closed record" status line, but
  sat beside the live docs at the repo root, where they were read as current. Content is
  unchanged; every in-repo citation now names the new path, and `docs/` joins the audit's
  `META_PREFIXES` so a future archived record needs no allowlist edit. Comment-only
  changes ride along in vendored files.

### Removed

- **The non-mutable-host research apparatus.** `research-nonmutable.yml`,
  `research-nonmutable-vm.yml`, the `scripts/research/nonmutable-*.sh` probes, the R2
  prototype declarations and the R4 patches answered R1–R6 once; the findings shipped in
  `v7.6.0`–`v7.9.0` and are recorded in `docs/archive/NON-MUTABLE-HOST-PROPOSAL.md` §5.
  Both workflows were `workflow_dispatch`-only and nothing ran them. About 3,200 lines go;
  git history keeps them. The suite's check that the three prototypes still validate goes
  with them, since their real successors are linted in their own repos, and
  `modern-baseline.yml` rule 8's runner-job count drops from 59 to 52.

## [v7.17.0] - 2026-12-03

### Added

- **`modern-baseline.yml` rule 11: an explicit `cache-mode: write` or `write-only` is banned.**
  GitHub's cache-mode setting (GA 2026-09-10) defaults low-trust triggers to `read`, and a
  reusable workflow may request `write` even when its caller's trigger defaults to `read` —
  the fleet's shape exactly, since the OS repos call Core's `*-call.yml` at a moving `@vN`
  tag, so one line in a callee could widen cache access for every caller. `write` is a no-op
  on a trusted trigger and a widening on a low-trust one, `write-only` still saves, so neither
  has a use; `read`/`none` still narrow. `check-modern.sh` reads the value the way rules 5b
  and 9 do (anchored to the key, value bare or quoted, a trailing comment tolerated) and
  also takes the key itself quoted (`"cache-mode": write` is the same declaration to the
  runner — a review catch), workflows only, and it never requires the key, so the pinned
  actionlint — which does not know `cache-mode` yet — is untouched. Free on arrival: 0
  occurrences in the fleet (#1253).

### Fixed

- **A self-PR bot that cannot mint the fleet App token now fails instead of quietly
  opening a PR that never runs CI.** `freshness.yml`'s two PR-opening jobs fall back to
  `GITHUB_TOKEN` when the mint is skipped or fails, and GitHub starts no workflow for a PR
  that token opens — so the run stayed green while the PR sat `BLOCKED` waiting on required
  contexts that would never arrive (dotgibson/dotfiles-Windows#265, dotgibson/dotfiles-nvim#16).
  Each job now ends with a step that reds the run when no token was minted, after the PR
  step, so the PR still opens and `notify-failure` files the red run as an issue. It says
  which half was missing: the org secret or variable not shared with the repo, or the App
  not installed on it. `dotfiles-nvim` is registered as the fourth `EXTRA_REPOS` self-PR
  install in `scripts/fleet-app-scope.sh` and `GITHUB-APP-AUTH.md` — its `freshness.yml`
  has minted since #1123 and was never on the list — and the doc records the registration
  no register here can see: `FLEET_APP_PRIVATE_KEY` must be shared with every self-PR repo.

- **Tools installed with `mise use -g` are wired on a fresh shell.** Band-00 detection ran
  before `mise activate` put a mise tool's install dir on PATH, so every one came up with no
  `HAVE_*` flag, alias or init, and core-doctor's "not wired" block could only name per-tool,
  per-version dirs that `mise activate` rewrites on each `cd` — a fix that did not exist. The
  shims dir (`${MISE_DATA_DIR:-${XDG_DATA_HOME:-~/.local/share}/mise}/shims`) is the one fixed
  path mise keeps, one entry per installed tool, so it joins the bindir list in
  `zsh/00-tools.zsh` and its mirror `blib_user_bindirs_on_path` — first in the list, hence
  LAST in PATH order: `mise activate` still puts the real install dirs ahead of it, so which
  binary runs is unchanged. One more `-d` stat, no fork. A test pins the flag and the order.
  A shim is not the binary, though (a review catch): mise does not rewrite it when the tool
  it fronts is upgraded, so `_cache_eval` and `_cache_completion` keyed on its mtime would
  have served a stale init — or a negative cache — forever. Behind a shim they now key on
  `<mise data>/installs/<tool>`, whose mtime moves whenever a version is installed or
  removed; two tests pin the upgrade and the negative-cache reopening (#1257).
- **`fleet-gate-delta.sh` no longer judges a head that could not see a sibling when that head
  also carries a ✗.** The refusal keyed on `audit FAILED (--require-siblings`, which
  `audit-core.sh` prints only when nothing else failed — so a red `main` plus a failed sibling
  clone (the very case the delta exists for) skipped that sibling's gates in both runs and
  passed as judged. It now keys on the summary line the audit prints whenever any sibling
  was missing, inside `--compare`, where the suite drives it (two new cases); the red output
  also says that a reworded gate message reads as a new failure. `fleet-protection.sh`'s
  `policies=` column cites the documented endpoint it reads (#1254).
- **`make bench` reads hyperfine 2.0's export and measures the same thing on 1.x and 2.x.**
  2.0 (2026-10-07) moved `results[0].mean` under `summary.time_wall_clock` (schema 2), so
  every box already on it — Arch, Homebrew — failed closed with "could not parse hyperfine
  JSON"; the reader now takes either shape, and the stub exports both. 2.0 also stopped
  wrapping the command in `sh -c`, so `-N` is passed explicitly and a 1.x box no longer
  measures the shell's own fork into Core's startup (#1250).
- **`mise/config.toml` sets `idiomatic_version_file_enable_tools = ["node", "python", "ruby"]`.**
  The `legacy_version_file = true` line it replaces has not existed as a setting since mise
  2025.10: idiomatic files (`.nvmrc`, `.python-version`, `.ruby-version`) are off by default
  and opt-in per tool, so the comment's promise that repos "just work" was not being kept
  (#1250).
- **`fleet-vocabulary.sh` runs under mawk, Debian's and Ubuntu's default awk.** Its
  Makefile walker used `t` both as a function-local scalar and as a global array, which mawk
  refuses at parse time ("illegal reference to local variable t") — 130 behavioural cases
  red on any such box, invisible on CI's gawk and on the busybox and BSD lanes. The array is
  renamed.
- **`PORTING-MATRIX.md` footnote ¹⁶ says which viddy Leap 16.x ships.** Tumbleweed's
  `repo-oss` carries the Rust 1.3.1 line; Leap 16.0/16.1 carry the pre-rewrite Go 0.4.0, the
  same build ¹⁶ already describes for Alpine, and ¹⁸'s Leap entry now says so too. No cell
  changes; viddy stays a deliberate decline on openSUSE (#1260).
- **`PORTING-MATRIX.md` catches up with dotgibson/dotfiles-openSUSE#229 and the Kali lane
  move.** openSUSE now installs `jnv` (cargo), `gping`, `lnav` (Tumbleweed), `watchexec`,
  `git-absorb` and `ast-grep`, which footnotes ¹¹, ¹⁷, ¹⁹, ²¹, ²⁴, ²⁵ and ²⁶ had not been told
  (their counts and exception lists contradicted the generated table and ²¹ itself); ²⁷ no
  longer tells openSUSE to port a carapace block it has ported; ³² no longer calls Kali the
  single direnv gap now that `dotfiles-Debian` installs it for all three targets; the intro
  no longer credits the Kali column to Offense, and the repo-status note no longer calls
  Offense a Debian-family repo or Debian's floor "the only version-floor gate"; the
  "Transcribed from" sentence about headers no file carries any more is gone (#1251).

### Changed

- **CI tool pins: Claude Code CLI 2.1.285 → 2.1.300, Neovim 0.12.5 → 0.12.6** (its
  `NVIM_SHA256` refreshed through `make update-tool-checksums`). Both routine: no `# held:`
  comment, no security note in either release line (#1252).
- **`zsh-syntax-highlighting` pin roll `0bfcb582e71d` → `e6683f20e5c3` (#1267), recorded
  late.** The freshness bot landed it and it shipped in v7.15.1 without an entry; the
  upstream compare is one commit, +6/−1 in `highlighters/main/main-highlighter.zsh`, which
  stops the path highlighter looping forever when `$PWD` has been deleted (upstream #819).
  Plugin code this time, not docs — recorded here so the next host that pulls it knows what
  moved (#1254).
- **`.claude/tool-decisions.md` carries the 2026-10-06 and 2026-10-13 tool-scout outcomes**
  that the routine could not write itself: `jaq`, `scc`, `mise bootstrap`/`dotfile_groups`,
  mise background global-tool updates and mise dotfiles management declined, and delta as
  lazygit's diff pager (lazygit 0.66 + delta 0.20) on watch until both floors reach every
  lane (#1250).
- **Prose counts, corrected:** the fan-out is ten repos, not nine (`ci.yml`, `common.sh`,
  `22-ci-classify.sh`); `CLAUDE.md` says ~1,500 footnote lines and the doc-consistency agent
  40 footnotes; `core.manifest`'s layer summary names every layer it lists (#1251).

### Removed

- **The temporary `ubuntu-26.04` audit leg is gone.** `ubuntu-latest` now resolves to Ubuntu
  26.04 (the `audit (ubuntu-latest)` job of `main`'s 2026-12-01 `ci.yml` run reports 26.04.1
  LTS), so the extra leg only duplicated the required one. `ci.yml`'s audit matrix is back to
  `ubuntu-latest` and `macos-latest`, and `.github/actionlint.yaml` is deleted, since the
  `ubuntu-26.04` label was its only entry. The luacheck cache key keeps `matrix.os`, so the
  cache is not busted for nothing (#1201).

## [v7.16.0] - 2026-10-14

### Added

- **`sync-core.sh` refuses to vendor an unreleased commit.** `make sync` defaults to `main`,
  so an ad-hoc run put one repo on a `main` tip no release pointed at (dotgibson/dotfiles-Arch#203,
  stamped `v7.14.0-11-g200ebaa`, 32 minutes before v7.15.0 was tagged): unreleased behaviour
  landed in one repo ahead of the fleet, `core.version` understated what `core/` carried, and
  fleet-drift flagged it the next morning. The sync now classifies the resolved commit by the
  same alias-proof `git describe` it already stamps into `core.lock` and exits 1 unless the
  commit sits exactly at a `vX.Y.Z` tag. A tagless (greenfield) Core still syncs; a checkout
  that lacks the commit or its tags is told to fetch rather than called unreleased. The fan-out
  is unaffected (it passes the released SHA). `SYNC_ALLOW_UNRELEASED=1` is the explicit,
  logged override. `--dry-run` refuses too, so a rehearsal says what the real run would.
