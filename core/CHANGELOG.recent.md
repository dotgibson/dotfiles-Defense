# Changelog — recent releases

GENERATED FILE — do not edit by hand. `scripts/gen-changelog-recent.sh` rewrites it
wholesale, `scripts/release.sh` runs that generator on every release, and
`scripts/audit-core.sh` §9e fails when this file is not byte-identical to a fresh
render. To fix a conflict or a stray edit, re-run the generator — never patch it.

The last 8 released sections of `CHANGELOG.md` (v7.17.0 … v7.11.0), vendored into every OS repo's
`core/` by `core.vendor` so `core whatsnew` can answer offline. The full changelog is
repo-meta and stays upstream:
[dotgibson/dotfiles-core/CHANGELOG.md](https://github.com/dotgibson/dotfiles-core/blob/main/CHANGELOG.md).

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

## [v7.11.0] - 2026-09-18

### Changed

- **`gen-desktop-parity.sh`'s registry is the placement shape `gen-theme.sh` already has**
  ([#1144](https://github.com/dotgibson/dotfiles-core/issues/1144), second of two; closes it).
  The move onto the shared library (#1145) kept its registry as it was: a `repo<TAB>path`
  array with the one block id held apart in a constant — the same facts as a
  placement `BLOCKS` (`id path repo`), permuted, because there was exactly one block. It is
  now that `BLOCKS`: one block, two rows, the same id on both, and the sibling checkout is
  resolved through the library's `region_block_path` rather than a second copy of the
  `resolve_repo_dir` + `-e .git` rule. With that, all four region generators declare exactly
  one registry, named `BLOCKS`, whose first column is the block id — the prefix contract the
  first half of #1144 documented — and the region-library bullet in `CLAUDE.md` stops saying
  the registries are "still four different shapes". Both live copies verify byte-identically;
  what stays this script's is the policy (an absent sibling is exit 3, a present sibling with
  a missing file or region is exit 1), which no registry column carries.

- **The four region generators' registries are one shape — and the measurement says two,
  not one** ([#1144](https://github.com/dotgibson/dotfiles-core/issues/1144), first of two).
  One symptom was left by #1129 deliberately: `gen-theme.sh` and `gen-aliases.sh` each had a
  `BLOCKS` that meant different things, `gen-porting-matrix.sh`'s registry was three parallel
  variables (`BLOCK_IDS`, `LOCAL_BLOCKS`, `FV_TOOLS`), and `gen-desktop-parity.sh` held its one
  block id outside its registry altogether. The issue asked whether the differences were
  accidental or real before anything converged. Column by column they are **two honest
  shapes**: a _placement_ registry (`id path repo`) for blocks that live in many files, some
  in sibling repos — theme has it, desktop-parity has the same facts permuted — and a
  _descriptor_ registry (`id …`) for a single target document whose rows say how to render
  each block — aliases has it, porting-matrix had it split three ways. They do not merge: the
  five-column union would put a constant path on 21 alias rows and two empty columns on 18
  theme rows, documenting nothing. What they share is a **prefix contract**, now documented
  and read by `scripts/lib/gen-region.sh`: one registry per generator, named `BLOCKS`, a TSV
  heredoc, column 1 the block id, the columns declared in the comment above it.

  **What that bought.** `gen-porting-matrix.sh`'s three variables are one
  `id<TAB>scope<TAB>tool` table, so three of its preflight checks — a subset or a tool naming
  an unregistered id, a tool mapped twice — are impossible by construction and are gone; the
  comment warning the suite off matching `LOCAL_BLOCKS` when it grepped `^BLOCK_IDS=` is gone
  with them, because there is one variable. The behavioural suite's four bespoke `awk`
  source parsers (five with `PKG_ROWS`) are one library call, `region_registry_from_script`,
  which lives beside the shape it parses. `gen-theme.sh`'s hand-rolled sibling resolver and
  by-file preflight grouping are the library's `region_resolve_targets` and
  `region_preflight_targets`, which `gen-desktop-parity.sh` takes next. `aliases.md`,
  `PORTING-MATRIX.md` and every themed consumer regenerate byte-identically.

  **One behaviour moved, on purpose.** "Is this sibling checked out?" is now the fleet's one
  rule everywhere — `resolve_repo_dir`, then `-e <dir>/.git` — where `gen-theme.sh` alone had
  tested the bare directory, so a same-named directory that was not a clone read as checked
  out there and as absent in `gen-porting-matrix.sh` and `gen-desktop-parity.sh`. It now
  reads as absent (exit 3, reported) in all three.

- **The last generator is on the shared library, the last off-grammar marker is gone, and
  the pair that lived in two other repos was renamed without a red in between**
  ([#1129](https://github.com/dotgibson/dotfiles-core/issues/1129)).
  `gen-desktop-parity.sh` was the outlier on both counts: its markers carried no `core:`
  prefix and no block id — `grep -Fx` against two hardcoded literals, in a file format that
  could therefore hold exactly one generated region forever — and it kept its own awk
  renderer, its own count checks and its own atomic install. It now calls
  `scripts/lib/gen-region.sh` like the other three, and every live copy carries
  `<!-- core:desktop-parity:gen parity -->`. **There is no second marker regex left in this
  repo.**

  **The interesting part is the sequencing, not the diff.** This generator's only live
  marker pairs are in `dotfiles-Windows/desktop/PARITY.md` and
  `dotfiles-MacBook/sketchybar/PARITY.md`, so Core and those repos could not change a string
  in one commit — whichever side moved first would red the other, and
  `.github/workflows/parity-check.yml` clones both siblings from `main` weekly and runs
  `--check --strict`. So it took three: Core learned the canonical form while still
  _accepting_ the id-less pair
  ([#1143](https://github.com/dotgibson/dotfiles-core/pull/1143)), the two siblings were
  renamed one repo at a time
  ([dotfiles-Windows#272](https://github.com/dotgibson/dotfiles-Windows/pull/272),
  [dotfiles-MacBook#259](https://github.com/dotgibson/dotfiles-MacBook/pull/259)), and the
  legacy arm goes here. The gate was green at every step, including the mixed state where
  one copy was renamed and the other was not — which was checked, not assumed.

  **A copy left behind now reds, and that is a new assertion rather than a side effect.** A
  legacy marker no longer matches the grammar at all, so it is not a marker — it is prose.
  Without a check the walker would pass such a file through untouched, the byte comparison
  would compare it against itself, and `--check` would report green over a copy it no longer
  covers: coverage loss reading as health. `region_preflight_file` turns that into
  `registered block is missing: parity`, and the behavioural suite pins it in the failing
  direction.

  **Severity is translated on purpose, and the code says so.** The library returns 2 — _this
  document is structurally broken_. This generator still exits **1**, because an unmarked
  copy is the drift being gated rather than an absence, and `audit-core.sh` §9i is written
  around exactly that; propagating the library's return code would file a broken marker as
  "the gate could not run". No gate id moved, and §9i, §9d, §9g and §9h contain no marker
  literals at all.

  One user-visible message changed: an `end` before its `gen` is now reported as
  `unterminated 'core:desktop-parity:gen parity' region` rather than the generator's own
  _appears before_. That is the point rather than collateral — since
  [#1141](https://github.com/dotgibson/dotfiles-core/pull/1141) the preflight and the
  walker report the same faults in the same words, and keeping a hand-written ordering grep
  for a nicer sentence would have left exactly one hand-written marker check alive in the
  repo. Two checks the old generator could not express at all came free: a **crossed or
  nested** pair, and a **block id nobody renders** — the second being unrepresentable under a
  grammar with no ids.

  **What #1129 did not do, on purpose.** Its third listed symptom was that the registries are
  per-generator and structurally different, and they still are: two generators call theirs
  `BLOCKS` and mean different columns, one has three parallel registries, and one holds its
  block id outside the registry entirely. Four awk parsers in the suite read those registries'
  _source shape_ — a coupling `gen-porting-matrix.sh` already documents as load-bearing — so a
  rename there is a suite change first. Landing it on top of a three-repo marker rename would
  have made any red impossible to attribute. Measured and deferred in
  [#1144](https://github.com/dotgibson/dotfiles-core/issues/1144), which also asks the prior
  question: whether those four shapes are one thing wearing four names, or four honest small
  ones.

- **The docs learned the second vendored line — Core is on _both_ ends of a vendoring
  contract now**
  ([#1126](https://github.com/dotgibson/dotfiles-core/issues/1126)).
  Step 5 of `NVIM-SPLIT-PROPOSAL.md` §3.5, and the last: it describes what steps 1-4 did
  rather than what they were meant to do. `ARCHITECTURE.md`'s topology section opened with
  _"Core flows in one direction — authored here, copied out"_ and drew a diagram to match;
  `CLAUDE.md`, `README.md` and `ARCHITECTURE.md` each listed `nvim` in the column naming
  what Core **owns**. The diagram now has an arrow pointing _in_, the inbound lock is
  explained where `core.lock` is (`nvim.lock` names its source because, unlike Core's, that
  source is not implicit — `dotfiles-Offense/companion.lock` has carried the same shape for
  the same reason), and the editor is described as reaching a machine in three hops:
  `dotfiles-nvim` → `dotfiles-core` → that repo's `core/`, with `dotfiles-Windows` skipping
  the middle one.

  **`RELEASE-RUNBOOK.md` gained a fifth flow.** `## 5. Cut a dotfiles-nvim release` sits
  beside htpx's — the other repo the fleet vendors _from_ — so the header table, which had
  said four, now says five and carries a row whose "fans out to" column points inward. The
  old §5 and §6 shifted to §6 and §7; the one citation of them in the tree
  (`sync-fanout.yml`) moved with them. §1.1 gained the step it had been missing: the editor
  pin moves **at a Core release and nowhere else** (§7(3)), which `release-readiness`
  already told a reader while the runbook itself did not.

  **Two premises in the issue were wrong, and the prose says what is true instead.** htpx
  was said to "already document the shape" — it does, in exactly one place, so for
  `VENDORING.md`, `ARCHITECTURE.md`, `README.md` and `CLAUDE.md` this _created_ the inward
  prose rather than extending a precedent. And _"the colour rule now spans two repos"_ is
  true for the opposite reason to the obvious one: `nvim/` was never a `gen-theme` target
  and has never carried a `# core:theme:gen` block, because the editor holds zero hex
  literals and asks the plugin. What crossed the boundary is the **assertion** —
  `dotfiles-nvim` vendors `theme/palette.toml` _out_ of Core and runs the tokyonight-pin and
  `M.style` checks that `gen-theme.sh --refresh` can only make with a live Neovim, so they
  now run on every pin bump instead of nowhere at all.

  **The sweep went wider than the six files named**, because the same staleness sat
  elsewhere: `RELEASE-STRATEGY.md` — the _policy_ the runbook answers to — still batched the
  editor pin into the weekly freshness PR and still said `freshness.yml` rolls it forward,
  both of which #1123 and §7(3) had already contradicted; it and `RELEASE-RUNBOOK.md` also
  still sourced `dotfiles-Windows`' `nvim/` mirror from Core, which #1124 changed. Smaller
  corrections in `GITHUB-APP-AUTH.md`, `SECURITY.md`, `CONTRIBUTING.md`, `PORTABILITY.md`,
  the two `tool-scout` files (which pointed the scout at a vendored, gate-protected
  lockfile), the bug-report template (which invited editor bugs into the wrong repo) and
  `V8-PROPOSAL.md`, whose extract-or-freeze deferral is now resolved. In
  `PORTING-MATRIX.md` only footnote prose moved: footnotes ⁵ and ³³ attribute the Neovim
  0.12 floor to the repo that authors the pin. **The floor itself is unchanged**, and the
  generated blocks were not touched.

  `NVIM-SPLIT-PROPOSAL.md` flips **DECIDED → SHIPPED** with this entry, since §3.5
  completes here. All five steps ride the same release, so the file still names no version.

- **Core stopped running the editor's tests — and the gate that had been lodging with
  them moved somewhere it actually runs**
  ([#1125](https://github.com/dotgibson/dotfiles-core/issues/1125)).
  Step 4 of `NVIM-SPLIT-PROPOSAL.md` §3.5. `scripts/test/15-nvim.sh` (802 lines of headless
  Neovim fixtures), `scripts/nvim-reachability.sh` and the nvim half of
  `scripts/test/80-nvim-reachability.sh` were **byte-identical** to the copies
  [`dotfiles-nvim`](https://github.com/dotgibson/dotfiles-nvim) has run since
  [#1122](https://github.com/dotgibson/dotfiles-core/issues/1122) — there against a pinned,
  SHA-verified Neovim with the committed plugin pins installed, which is the one thing Core's
  runners structurally cannot do. Retiring them drops duplicates, not coverage, and that was
  checked by diffing the files rather than by trusting the plan.

  **The second file was two gates wearing one name.** Below the nvim half sat the `#633`
  routine `allowed-tools` ⇄ workflow `--allowedTools` mirror, which has nothing to do with
  the editor and would have been deleted by anyone reading the filename. It survives as
  `scripts/test/24-routine-allowed-tools.sh` — and _24_, not _80_, because `NN >= 60` is the
  zsh band: `scripts/test/60-loader.sh` ends the whole run when `SCOPE_SHELL` is off or zsh
  is missing, so at 80 the mirror never ran under `--scope nvim`, `--scope atuin` or
  `--scope none`. It is python3 and two file reads, so it now sits in the always-run
  pure-bash band, ungated.

  **luacheck stays, for a corrected reason.** §7(2) kept it because _it catches a corrupt
  sync_; since [#1123](https://github.com/dotgibson/dotfiles-core/issues/1123) that is
  §9q's job, which compares `nvim/`'s committed tree against `nvim.lock` byte for byte,
  offline and always-on. §4 is defence in depth over a vendored tree and now says so. §4b
  (the live reachability run) retired with the script it drove; the walk happens in
  `dotfiles-nvim`'s own audit, on the same tree, before the release `nvim.lock` pins — which
  is what `core.manifest`, `CONTRIBUTING.md` and `VENDORING.md` now say instead of citing a
  section that no longer exists. Section ids are stable, so `4b` is retired, never reused.

  `.github/workflows/ci.yml` keeps its Neovim install: the
  [#829](https://github.com/dotgibson/dotfiles-core/issues/829) regression in
  `scripts/test/73-maint-runner.sh` still needs a real editor. That step's comment records
  that its `if:` is keyed on the wrong axis for that consumer — tracked separately rather
  than changed here. One stale citation found while reading around this: §2 of the proposal
  gave Core's luacheck gate the id `§2`, which has been `§4` for as long as it has existed.

- **The marker-region walker is one library, and the generator with the most consumers
  gained the two structural checks it never had**
  ([#1129](https://github.com/dotgibson/dotfiles-core/issues/1129)).
  Four generators — `gen-theme.sh`, `gen-aliases.sh`, `gen-porting-matrix.sh` and
  `gen-desktop-parity.sh` — each re-derived "find the markers, replace what is between
  them, write the file atomically", and each detected a _different subset_ of the ways a
  marker pair can be malformed. `scripts/lib/gen-region.sh` is now that walker, the
  grammar, the structural preflight and the install, once. This release moves
  `gen-theme.sh` onto it; the other three follow.

  **The duplication was the symptom; the gap was the defect.** `gen-theme.sh` renders 16
  blocks across files that are symlinked into `$HOME` on every box, plus two in sibling
  repos — and it was the one generator that could not see a **crossed or nested** marker
  pair, and never checked that every `gen` had exactly one matching `end`.
  `gen A, gen B, end A, end B` has one marker of each kind per id, so its per-block count
  could not notice, and its walker consumed the inner `gen` as stale body — silently
  dropping block B from the file. `gen-aliases.sh` and `gen-porting-matrix.sh` had both
  checks; the script whose output ships to every host had neither. Both now fail with
  exit 2 and name themselves, which is a **behaviour change**: input that used to pass
  quietly is now refused loudly.

  The second fix is structural. `gen-theme.sh`'s preflight counted markers with a
  _second, hand-written regex_ rather than the one its walker used, which is how it came
  to count `gen` markers alone while the walker honoured both kinds. `region_markers`
  derives its answer by running the walker's own matcher, so a marker the walker would
  honour can no longer be one the structural checks overlook.

  **No marker string changed, and none will here.** `core:theme`, `core:aliases` and
  `core:porting-matrix` are already the `core:<ns>:gen <id>` grammar, and `core:theme` in
  particular is a cross-language contract: `dotfiles-Windows` runs its own
  `gen-theme.ps1` over the same markers, with its own palette, registry and Pester suite,
  which Core neither calls nor gates. The one off-grammar namespace is
  `desktop-parity` — no `core:` prefix, no block id — and its only live marker pairs sit
  in two sibling repos, so it is sequenced separately.

  The gate ids are untouched: §9d, §9g, §9h and §9i classify each generator's `--check`
  exit code and contain no marker literals at all. `scripts/test/43-gen-region.sh` tests
  the grammar and the walker once, and each generator's fragment keeps the cases that
  prove it still wires the library up in its own namespace.

- **The next major is policy now: triggered by a non-empty Breaking Backlog, never
  scheduled — and the cost of cutting one lives beside the commands that cut it**
  ([#1118](https://github.com/dotgibson/dotfiles-core/issues/1118)).
  Scoping `v8.0.0` at `v7.10.0` found nothing to scope: no open PRs, nothing **breaking**
  under `[Unreleased]`, and every milestone at `open_issues = 0` — the **Breaking Backlog**
  included. That is the third time. `V8-PROPOSAL.md` was written in exactly this state at `7.3.0` and closed
  _DECIDED — no major comes out of this proposal_; `NON-MUTABLE-HOST-PROPOSAL.md` was then
  named the right next major until R2 measured the `os.capabilities` schema **additive**,
  and shipped as four minors instead. Each time the answer was re-derived from scratch,
  because it was recorded in a closed proposal rather than in policy.

  `RELEASE-STRATEGY.md` now states the rule the repo has been following without saying so:
  a major is cut **when the Breaking Backlog is non-empty and a release is due**, and an
  empty backlog means there is no major to scope — a healthy state, not a gap. The three
  dissolved themes are cited as the record. What settles it every time is the second
  tiebreaker in `RELEASE-RUNBOOK.md` §1.0 — _if nothing a host already uses changes
  meaning, it is at most a MINOR_ — and a candidate that dissolves under it was never major
  content.

  `RELEASE-RUNBOOK.md` gains the other half: the five costs of actually cutting one,
  promoted out of `V8-PROPOSAL.md` §7, which says outright that they _belong to **any**
  major_ and which has been stranded inside a closed record for a release that never
  happened. The `@vN` sweep and why it goes first; the `dotfiles-Windows` hand bump no gate
  catches, where forgetting cost a full major behind for five releases; Core's own in-tree
  `vN` strings behind §8a, §8a-bis and §8a-ter — the entry counts them with a snippet rather
  than a frozen number, because §7's _"roughly thirty"_ is **52 across 13 files** today; the
  `core_lock_expected_tree` ordering rule measured at `v6.0.0`; and the fleet App
  installation list that is not in git, which 403'd at the end of `v7.9.0`.

  Neither file is in `core.manifest` or `core.vendor`, so none of this ships to a host.

- **Two more generators lost their hand-rolled walkers, and `--local` kept the one
  behaviour only it uses**
  ([#1129](https://github.com/dotgibson/dotfiles-core/issues/1129)).
  `gen-aliases.sh` and `gen-porting-matrix.sh` now call `scripts/lib/gen-region.sh` for the
  marker grammar, the block walker and the structural preflight, leaving them the parts
  that are actually theirs: the alias extractor and the matrix's fleet readers. Between
  them that is **180 lines deleted against 68 added**, and `aliases.md` and
  `PORTING-MATRIX.md` both regenerate byte-identically.

  The two were already copies — `gen-aliases.sh`'s walker was labelled _"gen-theme.sh's
  build_file, HTML-comment markers"_ and `gen-porting-matrix.sh`'s _"gen-aliases.sh's,
  HTML-comment markers"_ — so the diagnostics were already identical but for a prefix.
  That is exactly why the library takes the namespace, the program name and the
  registry-hint as parameters: every message these two emit is unchanged to the byte,
  including the remediation that names `BLOCKS` in one and `BLOCK_IDS` in the other, and
  the ~35 exact-string assertions in `scripts/test/41-gen-matrix-parity.sh` needed no edit.

  **The subset render is the one thing that was not shared, and now is.**
  `gen-porting-matrix.sh --local` re-renders only the blocks whose inputs are in-repo and
  passes every other block's on-disk body through verbatim, so the region is a no-op in the
  byte comparison rather than an empty one — the seam that lets `--check` answer on a lone
  clone. It is still the only caller of that arm, which makes it the library feature most
  likely to be quietly broken later, so `scripts/test/43-gen-region.sh` pins both it and
  the direction that matters more: a crossed pair is still refused when **neither** block
  is in the render subset. `--local` narrows what is rendered, never what is checked.

- **`dotgibson/dotfiles-nvim` exists, and one of §7's answers was corrected while shipping
  it** ([#1122](https://github.com/dotgibson/dotfiles-core/issues/1122)).
  Step 1 of `NVIM-SPLIT-PROPOSAL.md` §3.5. The editor is now authored in
  [`dotfiles-nvim`](https://github.com/dotgibson/dotfiles-nvim) with its history preserved:
  the `nvim/` tree object is **identical on both sides**, so step 2's non-negotiable —
  Core's first sync back must be byte-identical
  ([#1123](https://github.com/dotgibson/dotfiles-core/issues/1123)) — is true by
  construction rather than by inspection. That repo's gate does what Core's structurally
  cannot: it installs the committed pins with `:Lazy! restore`, starts the editor, and runs
  `:checkhealth gerrrt`. **Core has not changed yet** — it still authors `nvim/`, nothing is
  vendored, and steps 2–5 are untouched.

  **§7(1) was written against a premise that does not hold.** It says `gen-theme.sh` writes
  a `# core:theme:gen` block into the nvim colours. There is no such block and there never
  was — `scripts/gen-theme.sh:11` and `theme/palette.toml:9` both say why, in the same
  words: _nvim never had the problem; it holds zero hex literals and asks the plugin._ The
  editor was the exception that proved _"colour is generated, not typed"_, not a consumer
  of it.

  The coupling §7(1) was reaching for is real and runs the other way. `gen-theme.sh
  --refresh` resolves the palette **from** the tokyonight revision pinned in
  `nvim/lazy-lock.json`, at the style in `palette.lua`, and refuses unless
  `theme/palette.toml`'s `source_commit` and `style` agree with those two — the only machine
  check tying the palette to the editor, and one that is maintainer-only, needs a live nvim,
  and never runs on the `--check` path. Across the whole fleet it ran **nowhere**. After the
  split the pin moves in one repo while the palette lives in another, so that check now runs
  in the repo where the pin moves: `dotfiles-nvim` vendors `palette.toml` beside a
  `theme/.core-ref` — the shape `dotfiles-Windows` already uses — and asserts both values in
  pure bash on every pin bump, reading an empty parse as its own failure because two empty
  strings compare equal.

  `NVIM-SPLIT-PROPOSAL.md` records the correction in §7(1) and in §2.1, §2.3, §3.2 and §3.4,
  which each repeated the same wrong claim. `scripts/os-repos.txt` gains the
  DELIBERATELY-ABSENT note the proposal's closing paragraph asked for: the arrow points the
  other way, and the name belongs in `fleet-app-scope.sh`'s `EXTRA_REPOS` if the App is ever
  installed there — not in the fleet list.

- **The last off-grammar marker learns its canonical form, and accepts both while the two
  sibling repos catch up**
  ([#1129](https://github.com/dotgibson/dotfiles-core/issues/1129)).
  `desktop-parity` was the one namespace outside the `core:<ns>:gen <id>` grammar — no
  `core:` prefix, no block id, matched with `grep -Fx` against two hardcoded literals, in a
  file format that could therefore hold exactly one block forever.
  `scripts/gen-desktop-parity.sh` now writes `<!-- core:desktop-parity:gen parity -->` and
  **accepts the old pair as well**.

  **The prefix is provenance, not tidiness.** `core:` names the repo whose generator owns
  the region, and these blocks live in `dotfiles-Windows/desktop/PARITY.md` and
  `dotfiles-MacBook/sketchybar/PARITY.md` — files whose only clue that _dotfiles-core_
  rewrites them is the marker itself. By the same rule `dotfiles-Offense`'s own
  `gen-views.sh` is correctly `companion:` and always was.

  **Both forms, because the targets are in other repos.** Core and the two siblings cannot
  change a string in one commit: whichever side moved first would red the other, and
  `.github/workflows/parity-check.yml` clones both siblings from `main` weekly and runs
  `--check --strict`. So Core learns the new form first, the siblings are renamed next, and
  the legacy arm goes once no live copy carries it.

  The asymmetry is the mechanism: the legacy pair is **accepted on read and never emitted
  on write**. A render echoes whichever marker the target file carries, verbatim, so a
  sibling still on the old pair stays green and nothing rewrites a marker in another repo's
  file — which would be a cross-repo edit disguised as a render. A **mixed** pair is
  refused, though, because it renders perfectly and is therefore invisible to every other
  check: one marker claiming an id while the other does not is a file disagreeing with
  itself, and a count of one `gen` and one `end` is valid in every combination.

  Severity is unchanged: a malformed marker here is exit **1**, not 2, because _an unmarked
  copy is the drift being gated, not an absence_ — the contract §9i classifies on.

- **The nvim split is decided: A2 — extract into `dotfiles-nvim`, Core keeps vendoring it**
  ([#1120](https://github.com/dotgibson/dotfiles-core/issues/1120)).
  `NVIM-SPLIT-PROPOSAL.md` had sat at `DECISION PENDING` since 2026-09-14, after three
  earlier deferrals (v4, `V5-PROPOSAL.md` §11, `V8-PROPOSAL.md` §10), and its own gate said
  the author picks A2 or B _on the file_. Nothing downstream could be filed until that
  happened — the milestone's issue queue did not exist yet, by design. A2 is picked, and
  **none of the three conditions §5 named as recommendation-flipping fired**: the editor has
  not settled, the drift check needs no second integrity model, and §7(1) resolves cleanly.

  The four open questions are answered rather than left to the migration, because they were
  the conditions on the recommendation. The theme answer is the one that mattered:
  `dotfiles-nvim` **vendors `theme/palette.toml`**, so _"colour is generated, not typed"_
  stays true on both sides of the vendor boundary. (The mechanism was **corrected while
  step 1 shipped** — see the entry above: the generated block this originally described
  does not exist, and what the nvim repo carries is the assertion `--refresh` makes, not a
  generator run.) luacheck stays in Core over the vendored copy as an integrity check;
  Core bumps `nvim.lock` **with the next Core release**, never on every nvim release, or the
  churn returns through the lock.

  Deciding is not shipping: nothing has moved, §3.5 is now the runbook, and the file flips
  to SHIPPED when it has. A2 is a **minor** — `core/nvim` keeps its path, `core.manifest`
  keeps its entry and `blib_link_core` is untouched (§3.4), which per `RELEASE-STRATEGY.md`
  is the whole test. One consequence recorded up front: `dotfiles-nvim` is a repo Core
  vendors _from_, not one Core fans out _to_, so it does not belong in
  `scripts/os-repos.txt`.

- **`dotfiles-Windows` vendors the editor from `dotfiles-nvim` directly, and the fleet-drift
  row that judged it became a two-lock compare** ([#1124](https://github.com/dotgibson/dotfiles-core/issues/1124),
  [dotfiles-Windows#271](https://github.com/dotgibson/dotfiles-Windows/pull/271)).
  `NVIM-SPLIT-PROPOSAL.md` §3.5 step 3. Windows vendors no `core/`, but it always consumed
  the editor alone through a bespoke mirror pinned to a Core ref that had nothing to do with
  when the editor changed — §3.1 called that the tell. It now pins `dotgibson/dotfiles-nvim`
  releases in a root-level `nvim.lock` wearing _this_ repo's field names, so the two are peers
  on one release line rather than a mirror and its source. That sync moved **no editor bytes**:
  the same byte-identical guarantee step 2 met, now observed on the second consumer.

  **The Core-side change was forced, not cosmetic.** `fleet-drift.sh`'s Windows row ran
  `_classify_subtree`, which asked — inside _Core's_ object store — whether the recorded sha
  contained Core's latest `nvim/` change. A `dotfiles-nvim` sha is not in Core's history at
  all, so the moment Windows re-pinned, that check would have fallen through to `_classify`
  and reported `DIFFERS (sha not in local history)` on a perfectly healthy repo: red forever,
  with remediation advice that could not help. The ancestry question also stopped being the
  right one — both sides now pin the same upstream, so `_classify_nvim_pin` compares the two
  recorded releases instead. Offline: no `dotfiles-nvim` objects, no network, no clone.

  **Ahead is a note, not drift**, for the reason [#371](https://github.com/dotgibson/dotfiles-core/issues/371)
  established on the Unix side. Windows' bot syncs weekly; Core adopts an editor release only
  with a Core release (§7(3)). Windows carrying a _newer_ editor than `nvim.lock` is therefore
  the ordinary between-releases state, and reddening it would make the dashboard cry wolf most
  weeks. `BEHIND` is the signal that the weekly bot stopped. Ordering is a three-field numeric
  compare — `v1.9.0` sorts after `v1.10.0` lexically, and a string compare would call a
  genuinely newer editor stale, then advise a re-sync that changes nothing.

  `_classify_subtree` is **deleted**: Windows was its only caller, and its whole rationale
  (_"a release that changed no `nvim/` files"_) evaporated once the two sides stopped being
  measured against each other's history. Seven new legs in `scripts/test/31-fleet-drift.sh`
  cover the replacement, added deliberately **after** the `--strict` legs, which assert on the
  row rather than the exit code precisely because the fixture root had no `dotfiles-Windows`
  clone. (`scripts/fleet-drift.sh`, `scripts/test/31-fleet-drift.sh`,
  `.github/workflows/fleet-drift.yml`, `.github/workflows/freshness-dashboard.yml`,
  `RELEASE-RUNBOOK.md`, `.claude/commands/drift-triage.md`, `NVIM-SPLIT-PROPOSAL.md`)

- **Core vendors the editor instead of authoring it: `nvim/` is now a pinned copy of
  `dotfiles-nvim`, behind `nvim.lock`**
  ([#1123](https://github.com/dotgibson/dotfiles-core/issues/1123)).
  Step 2 of `NVIM-SPLIT-PROPOSAL.md` §3.5, and the one that actually moves the boundary.
  `nvim.lock` records which `dotgibson/dotfiles-nvim` revision this Core carries;
  `scripts/sync-nvim.sh` refreshes the pair. The direction is the whole point: `core.lock`
  is written **by** this repo **into** each OS repo, this one is written **into** this repo
  by a source it does not control — `dotfiles-Offense`'s `companion.lock` is the same shape
  for the same reason, which is why it carries `nvim_repo` and `nvim_branch` that
  `core.lock` has no need of.

  **The first sync moved nothing, and that was the requirement.** Core's `nvim/` tree object
  and `dotfiles-nvim`'s were already the same `60fe8d8`, so `git diff --stat -- nvim/`
  across the first `sync-nvim.sh` is empty — which is what keeps the fleet's next `core.lock`
  bump free of editor content, so the extraction reaches every host invisibly. Nothing an OS
  repo consumes changed: `core/nvim` keeps its path, `core.manifest` keeps its single
  directory entry, `blib_link_core` is untouched.

  The transport is `git read-tree --prefix=nvim/`, not `git subtree` and not a copy loop.
  `dotfiles-nvim`'s history was rewritten by `filter-repo` at extraction, so it shares no
  commit with this repo and there is no subtree to pull; staging the upstream tree _object_
  is also the only transport that cannot perturb bytes or modes, without which the
  byte-identical assertion would not mean anything.

  **The drift gate is §9q**, and it needs no network, no tool and no object store: the lock
  records `nvim_tree` — the tree hash itself — so the check is `git rev-parse HEAD:nvim`
  against one line of a file. `core-integrity.sh` answers the same question for an OS repo's
  `core/` by resolving the pinned commit, which it can because that repo fetched it; Core
  holds no `dotfiles-nvim` objects, and a gate that self-skips offline would be
  green-because-absent in exactly the clone where a corrupt sync landed. So it is the same
  tree-hash integrity model §5 asked for rather than a second one — made always-on. luacheck
  **stays** over the vendored copy (§7(2)): it is the cheapest leg in the gate, and a corrupt
  sync is a failure a vendored tree has and a source tree cannot.

  **The freshness job traded a leg for a nudge.** Rolling the editor's plugin pins moved to
  `dotfiles-nvim`, which has a real Neovim to test a bump against; `scripts/update-nvim-plugins.sh`
  and its `nvim-plugins` job are gone from here. In their place `scripts/check-nvim-freshness.sh`
  reports how many editor _releases_ `nvim.lock` is behind — releases, because that is the unit
  §7(3) decided in: Core adopts the editor **with a Core release**, never on every nvim release,
  and without something measuring the lag _"at Core's pace"_ decays into _"never"_. It opens no
  PR by design. Two things fall out: the freshness dashboard no longer installs a Neovim it
  had stopped needing, and `freshness-triage` may now run the check itself — the old script was
  denied a token-bearing job because `:Lazy! sync` executes upstream build hooks, and the new
  one only `git ls-remote`s.

### Removed

- **Two capability keys the schema accepted and nothing ever read**
  ([#1128](https://github.com/dotgibson/dotfiles-core/issues/1128)).
  `PKG_PENDING_EXIT_NONE` and `PKG_PENDING_EXIT_SOME` arrived with R2's non-mutable-host
  prototype keys (`NON-MUTABLE-HOST-PROPOSAL.md` §4.1) to describe a count verb whose
  answer is its exit status — `rpm-ostree upgrade --check --unchanged-exit-77`. They were
  declared optional, validated properly (numeric, 1-255, no leading zero, never both, only
  beside `PKG_COUNT_PENDING`), and **the consumer that would have read them was never
  written**. `PKG_APPLY_PENDING_EXIT` covers the staged question that did ship, and it is
  the key `zsh/02-capabilities.zsh` and the maint runner actually read.

  **Why a schema removal is a minor here and would not be in general.**
  `scripts/check-capabilities.sh` is vendored, seven OS repos run it from their own
  `core/`, and an unknown key is a hard failure — so dropping a name is normally the
  reverse-ratchet shape [#1104](https://github.com/dotgibson/dotfiles-core/issues/1104)
  documents, where Core breaks a repo that was doing nothing wrong. It is safe in this one
  case for one measured reason: **nothing declares them.** Re-verified before merging
  rather than taken from the issue — all twelve `os/*.capabilities` across the fleet, in
  both the working trees and `origin/main`, plus the three R2 prototypes under
  `scripts/research/nonmutable/`. Zero hits, so no repo's declaration changes validity and
  all twelve still validate unchanged.

  **The retirement is pinned, not merely absent.** `scripts/test/55-capabilities.sh` loses
  eight assertions that existed only for these keys and gains one asserting the name now
  lands on the unknown-key arm — because "we deleted it" and "it cannot come back without
  its consumer" are different claims, and only the second is worth a test. The `#1057`
  leading-zero rationale moved rather than died: it was written once and cited from both
  copies of the check, and `PKG_APPLY_PENDING_EXIT` is the only copy now.

  Prose was corrected where it describes the tree as it **is** — the validator's own
  header, `examples/os.capabilities.example`, `scripts/research/README.md` — and left
  where it records what R2 and R5 **measured**, which is still true as written. The §4.1
  table keeps the row, marked retired, because six later passages in that document cite
  the key by name and a table that never introduces it would leave them dangling.

### Fixed

- **The reusable showcase-dispatch header promised a tolerance it had already
  withdrawn** ([#1127](https://github.com/dotgibson/dotfiles-core/issues/1127)).
  `.github/workflows/notify-web-call.yml`'s AUTH paragraph told readers that
  `WEBHOOK_SECRET` _"survives as a deprecated no-op purely so callers still passing it keep
  working"_. There is no such input. `v7.0.0` removed the declaration — the one removal that
  was genuinely waiting on a MAJOR, recorded as discharged in `GITHUB-APP-AUTH.md` and in
  `scripts/sync-core.sh:390`.

  **Stale would have been the benign version; this was inverted.** Removing an accepted
  `workflow_call` secret is a breaking change to a published contract precisely because a
  caller that keeps passing it _fails workflow validation before its own code runs_ — the
  reason the removal was held for v7 in the first place. A maintainer opening the reusable
  to decide whether their caller was safe to leave alone read the opposite of the truth, and
  this file is the contract the fleet's callers consume at `@v7`. The header now names the
  removal and its consequence, and points at the section that owns the reasoning.

  `.github/workflows/notify-web.yml` carries the same paragraph but stops at the PAT's
  deletion and claims nothing about a surviving input — it is not a reusable and never
  declared one. Checked rather than assumed; unchanged. The declaration was the only wrong
  site: the `FLEET_APP_PRIVATE_KEY` description twelve lines below it already called itself
  _the SOLE active dispatch credential_.

- **The `#829` regression ran on vendored-editor bumps and was skipped on the diffs that
  can break it** ([#1136](https://github.com/dotgibson/dotfiles-core/issues/1136)).
  `.github/workflows/ci.yml` installs Neovim only when the `nvim` axis is true. Until
  [#1125](https://github.com/dotgibson/dotfiles-core/issues/1125) that was right — the
  binary's main consumer was `scripts/test/15-nvim.sh`, which genuinely was about `nvim/`.
  With that retired upstream the sole remaining consumer is
  `scripts/test/73-maint-runner.sh`'s
  [#829](https://github.com/dotgibson/dotfiles-core/issues/829) regression, whose subject is
  `maint/dotfiles-maint.sh` — and `ci-classify.sh` maps `maint/*` to `shell`. So editing the
  test installed the editor; editing the code it guards did not.

  It could not go red, either: the fragment skips on `have nvim` alone, and the behavioral
  suite reaches the audit as _one_ backgrounded pass/fail (`scripts/audit-core.sh:270`), so
  its skips never reach `--strict`'s tool-skip counter.

  The Linux install now fires on `nvim OR shell`, which is seconds of pinned tarball. **macOS
  stays on the nvim axis**, deliberately asymmetric: `brew install neovim` is minutes, and
  paying it on every macOS shell leg would buy a second run of an OS-agnostic test. The
  narrower trigger still earns its keep — that fragment is written to the bash 3.2 floor on
  purpose, and macOS is the only leg that executes it on 2007's bash.

  Teaching `ci-classify.sh` to set `nvim=true` for `maint/*` was rejected: that axis means
  _"the editor tree changed"_ and also drives audit `§4` and every `SCOPE_NVIM` section, so
  overloading it to mean _"install a tool"_ would make it lie — and
  `scripts/test/22-ci-classify.sh` pins its behaviour with fixtures.

- **`V8-PROPOSAL.md` §7 said where its cost list went, instead of quietly disagreeing with it**
  ([#1130](https://github.com/dotgibson/dotfiles-core/issues/1130)).
  Promoting the MAJOR cost list into `RELEASE-RUNBOOK.md` §1.1 left §7 a frozen duplicate of a
  living checklist — the worse failure mode, because a reader who finds §7 first gets numbers
  that were already wrong. It had drifted twice over: _"roughly thirty"_ in-tree `v7` strings
  were **52 across 13 files** by `v7.10.0`, and it predates the fleet App installation cost
  altogether. §7's status note now points at the runbook and names its own drift, rather than
  promising a sync a closed record cannot keep — the lesson `GITHUB-APP-MIGRATION.md` already
  draws about frozen files that track live state.

- **The App-installation register named the wrong failure for a missing self-PR install**
  ([#1116](https://github.com/dotgibson/dotfiles-core/issues/1116)).
  `scripts/fleet-app-scope.sh` printed one sentence over every fatal `MISSING` row —
  _"is a push target and the App cannot reach it — this is the v7.9.0 403"_ — and
  `fleet-app-scope.yml`'s job summary and the issue it files said the same. That is true of
  the fan-out targets and false of the three installs that exist for a repo's _own_
  self-PRs. It went wrong the first time it mattered. PR #1111 added `dotfiles-Windows` to
  the expected set on the strength of an install that, it turns out, had never existed, and
  the register then told its reader that a release was about to 403 on a repo the fan-out
  has never pushed to.

  The row now classifies against the fan-out list before it composes. A fan-out target
  keeps the 403, said precisely: it lands on the _push_, at the end of a release. A self-PR
  install reports its own failure instead — the mint _inside_ that repo answers `404` on
  `/repos/<owner>/<repo>/installation`, its bots fall back to `GITHUB_TOKEN`, and their PRs
  go back to sitting `BLOCKED`, **while every one of those jobs stays green**. That is the
  shape issue #1110 predicted, and the shape that had been running unwatched since
  `dotgibson/dotfiles-Windows#268`. The non-fatal `!` arm carries the class too, and
  `scripts/test/90-policy-gates.sh` holds the derivation — matched on the `CORE_OS_REPOS[*]`
  membership test, not on the English — so the two kinds cannot be collapsed back into one
  sentence by a later edit.

  `GITHUB-APP-AUTH.md` takes the general lesson under _A new fleet repo is TWO
  registrations_: it is a rule about this whole install list, not only about fan-out
  targets, and **the org half goes first**. Either order leaves the register red for a
  while; only one of them leaves real machinery quietly broken while it is.
