# Dungeon Escape: technical brief

How a 1.79 MHz 8-bit computer draws a first-person 3D dungeon, with real-time monsters and a ten-level game, on one floppy disk. No spoilers. To play, see the [user guide](USER_GUIDE.md); to build or change the game, and for all the numbers, see [TECHNICAL.md](TECHNICAL.md), which has spoilers. Text CC BY-SA 4.0.

| | |
|---|---|
| Machine | CoCo 3: 6809 at 1.79 MHz, GIME graphics, 512K, no sprites, no blitter |
| Screen | split: 320×128 graphics in 16 colours (the 3D view is 192×128), then 9 rows of the GIME's own 80-column text |
| A view | about 180,000 cycles (0.1 s) for a corridor; a monster close up adds 20,000-57,000 |
| A step or turn | two views (the in-between frame and the new one), the panel and the text: about 0.2-0.27 s; with smooth steps off (in the menu), one view. Keys pressed ahead skip the in-between frame, and a plain move with another key already waiting leaves out its final view |
| 6309 | found at start-up and switched to native mode |
| Sound | a FIRQ for the 6-bit DAC: the effects sampled, at 5,000-8,000 samples a second; the music synthesized, at 3,000 |
| Disk | `DUNGEON.BIN`, a 1K loader, which `LOADM` alone starts; `TITLE.DAT`, the title's picture (3.4K); `GAME.BIN`, the game, 31K in nine blocks; `SOUNDS.DAT`, 88K of sampled sounds; `DUNGEON.SAV`, 4.75K for a saved game |
| Source | 11,000 lines of assembly in fifteen files, and twenty-five Python tools |

**Contents:** [The 3D view](#the-3d-view) · [Drawing fast](#drawing-fast) · [Sprites](#sprites) · [Text and the two screens](#text-and-the-two-screens) · [Memory](#memory) · [The 6309](#the-6309) · [Sound](#sound) · [The disk](#the-disk) · [The world](#the-world) · [The map's fog](#the-maps-fog) · [Odds and ends](#odds-and-ends) · [Tools](#tools) · [What we learned](#what-we-learned)

## The 3D view

**Do the geometry in Python.** You only ever stand in the middle of a square, facing one of four ways, or (while moving) half a step forward or half-way through a turn. That is three viewpoints. [tools/gen3d.py](../tools/gen3d.py) works out, for each one, every square that could be in view and every wall face of it the eye could see. For each face it stores:

- its first and last screen columns, and its height at the first column and how much that changes per column, in 8.8 fixed point;
- where a door in it would go, and which of its ends need a corner line.

At run time the 6809 never projects anything. For each square it looks up the map, and for each face of a wall it adds, compares and shifts.

**Painter's order on a grid.** The squares are sorted far to near by Manhattan distance from the eye, so nearer walls are simply drawn over farther ones. On a grid of square cells viewed from a cell's centre, that order is always right.

**Three viewpoints, one routine.** The step and turn frames are just other tables. A turn shows a true 45° view, not a slide. The camera sits one square behind your eye, with the near plane at your eye, so the walls beside you show as they would to someone standing in the middle of the square.

**Light is a table too.** Each face is tagged with how far away it is (one of five bands). The torch's reach picks one of five little tables of what colour each band's walls are. Just out of reach, one band of walls is black with dotted outlines; past that, nothing is drawn at all.

**The floor grid is made at start-up.** The dotted lines on the floor and ceiling are 52 segments across the three viewpoints. The program keeps only their end points, 9 bytes each, in the one-shot area (they're read only once). At start-up, GridGen steps along each one and writes out a screen address for every fourth pixel: 490 dots, 2.3K. Drawing them is then a list of `AND`s.

## Drawing fast

**Blast with the stack.** Wide rectangles (the floor, the ceiling and the middle of each wall) are filled a row at a time by `PSHU D,X,Y`: 6 bytes per 11 cycles, nearly twice as fast as `STD`. The U stack pointer is pointed just past the row, and the code jumps into an unrolled run of pushes at the point that leaves the right number.

**Patch the loop, not the row.** The code runs from RAM, so before the first row FillRect writes three things into its own row loop: where to jump into the pushes for this width, one extra `PSHU` for the odd bytes (1 to 5 of them, as the right mix of registers), and the step to the next row's end. Each row then costs the pushes plus about 27 cycles, where working those out every row took about 97. The floor and ceiling alone are 128 such rows a frame. This one change took about 15% off every move.

**One kernel per width.** Rectangles 2 to 11 bytes wide each have their own unrolled loop of pushes. Python writes all ten of them.

**A wall is a rectangle and two slivers.** A side wall gets shorter as it goes away, so it used to be drawn column by column. Now the rows every column shares are one fast rectangle, and each column adds only its own top and bottom slivers, written straight to the screen.

**Skip what a nearer wall will cover.** For each view, gen3d.py finds the walls ("occluders") that, when they are there, cover other faces completely: every column of the face, top to bottom, inside the nearer wall. Before drawing, Occlude checks each occluder's two squares (about ten per view, with the squares' offsets stored for each facing so there's no arithmetic) and builds a mask of the faces not to draw. It costs about 3,000 cycles a view and saves more; the screen is the same byte for byte.

**Measure before you believe.** An extra pass that worked out which wall columns were hidden behind nearer ones, to skip drawing them, cost more than it saved, so it went. Cutting the floor and ceiling into pieces that nearer walls hide went the same way: the extra rows each piece added cost as much as the hidden pieces saved. The profiler ([tools/prof.py](../tools/prof.py)) adds up cycles by routine over a scripted game, and decided most of these changes.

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

**Two modes on one screen.** The top 128 lines are 16-colour graphics, 320 dots wide; the 72 lines below are the GIME's own text, 80 columns, with a colour for each character. The GIME has no split of its own, so the game makes one: its timer counts lines, and a FIRQ comes on the line before the split. It waits for that line's horizontal border (`SYNC`), writes the text mode into `$FF98-$FF99` while the border is out of sight, and about 30 cycles later, partway into the first text line, sets eight lines a row. At the next vertical border the graphics mode goes back. The same timer drives the sound, so the split's FIRQ hands each tick on to the sound's.

**Why 80 columns and not 40.** A text row of 80 columns takes 160 bytes, as a graphics line does here, so the GIME's address moves on by the same amount whichever mode is in force. 40 columns would have been bigger letters, but on a real GIME (and in XRoar) the switch could never be made clean: the GIME moves its address on at the start of a line by the width in force then, so a 40-column row entered after a 160-byte line either started in the wrong place or had its top dots shifted by one. A small test program, [test/split40](https://github.com/coco-workshop/dungeon-demo/tree/split40-test/test/split40) on the `split40-test` branch, tries seven ways of switching; none was clean, and 80 columns was.

**Text the GIME draws.** The log, the Ahead line and the status line are GIME text: a character and its colour are two bytes, so writing a message costs next to nothing, and the text rows of both screens are written at once. Scrolling the log moves 160 bytes a row with `PULU`.

**Write the panel once, replay it.** The panel above (the bars, the figures, the icons and the counts) is graphics, and it changes on both screens. Rather than draw everything twice, each change is written to a small journal and replayed onto the other screen after the swap: a character is 5 bytes, a filled rectangle 6, an icon 3 (a pointer to its picture).

**Icons drawn from pixel art.** The panel's pictures (the heart, the flames, the weapons, the key, the potion and the spare torch) are drawn as pixel art in [tools/panelicons.py](../tools/panelicons.py) and copied to the screen a row at a time. The heart's beat is two pictures, its pace set by your health; the flame is three, taking turns.

**Letters on the graphics screen.** The help pages, the menu, the map and the panel's figures still need letters drawn in graphics. They use the GIME's own letter shapes, so the two kinds of text match, 5 dots wide in 6×8 cells ([tools/genfont.py](../tools/genfont.py)). The font is stored as 1 bit per dot. At start-up each row is split into its left 4 dots and its next 2, as offsets into two little tables made from the current colours: 4 dots become two bytes of colour, 2 dots one. A character row is then two loads and two stores (a word and a byte), with all eight rows unrolled.

**While the disk runs.** Saving and loading need the interrupts off, so the split stops and the text rows would show as graphics noise. The game clears them first, writes SAVING or LOADING there in graphics, and copies the text back from the other screen's rows afterwards.

## Memory

The 6809 sees 64K through the GIME's MMU, eight 8K windows onto the machine's memory. The game itself fits in the top 128K (pages `$30-$3F`); the sampled sounds need more, and go in pages `$00-$0A`, so the game needs 512K. (It once ran on 128K with synthesized effects instead; they were dropped, and with them a few hundred bytes of player and tables.) Pages `$0B-$2F`, about 300K, are still unused.

### What the 6809 sees

| Address | What's there |
|---|---|
| `$0000-$03FF` | BASIC's low RAM, free once the game has taken over: the sound player and its variables, copied there at start |
| `$0400-$07FF` | the font, split into nibbles at start-up (1K) |
| `$0800-$0A57` | the split screen's FIRQ and the sound starters (copied there at start, from the view work page) |
| `$0A58-$0BFF` | the panel's journal (424 bytes) |
| `$0C00-$0D7F` | the sample player and the sixth sense (copied there at start, from the view data) |
| `$0D80-$0DFF` | the stack (it has never been seen below `$0DE0`) |
| `$0E00-$4B56` | the program and its variables |
| `$4BC0-$5FFF` | the level: seven 576-byte arrays (map, objects, monster hit points, seen, distance, what a monster stands on, its home) and a 1,152-byte queue. Before the first level, the one-shot area from `$4BC0`: the sound player's image, the floor grids' end points, the title screen and its tune, the sprites and the font, all used or copied at start; and at `$5B00` the loader, DUNGEON.BIN, which runs before the game is even read |
| `$6000-$FDFF` | the screen being drawn (five pages) |
| `$C000-$DFFF` | while the 3D view is drawn: **the view work page** instead (below) |
| `$E000-$FDFF` | while the 3D view is drawn, or the help is shown: **the view data page** instead |
| `$FE00-$FFFF` | the constant page and hardware |

### What's in the pages

| Pages | What |
|---|---|
| `$30-$33` and `$3B-$3E` | the two screens: 128 graphics lines, then the text rows (in `$32` and `$3D`) |
| `$34` | the level generator, which runs from here while a level is made |
| `$35` | **the view data page**: view tables, the map's line-of-sight table, the help pages, the game menu, the map's icons, code and legend, the panel's drawing, saving and loading's messages, and the image of the code that goes below the stack. It loads at `$6000` (page `$3B`) and is copied here at start, before the second screen goes there |
| `$36` | **the view work page** (RAM only): the floor grids' dots and every face's column heights, made at start-up, the sprites, and the save page (saving and loading, and the end screen's drawing; 1.2K from `$1928`, loaded straight there) |
| `$37` | a copy of Disk BASIC's own page (`$C000-$DFFF`), made at start, so the game can save and load with it |
| `$38-$3A` | the program, variables and level (`$0000-$5FFF`) |
| `$00-$0A` | the sampled sounds, read from `SOUNDS.DAT` at start by the loader |

**Borrow the top of the screen window.** The 3D view only draws rows 0-127, which are below `$B000`. While it draws, the top two pages of the screen window (`$C000` and `$E000`, which hold only the screen's unused lines) are switched to the view's work and data pages. Everything the view needs is then in reach, without taking an address from the program. The help pages are printed into rows 0-127 too, so their text can live in the data page. The map and its legend go further: their code runs from the data page itself, beside the map's icons, which frees program memory.

**Work it out once.** Each wall face's column heights used to be stepped in 8.8 fixed point every time it was drawn. HtGen works them all out at start-up into the work page (1.7K), and each face's record then points to its table and holds its shortest column.

**One byte for a home.** A monster that wanders keeps to within 3 squares of home. A 24×24 square's number needs two bytes, so the home is kept as where it is *from the monster*: (dx+8)×16 + (dy+8), moved each time the monster steps.

## The 6309

The 6309 runs 6809 code, and more of it in native mode, where most instructions take a cycle or two less. At start-up the game tries `CLRD`: a 6309 clears D, but a 6809 ignores the prefix byte and clears only A. If B is clear too, it's a 6309, and `LDMD #1` switches on native mode. Native mode pushes more registers on an IRQ, which doesn't matter here: the vertical blank's IRQ returns with `RTI` like any other, and the split's and the sound's FIRQ pushes just PC and CC in either mode.

The game uses no 6309 instructions of its own: native mode alone makes the same code quicker. Scrolling the log once used `TFM`, but GIME text needs a quarter of the bytes moved, and `PULU` does it as well. The big fills are left to `PSHU`, which is faster than `TFM` anyway.

The test emulator can pretend to be a 6309, and the screens it shows come out the same byte for byte either way.

## Sound

**The same idea as The Long Dusk, cut down.** The CoCo 3 has no sound chip, only a 6-bit DAC. While a tune plays, the GIME's timer interrupts 3,000 times a second, and a FIRQ handler works out one sample from two square waves and writes it to the DAC. A FIRQ saves only PC and CC, so the handler saves D itself, and X and Y only on the one call in 25 that moves the tune on; the rest of the game never knows. When nothing plays the timer is off, so silence costs nothing.

**Sounds as recordings.** The sounds that matter most (a blow landing, a miss, walking into a wall, picking something up) are also samples: a chop, a clank on bone, a clang on armour, a whoosh, a soft thud, a light tinkle, a hiss and rattle for a discovery, footsteps (the two feet in turn), a death, a door's creak and a key in a lock, being hurt, a trap, a locked handle, a hollow knock, the torch going out, and a noise for each kind of monster: every effect, so only the music is still synthesized. They're made on the PC from shaped noise and decaying partials ([tools/pcm.py](../tools/pcm.py)), all but the door's creak, which is cut from a recording ([tools/samples](../tools/samples/README.md)), 8,000 samples a second (5,000-6,000 for the duller ones), a level (0-63) each, 88K in all. They live in `SOUNDS.DAT` on the disk, and in pages `$00-$0A`, which only a 512K machine has. (They were synthesized once, from recipes of sliding pitches and noise; those went with 128K.)

- **Reading the file.** The loader reads it (see [the disk](#the-disk)), with Disk BASIC's own `DSKCON`: the FAT and the directory from track 17, then the file's granules straight into the pages. It checks for 512K first (on 128K page `$00` is page `$30` again). Three things bit on a real machine (none showed in the test emulator): Disk BASIC's RAM from `$0800` holds where its NMI returns to when a read ends, so the FAT and directory go in its sector buffers at `$0600-$07FF`; DSKCON leaves interrupts on, so they're masked again afterwards; and the disk controller is switched off, with an `RTI` at the NMI vector, before the game maps over Disk BASIC.
- **Playing a sample.** The FIRQ switches the sample's page in at `$2000` for the moment it takes to read one byte, then puts the program's page back. It runs from below the stack, so the program it interrupted is never the one it switched out. Each level goes out through one of four volume tables kept at the end of every page (full down to a quarter), so a sound can be played quieter at no extra cost. The samples have a FIRQ of their own, which patches the sample's address and its volume-table entry into its own instructions, so it needs no register but D and no end test but a $80 marker: about 80 cycles a sample, a third of a 6809 at 8,000 a second, for the fraction of a second a sound lasts. A 6309 runs the same code (native mode makes it quicker).
- **Hearing monsters.** A monster that wakes to hunt you makes its noise at once, loud. After that, every few seconds the nearest monster within 7 steps makes its noise. The monsters already keep everyone's walking distance from you (to hunt you), so the volume follows it: a monster round a corner sounds farther off than one in plain sight.
- **Room below the stack.** The program is all but full, so the sample player (and the sixth sense, which tells you a trap or secret door is near) lives at `$0C00-$0D7F`: the stack starts at `$0E00` and has never been seen to come down past `$0DE0`.

**The messages pick the sounds.** Nearly every event writes a line to the log, so LogPut looks the message up in a table and plays its sound. Steps and turns aren't written to the log, but their messages still go through the same table, just to pick the sound.

**Tunes.** Tunes are written as in The Long Dusk (`D4:4 F4:2 ...`, in eighths) for two voices, two square waves added together: the title's tune over a bass heartbeat, a falling phrase for each new level (moved down a semitone a level by starting further along the table of notes), and music for death and for escape. The title's tune is used only once, so it lives in the one-shot area; the others live with the player.

**A home in BASIC's old RAM.** The player has to be in memory whatever the MMU is showing, and the program's pages are full. BASIC's low RAM ($0000-$03FF) is free once the game has taken over, so the player loads in the one-shot area, where the level's arrays go later, and is copied down at start-up. The assembler's `phase` lets it be assembled for where it runs.

## The disk

**Five files.** `DUNGEON.BIN` is a small loader; `TITLE.DAT` is the title's picture; `GAME.BIN` is the game; `SOUNDS.DAT` holds the sampled sounds; `DUNGEON.SAV` is where the game saves.

**A loader first.** `LOADM` shows BASIC's green screen while it reads, and the game is 31K, so `DUNGEON.BIN` is only the loader, about 1K, and it does the rest itself. It masks interrupts, checks for 512K, reads the FAT and finds `SOUNDS.DAT` and `GAME.BIN` (if anything is wrong it says so through BASIC and returns, the machine untouched), then sets every colour black, switches the GIME to the game's 320×200 screen and clears it, reads `TITLE.DAT` and decodes it onto the screen (a count byte: up to 128 of one byte, or up to 128 bytes as they are), and only then sets the colours, so the title appears whole. Then it reads `GAME.BIN` as `LOADM` would, block by block (the one-byte blocks into `$FFA1` included), and `SOUNDS.DAT` into the samples' pages, through Disk BASIC's `DSKCON` (at 0.89 MHz; the rest runs at 1.79), a bar under the title growing with every sector of the two and the torches' flames changing every two. It counts their sectors from the FAT first, so the bar ends exactly full. Everything it draws goes through slot 1 (`$2000`), mapped to the screen's page a moment, interrupts off: Disk BASIC's `DSKCON` can leave interrupts on, and BASIC's interrupt code lives in its own pages at `$8000-$FDFF`, so those are never mapped out (a first version that mapped the screen at `$A000` for the bar sometimes ran BASIC's interrupt code from the screen page, writing junk into it). It sits at `$5B00`, past where the game's blocks load, with its stack where BASIC left it, and starts the game with a note at `$0400` (`$A5`,`$5A`): the game keeps the title on the screen and only keeps what saving needs from Disk BASIC. `GAME.BIN` started without that note says to use `LOADM"DUNGEON"` and returns to BASIC.

**Saving with a Disk BASIC that isn't there.** Once the game is running, Disk BASIC is gone: the second screen is over its page, the sound player is over its variables in the direct page, and the split's code is over its RAM at `$0800`. So, at start, while it is still intact, the game copies its page into the one free page (`$37`) and keeps the twelve bytes of its RAM that `DSKCON` needs (the drives' head positions, its NMI's return), the jump to its NMI handler and the drive the game came from. `DSKCON` also leans on the rest of BASIC: it waits for the motor in Color BASIC's delay at `$A7D1`, counts its time-outs from BASIC's `ZERO` at `$8A`, lets interrupts in, and its NMI arrives through a jump at `$0109`. All of that is the game's memory now, so for each save those bytes change places too: a 7-byte copy of the delay, two zeros, interrupt vectors that just return, and the NMI handler's jump put straight in the vector. A 6309 drops back to 6809 mode meanwhile: Disk BASIC's NMI handler patches the return address where a 6809 keeps it in the interrupt's stack frame, and in native mode that frame is two bytes longer. To save or load, it switches all that back in for a moment: interrupts and the sound off, 0.89 MHz, the kept bytes changed places with the game's (and the font's half at `$0700`, where a write is checked by reading it back), and the copy of Disk BASIC mapped in at `$C000`. Then it calls `DSKCON` for each sector and changes everything back. The code that does it had no room left in the game's 64K, so it loads straight into the view work page, to run there mapped at `$E000`: `LOADM` writes to any address, the MMU's registers included, so the file has a one-byte block that maps the work page in at `$2000`, then the code, then a one-byte block that maps the program's page back. The file is made at full size by the build, so the game never has to allocate space on the disk: it finds the file in the directory, follows its granules in the FAT, and writes the game's state straight from memory, about 4.5K, from the player's position to the end of the level's tables. A stamp in its first sector says which build wrote it, so a save from another version isn't loaded.

**`LOADM` starts it.** The loader's last block is three bytes for `$0167`, the hook BASIC calls when it is about to print `OK`: a jump to the loader. So `LOADM"DUNGEON"` alone starts it, and `EXEC` still works. The game puts the hook back first thing.

## The world

**Levels.** Each level is a random maze of 11×11 cells on the 24×24 grid, made by a depth-first search. It then gets:

- extra openings, so there are loops;
- a few rooms, some of them carved before the maze, so the maze goes round them;
- secret doors, in walls between two open squares;
- doors only in corridors, locked doors, and their keys.

Keys only go where a flood fill from the start can reach without them.

**Real time.** The vertical blank interrupts 60 times a second; the game waits for a key by watching for it. Between key presses it runs the world: the torch flickers and burns, monsters in view stir, and each monster type moves at its own pace (every 30 to 100 sixtieths of a second).

**Chasing.** When a type's turn comes, a breadth-first flood fill measures the walking distance from you to every square within 9 steps. Each awake monster steps to a neighbour that is nearer to you.

**Fighting inside a square.** Your square has a slot on each side. A monster that reaches you moves out of the map into the slot on its side, and walking into a monster's square takes it into the slot ahead of you. When you leave, it is put back on the map, in the square you left.

## The map's fog

What goes on the map is worked out from the map itself, not from the 3D picture. Your facing and the torch's reach pick the squares that could be in view: up to 4 ahead, in the view cone. For each of these, gen3d.py has stored a few lines of sight. Each line starts at the camera behind you, goes through your square, and ends at the square's centre or one of its near corners. The table lists the squares each line crosses.

A square goes on the map if one of its lines crosses only open squares. The eight squares around you always do. It costs about 5,000 cycles a step, and nothing behind a wall is ever shown.

## Odds and ends

**Random numbers.** A 16-bit Galois shift register, stepped 8 times per byte. It is seeded by how long you take to press a key on the title screen.

**Keyboard.** The keyboard is polled while the game waits for a key, and looked at again on every vertical blank by the IRQ, whatever the game is busy with (drawing the view, the map, a sound). Each look remembers which keys were down, so only a key that has just gone down counts: up to two such presses are remembered and acted on next, so quick taps aren't lost, and a key held down (or two held together) is never taken again and again. The IRQ's other jobs: telling the waits that a frame has gone by, and running the play clock. One catch: a 6809 `CLR` of an address reads it first, and reading `$FF02` acknowledges the vertical blank's interrupt, so a `CLR $FF02` at the wrong moment swallowed it. The keyboard code writes the columns with `STA`.

**Torch flicker for nothing.** At low fuel, the walls dim now and then by changing one palette register, `$FFB4`, so nothing is redrawn. The change is made in the vertical blank: written in the middle of the picture, it showed as sparkles on a real machine. It is left alone while the map is up, where that colour is the floor.

## Tools

The program is assembled with lwtools' `lwasm`; everything else is built by Python scripts in the repository.

- **lwasm** assembles it ([tools/lwasm.py](../tools/lwasm.py) runs it and reads back the symbols). Until 0.26.0 the game had its own small assembler instead, which always took the longer forms of an instruction where lwasm takes the shortest: lwasm's code is 78 bytes smaller. (The few 6309 instructions are written as bytes.)
- **Generators:** view tables, floor grids and the line-of-sight table ([tools/gen3d.py](../tools/gen3d.py)), the monster and object sprites from pixel art ([tools/sprites.py](../tools/sprites.py)), the map's and the panel's icons ([tools/mapicons.py](../tools/mapicons.py), [tools/panelicons.py](../tools/panelicons.py)), the font ([tools/genfont.py](../tools/genfont.py)), the synthesized sounds and tunes ([tools/sfx.py](../tools/sfx.py)), and the sampled sounds ([tools/pcm.py](../tools/pcm.py)).
- **A test emulator** ([tools/emu.py](../tools/emu.py)): 6809, GIME MMU (128K or 512K), keyboard, vertical blank (and its IRQ), the timer's FIRQ and the DAC, a stand-in for Disk BASIC's `DSKCON` that reads and writes a disk image, and the few 6309 instructions the game uses. [tools/loadgame.py](../tools/loadgame.py) starts the game in it the way `LOADM` would. Every sound was checked in it byte for byte at the DAC.
- **Robot players.** [tools/autopilot.py](../tools/autopilot.py) plays hundreds of key presses, checking every level it makes and stopping if the program goes astray. [tools/stress.py](../tools/stress.py) fills memory with random bytes first, as a real machine would have, and presses random keys at random moments. [tools/balance.py](../tools/balance.py) plays whole games like a steady player, which is how the game was balanced.
- **A view comparer** ([tools/viewdiff.py](../tools/viewdiff.py)) draws the same views with two builds and compares them byte for byte. Every speed-up was checked with it.
- **A profiler** ([tools/prof.py](../tools/prof.py)) and a cycle counter ([tools/cmpcycles.py](../tools/cmpcycles.py)).
- **Screenshot tools** ([tools/cap3d.py](../tools/cap3d.py), [tools/capturn.py](../tools/capturn.py), [tools/docshots.py](../tools/docshots.py)), which made the pictures in these documents, and [tools/sfxwav.py](../tools/sfxwav.py), which turns the synthesized sounds into WAV files.

## What we learned

- A stepped, grid-locked 3D view is mostly a lookup problem. Put the trigonometry in the build, and leave only addition for the 6809.
- Reach for the stack pointer when filling memory.
- Measure, then optimise. The clever overdraw pass was slower than the overdraw.
- Look at the overhead, not just the inner loop. The pushes were already as fast as they get; the work around each row was most of the cost.
- Test on something that complains. My first emulator was kinder than a CoCo 3 about how memory is mapped, and a real machine showed the bug first, as stray pixels.
- A stand-in hides what the real thing does. The emulator's DSKCON just copied sectors, so it never showed that a real read needs Disk BASIC's NMI vector left alone, or that it leaves interrupts on; its 6309 copied a whole block in one step, so it never showed a sound interrupt landing in the middle of one. A real machine found all three. And its `LOADM` had no BASIC stack to load over, so a block put at `$7E00` worked there and crashed XRoar; now the loader refuses one. Saving was found the same way, in XRoar's debugger: each thing `DSKCON` borrows from the rest of BASIC is now one the emulator checks for.
- Estimate, then measure. Two speed-ups that looked big on paper (mirroring the bottom half of the view, and working out wall heights once) came to nothing and to 4%. The biggest saving is the cheapest: drawing fewer frames.
- Base game rules on the map, not the picture. The fog of war got simpler, faster and more correct once it stopped looking at what had been drawn.
