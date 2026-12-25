# Changelog

All notable changes to this project are documented here. The project uses
vMAJOR.MINOR.PATCH versions (see [VERSION](VERSION)).

## [0.29.0] - 2026-12-25

### Changed
- **Quicker response to keys pressed in quick succession.** A move whose key was pressed while the last one was still being drawn skips its in-between (half-step or 45°) frame, and a plain step or turn whose in-between frame is up when the next key is already pressed goes straight on to it without drawing its final picture; any step with something happening (a monster coming in, an item, a trap, a door, the stairs) is always drawn in full. A single key press looks as before.

### Fixed
- **A quick turn after quick steps is no longer lost.** Keys pressed while a move is drawn are now taken as new presses (a key that goes down), and two can wait instead of one, so a third quick press (Up, Up, Left) isn't dropped.
- **Holding two keys at once no longer moves you on and on.** Each was taken again and again in turn; a key held down is now taken once.
- **Holding a key no longer stops the world.** While a key was held down the torch, monsters, poison and animations stood still, then caught up (up to 2 s) in a burst when it was let go. They now go on while it's held.
- **Sparkles when letting go of a key:** the torch flicker set the walls' colour at once, wherever the picture was being drawn, and many times over in that catch-up burst. It's now set in the vertical blank.

### Known issues
- **GIME-Z:** the text below the split still shows as garbage (see 0.28.1).

## [0.28.1] - 2026-12-23

### Fixed
- **SPACE on the stairs, facing a door, works the door** (opens, closes or unlocks it) instead of taking the stairs. The door ahead comes first; with no door ahead SPACE takes the stairs you stand on, so to go down, face away from the door. A monster in your square still blocks both.

### Known issues
- **GIME-Z:** the text below the split (message log, Ahead and status lines) shows as garbage; the graphics above it are fine. Found on a GIME-Z, correct on an original GIME (1987) and in XRoar. Tests showed the GIME-Z's interrupt flags behave as the GIME87's, but after the mid-frame switch from graphics to text it fetches the text from elsewhere in memory, whichever way the mode is written. Left for a later release.

## [0.28.0] - 2026-12-16

### Added
- **Two new kinds of trap.** **Poison** (from level 3): 1 hit point every 3 s for 30 s, the health bar purple meanwhile; a healing potion cures it ("You drink a potion: the poison is gone."). **Teleporters** (from level 5): back to the level's start; a monster standing there comes into your square, face to face with you. From level 3 one trap in 3 is poison; from level 5 one in 3 is poison and one in 3 a teleporter. Each has its own look in the view and its own icon on the map and in the legend (spike traps are SPIKES there now). New object codes (12-15: hidden and found poison traps and teleporters) rather than a kind in `MHP`, which a monster walking over the square would overwrite.
- **Each trap has its own sound:** spikes a metal clank (iron on iron, a short inharmonic ring, replacing the snap); poison a bubbling hiss (a fizzing sizzle with bubbles blipping up through it); a teleporter a whirring machine spinning up, its hum climbing and fluttering faster (`trap_spikes`, `trap_poison`, `trap_teleport` in tools/pcm.py; the teleporter at the slower rate, so SOUNDS.DAT stays at 13 pages).
- The poison's damage draws only the health bar, on both screens (`HpShow`, as the torch's gauge).

### Changed
- The trap and poison code lives in low RAM (copied there at start), for room in the main program; the two new trap sprites sit after the split code in the view work page (`tools/sprites.py`'s `LATE`, a second marker block), where there was room for more detail.
- The help page no longer lists L (the map's legend): the map shows that key itself. The lines below it moved up.
- Built with lwtools 4.26 (the same disk as 4.25 gives).
- Saves from 0.27.0 aren't loaded (new variables: the save's stamp no longer matches).
- Docs: the user guide's things picture shows the three kinds of trap found; the map icons picture and its legend names (spikes, poison, teleporter) and the help page regenerated.

### Fixed
- **A weapon a monster walked over came back as a bad weapon:** its type is kept in `MHP`, which the monster's hit points took over while it stood there, so picking it up later could give a weapon type that doesn't exist (a garbage name and picture). Now `UndPut`/`UndGet` keep the weapon's type with it in `UNDER` (top nibble) while a monster stands on it.

## [0.27.0] - 2026-12-16

### Added
- **Your death scream:** "You have died." plays a scream that cracks into a shriek as you fall to the floor (a new sample, `scream`: tools/pcm.py's `scream_crack_fall`, the scream at 0.6 of its first pitch; SOUNDS.DAT is a page bigger, 12). The end screen then stays for 2 s after the scream ends before a key counts, and the dirge starts after. `python3 tools/pcm.py screams DIR` writes the trial screams as WAVs.

### Fixed
- **No redraw of the view for each unit of torch burnt:** the torch's gauge is drawn straight onto both screens; the view is redrawn only when the light changes (75, 50, 25, 0). Since the torch burns in real time, that redraw came every 2 s while moving too, and a key pressed then waited behind it.
- **Loading retries a sector that won't read** (4 tries, each with Disk BASIC's own retries) before giving up with the red border, so a passing read error (a FujiNet hiccup, say) no longer stops the load.
- **Pickup sounds:** picking up a healing potion or a spare torch now plays the pickup sound, and walking into a locked door while carrying a key rattles it, as without one (their messages had no sound).
- **The world now keeps real time while you move.** Everything timed by the game's tick (the torch burning, the monsters' moves and attacks, your arm's recovery after a blow, the hit arrows fading, the panel's flame and heartbeat, the monsters' animation and noises) ran only while the game waited for a key, so moving all the time nearly stopped it: in the test emulator, 30 s of steady turning gave 131 ticks (1,733 standing still) and burnt no torch at all. The vertical blank's IRQ now counts the frames of play, and the game catches up on them after each move: 1,791 ticks turning, 1,799 standing, and the torch burns the same (13 and 14 units). Monsters keep their pace while you move, so the game is harder than before.

### Changed
- **SPACE takes the stairs:** walking onto the stairs no longer takes you down; stand on them and press SPACE (the log says so as you step on). A monster in your square must be fought off first. The help page's SPACE line says so. The autopilot test takes the stairs with SPACE, and now follows its path when no monster is in the way (it walked at random before, so it never left level 1).
- **The stairs show at your feet** while you stand on them (`DrawFoe`, where a monster in your square stands; in front of it).
- **SPACE opens and unlocks doors; U is gone:** walking into a door no longer opens it ("The door is shut. SPACE opens it."); facing it, SPACE opens it. A locked door takes SPACE once to unlock it with a key and again to open it. A monster in your square must be fought off first. The K and U keys are out of the keyboard table. The help page's lines say so.
- **SPACE also closes an open door** ("You close the door."), with no monster in your square. A shut door keeps monsters out, as before.
- **Saving and loading only from the game menu** (1 and 2): K no longer saves, and L no longer loads (it only shows the map's legend, with the map up). The help page's lines say so.
- **Monsters in your square strike at most once a second each** (or at their step pace, if slower), the first blow half a second after one comes in, and never two blows within a quarter of a second of each other: with four in your square they come one after another. Each blow is drawn before the clock catches up further. They used to strike on every turn of their type's step pace (a spider 2.4 times a second), and monsters of one type all at once. Monsters still move at their old pace.
- **No speed limit on moving, for now:** the fixed pace from 0.26.0 (`MOVEGAP`, at most 4 steps or turns a second) is gone. A turn or step pressed soon after a move had to wait out the gap, so it came late and felt queued. Steps and turns again go as fast as they are drawn.
- **The title picture without "TANDY COLOR COMPUTER 3"** (the title screen and the loading screen).
- The game menu's and the help pages' key lines green and at the right, as the map's and the legend's.
- **Assembled with lwasm** (lwtools) instead of the game's own assembler, which always took the longer forms of an instruction: the program is 78 bytes smaller (main memory 107 bytes free, was 105; low RAM 50, the one-shot area 52 and the loader 7 bytes smaller). lwtools is now needed to build; [tools/lwasm.py](tools/lwasm.py) reads its symbols back for the tools.
- **The source in fifteen files:** `src/dungeon.asm` is the header and the list of `include`s (see TECHNICAL.md).
- Messages for doors, potions and torches moved to the view data page, for room in the main program. Memory now: main 152 bytes free, the view data page 283, LOW3 28.
- The autopilot's check for a wild PC knows LOW3 and the level generator's page.
- Saves from 0.26.0 aren't loaded (the program moved: the save's stamp no longer matches).
- Docs: the pictures regenerated (the title, the help and menu pages, and the secret door now opened with SPACE).

## [0.26.0] - 2026-12-15

### Changed
- **A fixed pace:** steps and turns come at most 4 a second (`MOVEGAP`, 15 frames, timed by the vertical blank), however fast the keys are pressed, the machine (6309) or smooth steps off.
- **One more square of light:** a fresh torch now lights your square and the three ahead (it was two), with dotted outlines one further. It burns down a step at 75%, 50% (both "Your torch burns lower.") and 25% ("flickering", your square only). The 3D tables already reached that far; the new light level's tables are 43 bytes in the main program, and the map's line-of-sight table now reaches 4 squares ahead. To make room in the view data page, the floor grids' segments (read once, at start-up) moved to the one-shot area: the data page has 410 bytes free (was 89).
- **512K required:** the loader checks for it, finds `SOUNDS.DAT` and `GAME.BIN` before it touches anything, and if any is missing says so ("DUNGEON ESCAPE NEEDS A 512K COCO 3", "SOUNDS.DAT IS MISSING OR WRONG", "GAME.BIN IS MISSING", "DISK ERROR") and returns to BASIC. The 128K fallbacks are gone: the synthesized sound effects (every effect is a sample) and their part of the synthesizer (pitch slides and noise: it plays only the tunes now), the game's own reading of the sounds and its loading screen, and the "Sound samples not loaded" message. `GAME.BIN` started on its own says to use `LOADM"DUNGEON"`. Memory: main 186 bytes free (was 141); low RAM (the sound player, $0000-$03FF) 354 free (was 17); the one-shot area 811 bytes smaller.
- **A loader:** `DUNGEON.BIN` is now a small loader (under 1K), so BASIC's green screen goes in a moment: it sets up the game's graphics screen, shows the title's picture (`TITLE.DAT`), and reads the game (`GAME.BIN`) and, on 512K, the sounds itself, with one bar for both. The game alone is `GAME.BIN` on the disk and in `release/`.
- **Loading screen:** while the sounds load, the title's picture shows with a bar under it that fills as the sectors come in (it counts the file's sectors from the disk's FAT first), in place of a blinking LOADING... on a black screen. The picture stays up through the start-up work until the title proper (with PRESS ANY KEY) replaces it.
- Map and legend: their captions on one line, from the left edge; the keys (`L: LEGEND`, `ANY KEY: BACK`) green, at the right.
- The disk in the repo is `release/DUNGEON.DSK` (was `DUNGEON.dsk`), as release files are named in capitals; the leftover `DUNGEON.dsk.bak` is gone.
- Saves from 0.25.0 aren't loaded (the program moved: the save's stamp no longer matches).
- Docs: every picture regenerated; the torch picture shows the five steps of light.

## [0.25.0] - 2026-12-15

### Added
- **A split screen:** 16-colour graphics on the top 128 lines, then 9 rows of the GIME's own 80-column text below a blue rule: a 7-line message log, the Ahead line and one status line (Level, Kills, Steps, Time, the weapon, ? Help). Messages are now in mixed case. A FIRQ on the line before the split switches the GIME to text in the border, then sets 8 lines a row partway into the first text line; the graphics mode goes back at the vertical border. The same timer still drives the sound.
- **A graphical panel** at the top right: a beating heart (faster as your health drops) with a health bar and HP/30, a flickering flame with a torch bar and its percentage, a row of what you carry (weapon, keys, potions, spare torches, each with its count), the Ahead picture, and the compass rose in the lower right corner. The icons are pixel art from the new [tools/panelicons.py](tools/panelicons.py).
- **Potions are carried:** stepping on one picks it up (up to 3, kept from level to level); **P** drinks one (+10 HP; at full health it's wasted).
- **Spare torches are carried:** up to 3; **T** lights one, a fresh torch at 99%. A torch that burns out leaves you in the dark until you light another.
- **U** unlocks the locked door ahead, using a key. Walking into a locked door only says it's locked (and, with a key, that U unlocks it).
- While the game saves or loads, SAVING YOUR GAME... or LOADING YOUR GAME... shows where the text is (the split is off while the disk runs).
- [test/split40](https://github.com/coco-workshop/dungeon-demo/tree/split40-test/test/split40) on the `split40-test` branch: a test program for a 40-column split, which showed on a GIME87 and in XRoar that it can't be entered cleanly after a 160-byte graphics line (the first text line's top dots shift by one, or its address doesn't move on). So the text is 80 columns.

### Changed
- **Keys:** pause is now **Break** (was P); sound on/off and smooth steps on/off are in the game menu only (**N** and the old **T** are gone, which frees a line of the help); the menu stays up when 4 or 5 is pressed, so you see the switch change.
- Steps and turns aren't written to the log (their sounds still play); walking into a wall only thumps (no "Ouch!" message).
- The letters drawn on the graphics screen (help, menu, map, panel figures) use the GIME's own text shapes, so they match the text rows.
- The map and its legend have no left frame line, and the map sits accordingly.
- The legend's torch flickers, as in the panel.
- **Faster:** in the test emulator, over the same 120 bot key presses, the game took about 19% fewer cycles than 0.24.0 (337,704 a key against 417,365; the bot doesn't use U, P or T). Where the saving comes from wasn't measured part by part; the likely main one is the text, at two bytes a character where the old graphics text took 24.
- Docs: the user guide's screen picture is numbered anew (9 parts) and every picture regenerated; [tools/docshots.py](tools/docshots.py) draws the text rows with the GIME font from the new [tools/gimefont.py](tools/gimefont.py); TRICKS.md describes the split.
- Saved games: the save now holds the potions and spare torches carried; a save from 0.24.0 isn't loaded.
- Memory: the split's code at $0800 (LOW3), the panel's journal at $0A58-$0BFF (424 bytes); page $34, once each screen's unused fifth page, holds the level generator.

### Fixed
- Menu keys 4 and 5 sometimes went on to the game instead of switching: the menu's key scan is retried, and a key must be up for about 23 ms before the next is taken.
- Garbage showed in the text area while saving or loading (the text rows shown as graphics with the split off).

## [0.24.0] - 2026-12-11

### Changed
- **Fighting in the dark is harder:** with your torch out, your chance to hit is 2 in 8 less (a wraith, already the hardest to hit, goes from 3 in 8 to 1 in 8 with a dagger).
- The user guide no longer says you miss small, quick monsters more often: the hardest to hit are orcs, trolls and wraiths.
- Saved games: a save from 0.23.0 isn't loaded (the program grew, so its stamp differs).

## [0.23.0] - 2026-12-11

### Added
- **Healing potions:** a red flask on the floor, one on every level, two from level 6. Stepping on one drinks it: YOU DRINK A HEALING POTION., +10 HP (up to 30), with the pickup tinkle. It shows on the map and in its legend, and the Ahead line says A POTION.
- **Your time as the score:** the info panel shows TIME h:mm:ss under STEPS, ticking each second while you play (the weapon moved down a row), and the end screen shows it too, play time only (the clock stops for the menu, help, the map's legend, pause and the level screens), saved with the game.

### Changed
- **Harder fights:** monsters hit 5 times in 8 (was half the time), have about a quarter more hit points, and there are 8 + level of them, up to 16 (was 6 + level, up to 14). You heal 1 HP every 16 steps (was 8), and the stairs give +4 (was +6).
- **Keys aren't missed:** the vertical blank's IRQ looks at the keyboard 60 times a second, whatever the game is drawing, and latches a key pressed meanwhile, or a second key pressed while the first is still held. The IRQ also runs the clock and tells the waits a frame has passed.
- The loading screen's LOADING... blinks a little faster (every 12 sectors read, about 30 times over the load).
- Saved games: the save now holds the play time; a save from 0.22.0 isn't loaded (THERE'S NO SAVED GAME YET.).
- Memory: the end screen's drawing moved to the save page, which moved down to $F928 (just above the sprites), and the info panel's drawing to the view data page.

### Fixed
- **Attack arrows** stayed up for a while after the attacker died; an arrow now goes as soon as nothing is on that side (it died, or you moved away).
- Without Disk BASIC (the game started from `DUNGEON.BIN` alone), K or L swapped Disk BASIC's kept state over the game's, disabling the sound.
- `CLR $FF02` reads the PIA first, which acknowledges the vertical blank; the keyboard code now writes it with STA.

## [0.22.0] - 2026-12-10

### Added
- **A game menu**, as in The Long Dusk: **Enter** or **F1** brings it up over the view, and the game waits while it's up. 1 save your game, 2 load your saved game, 3 help, 4 sound (shows ON or OFF), 5 smooth steps (likewise); any other key goes back.
- **A loading screen:** a black screen with LOADING... in the middle, flashing slowly as the samples load (on 512K), as soon as the game starts. Nothing shows of what's loading: the save page goes straight into its page, and the display switches at a vertical blank to a screen already drawn.
- **Pause:** **P**: nothing moves and the torch doesn't burn until a key is pressed.
- **Save and load.** From the menu, or **K** and **L**, each pressed twice (the first press asks: PRESS K AGAIN TO SAVE YOUR GAME.). The game goes to `DUNGEON.SAV` on the game's disk (GAME SAVED.). On the map, **L** is still the legend. One saved game per disk: the level, your health, torch, weapon, keys, kills, the map you've seen and every monster where it was. The build makes `DUNGEON.SAV` empty at full size (19 sectors), so the game never allocates disk space; a stamp in its first sector refuses a save from another build. Errors say so in the log: THERE'S NO SAVED GAME YET., DISK ERROR. (write-protected, or no disk), NO DUNGEON.SAV ON THE DISK., NEEDS DISK BASIC. (started without it). A load that fails part way starts a new game. A saved game survives a reset and a fresh LOADM. Works on a 6309 too (6809 mode while Disk BASIC's routine runs). Tested in XRoar with the real Disk BASIC, 6809 and 6309.
- How it works: at start, while Disk BASIC is still intact, the game copies its page ($3E) into the free page $37 and keeps the 12 bytes of its RAM at $097E-$0989, the jump to its NMI handler and the drive. It also needs bits of the rest of BASIC (Color BASIC's delay at $A7D1, ZERO at $8A, interrupt vectors that are safe to take, the NMI's jump at $0109), all the game's memory by then. Each save or load swaps them all back in for a moment (interrupts and sound off, 0.89 MHz, the direct-page variables and $0700-$07FF kept aside) and calls DSKCON a sector at a time. The code (the save page) has no room in the game's 64K, so it loads straight into the view work page: a one-byte block into the MMU ($FFA1) maps that page in for LOADM, and another maps the program's back.
- The help page lists **K L** (save, load; on the map, L: legend), **T N** together, and **ENTER P** (the menu; pause).
- The test emulator's DSKCON writes too, and checks everything the real one needs of BASIC (found with XRoar's debugger); its loader refuses a block over BASIC's stack; [tools/stress.py](tools/stress.py) presses K, L, Enter and P as well. [tools/docshots.py](tools/docshots.py) makes the menu's picture, and can make just the pictures named (`docshots.py menu`).

## [0.21.1] - 2026-12-09

### Changed
- A trap's message says what it is: A SPIKE TRAP HITS YOU FOR n (it said dart, but its picture is a pit of spikes and its sound jaws snapping shut).
- **The docs checked against the game, line by line.** README: every effect has a sound, locked doors, the sight limit, XRoar at 128K and 512K, and a game screen without the guide's numbers. User guide: the sound section (what plays, 128K against 512K, the SOUND SAMPLES NOT LOADED line), locked doors under ↑, spike traps, healing on the stairs, hearing a monster wake, and no more "twice as fast" for smooth steps off. Technical notes: every tool, how to change the sounds, `mhit`/`whit`/`wrec`/`mpool`. Technical brief: the memory map and its addresses, the disk's two files, the synthesizer's registers, the tunes, the sight limit, the tools, and what the emulator's stand-ins hid. The source's header no longer says the game fits 128K, nor that it is plain 6809 code.

## [0.21.0] - 2026-12-09

### Added
- **The game is called Dungeon Escape.** The title screen has E S C A P E under the big DUNGEON; the docs use the new name. The files on the disk keep their names (`DUNGEON.BIN`, `LOADM"DUNGEON"`).
- **Sampled sound effects on 512K:** a chop when a blow lands (a clank on a skeleton, a clang on an orc), a whoosh for a miss, a soft thud for a wall, a light tinkle for a pickup, a faint hiss and rattle on finding a trap or a secret door, **footsteps** (heel and toe on stone, the two feet in turn) and a **death**: a groan, the body falling and its weapon clattering after it, in place of the beeps. **Doors:** a short, quiet creak as one opens, cut from a recording of a real old door (alex_jauk on Pixabay, Pixabay Content License; see [tools/samples](tools/samples/README.md)); unlocking is the key going in and turning and the bolt clacking back. **And the rest:** a blow landing on you and your gasp; a trap snapping shut; a locked door's handle shaken; a soft knock on a hollow wall; the torch going out with a soft, steamy sizzle. A fresh torch catches with one soft woof; as it burns low the flame gutters (at each of the two warnings). A monster that wakes and starts to hunt you makes its noise, loud: the first you may know of it. No synthesized effects are left on 512K, only the music.
- **Monsters can be heard:** every few seconds the nearest monster within 7 steps (walking distance, so round corners) makes its own noise, quieter the farther it is: squeaks, hisses, a squelch, a chitter, a cackle, a shriek, rattling bones, a grunt, a roar, a moan. Even ones you can't see. Samples play through four volume tables (full, 0.7, 0.45, 0.25) at the end of each page. Made by [tools/pcm.py](tools/pcm.py) from shaped noise and decaying partials, 8,000 samples a second, 88K in `SOUNDS.DAT` on the disk (30 sounds packed into 11 pages). At start the game reads it with Disk BASIC's DSKCON into pages $00-$0A (PcmLoad); the FIRQ plays a byte a sample, mapping the page in at $2000 for a moment. The sample player lives at $0C00-$0CFF, below the stack (it loads with the view data and is copied there). Without the file, Disk BASIC or 512K, the synthesized sounds play as before.
- [tools/sfxwav.py](tools/sfxwav.py) saves the synthesized sounds and tunes as WAV files, sample for sample as the player makes them.
- The test emulator can be given a disk image, with a DSKCON that reads it. It checks that no read lands on Disk BASIC's NMI return ($0982).
- If the samples don't load, the log says so at start: SOUND SAMPLES NOT LOADED (n), n how far it got (0 no Disk BASIC, 1 not 512K, 2 the FAT, 3 no SOUNDS.DAT, 4 reading it).

### Changed
- **You see as far as your torch shows, and one square more:** past the lit squares, one square of dotted outline (and glowing eyes), then nothing. The Ahead line reports only what you can see, and says DARKNESS beyond.
- **A sixth sense:** now and then (1 in 8 after a move) a hidden trap or a secret door next to you gives itself away as a feeling, without saying where: SOMETHING FEELS WRONG HERE. or YOU FEEL A FAINT DRAFT. Search to find it.
- **Traps are harder to find:** spotting one as you walk needs the torchlight and is 1 in 4 next to you, 1 in 6 two squares away (was 1 in 2, 3 or 4, up to 3 squares, even in the dark); a search finds a trap 1 time in 2 (was 3 in 4).
- **Samples cost less CPU:** a FIRQ of their own (FirqP, below the stack) with the sample's address and volume-table entry patched into its instructions and a $80 end marker, about 80 cycles a sample instead of 115; and the sounds with nothing much above 2-2.5 kHz (thud, whoosh, knock, the guttering torch, the creak, the torch lighting and going out, the slime, wraith, orc and troll) play at 5,000-6,000 samples a second instead of 8,000. A sample now takes about a third of a 6809's time while it plays, a quarter for the slower ones. A 6309 runs the same FIRQ (a 6309-only one, working in E and F, crashed on a 6309 in VCC; it is left out for now). The synthesizer's FIRQ lost its sample test too.
- The assembler takes `<` for direct-page addressing; the test emulator runs direct-page instructions.
- **Unlocking and opening are two steps:** walking into a locked door with a key unlocks it (the padlock goes) but leaves it shut; walk into it again to open it.
- The GIME timer's clock is set once at start, not with each sound.
- The GIME setup and the palette moved to the one-shot area, and the messages' sound table out of low RAM, to make room.
- The disk's files fill granules from 32 up, then from 31 down, as RS-DOS does, so the whole disk can be used.
- **Fewer, more useful pictures in the docs:** the README shows the title, the game screen and the map; the guide drops the walking, every-monster and monsters-in-your-square sheets, shows the torch at its four levels and the things you find as close-ups, two attack-arrow views, and one monster icon for all eleven. Pictures are taken with the samples loaded.

## [0.20.1] - 2026-12-09

### Fixed
- The heart, the torch and the Ahead line's icon lost all but their gold parts when the status bar was redrawn just after a dark view (the view's "in the dark" flag was still set).

## [0.20.0] - 2026-12-09

### Added
- **Runs on a 128K CoCo 3.** Everything now lives in the top 128K: screen B moved to pages $3B-$3F, the view data page to $35 (copied there at start from where LOADM puts it) and the work page to $36. The test emulator can act as a 128K machine (pages $00-$2F alias $30-$3F), and plays the same as with 512K.
- **Rebalanced** with a bot that plays whole games (`tools/balance.py`): one new kind of monster a level instead of two, so the strongest (wraiths, vampires) come on levels 8-9; a breather of +6 HP on the stairs.
- **A blow takes a moment:** after you strike, you can't strike again for a short while (0.4 s with the dagger, about 0.5 s with the sword or the axe), so tapping SPACE fast no longer outpaces the monsters. A press too soon is ignored.
- **A chance to miss:** your blows land with a chance in 8 that depends on the monster (7 for a slime or a troll, 4 for a spider or an imp, 3 for a wraith), plus 1 with the sword or the axe. A miss reads YOU MISS THE ... with a swish.
- **The goal** is told at the start (the log and level 1's screen) and in the help: the way out is ten levels down.
- **Four new monsters:** spider (fast, black, red eyes), imp, wraith and vampire, eleven kinds in all. One more kind comes in each level, weakest first (mpool); the wraith shows (in the view, on the map and on the Ahead line) only within a square of you. Monster types now use 4 bits and the turn mask 16.
- **Sound**, after The Long Dusk's player: the GIME timer's FIRQ makes 3,000 samples a second for the 6-bit DAC while something plays (and is off otherwise). Effects made of pitch slides and fades of square waves or noise ([tools/sfx.py](tools/sfx.py)): doors creak and rattle, walls thud and sound hollow, blows, misses, wounds, deaths, pickups, discoveries, and the torch going out. The log's messages pick them (LogPut), so no game code changed.
- **Title music:** something dreadful in D minor over a bass heartbeat, two voices, looping till a key. The level and end music play once.
- **Level music:** a falling phrase on each level's screen, a semitone lower each level deeper (the notes table is chromatic, so moving its pointer transposes). **End music:** a dirge when you die, daylight when you get out.
- **Doors in the dark** get a dotted outline like the walls': dots along the top (a doorway's opening) and down the edges.
- The title screen's torches burn: their flames flicker through three shapes while it waits (AnyKey can call a hook each 1/60 s).
- The title screen's doors match the game's: two leaves with barred windows and iron knobs.
- Music is quieter (its two voices at 40 and 28 of 124), so the sounds stand out.
- **N turns sound off or on**, as N does for The Long Dusk's music.
- The player lives in BASIC's old low RAM ($0000-$03FF), copied there at start. A one-shot area from $4C00 holds what is used only at start: the player's image, the title screen and its tune, the font and the sprites (copied to the view work page, at $D000 there, freeing 2K of the view data page). The assembler learnt `phase`/`dephase` and `rti`; the test emulator has the CC flags, `RTI` and the GIME timer's FIRQ.


### Changed
- **The HP and torch bars match:** the same size (30 bytes by 6 rows) in the same grey frame; a fresh torch fills its bar as full health fills the HP bar.
- **Things on the floor are pixel art now**, like the monsters (tools/sprites.py): a found trap is a red-rimmed pit of steel spikes, and the key, the spare torch (with its flame), the stairs and each weapon (dagger, sword or axe, as it really is) are drawn in more detail. They stand on the floor at their own heights, instead of all lying flat.
- **Doors have more to them:** a barred window near the top and a round iron knob; a locked door also has a brass padlock in the middle (DoorBits, in the view data page; the padlock is pixel art from tools/sprites.py).
- On the map and the status bar a found trap matches: a red pit with spikes, instead of a magenta cross.
- Occlude moved to the view data page (it runs only while that page is mapped), freeing program memory.

## [0.17.0] - 2026-12-09

### Added
- **MAPPED nn%** replaces SEEN nn% under the map (it read oddly next to the warnings).
- **Map warnings:** while the map is up, its bottom line shows **SPOTTED!** (yellow) when a monster is hunting you and **ATTACKED!** (red) when one is in your square or has just struck.

### Changed
- **Faster drawing, about 17% per move.** The screen is the same byte for byte (checked over 300 views against 0.16.0).
  - FillRect's row loop is patched for each rectangle before its first row (the entry into the pushes, one extra push for the odd bytes, the step to the next row), so a row costs about 27 cycles on top of its pushes instead of about 97.
  - Faces that a nearer wall will cover completely aren't drawn. gen3d.py lists, for each view, about ten walls that hide others, with their squares' offsets for each facing; Occlude checks them before drawing.
  - Tried and dropped: cutting the floor and ceiling into pieces that nearer walls hide (about 0.4%, for 1.3K of tables).

## [0.16.0] - 2026-12-08

### Added
- **Smooth steps on or off (T).** With them off, a step or turn draws only its new view, not the in-between frame: almost twice as fast.
- **Help pages (? or H)**, as in The Long Dusk: your keys, then how to stay alive, over the view and the panel. SPACE turns the page; any other key goes back to the game.
- **A smaller font**, as in The Long Dusk: 5×7 letters in 6×8 cells (3 bytes wide), made by [tools/genfont.py](tools/genfont.py).
- **Map icons:** what is on the map is now a little picture per square ([tools/mapicons.py](tools/mapicons.py)): you as a yellow arrow, stairs, known traps, closed, locked and open doors, keys, torches, weapons and each kind of monster. They live in the view data page.
- **A compass rose** in the bottom right corner of the status bar, over both its rows: N, E, S and W round a cross, with the arm and letter of the way you face in yellow, and small marks for the diagonals. With smooth steps on, a turn swings the compass through the diagonal too, in step with the in-between view. The weapon in your hand moved to the info panel, and the torch moved left to close the gap.
- **Map caption:** under the map, how much of the level's open floor you have seen (SEEN nn%), and `L LEGEND`.
- **Legend (L, while the map is up):** a page over the map showing every map picture with its name; any key goes back.
- **The map is framed** in light blue (left and right; the log's rule is below it), so its edges show against the fog.
- **Help mentions hidden rooms** (without saying where or what they hold), here and in the user guide.
- **6309 code paths:** on a 6309 the message log is scrolled with `TFM`.
- **Docs split as in The Long Dusk:** the [user guide](docs/USER_GUIDE.md) and the [README](README.md) have no spoilers and nothing technical; the [technical brief](docs/TRICKS.md) (was `TECHNICAL.md`) has no spoilers; [docs/TECHNICAL.md](docs/TECHNICAL.md) is now building, changing and all the numbers, with spoilers. The in-game help no longer gives away the hidden room or the way out.
- **6309 native mode.** At start-up the game checks for a 6309 (`CLRD` clears B only on a 6309) and, if it finds one, switches it to native mode (`LDMD #1`), where the same code runs in fewer cycles. The log says "6309 FOUND: NATIVE MODE." A 6809 runs exactly as before.
- **LOADM starts the game.** The disk binary's last block puts a jump to the game at BASIC's print hook (`$0167`), so `LOADM"DUNGEON"` alone starts it; `EXEC` still works.

### Fixed
- **Turning right showed the wrong in-between view** (during development only, never released): the turn's direction was lost before the view was chosen.

### Changed
- **No ROM pack.** With the help and the new font the game no longer fits a 16K pack; it comes on disk only. The ROM pack build (`cart.asm`, `lzss.py`) and its notes are gone, and the test tools start the game from `DUNGEON.BIN` as `LOADM` would ([tools/loadgame.py](tools/loadgame.py)).
- **Info panel:** black instead of blue, with no outline; it no longer repeats your hit points or facing (the status bar shows those), the stats spaced out in two groups. The key reminders are gone (the help pages have them) except `? HELP`; the welcome message also points to `?`.
- **Pictures in the docs** all remade from this build ([tools/docshots.py](tools/docshots.py)); the unused `big_map.png` and `end_screens.png` are gone.
- **Wall heights worked out once.** Each face's column half heights used to be stepped in 8.8 fixed point every time it was drawn. HtGen now works them all out at start-up (1,714 bytes) into a second RAM page (`$3C`), mapped at `$C000` while the view is drawn, with the floor grids; each face record points to its table and holds its shortest column. About 4% fewer cycles per move; the views are byte-for-byte the same.

## [0.15.1] - 2026-12-08

### Added
- [docs/USER_GUIDE.md](docs/USER_GUIDE.md): a user guide with pictures (the screen, keys, torch, map, things you find, secret doors and the hidden room, monsters with their numbers, fighting, levels and endings, tips).
- [docs/TECHNICAL.md](docs/TECHNICAL.md): a technical brief (the 3D view, drawing fast, sprites, text and double buffering, memory and pages, the ROM pack, the world, the map's fog, tools, building and changing it).
- [tools/stress.py](tools/stress.py): boots with random RAM and presses random keys.

### Changed
- [tools/build.py](tools/build.py) also runs [tools/sprites.py](tools/sprites.py); the sprite rectangles come out in a fixed order (they could swap places between builds).

## [0.15.0] - 2026-12-08

### Changed
- **More detailed monsters.** Each monster is now pixel art (14×36 to 32×16 pixels, square on screen) in [tools/sprites.py](tools/sprites.py), turned into 28-53 rectangles each by a greedy cover (colour by colour; a rectangle may run under parts drawn later). Black outlines, eyes with pupils, teeth and tusks, ribs, armour, belts, weapons, scale and slime detail. The status bar keeps the old small shapes as icons.
- The monster shapes live in the view data page (they are drawn only in the 3D view). A monster in your square costs 20K-57K cycles to draw (troll the most).

### Added
- **Room in the pack:** the floor grids are stored as their segments' end points (52 segments, 9 bytes each) and expanded into their dots at start-up (GridGen) in the view data page, instead of 2.5K of precomputed dot offsets. The dots are placed by the same rule as before, with slightly different rounding on a few lines. The pack went from 3 bytes free to about 1.8K free before the new monsters (now 326 free).

## [0.14.8] - 2026-12-07

### Changed
- **The torch burns over time, not per step:** one unit of fuel every 128 ticks of the idle loop (about 2 seconds), so a fresh torch (100) lasts about 3½ minutes whether you walk, fight, search or stand still. The light still shrinks at 50 and 25 and goes out at 0, with the same messages; the view and gauge are redrawn as it burns.

## [0.14.7] - 2026-12-07

### Fixed
- **Map flashing with a dying torch.** The torch flicker dims the walls by switching palette colour 4, which on the map is the open squares. The flicker now leaves colour 4 alone while the map is up.

## [0.14.6] - 2026-12-07

### Fixed
- **Stepping back from a monster looked like two steps.** When you left your square, a monster in it was put on the square beyond its side, a square further away. It now stays in the square you leave, one square from you; only if that is taken (two monsters in your square) does the next go to the square on its side.

## [0.14.5] - 2026-12-07

### Changed
- **You fight the way monsters do: in the same square.** Walking into a monster's square takes you into it; the monster stands on the side you came in towards (in front of you walking forward, behind you stepping back) and wakes. Space attacks only the monster on the side of your square you face; it no longer reaches into the square ahead ("YOU SWING AT EMPTY AIR.").
- Removed the old look-only pass flags (`mapscan`) to make room in the pack.

## [0.14.4] - 2026-12-07

### Fixed
- **ROM pack: stray pixels and freezes (since 0.14.1).** The pack had grown into `$FE00-$FEFF`, which a CoCo 3 shows as its constant RAM page while `$FF90` MC3 is on (BASIC turns it on for its vectors). The unpacker read RAM there instead of the pack, corrupting the end of the 3D view data (the floor grid's dot lists): dots at random screen addresses, and at worst a runaway view. The loader now turns MC3 off (`$FF90 = $C4`, interrupts off) before unpacking; the game sets `$FF90` itself when it starts. The disk version was not affected.
- **Test tools** now model it: the emulator shows the pack's last page only while MC3 is off, and the tools boot with `$FF90 = $CC` as BASIC leaves it. The 0.14.3 pack shows the stray dots there; this one does not.

## [0.14.3] - 2026-12-07

### Changed
- **Map fog from the map itself:** the fog no longer comes from the 3D drawing. [tools/gen3d.py](tools/gen3d.py) makes `vistab`: for each square in the view cone up to 3 ahead, the lines of sight to it (from the view's camera, a square behind you, through your square) and the squares each crosses. A square goes on the map when it is lit (floor nearer than the light's edge; walls up to it, at the edge only facing a lit square) and one of its lines crosses only open squares. The eight squares round you are always seen. On 60 test views it marks the same squares as 0.14.2's column check, except a few seen only through the touching corners of two walls.
- Cheaper: about 5K cycles per key press instead of about 29K, and the map screen no longer runs the 3D view's look-only pass.

## [0.14.2] - 2026-12-07

### Fixed
- **Map fog revealed squares behind walls.** The view tables list every square that could be in view, and painting far to near draws hidden faces before nearer walls cover them; each lit face drawn used to mark its squares. Now, while the view is drawn, each screen column keeps the nearest solid face; afterwards only those faces mark their two squares, and floor squares are marked only where the grid's probe dots lie below the nearest wall. Monsters behind walls no longer wake "on sight" either.
- **All eight squares round you** go on the map again, diagonals included (0.14.1 had wrongly hidden diagonal corners).

## [0.14.1] - 2026-12-07

### Fixed
- **Map fog:** a diagonal wall square round you is revealed only when one of the two squares between it and you is open (or an open doorway). One behind two walls, such as the corners at a dead end, stays hidden.

## [0.14.0] - 2026-12-07

### Added
- **Hidden room on every level:** a 3×3 room carved before the maze, so the maze goes round it and no corridor, extra opening or other room breaks into it. The only way in is a secret door on its right side (other secret doors may also lead in). Inside: a spare torch, and from level 2 the level's weapon (sword, then axe from level 4), which is no longer left lying in the corridors.

## [0.13.0] - 2026-12-06

### Changed
- **Bigger levels:** 24×24 squares instead of 16×16 (an 11×11 maze of cells instead of 7×7), with 30 extra openings for loops.
- **Rooms:** 3-5 per level, 2×3 to 3×5 squares, carved into the maze.
- **More of everything:** doors 8 + level/2 (up to 12); monsters and traps 6 + level (up to 14); secret doors 3 + level/3. Doors only go in corridors (rock on both sides), not in the middle of rooms.
- **Map screen:** each square is 8×5 pixels so the whole level fits.
- **Memory:** a square's index is now 16-bit (y×24 + x). Monster homes are kept relative to the monster (one byte). The stack, journal and split font moved to low RAM (`$0400-$0DFF`), and the level arrays fill `$4BC0-$5FFF`.

## [0.12.0] - 2026-12-06

### Changed
- **Faster drawing:** about 12% fewer cycles per move (roughly 461K down to 405K, not counting the wait for vertical blank), with no visible change. Checked by drawing the same views with the old and the new build and comparing them byte for byte ([tools/viewdiff.py](tools/viewdiff.py)).
  - **Walls:** a lit wall face is now one rectangle for the rows all its columns share, filled a row at a time with PSHU, plus short top and bottom slivers per column written straight to the screen. Before, every column was its own FillRect, with two more for its black lines.
  - **Rectangles 2-11 bytes wide** use a PSHU kernel for their width instead of column-by-column stores.
  - **Text:** the font is split into nibbles at start-up (1K), so each character row is two table loads and two stores; PutChar is unrolled. The colour tables are rebuilt only when the colours change.
  - **Log scroll:** the row copy is unrolled (20 groups of 8 bytes, entered at the right group for the line's length).
- **Map in the dark:** the walls and doors on all eight squares round you, diagonals included, go on the map.

### Added
- [tools/prof.py](tools/prof.py): cycles per key press by routine.

## [0.11.0] - 2026-12-06

### Added
- **Secret doors:** 2 + level/3 per level, in walls between two corridors. They look and act like wall. Bumping one: "THIS WALL SOUNDS HOLLOW...". Searching with S beside it finds it 3 times in 4 ("YOU FIND A SECRET DOOR!"), and it becomes an ordinary door.

### Changed
- **Map colours:** walls dark grey, open squares light grey (were light grey and dark blue).
- **Map in the dark:** the walls and doors right beside you always go on the map, even with no light.

## [0.10.0] - 2026-12-06

### Added
- **Title screen:** DUNGEON in block letters with a shadow, a doorway between two torches, and "PRESS ANY KEY". It replaces the black view the game used to start with.
- **Space bar attacks:** space fights the monster you face: the one on that side of your square, or else one in the square ahead. With nothing there: "YOU SWING AT EMPTY AIR."
- **Key latch:** the keyboard is now also checked while a move is being drawn. A key tapped then is remembered and acted on next, instead of being missed.

### Changed
- **Arrows never attack:** walking into a monster, or towards one in your square, is blocked ("THE RAT BLOCKS YOUR WAY!").
- **Title, level and end screens** take any key, as they say.
- **Grid dots precomputed:** the dotted floor and ceiling lines are lists of screen addresses made by [tools/gen3d.py](tools/gen3d.py), with no line stepping at run time (about 3% fewer cycles per move).
- **3D view tables moved to their own page** (`$3B`, mapped at `$E000` while the view is drawn), freeing about 4K of main memory for the speedups to come.
- The info panel lists SPACE FIGHT.

### Fixed
- The assembler now rejects a label defined twice. One duplicate (`sc_lp`) was renamed; it had worked only by luck.
- The test tools boot through the new title screen and run with the MMU on.

## [0.9.0] - 2026-12-06

### Added
- **An ending:** the dungeon is 10 levels deep (`LASTLV`). Taking the stairs on level 10 wins the game: "DAYLIGHT! YOU ARE FREE." and a victory screen with a treasure chest.
- **Death screen:** "YOU HAVE DIED", the level you reached, a skull, and your kills and hit points.
- **After either ending:** a key starts a new game.

## [0.8.0] - 2026-12-06

### Added
- **Level screens:** when you enter the dungeon and each time you go down the stairs, the view shows a level screen and waits for a key. The monsters wait too. It shows:
  - "YOU ENTER THE DUNGEON" or "YOU DESCEND THE STAIRS"
  - the level number
  - a flight of steps
  - your kills and hit points

## [0.7.0] - 2026-12-06

### Changed
- **Up to four monsters in your square:** your square now holds one monster on each side, north, east, south and west.
  - A monster that reaches you takes the slot for the side it came from, if that slot is free. Otherwise it waits.
  - You see the one on the side you face, and ↑ fights it.
  - Each occupied side blocks that way; you can back off through a free side.
  - When you step away, each one goes back to the square on its side (or the square you left) and chases you.
- **Attacks only from inside your square:** monsters attack only from inside your square, each on its own type's turn. They no longer attack from the squares around you or strike back when you hit them from outside.

## [0.6.0] - 2026-12-06

### Added
- **Attacked from several sides:**
  - Monsters that reach you while another already shares your square attack from where they stand.
  - Each direction has its own indicator arrow, so attacks from several sides show at once. A hit stays red over a later miss from the same side.
  - The arrows are kept by map direction, so they turn with you.

### Changed
- **Monster in your square drawn nearer:** it now stands in the middle of the part of your square you can see, a quarter square ahead. Before it stood at the square's far edge, where it looked like the next square.

## [0.5.3] - 2026-12-06

### Fixed
- **Lopsided arrows:** the top and bottom arrows were off-centre. Their strips are now 1, 3 and 5 bytes wide (2, 6 and 10 pixels), so all four arrows are symmetric.

## [0.5.2] - 2026-12-06

### Changed
- **Attack indicator:** now a small rough arrow pointing at the attacker, made of strips 2, 4 and 8 pixels long. It costs about the same as the bar.

## [0.5.1] - 2026-12-06

### Changed
- **Attack indicator:** now a short bar in the middle of the edge the attack comes from, not the whole length of the view. It is still one fill.

## [0.5.0] - 2026-12-06

### Added
- **Attack indicator:** each monster attack flashes a bar for half a second on the side of the view it comes from (top in front, left, right, bottom behind). Red means a hit, yellow a miss.

### Changed
- **The monster in your square has a side:** it stays on the side it came in from.
  - It is drawn, and can be fought with ↑, only when you face that side.
  - It blocks only that way: you can back off in any other direction, and it chases you again.

### Fixed
- **Black view at start:** the view could stay black until you toggled the map. Work variables were never cleared, and the RAM garbage they held (such as the map's look-only flag) left them set. All variables are now cleared at start.

## [0.4.0] - 2026-12-06

### Changed
- **Monsters come into your square:** a monster that reaches you now moves into your square ("THE <MONSTER> IS UPON YOU!") before it fights. This replaces stopping at the edge of it.
  - It is drawn right in front of you whichever way you face, even if it came from behind.
  - It attacks from its next turn on.
- **Blocking:** while a monster shares your square, stepping back is blocked ("... BLOCKS YOUR WAY!") and walking forward attacks it. You can turn, but you can only leave by killing it.

## [0.3.1] - 2026-12-06

### Fixed
- **Missing corner lines:** some inside corners had no line, such as the left corner of a dead end.
  - A wall's line at its right end now goes on the first pixel past the wall: the same pixel the next wall's line would use.
  - So where two walls meet there is always exactly one line, and the pixel check that had wrongly skipped lines against dark backgrounds is gone.

## [0.3.0] - 2026-12-06

### Changed
- **Closing in:** a monster that reaches you no longer attacks from the next square.
  - It first steps up to the edge of your square, so it stands half a square away and fills the view when it is straight ahead.
  - From its next turn on, it attacks.
  - If you step away, it has to close in again.

## [0.2.0] - 2026-12-06

### Added
- **Wandering monsters:** while asleep, monsters take random steps near home.
  - They keep within 3 squares of where they started, or head back towards it.
  - Chance per step, by type: rats and goblins 4 in 8, snakes and orcs 2 in 8, slimes and trolls 1 in 8. Skeletons stand guard.
  - The view is redrawn only when a wanderer is in sight.
- **Waking on sight:** a sleeping monster also wakes when it comes into your view, not only within 4 steps.

## [0.1.0] - 2026-12-06

First public version.

### Added
- **Screen:**
  - 320×225 16-colour screen with a 3D view, info panel, message log and graphical status bar.
  - The status bar shows health, compass, torch fuel, weapon, and what is ahead.
- **3D view:**
  - Precomputed views ([tools/gen3d.py](tools/gen3d.py)): you stand mid-square, steps animate through a half-step frame, and turns through a true 45° frame.
  - Flat shading: light-grey walls, dark-grey ceiling and floor, dotted square edges.
  - One-pixel corner lines, only where walls change direction.
- **Torch:** lights 3 squares and shrinks to 2, 1 and then none as it burns down. Past the light, everything is black with dotted outlines.
- **Dungeon:** procedural levels with doors, locked doors and their keys, traps (spotting and **S** to search), torches, weapons and stairs.
- **Monsters:** rat, snake, slime, goblin, skeleton, orc and troll, each with its own speed.
  - They wake within 4 steps, follow you along the corridors and attack.
  - You lose them beyond 8 steps.
- **Between key presses:** the world runs on — the torch flickers, monsters stir and approach.
- **Map:** **M** shows a top-down map with fog of war.
- **Packaging:** ROM pack with an LZSS unpacker, RS-DOS disk image and DECB binary.
