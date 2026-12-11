# Dungeon Escape — User Guide

*For version 0.23.0. Text CC BY-SA 4.0. This guide has no spoilers. For how the game works inside, see [For programmers](#for-programmers).*

You are an adventurer with a torch, a dagger and 30 hit points, at the top of a dungeon ten levels deep. Somewhere on each level a stair leads further down, and somewhere below, they say, is a way out. Find it before your torch, or your luck, runs out.

![Title screen](images/title_screen.png)

## Contents

1. [Getting started](#getting-started)
2. [The screen](#the-screen)
3. [Keys](#keys)
4. [Moving around](#moving-around)
5. [Your torch](#your-torch)
6. [The map](#the-map)
7. [Things you will find](#things-you-will-find)
8. [Secret doors](#secret-doors)
9. [Monsters](#monsters)
10. [Fighting](#fighting)
11. [Levels and death](#levels-and-death)
12. [Saving the game](#saving-the-game)
13. [Tips](#tips)
14. [For programmers](#for-programmers)

## Getting started

Dungeon Escape needs a **Tandy Color Computer 3 with 128K** or more, or an emulator set up as one.

| How | What to do |
|---|---|
| Disk | Mount [`release/DUNGEON.dsk`](../release/DUNGEON.dsk) in drive 0, then type `LOADM"DUNGEON"`. It starts by itself. |
| XRoar | Choose a CoCo 3 and an RGB monitor: `-machine coco3 -tv-input rgb`, mount the disk and `LOADM"DUNGEON"`. 128K plays the game; `-ram 512` also gives the sampled sounds. |

The title screen plays a slow, dark tune and waits for a key. How long you take to press it shuffles the dice, so every game is different. A screen then shows *Level 1*; press a key again to enter the dungeon.

**Sound:** nearly everything has a sound: footsteps, doors, locks, blows and misses, traps, things you pick up, the torch catching and guttering, and monsters dying. On a CoCo 3 with **512K**, started from the disk, these are recorded-style sounds, and you can **hear monsters** near you, louder as they get closer, even ones you can't see. On 128K the sounds are simpler, and there are no monster noises. A short phrase plays as you go down to each level, a little lower each time, and the end has its own music. **N** turns all sound off or on.

On a 512K machine the game reads its sounds from the disk as it starts, which takes a few seconds from a floppy (a little longer in some emulators); the screen says LOADING... meanwhile. If it can't, the message log says so: "SOUND SAMPLES NOT LOADED", with a number for how far it got (0: no Disk BASIC, 1: not 512K, 2 to 4: the disk couldn't be read or the file is missing).

> **VCC tip:** if the arrow keys do nothing, look at *Configuration → Joysticks*. A joystick set to *Keyboard* with the arrow-key layout takes the arrows away from the CoCo.

## The screen

![The game screen, numbered](images/guide_screen.png)

1. **The view:** what lies ahead of you, in 3D. Walls are light grey, floor and ceiling dark grey, and doors wood-coloured. Dotted lines mark the edges of the squares.
2. **The info panel:** your record: the level you are on, the keys you hold, your kills, your position (X, Y), your step count, your play time so far (see [Levels and death](#levels-and-death)) and the weapon in your hand, and a reminder that **?** brings up the help.
3. **The message log:** what has just happened, newest at the bottom. White is ordinary news, yellow is good news or a discovery, and red is trouble.
4. **Health:** the heart, a bar, and your hit points out of 30.
5. **Torch:** how much fuel your torch has left, in a bar like the health bar: full for a fresh torch.
6. **Ahead:** what is straight in front of you and how far, as far as you can see. A monster is shown with its hit points.
7. **Compass:** N, E, S and W round a cross, with small marks between them; the way you face is the yellow arm and letter. As you turn, it swings through the diagonal with the view.

## Keys

| Key | What it does |
|---|---|
| **↑** | Walk forward. Walking into a door opens it (a locked one needs a key); walking into a monster's square puts you face to face with it. |
| **↓** | Step back, without turning round. |
| **←** / **→** | Turn left / right on the spot. |
| **Space** | Attack the monster on the side of your square that you face. |
| **S** | Search the four squares around you for traps and secret doors. |
| **M** | Show or hide the map. |
| **T** | Smooth steps on or off (see [Moving around](#moving-around)). |
| **?** or **H** | The help pages (below). |
| **N** | Sound on or off. |
| **Enter** or **F1** | The game menu (below). |
| **K** | Save the game: press it twice (see [Saving the game](#saving-the-game)). |
| **L** | Load your saved game: press it twice. While the map is up, **L** is instead the map's legend, what each picture on the map means; any key goes back. |
| **P** | Pause: nothing moves, and your torch doesn't burn, until you press a key. |

The title, level and end screens take any key.

### The game menu

Press **Enter** (or **F1**) for the game menu. The game waits while it is up. Press a number to choose, or any other key to go back:

![The game menu](images/guide_menu.png)

1. **Save your game**, and 2. **Load your saved game** (see [Saving the game](#saving-the-game)): from the menu there's no need to press twice.
3. **Help**: the help pages, as with **?**.
4. **Sound** and 5. **Smooth steps**: the menu shows each switch as it is (ON or OFF); choosing one turns it the other way, as **N** and **T** do.

### Help

Press **?** (the **/** key, with or without SHIFT) or **H** for two pages of help over the view and the panel: your keys, then how to stay alive. **SPACE** turns the page; any other key takes you back to the game.

![The help pages](images/guide_help.png)

A key you press while the game is still drawing your last move is not lost: it is done as soon as that move is finished. Holding a key down does not repeat it.

## Moving around

Each level is a maze of narrow corridors and a few small rooms. You stand in the middle of a square and move one square at a time. Turning is on the spot, a quarter turn at a time. Every step and turn is shown with an in-between frame, so you can follow where you are going. Press **T** to switch these off ("SMOOTH STEPS OFF: ONE FRAME A MOVE."): each move then draws only its new view, which is quicker. **T** again switches them back on.

Walking into a wall does nothing but hurt your pride: "OUCH! A WALL BLOCKS THE WAY." Walking into a closed door opens it, and it stays open.

You heal slowly as you walk, and a little more each time you go down the stairs. A **healing potion** heals a good deal more.

## Your torch

Your torch lights the way, and it burns whether you move or not.

- A fresh torch lights your square and the two ahead. The gauge in the status bar shows how much is left: a fresh torch lasts a few minutes.
- "YOUR TORCH BURNS LOWER.": it lights one square less.
- "YOUR TORCH IS FLICKERING.": only your own square is lit, and the walls start to flicker.
- "YOUR TORCH BURNS OUT. IT IS DARK!": nothing is lit.
- Past the light you see only dotted outlines of the walls, and monsters' eyes glowing, one square further and no more. Beyond that it is dark, and the Ahead line says **DARKNESS**.

![The torch burning down](images/light_preview.png)

Picking up a spare torch replaces yours with a fresh one. Keep an eye out for them.

## The map

Press **M** to unfold your map; press it again to put it away. The game keeps going while the map is up, and you can still walk and turn.

![The map](images/guide_map.png)

Under the map, **MAPPED** tells you how much of the level's open floor is on your map so far; **L LEGEND** is a reminder of the legend key. Between them, a warning shows while you look at the map: **SPOTTED!** in yellow when a monster is hunting you, and **ATTACKED!** in red when one is in your square or has just struck at you. A level's secrets count too, so you may not reach 100% without finding them.

The map starts blank and fills in as you explore:

- **Your torchlight:** the squares it reaches go on the map, along with the walls at the edge of the light. Nothing behind a wall is shown until you go and look.
- **The eight squares around you:** their walls and doors always go on the map, even in total darkness, as if you felt your way.

![What the map shows (each kind of monster has its own icon)](images/guide_map_icons.png)

Press **L** while the map is up for the legend. Dark grey squares are walls and light grey squares open floor. On the floor, from left to right above:

- **You:** a yellow arrow on black, pointing the way you face.
- **The stairs down.**
- **A trap you know about:** a red-rimmed pit of spikes.
- **Doors:** closed, locked (with a gold lock) and open.
- **A key, a spare torch, a weapon and a healing potion.**
- **Monsters,** each in its own colour: shown only while you can see them.

## Things you will find

![Things you will find](images/guide_things.png)

- **Stairs down:** walk onto them to go down to the next level.
- **Doors:** wooden, with a barred window and an iron knob. Walk into one to open it.
- **Locked doors:** these have a brass padlock on them. "THE DOOR IS LOCKED. FIND A KEY." Walk into one with a key to unlock it, using up the key, then walk into it again to open it. The key is somewhere on the same level.
- **Keys:** picked up as you walk over them. The info panel shows how many you hold.
- **Spare torches:** see [Your torch](#your-torch).
- **Healing potions:** a small red flask with a cork. Step on it and you drink it at once: "YOU DRINK A HEALING POTION.", worth 10 hit points (never more than 30). There's one on every level, and two on the deeper ones.
- **Weapons:** you start with a **dagger**; better ones are out there to be found. You take a weapon only if it is better than yours ("YOU LEAVE THE DAGGER." otherwise).
- **Traps:** hidden spike traps are scattered about.
  - **A feeling:** now and then, standing next to a hidden trap, you may get a bad feeling: "SOMETHING FEELS WRONG HERE." It doesn't say where. Searching is how to find out.
  - **Spotting:** as you walk you may spot one ahead, in the torchlight: "YOU SPOT A TRAP AHEAD!". It isn't likely, and the nearer it is, the better your chance.
  - **Searching:** **S** looks for traps in the four squares around you. It doesn't always find them.
  - **Known traps:** you step around them safely.
  - **Unknown traps:** stepping on one hurts.

## Secret doors

Some walls are really **secret doors**. They look exactly like wall, but walking into one gives you a clue: "THIS WALL SOUNDS HOLLOW...". Now and then, standing next to one, you may also feel "A FAINT DRAFT." without being told where. Search (**S**) next to it, perhaps more than once, until "YOU FIND A SECRET DOOR!". It is then an ordinary door. Somewhere there may be a **hidden room**; where it is, and what it holds, is for you to find out.

![Finding a secret door](images/guide_secret.png)

## Monsters

Rats, snakes and slimes, then spiders, goblins, imps, skeletons, orcs and trolls, and worse the deeper you go. Some things down there are hard to see until they are right next to you. The monsters live in real time: they keep moving while you stand and think. With 512K you can often hear one before you see it.

- **Asleep,** a monster potters about near where it started. Some wander a lot, some hardly move.
- **It wakes** when you come close, or when it comes into your torchlight. With 512K you'll hear it as it does.
- **Awake,** it follows you through the corridors, each kind at its own speed.
- **You can lose it** if you get far enough away.

The **Ahead** line in the status bar names a monster in front of you and shows its hit points.

## Fighting

Fights happen **inside a square**. A monster that reaches you comes into your square ("THE GOBLIN IS UPON YOU!"), on the side it came from. You attack a monster the same way: walk into its square, and it stands on the side you came in towards.

- Your square has room for **one monster on each of its four sides**. You see the one on the side you face, close up.
- **Space** attacks the monster on the side you face. Turn to face another.
- **Each blow takes a moment.** Pressing SPACE faster won't make you strike faster.
- **You can miss,** more often against the tougher monsters (orcs, trolls, and wraiths most of all), and a better weapon hits harder and a little more often. **In the dark**, with your torch out, you miss more: you're fighting what you can't see.
- **A monster** in your square attacks when its turn comes. It doesn't always hit.
- **Attack arrows:** each attack flashes a small arrow at the edge of the view, pointing at the attacker: top for in front, left or right for beside you, bottom for behind. **Red** means it hit you, **yellow** that it missed. Attacks from several sides show together. An arrow goes as soon as there's nothing on that side any more.

![Attack arrows](images/attack_indicator.png)

- **Backing off:** a side with a monster on it blocks that way, but you can leave through any free side. The monster stays in the square you left, one square from you, and chases you again.

## Levels and death

![Level screen](images/level_screen.png)

Going down the stairs gives you a short rest, which heals a little. Each time you go down the stairs, a screen shows the new level with your kills and hit points. Deeper levels have more monsters, doors, traps and secret doors.

You have **one life**. If your hit points reach 0, the game is over, and the next game starts again from level 1. Get to the bottom of the dungeon, and find out what's there.

**Your time** is your score. The end screen shows how long the game took (**TIME** hours:minutes:seconds). Only play counts: the clock stops while the menu, the help, the map's legend, a pause or a level screen is up, and a loaded game carries on from the time it was saved with.

## Saving the game

Choose **1** in the [game menu](#the-game-menu), or press **K** twice, to save the game. (The first **K** asks: **PRESS K AGAIN TO SAVE YOUR GAME.** Any other key carries on.) It goes to the file `DUNGEON.SAV` on the game's disk, in the drive the game was loaded from, and the log says **GAME SAVED.** There is one saved game: saving again replaces it.

Choose **2** in the menu, or press **L** twice, to load it. (The first **L** asks: **PRESS L AGAIN TO LOAD YOUR GAME.**) You are back where you saved, with the same level, health, torch, weapon, keys and map, and the log says **GAME LOADED.** (On the map, **L** shows the legend instead: put the map away first.)

The drive runs for a moment each time, and the sound stops while it does. Saving needs the game started from its disk (`LOADM"DUNGEON"`), and a disk that isn't write-protected. If something goes wrong, the log says so:

| Message | What it means |
|---|---|
| THERE'S NO SAVED GAME YET. | Nothing has been saved on this disk, or it was saved by a different version of the game. |
| DISK ERROR. | The disk couldn't be read or written: is it write-protected, or out of the drive? If a load fails part way, a new game starts. |
| NO DUNGEON.SAV ON THE DISK. | The disk in the drive isn't the game's disk. |
| NEEDS DISK BASIC. | The game was started without Disk BASIC (from the plain `DUNGEON.BIN`, say), so it can't use the disk. |

## Tips

- **Light is life.** Watch the torch gauge. Pick up spare torches on the way, and don't linger in a level once it is half burnt.
- **Search dead ends.** A wall that sounds hollow is worth an **S** or two.
- **Pick your fights.** Not every monster is worth fighting with a dagger and a few hit points.
- **Don't get surrounded.** With monsters on several sides, back out through a free side and take them one at a time.
- **Check the Ahead line.** It names what is in front of you, with a monster's hit points and how far away it is.

## For programmers

How it works (the 3D view, drawing fast, sprites, sound, memory, the disk and the 6309) is in the [technical brief](TRICKS.md), which has no spoilers. How to build and change it, and all the numbers, are in [TECHNICAL.md](TECHNICAL.md). That page, the source and the [changelog](../CHANGELOG.md) are **full of spoilers**.
