********************************************************************

SCREEN  equ     $6000           logical address of the screen
FONT2   equ     $0400           the font split for PutChar (1K, built
*                               at start in the low RAM BASIC used)
LOW3    equ     $0800           the split screen's code (and the sound
*                               starters), copied at start from the
*                               view work page (see low3img)
JBUF    equ     $0A58           text journal (see Present)
JEND    equ     $0C00           journal limit (424 bytes); then LOW2,
*                               and the stack $0D80-$0DFF
DASHC   equ     $55             dark-grey dashes outlining the dark
STRIDE  equ     160             bytes per screen row
VIEWW   equ     96              3D view width in bytes (192 pixels)
VIEWH   equ     128             3D view height in rows
LOGBOT  equ     $FF             trow for the log (PutChar: the text
*                               rows, not the screen; see TxtCh)
LOGN    equ     7               log lines: text rows 0-6 (row 7 is
*                               AHEAD, row 8 the status row)
STROW   equ     $FE             trow for the status row (text row 8)
AHROW   equ     $FD             trow for the AHEAD row (text row 7)
MAPW    equ     24              map is 24x24 cells, 1 byte per cell
NCELL   equ     MAPW*MAPW       576; a square's index is y*24+x
MAP     equ     $6000-7*NCELL-1152 map: 1 = wall, 0 = floor
OBJ     equ     MAP+NCELL       object in each cell (see O_ values)
MHP     equ     OBJ+NCELL       hit points of the monster in a cell
SEEN    equ     MHP+NCELL       map squares seen (the view's stamp)
DIST    equ     SEEN+NCELL      walking distance from you
UNDER   equ     DIST+NCELL      what a monster is standing on
HOME    equ     UNDER+NCELL     a monster's home, relative to it:
*                               (dx+8)*16 + (dy+8), clamped to +-7
DSTK    equ     HOME+NCELL      queue / stack (576 entries) up to $6000
MAXHP   equ     30
LASTLV  equ     10              the stairs on this level lead out: you win
O_STAIR equ     1               objects: stairs down
O_TRAP  equ     2               hidden spike trap (2-5 hit points)
O_KTRAP equ     3               spike trap already found
O_DOOR  equ     4               closed door (walk into it to open)
O_LOCK  equ     5               locked door (needs a key)
O_KEY   equ     6               key lying on the floor
O_OPEN  equ     7               open door (stays a doorway)
O_TORCH equ     8               spare torch
O_WPN   equ     9               weapon (its type is kept in MHP)
O_SECRT equ     10              secret door: on a rock square, which
*                               looks and acts as wall until found
O_POT   equ     11              healing potion (+POTHP hit points)
O_PTRAP equ     12              hidden poison trap (1 hit point every
O_KPTRP equ     13              PSNGAP, PSNN times), found
O_TTRAP equ     14              hidden teleporter (back to the start),
O_KTTRP equ     15              found (a trap found: hidden one + 1)
PSNGAP  equ     180             poison: 1 hit point every 3 s,
PSNN    equ     10              10 times (30 s)
POTHP   equ     10
ATKGAP  equ     60              a monster in your square strikes at most
ATKHOLD equ     30              every 60/60 s, the first 30/60 s after it
*                               comes in
ATKSTAG equ     15              and 15/60 s at least between two blows
MAXPOT  equ     3               potions you can carry
MAXTOR  equ     3               spare torches you can carry
FRESH   equ     99              a fresh torch's fuel (2 digits: 99%)
O_MON   equ     $10             monster, $10 + type (0-10); +$80 awake
NMON    equ     11              monster types
WRAITH  equ     9               (seen only within a square of you)

        org     $0E00

* LOADM starts the game by itself: the last thing it loads is a jump
* here at PRHOOK, which BASIC calls when it is about to print OK.
PRHOOK  equ     $0167
LOWVAR  equ     $0000           sound player's variables ($0000-$001F)
LOWRUN  equ     $0020           and its code and tables (to $03FF),
*                               copied there at start from $5300
*                               (BASIC's low RAM is free by then)
IMGORG  equ     $4BC0           the one-shot area: what's copied or used
*                               only at start (sound player, sprites,
*                               title, font), up to $6000
SPRPG   equ     $CFB8           sprites, in the view work page (they end where
*                               the save page starts: SVPG-$2000)
* The split screen (see SplitIni and FirqS): graphics lines 0-127,
* then TROWS text rows (80 columns) to line 199. The GIME timer runs
* on the line clock; it times both the split and the sound.
SPLIT   equ     128             graphics lines above the text
RULEC   equ     $99             the rule above the text (palette 9, blue,
*                               as the map's frame)
TROWS   equ     9               text rows below them (200 lines)
TOFF    equ     62              lines from VBORD to the split, less
*                               SPLIT (GIME87 count; split-demo)
GFXSPL  equ     $803E           $FF98/$FF99: graphics, 200 lines
GFXFUL  equ     $803E           graphics, 200 lines (no split): the
*                               screen's 5th page is never shown
TXTM    equ     $0035           text, 80 columns, attributes, LPR 1
*                               (a text row is a graphics line's 160
*                               bytes, so the address moves on right)
TXTLPR  equ     $03             then mid-line: LPR 8 (no width change:
*                               40 columns spoilt the first text line
*                               on a GIME87, see test/split40 on the
*                               split40-test branch)
TXTA    equ     $B000           the text rows, with slot 5 holding
TXTPGA  equ     $32             page $32 (screen A: $65000)
TXTPGB  equ     $3D             or $3D (screen B: $7B000)
PSYN    equ     5               synthesizer: a sample every 5 lines
STICK   equ     25              samples per sound tick (8 ms)
fsv     equ     LOWVAR          FIRQ: saved D (direct: FirqS's first)
fph     equ     LOWVAR+2        phase
fstep   equ     LOWVAR+4        phase step (pitch)
fvol    equ     LOWVAR+8        volume
fdvol   equ     LOWVAR+9        its drop per tick
fcnt    equ     LOWVAR+10       samples to the next tick
fseg    equ     LOWVAR+11       ticks left in this part
sfxp    equ     LOWVAR+12       the next part
fph2    equ     LOWVAR+16       second voice (tunes): phase, step,
fstep2  equ     LOWVAR+18
fvol2   equ     LOWVAR+20       volume, its drop per tick
fdvol2  equ     LOWVAR+21
floop   equ     LOWVAR+23       where the tune starts again
fsmp    equ     LOWVAR+25       the first voice's sample
fnotes  equ     LOWVAR+26       the notes table, moved to transpose
fquiet  equ     LOWVAR+28       sound off (the menu)
fpcm    equ     LOWVAR+29       playing a sample (FirqP), in page fpg
fvlo    equ     LOWVAR+2        its volume table's low byte (0/64/128/192)
fpg     equ     LOWVAR+31       the page of the sample playing
PCMPG   equ     $00             the samples' first page (and up: on a
*                               512K CoCo 3, pages $00-$2F are free)
NPCMPG  equ     16              pages for them at most
L2IMG   equ     low2img-$8000-LOW2  (LOW2's image, as loaded at $6000)
QBUF    equ     MAP+7*NCELL     the flood queue: scratch for saving
SVBEG   equ     posx            what a saved game holds: the player's
SVSEC   equ     (MAP+7*NCELL-SVBEG+255)/256  state and the level
SVPG    equ     $F928           the save page (see the end): just
*                               above the sprites, in the work page
LOW2    equ     $0C00           more code, below the stack (which never
*                               comes down past $0D80)
MVOL1   equ     40              a tune's note volumes: the tune,
MVOL2   equ     28              the bass (quieter than the sounds)
MDV1    equ     1               and how fast they die away (per tick)
MDV2    equ     3
