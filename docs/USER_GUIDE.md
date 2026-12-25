# Dungeon Escape — User Guide

*For version 0.29.0. Text CC BY-SA 4.0. This guide has no spoilers. For how the game works inside, see [For programmers](#for-programmers).*

You are an adventurer with a torch, a dagger and 30 hit points, at the top of a dungeon ten levels deep. Somewhere on each level a stair leads further down, and somewhere below, they say, is a way out. Find it before your torch, or your luck, runs out.

![Title screen](images/title_screen.png?v=0.29.0)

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

Dungeon Escape needs a **Tandy Color Computer 3 with 512K** or more, or an emulator set up as one. On a 128K machine it says so and goes back to BASIC.

| How | What to do |
|---|---|
| Disk | Mount [`release/DUNGEON.DSK`](../release/DUNGEON.DSK) in drive 0, then type `LOADM"DUNGEON"`. It starts by itself. |
| XRoar | Choose a CoCo 3 and an RGB monitor: `-machine coco3 -tv-input rgb`, with `-ram 512`, mount the disk and `LOADM"DUNGEON"`. |

The title screen plays a slow, dark tune and waits for a key. How long you take to press it shuffles the dice, so every game is different. A screen then shows *Level 1*; press a key again to enter the dungeon.

**Sound:** nearly everything has a sound: footsteps, doors, locks, blows and misses, traps, things you pick up, the torch catching and guttering, and monsters dying. They are recorded-style sounds, and you can **hear monsters** near you, louder as they get closer, even ones you can't see. A short phrase plays as you go down to each level, a little lower each time, and the end has its own music. The [game menu](#the-game-menu) turns all sound off or on.

The game reads itself and its sounds from the disk as it starts, which takes a while from a floppy (half a minute or so); meanwhile the title picture shows, with a yellow bar filling under it. If something is missing, it says so and goes back to BASIC: "DUNGEON ESCAPE NEEDS A 512K COCO 3", "SOUNDS.DAT IS MISSING OR WRONG", "GAME.BIN IS MISSING" or "DISK ERROR". (`LOADM"GAME"` on its own only says to use `LOADM"DUNGEON"`.) If the disk stops reading part way through, even after several tries, the border turns red and the game stops there: reset the machine and load it again.

> **VCC tip:** if the arrow keys do nothing, look at *Configuration → Joysticks*. A joystick set to *Keyboard* with the arrow-key layout takes the arrows away from the CoCo.

## The screen

![The game screen, numbered](images/guide_screen.png?v=0.29.0)

The top of the screen is pictures, the bottom is text: the view and the panel above the blue line, the message log and two status lines below it.

1. **The view:** what lies ahead of you, in 3D. Walls are light grey, floor and ceiling dark grey, and doors wood-coloured. Dotted lines mark the edges of the squares.
2. **Health:** the heart, a bar, and your hit points out of 30. The heart beats faster when you're hurt.
3. **Torch:** how much your torch has left, as a bar and a percentage: 99% for a fresh torch. The flame flickers while it burns.
4. **What you carry:** your weapon, then your keys, healing potions and spare torches, each with how many you hold.
5. **Ahead:** a picture of what is straight in front of you.
6. **Compass:** the way you face is the yellow arm; north has a red tip. As you turn, it swings through the diagonal with the view.
7. **The message log:** what has just happened, newest at the bottom. White is ordinary news, yellow is good news or a discovery, green is help and healing, and red is trouble.
8. **The Ahead line:** what is straight in front of you and how far, as far as you can see. A monster is shown with its hit points.
9. **The status line:** the level you are on, your kills, your step count, your play time so far (see [Levels and death](#levels-and-death)), the weapon in your hand, and a reminder that **?** brings up the help.

## Keys

| Key | What it does |
|---|---|
| **↑** | Walk forward. Walking into a monster's square puts you face to face with it; a door stops you until you open it. |
| **↓** | Step back, without turning round. |
| **←** / **→** | Turn left / right on the spot. |
| **Space** | Attack the monster on the side of your square that you face. With no monster in your square: open (or close) the door ahead, unlock a locked one (with a key), or, standing on the stairs, go down them. |
| **S** | Search the four squares around you for traps and secret doors. |
| **P** | Drink a healing potion. |
| **T** | Light a spare torch. |
| **M** | Show or hide the map. |
| **?** or **H** | The help pages (below). |
| **Enter** or **F1** | The game menu (below): saving, loading, help, sound and smooth steps. |
| **L** | While the map is up: the map's legend, what each picture on the map means; any key goes back. |
| **Break** | Pause: nothing moves, and your torch doesn't burn, until you press a key. |

The title, level and end screens take any key. When you die, you scream and fall, and the end screen ignores the keys until two seconds after.

### The game menu

Press **Enter** (or **F1**) for the game menu. The game waits while it is up. Press a number to choose, or any other key to go back:

![The game menu](images/guide_menu.png?v=0.29.0)

1. **Save your game**, and 2. **Load your saved game** (see [Saving the game](#saving-the-game)): saving and loading are only here.
3. **Help**: the help pages, as with **?**.
4. **Sound** and 5. **Smooth steps**: the menu shows each switch as it is (ON or OFF); pressing the number turns it the other way, and the menu stays up so you can see it change.

### Help

Press **?** (the **/** key, with or without SHIFT) or **H** for two pages of help over the view and the panel: your keys, then how to stay alive. **SPACE** turns the page; any other key takes you back to the game.

![The help pages](images/guide_help.png?v=0.29.0)

A key you press while the game is still drawing your last move is not lost: it is done as soon as that move is finished. Holding a key down does not repeat it.

## Moving around

Each level is a maze of narrow corridors and a few small rooms. You stand in the middle of a square and move one square at a time. Turning is on the spot, a quarter turn at a time. Every step and turn is shown with an in-between frame, so you can follow where you are going. Switch **Smooth steps** off in the [game menu](#the-game-menu) and each move draws only its new view, which is quicker. Press keys quickly and the game keeps up: a move pressed while the last is still being drawn skips its in-between frame, and up to two presses wait their turn. Holding a key down makes one move, not many.

Steps and turns aren't written in the log: the view shows them. Walking into a wall does nothing but make a thump. Walking into a closed door opens it, and it stays open.

You heal slowly as you walk, and a little more each time you go down the stairs. A **healing potion** heals a good deal more.

## Your torch

Your torch lights the way, and it burns whether you move or not.

- A fresh torch lights your square and the three ahead. The torch bar in the panel shows how much is left: a fresh torch (99%) lasts a few minutes.
- "Your torch burns lower.": it lights one square less (this happens twice, at 75% and at 50%).
- "Your torch is flickering.": only your own square is lit, and the walls start to flicker.
- "Your torch burns out. It is dark!": nothing is lit, until you light another.
- Past the light you see only dotted outlines of the walls, and monsters' eyes glowing, one square further and no more. Beyond that it is dark, and the Ahead line says **darkness**.

![The torch burning down](images/light_preview.png?v=0.29.0)

**Spare torches** are picked up as you walk over them ("You pick up a spare torch."). You can carry three; the panel shows how many you have. Press **T** to light one: you get a fresh torch, and whatever was left of the old one is gone. So when yours burns out, you stay in the dark until you press **T**. Keep an eye out for them.

## The map

Press **M** to unfold your map; press it again to put it away. The game keeps going while the map is up, and you can still walk and turn.

![The map](images/guide_map.png?v=0.29.0)

Under the map, **MAPPED** tells you how much of the level's open floor is on your map so far; **L: LEGEND** is a reminder of the legend key. Between them, a warning shows while you look at the map: **SPOTTED!** in yellow when a monster is hunting you, and **ATTACKED!** in red when one is in your square or has just struck at you. A level's secrets count too, so you may not reach 100% without finding them.

The map starts blank and fills in as you explore:

- **Your torchlight:** the squares it reaches go on the map, along with the walls at the edge of the light. Nothing behind a wall is shown until you go and look.
- **The eight squares around you:** their walls and doors always go on the map, even in total darkness, as if you felt your way.

![What the map shows (each kind of monster has its own icon)](images/guide_map_icons.png?v=0.29.0)

Press **L** while the map is up for the legend. Dark grey squares are walls and light grey squares open floor. On the floor, from left to right above:

- **You:** a yellow arrow on black, pointing the way you face.
- **The stairs down.**
- **Traps you know about:** a red-rimmed pit of spikes, a red-rimmed pit of green poison, or a cyan ring (a teleporter).
- **Doors:** closed, locked (with a gold lock) and open.
- **A key, a spare torch, a weapon and a healing potion.**
- **Monsters,** each in its own colour: shown only while you can see them.

## Things you will find

![Things you will find](images/guide_things.png?v=0.29.0)

- **Stairs down:** they show at your feet while you stand on them. Press **SPACE** there to go down to the next level ("Stairs! SPACE takes them." when you step on). If you face a door, SPACE works the door instead: turn away from it first. You can walk past them. A monster in your square must be fought off first: it blocks the way.
- **Doors:** wooden, with a barred window and an iron knob. Face one and press **SPACE** to open it ("The door is shut. SPACE opens it." if you walk into it), and **SPACE** again to close it. Monsters can't get through a shut door.
- **Locked doors:** these have a brass padlock on them. Walking into one only tells you so: "The door is locked. Find a key." (or, with a key, "The door is locked. SPACE unlocks it."). Face it and press **SPACE** to unlock it, using up a key, then **SPACE** again to open it. A monster in your square must be fought off before you can open or unlock a door, or take the stairs. The key is somewhere on the same level.
- **Keys:** picked up as you walk over them. The panel shows how many you hold.
- **Spare torches:** see [Your torch](#your-torch).
- **Healing potions:** a small red flask with a cork. Step on it and you pick it up ("You pick up a healing potion."); you can carry three, and keep them from level to level. Press **P** to drink one, worth 10 hit points (never more than 30): drunk at full health, it's wasted. There's one on every level, and two on the deeper ones.
- **Weapons:** you start with a **dagger**; better ones are out there to be found. You take a weapon only if it is better than yours ("You leave the dagger." otherwise).
- **Traps:** hidden traps are scattered about. There are three kinds, and the deeper ones show up further down:
  - **Spikes** hurt you once.
  - **Poison** hurts you a little at a time for a while; your health bar turns purple meanwhile. A healing potion cures it.
  - **A teleporter** sends you back to where you started the level.
  - **A feeling:** now and then, standing next to a hidden trap, you may get a bad feeling: "Something feels wrong here." It doesn't say where. Searching is how to find out.
  - **Spotting:** as you walk you may spot one ahead, in the torchlight: "You spot a trap ahead!". It isn't likely, and the nearer it is, the better your chance.
  - **Searching:** **S** looks for traps in the four squares around you. It doesn't always find them.
  - **Known traps:** you step around them safely.
  - **Unknown traps:** stepping on one springs it. Once sprung, it is a known trap.

## Secret doors

Some walls are really **secret doors**. They look exactly like wall, but walking into one gives you a clue: "This wall sounds hollow...". Now and then, standing next to one, you may also feel "a faint draft" without being told where. Search (**S**) next to it, perhaps more than once, until "You find a secret door!". It is then an ordinary door. Somewhere there may be a **hidden room**; where it is, and what it holds, is for you to find out.

![Finding a secret door](images/guide_secret.png?v=0.29.0)

## Monsters

Rats, snakes and slimes, then spiders, goblins, imps, skeletons, orcs and trolls, and worse the deeper you go. Some things down there are hard to see until they are right next to you. The monsters live in real time: they keep moving while you stand and think. With 512K you can often hear one before you see it.

- **Asleep,** a monster potters about near where it started. Some wander a lot, some hardly move.
- **It wakes** when you come close, or when it comes into your torchlight. With 512K you'll hear it as it does.
- **Awake,** it follows you through the corridors, each kind at its own speed.
- **You can lose it** if you get far enough away.

The **Ahead** line below the log names a monster in front of you and shows its hit points.

## Fighting

Fights happen **inside a square**. A monster that reaches you comes into your square ("The goblin is upon you!"), on the side it came from. You attack a monster the same way: walk into its square, and it stands on the side you came in towards.

- Your square has room for **one monster on each of its four sides**. You see the one on the side you face, close up.
- **Space** attacks the monster on the side you face. Turn to face another.
- **Each blow takes a moment.** Pressing SPACE faster won't make you strike faster.
- **You can miss,** more often against the tougher monsters (orcs, trolls, and wraiths most of all), and a better weapon hits harder and a little more often. **In the dark**, with your torch out, you miss more: you're fighting what you can't see.
- **A monster** in your square attacks when its turn comes. It doesn't always hit.
- **Attack arrows:** each attack flashes a small arrow at the edge of the view, pointing at the attacker: top for in front, left or right for beside you, bottom for behind. **Red** means it hit you, **yellow** that it missed. Attacks from several sides show together. An arrow goes as soon as there's nothing on that side any more.

![Attack arrows](images/attack_indicator.png?v=0.29.0)

- **Backing off:** a side with a monster on it blocks that way, but you can leave through any free side. The monster stays in the square you left, one square from you, and chases you again.

## Levels and death

![Level screen](images/level_screen.png?v=0.29.0)

Going down the stairs gives you a short rest, which heals a little. Each time you go down the stairs, a screen shows the new level with your kills and hit points. Deeper levels have more monsters, doors, traps and secret doors.

You have **one life**. If your hit points reach 0, the game is over, and the next game starts again from level 1. Get to the bottom of the dungeon, and find out what's there.

**Your time** is your score. The end screen shows how long the game took (**TIME** hours:minutes:seconds). Only play counts: the clock stops while the menu, the help, the map's legend, a pause or a level screen is up, and a loaded game carries on from the time it was saved with.

## Saving the game

Choose **1** in the [game menu](#the-game-menu) (**Enter** or **F1**) to save the game. It goes to the file `DUNGEON.SAV` on the game's disk, in the drive the game was loaded from, and the log says **Game saved.** There is one saved game: saving again replaces it.

Choose **2** in the menu to load it. You are back where you saved, with the same level, health, torch, weapon, keys, potions, spare torches and map, and the log says **Game loaded.**

The drive runs for a moment each time, the sound stops while it does, and **SAVING YOUR GAME...** or **LOADING YOUR GAME...** shows below the view instead of the log. Saving needs the game started from its disk (`LOADM"DUNGEON"`), and a disk that isn't write-protected. If something goes wrong, the log says so:

| Message | What it means |
|---|---|
| There's no saved game yet. | Nothing has been saved on this disk, or it was saved by a different version of the game. |
| Disk error. | The disk couldn't be read or written: is it write-protected, or out of the drive? If a load fails part way, a new game starts. |
| No DUNGEON.SAV on the disk. | The disk in the drive isn't the game's disk. |

## Tips

- **Light is life.** Watch the torch bar. Pick up spare torches on the way, and don't linger in a level once your torch is half burnt.
- **Keep a potion.** Drink it when you need it, not the moment you find it.
- **Search dead ends.** A wall that sounds hollow is worth an **S** or two.
- **Pick your fights.** Not every monster is worth fighting with a dagger and a few hit points.
- **Don't get surrounded.** With monsters on several sides, back out through a free side and take them one at a time.
- **Check the Ahead line.** It names what is in front of you, with a monster's hit points and how far away it is.

## For programmers

How it works (the 3D view, drawing fast, sprites, sound, memory, the disk and the 6309) is in the [technical brief](TRICKS.md), which has no spoilers. How to build and change it, and all the numbers, are in [TECHNICAL.md](TECHNICAL.md). That page, the source and the [changelog](../CHANGELOG.md) are **full of spoilers**.
