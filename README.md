# DUNGEON — a first-person dungeon crawler demo for the Tandy Color Computer 3

A dungeon game demo written in 6809 assembly for the CoCo 3, made in about two hours of conversation with Claude AI.

**How to play:** the [user guide](docs/USER_GUIDE.md). **How it works:** the [technical brief](docs/TECHNICAL.md).

![Title screen](docs/images/title_screen.png)
![Walking and turning](docs/images/turn45_preview.png)

## What it is

- **Graphics:** 320×225, 16 colours. The 3D view is at top left, the info panel at top right, the message log below them, and a graphical status bar along the bottom.
- **Movement:** step by step through a procedurally generated 24×24 maze with 3-5 rooms (2×3 to 3×5 squares) on each level. You stand in the middle of each square. Each step animates through a half-step frame, and each turn through a true 45° in-between frame.
- **Light:** the torch lights 3 squares. It burns over time, one unit about every 2 seconds (100 for a fresh torch, so about 3½ minutes), whether you move or not. As it burns down the light shrinks to 2, then 1, then none. Past the light everything is black, with dark-grey dotted outlines so you can still make out the walls.
- **Monsters:** pixel-art sprites (made in [tools/sprites.py](tools/sprites.py)) of seven types — rat, snake, slime, goblin, skeleton, orc and troll — each with its own speed.
  - Asleep, monsters wander near where they started, within 3 squares. Rats and goblins wander a lot, slimes barely move, and skeletons stand guard.
  - A monster wakes when you come within 4 walking steps, or when it comes into your view.
  - Once awake it follows you along the corridors. When it reaches you it comes into your square ("THE GOBLIN IS UPON YOU!") on the side it came from, and attacks from its next turn on.
  - Your square has room for one monster on each side. You see a monster in the middle of the part of your square in view, and can fight it with the space bar, only while facing its side.
  - Monsters only attack from inside your square.
  - Each occupied side blocks that way, but you can back off through any free side. The monsters stay behind in the square you left (a second one in the square on its side), and chase you again.
  - Each attack flashes a small arrow at the middle of that edge of the view, pointing at the attacker: top for in front, the sides, or bottom for behind. Red means a hit, yellow a miss. Attacks from several sides show together.
  - You lose it beyond 8 steps; it then drifts back towards home.
- **Doors and keys:** some doors are locked, and their keys are always on the same level.
- **Traps:** you may spot one as you go, or search for them with **S**.
- **Secret doors:** each level has 3 + level/3 of them, in walls between two corridors. They look like wall. Walking into one, "THIS WALL SOUNDS HOLLOW..."; searching (**S**) beside it finds it 3 times in 4, and it becomes an ordinary door.
- **Hidden room:** every level has a sealed 3×3 room, reached only through a secret door on its right side. A spare torch lies inside, and from level 2 the level's better weapon is in there too.
- **Items:** torches and better weapons (dagger, sword, axe), and stairs down to the next level.
- **Title screen:** DUNGEON in block letters, a doorway between two torches, and "PRESS ANY KEY".
- **Between levels:** a screen shows the new level number, your kills and hit points, and waits for a key. It appears when you enter the dungeon and each time you go down the stairs.
- **Goal:** the dungeon is 10 levels deep, and the stairs on level 10 lead out to daylight, which wins the game. You have one life: if your hit points reach 0, the game is over and starts again from level 1. Both endings have their own screen.
- **Map:** a top-down map (**M**) with fog of war: dark grey walls, light grey open squares. Squares show only once you have seen them, and monsters only while they are in sight. The walls and doors on the eight squares round you always go on the map, even in the dark. Ahead, a square goes on the map when it is within the torch's light and a line of sight to it crosses only open squares. A precomputed table lists, for each square in the view cone, the squares those lines cross. Nothing behind a wall is revealed.
- **Keys while drawing:** a key tapped while a move is still being drawn is remembered and acted on next, so quick taps aren't lost.
- **Between key presses:** the world keeps going. The torch flickers, monsters in view stir, and nearby monsters close in.

![Monsters](docs/images/monsters_preview.png)
![Torch light](docs/images/light_preview.png)
![Map with fog of war](docs/images/fog_preview.png)
![A whole 24x24 level](docs/images/big_map.png)
![Level screens](docs/images/level_screen.png)
![Death and victory](docs/images/end_screens.png)
![Monsters in your square](docs/images/in_your_square.png)
![Attack indicators](docs/images/attack_indicator.png)

## Running it

The game needs a **CoCo 3 with 512K**: the two 320×225 screens sit in the upper memory banks.

| File | Use |
|---|---|
| [release/DUNGEON.dsk](release/DUNGEON.dsk) | RS-DOS disk. Type `LOADM"DUNGEON"`; it starts by itself. |
| [release/DUNGEON.BIN](release/DUNGEON.BIN) | The same program as a plain DECB binary. |

In XRoar, select a CoCo 3 with 512K of RAM and an RGB monitor (`-machine coco3 -ram 512 -tv-input rgb`).

### Keys

| Key | Action |
|---|---|
| ↑ / ↓ | walk forward / step back; walking into a monster's square puts you in it, face to face (a monster already in your square blocks that side) |
| ← / → | turn left / right |
| Space | attack the monster on the side of your square you face |
| M | map on/off |
| T | smooth steps (in-between frames) on/off |
| ? or H | help |
| S | search for traps and secret doors |

## How it works

- **Memory:**
  - The program sits at `$0E00`, and its font loads as a second block at `$5C00`. At start the font is split into a 1K table at `$0400`; the journal is at `$0800` and the stack at `$0C00-$0DFF`, in low RAM that BASIC no longer needs.
  - The level's arrays (map, objects, monster hit points, seen, distance, what a monster stands on, home) are 576 bytes each, from `$4BC0` up to `$6000` with a 1152-byte queue.
  - The 3D view tables (about 4K) load as a third block into physical page `$3B`. They are assembled for `$E000`, and the view drawing maps that page there while it draws.
  - The two screens are 5 MMU pages each (`$30-$34` and `$28-$2C`). They are mapped at `$6000-$FDFF` and flipped at vertical blank.
  - A small text journal replays log text and status-bar changes onto the other screen.
- **3D view:**
  - [tools/gen3d.py](tools/gen3d.py) precomputes, for each of three viewpoints (standing, mid-step and the 45° turn), the cells around the eye far to near. For each cell it stores the screen columns of every face the eye can see: wall heights in 8.8 fixed point, door columns and corner flags.
  - At run time the 6809 only looks up the map, adds, compares and shifts. Walls are drawn column by column, with matching columns merged into rectangles.
  - Painter's order on a grid comes from sorting cells by Manhattan distance from the eye.
- **Monsters:** each type has its own pace. When a type's turn comes, a breadth-first flood fill measures the walking distance from you to every square within 9 steps, and each awake monster steps to a neighbouring square nearer to you. A sleeping monster may instead take a random step (its type's chance in 8), staying within 3 squares of its home square.
- **ROM pack:** up to 0.15, [src/cart.asm](src/cart.asm) unpacked the program with LZSS ([tools/lzss.py](tools/lzss.py)) from a 16K pack. The game has since outgrown it and comes on disk only.
- **6309:** on a 6309 the game switches to native mode, and copies the message log with `TFM`.

## Building

Python 3 (with Pillow for the preview tools) is all you need. The assembler is included.

```
python3 tools/build.py          # regenerate view tables, assemble, write release/
python3 tools/autopilot.py 200  # play 200 key presses in the emulator, checking levels
python3 tools/capturn.py        # render a walk-and-turn sequence to docs/images
```

| Tool | What it does |
|---|---|
| [tools/asm6809.py](tools/asm6809.py) | a small two-pass 6809 assembler (the subset this game uses) |
| [tools/emu.py](tools/emu.py) | a minimal 6809 emulator with GIME MMU, used for testing |
| [tools/gen3d.py](tools/gen3d.py) | view tables, spliced into [src/dungeon.asm](src/dungeon.asm) |
| [tools/mkimages.py](tools/mkimages.py) | assembles and writes the `.BIN` and `.dsk` (and a packed `.ccc` ROM pack, while the game still fits 16K: it no longer does) |
| [tools/cmpcycles.py](tools/cmpcycles.py) | rough cycle count per key press |

## Licence

GPL-3.0-or-later; see [LICENSE](LICENSE).
