# Changelog

All notable changes to this project are documented here. The project uses
vMAJOR.MINOR.PATCH versions (see [VERSION](VERSION)).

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
