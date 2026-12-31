# linux-desktop/ — the opt-in Linux desktop

The Linux twin of the Mac's AeroSpace + JankyBorders + sketchybar + Ghostty and the
Windows host's GlazeWM + Zebar + Windows Terminal: tiled windows with a coloured border
ring, the three-island bar up top, a translucent Tokyo Night terminal. The same files on
every distro, and on FreeBSD; only the package names differ, and those live in each OS repo.

Off by default. On an OS repo that supports it:

```bash
./bootstrap.sh --desktop                # install, enable xrdp, link
./bootstrap.sh --links-only --desktop   # relink only
sudo passwd "$USER"                     # RDP needs a password; a key-only account has none
```

Then connect any RDP client to the box. An RDP login opens the desktop directly: `alt-enter`
opens a terminal, and so does the icon in the menu bar at the top edge. On the
console, pick **i3** at the login screen.

`--desktop` opens TCP 3389 in firewalld where firewalld is running, and it is skipped
under WSL, where Windows is the desktop.

| Piece | File | Mac / Windows twin |
| --- | --- | --- |
| tiling WM + border ring | `i3/` → `~/.config/i3` | AeroSpace + JankyBorders / GlazeWM |
| bar (3 islands) | `polybar/` → `~/.config/polybar` | sketchybar / Zebar |
| compositor | `picom/` → `~/.config/picom` | (built into macOS / DWM) |
| terminal | `alacritty/`, `ghostty/` → `~/.config/…`; `i3/term` picks | Ghostty / Windows Terminal |
| session | `xsession` → `~/.xsession` | — |
| a menu bar when the pointer touches the top edge | `i3/host-panel` (xfce4-panel, set up here unless the distro does) | the macOS menu bar |
| screen fit | `i3/display-mode`, `i3/display-setup`, `i3/screen-watch`, `i3/spice-agent` | (automatic) |

## Two ways in, one set of configs

`i3/gl-mode` reads the OpenGL renderer at session start and the rest follows it:

| Opened through | GL | Compositor | Terminal |
| --- | --- | --- | --- |
| **RDP (xrdp)** | none (llvmpipe) | picom `xrender`: translucency, no blur | Alacritty |
| **SPICE console, VirGL display** | real (virgl) | picom `glx`: blur + translucency | Ghostty if installed, else Alacritty |

`DOTFILES_DESKTOP_GL=1` or `=0` in `~/.profile` forces either mode.

## Keys (Alt, the same as AeroSpace)

`alt-hjkl` focus · `alt-shift-hjkl` move · `alt-u/p/o/i` resize · `alt-r` resize mode ·
`alt-v` split direction · `alt-f` fullscreen · `alt-shift-space` float · `alt-shift-q`
close · `alt-1..5` workspace · `alt-shift-1..5` move there · `alt-a/s` prev/next ·
`alt-d` back-and-forth · `alt-enter` terminal · `alt-space` drop-down terminal ·
`alt-/` launcher (rofi) · `alt-shift-r` reload.

Over RDP the client has to pass Alt through. From the Mac, Option is Alt. From Windows,
`alt-tab` stays on the host unless the RDP window is full screen.

## Per-box settings

Files under `~/.config/dotfiles/`, one value each; press `alt-shift-r` after a change.

| File | Value | Environment override |
| --- | --- | --- |
| `desktop-dpi` | `120` = 125%, `144` = 150%, `192` = 200% | `DOTFILES_DESKTOP_DPI` |
| `desktop-resolution` | `1920x1080`, or `auto` for the display's preferred mode | `DOTFILES_DESKTOP_RES` |
| `desktop-wallpaper` | a path to a picture; default is the distro's own (on Void, its logo on the dark background), or one drawn from the palette | — |
| `desktop-logo` | `dotgibson` for the dotgibson mark at the left of the bar; default is the distro's logo | — |
| `desktop-terminal` | `ghostty` or `alacritty`; default is by GL, as in the table above | — |

## Why these choices

- **X11, not Wayland.** xrdp serves an X session, so the layer has to work on X.
- **Two picom configs.** Blur on the CPU makes every frame expensive, so only a GL session
  gets it.
- **Ghostty draws its own ring.** i3's border is square and picom can only trim the outside
  of it, so `ghostty/ring.css` draws the Mac's round one and i3 leaves those windows alone.
  Every other window keeps i3's ring and the smaller corner radius that suits it.
- **Colours are generated** from `theme/palette.toml` by `make gen-theme`, like every other
  themed file in Core. Do not type a hex here.

## The bar against the parity contract

`polybar/config.ini` follows [`desktop/PARITY.shared.md`][parity]: three islands, the same
modules in the same order, the same colours and load thresholds. Where it differs:

- **deliberate:** the distro's logo, or the dotgibson mark; battery only when one exists; the power menu is
  lock · logout · restart · shutdown (no sleep on a VM); no caffeinate.
- **gap:** polybar bars do not shrink to their content, so each bar is transparent and only
  bounds the space its island may use. The modules paint the island, and the rounded ends
  are glyphs from `polybar/fonts/dotgibson-caps.otf` (`gen-caps.py` writes it), as is the
  dotgibson mark.

[parity]: https://github.com/dotgibson/dotfiles-core/blob/main/desktop/PARITY.shared.md
