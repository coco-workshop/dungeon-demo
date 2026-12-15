# Dungeon Escape — a first-person dungeon crawler demo for the Tandy Color Computer 3

A dungeon game demo written in 6809 assembly for the CoCo 3, made in conversation with Claude AI.

**How to play:** the [user guide](docs/USER_GUIDE.md). It, and this page, have no spoilers.

![Title screen](docs/images/title_screen.png?v=0.25.0)

## What it is

- **A 3D dungeon** in 16 colours with sharp 80-column text below it: the view at top left and a panel of pictures at top right (health, torch, what you carry, what's ahead, a compass), then, below a split in the screen, the GIME's own text: a seven-line message log, the Ahead line and a status line.
- **Ten levels**, each a new random maze of corridors and rooms, with doors, locked doors and keys, traps and secret doors. Find the stairs down on each.
- **Light:** your torch burns down as time passes, and the dark closes in; fight without it and you miss more. Carry up to three spare torches and light one when you choose.
- **Healing potions:** one on every level, two deeper down; carry up to three and drink one when you need it.
- **Eleven kinds of monster** that live in real time: they wander, wake, and hunt you through the corridors, each kind at its own pace. Fights happen inside your square, a monster on each side.
- **A map** that fills in as you explore, showing only what you've seen, with a legend.
- **Sound and music** through the CoCo's own sound: music on the title, each level and the end, and an effect for nearly everything that happens. On a 512K machine, started from the disk, every effect is a sampled sound (footsteps, doors, blows, a torch catching) and you can hear monsters nearby; on 128K they are simpler.
- **Smooth steps and turns**, which you can switch off for speed, and **help** on two pages.
- **Your time:** the status line and the end screen show how long your game has taken, counting only play (not the menu, help, pause or level screens).
- **Only what your torch shows:** past its light you see one square of outline, then darkness.
- **Faster on a 6309**, if your CoCo 3 has one.

![The game screen](docs/images/game_screen.png?v=0.25.0)
![The map, with only what you've seen](docs/images/fog_preview.png?v=0.25.0)

## Running it

The game needs a **CoCo 3 with 128K** or more.

| File | Use |
|---|---|
| [release/DUNGEON.DSK](release/DUNGEON.DSK) | RS-DOS disk. Type `LOADM"DUNGEON"`; it starts by itself. `DUNGEON.BIN` is a small loader: it shows the title at once and reads the rest (`TITLE.DAT`, `GAME.BIN` and, on a 512K machine, `SOUNDS.DAT`, the sampled sounds) with a bar that fills as it goes. `DUNGEON.SAV` is where **K** saves your game. |
| [release/GAME.BIN](release/GAME.BIN) | The game itself as a plain DECB binary, to `LOADM` without the loader (from a disk with SOUNDS.DAT it still reads the sounds itself; without the disk's DUNGEON.SAV it can't save). |

In XRoar, select a CoCo 3 and an RGB monitor (`-machine coco3 -tv-input rgb`). `-ram 128` plays the game; `-ram 512`, with the disk, also gives the sampled sounds.

### Keys

| Key | Action |
|---|---|
| ↑ / ↓ | walk forward / step back (walk into a door to open it; walk into a monster's square to fight it) |
| ← / → | turn left / right |
| Space | attack the monster on the side of your square you face |
| S | search for traps and secret doors |
| U | unlock the locked door ahead (uses a key) |
| P | drink a healing potion |
| T | light a spare torch |
| M | map on/off |
| Enter or F1 | the game menu: save, load, help, sound on/off, smooth steps on/off |
| K / L | save / load (press twice; to `DUNGEON.SAV` on the game's disk); while the map is up, L is the map's legend |
| Break | pause |
| ? or H | help (two pages) |

## For programmers

How it works (the 3D view, drawing fast, sprites, the split screen, memory, the disk and the 6309) is in the [technical brief](docs/TRICKS.md), which has no spoilers. How to build and change it, and all the numbers, are in [docs/TECHNICAL.md](docs/TECHNICAL.md). That page, the source and the [changelog](CHANGELOG.md) are **full of spoilers**.

## Licence

Software GPL-3.0-or-later; see [LICENSE](LICENSE). Documentation CC BY-SA 4.0. One sound, the door's creak, is cut from a recording under the Pixabay Content License, not these licences: see [tools/samples](tools/samples/README.md).
