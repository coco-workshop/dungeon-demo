# Test programs

Small standalone CoCo 3 programs (not part of the game) written to
check how the GIME behaves for the game's split screen: 16-colour
graphics on top, 80-column text below. Each folder builds with lwasm
(`build.sh`) and holds its `.BIN` and an RS-DOS `.DSK`; run with
`LOADM"NAME":EXEC`. Licence: GPL-3.0-or-later.

| Folder | Program | What it tests |
|---|---|---|
| [split40](split40) | SPLIT40 | Ways of switching from graphics to 40-column text at the split (from the split redesign; the game later went to 80 columns). |
| [splitsnd](splitsnd) | SPLITSND, SPLITG | The split and sampled sound sharing the GIME timer: SPLITSND a minimal version with one FIRQ handler; SPLITG the game's own split and sound timer code over colour bars. Both on one disk. |
| [gzsplit](gzsplit) | GZSPLIT | Five ways of switching from graphics to 80-column text, as the game does, with the memory round the screen labelled with its own address so that text fetched from the wrong place says where it came from. Written for the GIME-Z problem (see the CHANGELOG's known issues). |
| [gzdiag](gzdiag) | GZDIAG | What the GIME's interrupt flags ($FF93) read in a FIRQ handler set up as GZSPLIT's, counted per frame and drawn in the graphics, with a guard against a FIRQ storm. |

Each program's source starts with a description of its keys and what
its screen shows.
