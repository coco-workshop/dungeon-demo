# Dungeon Escape: building it, and changing it

**Spoilers!** This page, the source and the [changelog](../CHANGELOG.md) give away what's hidden in the dungeon and how it all adds up. To play first, go back to the [user guide](USER_GUIDE.md).

How it works (the 3D view, drawing fast, sprites, sound, memory, the disk and the 6309) is in the [technical brief](TRICKS.md), which has no spoilers.

## Building

To build you need **lwtools** (its `lwasm`, 4.x; on the PATH, or named by `$LWASM`) and Python 3 with Pillow for the pictures. Making the sampled sounds again (only when one changes) also needs numpy and scipy.

```
python3 tools/build.py          # generate the tables, sprites, sounds and font; assemble; write release/
python3 tools/autopilot.py 200  # play 200 key presses in the emulator, checking every level
python3 tools/stress.py 1 100   # random RAM at start, then 100 random keys at random moments
python3 tools/docshots.py       # the pictures in docs/images
python3 tools/pcm.py            # the sampled sounds, into src/sounds.snd (numpy, scipy)
```

`build.py` writes [release/DUNGEON.BIN](../release/DUNGEON.BIN) (the loader), [release/GAME.BIN](../release/GAME.BIN) (the game, which the loader reads; on its own it only says to use the loader) and [release/DUNGEON.DSK](../release/DUNGEON.DSK); the disk holds those two, `TITLE.DAT` (the title's picture for the loader, drawn by running `TitlePic` in the test emulator and run-length coded), `SOUNDS.DAT`, a copy of [src/sounds.snd](../src/sounds.snd), and `DUNGEON.SAV`, the saved game, made empty at its full size (the game only ever writes into it).

| Tool | What it does |
|---|---|
| [tools/lwasm.py](../tools/lwasm.py) | runs `lwasm` on the source and reads back its DECB output and symbols, for the tools that need the addresses |
| [tools/gen3d.py](../tools/gen3d.py) | view tables, floor grids, light tables and the map's line-of-sight table |
| [tools/sprites.py](../tools/sprites.py) | the monsters and the things on the floor, from pixel art |
| [tools/mapicons.py](../tools/mapicons.py) | the map's icons |
| [tools/sfx.py](../tools/sfx.py) | the music, the sounds' numbers and samples, and which message plays which sound |
| [tools/pcm.py](../tools/pcm.py) | the sampled sounds, made from shaped noise and tones (and one recording, in [tools/samples](../tools/samples/README.md)), packed into 8K pages |
| [tools/sfxwav.py](../tools/sfxwav.py) | the synthesized sounds and tunes as WAV files, sample for sample |
| [tools/genfont.py](../tools/genfont.py) | the letters drawn on the graphics screen (the GIME's own text shapes, 5 dots wide in 6-dot cells) |
| [tools/panelicons.py](../tools/panelicons.py) | the panel's icons, the heart's beat and the torch's flames, from pixel art |
| [tools/gimefont.py](../tools/gimefont.py) | the GIME's text characters, for drawing the text rows in screenshots |
| [tools/mkimages.py](../tools/mkimages.py) | assembles, and writes the `.BIN` and the `.dsk` |
| [tools/emu.py](../tools/emu.py), [tools/loadgame.py](../tools/loadgame.py) | the test emulator (128K or 512K, 6809 or 6309, with a stand-in for Disk BASIC's DSKCON), and starting the game in it as `LOADM` would |
| [tools/autopilot.py](../tools/autopilot.py), [tools/stress.py](../tools/stress.py) | robot players |
| [tools/balance.py](../tools/balance.py) | a bot that plays whole games like a steady player, for balancing |
| [tools/viewdiff.py](../tools/viewdiff.py) | draws the same views with two builds and compares them byte for byte |
| [tools/prof.py](../tools/prof.py), [tools/cmpcycles.py](../tools/cmpcycles.py) | cycles per key press, by routine and in all |
| [tools/cap3d.py](../tools/cap3d.py), [tools/capturn.py](../tools/capturn.py), [tools/docshots.py](../tools/docshots.py) | screenshots: the docs' pictures (graphics lines and text rows, as the GIME shows them), and (into `build/`) sheets of every monster and of a walk |

### The source

[src/dungeon.asm](../src/dungeon.asm) is the header and a list of `include`s (lwasm's `include`; its errors name the file and line). The files go in this order, one after another, as if they were one:

| File | What's in it |
|---|---|
| [defs.asm](../src/defs.asm) | equates: the memory layout, the game's constants |
| [main.asm](../src/main.asm) | start-up and the main loop: keys, moves, actions |
| [game.asm](../src/game.asm) | spotting, the level and end screens, monsters' attacks, random numbers, `GetKey` and `Idle`, monsters on the move, the map's cells |
| [view3d.asm](../src/view3d.asm) | the 3D view: faces, the floor grid, sprites, monsters, shapes |
| [screen.asm](../src/screen.asm) | the map, page flipping, the disk messages, rectangles, the split |
| [text.asm](../src/text.asm) | text: characters, the log, the text rows |
| [panel.asm](../src/panel.asm) | the panel and the status line |
| [data.asm](../src/data.asm) | data: the palette, the view's tables, the sounds' tables, messages, tunes, the variables |
| [oneshot.asm](../src/oneshot.asm) | the one-shot area (start-up only): the tune player's image, the title, setting up the GIME |
| [low3.asm](../src/low3.asm) | LOW3 (the split's code, copied to `$0800`), the font, the grids: the rest of the one-shot area |
| [loader.asm](../src/loader.asm) | the loader, `DUNGEON.BIN` |
| [datapage.asm](../src/datapage.asm) | the view data page (`$35`): the view's tables, help, menu, map, the panel's drawing |
| [low2.asm](../src/low2.asm) | LOW2: the sample player, copied below the stack |
| [workpage.asm](../src/workpage.asm) | the view work page (`$36`): sprites, and the save page |
| [levelgen.asm](../src/levelgen.asm) | the level generator (page `$34`) |

The tools that write generated blocks (between `--- ... begin (generated by ...) ---` and `--- ... end ---`) find their markers in whichever file holds them ([tools/paths.py](../tools/paths.py), `read_src` and `write_src`).

## Changing it

| To change | Edit |
|---|---|
| the monsters' looks | the art in [tools/sprites.py](../tools/sprites.py) (letters are colours; `M` is the monster's own) |
| monster hit points, damage, colour, speed, wandering | `mhpini`, `mdmg`, `mcolor`, `mper` and `wchance` in [src/data.asm](../src/data.asm) and [src/game.asm](../src/game.asm) |
| which monsters appear on which level | `mpool` (their order) and `gm_lp` in `Generate` (the first level+2 of them) |
| your chance to hit, a blow's recovery | `mhit`, `whit` and `wrec` |
| weapons | `wdmg` and `wnames` |
| how many monsters, traps, doors, rooms and secret doors | `Generate` (`gn_cnt` and the counts above each placing loop) |
| healing potions: how many, how much they heal, how many you carry | `gp_pot` and the level test before it in `Generate`; `POTHP`; `MAXPOT` (`k_pot`, `k_drink`) |
| spare torches: how many you carry, a fresh torch's fuel | `MAXTOR` (`k_torch`, `k_light`); `FRESH` |
| healing as you walk, and on the stairs | `regen` (every 16 steps) after a step; `k_s1` (+4) |
| how often a monster hits | `MonAttack` (5 in 8) |
| the play clock, and its place on the status line | `VIrq` (`clock`, `clkon`), `tinfo` and `labels` (TIME), `TimeShow` |
| the keys | `keytab` (each key's place in the matrix: its code is its position) and `main` (what each code does) |
| the text rows: the log, AHEAD and the status line | `LOGN`, `STROW`, `AHROW`, `trtab`, `labels` and `infotab` (column, row, colour); `TxtCh`, `TxtClr`, `LogScroll` |
| the panel: bars, figures, icons, counts | `st_top`/`st_tch` in `DrawStatus` and the `pnl` rectangles; `DrawInfoD` and `infotab` (the counts); the pictures in [tools/panelicons.py](../tools/panelicons.py) |
| the heart's beat, the torch's flicker | `HBeat` (its pace by health), `Flicker` and the flame frames ([tools/panelicons.py](../tools/panelicons.py)) |
| the split: where it falls, the text mode | `SPLIT`, `TROWS`, `TXTM`, `TXTLPR`, `FirqS` (in LOW3); `RULEC`, the rule above the text, drawn by `Present` |
| the hidden room | `Generate`: `hidx`/`hidy`, and the torch and weapon placed in it |
| the number of levels | `LASTLV` |
| how fast the torch burns | `Idle`: one unit every 128 ticks (`anda #127`) |
| the view's geometry, light bands, floor grid | [tools/gen3d.py](../tools/gen3d.py) |
| messages | the `m_` strings in [src/data.asm](../src/data.asm) (a few for saving and the menu in [src/datapage.asm](../src/datapage.asm) and [src/workpage.asm](../src/workpage.asm)) |
| the help pages | `hlp1` and `hlp2` (lines of x, row, colour and text) |
| the game menu | `mnpg` (its lines, as for the help pages), `mn_son` and friends (the switches), `mnkeys` (what 1-5 do) |
| the letters | [tools/genfont.py](../tools/genfont.py) |
| the music, which message plays what | [tools/sfx.py](../tools/sfx.py) (`TUNES`, `MSG`, and `PCM`, each sound's sample) |
| a sampled sound | its function in [tools/pcm.py](../tools/pcm.py), then run it and build |
| when monsters are heard | `GrowlD` (distance and volume) and `Growl` (how often) |

**Saved games.** `DUNGEON.SAV` is `SVSEC`+1 sectors: sector 0 holds the stamp `svstamp` ("DESV" and the addresses `SVBEG`, `varend` and `dataend`, so any build that moves things refuses an older save), then memory from `SVBEG` (`posx`) to the flood queue, written and read as it is. Loading keeps a few things of the moment (`keep`: which screen is hidden, the CPU, the log, the smooth-steps switch) and marks the panels to be drawn again. A variable added after `posx` is saved with the game; one that only describes the screen or the machine belongs before `posx` or in `keep`. The code is `SaveD`, `LoadD`, `DskGo`, `DskOn`/`DskOff` and `DskRw`, in the save page (`SVPG`, `$F928-$FDFF` with the view work page mapped at `$E000`; reached through `Go36` in LOW2), which also holds the end screen's drawing (`EndD`, from `EndScreen`). It loads straight into the work page: the build puts a byte into the MMU (`$FFA1`) before its block, so `LOADM` sees the work page at `$2000`, and another after it. At start `DbKeep` keeps what Disk BASIC's `DSKCON` needs. The menu (Enter or F1) and pause (Break) go from `main` to `DataKey` in the view data page; `MenuD` draws the menu like a help page, switches sound and smooth steps itself (and draws the menu again), and hands any other choice back to `main` as a key, through `pendk` (saving and loading only come that way: K does nothing, and L only shows the map's legend). While the disk is used the split is off, so `DskOn` blanks the shown screen's text rows and `DkSay` draws SAVING or LOADING there in graphics text; `DskOff` copies the rows back from the hidden screen's. A load that fails part way starts a new game.

**Real time.** The world's clock is `Idle`'s tick: the torch, the monsters' pace, your arm's recovery after a blow, the hit arrows, the panel's animations, the monsters' noises. `Idle` runs only while `GetKey` waits (for a key, or for the last one to be let go: `GkTick`), so `VIrq` counts the frames of play (`ipend`, while the clock runs) and `Idle` runs a tick (`IdleT`) for each, catching up after a move has been drawn (2 s at most at once). What happens per move on purpose: healing (every 16 steps), spotting traps ahead (`Spot`) and the odd feeling about a hidden trap or door (`Sense`, 1 in 8 after a move).

**The vertical blank's IRQ.** `VIrq` runs 60 times a second (PIA0's CB1, `$FF03` = `$35`; the vector at `$FEF7`). It sets `vflag`, which `WaitVBL` and the waits for keys use in place of polling the PIA, counts `clock` (frames, seconds, minutes, hours; saved with the game) while `clkon` (`GetKey` sets it, `AnyKey` clears it), and calls `KeyPeek` (in low RAM, after the sound player), which keeps each key's state at its last look (`kdown`) and takes a key only when it goes down: a new press waits for `GetKey` in `klatch`, or `klatch2` if that's taken (two at most); a key held down is never taken twice. `GetKey` takes from there with the IRQ off; `KHit` and `KMark` keep `KeyPeek`'s state in step when `GetKey` or `AnyKey` find a key themselves. A move whose key was pressed ahead (`kahead`) skips its in-between frame, and a plain step or turn whose in-between frame is up when another key waits leaves out its final picture (`skipok`), the next move drawing in full. The torch's flicker (`Flicker`) leaves the walls' colour in `wallc` for `VIrq` to write to `$FFB4` in the vertical blank, never during the picture. Code that drives the keyboard columns writes `$FF02` with `STA`, never `CLR`: a 6809 `CLR` reads the address first, and reading `$FF02` acknowledges the IRQ. While saving, the IRQ vector is swapped for `LDA $FF02 / RTI`.

The parts of the source between `--- ... begin (generated by ...) ---` and `--- ... end ---` are rewritten by every build.

## The numbers

- **You:** 30 hit points, healing 1 every 16 steps, 4 more on taking the stairs, and 10 from a healing potion (never past 30). You carry up to 3 potions and 3 spare torches, kept from level to level; keys (up to 9) only work on their own level. A dagger does 2-6, a sword 3-8, an axe 4-10, and each blow is followed by 24, 28 or 32/60 s before the next. Your chance to hit is the monster's (in the table, in eighths) plus 1 with the sword or the axe, and 2 less with your torch out.
- **Who's about:** each monster is one of the first level+2 kinds in the table's order (all 11 from level 9), picked evenly.
- **Monsters:**

| Monster | Hit points | Damage per hit | A step every | Wanders (chance in 8) | First seen | You hit (in 8) |
|---|---|---|---|---|---|---|
| Rat | 5 | 1-2 | 30/60 s | 4 | level 1 | 6 |
| Snake | 6 | 1-3 | 40/60 s | 2 | level 1 | 5 |
| Slime | 8 | 1-2 | 100/60 s | 1 | level 1 | 7 |
| Spider | 7 | 1-3 | 25/60 s | 4 | level 2 | 4 |
| Goblin | 9 | 1-3 | 50/60 s | 4 | level 3 | 6 |
| Imp | 10 | 1-4 | 35/60 s | 5 | level 4 | 4 |
| Skeleton | 11 | 1-4 | 70/60 s | 0 | level 5 | 6 |
| Orc | 14 | 1-5 | 60/60 s | 2 | level 6 | 6 |
| Troll | 20 | 1-7 | 90/60 s | 1 | level 7 | 7 |
| Wraith | 15 | 1-6 | 45/60 s | 3 | level 8 | 3 |
| Vampire | 22 | 1-8 | 50/60 s | 1 | level 9 | 5 |

A wraith can't be seen, on the map or in the view, or named on the Ahead line, until it is within a square of you.

- **How monsters behave:** a monster in your square strikes every 60/60 s, or at its step pace if that is slower (`FoeAtk`, `ATKGAP`), the first time 30/60 s after it comes in (`ATKHOLD`); after any blow the others in your square wait 15/60 s at least (`ATKSTAG`), so blows never land together. It hits 5 times in 8. Each blow is shown before the clock catches up any further (`Idle` stops at an event). Asleep, it wanders within 3 squares of home. It wakes within 4 walking steps of you, or when it's in your torchlight, and gives up beyond 8.
- **Sight:** the lit squares and one more in outline; past that nothing is drawn, and the Ahead line says DARKNESS.
- **The torch:** 99 units (`FRESH`), one every 128 ticks (about 2 seconds, so about 3½ minutes), in real time. It lights 4 squares down to 76, 3 from 75, 2 from 50, 1 from 25 (when the walls start to flicker), and none at 0.
- **Traps:** a spike trap costs 2-5 hit points. From level 3, one trap in 3 is poison (`O_PTRAP`): 1 hit point every 3 s for 30 s (`PsnTick`, `PSNGAP`, `PSNN`), the health bar purple meanwhile, stopped by a potion. From level 5, one in 3 is poison and one in 3 a teleporter (`O_TTRAP`): back to the level's start, (1,1), and what is there taken as a step; a monster on that square comes into your square, on the side you face. A trap found is the hidden one's object code + 1 (`IsHid`, `IsKnw`). As you walk you may spot one in the torchlight ahead, with a chance of 1 in 4 next to you or 1 in 6 two squares away (none in the dark). Searching finds a trap next to you 1 time in 2, a secret door 3 times in 4. After any move, 1 time in 8, a hidden trap or a secret door next to you gives itself away as a feeling ("SOMETHING FEELS WRONG HERE.", "YOU FEEL A FAINT DRAFT."), without saying where.
- **A level:**
  - a 24×24 maze of 11×11 cells, with 30 extra openings and 3 to 5 rooms of 2×3 to 3×5 squares;
  - 8 + the level number of monsters, up to 16, and 6 + the level number of traps, up to 14;
  - 8 + half the level number of doors, up to 12: one of them locked (two from level 3), with its key where you can reach it;
  - 3 + a third of the level number of secret doors;
  - a spare torch somewhere, a healing potion (two from level 6), and the stairs in the far quarter of the map.
- **The hidden room:** every level has one, 3×3, carved before the maze so that nothing breaks into it. Its secret door is on its right-hand side, top or bottom row, and other secret doors may lead in too. Inside: a spare torch and, from level 2, the level's weapon (a sword; an axe from level 4), which isn't left anywhere else.
- **The end:** the stairs on level 10 lead out to daylight.
- **SPACE:** with a monster on the side you face, a blow (`k_fslot`); else it opens the door ahead, shuts an open one (`k_close`), or unlocks a locked one with a key (`k_space`: a second SPACE opens it), else on the stairs it takes them (`KaStair`, in LOW3), else a swing at the air. The door ahead comes before the stairs underfoot. A monster in your square blocks the stairs and doors, as it does a step. Walking onto the stairs or into a door only says so (`k_onst`, `k_shut`, `k_lock`).
- **Monster noises:** a monster makes its noise when it wakes to hunt you, and the nearest within 7 walking steps makes it every 1.5-3.6 seconds, at full volume within 1 step, 70% at 2-3, 45% at 4-5, 25% at 6-7.
