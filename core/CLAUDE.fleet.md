# CLAUDE.fleet.md — rules every dotgibson repo shares

Authored **once**, in `dotfiles-core`, and vendored into each OS and Role repo as
`core/CLAUDE.fleet.md` (it is a `core.vendor` entry). A repo's own `CLAUDE.md` pulls it in
with one line, `@core/CLAUDE.fleet.md`, and then says only what is true of that repo.
Edit it here, never in a `core/` copy; it reaches the fleet with the next Core release.

## The system

A seventeen-repo dotfiles system on a three-layer model:

| Layer         | Lives in                                                                                                        |
| ------------- | --------------------------------------------------------------------------------------------------------------- |
| **Core**      | `dotfiles-core`, vendored into each OS repo's `core/`                                                           |
| **OS-native** | `dotfiles-{MacBook,Windows,Fedora,Arch,Debian,openSUSE,Alpine,Gentoo,NixOS,FreeBSD,Void,Termux,OpenBSD,NetBSD}` |
| **Role**      | `dotfiles-Offense` (red), `dotfiles-Defense` (blue), stacked on an OS layer                                     |

Outside the layers: `dotfiles-web` (the public Astro site), `dotfiles-nvim` (owns the
editor, which Core vendors _in_) and `htpx` (the ATT&CK red/blue corpus, vendored into
`dotfiles-Offense`). `dotfiles-Windows` vendors no `core/`; it replicates Core in PowerShell.

**Is it Core?** Only if it is identical on every machine, not OS-specific and not
offensive. Changes with the OS → the OS repo. Changes with the operator → a Role repo.

## `core/` is read-only outside dotfiles-core

`core/` is a **vendored copy** of `dotfiles-core`. Anything changed under it is
overwritten on the next sync, and `core-integrity` reports a hand-edit as **TAMPERED**.
Fix it upstream in `dotfiles-core`, green `make audit` there, and let the release fan-out
bring it back. The one exception is the editor: `core/nvim/` is owned by `dotfiles-nvim`,
and even Core's own copy is vendored (audit §9q fails on a hand-edit). Fix an editor bug in
`dotfiles-nvim`, then bump Core's `nvim.lock` pin and let the release carry it.

The sync is a **pinned fetch plus `git read-tree --prefix=core/`**, with `core.lock`
recording the commit — **not** `git subtree` (dotgibson/dotfiles-core#587). A
`git subtree pull` moves `core/` without moving `core.lock`, so the tree reads TAMPERED,
and there is no local fix: `core.lock` is written by `sync-core.sh` in the same commit as
the vendor. Re-run the fan-out instead. `make core-verify` checks the pin.

## The `make` vocabulary

Every repo that vendors Core speaks the same seven verbs (`scripts/make-vocabulary.txt`
in Core, dotgibson/dotfiles-core#691): `help`, `lint`, `check`, `dry-run`,
`packages-check`, `core-verify`, `test`. Do not rename one or invent a repo-local
spelling; an old name may survive only as an alias.

## No tooling attribution in the record

Nothing pushed to a dotgibson repo, or posted to its issues and PRs, carries a credit line
for the assistant that wrote it. This is fleet policy and overrides an agent harness's
default attribution instructions; where the two conflict, this file wins.

- **No commit trailers.** No `Co-Authored-By:`, no session-link trailer, and no assistant
  name in the message. Naming a file under change (`CLAUDE.md`, `.claude/commands/`) is a
  path, not a credit, and is fine.
- **No footers** on PR bodies, issue bodies, reviews or comments: no "Generated with…"
  line, no session URL, no tool link.
- **Branches** are `type/kebab-summary` (`fix/core-release-dispatch`), named after the
  work, never `claude/…`. A session that starts on a tool-named branch renames it before
  the first push.
- **A footer injected server-side** on posting can only be repaired on a PR body: create
  the PR, then edit the body straight away, and re-read it to confirm the footer stayed
  out. Issue comments and review replies cannot be edited from a session, so put what you
  have to say in the PR body where the choice exists.

A repo's own `CLAUDE.md` may carve out a narrower exception (dotfiles-Debian keeps a
one-line disclosure marker on unattended review-thread replies); it may not widen this.

## Commits

- [Conventional Commits](https://www.conventionalcommits.org/): `type(scope): summary`.
- The author is **the human directing the session**, on a GitHub noreply address — for
  the owner, `Garrett Allen <98648590+Gerrrt@users.noreply.github.com>`. The cloud
  container's default identity is the assistant's, so set it per session.
- A user-visible change lands in that repo's `CHANGELOG.md` under `[Unreleased]` in the
  same commit, where the repo keeps one.
- Never commit engagement or case data. It lives in `~/engagements` and `~/cases`,
  outside every repo; the `.gitignore` files are only a backstop.
