********************************************************************
* DUNGEON.ASM  -  Dungeon Escape, a CoCo 3 dungeon crawl
*
* A split screen (GIME): 320x128 graphics in 16 colours on top,
* then 9 rows of the GIME's 80-column text below, laid out as:
*   3D view     192x128  top left   (bytes 0-95,   lines 0-127)
*   panel       128x128  top right  (bytes 96-159, lines 0-127):
*               health, torch, what you carry, ahead, compass
*   text        80x9     bottom: 7 lines of message log, the AHEAD
*               line and the status line
*
* Each level is a new random maze with monsters, hidden traps,
* doors (some locked; their keys are on the same level) and stairs
* down. Walk into a monster to fight it, into a door to open it.
* Traps in sight may be spotted; S searches the squares around you.
*
* Controls:  UP = walk forward   DOWN = step back
*            LEFT / RIGHT = turn 90 degrees   SPACE = attack
*            S = search   U = unlock the door ahead
*            P = drink a potion   T = light a spare torch
*            M = map   ? or H = help   ENTER or F1 = menu
*            K / L = save / load   BREAK = pause
*
* Build:  python3 tools/build.py (tables; then lwasm (lwtools): DUNGEON.BIN, the loader
*         at BOOTORG; GAME.BIN, the game; and the disk DUNGEON.DSK)
* Run:    LOADM"DUNGEON":EXEC      (RGB monitor for intended colours)
* Exit:   press RESET
*
* Takes over the machine: its own interrupts, BASIC ROM unmapped.
* 6809 code; on a 6309 it switches to native mode (faster), but uses
* none of its instructions.
* Needs 512K: the game uses pages $30-$3F, its sampled sounds pages
* $00-$0A (read by the loader). Two 200-line screens (128 graphics lines,
* then the text rows), A at physical $60000 (pages $30-$33) and B at
* $76000 ($3B-$3E), flipped at vertical blank; page $34 holds the
* level generator, and $3F (up to the constant page) is free; the
* view data page $35 and work page $36; $37 a
* copy of Disk BASIC's page $3E, for saving (K) and loading (L) with
* its DSKCON; $38-$3A hold the program, its variables and the level
* (see TRICKS.md).
* The source is split into these files, assembled in this order
* (lwasm's include; tools/asm6809.py does the same):
*  equates: the memory layout, the game's constants
        include "defs.asm"
*  start-up and the main loop: keys, moves, actions
        include "main.asm"
*  spotting, level and end screens, monsters' attacks, random numbers, GetKey and Idle, monsters on the move, the map's cells
        include "game.asm"
*  the 3D view: faces, the floor grid, sprites, monsters, shapes
        include "view3d.asm"
*  the map, page flipping, disk messages, rectangles, the split
        include "screen.asm"
*  text: characters, the log, the text rows
        include "text.asm"
*  the panel and the status line
        include "panel.asm"
*  data: palette, view tables, sounds, messages, tunes, variables
        include "data.asm"
*  the one-shot area (start-up only): the tune player's image, the title, GIME set-up
        include "oneshot.asm"
*  LOW3 (the split's code, copied to $0800), the font, the grids: the rest of the one-shot area
        include "low3.asm"
*  the loader, DUNGEON.BIN
        include "loader.asm"
*  the view data page ($35): view tables, help, menu, map, panel drawing
        include "datapage.asm"
*  LOW2: the sample player, copied below the stack
        include "low2.asm"
*  the view work page ($36): sprites, and the save page
        include "workpage.asm"
*  the level generator (page $34)
        include "levelgen.asm"