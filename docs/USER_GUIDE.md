# DUNGEON — User Guide

*For version 0.16. Text CC BY-SA 4.0. How it works inside: the [technical brief](TECHNICAL.md).*

You are an adventurer with a torch, a dagger and 30 hit points, at the top of a dungeon ten levels deep. Somewhere on each level a stair leads further down. The stairs on level 10 lead out to daylight. Find them before your torch, or your luck, runs out.

![Title screen](images/title_screen.png)

## Contents

1. [Getting started](#getting-started)
2. [The screen](#the-screen)
3. [Keys](#keys)
4. [Moving around](#moving-around)
5. [Your torch](#your-torch)
6. [The map](#the-map)
7. [Things you will find](#things-you-will-find)
8. [Secret doors and the hidden room](#secret-doors-and-the-hidden-room)
9. [Monsters](#monsters)
10. [Fighting](#fighting)
11. [Levels, death and victory](#levels-death-and-victory)
12. [Tips](#tips)

## Getting started

DUNGEON needs a **Tandy Color Computer 3 with 512K**, or an emulator set up as one. On a CoCo 3 with a **6309** it runs faster: it finds the 6309 and switches it to native mode ("6309 FOUND: NATIVE MODE." in the log).

| How | What to do |
|---|---|
| Disk | Mount [`release/DUNGEON.dsk`](../release/DUNGEON.dsk) in drive 0, then type `LOADM"DUNGEON"`. It starts by itself |
| XRoar | Choose a CoCo 3 with 512K and an RGB monitor: `-machine coco3 -ram 512 -tv-input rgb` |

The game has outgrown a 16K ROM pack, so it now comes on disk only.

The title screen waits for a key. How long you take to press it shuffles the dice, so every game is different. A screen then shows *Level 1*; press a key again to enter the dungeon.

> **VCC tip:** if the arrow keys do nothing, look at *Configuration → Joysticks*. A joystick set to *Keyboard* with the arrow-key layout takes the arrows away from the CoCo.

## The screen

![The game screen, numbered](images/guide_screen.png)

1. **The view:** what lies ahead of you, in 3D. Walls are light grey, floor and ceiling dark grey, and doors wood-coloured. Dotted lines mark the edges of the squares.
2. **The info panel:** your hit points, level, kills and keys, which way you face, your position (X, Y) and your step count, with a reminder of the keys.
3. **The message log:** what has just happened, newest at the bottom. White is ordinary news, yellow is good news or a discovery, and red is trouble.
4. **Health:** the heart, a bar, and your hit points out of 30.
5. **Compass:** the way you face: N, E, S or W.
6. **Torch:** how much fuel your torch has left.
7. **Weapon:** what you are holding (dagger, sword or axe).
8. **Ahead:** what is straight in front of you and how far. A monster is shown with its hit points.

## Keys

| Key | What it does |
|---|---|
| **↑** | Walk forward. Walking into a door opens it; walking into a monster's square puts you face to face with it. |
| **↓** | Step back, without turning round. |
| **←** / **→** | Turn left / right on the spot. |
| **Space** | Attack the monster on the side of your square that you face. |
| **S** | Search the four squares around you for traps and secret doors. |
| **M** | Show or hide the map. |
| **T** | Smooth steps on or off (see [Moving around](#moving-around)). |
| **?** or **H** | The help pages (below). |

The title, level and end screens take any key.

### Help

Press **?** (the **/** key, with or without SHIFT) or **H** for two pages of help over the view and the panel: your keys, then how to stay alive. **SPACE** turns the page; any other key takes you back to the game.

![The help pages](images/guide_help.png)

A key you press while the game is still drawing your last move is not lost: it is done as soon as that move is finished. Holding a key down does not repeat it.

## Moving around

Each level is a maze of 24 × 24 squares, with narrow corridors and a few small rooms. You stand in the middle of a square and move one square at a time. Turning is on the spot, a quarter turn at a time. Every step and turn is shown with an in-between frame, so you can follow where you are going. Press **T** to switch these off ("SMOOTH STEPS OFF: ONE FRAME A MOVE."): each move then draws only its new view, almost twice as fast. **T** again switches them back on.

![Walking and turning](images/turn45_preview.png)

Walking into a wall does nothing but hurt your pride: "OUCH! A WALL BLOCKS THE WAY." Walking into a closed door opens it, and it stays open.

You heal slowly as you walk: 1 hit point every 8 steps, up to 30.

## Your torch

Your torch lights the way, and it burns whether you move or not.

- A fresh torch has **100** fuel and burns **1 unit about every 2 seconds**, so it lasts about **3½ minutes**.
- Above 50 fuel, it lights **3 squares**: the one you are in and two ahead.
- At 50, "YOUR TORCH BURNS LOWER.": **2 squares**.
- At 25, "YOUR TORCH IS FLICKERING.": **1 square**, and the walls start to flicker.
- At 0, "YOUR TORCH BURNS OUT. IT IS DARK!": nothing is lit. Dotted outlines still show where the walls are, and monsters' eyes still glow.

![The torch burning down](images/light_preview.png)

Picking up a spare torch replaces yours with a fresh one (100 fuel). Each level has a spare torch lying somewhere, and another in its hidden room.

## The map

Press **M** to unfold your map; press it again to put it away. The game keeps going while the map is up, and you can still walk and turn.

![The map](images/guide_map.png)

The map starts blank and fills in as you explore:

- **Your torchlight:** the squares it reaches go on the map, along with the walls at the edge of the light. Nothing behind a wall is shown until you go and look.
- **The eight squares around you:** their walls and doors always go on the map, even in total darkness, as if you felt your way.

| On the map | Means |
|---|---|
| Yellow square with a black notch | You; the notch is the way you face |
| Light grey / dark grey | Open floor / wall |
| Wood colour | A door. A frame with grey inside is an open door; a yellow dot marks a locked one |
| Bright green square | The stairs down |
| Magenta square | A trap you know about |
| Yellow dot | A key |
| Red dot | A spare torch |
| White dot | A weapon |
| A dot in a monster's colour | A monster you can see right now |

## Things you will find

![Things you will find](images/guide_things.png)

- **Stairs down:** walk onto them to go down to the next level. Each level has one set, always in the far quarter of the map from where you start.
- **Doors:** walk into one to open it.
- **Locked doors:** "THE DOOR IS LOCKED. FIND A KEY." Walk into one with a key and it opens, using up the key. Each locked door's key is somewhere on the same level, where you can reach it.
- **Keys:** picked up as you walk over them. The info panel shows how many you hold.
- **Spare torches:** see [Your torch](#your-torch).
- **Weapons:** you start with a **dagger**. A **sword** can turn up from level 2 and an **axe** from level 4, in the hidden room. You take a weapon only if it is better than yours ("YOU LEAVE THE DAGGER." otherwise).
- **Traps:** hidden dart traps are scattered about.
  - **Spotting:** as you walk you may spot one up to 3 squares ahead: "YOU SPOT A TRAP AHEAD!". The nearer it is, the better your chance.
  - **Searching:** **S** finds traps in the four squares around you, 3 times in 4.
  - **Known traps:** you step around them safely.
  - **Unknown traps:** stepping on one costs 2–5 hit points.

## Secret doors and the hidden room

Some walls between two corridors are really **secret doors**. They look exactly like wall, but walking into one gives you a clue: "THIS WALL SOUNDS HOLLOW...". Search (**S**) next to it and you find it 3 times in 4: "YOU FIND A SECRET DOOR!". It is then an ordinary door.

![Finding a secret door](images/guide_secret.png)

Every level also has a sealed **hidden room**, 3 × 3 squares, reached only through a secret door on its right-hand side. Look for a block of wall with no way in. Inside is a spare torch and, from level 2, the level's better weapon. The black block in the middle of the map above is one, not yet found.

## Monsters

![The monsters, two squares away and in your square](images/monsters_preview.png)

| Monster | Hit points | Damage per hit | Speed | First seen | Habits |
|---|---|---|---|---|---|
| Rat | 4 | 1–2 | very fast (a step each ½ s) | level 1 | scurries about a lot |
| Snake | 5 | 1–3 | fast | level 1 | wanders a little |
| Slime | 6 | 1–2 | very slow | level 1 | hardly moves |
| Goblin | 7 | 1–3 | fast | level 2 | roams a lot |
| Skeleton | 9 | 1–4 | slow | level 2 | stands guard, never wanders |
| Orc | 11 | 1–5 | medium | level 3 | wanders a little |
| Troll | 16 | 1–7 | slow | level 3 | hardly moves |

The monsters live in real time. They keep moving while you stand and think.

- **Asleep,** a monster wanders near where it started, within 3 squares.
- **It wakes** when you come within 4 walking steps of it, or when it comes into your torchlight.
- **Awake,** it follows you through the corridors, each type at its own speed.
- **You lose it** if you get more than 8 steps away. It then drifts back towards home.

## Fighting

Fights happen **inside a square**. A monster that reaches you comes into your square ("THE GOBLIN IS UPON YOU!"), on the side it came from. You attack a monster the same way: walk into its square, and it stands on the side you came in towards.

- Your square has room for **one monster on each of its four sides**. You see the one on the side you face, close up.
- **Space** attacks the monster on the side you face. Turn to face another.
- **Your blows always land:** 2–6 with the dagger, 3–8 with the sword, 4–10 with the axe.
- **A monster** in your square attacks on its own turn and hits half the time.
- **Attack arrows:** each attack flashes a small arrow at the edge of the view, pointing at the attacker: top for in front, left or right for beside you, bottom for behind. **Red** means it hit you, **yellow** that it missed. Attacks from several sides show together.

![A monster in your square](images/in_your_square.png)
![Attack arrows](images/attack_indicator.png)

- **Backing off:** a side with a monster on it blocks that way, but you can leave through any free side. The monster stays in the square you left, one square from you, and chases you again.

## Levels, death and victory

![Level screen](images/level_screen.png)

Each time you go down the stairs, a screen shows the new level with your kills and hit points. Deeper levels have more monsters, doors, traps and secret doors.

You have **one life**. If your hit points reach 0, the game is over, and the next game starts again from level 1. Take the stairs on **level 10** and you walk out into daylight, and win.

![Death and victory](images/end_screens.png)

## Tips

- **Light is life.** Watch the torch gauge. Pick up spare torches on the way, and don't linger in a level once it is half burnt.
- **Search dead ends.** A dead end that sounds hollow, or a block of wall on the map with nothing around it, is worth an **S** or two.
- **Pick your fights.** Rats and slimes are easy. Trolls hit hard, so take one on with a sword or an axe and plenty of hit points.
- **Don't get surrounded.** With monsters on several sides, back out through a free side and take them one at a time.
- **Check the Ahead line.** It names what is in front of you, with a monster's hit points and how far away it is.
