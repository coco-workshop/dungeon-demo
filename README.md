# Dungeon Escape — a first-person dungeon crawler demo for the Tandy Color Computer 3

A dungeon game demo written in 6809 assembly for the CoCo 3, made in conversation with Claude AI.

**How to play:** the [user guide](docs/USER_GUIDE.md). It, and this page, have no spoilers.

![Title screen](docs/images/title_screen.png)
![Walking and turning](docs/images/turn45_preview.png)

## What it is

- **A 3D dungeon** on a 320×225, 16-colour screen: the view at top left, an info panel at top right, a message log below them and a status bar along the bottom.
- **Ten levels**, each a new random maze of corridors and rooms, with doors, locked doors and keys, traps and secret doors. Find the stairs down on each.
- **Light:** your torch burns down as time passes, and the dark closes in.
- **Eleven kinds of monster** that live in real time: they wander, wake, and hunt you through the corridors, each kind at its own pace. Fights happen inside your square, a monster on each side.
- **A map** that fills in as you explore, showing only what you've seen, with a legend.
- **Sound and music:** doors that creak, blows that land, and music on the title, each level and the end, through the CoCo's own sound. With 512K, footsteps, fights, bumps, pickups, discoveries and deaths use sampled sounds, and you can hear monsters nearby.
- **Smooth steps and turns**, which you can switch off for speed, and **help** on two pages.
- **Faster on a 6309**, if your CoCo 3 has one.

![Monsters](docs/images/monsters_preview.png)
![Torch light](docs/images/light_preview.png)
![Map with fog of war](docs/images/fog_preview.png)
![Monsters in your square](docs/images/in_your_square.png)
![Attack indicators](docs/images/attack_indicator.png)
![Level screens](docs/images/level_screen.png)

## Running it

The game needs a **CoCo 3 with 128K** or more.

| File | Use |
|---|---|
| [release/DUNGEON.dsk](release/DUNGEON.dsk) | RS-DOS disk. Type `LOADM"DUNGEON"`; it starts by itself. It also holds `SOUNDS.DAT`, the sampled sounds, which the game reads itself on a 512K machine (it takes a few seconds from a floppy). |
| [release/DUNGEON.BIN](release/DUNGEON.BIN) | The same program as a plain DECB binary (without the disk's SOUNDS.DAT it plays only the simpler sounds). |

In XRoar, select a CoCo 3 and an RGB monitor (`-machine coco3 -tv-input rgb`; `-ram 128` or `-ram 512` both work).

### Keys

| Key | Action |
|---|---|
| ↑ / ↓ | walk forward / step back (walk into a door to open it, or into a monster's square to fight it) |
| ← / → | turn left / right |
| Space | attack the monster on the side of your square you face |
| S | search for traps and secret doors |
| M | map on/off |
| T | smooth steps on/off |
| N | sound on/off |
| L | the map's legend (while the map is up) |
| ? or H | help |

## For programmers

How it works (the 3D view, drawing fast, sprites, memory, the disk and the 6309) is in the [technical brief](docs/TRICKS.md), which has no spoilers. How to build and change it, and all the numbers, are in [docs/TECHNICAL.md](docs/TECHNICAL.md). That page, the source and the [changelog](CHANGELOG.md) are **full of spoilers**.

## Licence

Software GPL-3.0-or-later; see [LICENSE](LICENSE). Documentation CC BY-SA 4.0. One sound, the door's creak, is cut from a recording under the Pixabay Content License, not these licences: see [tools/samples](tools/samples/README.md).
