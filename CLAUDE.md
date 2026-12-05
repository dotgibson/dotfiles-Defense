# CLAUDE.md — dotfiles-Defense

Project memory for Claude Code, auto-loaded every session. The rules every dotgibson
repo shares (the system and its layers, `core/` being read-only, the `make` vocabulary,
no tooling attribution, commit conventions) are vendored from Core and pulled in here:

@core/CLAUDE.fleet.md

This file says only what is true of this repo. For the Core rules that are not fleet-wide
(the load order, the manifest contract) see dotfiles-core's
[`README.md`](https://github.com/dotgibson/dotfiles-core/blob/main/README.md) and
[`CONTRIBUTING.md`](https://github.com/dotgibson/dotfiles-core/blob/main/CONTRIBUTING.md).

## What this repo is

`dotfiles-Defense` is the **defensive (blue) Role layer** of the dotfiles system
(Core → OS-native → Role). It is the mirror of `dotfiles-Offense`: detection
engineering & investigation instead of offense — hunt/triage tooling,
version-controlled detection content, and a Dockerized detection lab. It is
**distro-agnostic**: host tools come from the OS-native layer, heavy stack in
containers.

## The rule that bites

- `core/` is vendored Core and read-only here (see the fleet rules above).
- The loader adds a **`defense` stage** (`… os defense local`) — band 85, linked as
  `85-defense.zsh`. Keep blue config there, not in `core/`.
- **Case/evidence data NEVER lives in the repo.** It lives in `~/cases/`; the
  `.gitignore` is only a backstop. `mkcase` scaffolds outside the repo.
- **Red vs blue is a split, not a merge.** Attacker-authored detections stay in
  Offense's `PURPLE-TEAM.md`; defender-authored capability lives here. Cross-link.

## Where things are

- `defense/defense.zsh` — role layer: `HAVE_*` detection, `mkcase`/`gocase`/`note`, `siemup`/`siemdown`
- `defense/templates/` — `case.md` / `hunt.md`
- `detections/` — `sigma/`, `sysmon/`, `network/`, `siem/`
- `docker/` — the detection-lab compose stack(s)
- `DEFENSE-METHODOLOGY.md` — ATT&CK → data-source → detection map
- `bootstrap.sh` — symlinks Core + defense, writes the loader, checks docker
- `core/` — vendored Core (read-only here)
