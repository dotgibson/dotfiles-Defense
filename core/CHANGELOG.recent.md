# Changelog — recent releases

GENERATED FILE — do not edit by hand. `scripts/gen-changelog-recent.sh` rewrites it
wholesale, `scripts/release.sh` runs that generator on every release, and
`scripts/audit-core.sh` §9e fails when this file is not byte-identical to a fresh
render. To fix a conflict or a stray edit, re-run the generator — never patch it.

The last 8 released sections of `CHANGELOG.md` (v7.18.0 … v7.12.0), vendored into every OS repo's
`core/` by `core.vendor` so `core whatsnew` can answer offline. The full changelog is
repo-meta and stays upstream:
[dotgibson/dotfiles-core/CHANGELOG.md](https://github.com/dotgibson/dotfiles-core/blob/main/CHANGELOG.md).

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

## [v7.15.1] - 2026-10-14

### Fixed

- **`PORTING-MATRIX.md` footnote ¹² no longer says `1password-cli` has no `::gentoo` atom.**
  The main tree carries `app-admin/op-cli-bin` (2.23.0, `~amd64 ~arm64`), a twin of GURU's
  `app-misc/1password-cli` (2.39.0, also `~arch`). GURU stays the route because it is newer,
  so ¹² now names the twin and says why it is not added, and ¹³ points at ¹². No cell changes;
  dotfiles-Gentoo's package list, bootstrap and keywords are untouched (dotgibson/dotfiles-Gentoo#214).
- **`PORTING-MATRIX.md` no longer says a privileged Gentoo bootstrap installs no gum.**
  dotgibson/dotfiles-Gentoo#218 adds `charm.land/gum/v2` to that path's go-install block,
  because gum has no ebuild and `gentoo/mise-tools.toml` covers only `--user`. Footnote ³⁰
  now names both providers. Footnote ³¹'s module-path table gains a `gum` row (six of eight
  rows now need more than the repo URL), and its "go-installed by no `bootstrap.sh`" line
  now names dotfiles-Gentoo. No cell changes.

## [v7.15.0] - 2026-10-11

### Security

- **GitHub now refuses a tag-pinned action in every Core-vendoring repo, and
  `make fleet-protection` goes red if one stops.** `sha_pinning_required` was on in only
  `dotfiles-core` and `dotfiles-MacBook`. It is now on in all eleven repos the script
  audits, which makes GitHub enforce rule 3 of the CI floor server-side: on sibling repos'
  own workflows, and on anything that reaches `main` without the text gate. The moving
  major survives. GitHub exempts reusable workflows ("can still be referenced by tag"), and
  a re-run of `dotfiles-Alpine`'s `lint-call.yml@v7` passed under enforcement. The new
  `--require-sha-pin` mode turns it on idempotently, keeps each repo's `allowed_actions`,
  and re-reads the server before it reports success. The admin report now fails a repo
  whose setting is off or cannot be read. It also reports `allowed_actions` and the count
  of Actions execution-protection policies, without gating either. CI's `--rulesets-only`
  run still skips the block, because it has no repo admin. Composite actions are not
  exempt, so `dotfiles-nvim` first SHA-pinned its `setup-core-tools@v7` references
  (dotgibson/dotfiles-nvim#9) and then turned the setting on too (#1226).

### Added

- **`TOOLS_OPTIN=none` says "nothing is opt-in".** A repo that installs every tool
  `core-doctor` probes had no way to declare it. An empty `TOOLS_OPTIN` means "not declared"
  and falls back to the default opt-in list, so on such a box a failed install of `lnav`,
  `ouch`, `jnv` and the rest rendered `·` instead of `✗`. `none`, alone, is now the explicit
  empty set: `_core_doctor_optin` treats every probed tool as expected, in the render and in
  `--json`. `check-capabilities.sh` accepts it and refuses `none` mixed with tool names. Empty
  keeps its meaning. A Core that predates this reads `none` as a list naming one nonexistent
  tool, which gives the same answer, so a repo can declare it before every box has upgraded.
  `dotfiles-Fedora` is the first user.

- **A Core PR is checked against the real sibling repos before it merges.** The new
  `fleet-gates` job in `ci.yml` clones the fleet beside Core and runs the audit's fleet-wide
  gates (§5f, §9m-§9p, theme and desktop-parity drift) that every other leg skips because it
  checks out Core alone. That gap let #1210 merge green and then refuse the v7.14.0 fan-out
  on dotfiles-Debian's stale `TOOLS_OPTIN` (#1239). The job is meant to be a required check,
  so it judges a delta: `scripts/fleet-gate-delta.sh` audits the PR's base and head against
  the same clones and fails only on a failure the PR adds. A sibling that drifts on its own
  therefore cannot block unrelated Core PRs. A failure already on `main` is a warning. A red
  means the sibling fix lands first, which is the fleet ratchets' existing order. The job holds
  no token, because the gates run sibling code (#1240).

### Changed

- **`PORTING-MATRIX.md` catches up with dotgibson/dotfiles-openSUSE#229.** openSUSE's
  `install/packages.txt` now lists Core's opt-in set: `hyperfine`, `ShellCheck`, `shfmt`,
  `lnav`, `git-absorb`, `gping`, `watchexec` and `python3-uv`; `jnv` comes from a
  `bootstrap.sh` cargo build. `lnav` installs on Tumbleweed only: Leap 16.0/16.1 do not ship
  it, so zypper skips it there and Leap's `TOOLS_OPTIN` keeps it opt-in. Each of the eight openSUSE cells in `gen-porting-matrix.sh` is now
  derived (`=`). Before that, `gen-porting-matrix.sh --check` exited 2 against the live fleet,
  which also hid every other drift check. The `uv` cell drops its ²¹ mark. That was openSUSE's
  last cell-level mark, so the `TOOLS_OPTIN` gate no longer demands that openSUSE list Core's
  whole opt-in set. Footnote ²¹'s coverage table gives openSUSE its own column and counts four
  repos whose `bootstrap.sh` installs from the family. Footnote ³⁰ no longer says openSUSE skips
  `uv`. The `TOOLS_OPTIN` gate's tests read the real matrix and keyed on that `uv` cell, so they
  now use Gentoo's column, whose `jj` and `ast-grep` marks also exercise the alias path.

- **`PORTING-MATRIX.md` now records that Arch installs `jujutsu`, `difftastic` and
  `ast-grep`.** dotgibson/dotfiles-Arch#201 adds all three to Arch's `install/packages.txt`.
  dotfiles-Arch declares no `TOOLS_OPTIN`, so `core-doctor` falls back to
  `_CORE_DOCTOR_OPTIN`, which lists none of them, and showed a ✗ on every fresh Arch box.
  Arch's three cells in `gen-porting-matrix.sh` are now derived (`=`), not asserted; the
  rendered table is unchanged. Footnote ⁸ no longer says Arch lists `jj` "only as a
  commented opt-in" (#1262).

- **`PORTING-MATRIX.md` footnote ²¹ now counts Fedora among the repos that install this
  family.** dotgibson/dotfiles-Fedora#209 puts `hyperfine`, `ShellCheck`, `shfmt`, `lnav` and
  `git-absorb` in Fedora's `install/packages.txt`. Its `bootstrap.sh` cargo-builds `ouch`,
  `gping` and `watchexec`. The footnote said "two repos' `bootstrap.sh`" and "the other seven
  repos", and its table grouped Fedora with the detect-only repos. The table now has its own
  Fedora column, the counts read three and six, and new notes cover two Fedora specifics:
  `ouch` is built without `unrar`/`bzip3`, and Fedora has no `--no-extras` to decline these
  tools. Footnotes ⁸ (`jj`), ¹¹ (`ast-grep`), ¹⁷ (`jnv`), ¹⁹ (`gping`), ²⁴ (`lnav`),
  ²⁵ (`watchexec`), ²⁶ (`git-absorb`) and ³⁰ (`uv`) made the same per-repo claims and now name
  Fedora too. ³⁰ also records that `mise exec go@latest` no longer downloads Go under Core's
  `auto_install = false`, so the five bootstraps that use it (Arch, openSUSE, Alpine, Gentoo,
  Fedora) need `mise install go@latest` first. The ²¹ notes and the `_CORE_DOCTOR_OPTIN`
  comment in `zsh/30-functions.zsh` say how `core-doctor` classifies these rows on Fedora:
  it declares `TOOLS_OPTIN=none` (dotgibson/dotfiles-Fedora#212), the empty-set form added
  in this release, so a failed install there shows `✗`, not `·`.
- **`/release-readiness` actually checks the editor pin.** The scheduled job allows
  `./scripts/check-nvim-freshness.sh` as a literal command, but the routine only named the
  script loosely. The first run (#1245) ran neither form: it reached for `gh release list`, was
  refused, and reported a current `nvim.lock` as unverified. Step 4 now lists the three
  fleet-state commands exactly as the job grants them, says no other tool is needed for the
  editor row, and spells out the exit codes. Exit 0 with `✓` means current, exit 0 with a
  SKIP means unverified, exit 2 means behind, and exit 1 means the lock is broken.
- **`/release-readiness` checks the fleet-wide gates against the sibling repos before a
  tag.** A Core PR's CI checks out Core alone, so every gate that reads a sibling (§9m-§9p,
  theme and desktop-parity drift) skips there. Until now the first run that could see a
  sibling break was `sync-fanout`'s pre-fan-out audit, after the tag was cut. That is how
  #1210's correct Kali matrix cells merged green and then redded the v7.14.0 fan-out on
  dotfiles-Debian's stale `TOOLS_OPTIN` (#1239). The weekly job now checks Core out beside
  the fleet and runs `audit-core.sh --scope none` before the routine, with both tokens
  withheld from that step because the gates run sibling code. Any `✗` there is a HOLD, and
  a gate that could not see its sibling is reported as unverified, not as a pass. This is
  the fallback half of #1240. The PR-time half is the `fleet-gates` job (#1243, under
  Added), which closed #1240.
- **`RELEASE-STRATEGY.md` no longer lists making `audit-arch` and `audit-alpine` required
  checks as future work.** The `main` ruleset already requires both, alongside the Ubuntu and
  macOS audit legs, and it binds admins too. The "Still worth doing" item still pointed at the
  classic branch-protection settings page that the fleet retired. The CI bullet now says what
  the ruleset enforces.

### Fixed

- **Three Arch version stamps in `PORTING-MATRIX.md` had fallen behind `extra`.** Re-checked
  2026-10-11 against `archlinux.org`:
  - Footnote ²⁵'s Arch/Homebrew `watchexec` bullet goes from 2.7.3 (`2.7.3-1`) to **2.8.0**
    (`2.8.0-1`). `formulae.brew.sh` also has 2.8.0, so the two moved together again and the
    shared bullet stays shared.
  - Footnote ³²'s Arch `direnv` stamp goes from 2.37.1-1 to **2.38.2-1**.
  - The Arch `neovim` row in `scripts/fleet-package-versions.tsv` goes from 0.12.5 to
    **0.12.6**. The rendered table is regenerated with `gen-porting-matrix.sh --local`; it is
    still above the ≥ 0.12.0 floor.

  None of these changes a package name or a cell. Surfaced by `/os-package-availability arch`
  (dotgibson/dotfiles-Arch#197). The AUR names that report could not reach (`carapace-bin`,
  `sesh-bin`, `1password-cli`, `viddy`) were checked separately through the AUR RPC, and all
  four still resolve.

## [v7.14.0] - 2026-09-29

### Security

- **The CI floor bans the `pull_request_target` trigger.** It runs a fork's pull request in
  the base repo's context, with its secrets and a write-capable token, which is the
  precondition for a "pwn request". GitHub starts blocking it by default on 2026-11-02 for
  repos on the default policy, and rule 10 of `scripts/modern-baseline.yml` makes that
  permanent whatever a policy later allows. `check-modern.sh` reads the `on:` block itself:
  the scalar, flow and block forms, quoted or bare, and first-level entries only. A comment,
  a branch filter or an `env:` value that names the trigger does not fire. That is why it is
  not a `banned_patterns` entry, which would red the baseline's own rule 1 rationale. It was
  free to add: no repo in the org declared the trigger on its default branch (#1215).
- **The `pull_request_target` ban now reaches every repo that calls `lint-call.yml@v7`.**
  The reusable workflow's `actionlint` job gains a step that runs `check-modern.sh
  --banned-triggers caller`: rule 10 alone, from the Core checkout, over the caller's own
  workflows, including ones not yet committed. It blocks from the start, because every
  caller was measured clean first. Rule 10's walker is now one function that both the
  floor and the new mode call, so the fleet check cannot drift from Core's. A caller that
  pins the workflow to a SHA newer than the `v7` tag gets a warning, not a false red.
  `dotfiles-Windows`, `dotfiles-web` and `htpx` do not call `lint-call.yml`, so they are
  not covered yet. All three are clean today (#1215).

### Fixed

- **The openSUSE Tumbleweed `tree-sitter-cli` row moves to 0.27.0.** Tumbleweed's `tree-sitter`
  went 0.26.8 → 0.27.0 (checked 2026-09-29; 0.26.8 has left the index), and both Leap 16.x
  lanes stay at 0.26.8. All three still clear the ≥ 0.26.1 floor. Footnote ⁵ also named the
  split-off library `libtree-sitter0_26` for every openSUSE lane. That library is named for its
  soname, so Tumbleweed now ships `libtree-sitter0_27`. Reported by
  dotgibson/dotfiles-openSUSE#217.

- **The relink fix now names which checkout to run.** `core-doctor`'s relink row and the
  "relink pending" nudge used to say `run ./bootstrap.sh --links-only`. On a box with both an
  OS checkout and a role checkout, running the wrong one moved the whole Core surface onto
  that repo's vendored Core, possibly an older one, and the doctor then read `current`. The
  line now names the loaded checkout's own script, for example
  `run ~/dotfiles-Offense/bootstrap.sh --links-only`, quoted when the path needs it (#1213).
  The `other` state no longer stops at "last relinked from another checkout". It appears
  after a partial `--only`/`--skip` run of the other checkout, or a moved one. It now names
  both fixes, since either checkout's full `--links-only` run re-stamps the box. Which one
  _should_ own Core stays an open question in #1211 (#1218).

- **`make audit` from a fleet shell no longer reds four cases CI calls green.** The
  behavioral suite's host scrub now also drops `BROWSER` and every `ATUIN_*` variable.
  Core's own `00-tools.zsh` exports `BROWSER=w3m` on a headless box (WSL included), and an
  operator who opted into the atuin daemon exports `ATUIN_DAEMON__ENABLED=true`. Both leaked
  into the cases that pin the unset state: the GUI and macOS browser cases, and the daemon
  guard's never-opted-in pair. That is how the v7.13.0 cut went red locally on a tree CI
  had passed. Every case that wants one of these variables sets it explicitly.
- **An operator who exports a Core knob no longer reds `make audit` either.** Exporting
  `CORE_SHADOW_CLASSICS=0` in `~/.zshenv`, as the v7.13.0 notes suggest, failed the
  suite's "knob unset" shadow case. The host scrub now unsets every `CORE_*` variable that
  `zsh/` reads, including one read arithmetically as `((CORE_X))` with no `$`. The list is
  derived from the sources, ignoring comments, so a new knob is covered without an edit. `core-doctor`'s `unknown` relink row also drops its "live check" hint. That check
  proved the capability contract was live, not that this box had relinked, so a pass read
  as "you're fine" when it wasn't (#1204).
- **The weekly `/freshness-triage` routine can now check the CLI tool pins it reports on**
  ([#1203](https://github.com/dotgibson/dotfiles-core/issues/1203)). Its "CLI tool pins" row
  asks for each `scripts/tool-versions.env` pin against upstream, but neither the routine's
  `allowed-tools` nor the job's mirrored `--allowedTools` granted a release lookup, so the
  row came back "not checked" (#1193). Both lists now grant the read-only
  `gh release view` and `npm view`, and the routine says which to use for which pin.

### Changed

- **A bootstrap no longer downgrades Core on a box with two checkouts.** An OS repo and a
  role repo stacked on it each vendor Core, and each bootstrap linked the whole Core surface
  from its own copy. So running the OS repo's bootstrap after the role repo's could quietly
  swap in an older Core, and `core-doctor` then read `current`. The shared driver now checks
  the Core already linked. If it comes from another checkout with a newer `core.version`, the
  run leaves every Core link alone, still wires its own layer, says why, and leaves the relink
  stamp as it was. `--force-core` overrides. An unreadable version or an equal one relinks as
  before (#1211).
- **The maintenance bots' Claude Code CLI pin rolls forward, 2.1.281 → 2.1.285.** The weekly
  freshness review ([#1193](https://github.com/dotgibson/dotfiles-core/issues/1193)) found it
  the only `scripts/tool-versions.env` pin behind upstream that is not deliberately held. It is
  an npm install, so there is no `*_SHA256` to refresh. `shfmt` stays held at 3.13.1 (#813).
- **CI audits on Ubuntu 26.04 ahead of the `ubuntu-latest` switch.** `ci.yml`'s audit
  matrix gains a temporary `ubuntu-26.04` leg, because `ubuntu-latest` rolls to 26.04 between
  2026-10-19 and 2026-11-19 and the new image changes or removes tools. The leg is not a
  required check, so a 26.04 break shows up before the switch without blocking a merge. It
  comes out once the rollout completes. The luacheck cache key now includes the matrix OS so
  the two Ubuntu legs do not restore each other's natively built tree. `.github/actionlint.yaml`
  returns to declare the label, because the pinned actionlint 1.7.12 does not know it yet and
  would red the audit on every leg (#1200).
- **The fleet's pinned shfmt moves 3.13.1 → 3.14.1, ending the #813 hold**
  ([#1217](https://github.com/dotgibson/dotfiles-core/issues/1217)). The hold assumed the
  bump would add `::warning::` nags to consumer repos that pass today. Measured against every
  sibling's `main`, none of the ten `lint-call.yml` consumers passes today, and 3.14.1 leaves
  each one's count of drifting files unchanged. The one consumer where shfmt _blocks_ is
  `dotfiles-MacBook`'s `make fmt-check`, and it was rewritten first to a form both versions
  agree on ([dotfiles-MacBook#275](https://github.com/dotgibson/dotfiles-MacBook/pull/275)).
  `SHFMT_SHA256` is refreshed, and the `tool-versions.env` note now says where the next
  output-changing bump can bite. Core's own scripts are unaffected, since Core does not run
  shfmt.
- **`make fleet-protection` now reports each repo's Actions execution settings.** After the
  ruleset rows, the default run lists whether GitHub itself refuses a tag-pinned action
  (`sha_pinning_required`, the server-side twin of `check-modern.sh` rule 3) and the
  `allowed_actions` policy. The rows are reported, not gated: they never change the exit
  code until the fleet decides whether to enforce them. An unreadable setting prints as `?`,
  not as "not required". They need repo admin, so `--rulesets-only`, the CI mode, skips them
  and says so. The first run shows SHA pinning required on 2 of the 11 repos it covers:
  `dotfiles-core` and `dotfiles-MacBook`. `--help` now prints the whole header instead of a
  fixed line range that had fallen out of date (#1226).

### Added

- **`jc` is part of the stack: it turns command output into JSON.** `ps aux | jc --ps`,
  `jc dig example.com` and a few hundred other parsers hand `jq` something to transform.
  Before this, Core's JSON tools could transform, grep and explore JSON but could not
  produce it from `ps`, `ss` or `dig`. It is its own command with no alias, probed by
  `zsh/00-tools.zsh` and listed in core-doctor's `data / net` group. Every OS repo now
  installs it. `PORTING-MATRIX.md` gains a `jc` row and footnote ⁴⁰, which records the two
  exceptions: openSUSE Leap 16.x has no package, so it is declared opt-in there, and
  Gentoo's `dev-python/jc` is testing-keyworded only (#1208).

### Documentation

- **`/modernize` now re-checks its standing watches on every run.** Some floor changes wait
  on an upstream event, so the routine gains a _Standing watches_ list and reports each one
  as still watching or trigger met. It starts with two. One is workflow dependency locking
  (#1223), which would extend the SHA-pin rule to an action's transitive and composite
  `uses:` once GitHub ships a public preview. Rule 3 in `scripts/modern-baseline.yml` now
  names that gap. The other is the retirement of the `macos-15` and `windows-2022` runners
  (#1222).

- **The README's install steps now put the OS layer before a role repo.** Offense used to be
  shown cloned and bootstrapped on its own, but it ships no OS layer: Kali needs
  `dotfiles-Debian` first, and Defense needs whichever OS repo the box runs. The WSL
  mirrored-networking note now points at `dotfiles-Debian/wsl/windows.wslconfig.example`,
  because Offense no longer carries that file.
- **`PORTING-MATRIX.md` no longer promises installs that don't happen.** Kali's `yazi` and
  `viddy` cells read `cargo²¹` (available, not installed): `dotfiles-Debian` installs Kali's
  `cargo` but cargo-builds nothing with it. Footnote ¹³ says Arch only _hints_ the AUR
  `1password-cli`, and that the vendor-repo setup is key-first rather than rolled back.
  Footnote ¹⁵ drops a `go install` fallback for glow/gum that never existed. Footnote ¹⁸
  counts four openSUSE installers and two `curl | sh` routes now that yazi's is gone. The
  lineage notes name NixOS as its own lineage and Offense as a role layer on
  `dotfiles-Debian`. Found by the weekly doc-audit (#1192).
- **`PORTING-MATRIX.md` footnotes ⁵ and ³³ stop saying `dotfiles-Fedora` has no version floors**
  ([dotfiles-Fedora#203](https://github.com/dotgibson/dotfiles-Fedora/issues/203)).
  dotfiles-Fedora#193 landed both floors on 2026-09-17: the `# min:` pair on `neovim` and
  `tree-sitter-cli`, a warn-only `NEOVIM_FLOOR`, a tree-sitter cargo fallback that runs only
  below `TREESITTER_FLOOR`, and a floor-agreement gate. Both footnotes now describe that, and
  ³³ drops its claim that Fedora was the last non-rolling target without a floor.

## [v7.13.0] - 2026-09-25

### Added

- **Each box now records which Core it last relinked against, and says when it is behind.**
  `core.lock` records what a repo vendored, and nothing recorded what a box had relinked. So
  the fallback deletion in #763 had to guess when the fleet had re-bootstrapped, and the only
  check was a one-liner typed on each host. `bootstrap.sh` (via `blib_main`, or
  `blib_write_relink_stamp` for a bootstrap off the driver) now writes
  `${XDG_STATE_HOME:-~/.local/state}/dotfiles-core/bootstrap.lock`, host state in
  `core.lock`'s read-never-sourced shape. It holds `core_sha`, `core_tag`, the lib that ran,
  the mode and when. A dry run, an `--only`/`--skip` partial wiring or an aborted run leaves
  the previous stamp. An identical re-run touches nothing, so the scaffolded `check-links.sh`
  idempotency witness stays silent. `core-doctor` gains a `relink` row and a `.relink` key in
  `--json`, which print `relinked at v7.11.0 — repo vendors v7.12.0, run ./bootstrap.sh
  --links-only`. A "relink pending" line fires at shell start only on a real mismatch
  (`CORE_RELINK_NUDGE=0` silences it). A box bootstrapped before this reads `unknown`, never
  red. `bootstrap-test.yml`'s links-only leg asserts the stamp wherever the vendored lib knows
  it (#1154).
- **`CORE_SHADOW_CLASSICS=0` stops Core taking over standard command names.** An operator
  who works on other people's machines trains habits on Core that fail elsewhere.
  `cd`→`z` jumps by frecency where `cd` would have errored on a typo, and `rm -i` teaches
  you to expect a prompt that no foreign box gives. Exported before the shell loads Core
  (in `~/.zshenv`), the knob skips every alias in `zsh/20-aliases.zsh` that takes over a
  standard name: `ls`, `cat`, `cd`, `vim`, `diff`, `rm`/`cp`/`mv`, `mkdir`, `tree`, `du`,
  `ps`, `top`/`htop`, `watch`, `df`, `ping` and `help`. The names that collide with
  nothing (`ll`, `la`, `lt`, `llt`, `catp`, `cdi`, `bat`) stay. It is unset by default,
  so nothing changes for anyone who does not set it. In `aliases.md` each governed row now
  has a Note that starts with _shadow_, and the suite reads the shadow set from those
  comments, so a new shadow without the gate fails. Removing the shadows outright was
  decided against until a real incident is recorded, the same bar as #692 (#1155).

### Documentation

- **The bash 3.2 floor stays, and `PORTABILITY.md` §1 now says why.** Retiring it for
  `lib/*.sh` behind a re-exec stage-0 was costed first (#1153). It would shed about 30
  lines of `lib/`. The injection guard stays because namerefs still expand a subscript, the
  §5k gate stays re-scoped, and a `blib_main` stage-0 misses `dotfiles-MacBook`, the only
  host on 3.2. `RELEASE-STRATEGY.md` §2 records it as a candidate declined before it reached
  the Breaking Backlog.

## [v7.12.0] - 2026-09-24

### Security

- **The CI floor's template-injection rule now covers push-trigger ref names and workflow
  inputs.** Rule 7 of `scripts/modern-baseline.yml` bans an attacker-influenced `${{ }}`
  expression inside a `run:` body, and it named `github.head_ref` — the fork branch on a
  pull request — but not `github.ref_name`, which on a `push` or tag event is the same
  attacker-chosen string by another trigger (git refnames allow `$ ; & | ( ) { }`). It now
  bans `github.ref_name` and, for uniformity, `github.base_ref`. And its `inputs.` exemption,
  earned by the composite `setup-core-tools/action.yml`, was applied to every gated file,
  which left bare `inputs.*` ungated in the workflows — where it is `workflow_dispatch` free
  text or a value a sibling repo feeds one of Core's `*-call.yml@vN` workflows. A new rule
  7b (`banned_run_interpolation_contexts_workflow_only`) bans it under `.github/workflows/`
  alone. Both were free: every occurrence in the tree was already routed through `env:`
  (#1160).

- **The CI floor bans `secrets: inherit`, and Core stops documenting it.** The caller
  example at the top of `claude-routines-call.yml`, the shape the seven OS repos were told
  to copy, passed `secrets: inherit`. That hands the called `@v7` workflow every secret the
  caller repo holds, declared or not, at a moving tag the caller does not pin. The seven live
  callers had already moved to the explicit `CLAUDE_CODE_OAUTH_TOKEN:` mapping, so only the
  comment was wrong, and it now shows the mapping. A new rule 9 in `scripts/modern-baseline.yml`
  (`banned_call_secrets`) reads the value the way rule 5b reads `write-all`: anchored to the
  key, bare or quoted, a trailing comment tolerated. It was green on arrival, and no workflow
  in the fleet passes it (#1160).

### Changed

- **Two zsh plugin pins roll forward in `zsh/45-plugins.zsh`** (#1156, the freshness bot):
  `zsh-history-substring-search` `14c8d2e0ffae` → `a0bdb0d47dba` and `zsh-syntax-highlighting`
  `2fc57d63067c` → `0bfcb582e71d`. This is the one change in the release that reaches a
  host, so it is recorded here even though a bot landed it — `CONTRIBUTING.md` has no
  carve-out for automation. Both ranges were read against the upstream compare: the first is
  two commits touching only `README.md` (+2/-2, a zplug snippet fix), the second one commit
  adding an Arch install path to `INSTALL.md` (+8/-0). So the pins move and no plugin code
  does; the other six pins were already current.
- **The scaffold's README is now linted for real, and held to Core's.** The suite drove the
  scaffolded repo's markdown leg through a shim that records argv and exits 0, so the README
  `new-os-repo.sh` writes was never judged by the `.markdownlint.jsonc` it writes beside it,
  and its hand-copied shield block could drift from Core's unnoticed (#1162).
  `35-new-os-repo.sh` now runs the real `markdownlint-cli2` on it wherever the tool is
  installed (CI's main leg installs the pinned one), and asserts the header and every
  shield link definition match Core's `README.md` with the repo name swapped. `dotgibson-*`
  (Core's release, on purpose) and `ci-url` (`lint.yml`, not `ci.yml`) are the stated
  exceptions.
- **`new-os-repo.sh` writes the fleet's shield row into the README it scaffolds.** A checkup
  that fetched every badge and link target across the fifteen public READMEs found the two
  newest repos opening with no shield row at all — `dotfiles-NixOS` because this scaffold
  wrote none, and its generated `.markdownlint.jsonc` deliberately left out the MD033
  allowance the row needs ("a fresh OS repo has no showcase page"). The scaffold now writes
  the eight-badge row above the title, the link definitions at the end, the CI badge pointing
  at the `lint.yml` it also writes, and the scoped `MD033` `allowed_elements` stanza the
  siblings carry — so the next repo starts where dotfiles-NixOS had to be brought to by hand
  ([dotfiles-NixOS#11](https://github.com/dotgibson/dotfiles-NixOS/pull/11)). The same
  checkup fixed a dead bash link here (#1151), two logo slugs simple-icons no longer ships in
  each of `dotfiles-Windows` and `dotfiles-Defense`, and `dotfiles-Offense`'s Python badge,
  which read CPython's GitHub releases — it publishes tags — and rendered "no releases or repo
  not found".
- **Two tool pins roll forward: `markdownlint-cli2` 0.23.2 → 0.23.3 and the maintenance
  bots' Claude Code CLI 2.1.273 → 2.1.281.** The weekly freshness review (#1159) found them
  the only pins behind upstream that are not deliberately held. `markdownlint-cli2` 0.23.3
  only updates dependencies, and both versions pin the `markdownlint` library at 0.41.1, so
  no rule is added, renamed or given a new default in Core or in the `lint-call.yml`
  consumers. The pre-commit hook's `rev` moves with it, because §9 keeps the two in step.
  Both are registry installs, so there is no `*_SHA256` to refresh. `shfmt` stays held at
  3.13.1 (#813).
- **Both atuin guard premises re-measured against 18.23.0; both `VERIFIED_AGAINST` anchors move**
  ([#1158](https://github.com/dotgibson/dotfiles-core/issues/1158), run 35956975589). Upstream
  released 18.23.0 on 2026-09-22, one minor past the 18.22.0 the anchors in `zsh/00-tools.zsh`
  carried. One `atuin-guard-verify` dispatch, checksum and build-provenance verified:
  silent discard `holds` (its report job skipped), and autostart self-healing is `moved`
  exactly as it was on 18.22.0. `absent` and `stale` spawn a daemon and land their row, and
  `wedged` blocks on the pidfile lock and loses it (upstream `atuinsh/atuin#4114`, still open).
  That is the shape #1102 already answers by probing and warning rather than standing down, so
  the auto-filed #1177 asks nothing new of Core. Editing an anchor is a claim that the premise
  was re-measured at that version, so this is that claim and not a version bump.

  18.23.0 continues 18.22.0's direction, and the block now says so: an FTS index over captured
  command output and a sync engine replacing the event bus both sit behind the socket, with no
  client-side spool or direct-write fallback (the one PR that would have changed the client's
  connect shape, atuin #4168, closed unmerged). A dead socket still discards, and
  `atuinsh/atuin#3382` (accept-but-silent) is still open, so the steer away from socket
  activation stays.

### Fixed

- **The test suite no longer writes to the developer's real `~/.config/zsh/.zshrc`.** Every
  fixture moves `HOME` into the sandbox, but an interactive fleet shell also exports
  `ZDOTDIR=~/.config/zsh`, and the driver defaults `ZDOTDIR` only when it is unset. So a
  `make audit` (or `make release`) run from such a shell had the driver and scaffold
  fixtures re-point the real `$ZDOTDIR/.zshrc` into a temp dir, deleted at exit, and the
  next shell started bare. The same inherited mise activation state made sandboxed shells
  error on an untrusted `mise/config.toml`, so the audit went red locally while CI stayed
  green. `test-core.sh` now unsets `ZDOTDIR`, the four `XDG_*_HOME` dirs and every
  `MISE_*`/`__MISE_*` variable before any fragment runs, and `05-suite-shape.sh` asserts
  that none survive. The `test/check-links.sh` that `new-os-repo.sh` scaffolds clears the
  same variables itself.
- **The fan-out count gate no longer reads binary files.** `_core_fanout_count_hits` ran its
  awk over every tracked file, `assets/demo.gif` included, so every `make audit` printed a
  gawk `Invalid multibyte data detected` warning under a UTF-8 locale. It now skips any file
  containing a NUL byte. It does not use `grep -I`, because BusyBox grep accepts that flag
  and ignores it. The verdict never changed (a GIF makes no fan-out claim); the audit's
  output is quieter.
- **`new-os-repo.sh` writes the `LICENSE` its README shield advertises.** The shield row
  added above carries an MIT License badge linking `blob/main/LICENSE`, but nothing wrote
  that file (it is in neither `core.manifest` nor `core.vendor`), so a new repo's first
  push would show `license | not identified` and a link that 404s. The scaffold now writes
  Core's `LICENSE` (the whole fleet's, byte for byte) with the birth year, and the
  generated `.markdownlint.jsonc` names the real reason `MD041` is off: the README opens
  with the back-to-top anchor and shield row, not an H1.

### Documentation

- **`PORTING-MATRIX.md` and the README stop contradicting the fleet**
  ([#1174](https://github.com/dotgibson/dotfiles-core/issues/1174), from the #1157 sweep).
  The sesh row's Arch cell asserted `AUR⁹`, but `dotfiles-Arch` go-installs sesh and says
  the AUR `sesh-bin` is not needed; it is now `go⁹`, and footnote ⁹ names Arch among the
  go-install consumers. Footnote ³³ gave Gentoo's `~arch` neovim range two ways eleven lines
  apart (0.12.5 and 0.12.3); both now read 0.12.5, as the TSV does. Footnote ³⁴ said jq 1.8.2
  reached "all three" supported Alpine stable branches; Alpine carries four, and 3.21 is
  still on 1.7.1. The README's install steps gain the Defense clone and name Debian and
  NixOS among the Linux distros, matching the "all ten bootstraps" line beneath them.

- **Every registered README hero is now filmed** — the tenth, `dotfiles-NixOS`'s, landed as
  [dotfiles-NixOS#8](https://github.com/dotgibson/dotfiles-NixOS/pull/8), so the "still to
  be filmed" prose in `CLAUDE.md`, `assets/hero-repos.txt` and `assets/README.md` is retired.
  It was the one row no rootless chroot could film — its host guard asserts
  `sudo nixos-rebuild switch --upgrade` and `up -n` probes `$PATH` for it — so it was filmed
  on NixOS-WSL, and `assets/README.md` gains "Filming the NixOS hero": the two-rebuild
  install, nixpkgs' own render kit (vhs 0.11.0, not the 0.12.0 that writes no gif), the
  Adwaita Mono rejection the `❖` fallback needs, and the trap that is NixOS-WSL's alone — a
  `nixos-rebuild switch` resets the kernel-global `binfmt_misc` table, which every distro on
  the machine shares, so the distro you drive from loses `wsl.exe` until it is re-registered
  (the recipe is there). The install also surfaced
  [dotfiles-NixOS#6](https://github.com/dotgibson/dotfiles-NixOS/issues/6): `home.nix` named
  two attributes nixpkgs does not have, invisible to that repo's parse-only gate. `§9k`'s
  rule stands: a registered tape with no gif is a skip, so a re-render that has not landed
  never blocks the gate.
- **`PORTING-MATRIX.md` gains an eza fleet-version table (footnote ³⁹), against a 0.23.5
  floor.** 0.23.5 added `--hyperlink=auto` and lines-of-code counting, and an older eza
  rejects the flag outright. The `/tool-scout` scan in
  [#1158](https://github.com/dotgibson/dotfiles-core/issues/1158) held it on a watch that ends
  only when every lane is at or above that version, and until now nothing recorded where the
  lanes sit. `scripts/fleet-package-versions.tsv` now carries seventeen rows, each read from
  the distro's own index. Seven are at or above; Alpine edge/3.24/3.23 and Gentoo stable are
  one patch short on 0.23.4; Ubuntu 24.04 (0.18.2), both Leap backports (0.20.4), Debian 13
  (0.21.0) and Alpine 3.22/3.21 are further back. `gen-porting-matrix.sh` registers the block
  and marks the eza row. Core enforces no eza floor, and `zsh/` passes no flag that needs one.
