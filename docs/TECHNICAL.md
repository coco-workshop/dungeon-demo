# DUNGEON: technical brief

How a 1.79 MHz 8-bit computer draws a first-person 3D dungeon, with real-time monsters and a ten-level game, on one floppy disk (and, until it outgrew it, a 16K ROM pack). To play, see the [user guide](USER_GUIDE.md). Text CC BY-SA 4.0.

| | |
|---|---|
| Machine | CoCo 3: 6809 at 1.79 MHz, GIME graphics, 512K, no sprites, no blitter |
| Screen | 320×225, 16 colours; the 3D view is 192×128 |
| A view | about 180,000 cycles (0.1 s) for a corridor; a monster close up adds 20,000-57,000 |
| A step or turn | two views (the in-between frame and the new one), the text and the status bar: about 0.22 s; with smooth steps off (**T**), one view |
| 6309 | found at start-up and switched to native mode |
| Disk | `DUNGEON.BIN`, 20K in four blocks; `LOADM` alone starts it |
| Source | one 7,000-line assembly file and seventeen Python tools |

**Contents:** [The 3D view](#the-3d-view) · [Drawing fast](#drawing-fast) · [Sprites](#sprites) · [Text and the two screens](#text-and-the-two-screens) · [Memory](#memory) · [The 6309](#the-6309) · [The disk and the ROM pack](#the-disk-and-the-rom-pack) · [The world](#the-world) · [The map's fog](#the-maps-fog) · [Odds and ends](#odds-and-ends) · [Tools](#tools) · [Building and changing it](#building-and-changing-it) · [What we learned](#what-we-learned)

## The 3D view

**Do the geometry in Python.** You only ever stand in the middle of a square, facing one of four ways, or (while moving) half a step forward or half-way through a turn. That is three viewpoints. [tools/gen3d.py](../tools/gen3d.py) works out, for each one, every square that could be in view and every wall face of it the eye could see. For each face it stores:

- its first and last screen columns, and its height at the first column and how much that changes per column, in 8.8 fixed point;
- where a door in it would go, and which of its ends need a corner line.

At run time the 6809 never projects anything. For each square it looks up the map, and for each face of a wall it adds, compares and shifts.

**Painter's order on a grid.** The squares are sorted far to near by Manhattan distance from the eye, so nearer walls are simply drawn over farther ones. On a grid of square cells viewed from a cell's centre, that order is always right.

**Three viewpoints, one routine.** The step and turn frames are just other tables. A turn shows a true 45° view, not a slide. The camera sits one square behind your eye, with the near plane at your eye, so the walls beside you show as they would to someone standing in the middle of the square.

**Light is a table too.** Each face is tagged with how far away it is (one of five bands). The torch's reach picks one of four little tables of what colour each band's walls are. Out of reach, walls are black with dotted outlines.

**The floor grid is made at start-up.** The dotted lines on the floor and ceiling are 52 segments across the three viewpoints. The pack keeps only their end points, 9 bytes each. At start-up, GridGen steps along each one and writes out a screen address for every fourth pixel: 490 dots, 2.3K. Drawing them is then a list of `AND`s.

## Drawing fast

**Blast with the stack.** Wide rectangles (the floor, the ceiling and the middle of each wall) are filled a row at a time by `PSHU D,X,Y`: 6 bytes per 11 cycles, nearly twice as fast as `STD`. The U stack pointer is pointed just past the row, and the code jumps into an unrolled run of pushes at the point that leaves the right number.

**One kernel per width.** Rectangles 2 to 11 bytes wide each have their own unrolled loop of pushes. Python writes all ten of them.

**A wall is a rectangle and two slivers.** A side wall gets shorter as it goes away, so it used to be drawn column by column. Now the rows every column shares are one fast rectangle, and each column adds only its own top and bottom slivers, written straight to the screen.

**Measure before you believe.** An extra pass that worked out which wall columns were hidden behind nearer ones, to skip drawing them, cost more than it saved, so it went. The profiler ([tools/prof.py](../tools/prof.py)) adds up cycles by routine over a scripted game, and decided most of these changes.

## Sprites

Monsters and objects are lists of rectangles in a 256×256 box, scaled to the size of the square they stand in:

```
* x0,y0,x1,y1 (256ths of the box), colour ($01 = the monster's own)
shgob   fcb     55,21,201,78,$01
        fcb     37,156,201,164,$55
        ...
        fcb     $FF
```

**Pixel art, turned into rectangles.** Each monster is drawn as text in [tools/sprites.py](../tools/sprites.py), 14×36 to 32×16 art pixels, so that they come out square on screen. A greedy cover turns the art into rectangles, colour by colour, biggest first. A rectangle may run under a part that is drawn later, such as an eye, so the body is one or two big rectangles rather than dozens: 28 to 53 rectangles for each monster.

**One shape, two uses.** The same rectangle list draws a monster at any distance, so there is no table of pre-shrunk images. `$01` is replaced by the monster's colour, and in the dark only the yellow parts (the eyes) are drawn.

## Text and the two screens

**Double buffering by MMU.** There are two screens of five 8K pages each. The one being drawn is mapped at `$6000-$FDFF`, and they are swapped by changing the GIME's start address at vertical blank.

**Write text once, replay it.** The message log and the status bar change on both screens. Rather than draw everything twice, each change is written to a small journal, 1K, and replayed onto the other screen after the swap.

**A small font that's quick to colour.** The letters are 5×7 dots in 6×8 cells, as in The Long Dusk ([tools/genfont.py](../tools/genfont.py)), so a line of the log holds 52 characters and the panel 20. The font is stored as 1 bit per dot. At start-up each row is split into its left 4 dots and its next 2, as offsets into two little tables made from the current colours: 4 dots become two bytes of colour, 2 dots one. A character row is then two loads and two stores (a word and a byte), with all eight rows unrolled. `tcol` is a byte column, and PutChar moves it on by 3.

**Scrolling the log** copies up to 160 bytes per text row with an unrolled run of `PULU D,Y` and stores, entered at the right point for the line's length.

## Memory

The 6809 sees 64K through the GIME's MMU, eight 8K windows onto the machine's 512K.

### What the 6809 sees

| Address | What's there |
|---|---|
| `$0000-$03FF` | BASIC's, left alone |
| `$0400-$07FF` | the font, split into nibbles at start-up (1K) |
| `$0800-$0BFF` | the text journal (1K) |
| `$0C00-$0DFF` | the stack |
| `$0E00-$49DF` | the program and its variables |
| `$4BC0-$5FFF` | the level: seven 576-byte arrays (map, objects, monster hit points, seen, distance, what a monster stands on, its home) and a 1,152-byte queue. The font loads at `$5C00` and is split before the first level is made over it |
| `$6000-$FDFF` | the screen being drawn (five pages) |
| `$C000-$DFFF` | while the 3D view is drawn: **the view work page** instead (below) |
| `$E000-$FDFF` | while the 3D view is drawn, or the help is shown: **the view data page** instead |
| `$FE00-$FFFF` | the constant page and hardware |

### What's in the pages

| Pages | What |
|---|---|
| `$28-$2C` and `$30-$34` | the two screens, 36,000 bytes each |
| `$38-$3A` | the program, variables and level (`$0000-$5FFF`) |
| `$3B` | **the view data page**: view tables, floor grid end points, monster sprites, the help pages |
| `$3C` | **the view work page** (RAM only): the floor grids' dots and every face's column heights, made at start-up |

**Borrow the top of the screen window.** The 3D view only draws rows 0-127, which are below `$B000`. While it draws, the top two pages of the screen window (`$C000` and `$E000`: the log's and the status bar's rows) are switched to the view's work and data pages. Everything the view needs is then in reach, without taking an address from the program. The help pages are printed into rows 0-127 too, so their text can live in the data page.

**Work it out once.** Each wall face's column heights used to be stepped in 8.8 fixed point every time it was drawn. HtGen works them all out at start-up into the work page (1.7K), and each face's record then points to its table and holds its shortest column.

**One byte for a home.** A monster that wanders keeps to within 3 squares of home. A 24×24 square's number needs two bytes, so the home is kept as where it is *from the monster*: (dx+8)×16 + (dy+8), moved each time the monster steps.

## The 6309

The 6309 runs 6809 code, and more of it in native mode, where most instructions take a cycle or two less. At start-up the game tries `CLRD`: a 6309 clears D, but a 6809 ignores the prefix byte and clears only A. If B is clear too, it's a 6309, and `LDMD #1` switches on native mode. Native mode pushes more registers on an interrupt, which doesn't matter here: interrupts are always off.

Where a 6309 instruction does a job better, the game uses it when it can: the message log is scrolled with `TFM X+,Y+`, which copies a row at 3 cycles a byte (the 6809 code takes about 5.5). The big fills stay as they are: pushing 6 bytes with `PSHU` is still faster than `TFM`.

The test emulator can pretend to be a 6309 for those instructions, and the screens it shows come out the same byte for byte either way.

## The disk and the ROM pack

**`LOADM` starts it.** The binary's last block is three bytes for `$0167`, the hook BASIC calls when it is about to print `OK`: a jump to the game. So `LOADM"DUNGEON"` alone starts it, and `EXEC` still works. The game puts the hook back first thing.

**Pack it.** Up to 0.15 the game also came as a 16K ROM pack. The program, the font and the view data are packed with LZSS ([tools/lzss.py](../tools/lzss.py)), choosing the cheapest way to say everything. The stream is a flag byte per eight items: a literal byte, or two bytes of a match (distance up to 4,095 back, 3 to 18 bytes long). The unpacker in [src/cart.asm](../src/cart.asm) is 99 bytes, including the code to start the game. 19.1K goes into 15.8K.

**The last 256 bytes aren't there.** The pack is mapped at `$C000-$FEFF`, but a CoCo 3 shows RAM at `$FE00-$FEFF` while the GIME's MC3 bit is on, and BASIC turns it on for its interrupt vectors. Once the pack grew into that page, the unpacker read garbage there, and the floor grid's dots landed all over the screen. The unpacker now turns MC3 off first, and the test emulator reads that page as RAM unless MC3 is off, so it catches the bug.

**Keep the pack small, until you can't.** When the pack was full, three changes made room: the floor grid became end points expanded at start-up, which saved 1.8K; the monster sprites moved to the view data page; and the status bar kept small, simple icons of the monsters. The help pages and the new font finally didn't fit. The build still makes a ROM pack if the game ever fits again.

## The world

**Levels.** Each level is a random maze of 11×11 cells on the 24×24 grid, made by a depth-first search. It then gets:

- 30 extra openings, so there are loops;
- 3 to 5 rooms;
- a sealed 3×3 hidden room, carved before the maze so the maze goes round it;
- secret doors in walls between two corridors, one of them on the hidden room's right side;
- doors only in corridors, locked doors, and their keys.

Keys only go where a flood fill from the start can reach without them, and the stairs, in the far quarter, are always on the maze itself.

**Real time.** The game waits for a key by watching for vertical blank, 60 times a second. Between key presses it runs the world: the torch flickers and burns, monsters in view stir, and each monster type moves at its own pace (every 30 to 100 sixtieths of a second).

**Chasing.** When a type's turn comes, a breadth-first flood fill measures the walking distance from you to every square within 9 steps. Each awake monster steps to a neighbour that is nearer to you.

**Fighting inside a square.** Your square has a slot on each side. A monster that reaches you moves out of the map into the slot on its side, and walking into a monster's square takes it into the slot ahead of you. When you leave, it is put back on the map, in the square you left.

## The map's fog

What goes on the map is worked out from the map itself, not from the 3D picture. Your facing and the torch's reach pick the squares that could be in view: up to 3 ahead, in the view cone. For each of these, gen3d.py has stored a few lines of sight. Each line starts at the camera behind you, goes through your square, and ends at the square's centre or one of its near corners. The table lists the squares each line crosses.

A square goes on the map if one of its lines crosses only open squares. The eight squares around you always do. It costs about 5,000 cycles a step, and nothing behind a wall is ever shown.

## Odds and ends

**Random numbers.** A 16-bit Galois shift register, stepped 8 times per byte. It is seeded by how long you take to press a key on the title screen.

**Keyboard.** The keyboard is polled; interrupts are off the whole time. It is also glanced at while each move is drawn, between squares of the view and at each screen swap. A key pressed then is remembered and acted on next, so quick taps aren't lost.

**Torch flicker for nothing.** At low fuel, the walls dim now and then by changing one palette register, `$FFB4`, so nothing is redrawn. It is left alone while the map is up, where that colour is the floor.

## Tools

Everything is built by Python scripts in the repository; no other tools are needed.

- **Its own 6809 assembler**, in under 130 lines ([tools/asm6809.py](../tools/asm6809.py)). It refuses a label defined twice.
- **Generators:** view tables, floor grids and the line-of-sight table ([tools/gen3d.py](../tools/gen3d.py)), the monster sprites from pixel art ([tools/sprites.py](../tools/sprites.py)), and the font ([tools/genfont.py](../tools/genfont.py)).
- **A test emulator** ([tools/emu.py](../tools/emu.py)): 6809, GIME MMU, keyboard and vertical blank, and the few 6309 instructions the game uses. It treats the pack's last page as the real machine does. [tools/loadgame.py](../tools/loadgame.py) starts the game in it the way `LOADM` (or the ROM pack) would.
- **Robot players.** [tools/autopilot.py](../tools/autopilot.py) plays hundreds of key presses, checking every level it makes and stopping if the program goes astray. [tools/stress.py](../tools/stress.py) fills memory with random bytes first, as a real machine would have, and presses random keys at random moments.
- **A view comparer** ([tools/viewdiff.py](../tools/viewdiff.py)) draws the same views with two builds and compares them byte for byte. Every speed-up was checked with it.
- **A profiler** ([tools/prof.py](../tools/prof.py)) and a cycle counter ([tools/cmpcycles.py](../tools/cmpcycles.py)).
- **Screenshot tools** ([tools/cap3d.py](../tools/cap3d.py), [tools/capturn.py](../tools/capturn.py)), which made the pictures in these documents.

## Building and changing it

Python 3, with Pillow for the pictures, is all you need.

```
python3 tools/build.py          # generate the tables and sprites, assemble, write release/
python3 tools/autopilot.py 200  # play 200 key presses in the emulator, checking levels
python3 tools/capturn.py        # pictures of a walk and a turn
```

| To change | Edit |
|---|---|
| the monsters' looks | the art in [tools/sprites.py](../tools/sprites.py) (letters are colours; `M` is the monster's own) |
| monster hit points, damage, colour, speed, wandering | `mhpini`, `mdmg`, `mcolor`, `mper`, `wchance` in [src/dungeon.asm](../src/dungeon.asm) |
| weapons | `wdmg` and `wnames` |
| how many monsters, traps, doors and secret doors | `Generate` (`gn_cnt` and the counts above each placing loop) |
| the number of levels | `LASTLV` |
| how fast the torch burns | `Idle`: one unit every 128 ticks (`anda #127`) |
| the view's geometry, light bands, floor grid | [tools/gen3d.py](../tools/gen3d.py) |
| messages | the `m_` strings at the end of [src/dungeon.asm](../src/dungeon.asm) |
| the help pages | `hlp1` and `hlp2` (lines of x, row, colour and text) |
| the letters | [tools/genfont.py](../tools/genfont.py) |

The parts of `dungeon.asm` between `--- ... begin (generated by ...) ---` and `--- ... end ---` are rewritten by every build.

## What we learned

- A stepped, grid-locked 3D view is mostly a lookup problem. Put the trigonometry in the build, and leave only addition for the 6809.
- Reach for the stack pointer when filling memory.
- Measure, then optimise. The clever overdraw pass was slower than the overdraw.
- Test on something that complains. My first emulator was kinder than a CoCo 3 about the pack's last page, and a real machine showed the bug first, as stray pixels.
- Estimate, then measure. Two speed-ups that looked big on paper (mirroring the bottom half of the view, and working out wall heights once) came to nothing and to 4%. The biggest saving is the cheapest: drawing fewer frames.
- Base game rules on the map, not the picture. The fog of war got simpler, faster and more correct once it stopped looking at what had been drawn.
