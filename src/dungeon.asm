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
* Build:  lwasm --decb -o DUNGEON.BIN dungeon.asm
* Run:    LOADM"DUNGEON":EXEC      (RGB monitor for intended colours)
* Exit:   press RESET
*
* Takes over the machine: its own interrupts, BASIC ROM unmapped.
* 6809 code; on a 6309 it switches to native mode (faster), but uses
* none of its instructions.
* Needs 128K (the game uses pages $30-$3F; on 512K the sampled sounds
* also go in pages $00-$0A): two 200-line screens (128 graphics lines,
* then the text rows), A at physical $60000 (pages $30-$33) and B at
* $76000 ($3B-$3E), flipped at vertical blank; page $34 holds the
* level generator, and $3F (up to the constant page) is free; the
* view data page $35 and work page $36; $37 a
* copy of Disk BASIC's page $3E, for saving (K) and loading (L) with
* its DSKCON; $38-$3A hold the program, its variables and the level
* (see TRICKS.md).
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
O_TRAP  equ     2               hidden trap
O_KTRAP equ     3               trap already found
O_DOOR  equ     4               closed door (walk into it to open)
O_LOCK  equ     5               locked door (needs a key)
O_KEY   equ     6               key lying on the floor
O_OPEN  equ     7               open door (stays a doorway)
O_TORCH equ     8               spare torch
O_WPN   equ     9               weapon (its type is kept in MHP)
O_SECRT equ     10              secret door: on a rock square, which
*                               looks and acts as wall until found
O_POT   equ     11              healing potion (+POTHP hit points)
POTHP   equ     10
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
SPRPG   equ     $D000           sprites, in the view work page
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
fdstep  equ     LOWVAR+6        its change per tick
fvol    equ     LOWVAR+8        volume
fdvol   equ     LOWVAR+9        its drop per tick
fcnt    equ     LOWVAR+10       samples to the next tick
fseg    equ     LOWVAR+11       ticks left in this part
sfxp    equ     LOWVAR+12       the next part
fnoise  equ     LOWVAR+14       this part is noise
flfsr   equ     LOWVAR+15       the noise
fph2    equ     LOWVAR+16       second voice (tunes): phase, step,
fstep2  equ     LOWVAR+18
fvol2   equ     LOWVAR+20       volume, its drop per tick
fdvol2  equ     LOWVAR+21
fmus    equ     LOWVAR+22       playing a tune (parts: ticks, 2 notes)
floop   equ     LOWVAR+23       where the tune starts again
fsmp    equ     LOWVAR+25       the first voice's sample
fnotes  equ     LOWVAR+26       the notes table, moved to transpose
fquiet  equ     LOWVAR+28       sound off (the menu)
fpcm    equ     LOWVAR+29       playing a sample (FirqP), in page fpg
fvlo    equ     LOWVAR+2        its volume table's low byte (0/64/128/192)
pcmok   equ     LOWVAR+30       the samples are there (SOUNDS.DAT)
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
start   orcc    #$50            interrupts off: we own the machine
        lda     #$39            (RTS: put BASIC's print hook back)
        sta     PRHOOK
        lds     #$0E00          stack below the program ($0C00-$0DFF)
        jsr     PcmLoad         the samples, from the disk, while
*                               Disk BASIC is still there to read it
        sta     $FFDF           all-RAM mode
        sta     $FFD9           1.79 MHz CPU speed
        ldx     #rmbbeg         clear the work variables (flags must
st_clr  clr     ,x+             start at 0)
        cmpx    #varend
        blo     st_clr
        ldd     #$FFFF          a 6309? there this is CLRD; a 6809
        fcb     $10,$4F         ignores the $10 and clears only A
        tstb
        bne     st_09
* (interrupts stay off, so native mode's longer interrupt frame
* never matters)
        fcb     $11,$3D,$01     LDMD #1: 6309 native mode (faster)
        inc     is6309
st_09
        jsr     FontSp          split the font for PutChar (again:
*                               the loading screen's was overwritten)

        ldx     #lowimg         the sound player, from where it loads
        ldu     #LOWRUN
st_low  lda     ,x+             to low RAM
        sta     ,u+
        cmpx    #lowend
        blo     st_low
        ldx     #LOWVAR
st_lv   clr     ,x+
        cmpx    #LOWRUN
        blo     st_lv
        ldx     #low2img-$8000  the samples' player, below the stack
*                               (from the view data, still at $6000)
        ldu     #LOW2
st_l2   lda     ,x+
        sta     ,u+
        cmpx    #low2end-$8000
        blo     st_l2
        inc     flfsr
        ldx     #low3img        the split's code to LOW3
        ldu     #LOW3
st_l3   lda     ,x+
        sta     ,u+
        cmpu    #low3top
        blo     st_l3

        lda     #DATAPG         the view data, from where it loaded
        sta     $FFA4           (page $3B, at $6000: screen B goes
        ldx     #$6000          there) to its own page, at $8000 a
        ldu     #$8000          moment
st_dat  ldd     ,x++
        std     ,u++
        cmpx    #$8000
        blo     st_dat
        lda     #$3C
        sta     $FFA4

* --- PIA 0: keyboard columns out ($FF02), rows in ($FF00) ---------
        clr     $FF01           select data direction registers
        clr     $FF03
        clr     $FF00           port A: all inputs (rows)
        lda     #$FF
        sta     $FF02           port B: all outputs (columns)
        lda     #$34            back to the data registers
        sta     $FF01
        inca                    (and the vertical blank's IRQ on:
        sta     $FF03           VIrq)

        jsr     GimeIni         the GIME: mode, MMU, palette, video

        lda     #$7E            the FIRQ vector ($FFF6) leads to $FEF4:
        sta     $FEF4           a jump to the split's or a sound's
        ldd     #FirqN          FIRQ (see LOW3)
        std     $FEF5
        lda     #$7E            the IRQ vector ($FFF8) leads to $FEF7:
        sta     $FEF7           a jump to VIrq, each vertical blank
        ldd     #VIrq
        std     $FEF8
        lda     #$80            the DAC to its middle, and on
        sta     $FF20
        lda     #$3C
        sta     $FF23
        jsr     PcmChk          the samples loaded (PcmLoad)?
        ldx     #SplitIni       the GIME measured; its FIRQs on
        jsr     Far6
        andcc   #$AF            FIRQs and IRQs on

* --- draw the first screen ----------------------------------------
        jsr     ToScreen
        lda     #1              set up both screens the same
        sta     jrep            (no journal for this)
        sta     back
ini_lp  jsr     MapBack
        ldu     #rects          clear screen, panel, rules
        tst     back            (A, shown: nothing, as LoadScr cleared
        bne     ini_dr          it, so the title's picture stays up
        leau    10,u            till the title is drawn on B; the
*                               panel's place is set when it's done)
ini_dr  jsr     DrawRects
        jsr     DrawStatic      fixed text in the info panel
        dec     back
        bpl     ini_lp
        clr     back            A is shown (set above), B is drawn on
        inc     back
        jsr     MapBack
        clr     jrep
        ldx     #JBUF
        stx     jptr
        jsr     SplitOn         the split on
        lda     #11
        ldx     #m_hello1
        jsr     LogLine
        lda     plstage         the samples didn't load: say how far
        cmpa    #5              it got (0 no Disk BASIC, 1 not 512K,
        beq     st_snd          2 FAT, 3 no SOUNDS.DAT, 4 reading it)
        adda    #'0
        sta     m_nsc
        lda     #10
        ldx     #m_nosnd
        jsr     LogLine
st_snd
        tst     is6309
        beq     st_n63
        lda     #11
        ldx     #m_6309
        jsr     LogLine
st_n63
        jsr     GridGen         expand the floor grids
        jsr     TitleScreen     how long this takes seeds the dice
        ldd     tick
        orb     #1              (the generator needs a non-zero seed)
        std     seed

NewGame lda     #MAXHP
        sta     hp
        lda     #FRESH          a fresh torch and a dagger
        sta     fuel
        clr     wpn
        clr     pots
        clr     tors
        lda     #1
        sta     level
        clr     kills
        clr     steps
        clr     regen
        ldd     #0              the clock from 0
        std     clock
        std     clock+2
        jsr     NewLevel
        clra                    the "you enter the dungeon" screen
        jsr     LevelScreen
        lda     #12
        ldx     #m_enter
        jsr     LogLine
        lda     #1              the world runs between key presses
        sta     idleon
        jmp     k_fin

* --- main loop: wait for a key, act, redraw -----------------------
main    jsr     GetKey          A = 1 up, 2 down, 3 left, 4 right, 5 M
        cmpa    #11             11 L: the map's legend (while the map
        beq     mn_l            is up), else load the saved game
        cmpa    #16             16 P: drink a potion
        lbeq    k_drink
        cmpa    #17             17 T: light a spare torch
        lbeq    k_light
        cmpa    #18             18 U: unlock the door ahead
        lbeq    k_unlk
        cmpa    #13             13 K save, 14 ENTER or F1 the menu,
        bhs     k_data          15 BREAK pause ($40, $41: the menu's
*                               save and load now)
        tsta                    0: something happened while waiting
        lbeq    k_fin2          (a monster moved or struck): redraw
        clr     ldask           (any other key: K, L must ask again)
        cmpa    #6              6 S
        lbeq    k_search
        cmpa    #7              7 space: attack
        lbeq    k_attack
        cmpa    #8              8 smooth steps on or off (the menu)
        lbeq    k_smth
        cmpa    #12             12 sound on or off (the menu)
        lbeq    k_snd
        bra     mn_1
mn_l    tst     mapmode
        lbne    k_legend
k_data  jsr     DPmap           (in the view data page)
        jmp     DataKey
mn_1
        cmpa    #9              9 ? (/) or H: help
        lbhs    k_help
        cmpa    #5
        beq     k_map
        cmpa    #1
        beq     k_fwd
        cmpa    #2
        beq     k_back
        cmpa    #3
        beq     k_left

k_right lda     facing          turn right
        inca
        anda    #3
        sta     facing
        lda     #1
        jsr     TurnAnim
        jmp     k_fin           (turns aren't logged: the view shows them)

k_map   lda     mapmode         toggle the map
        eora    #1
        sta     mapmode
        ldx     #m_mapoff
        tst     mapmode
        beq     k_mlog
        ldx     #m_mapon
k_mlog  lda     #11             yellow message
        jmp     k_log

k_left  lda     facing          turn left
        deca
        anda    #3
        sta     facing
        clra
        jsr     TurnAnim
        jmp     k_fin

k_fwd   ldx     #m_fwd
        clr     isback
        lda     facing          step in the facing direction
        bra     k_move

k_back  ldx     #m_back
        ldb     #1
        stb     isback
        lda     facing          step the opposite way
        adda    #2
        anda    #3

k_move  stx     msg
        tfr     a,b             a monster on that side of your square?
        ldx     #foeo
        tst     b,x
        beq     km_ok0
        stb     fside           it blocks the way (space bar fights)
km_blk  lda     b,x             "THE <MONSTER> BLOCKS YOUR WAY!"
        anda    #$0F
        sta     mtype
km_bk2  lda     #13
        jsr     LogStart
        ldx     #m_the
        jsr     LogPut
        jsr     PutMName
        ldx     #m_block
        jsr     LogPut
        jmp     k_fin
km_ok0  sta     kmdir
        clr     kmon
        ldx     #dirx           target = pos + direction
        ldb     a,x
        addb    posx
        stb     tx
        ldx     #diry
        ldb     a,x
        addb    posy
        stb     ty
        lda     tx
        jsr     GetCell         (B already = ty)
        tsta
        lbne    k_bump          wall: don't move
        lda     tx
        ldb     ty
        jsr     GetObj
        cmpa    #O_DOOR
        lbeq    k_door          door: open it
        cmpa    #O_LOCK
        lbeq    k_lock          locked: unlock it if we have a key
        cmpa    #O_MON          a monster there: you step into its
        blo     km_go           square, where it stands on the side
        inc     kmon            you came in towards
km_go   lda     mapmode         animate the step (unless the map is
        ora     nosmth          up, or smooth steps are off): a frame
        bne     k_nomid         from half way, seen from the rear cell of the
        lda     posx            two (old cell walking forward, new
        ldb     posy            cell stepping back)
        tst     isback
        beq     k_mid1
        lda     tx
        ldb     ty
k_mid1  pshs    a,b
        jsr     Eject
        puls    a,b
        jsr     DrawMid
k_nomid jsr     Eject           those in your square stay behind
        tst     kmon
        beq     km_nm
        lda     tx              the monster on the new square goes
        ldb     ty              into its slot: the side you face as
        jsr     CellAddr        you come in
        ldb     kmdir
        lda     OBJ-MAP,x
        ora     #$80            (and it is awake now)
        anda    #$9F
        ldy     #foeo
        sta     b,y
        lda     MHP-MAP,x
        ldy     #foeh
        sta     b,y
        lda     HOME-MAP,x
        ldy     #foehm
        sta     b,y
        lda     UNDER-MAP,x
        sta     OBJ-MAP,x
        clr     UNDER-MAP,x
km_nm   lda     tx
        sta     posx
        lda     ty
        sta     posy
        lda     steps           step counter, wraps at 100
        inca
        cmpa    #100
        blo     k_st
        clra
k_st    sta     steps
        inc     regen           heal 1 HP every 16 steps
        lda     regen
        cmpa    #16
        blo     k_rg
        clr     regen
        lda     hp
        cmpa    #MAXHP
        bhs     k_rg
        inc     hp
k_rg    lda     posx            what is on the new square?
        ldb     posy
        jsr     GetObj
        cmpa    #O_STAIR
        lbeq    k_stair
        cmpa    #O_TRAP
        lbeq    k_trap
        cmpa    #O_KEY
        lbeq    k_key
        cmpa    #O_TORCH
        lbeq    k_torch
        cmpa    #O_WPN
        lbeq    k_wpn
        cmpa    #O_POT
        lbeq    k_pot
        cmpa    #O_KTRAP
        bne     k_plain
        ldx     #m_avoid
        bra     k_ok
k_plain ldx     msg             a plain step: its sound, not logged
        jsr     SndMsg          (the view shows it)
        jmp     k_fin
k_ok    lda     #10             white message
        bra     k_log

k_bump  lda     tx              a secret door sounds hollow
        ldb     ty
        jsr     GetObj
        cmpa    #O_SECRT
        bne     k_bmp1
        ldx     #m_hollow
        lda     #11
        bra     k_log
k_bmp1  ldx     #m_bump         a wall: its sound, no message
        jsr     SndMsg
        bra     k_fin

k_log   jsr     LogLine
k_fin   tst     hp              look ahead for traps (if alive)
        beq     k_fin2
        jsr     Spot
        jsr     Sense           (and maybe a feeling about this place)
k_fin2  jsr     Redraw
        jsr     DrawInfo
        jsr     DrawStatus
        jsr     Present         show the finished frame
        tst     hp
        lbne    main
        lda     #13             --- the player has died
        ldx     #m_dead
        jsr     LogLine
        clra
        jsr     EndScreen
        jmp     NewGame

* --- doors and keys ----------------------------------------------
k_door  lda     #O_OPEN         the door opens and stays open
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        ldx     #m_open
        lda     #10
        jmp     k_log
k_lock  ldx     #m_locked       walking into a locked door: it stays
        lda     #13             shut (U unlocks it, with a key)
        tst     keys
        lbeq    k_log
        ldx     #m_lockdu
        jmp     k_log
* k_unlk: U: the door ahead unlocked with a key (still shut: walk
* into it to open it)
k_unlk  lda     facing
        ldx     #dirx
        ldb     a,x
        addb    posx
        stb     tx
        ldx     #diry
        ldb     a,x
        addb    posy
        stb     ty
        lda     tx
        jsr     GetObj          (B = ty)
        ldx     #m_nolock
        cmpa    #O_LOCK
        bne     k_ul0
        ldx     #m_locked
        tst     keys
        beq     k_ul1
        dec     keys
        lda     #O_DOOR
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        ldx     #m_unlock
        lda     #11
        jmp     k_log
k_ul1   lda     #13
        jmp     k_log
k_ul0   lda     #10
        jmp     k_log
k_key   clr     oval            pick it up
        lda     posx
        ldb     posy
        jsr     SetObj
        lda     keys
        cmpa    #9
        bhs     k_k1
        inc     keys
k_k1    ldx     #m_key
        lda     #11
        jmp     k_log

* --- torches and weapons -----------------------------------------
k_torch lda     tors            a spare torch: carried, up to
        cmpa    #MAXTOR         MAXTOR (more stay on the floor)
        bhs     k_tc2
        inc     tors
        clr     oval
        lda     posx
        ldb     posy
        jsr     SetObj
        ldx     #m_ttake
        lda     #11
        jmp     k_log
k_tc2   ldx     #m_tfull
        lda     #10
        jmp     k_log
* k_light: T lights a spare torch (a fresh one, whatever is left of
* the old)
k_light tst     tors
        beq     k_lt0
        dec     tors
        lda     #FRESH
        sta     fuel
        ldx     #m_torch
        lda     #11
        jmp     k_log
k_lt0   ldx     #m_notor
        lda     #10
        jmp     k_log
k_pot   lda     pots            a healing potion: carried, up to
        cmpa    #MAXPOT         MAXPOT (more stay on the floor)
        bhs     k_pt2
        inc     pots
        clr     oval
        lda     posx
        ldb     posy
        jsr     SetObj
        ldx     #m_ptake
        lda     #12
        jmp     k_log
k_pt2   ldx     #m_pfull
        lda     #10
        jmp     k_log
* k_drink: P drinks a potion carried (even at full health)
k_drink tst     pots
        beq     k_dr0
        dec     pots
        lda     hp
        adda    #POTHP
        cmpa    #MAXHP
        bls     k_pt1
        lda     #MAXHP
k_pt1   sta     hp
        ldx     #m_pot
        lda     #12
        jmp     k_log
k_dr0   ldx     #m_nopot
        lda     #10
        jmp     k_log
k_wpn   lda     posx            a weapon: take it if it is better
        ldb     posy
        jsr     CellAddr
        lda     MHP-MAP,x
        sta     mtyp
        ldu     #m_leave
        cmpa    wpn
        bls     k_w1
        sta     wpn
        clr     OBJ-MAP,x
        ldu     #m_take
k_w1    lda     #11
        jsr     LogStart
        tfr     u,x
        jsr     LogPut
        ldx     #wnames
        lda     mtyp
        lsla
        ldx     a,x
        jsr     LogPut
        ldx     #m_dot
        jsr     LogPut
        jmp     k_fin

* --- S: search the four squares around you ------------------------
k_search
        clr     found
        clr     fsec
        clr     gdir
ks_lp   lda     gdir
        ldx     #dirx
        ldb     a,x
        addb    posx
        stb     tx
        ldx     #diry
        ldb     a,x
        addb    posy
        stb     ty
        lda     tx
        jsr     GetObj          (B = ty)
        cmpa    #O_SECRT
        beq     ks_sec
        cmpa    #O_TRAP
        bne     ks_nx
        lda     #2              1 in 2 chance to find each one
        jsr     RandN
        tsta
        beq     ks_nx
        lda     #O_KTRAP
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        inc     found
ks_nx   inc     gdir
        lda     gdir
        cmpa    #4
        blo     ks_lp
        tst     fsec            a secret door beats a trap to report
        beq     ks_nos
        ldx     #m_secret
        lda     #11
        jmp     k_log
ks_nos  ldx     #m_nothing
        lda     #10
        tst     found
        lbeq    k_log
        ldx     #m_found
        lda     #11
        jmp     k_log
ks_sec  lda     #4              3 in 4: a secret door! it becomes a
        jsr     RandN           closed door in an open square
        tsta
        beq     ks_nx
        lda     tx
        ldb     ty
        jsr     SetFloor
        lda     #O_DOOR
        sta     OBJ-MAP,x
        inc     fsec
        bra     ks_nx

********************************************************************
* Spot: each hidden trap in the torchlit corridor ahead (stopping at
* walls and doors) may be noticed: 1 in 4 next to you, 1 in 6 two
* squares away.
********************************************************************
Spot    lda     posx
        sta     cx
        lda     posy
        sta     cy
        clr     dep
sp_lp   lda     facing
        jsr     Step
        inc     dep
        lda     dep             only in the torchlight
        cmpa    light
        bhs     sp_x
        lda     cx
        ldb     cy
        jsr     GetCell
        tsta
        bne     sp_x
        lda     cx
        ldb     cy
        jsr     GetObj
        cmpa    #O_DOOR
        blo     sp_1
        cmpa    #O_LOCK
        bls     sp_x            a closed door blocks the view
sp_1    cmpa    #O_TRAP
        bne     sp_nx
        lda     dep             a chance of 1 in 2 x (distance + 1)
        inca
        lsla
        jsr     RandN
        tsta
        bne     sp_nx
        lda     #O_KTRAP
        sta     oval
        lda     cx
        ldb     cy
        jsr     SetObj
        lda     #11
        ldx     #m_spot
        jsr     LogLine
sp_nx   lda     dep
        cmpa    #3
        blo     sp_lp
sp_x    rts

* --- fight the monster at tx,ty -----------------------------------
* --- T: smooth steps (the in-between frames) on or off -------------
k_snd   jsr     SndOff          N: sound off, or on again
        lda     fquiet
        eora    #1
        sta     fquiet
        ldx     #m_sndon
        tsta
        beq     kn_1
        ldx     #m_sndof
kn_1    lda     #11
        jmp     k_log

k_smth  lda     nosmth
        eora    #1
        sta     nosmth
        ldx     #m_smon
        tsta
        beq     ks_1
        ldx     #m_smoff
ks_1    lda     #11
        jsr     LogLine
        jmp     k_fin2

* --- L: the map's legend, over the view (drawn by LegendPg, in the
* view data page) ----------------------------------------------------
k_legend
        bsr     DPmap
        jmp     LegendPg
ks_new  jsr     MapBack
        jmp     NewGame
ks_end  jsr     MapBack         (saving, loading: back from the data
        jmp     k_fin2          page)

* FontSp: split the font for PutChar, into FONT2
FontSp
        ldx     #font
        ldu     #FONT2
st_fnt  ldb     ,x+             per row: the left 4 pixels as an
        tfr     b,a             index into ntab (nibble*2), then the
        lsra                    next 2 as one back into ctab (which
        lsra                    is just before ntab: -4 + 0..3)
        lsra
        anda    #$1E
        lsrb
        lsrb
        andb    #3
        subb    #4
        std     ,u++
        cmpx    #font+512
        blo     st_fnt
        rts

* ShowKey: show what's drawn, wait for a key, and map the view data
* page back (for code there)
ShowKey jsr     MapBack
        jsr     Present
        jsr     AnyKey
        bra     DPmap
* WaitKey: the same without showing anything new (the log is in both
* screens' text rows already: a flip would show the hidden screen,
* maybe a smooth move's in-between frame)
WaitKey jsr     MapBack
        jsr     AnyKey
DPmap   ldb     #DATAPG
        stb     $FFA7
        rts

* --- ? or H: the help pages, over the view and the panel -----------
k_help  ldx     #hlpgs          each page in turn: SPACE for the
kh_pg   jsr     ToBuffer        next, any other key to stop
        bsr     DPmap           (the pages are in the view data page)
        ldu     ,x++
        lbeq    kh_end0
        pshs    x
        clr     rx              clear the view and the panel
        clr     ry
        ldd     #160*256+128
        std     rw
        clr     rc
        jsr     FillRect
        inc     jrep            (not journalled: redrawn after)
kh_ln   lda     ,u+             lines: x, row, colour, text, 0;
        cmpa    #$FF            $FF ends the page
        beq     kh_sh
        sta     tcol
        ldd     ,u++
        sta     trow
        tfr     b,a
        clrb
        pshs    u
        jsr     SetColors
        puls    u
        jsr     PutStr
        bra     kh_ln
kh_sh   clr     jrep
        bsr     ShowKey
        puls    x
        lda     #$7F            SPACE still down: the next page
        sta     $FF02
        lda     $FF00
        bita    #$08
        beq     kh_pg
kh_end0 jsr     MapBack
kh_end  inc     jfill           put the panel back (journalled, so
        ldu     #rects+5        both screens get it)
        jsr     DrawRects
        clr     jfill
        jsr     DrawStatic
        lda     #$FF
        sta     swpn
        sta     spot
        sta     stor
        ldx     #shp            (every value shown afresh)
        ldd     #$FFFF
        std     ,x
        std     2,x
        std     4,x
        std     6,x
        std     8,x             (and the time)
        sta     10,x
        sta     ocomp           (and the panel's bars, compass, AHEAD
        ldx     #osg1           icon)
        std     ,x
        std     2,x
        std     osg2
        std     osg2+2
        jmp     k_fin2


* face (step into a monster's square to fight it) ------------------
k_attack
        tst     acd             still recovering from the last swing,
        lbne    main            hit, miss or empty: the press is ignored
        ldb     facing
        ldx     #foeo
        tst     b,x
        beq     ka_ahd
        stb     fside
        jmp     k_fslot
ka_ahd  ldx     #wrec           an empty swing takes as long as a blow
        ldb     wpn
        lda     b,x
        sta     acd
        ldx     #m_swing        nothing there: monsters are fought
        lda     #11             in your square, as they fight you
        jmp     k_log

* --- fighting the monster on side fside of your square -----------
k_fslot tst     acd             still recovering from the last
        beq     k_fsgo          blow: the press is ignored
        jmp     main
k_fsgo  ldx     #wrec           a blow takes a moment, longer
        ldb     wpn             with a heavier weapon
        lda     b,x
        sta     acd
        ldx     #foeo
        ldb     fside
        lda     b,x
        anda    #$0F
        sta     mtype
        jsr     Rand            to hit: a chance in 8 by the monster
        andb    #7              (mhit), plus the weapon's (whit)
        pshs    b
        ldx     #mhit
        ldb     mtype
        lda     b,x
        ldx     #whit
        ldb     wpn
        adda    b,x
        tst     fuel            in the dark (the torch out): 2 less
        bne     k_flit
        suba    #2
k_flit  cmpa    ,s+
        bhi     k_fhit
        lda     #11             "YOU MISS THE <MONSTER>."
        jsr     LogStart
        ldx     #m_ymiss
        jsr     LogPut
        jsr     PutMName
        ldx     #m_dot
        jsr     LogPut
        jmp     k_fin
k_fhit  ldx     #wdmg           damage by weapon
        ldb     wpn
        lslb
        abx
        lda     ,x
        jsr     RandN
        adda    1,x
        sta     dmg
        ldx     #foeh
        ldb     fside
        lda     b,x
        suba    dmg
        bls     k_fsk
        sta     b,x
        lda     #10
        jsr     LogStart
        ldx     #m_youhit       "YOU HIT THE <MONSTER>."
        jsr     LogPut
        jsr     PutMName
        ldx     #m_dot
        jsr     LogPut
        jmp     k_fin
k_fsk   ldx     #foeo           it dies
        clr     b,x
        lda     kills
        cmpa    #99
        bhs     k_fsk2
        inc     kills
k_fsk2  lda     #12
        jsr     LogStart
        ldx     #m_the          "THE <MONSTER> DIES."
        jsr     LogPut
        jsr     PutMName
        ldx     #m_dies
        jsr     LogPut
        jmp     k_fin

* --- stepped on a hidden trap -------------------------------------
k_trap  lda     #O_KTRAP        now it is known
        sta     oval
        lda     posx
        ldb     posy
        jsr     SetObj
        lda     #4              2-5 damage
        jsr     RandN
        adda    #2
        sta     dmg
        lda     #13
        jsr     LogStart
        ldx     #m_trap
        jsr     LogPut
        lda     dmg
        jsr     PutNum
        ldx     #m_dot
        jsr     LogPut
        jsr     Hurt
        jmp     k_fin

* --- stairs down: a new, deeper level -----------------------------
k_stair lda     level
        cmpa    #LASTLV         the last level's stairs lead out
        blo     k_s1
        lda     #12
        ldx     #m_win
        jsr     LogLine
        lda     #1
        jsr     EndScreen
        jmp     NewGame
k_s1    inc     level
        lda     hp              a breather on the stairs: +4 HP
        adda    #4
        cmpa    #MAXHP
        bls     k_s2
        lda     #MAXHP
k_s2    sta     hp
        jsr     NewLevel
        lda     #1              the "you descend" screen
        jsr     LevelScreen
        lda     #12
        jsr     LogStart
        ldx     #m_desc
        jsr     LogPut
        lda     level
        jsr     PutNum
        ldx     #m_dot
        jsr     LogPut
        jmp     k_fin

********************************************************************
* LevelScreen: between levels, the view shows where you are going:
* A = 0 entering the dungeon, 1 going down the stairs. The level
* number, a flight of steps, your kills and hit points, and a key to
* go on. The world waits meanwhile.
********************************************************************
LevelScreen
        clr     idleon          nothing moves while this is up
        pshs    a
        jsr     ToBuffer
        clr     rx              a black view
        clr     ry
        ldd     #VIEWW*256+VIEWH
        std     rw
        clr     rc
        jsr     FillRect
        puls    a
        tsta
        bne     ls_dn
        jsr     PrintAt
        fcb     16,10,10,0
        fcc     "YOU ENTER THE DUNGEON"
        fcb     0
        jsr     PrintAt
        fcb     6,98,11,0
        fcc     "THE WAY OUT: TEN LEVELS DOWN"
        fcb     0
        bra     ls_lv
ls_dn   jsr     PrintAt
        fcb     15,10,10,0
        fcc     "YOU DESCEND THE STAIRS"
        fcb     0
ls_lv   jsr     PrintAt
        fcb     36,28,11,0
        fcc     "LEVEL "
        fcb     0
        lda     level
        jsr     PutNum2
        ldu     #shsteps        a flight of steps
        clr     cdark
        ldd     #36*256+44
        std     gx
        ldd     #24*256+32
        std     gw
        jsr     DrawShape
        jsr     PrintAt
        fcb     18,86,12,0
        fcc     "KILLS"
        fcb     0
        lda     #36
        sta     tcol
        lda     kills
        jsr     PutNum2
        jsr     PrintAt
        fcb     54,86,12,0
        fcc     "HP"
        fcb     0
        lda     #63
        sta     tcol
        lda     hp
        jsr     PutNum2
        jsr     PrintAt
        fcb     69,86,12,0
        fcc     "/30"
        fcb     0
        jsr     PrintAt
        fcb     28,114,15,0
        fcc     "PRESS ANY KEY"
        fcb     0
        jsr     Present
        ldx     #tdown          going down: a falling phrase, a
        ldb     level           semitone lower each level
        decb
        jsr     Music
        jsr     AnyKey
        lda     #1
        sta     idleon
        rts

********************************************************************
* EndScreen: A = 0 you died, 1 you got out (won). The view shows
* it, with the level, your kills and steps... then a key starts a
* new game.
********************************************************************
EndScreen
        ldx     #EndD           (drawn by EndD, in the save page)
        jmp     Go36
es_tail jsr     MapBack
        jsr     Present
        ldx     #tdeath         a dirge, or daylight, till a key
        tst     endwin
        beq     es_m
        ldx     #twin
es_m    clrb
        jsr     Music
        jsr     AnyKey
        jmp     SndOff

shsteps fcb     0,48,64,255,$44     steps going down to the right
        fcb     64,96,128,255,$44
        fcb     128,144,192,255,$44
        fcb     192,192,255,255,$44
        fcb     0,48,64,60,$AA
        fcb     64,96,128,108,$AA
        fcb     128,144,192,156,$AA
        fcb     192,192,255,204,$AA
        fcb     $FF

********************************************************************
* MonAttack: the monster "mtype" strikes back (5 times in 8).
* Hurt: take "dmg" hit points (stops at 0).
********************************************************************
MonAttack
        ldx     #hitt           its indicator (one per direction, so
        ldb     atkdir          attacks from several sides show
        lda     #30             together): half a second
        sta     b,x
        lda     #8              it hits 5 times in 8
        jsr     RandN
        cmpa    #3
        blo     ma_miss
        ldx     #mdmg           1 .. max damage for this type
        ldb     mtype
        lda     b,x
        jsr     RandN
        inca
        sta     dmg
        lda     #13
        jsr     LogStart
        ldx     #m_the          "THE <MONSTER> HITS YOU FOR n."
        jsr     LogPut
        jsr     PutMName
        ldx     #m_hits
        jsr     LogPut
        lda     dmg
        jsr     PutNum
        ldx     #m_dot
        jsr     LogPut
        ldx     #hitc           red: a hit
        ldb     atkdir
        lda     #$DD
        sta     b,x
        bra     Hurt
ma_miss ldx     #hitc           yellow: a miss (unless a hit from that
        ldb     atkdir          side is still showing)
        lda     b,x
        cmpa    #$DD
        beq     ma_m2
        lda     #$BB
        sta     b,x
ma_m2   lda     #10
        jsr     LogStart
        ldx     #m_the
        jsr     LogPut
        jsr     PutMName
        ldx     #m_miss
        jmp     LogPut

Hurt    lda     hp
        suba    dmg
        bhi     hu_ok
        clra
hu_ok   sta     hp
        rts

* PutMName: print the name of monster type "mtype"
PutMName
        ldx     #mnames
        lda     mtype
        lsla
        ldx     a,x
        jmp     LogPut

********************************************************************
* Random numbers: 16-bit Galois LFSR, 8 steps per byte.
* Rand:  B = random byte          RandN: A = n -> A = 0 .. n-1
********************************************************************
Rand    lda     #8
        sta     rcnt
ra_lp   ldd     seed
        lsra
        rorb
        bcc     ra_1
        eora    #$B4
ra_1    std     seed
        dec     rcnt
        bne     ra_lp
        rts

RandN   sta     rmod
        bsr     Rand
        tfr     b,a
rn_lp   cmpa    rmod
        blo     rn_ok
        suba    rmod
        bra     rn_lp
rn_ok   rts

********************************************************************
* NewLevel: generate a level and put the player at the start
********************************************************************
NewLevel
        clr     keys            keys only work on their own level
        ldx     #Generate       (in page $34: see far34img)
        jsr     Far34
        lda     #1
        sta     posx
        sta     posy
        lda     #1              face south if open, else east
        ldb     #2
        jsr     GetCell
        tsta
        bne     nl_e
        lda     #2
        bra     nl_f
nl_e    lda     #1
nl_f    sta     facing
        rts

* nboff: neighbour steps (the level generator, in page $34, uses
* it too)
nboff   fdb     -MAPW,1,MAPW,-1     N E S W as map index steps


********************************************************************
* GetKey: wait for all keys up, then for a key we use.
* Returns A = 1 UP, 2 DOWN, 3 LEFT, 4 RIGHT, 5 M, 6 S.
* keytab holds the column to drive low ($FF02) and the row bit to
* test ($FF00) for each key: the arrows are row 3, columns 3-6;
* M is row 1, column 5.
********************************************************************
GetKey  ldb     #1              the clock runs (AnyKey stops it)
        stb     clkon
        lda     pendk           a key chosen from the menu
        beq     gk_00
        clr     pendk
        rts
gk_00   lda     klatch          a key pressed while the last move was
        beq     gk_0            being drawn: act on it now
        clr     klatch
        rts
gk_0    tst     gkidle          back after an idle event: no key to
        beq     gk_rel          wait for
        clr     gkidle
        bra     gk_scan
gk_rel  tst     klatch          (a new key, while the last is held)
        bne     gk_00
        clra                    drive every column low (a STA: CLR
        sta     $FF02           reads it first, and that read would
*                               clear the vertical blank's IRQ)
        lda     $FF00
        ora     #$80            ignore the joystick comparator
        inca                    $FF (no key) -> 0
        bne     gk_rel
        ldx     #2000           debounce delay
gk_dly  leax    -1,x
        bne     gk_dly
gk_scan ldd     tick            count scan passes (seeds the dice)
        addd    #1
        std     tick
        tst     vflag           a vertical blank since the last look:
        beq     gk_s1           1/60 s of the world goes by
        clr     vflag
        jsr     Idle
        lda     clock+1         a new second: show it
        cmpa    lsec
        beq     gk_ie
        sta     lsec
        jsr     TimeShow
gk_ie   tst     ievent
        beq     gk_s1
        clr     ievent          something to show: return 0
        lda     #1
        sta     gkidle
        clra
        rts
gk_s1   ldx     #keytab
        ldb     #1
gk_nxt  lda     ,x+
        beq     gk_scan         end of table: scan again
        sta     $FF02           select one column
        lda     $FF00
        bita    ,x+             row bit low = key down
        beq     gk_hit
        incb
        bra     gk_nxt
gk_hit  tfr     b,a
        sta     kheld           (this key is down: don't latch it)
        clr     klatch          (nor if VIrq just did)
        rts

* VIrq: the vertical blank's IRQ, 60 times a second, whatever the
* game is doing. It tells WaitVBL and the waits for keys (vflag),
* runs the clock (frames, seconds, minutes, hours) while clkon, and
* looks at the keyboard (KeyPeek), so a key pressed while something
* is drawn isn't lost
VIrq    lda     $FF02           acknowledge it (and the column driven:
        ldb     #1              put back at the end)
        stb     vflag
        tst     clkon
        beq     vi_k
        ldx     #clock
        ldb     #60             60 frames, seconds and minutes: carry
vi_c    inc     ,x              to the next
        cmpb    ,x+
        bne     vi_k
        clr     -1,x
        cmpx    #clock+3
        blo     vi_c
        inc     ,x              hours
vi_k    pshs    a
        jsr     KeyPeek
        puls    a
        sta     $FF02
        rti

* KeyPeek: a quick look at the keyboard while a move is drawn. A key
* pressed after the last one was let go is latched for GetKey, so a
* quick tap during drawing isn't lost. Keeps all registers.
KeyPeek pshs    d,x
        clra                    any key down?
        sta     $FF02
        lda     $FF00
        ora     #$80
        inca
        bne     kp_dn
        clr     kheld           none: the last key has been let go
        puls    d,x,pc
kp_dn   lda     kheld           $FF: all that's down is old (AnyKey)
        inca
        beq     kp_x
        tst     klatch          (one is enough)
        bne     kp_x
        ldx     #keytab         a key down that isn't the one held
        ldb     #1
kp_nxt  lda     ,x+
        beq     kp_x
        sta     $FF02
        lda     $FF00
        bita    ,x+
        bne     kp_no
        cmpb    kheld
        bne     kp_hit
kp_no   incb
        bra     kp_nxt
kp_hit  stb     klatch
        stb     kheld
kp_x    puls    d,x,pc

keytab  fcb     $F7,$08         UP
        fcb     $EF,$08         DOWN
        fcb     $DF,$08         LEFT
        fcb     $BF,$08         RIGHT
        fcb     $DF,$02         M
        fcb     $F7,$04         S (row 2, column 3)
        fcb     $7F,$08         SPACE (row 3, column 7)
        fcb     $FF,$40         (none: smooth steps is in the menu)
        fcb     $7F,$20         / (and ?) (row 5, column 7)
        fcb     $FE,$02         H (row 1, column 0)
        fcb     $EF,$02         L (row 1, column 4)
        fcb     $FF,$40         (none: sound on/off is in the menu)
        fcb     $F7,$02         K (row 1, column 3)
        fcb     $DE,$40         ENTER or F1 (row 6, columns 0 and 5)
        fcb     $FB,$40         BREAK (row 6, column 2)
        fcb     $FE,$04         P (row 2, column 0)
        fcb     $EF,$04         T (row 2, column 4): light a torch
        fcb     $DF,$04         U (row 2, column 5): unlock a door
        fcb     0

* AnyKey: wait for every key to be let go, then for any key at all
* (the title, level and end screens). Counts "tick" as it waits.
AnyKey  clr     clkon           (the clock stops while it waits)
ak_rel  clra                    drive every column low
        sta     $FF02
        lda     $FF00
        ora     #$80
        inca
        bne     ak_rel
        ldx     #1500           and stay let go ~23 ms (a key's contact
ak_dly  clra                    bounces as it opens: a bounce read as a
        sta     $FF02           new press left the menu when a 4 or 5
        lda     $FF00           was let go)
        ora     #$80
        inca
        bne     ak_rel
        leax    -1,x
        bne     ak_dly
ak_lp   ldd     tick
        addd    #1
        std     tick
        tst     vflag           each 1/60 s: akhook, if set (the
        beq     ak_k            title's torches)
        clr     vflag
        ldx     akhook
        beq     ak_k
        jsr     ,x
ak_k    clra
        sta     $FF02
        lda     $FF00
        ora     #$80
        inca
        beq     ak_lp
        lda     #$FF            the keys down now aren't moves
        sta     kheld
        clr     klatch
ak_got  rts

********************************************************************
* Idle: called every 1/60 s while waiting for a key (once the game
* is under way). The torch flickers, monsters in view stir, and
* monsters near you hunt you down, each type at its own pace.
* Sets ievent when the view needs drawing again.
********************************************************************
Idle    tst     idleon
        lbeq    id_x
        tst     hp
        lbeq    id_x
        tst     acd             your arm recovers from a blow
        beq     id_ac
        dec     acd
id_ac   ldx     #hitt           attack indicators time out
        ldb     #3
id_0    lda     b,x
        beq     id_0n
        deca
        sta     b,x
        bne     id_0n
        ldx     #hitc           its colour too
        clr     b,x
        ldx     #hitt
        inc     ievent
id_0n   decb
        bpl     id_0
id_1    inc     itick
        lda     itick           torch: every 4th tick
        anda    #3
        bne     id_2
        jsr     Flicker
        jsr     HBeat           and the heart beats
id_2    lda     itick           the torch burns down over time: a
        anda    #127            unit every 128 ticks (about 2 s);
        bne     id_2b           its light reaches 3 squares, then 2
        lda     fuel            from 50, 1 from 25, none at 0
        beq     id_2b
        deca
        sta     fuel
        inc     ievent          (redraw: the gauge, maybe the light)
        ldx     #m_lower
        ldb     #11
        cmpa    #50
        beq     id_f2
        ldx     #m_flick
        cmpa    #25
        beq     id_f2
        ldx     #m_out
        ldb     #13
        tsta
        bne     id_2b
id_f2   tfr     b,a
        jsr     LogLine
id_2b   lda     itick           monsters in view: every 32 ticks
        anda    #31
        bne     id_3
        tst     monvis
        beq     id_3
        tst     mapmode
        bne     id_3
        lda     aframe
        eora    #1
        sta     aframe
        inc     ievent
id_3    jsr     Growl           now and then, a monster near you
        clr     actm            monsters: count down each type's
        clr     actm+1          pace; those due act (a bit each)
        ldx     #mcd
        ldu     #mper
        clrb
id_4    dec     ,x
        bne     id_5
        lda     ,u
        sta     ,x
        pshs    b
        lslb
        ldy     #bitv
        ldd     b,y
        ora     actm
        orb     actm+1
        std     actm
        puls    b
id_5    leax    1,x
        leau    1,u
        incb
        cmpb    #NMON
        blo     id_4
        ldd     actm
        beq     id_x
        jsr     MonAct
id_x    rts

* Flicker: the flame of the torch icon dances (drawn straight onto
* the screen being shown); when the torch is low (25 or less) the
* walls dim to dark grey now and then
Flicker jsr     Rand            B = random
        lda     #$38            walls: light grey (always on the map,
        tst     mapmode         where colour 4 is the open squares)
        bne     fk_w
        tst     fuel
        beq     fk_w
        pshs    b
        ldb     fuel
        cmpb    #25
        puls    b
        bhi     fk_w
        bitb    #$30            1 in 4: dark grey
        bne     fk_w
        lda     #$07
fk_w    sta     $FFB4
        tst     fuel
        beq     fk_x
        andb    #3              one of 3 flames
        cmpb    #3
        bne     fk_1
        clrb
fk_1    lslb
        pshs    b
        jsr     MapFront        the flicker, on the torch icon in the
        puls    b               (the frames are read after it, as
        ldx     #flames         there with the screen)
        ldu     b,x
        ldx     #SCREEN+PFLY*STRIDE+PFLX     panel: 3 bytes a line
        ldb     #PFLH
        pshs    y
fk_r    lda     ,u+
        sta     ,x
        ldy     ,u++
        sty     1,x
        leax    STRIDE,x
        decb
        bne     fk_r
        puls    y
        jsr     MapBack
fk_x    rts

* --- panelicons begin (generated by tools/panelicons.py) ---
* each: x (bytes), y (line), rows, the address of its bytes (6 a
* row, shared by icons with the same picture), for Blit
pi_hrt  fcb     98,22,10
        fdb     pi_hrtd
pi_hrtd
        fcb     $88,$DD,$D8,$8D,$DD,$88
        fcb     $8D,$DD,$DD,$DD,$DD,$D8
        fcb     $DD,$A7,$DD,$DD,$DD,$DD
        fcb     $DD,$77,$DD,$DD,$DD,$DD
        fcb     $DD,$DD,$DD,$DD,$DD,$DD
        fcb     $8D,$DD,$DD,$DD,$DD,$D8
        fcb     $88,$DD,$DD,$DD,$DD,$88
        fcb     $88,$8D,$DD,$DD,$D8,$88
        fcb     $88,$88,$DD,$DD,$88,$88
        fcb     $88,$88,$8D,$D8,$88,$88
pi_trc  fcb     98,34,14
        fdb     pi_trcd
pi_trcd
        fcb     $88,$88,$8B,$88,$88,$88
        fcb     $88,$88,$BB,$B8,$88,$88
        fcb     $88,$88,$BD,$B8,$88,$88
        fcb     $88,$8B,$DD,$DB,$88,$88
        fcb     $88,$8B,$DD,$DB,$88,$88
        fcb     $88,$88,$BB,$B8,$88,$88
        fcb     $88,$85,$55,$55,$58,$88
        fcb     $88,$88,$EE,$EE,$88,$88
        fcb     $88,$88,$EE,$EE,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
pi_tr0  fcb     98,35,12
        fdb     pi_tr0d
pi_tr0d
        fcb     $88,$88,$88,$88,$88,$88
        fcb     $88,$88,$85,$58,$88,$88
        fcb     $88,$88,$55,$55,$88,$88
        fcb     $88,$88,$55,$55,$88,$88
        fcb     $88,$85,$55,$55,$58,$88
        fcb     $88,$88,$EE,$EE,$88,$88
        fcb     $88,$88,$EE,$EE,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$88,$88,$88,$88
pi_dag  fcb     98,50,12
        fdb     pi_dagd
pi_dagd
        fcb     $88,$88,$88,$88,$88,$88
        fcb     $88,$88,$88,$88,$88,$88
        fcb     $88,$88,$88,$88,$88,$88
        fcb     $88,$88,$8A,$88,$88,$88
        fcb     $88,$88,$8A,$48,$88,$88
        fcb     $88,$88,$8A,$48,$88,$88
        fcb     $88,$88,$8A,$48,$88,$88
        fcb     $88,$8B,$BB,$BB,$B8,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$BB,$BB,$88,$88
        fcb     $88,$88,$88,$88,$88,$88
pi_swd  fcb     98,50,12
        fdb     pi_swdd
pi_swdd
        fcb     $88,$88,$88,$88,$88,$88
        fcb     $88,$88,$8A,$88,$88,$88
        fcb     $88,$88,$8A,$48,$88,$88
        fcb     $88,$88,$8A,$48,$88,$88
        fcb     $88,$88,$8A,$48,$88,$88
        fcb     $88,$88,$8A,$48,$88,$88
        fcb     $88,$88,$8A,$48,$88,$88
        fcb     $88,$BB,$BB,$BB,$BB,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$8E,$E8,$88,$88
        fcb     $88,$88,$BB,$BB,$88,$88
        fcb     $88,$88,$88,$88,$88,$88
pi_axe  fcb     98,50,12
        fdb     pi_axed
pi_axed
        fcb     $88,$88,$88,$88,$88,$88
        fcb     $88,$88,$8E,$AA,$88,$88
        fcb     $88,$88,$4E,$44,$A8,$88
        fcb     $88,$84,$4E,$44,$4A,$88
        fcb     $88,$84,$4E,$44,$4A,$88
        fcb     $88,$88,$4E,$44,$A8,$88
        fcb     $88,$88,$8E,$AA,$88,$88
        fcb     $88,$88,$8E,$88,$88,$88
        fcb     $88,$88,$8E,$88,$88,$88
        fcb     $88,$88,$8E,$88,$88,$88
        fcb     $88,$88,$85,$88,$88,$88
        fcb     $88,$88,$88,$88,$88,$88
pi_key  fcb     107,50,12
        fdb     pi_keyd
pi_keyd
        fcb     $88,$88,$88,$88,$88,$88
        fcb     $88,$88,$BB,$BB,$88,$88
        fcb     $88,$8B,$B8,$8B,$B8,$88
        fcb     $88,$8B,$B8,$8B,$B8,$88
        fcb     $88,$88,$BB,$BB,$88,$88
        fcb     $88,$88,$8B,$B8,$88,$88
        fcb     $88,$88,$8B,$B8,$88,$88
        fcb     $88,$88,$8B,$BB,$B8,$88
        fcb     $88,$88,$8B,$B8,$88,$88
        fcb     $88,$88,$8B,$BB,$88,$88
        fcb     $88,$88,$8B,$B8,$88,$88
        fcb     $88,$88,$88,$88,$88,$88
pi_pot  fcb     120,50,12
        fdb     pi_potd
pi_potd
        fcb     $88,$88,$88,$88,$88,$88
        fcb     $88,$88,$EE,$EE,$88,$88
        fcb     $88,$88,$84,$48,$88,$88
        fcb     $88,$88,$84,$48,$88,$88
        fcb     $88,$88,$44,$44,$88,$88
        fcb     $88,$8D,$DD,$DD,$D8,$88
        fcb     $88,$DD,$DD,$DD,$DD,$88
        fcb     $88,$DA,$DD,$DD,$DD,$88
        fcb     $88,$DA,$DD,$DD,$DD,$88
        fcb     $88,$8D,$DD,$DD,$D8,$88
        fcb     $88,$88,$DD,$DD,$88,$88
        fcb     $88,$88,$88,$88,$88,$88
pi_spt  fcb     133,50,12
        fdb     pi_tr0d
* --- panelicons end ---

* --- heartbeat begin (generated by tools/panelicons.py) ---
PFLX    equ     99               the flames: first byte, line
PFLY    equ     34
PFLH    equ     6
pf_fl0  fcb     $88,$8B,$88,$88,$BB,$B8,$88,$BD,$B8,$8B,$DD,$DB,$8B,$DD,$DB,$88,$BB,$B8
pf_fl1  fcb     $88,$88,$B8,$88,$8B,$B8,$88,$BB,$DB,$8B,$DD,$DB,$8B,$DD,$DB,$88,$BB,$B8
pf_fl2  fcb     $88,$B8,$88,$88,$BB,$88,$8B,$DB,$B8,$8B,$DD,$DB,$8B,$DD,$DB,$88,$BB,$B8
flames  fdb     pf_fl0,pf_fl1,pf_fl2
hrtB
        fcb     $88,$88,$88,$88,$88,$88
        fcb     $88,$DD,$88,$88,$DD,$88
        fcb     $8D,$DD,$D8,$8D,$DD,$D8
        fcb     $8D,$A7,$DD,$DD,$DD,$D8
        fcb     $8D,$77,$DD,$DD,$DD,$D8
        fcb     $88,$DD,$DD,$DD,$DD,$88
        fcb     $88,$8D,$DD,$DD,$D8,$88
        fcb     $88,$88,$DD,$DD,$88,$88
        fcb     $88,$88,$8D,$D8,$88,$88
        fcb     $88,$88,$88,$88,$88,$88
* --- heartbeat end ---
* HBeat: the panel's heart beats (called with the flicker, 15 times
* a second): a double beat each 16 calls, 8 below half health, 5 below
* a quarter; the small heart (hrtB, in the view data page) at phases
* 0 and 2, the full one back at 1 and 3; on both screens
HBeat   lda     hp
        beq     hb_x
        ldb     #16
        cmpa    #MAXHP/2
        bhs     hb_1
        ldb     #8
        cmpa    #MAXHP/4
        bhs     hb_1
        ldb     #5
hb_1    lda     hbc
        inca
        pshs    b
        cmpa    ,s+
        blo     hb_2
        clra
hb_2    sta     hbc
        cmpa    #3
        bhi     hb_x
        ldu     #pi_hrtd
        bita    #1
        bne     hb_3
        ldu     #hrtB
hb_3    jsr     MapFront        both screens (the view data page is
        bsr     hb_cp           mapped with each: hrtB), so a flip
        jsr     MapBack         shows the same heart
hb_cp   pshs    u,y
        ldx     #SCREEN+22*STRIDE+98
        ldb     #10
hb_lp   ldy     ,u++
        sty     ,x
        ldy     ,u++
        sty     2,x
        ldy     ,u++
        sty     4,x
        leax    STRIDE,x
        decb
        bne     hb_lp
        puls    u,y,pc
hb_x    rts
hbc     fcb     0               its count

********************************************************************
* Monsters on the move. Each type has its own pace (mper, in 1/60 s:
* rats are quick, slimes slow). When a type's turn comes round:
* PFlood measures the walking distance from you to every square
* (through floor and open doorways, not doors or rock), then each
* monster of that type: asleep, it wakes when you are 4 steps away
* or less; awake, it steps to a neighbouring square nearer to you,
* or attacks when next to you, and loses you beyond 8 steps.
* Awake = bit 7 of its object byte. A monster can stand on an item
* or in a doorway: what it covers waits in UNDER until it moves on.
********************************************************************
MonAct  clrb                    the monsters in your square attack
ma_sl   ldx     #foeo           on their type's turn
        lda     b,x
        beq     ma_sn
        anda    #$0F
        sta     mtype
        jsr     ActBit
        beq     ma_sn
        stb     atkdir
        pshs    b
        jsr     MonAttack
        puls    b
        inc     ievent
ma_sn   incb
        cmpb    #4
        blo     ma_sl
        jsr     PFlood
        clr     nmon            1) list the monsters whose turn it is
        ldx     #OBJ            (up to 16)
mm_sc   lda     ,x
        cmpa    #O_MON
        blo     mm_n
        anda    #$0F
        jsr     ActBit
        beq     mm_n
        lda     nmon
        cmpa    #16
        bhs     mm_n
        ldy     #mlist
        lsla
        leay    a,y
        tfr     x,d
        subd    #OBJ
        std     ,y              its square (index into the map)
        inc     nmon
mm_n    leax    1,x
        cmpx    #OBJ+NCELL
        blo     mm_sc
        clr     mmi             2) each one acts
mm_lp   lda     mmi
        cmpa    nmon
        lbhs    mm_x
        ldy     #mlist
        lsla
        ldd     a,y
        std     mcel
        addd    #MAP
        tfr     d,x
        lda     DIST-MAP,x      walking distance to you
        sta     mdst
        lda     OBJ-MAP,x
        bmi     mm_awk
        lda     mdst            asleep: wake at 4 steps or less,
        cmpa    #4              or when it is in your view
        bls     mm_wk
        lda     SEEN-MAP,x
        cmpa    vframe
        beq     mm_wk
        jsr     Wander          else it may wander
        lbra    mm_nx
mm_wk   lda     OBJ-MAP,x
        ora     #$80
        sta     OBJ-MAP,x
        jsr     WakeSnd         it makes its noise: it has seen you
        bra     mm_go
mm_awk  lda     mdst            awake: lost beyond 8 steps
        cmpa    #8
        bls     mm_go
        lda     OBJ-MAP,x
        anda    #$3F
        sta     OBJ-MAP,x
        lbra    mm_nx
mm_go   lda     mdst
        lbeq    mm_att          in your square: it attacks
        cmpa    #1
        lbne    mm_step
        jsr     PosIdx          next to you: it comes into your square
        std     mnb             on its side, if that side is free
        clr     mfd
mm_fd   ldy     #nboff
        ldb     mfd
        lslb
        ldd     b,y
        addd    mnb
        cmpd    mcel
        beq     mm_fd2
        inc     mfd
        lda     mfd
        cmpa    #3
        blo     mm_fd
mm_fd2  ldb     mfd
        stb     fside
        ldy     #foeo
        tst     b,y
        lbne    mm_nx           taken: it waits its turn
        ldd     mcel            take it off the map...
        addd    #MAP
        tfr     d,x
        ldb     fside
        lda     OBJ-MAP,x
        anda    #$9F            (awake)
        ldb     fside           ...into the slot
        sta     b,y
        anda    #$0F
        sta     mtype
        ldy     #foeh
        lda     MHP-MAP,x
        sta     b,y
        ldy     #foehm
        lda     HOME-MAP,x
        sta     b,y
        lda     UNDER-MAP,x
        sta     OBJ-MAP,x
        clr     UNDER-MAP,x
        lda     #13             "THE <MONSTER> IS UPON YOU!"
        jsr     LogStart
        ldx     #m_the
        jsr     LogPut
        jsr     PutMName
        ldx     #m_upon
        jsr     LogPut
        inc     ievent
        lbra    mm_nx
mm_att  lbra    mm_nx           (nothing on the map is in your square)
mm_step clr     mdir            the first neighbour nearer to you
mm_d    ldy     #nboff          that has no monster on it
        ldb     mdir
        lslb
        ldd     b,y
        addd    mcel
        std     mnb
        addd    #MAP
        tfr     d,x
        lda     DIST-MAP,x
        cmpa    mdst
        bhs     mm_dn
        lda     OBJ-MAP,x
        cmpa    #O_MON
        blo     mm_mv
mm_dn   inc     mdir
        lda     mdir
        cmpa    #4
        blo     mm_d
        bra     mm_nx           boxed in: wait
mm_mv   jsr     MoveMon
        inc     ievent
mm_nx   inc     mmi
        lbra    mm_lp
mm_x    rts

* MoveMon: move the monster on square mcel to square mnb (X = that
* square's map cell): what is under it, its hit points and its home
* go with it
MoveMon lda     OBJ-MAP,x       the new square: keep what is there
        sta     UNDER-MAP,x
        pshs    x
        ldd     mcel            the old square: put back what was
        addd    #MAP            under it
        tfr     d,x
        lda     OBJ-MAP,x
        sta     tmp1
        lda     MHP-MAP,x
        sta     tmp2
        lda     HOME-MAP,x      (home moves the other way: it is
        ldb     mdir            kept relative to the monster)
        jsr     HomeMv
        sta     mhome
        lda     UNDER-MAP,x
        sta     OBJ-MAP,x
        clr     UNDER-MAP,x
        puls    x
        lda     tmp1
        sta     OBJ-MAP,x
        lda     tmp2
        sta     MHP-MAP,x
        lda     mhome
        sta     HOME-MAP,x
        rts

* HomeMv: A = relative home, B = direction the monster steps ->
* A = its home relative to the new square (each half clamped 1-15)
HomeMv  pshs    b,x
        tfr     a,b
        lsra                    A = dx+8, B = dy+8
        lsra
        lsra
        lsra
        andb    #$0F
        pshs    d
        ldb     2,s             direction
        ldx     #hmdx
        lda     ,s
        adda    b,x
        bsr     hm_cl
        sta     ,s
        ldx     #hmdy
        lda     1,s
        adda    b,x
        bsr     hm_cl
        sta     1,s
        puls    d
        lsla
        lsla
        lsla
        lsla
        pshs    b
        ora     ,s+
        puls    b,x,pc
hm_cl   cmpa    #1
        bge     hm_c1
        lda     #1
hm_c1   cmpa    #15
        ble     hm_c2
        lda     #15
hm_c2   rts
hmdx    fcb     0,-1,0,1            a step N E S W moves home this way
hmdy    fcb     1,0,-1,0

* Wander: the sleeping monster on square mcel (X = its map cell)
* may take a random step: its type's chance in 8 (wchance), onto
* open floor, keeping within 3 squares of home (or coming back
* towards it). The view is redrawn only if you can see it.
Wander  lda     OBJ-MAP,x
        anda    #$0F
        ldy     #wchance
        lda     a,y
        sta     tmp1
        lbeq    wa_x            (skeletons stand guard)
        jsr     Rand
        andb    #7
        cmpb    tmp1
        lbhs    wa_x
        lda     HOME-MAP,x
        sta     mhome
        jsr     Rand            a random direction
        andb    #3
        stb     mdir
        lslb
        ldy     #nboff
        ldd     b,y
        addd    mcel
        std     mnb
        jsr     PosIdx          not onto you
        cmpd    mnb
        lbeq    wa_x
        ldd     mnb
        addd    #MAP
        tfr     d,x
        tst     ,x              open floor, no monster, no door
        bne     wa_x
        lda     OBJ-MAP,x
        cmpa    #O_MON
        bhs     wa_x
        cmpa    #O_DOOR
        beq     wa_x
        cmpa    #O_LOCK
        beq     wa_x
        lda     mhome           near home, or nearer to it than now
        ldb     mdir
        pshs    x
        jsr     HomeMv
        puls    x
        jsr     HomeD
        cmpa    #3
        bls     wa_ok
        sta     tmp1
        lda     mhome
        jsr     HomeD
        cmpa    tmp1
        bls     wa_x
wa_ok   ldd     mnb
        addd    #MAP
        tfr     d,x
        jsr     MoveMon
        lda     SEEN-MAP,x      seen now, or seen where it was: redraw
        cmpa    vframe
        beq     wa_ev
        ldd     mcel
        addd    #MAP
        tfr     d,x
        lda     SEEN-MAP,x
        cmpa    vframe
        bne     wa_x
wa_ev   inc     ievent
wa_x    rts

* HomeD: A = relative home -> A = squares from home, the larger of
* across and down
HomeD   pshs    a
        anda    #15
        suba    #8
        jsr     AbsA
        sta     tmp2
        puls    a
        lsra
        lsra
        lsra
        lsra
        suba    #8
        jsr     AbsA
        cmpa    tmp2
        bhs     hd2_x
        lda     tmp2
hd2_x   rts

* chance in 8 of a wandering step, by type:
*               rat snake slime goblin skeleton orc troll
wchance fcb     4,2,1,4,0,2,1,4,5,3,1

* Eject: you step away; a monster in your square stays in the square
* you are leaving (a second one goes to the square on its side) and
* chases you from there
Eject   jsr     PosIdx
        std     ejp
        clr     ejs
ej_lp   ldx     #foeo
        ldb     ejs
        lda     b,x
        beq     ej_nx
        ldd     ejp             it stays in the square you leave
        bsr     EjFree          (else, if another took it, the square
        beq     ej_put          on its side)
        ldy     #nboff
        ldb     ejs
        lslb
        ldd     b,y
        addd    ejp
        bsr     EjFree
        bne     ej_nx           (nowhere: it stays, rare)
ej_put  lda     OBJ-MAP,x       (X = the map cell) keep what is there
        sta     UNDER-MAP,x
        ldy     #foeo
        ldb     ejs
        lda     b,y
        sta     OBJ-MAP,x
        clr     b,y
        ldy     #foeh
        lda     b,y
        sta     MHP-MAP,x
        ldy     #foehm
        lda     b,y
        sta     HOME-MAP,x
ej_nx   inc     ejs
        lda     ejs
        cmpa    #4
        blo     ej_lp
        rts
* EjFree: D = square -> X = its map cell, Z set if a monster can go
* there (floor, no monster, no door)
EjFree  addd    #MAP
        tfr     d,x
        tst     ,x
        bne     ef_n
        lda     OBJ-MAP,x
        cmpa    #O_MON
        bhs     ef_n
        cmpa    #O_DOOR
        beq     ef_n
        cmpa    #O_LOCK
        beq     ef_n
        clra
        rts
ef_n    lda     #1
        rts

* PFlood: DIST = walking distance from you (0) out to 9 steps, $FF
* beyond or out of reach. Breadth-first, queue at DSTK.
PFlood  ldx     #DIST
        ldd     #$FFFF
pf_clr  std     ,x++
        cmpx    #DIST+NCELL
        bne     pf_clr
        jsr     PosIdx
        ldu     #DSTK           read pointer
        ldy     #DSTK           write pointer
        std     ,y++
        addd    #DIST
        tfr     d,x
        clr     ,x
pf_lp   pshs    y
        cmpu    ,s++
        beq     pf_x
        ldd     ,u++
        std     fcell
        addd    #DIST
        tfr     d,x
        lda     ,x
        cmpa    #9
        bhs     pf_lp           far enough
        inca
        sta     fdist
        clr     fdir
pf_d    ldx     #nboff
        ldb     fdir
        lslb
        ldd     b,x
        addd    fcell
        std     fnb
        addd    #MAP
        tfr     d,x
        tst     ,x
        bne     pf_n            rock
        lda     DIST-MAP,x
        cmpa    #$FF
        bne     pf_n            measured already
        lda     OBJ-MAP,x
        cmpa    #O_DOOR
        beq     pf_n            closed doors stop them
        cmpa    #O_LOCK
        beq     pf_n
        lda     fdist
        sta     DIST-MAP,x
        ldd     fnb
        std     ,y++
pf_n    inc     fdir
        lda     fdir
        cmpa    #4
        blo     pf_d
        bra     pf_lp
pf_x    rts

bitv    fdb     1,2,4,8,16,32,64,128,256,512,1024
* ActBit: A = monster type: Z clear if its type acts this tick (keeps
* B, X)
ActBit  pshs    b,y
        ldy     #bitv
        lsla
        ldd     a,y
        anda    actm
        bne     at_x
        andb    actm+1
at_x    puls    b,y,pc
* pace of each monster type: a step every n/60 s
*               rat snake slime goblin skeleton orc troll
wrec    fcb     24,28,32        recovery after a blow, 1/60 s
mper    fcb     30,40,100,50,70,60,90,25,35,45,50

* MDist: A = x, B = y -> mdx = posx - x, mdy = posy - y (signed),
* A = |mdx| + |mdy|
MDist   pshs    b
        nega
        adda    posx
        sta     mdx
        puls    b
        negb
        addb    posy
        stb     mdy
        lda     mdx
        bsr     AbsA
        sta     tmp1
        lda     mdy
        bsr     AbsA
        adda    tmp1
        rts
AbsA    tsta
        bpl     ab_x
        nega
ab_x    rts

********************************************************************
* GetCell: A = x, B = y  ->  A = map cell (0 floor, 1 wall)
********************************************************************
GetCell pshs    x
        bsr     CellAddr
        lda     ,x
        puls    x,pc

* GetObj: A = x, B = y -> A = object in that cell
GetObj  pshs    x
        bsr     CellAddr
        lda     OBJ-MAP,x
        puls    x,pc

* SetObj: A = x, B = y; object = oval
SetObj  bsr     CellAddr
        lda     oval
        sta     OBJ-MAP,x
        rts

* SetFloor: A = x, B = y; make it floor
SetFloor
        bsr     CellAddr
        clr     ,x
        rts

* CellAddr: A = x, B = y -> X = MAP + y*16 + x
CellAddr
        bsr     SqIdx
        addd    #MAP
        tfr     d,x
        rts
* SqIdx: A = x, B = y -> D = y*24 + x (the square's index)
SqIdx   pshs    a
        lda     #MAPW
        mul
        addb    ,s+
        bcc     sq_x
        inca
sq_x    rts
* PosIdx: D = your square's index
PosIdx  lda     posx
        ldb     posy
        bra     SqIdx

********************************************************************
* Neighbour: A = direction -> A = 1 if the cell next to (cx,cy)
*            that way is a wall or a closed door (nobj = the door)
* Step:      A = direction -> move (cx,cy) one cell that way
********************************************************************
Neighbour
        ldx     #dirx
        ldb     a,x
        addb    cx
        stb     nx
        ldx     #diry
        ldb     a,x
        addb    cy
        stb     ny
        clr     nobj
        lda     nx
        jsr     GetCell         (B = ny)
        tsta
        bne     nb_x
        lda     nx
        ldb     ny
        jsr     GetObj
        cmpa    #O_OPEN         an open door is drawn as a wall
        bne     nb_c            with a doorway in it
        sta     nobj
        lda     #1
        rts
nb_c    cmpa    #O_DOOR         a closed door counts as wall;
        blo     nb_0            nobj says which kind
        cmpa    #O_LOCK
        bhi     nb_0
        sta     nobj
        lda     #1
        rts
nb_0    clra
nb_x    rts

Step    ldx     #dirx
        ldb     a,x
        addb    cx
        stb     cx
        ldx     #diry
        ldb     a,x
        addb    cy
        stb     cy
        rts

********************************************************************
* The 3D view. The player stands in the middle of a square. Views
* come from tables made by tools/gen3d.py (at the end of the program):
* for each of three viewpoints -- standing (vstand), half way through
* a step (vhalf) and half way through a turn, at 45 degrees (vdiag) --
* the cells around the eye, far to near, with the screen columns of
* the faces of each cell that the eye can see.
*
* Cell record: u, v (cells forward and to the right of the origin),
*   number of faces, then what stands in the middle of it: centre
*   column (signed, $80 = out of sight), bottom row, width of a cell
*   there, floor strip top row and height, shade band; then faces.
* Face record (12 bytes): flags (bits 0-1 direction of the neighbour
*   0 ahead 1 right 2 back 3 left, bit 2/3 left/right end is a real
*   corner, bit 4/5 left/right door edge is in view), corner dirs
*   (bits 0-1 towards the left end, 2-3 towards the right end) and
*   shade band (bits 4-6: from the depth of the face's middle),
*   first column, end column, half height h (8.8) at the first
*   column, h step per column (8.8), door columns (first, end),
*   keyhole column, knob column ($FF = none).
*
* A face is drawn when the neighbour is rock or a closed door, or an
* open doorway seen from outside it: each column in the grey of its
* depth band (from h), black where it meets the ceiling and floor,
* a door or doorway in its middle half, and a corner line at an end
* where the walls change direction. Then what stands in the cell.
* Nearer cells are drawn over farther ones.
********************************************************************
DrawView
        jsr     SetShade
        lda     posx
        sta     vx
        lda     posy
        sta     vy
        lda     facing
        sta     vf
        ldd     #vstand
        std     vtbl
        ldd     #gstand
        std     gptr
        ldd     #thstand
        std     thptr
        jsr     R3D
        jsr     VisMark         what you see goes on the map
* the attack indicator: a small rough arrow at the middle of the edge
* of the view the last attack came from, pointing at it; red for a
* hit, yellow for a miss. Strips 2, 6 and 10 pixels across (1, 3 and 5
* bytes: odd byte counts keep it symmetric), or 2, 4 and 8 rows tall
* on the sides.
        clr     hd              each map direction with an attack
dv_d    ldx     #hitt           showing: an arrow on the side of the
        ldb     hd              view it is on now
        tst     b,x
        beq     dv_n
        ldx     #foeo           (unless nothing is there now: it
        tst     b,x             died, or you moved away. Then the
        bne     dv_s            arrow goes at once)
        ldx     #hitt
        clr     b,x
        bra     dv_n
dv_s
        ldx     #hitc
        lda     b,x
        sta     rc
        tfr     b,a
        suba    facing
        anda    #3
        ldx     #hitarr
        ldb     #12             3 strips of 4 bytes each
        mul
        abx
        ldb     #3
dv_lp   pshs    b,x
        ldd     ,x
        sta     rx
        stb     ry
        ldd     2,x
        sta     rw
        stb     rh
        jsr     FillRect
        puls    b,x
        leax    4,x
        decb
        bne     dv_lp
dv_n    inc     hd
        lda     hd
        cmpa    #4
        blo     dv_d
dv_x    rts
*                x,y,w,h: tip, middle, base
hitarr  fcb     47,1,1,2,46,3,3,2,45,5,5,2                  front (top)
        fcb     VIEWW-2,63,1,2,VIEWW-3,62,1,4,VIEWW-4,60,1,8  right
        fcb     47,VIEWH-3,1,2,46,VIEWH-5,3,2,45,VIEWH-7,5,2  behind
        fcb     1,63,1,2,2,62,1,4,3,60,1,8                  left

********************************************************************
* DrawMid: the in-between frame of a step. A,B = the rear cell of
* the two; the eye is on the edge between it and the cell ahead.
* Shaded as seen from the front cell, so only the geometry changes
* on the last frame.
********************************************************************
DrawMid sta     vx
        stb     vy
        jsr     SetShade
        lda     facing
        sta     vf
        ldd     bgmid
        std     bgptr
        ldd     #vhalf
        std     vtbl
        ldd     #ghalf
        std     gptr
        ldd     #thhalf
        std     thptr
        jsr     R3D
        jmp     Present

* SetShade: wall and band colours for the torch: lit, or (burnt out)
* one shade darker, so you see a step less far
SetShade
        clrb                    B = light: squares the torch reaches
        lda     fuel
        beq     ss_1
        incb
        cmpa    #25
        bls     ss_1
        incb
        cmpa    #50
        bls     ss_1
        incb
ss_1    stb     light           (squares lit, for the map's fog)
        lslb
        ldx     #wltab
        ldx     b,x
        ldy     #bgstab
        ldy     b,y
        ldu     #bghtab
        ldu     b,u
        stx     wcptr
        sty     bgptr
        stu     bgmid
        rts

********************************************************************
* TurnAnim: A = 0 turning left, 1 turning right (facing already
* changed). The in-between frame is the view from the same square
* turned 45 degrees: half way between the old and the new facing.
********************************************************************
TurnAnim
        tst     mapmode         (not on the map, nor with smooth
        bne     ta_x            steps off; A, the way of the turn,
        tst     nosmth          must survive this)
        bne     ta_x
        pshs    a
        jsr     SetShade
        lda     facing          the diagonal view looks between vf
        tst     ,s+             and the direction to its right:
        beq     ta_1            left turn: vf = the new facing
        deca                    right turn: vf = the old facing
        anda    #3
ta_1    sta     vf
        lda     posx
        sta     vx
        lda     posy
        sta     vy
        ldd     #vdiag
        std     vtbl
        ldd     #gdiag
        std     gptr
        ldd     #thstand
        std     thptr
        jsr     R3D
        lda     vf              the compass turns half way too: the
        lsla                    diagonal between vf and its right
        inca
        inc     jrep            (this frame only: not journalled)
        jsr     Compass
        clr     jrep
        jsr     Present
ta_x    rts

********************************************************************
* R3D: draw the view from origin cell vx,vy, base direction vf, with
* table vtbl, band heights thptr, bands bgptr, wall colours wcptr.
********************************************************************
R3D     ldd     #DATAPG2*256+DATAPG the view work page at $C000 and
        sta     $FFA6           the data page at $E000
        stb     $FFA7
        bsr     R3Db
        jmp     MapBack         (and the screen back)
R3Db    jsr     KeyPeek
        clr     monvis          (set when a monster is drawn)
        inc     vframe          a new view: its own stamp (never 0)
        bne     r3_v
        inc     vframe
r3_v
        jsr     ToBuffer
        ldu     bgptr           ceiling and floor bands
        jsr     DrawRects
r3_ns
        bsr     SetWd
        jsr     Occlude         the faces nearer walls will hide
        bra     r3_wd
* SetWd: the world step for each camera direction (vf)
SetWd   clrb
r3_d    tfr     b,a             direction (ahead, right, back, left)
        adda    vf
        anda    #3
        ldx     #dirx
        lda     a,x
        ldx     #wdx
        sta     b,x
        tfr     b,a
        adda    vf
        anda    #3
        ldx     #diry
        lda     a,x
        ldx     #wdy
        sta     b,x
        incb
        cmpb    #4
        blo     r3_d
        rts
r3_wd   jsr     DrawGrid        dotted square edges on the floor
r3_ng
        clr     frun            faces are numbered in table order
        ldu     vtbl
r3_cell jsr     KeyPeek         (a tap during drawing)
        lda     ,u
        cmpa    #$7F
        bne     r3_c1
        jmp     DrawFoe
r3_c1   stu     cptr
        lda     ,u              world x = vx + u*ahead + v*right
        ldb     wdx
        jsr     SMul
        sta     tmp1
        lda     1,u
        ldb     wdx+1
        jsr     SMul
        adda    tmp1
        adda    vx
        sta     bwx
        lda     ,u              world y likewise
        ldb     wdy
        jsr     SMul
        sta     tmp1
        lda     1,u
        ldb     wdy+1
        jsr     SMul
        adda    tmp1
        adda    vy
        sta     bwy
        lda     bwx
        ldb     bwy
        jsr     CStat
        sta     bstat
        ldu     cptr
        lda     2,u
        sta     nface
        ldb     frun            this cell's first face's number
        stb     fcur
        addb    2,u
        stb     frun
        leax    9,u
        stx     fptr
        lda     bstat           inside rock or a closed door: nothing
        beq     r3_f            to see
        cmpa    #4
        bne     r3_nx
r3_f    tst     nface
        beq     r3_sp
        lda     fcur            hidden behind a nearer wall: skip it
        inc     fcur
        tfr     a,b
        lsrb
        lsrb
        lsrb
        anda    #7
        ldx     #bitm
        lda     a,x
        ldx     #hmask
        anda    b,x
        bne     r3_hid
        jsr     DoFace
r3_hid  ldx     fptr
        leax    12,x
        stx     fptr
        dec     nface
        bra     r3_f
r3_sp   jsr     DoSprite
r3_nx   ldu     cptr            next record
        lda     2,u
        ldb     #12
        mul
        addd    #9
        leau    d,u
        lbra    r3_cell


* CellW: A = u, B = v (cells ahead, to the right) -> A = x, B = y
CellW   sta     cwu
        stb     cwv
        ldb     wdx
        jsr     SMul
        sta     tmp1
        lda     cwv
        ldb     wdx+1
        jsr     SMul
        adda    tmp1
        adda    vx
        pshs    a
        lda     cwu
        ldb     wdy
        jsr     SMul
        sta     tmp1
        lda     cwv
        ldb     wdy+1
        jsr     SMul
        adda    tmp1
        adda    vy
        tfr     a,b
        puls    a,pc

* SMul: A = n (signed), B = -1, 0 or 1 -> A = n*B
SMul    tstb
        beq     sm_0
        bpl     sm_x
        nega
sm_x    rts
sm_0    clra
        rts

* CStat: A = x, B = y -> A = 0 open, 1 rock (or off the map),
* 2 closed door, 3 locked door, 4 open doorway
CStat   cmpa    #MAPW
        bhs     cs_1
        cmpb    #MAPW
        bhs     cs_1
        jsr     CellAddr        (X = its map cell)
        lda     ,x
        bne     cs_1
        lda     OBJ-MAP,x
        cmpa    #O_MON          a monster: what it stands on
        blo     cs_0
        lda     UNDER-MAP,x
cs_0    cmpa    #O_DOOR
        beq     cs_2
        cmpa    #O_LOCK
        beq     cs_3
        cmpa    #O_OPEN
        beq     cs_4
        clra
        rts
cs_1    lda     #1
        rts
cs_2    lda     #2
        rts
cs_3    lda     #3
        rts
cs_4    lda     #4
        rts

* StatDir: A = camera direction -> the cell that way from sx,sy:
* tx2,ty2 = where, A = its CStat
StatDir ldx     #wdx
        ldb     a,x
        addb    sx
        stb     tx2
        ldx     #wdy
        ldb     a,x
        addb    sy
        stb     ty2
        lda     tx2
        jmp     CStat

********************************************************************
* FastFace: step 1 of DoFace for a lit wall (or door) face. The rows
* every column covers (the shortest column's) are one rectangle,
* filled a row at a time with PSHU; each column then adds only its
* own top and bottom slivers and the black ceiling and floor lines,
* written straight to the screen.
********************************************************************
FastFace
        lda     2,x             all of its columns
        sta     ffxs
        ldb     3,x
        decb
        stb     ffxe
        lda     6,x             hmin: its shortest column (HtGen)
        sta     hmin
        cmpa    #2              the middle: rows 64-hmin+1 to
        blo     ff_cl           64+hmin-2, one rectangle
        lsla
        suba    #2
        sta     rh
        lda     #65
        suba    hmin
        sta     ry
        lda     ffxs
        sta     rx
        nega
        adda    ffxe
        inca
        sta     rw
        lda     wcol
        sta     rc
        jsr     FillRect
ff_cl   lda     ffxs
        sta     ccol
ff_lp   ldx     colhp           each column: its slivers
        ldb     ccol
        lda     b,x
        sta     colh
        lda     #64             top: the black line at 64-h,
        suba    colh            then h-hmin rows of wall
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     ccol
        abx
        clr     ,x
        leax    STRIDE,x
        lda     colh
        suba    hmin
        sta     fwcnt
        sta     rcount
        lda     wcol
        jsr     fr_v96
        lda     #63             bottom: h-hmin rows of wall from
        adda    hmin            64+hmin-1, then the black line
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     ccol
        abx
        lda     fwcnt
        sta     rcount
        ldb     #STRIDE
        mul
        leau    d,x
        clr     ,u
        lda     wcol
        jsr     fr_v96
        inc     ccol
        lda     ccol
        cmpa    ffxe
        bls     ff_lp
        jmp     fc_s2

********************************************************************
* VisMark: the map's fog. Your square and the eight round you are
* always seen; ahead, each square of vistab (made by gen3d.py) within
* the light that has a clear line of sight: every square on one of
* its lines is open (floor or an open doorway). Walls block the view.
********************************************************************
VisMark lda     #DATAPG         (vistab is in the view data page)
        sta     $FFA7
        lda     posx            you see your own square
        ldb     posy
        jsr     Seen
        ldb     #7              and the walls and doors all round you
r3_nb   pshs    b               (diagonals too) go on the map, light
        ldx     #nb8x           or not
        lda     b,x
        adda    posx
        ldx     #nb8y
        ldb     b,x
        addb    posy
        pshs    d
        jsr     CStat
        tsta
        puls    d
        beq     r3_nb1
        jsr     Seen
r3_nb1  puls    b
        decb
        bpl     r3_nb
* then the squares ahead that are in line of sight and lit:
        ldd     #vistab         line of sight and in the light
        std     vmp
vm_lp   ldu     vmp
        lda     ,u
        cmpa    #$80
        lbeq    vm_x
        cmpa    light           beyond the light: skip
        bhi     vm_sk
        ldb     1,u             the square itself
        jsr     CellW
        std     vmsq
        jsr     CStat
        cmpa    #4
        beq     vm_op
        tsta
        beq     vm_op
        ldu     vmp             a wall or door: as far as the light;
        lda     ,u              at its edge, only facing a lit square
        cmpa    light           (one nearer, open)
        blo     vm_ln
        deca
        ldb     1,u
        jsr     CellW
        jsr     CStat
        cmpa    #4
        beq     vm_ln
        tsta
        beq     vm_ln
        bra     vm_sk
vm_op   ldu     vmp             open floor: only nearer than the edge
        lda     ,u              of the light
        cmpa    light
        bhs     vm_sk
vm_ln   ldu     vmp             try each line of sight
        lda     2,u
        sta     vmn
        leau    3,u
vm_l1   lda     ,u+             its length
        sta     vmc
        beq     vm_see
vm_l2   lda     ,u              each square it crosses must be open
        ldb     1,u
        pshs    u
        jsr     CellW
        jsr     CStat
        puls    u
        leau    2,u
        cmpa    #4
        beq     vm_l3
        tsta
        bne     vm_bl
vm_l3   dec     vmc
        bne     vm_l2
vm_see  ldd     vmsq            a clear line: it is seen
        jsr     Seen
        bra     vm_sk
vm_bl   dec     vmc             blocked: skip the rest of this line
        beq     vm_bn
        leau    2,u
        bra     vm_bl
vm_bn   dec     vmn             and try the next
        bne     vm_l1
vm_sk   ldu     vmp             next square: skip its lines
        lda     2,u
        sta     vmn
        leau    3,u
vm_s1   lda     ,u+
        lsla
        leau    a,u
        dec     vmn
        bne     vm_s1
        stu     vmp
        lbra    vm_lp
vm_x    jmp     MapBack         (the screen back at $E000)

********************************************************************
* DoFace: face record fptr of cell bwx,bwy
********************************************************************
DoFace  ldx     fptr
        lda     bwx
        sta     sx
        lda     bwy
        sta     sy
        lda     ,x
        anda    #3
        jsr     StatDir
        sta     fkind
        lda     tx2             remember the neighbour
        sta     nwx
        lda     ty2
        sta     nwy
        lda     fkind
        beq     df_no           open: no face
        cmpa    #4
        bne     df_go
        lda     bstat           a doorway is framed only seen from
        cmpa    #4              outside it
        bne     df_go
df_no   rts
df_go   ldx     fptr
        lda     1,x             the face's shade band (bits 4-6)
        lsra
        lsra
        lsra
        lsra
        anda    #7
        cmpa    light           beyond the torch's reach and the one
        bhi     df_no           square of outline past it: dark
        ldy     wcptr
        lda     a,y
        sta     wcol
df_dk
df_dw   ldd     4,x             its column heights
        std     colhp
        lda     2,x
        sta     ccol
        clr     rlen
        tst     wcol            a lit wall or door face: fast path
        beq     fc_lp
        lda     fkind
        cmpa    #4
        lbne    FastFace
* 1) the wall, column by column; columns alike are filled together
fc_lp   jsr     ColH            colh = this column's half height
        lda     wcol
        sta     qcol
        lda     #64             top row
        suba    colh
        sta     qtop
        lda     colh            full height: 2h rows
        lsla
        sta     qhgt
        lda     #1              black lines at ceiling and floor,
        tst     wcol            or dots in the dark
        bne     fc_1
        lda     #2
fc_1    sta     qmode
        lda     fkind           a doorway column: only the wall above
        cmpa    #4              it (h - h/2 rows)
        bne     fc_2
        jsr     InDoor
        beq     fc_2
        lda     colh
        lsra
        nega
        adda    colh
        sta     qhgt
        inc     qmode           top line only
        inc     qmode
fc_2    jsr     RunCol
fc_nx   inc     ccol
        lda     ccol
        ldx     fptr
        cmpa    3,x
        blo     fc_lp
        jsr     Flush

* 2) a door or a doorway's wood, over its columns
fc_s2   lda     fkind
        cmpa    #2
        lblo    fc_cor
        ldx     fptr
        lda     8,x
        sta     ccol
fd_lp   ldx     fptr
        lda     ccol
        cmpa    9,x
        lbhs    fd_end
        ldx     colhp
        lda     a,x
        sta     colh
        tst     wcol            in the dark: only a dotted outline
        bne     fd_lit          (DkDoor, in the data page)
        jsr     DkDoor
        lbra    fd_nx
fd_lit  lda     colh
        lsra
        sta     tmp1
        nega
        adda    #64
        sta     qtop            the door's top: h/2 above the middle
        clr     qmode
        lda     fkind           a closed door: a black line on top
        cmpa    #4
        beq     fd_q
        lda     #3
        sta     qmode
fd_q
        lda     #$EE
        sta     qcol
        jsr     DEdge
        sta     tmp2
        lda     fkind
        cmpa    #4
        beq     fd_dw
        lda     colh            door: down to the floor line, black at
        adda    tmp1            its edges, else wood
        deca
        jsr     min1
        sta     qhgt
        lda     tmp2            edges: a one-pixel black line on the
        beq     fd_run          outer side of the byte
        ldb     #$0E
        cmpa    #1
        beq     fd_e
        ldb     #$E0
fd_e    stb     qcol
        bra     fd_run
fd_dw   lda     colh            doorway: a post at its edges, else
        adda    tmp1            just the lintel
        sta     qhgt
        tst     tmp2
        bne     fd_run
        lda     colh
        lsra
        lsra
        lsra
        jsr     min1
        sta     qhgt
fd_run  jsr     RunCol
fd_nx   inc     ccol
        lbra    fd_lp
fd_end  jsr     Flush
        jsr     DoorBits        window, knob, keyhole (data page)
* 3) corner lines. Left end: unless the wall carries on flat.
fc_cor  ldx     fptr
        lda     ,x
        bita    #4
        beq     cn_r
        lda     1,x
        anda    #3
        jsr     Corner
        clr     cside
        tst     asol
        beq     cn_l1
        tst     bsol
        bne     cn_l1
        tst     wcol            the wall carries on flat: a dotted
        beq     cn_r            seam where the squares meet (lit only)
        ldx     fptr
        lda     2,x
        jsr     Seam
        bra     cn_r
cn_l1   clr     cside
        ldx     fptr
        lda     2,x
        tfr     a,b
        jsr     CLine
cn_r    ldx     fptr            right end: only an outside corner
        lda     ,x              (an inside corner gets its line from
        bita    #8              the other wall's left end)
        beq     cn_x
        lda     1,x
        lsra
        lsra
        anda    #3
        jsr     Corner
        lda     asol
        ora     bsol
        bne     cn_x
        clr     cside           (the line goes on the first pixel past
        ldx     fptr            the face, the same pixel a wall starting
        lda     3,x             there would use: never two side by
        cmpa    #VIEWW          side)
        bhs     cn_x
        tfr     a,b
        decb
        jmp     CLine
cn_x    rts

* InDoor: Z clear if column ccol is in the door's columns
InDoor  ldx     fptr
        lda     ccol
        cmpa    8,x
        blo     id_n
        cmpa    9,x
        bhs     id_n
        lda     #1
        rts
id_n    clra
        rts

* RunCol: column ccol, rows qtop.. (qhgt), colour qcol, lines qmode
* (0 none, 1 black top and bottom, 2 dotted top and bottom, 3 black
* top, 4 dotted top). Joins the run of columns before it when they
* match, else draws that run first.
RunCol  lda     rlen
        beq     rc_new
        adda    rs
        cmpa    ccol
        bne     rc_fl
        ldd     qtop
        cmpd    rtop
        bne     rc_fl
        ldd     qcol
        cmpd    rcolr
        bne     rc_fl
        inc     rlen
        rts
rc_fl   jsr     Flush
rc_new  lda     ccol
        sta     rs
        ldd     qtop
        std     rtop
        ldd     qcol
        std     rcolr
        lda     #1
        sta     rlen
        rts

* Flush: draw the run of columns waiting, if any
Flush   lda     rlen
        lbeq    fl3_x
        lda     rs
        sta     rx
        lda     rlen
        sta     rw
        ldd     rtop
        sta     ry
        stb     rh
        lda     rcolr
        sta     rc
        jsr     FillRect
        lda     rmode
        beq     fl3_d
        ldb     #1
        stb     rh
        clr     rc
        cmpa    #2
        beq     fl3_dt
        cmpa    #4
        beq     fl3_dt
        jsr     FillRect        black lines
        lda     rmode
        cmpa    #1
        bne     fl3_d
        lda     rtop
        adda    rhgt
        deca
        sta     ry
        jsr     FillRect
        bra     fl3_d
fl3_dt  lda     #DASHC          dotted lines
        sta     rc
        jsr     HDash
        lda     rmode
        cmpa    #2
        bne     fl3_d
        lda     rtop
        adda    rhgt
        deca
        sta     ry
        lda     rlen
        sta     rw
        jsr     HDash
fl3_d   clr     rlen
fl3_x   rts

* ColH: A = colh = half height of column ccol (1-64), from the
* face's table (HtGen); X = fptr
ColH    ldx     colhp
        ldb     ccol
        lda     b,x
        sta     colh
        ldx     fptr
        rts

* DEdge: A = 1 if column ccol is the door's left edge, 2 its right
* edge (when in view), else 0
DEdge   ldx     fptr
        ldb     ccol
        cmpb    8,x
        bne     de_1
        lda     ,x
        bita    #$10
        bne     de_y
de_1    incb
        cmpb    9,x
        bne     de_n
        lda     ,x
        bita    #$20
        bne     de_r
de_n    clra
        rts
de_y    lda     #1
        rts
de_r    lda     #2
        rts

* Corner: A = camera direction along the face towards one end.
* bsol = 1 if the cell that way from this cell is rock or a closed
* door; asol = 1 if the cell that way from the neighbour is (or is
* an open doorway, whose frame lies flat with the wall).
Corner  pshs    a
        lda     bwx
        sta     sx
        lda     bwy
        sta     sy
        lda     ,s
        jsr     StatDir
        clrb
        tsta
        beq     co_1
        cmpa    #4
        beq     co_1
        incb
co_1    stb     bsol
        lda     nwx
        sta     sx
        lda     nwy
        sta     sy
        puls    a
        jsr     StatDir
        clrb
        tsta
        beq     co_2
        incb
co_2    stb     asol
        rts

* CLine: corner line in column A, one pixel wide, as tall as column
* B of the face: the left pixel of the byte at a face's left end, and
* of the byte just past its right end (cside 0). Black, or dashed dark grey in the dark.
CLine   sta     rx              B = the column whose height it takes
        ldx     colhp
        lda     b,x
        sta     colh
        ldb     #64
        subb    colh
        stb     ry
        ldb     colh
        lslb
        stb     rh
        lda     ry              X = the top of the line
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     rx
        abx
        lda     #$0F            keep the right pixel, draw the left
        ldb     #$50
        tst     cside
        beq     cl_1
        lda     #$F0            keep the left, draw the right
        ldb     #$05
cl_1    sta     cmask
        stb     cval
        tst     wcol
        beq     cl_dk0
cl_lit  lda     ,x
        anda    cmask
        sta     ,x
        leax    STRIDE,x
        dec     rh
        bne     cl_lit
        rts
cl_dk0  clrb                    dots: 1 row on, 3 off
cl_dk   cmpb    #1
        bhs     cl_d2
        lda     ,x
        anda    cmask
        ora     cval
        sta     ,x
cl_d2   incb
        andb    #3
        leax    STRIDE,x
        dec     rh
        bne     cl_dk
        rts

* Seam: dotted one-pixel line down the left pixel of column A of
* this face (where two squares of a flat wall meet): every other row
Seam    sta     rx
        ldx     colhp
        lda     a,x
        sta     colh
        deca                    (h-1)/2 dots, every 4th row from 65-h
        lsra                    (not over the ceiling and floor lines)
        sta     rh
        beq     se_x
        lda     #65
        suba    colh
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     rx
        abx
se_lp   lda     ,x
        anda    #$0F
        sta     ,x
        leax    STRIDE*4,x
        dec     rh
        bne     se_lp
se_x    rts

********************************************************************
* HtGen: at start-up, work out each face's column half heights from
* its 8.8 first height and step (as ColH once did, every frame) into
* htbuf, and put in its record (bytes 4-7) instead: the table's
* address less its first column, and its shortest column.
********************************************************************
HtGen   ldy     #htbuf
        ldu     #vstand
        bsr     ht_tbl
        ldu     #vhalf
        bsr     ht_tbl
        ldu     #vdiag
ht_tbl  lda     ,u              each cell: u, v, faces, 6 sprite bytes
        cmpa    #$7F
        beq     ht_x
        lda     2,u
        sta     htn
        leau    9,u
ht_f    tst     htn
        beq     ht_tbl
        dec     htn
        sty     htst            this face: its table starts here
        ldd     4,u
        std     hcur
        lda     #64
        sta     hmin
        lda     3,u             its columns
        suba    2,u
        sta     htc
        beq     ht_d
ht_c    ldd     hcur            (hcur + $80) / 256, 1-64
        addd    #$80
        cmpa    #64
        bls     ht_1
        lda     #64
ht_1    tsta
        bne     ht_2
        inca
ht_2    sta     ,y+
        cmpa    hmin
        bhs     ht_3
        sta     hmin
ht_3    ldd     hcur
        addd    6,u
        std     hcur
        dec     htc
        bne     ht_c
ht_d    ldb     2,u             the record: the table less its first
        clra                    column, and the shortest
        std     tmpw
        ldd     htst
        subd    tmpw
        std     4,u
        lda     hmin
        sta     6,u
        clr     7,u
        leau    12,u
        bra     ht_f
ht_x    rts

********************************************************************
* GridGen: at start-up, expand the grids' segments (end points) into
* their dots, every 4 pixels along the longer axis: per segment band,
* squares, count, then floor and ceiling screen offsets per dot (bit
* 15: the right pixel). In the view data page, mapped at $E000 here.
********************************************************************
GridGen ldd     #DATAPG2*256+DATAPG
        sta     $FFA6
        stb     $FFA7
        jsr     HtGen
        ldx     #gsstand
        ldy     #gstand
        bsr     gg_one
        ldx     #gshalf
        ldy     #ghalf
        bsr     gg_one
        ldx     #gsdiag
        ldy     #gdiag
        bsr     gg_one
        jmp     MapBack
gg_one  lda     ,x
        sta     ,y
        cmpa    #$FF
        lbeq    gg_x
        ldd     1,x             the two squares
        std     1,y
        ldd     3,x
        std     3,y
        clr     ggdx            dx, dy: sizes (0-191) and signs
        lda     7,x             (ggdx/ggdy set: going back)
        suba    5,x
        bcc     gg_1
        nega
        inc     ggdx
gg_1    sta     ggax
        clr     ggdy
        ldb     8,x
        subb    6,x
        bcc     gg_2
        negb
        inc     ggdy
gg_2    stb     ggay
        cmpa    ggay            n = the larger size
        bhs     gg_3
        lda     ggay
gg_3    sta     ggn
        lsra                    count = n/4 + 1
        lsra
        inca
        sta     5,y
        sta     ggc
        lda     5,x
        sta     ggx0
        lda     6,x
        sta     ggy0
        pshs    x
        leay    6,y
        clr     ggi
gg_dot  ldb     ggax            x = x0 +- (|dx|*i + n/2) / n
        bsr     gg_st
        tst     ggdx
        beq     gg_4
        negb
gg_4    addb    ggx0
        stb     ggx
        ldb     ggay            y likewise
        bsr     gg_st
        tst     ggdy
        beq     gg_5
        negb
gg_5    addb    ggy0
        stb     ggy
        lda     ggy             floor: y*160 + x/2 (+ $8000: right)
        bsr     gg_off
        std     ,y++
        lda     #127            ceiling: (127-y)*160 + x/2
        suba    ggy
        bsr     gg_off
        std     ,y++
        lda     ggi
        adda    #4
        sta     ggi
        dec     ggc
        bne     gg_dot
        puls    x
        leax    9,x
        lbra    gg_one
gg_x    rts
* gg_st: B = |d| -> B = (|d|*i + n/2) / n (0 if n = 0)
gg_st   lda     ggi
        mul
        std     ggt
        ldb     ggn
        lsrb
        clra
        addd    ggt
        std     ggt
        clr     ggq
        tst     ggn
        beq     gs_x
gs_dv   ldd     ggt             (by repeated subtraction: start-up
        subd    ggz             only; ggz:ggn is n as 16 bits)
        bcs     gs_x
        std     ggt
        inc     ggq
        bra     gs_dv
gs_x    ldb     ggq
        rts
* gg_off: A = row -> D = row*160 + x/2, bit 15 if x is odd
gg_off  ldb     #160
        mul
        std     ggt
        ldb     ggx
        lsrb
        clra
        addd    ggt
        std     ggt
        lda     ggx
        anda    #1
        beq     go_x
        lda     ggt
        ora     #$80
        sta     ggt
go_x    ldd     ggt
        rts

********************************************************************
* DrawGrid: the edges of the squares on the floor, and mirrored on
* the ceiling, as dotted black lines, from list gptr: per segment the
* band it lies in, the two squares it lies between (cells ahead and
* right), the number of dots and their screen offsets (precomputed by
* gen3d.py); only lit parts between squares with open floor.
********************************************************************
DrawGrid jsr     KeyPeek
        ldu     gptr
dg_lp   lda     ,u
        cmpa    #$FF
        beq     dg_x
        ldb     ,u              lit?
        ldx     wcptr
        tst     b,x
        beq     dg_nx
        lda     1,u             and on open floor (either square)?
        ldb     2,u
        jsr     CellW
        jsr     CStat
        tsta
        beq     dg_go
        cmpa    #4
        beq     dg_go
        lda     3,u
        ldb     4,u
        jsr     CellW
        jsr     CStat
        tsta
        beq     dg_go
        cmpa    #4
        bne     dg_nx
dg_go   lda     5,u             the dots: floor and ceiling
        sta     dlcnt
        leau    6,u
dg_dl   ldd     ,u++
        bsr     DDot
        ldd     ,u++
        bsr     DDot
        dec     dlcnt
        bne     dg_dl
        bra     dg_lp
dg_nx   lda     5,u             skip its dots
        ldb     #4
        mul
        addd    #6
        leau    d,u
        bra     dg_lp
dg_x    rts

* DDot: D = screen offset of a dot (bit 15: the right pixel): black
DDot    bmi     dd_r
        addd    fbase
        tfr     d,x
        lda     ,x
        anda    #$0F
        sta     ,x
        rts
dd_r    anda    #$7F
        addd    fbase
        tfr     d,x
        lda     ,x
        anda    #$F0
        sta     ,x
        rts

* DrawFoe: your square has room for a monster on each side (foeo,
* by map direction): the one on the side you face stands just in
* front of you
DrawFoe ldd     vtbl            seen only standing, facing its side
        cmpd    #vstand
        bne     dfo_x
        ldx     #foeo
        ldb     vf
        lda     b,x
        beq     dfo_x
        sta     oitem
        ldx     #sclose
        lda     ,x
        sta     ccx
        ldd     1,x
        std     cbot
        ldd     3,x
        std     cft
        clr     cdark           (your own square is lit while the
        ldx     wcptr           torch burns)
        tst     ,x
        bne     dfo_1
        inc     cdark
dfo_1   inc     monvis
        lda     oitem
        anda    #$0F
        jmp     DrawMon
dfo_x   rts

********************************************************************
* DoSprite: what stands in cell bwx,bwy (record cptr): stairs, key,
* known trap, torch, weapon or a monster. In the dark only the
* gleam of eyes (gold parts) shows.
********************************************************************
DoSprite
        ldu     cptr
        lda     3,u
        cmpa    #$80
        lbeq    qsp_x
        sta     ccx
        ldb     8,u
        cmpb    light           (no further than the walls show)
        lbhi    qsp_x
        ldx     wcptr
        clr     cdark
        tst     b,x
        bne     qsp_1
        inc     cdark
qsp_1
qsp_sn  ldd     4,u             bottom row, cell width
        std     cbot
        ldd     6,u             floor strip
        std     cft
        lda     bwx
        ldb     bwy
        jsr     GetObj
        sta     oitem
        tst     cdark
        bne     qsp_mon
        cmpa    #O_STAIR
        bne     qsp_1b
        ldu     #obstair
        lda     #12
        sta     fihgt
        ldb     #8
        jmp     FloorItem
qsp_1b   cmpa    #O_KEY
        bne     qsp_2
        ldu     #obkey
        lda     #12
        sta     fihgt
        ldb     #4
        jmp     FloorItem
qsp_2    cmpa    #O_KTRAP
        bne     qsp_3
        ldu     #obtrap
        lda     #20
        sta     fihgt
        ldb     #8
        jmp     FloorItem
qsp_3    cmpa    #O_TORCH
        bne     qsp_4
        ldu     #obtorch
        lda     #18
        sta     fihgt
        ldb     #5
        jmp     FloorItem
qsp_4    cmpa    #O_POT
        bne     qsp_4w
        ldu     #obpot
        lda     #24
        sta     fihgt
        ldb     #4
        jmp     FloorItem
qsp_4w   cmpa    #O_WPN
        bne     qsp_mon
        lda     bwx             which weapon (its type is in MHP)
        ldb     bwy
        jsr     CellAddr
        ldb     MHP-MAP,x
        lslb
        ldx     #obwpn
        ldu     b,x
        lda     #12
        sta     fihgt
        ldb     #5
        jmp     FloorItem
obwpn   fdb     obdagr,obswrd,obaxe
qsp_mon lda     oitem
        cmpa    #O_MON
        blo     qsp_x
        anda    #$0F
        cmpa    #WRAITH         a wraith shows only a square away
        bne     qsp_m1
        ldu     cptr
        ldb     1,u
        bpl     qsp_m0
        negb
qsp_m0  addb    ,u
        cmpb    #1
        bhi     qsp_x
qsp_m1  inc     monvis
        jmp     DrawMon
qsp_x    rts

********************************************************************
* DrawMon: monster type A standing in the middle of the cell (cbot,
* cwid, ccx from DoSprite). Its box is kw/16 of a cell wide and kh/4
* of that tall; the shape is drawn in it.
********************************************************************
DrawMon sta     mtyp
        ldx     #mcolor
        lda     a,x
        sta     sprc
        ldx     #montab         kw, kh, shape
        ldb     mtyp
        lslb
        lslb
        abx
        lda     cwid
        ldb     ,x
        mul
        lsra                    D/16
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        tfr     b,a
        jsr     min1
        sta     gw
        ldb     1,x             height = width * kh / 4
        mul
        lsra
        rorb
        lsra
        rorb
        tstb
        bne     dmo_1
        incb
dmo_1   stb     gh
        ldu     2,x
        ldb     gw
        lsrb
        jsr     SetGX
        tst     aframe          idle animation: every other half
        beq     dmo_3           second it crouches a little (feet
        lda     gh              stay on the floor)
        lsra
        lsra
        lsra
        inca
        nega
        adda    gh
        jsr     min1
        sta     gh
dmo_3   lda     cbot            standing on the floor line
        inca
        suba    gh
        bcc     dmo_2
        clra
dmo_2   sta     gy
        bra     DrawShapeV

* FloorItem: shape U, B = width in 16ths of a cell, lying in the
* middle of the cell's floor strip
FloorItem
        lda     cwid
        mul
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        tfr     b,a
        jsr     min1
        sta     gw
        lda     cfh             fihgt/16 of the strip deep, standing
        ldb     fihgt           on the floor 7/8 of the way down it
        mul
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        tfr     b,a
        jsr     min1
        sta     gh
        ldb     gw
        lsrb
        jsr     SetGX
        lda     cfh
        lsra
        lsra
        lsra
        nega
        adda    cfh
        adda    cft
        suba    gh
        sta     gy
        bra     DrawShapeV

* SetGX: gxw = ccx (signed) - B
SetGX   clr     tmpw
        stb     tmpw+1
        ldb     ccx
        sex
        subd    tmpw
        std     gxw
        rts

********************************************************************
* DrawShape: draw shape U scaled into the box gx,gy,gw,gh. A shape
* is a list of rectangles x0,y0,x1,y1 (16ths of the box, stored
* times 16) and a colour; $01 = the monster's colour, $FF ends it.
* In the dark (cdark) only the gold/yellow ($BB) parts are drawn.
* DrawShapeV: the same in the 3D view, with gxw a signed column;
* parts are clipped to the view.
********************************************************************
DrawShape
        clra
        ldb     gx
        std     gxw
        ldd     #160
        std     xlimw
        lda     #255
        sta     ylim
        bra     sh_lp
DrawShapeV
        ldd     #VIEWW
        std     xlimw
        lda     #VIEWH
        sta     ylim
sh_lp   lda     ,u
        cmpa    #$FF
        lbeq    sh_x
        lda     4,u
        cmpa    #$01
        bne     sh_1
        lda     sprc
sh_1    tst     cdark
        beq     sh_2
        cmpa    #$BB
        lbne    sh_nx
sh_2    sta     rc
        lda     gw              x0
        ldb     ,u
        mul
        tfr     a,b
        clra
        addd    gxw
        std     sx0
        lda     gw              width x1 - x0, at least 1
        ldb     2,u
        mul
        tfr     a,b
        clra
        addd    gxw
        subd    sx0
        tstb
        bne     sh_3
        incb
sh_3    std     rwd
        ldd     sx0             clip on the left...
        bpl     sh_4
        addd    rwd
        lble    sh_nx
        std     rwd
        ldd     #0
        std     sx0
sh_4    ldd     sx0             ...and on the right
        cmpd    xlimw
        lbge    sh_nx
        addd    rwd
        subd    xlimw
        ble     sh_5
        std     tmpw
        ldd     rwd
        subd    tmpw
        std     rwd
sh_5    lda     sx0+1
        sta     rx
        lda     rwd+1
        sta     rw
        lda     gh              y0
        ldb     1,u
        mul
        adda    gy
        sta     ry
        cmpa    ylim
        bhs     sh_nx
        lda     gh              y1 - y0
        ldb     3,u
        mul
        adda    gy
        suba    ry
        jsr     min1
        sta     rh
        adda    ry              clip at the bottom
        bcs     sh_6
        cmpa    ylim
        bls     sh_7
sh_6    lda     ylim
        suba    ry
        sta     rh
sh_7    pshs    u
        jsr     FillRect
        puls    u
sh_nx   leau    5,u
        lbra    sh_lp
sh_x    rts

min1    tsta                    A = max(A, 1)
        bne     mn_x
        inca
mn_x    rts
********************************************************************
* Redraw: the 3D view, or the map when map mode is on
********************************************************************
Redraw  tst     mapmode
        bne     rd_map
        jmp     DrawView
rd_map  inc     vframe          the map: first look around, so what
        bne     rd_m1           you pass is seen
        inc     vframe
rd_m1   jsr     SetShade
        lda     posx
        sta     vx
        lda     posy
        sta     vy
        lda     facing
        sta     vf
        jsr     SetWd
        jsr     VisMark
        jsr     DrawMap
        ldu     #mapedge        then frame it
        jmp     DrawRects

********************************************************************
* DrawMap: the whole 24x24 map, top down, in the 3D view area.
* Each cell is 4 bytes x 5 rows (8x5 pixels): the map is the view's
* full width and its top 120 rows; Redraw then frames it. Seen walls
* are dark grey and floors light grey; what is on a floor, and you,
* are little pictures (tools/mapicons.py).
* Seen: A = x, B = y: mark that square seen in this view (SEEN =
* the stamp of the last view it was seen in; 0 = never)
Seen    cmpa    #MAPW
        bhs     se2_x
        cmpb    #MAPW
        bhs     se2_x
        pshs    x
        jsr     CellAddr
        lda     vframe
        sta     SEEN-MAP,x
        puls    x
se2_x   rts

* MapVis: A = object at cx,cy -> what the map may show there: nothing
* on a square never seen; a monster only if it was in your last
* view (else whatever it stands on, if seen)
MapVis  pshs    a
        lda     cx
        ldb     cy
        jsr     CellAddr
        puls    a
        tst     SEEN-MAP,x
        beq     mv_0
        cmpa    #O_MON
        blo     mv_x
        ldb     SEEN-MAP,x
        cmpb    vframe
        bne     mv_u
        pshs    a               seen now: a wraith only if it is a
        anda    #$0F            square from you
        cmpa    #WRAITH
        puls    a
        bne     mv_x
        ldb     cx
        subb    posx
        bpl     mv_1
        negb
mv_1    pshs    b
        ldb     cy
        subb    posy
        bpl     mv_2
        negb
mv_2    addb    ,s+
        cmpb    #1
        bls     mv_x
mv_u    lda     UNDER-MAP,x
mv_x    rts
mv_0    clra
        rts

********************************************************************
DrawMap lda     #DATAPG         the map is drawn by MapPg, in the
        sta     $FFA7           view data page (mapped at $E000; the
        jmp     MapPg           map is in rows 0-127, below it)



********************************************************************
* Page flipping. Two screens: A (pages $30-$33, shown at $60000)
* and B ($34-$37, $68000). "back" is the hidden one; MapBack puts it
* in the screen window at $6000, where everything is drawn.
* Present: at vertical blank show the back screen, then make the
* other one the back and replay the text journal onto it, so the
* panel stays the same on both screens (the log, in the text rows,
* is written into both at once: LogCh).
* The journal records every character printed (char, column, row,
* fg, bg) above the split and every status bar rectangle ($FE +
* x,y,w,h,colour) above it.
********************************************************************
* DkSay: while the disk is used (the split off, the shown screen's
* text rows blanked and its third page in slot 5), what is going on,
* as graphics text below the view (line 144 is in that page)
DKROW   equ     144
DKCOL   equ     (160-20*3)/2
DkSay   ldd     #DKCOL*256+DKROW
        std     tcol
        lda     #11
        clrb
        jsr     SetColors
        ldu     dkmsg
        jmp     PutStr
dkmsg   fdb     s_dsav          what DskOn says (SaveD, LoadD set it)
s_dsav  fcc     " SAVING YOUR GAME..."
        fcb     0
s_dlod  fcc     "LOADING YOUR GAME..."
        fcb     0

Present jsr     KeyPeek         (a key pressed while drawing)
        jsr     MapBack         the rule between the pictures and the
        ldx     #SCREEN+(SPLIT-1)*STRIDE    text: the last graphics
        ldd     #RULEC*256+RULEC    line, the whole width, whatever
pr_ru   std     ,x++            was drawn there (view, map, help)
        cmpx    #SCREEN+SPLIT*STRIDE
        blo     pr_ru
        jsr     WaitVBL
        lda     #$C0            show the back screen: A at $60000,
        tst     back            B at $76000
        beq     pr_1
        lda     #$EC
pr_1    sta     $FF9D
        lda     back            swap
        eora    #1
        sta     back
        jsr     MapBack
        ldx     jptr            replay the journal on the new back
        cmpx    #JBUF
        lbeq    pr_x
        inc     jrep
        ldu     #JBUF
pr_lp   cmpu    jptr
        beq     pr_end
        lda     ,u+
        cmpa    #$FD
        bne     pr_rc
        pshs    u               a panel icon
        ldu     ,u
        jsr     Blit
        puls    u
        leau    2,u
        bra     pr_lp
pr_rc   cmpa    #$FE
        bne     pr_ls
        ldd     ,u++            a status bar rectangle
        std     rx
        ldd     ,u++
        std     rw
        lda     ,u+
        sta     rc
        pshs    u
        jsr     FillRect
        puls    u
        bra     pr_lp
pr_ls   pshs    a               a character
        ldd     ,u++
        sta     tcol
        stb     trow
        ldd     ,u++
        cmpa    fg
        bne     pr_sc
        cmpb    bg
        beq     pr_pc
pr_sc   pshs    u
        jsr     SetColors
        puls    u
pr_pc   puls    a
        pshs    u
        jsr     PutChar
        puls    u
        bra     pr_lp
pr_end  clr     jrep
        ldx     #JBUF
        stx     jptr
pr_x    rts

MapBack lda     back            map the hidden screen at $6000
        bra     mp_0
MapFront
        lda     back            map the shown one
        eora    #1
mp_0    ldx     #scrpg          the screen's first 4 pages at $6000-
        lda     a,x             $DFFF (200 lines: the split's 128 and
        sta     $FFA3           the text rows need only 3, but at
        inca                    start a whole 200 are cleared); $E000:
        sta     $FFA4           the view data page. The 5th page of
        inca                    each screen ($34, $3F up to the
        sta     $FFA5           constant page at $7FE00) is never
        inca                    mapped, drawn or shown: free
        sta     $FFA6
        lda     #DATAPG
        sta     $FFA7
        rts
scrpg   fcb     $30,$3B         first page of screen A, screen B

* WaitVBL: wait for the start of vertical blank
WaitVBL clr     vflag           VIrq sets it (or, with IRQs off,
bl_vbl  tst     vflag           at start, the PIA's flag)
        bne     bl_x
        lda     $FF03
        bpl     bl_vbl
        lda     $FF02
bl_x    rts

* FillRect target: the (hidden) screen; the view is drawn straight
* into it now that the screens are flipped
ToScreen
ToBuffer
        ldd     #SCREEN
        std     fbase
        lda     #STRIDE
        sta     fstride
        rts

* Skirt: after a FillRect, blacken the top and bottom rows of that
* rectangle (where a wall meets the ceiling and the floor).
* Ends: the same in colour rc.
Skirt   clr     rc
Ends    lda     ry
        adda    rh
        deca
        pshs    a               bottom row
        lda     #1
        sta     rh
        jsr     FillRect        top row
        puls    a
        sta     ry
        jmp     FillRect        bottom row

* VDash: dashed vertical line at rx from ry, rh rows long, colour rc
* (2 rows on, 2 rows off). Leaves rh = 2.
VDash   lda     ry
        adda    rh
        sta     vend            first row past the end
        lda     #2
        sta     rh
vd_lp   lda     ry
        adda    #2
        cmpa    vend
        bhi     vd_done         no room for another dash
        jsr     FillRect
        lda     ry
        adda    #4
        sta     ry
        cmpa    vend
        blo     vd_lp
vd_done rts

* HDash: dotted horizontal line at row ry, columns rx..rx+rw-1: a
* dark grey pixel (left half of the byte) in every even byte column,
* so one pixel in 4. Keeps rx, rw.
HDash   lda     ry
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     rx
        abx
        lda     rx
        sta     hx
        adda    rw
        sta     hend
hd_lp   lda     hx
        bita    #1
        bne     hd_nx
        lda     ,x
        anda    #$0F
        ora     #$50
        sta     ,x
hd_nx   leax    1,x
        inc     hx
        lda     hx
        cmpa    hend
        blo     hd_lp
        rts

* HEdges: dotted top and bottom edges of rectangle rx,ry,rw,rh
HEdges  lda     ry
        adda    rh
        deca
        sta     sbot
        lda     rw
        sta     swid
        jsr     HDash           top edge
        lda     sbot
        sta     ry
        lda     swid
        sta     rw
        jmp     HDash           bottom edge

********************************************************************
* FillRect: fill rx,ry (byte column, row), rw bytes x rh rows with
* the colour byte rc (colour n is n*$11), on the current target
* (fbase/fstride, see ToScreen/ToBuffer). rw and rh must be >= 1.
* Stores two bytes at a time.
********************************************************************
FillRect
        tst     jfill           status bar graphics are journaled
        beq     fr_go           so both screens get them
        tst     jrep            (not below the split: hidden for now)
        bne     fr_go
        lda     ry
        cmpa    #SPLIT
        bhs     fr_go
        ldx     jptr            (room for the whole entry: the journal
        cmpx    #JEND-6         ends where LOW2's code starts)
        bhi     fr_go
        lda     #$FE
        sta     ,x+
        ldd     rx
        std     ,x++
        ldd     rw
        std     ,x++
        lda     rc
        sta     ,x+
        stx     jptr
fr_go   lda     ry
        ldb     fstride
        mul                     D = row * stride
        addd    fbase
        tfr     d,x
        ldb     rx
        abx
        lda     rh
        sta     rcount
        lda     rw              one byte wide (wall columns)
        cmpa    #1
        bne     fr_wide
        lda     rc
        ldb     fstride
        cmpb    #STRIDE
        beq     fr_v96          on the screen: unrolled
fr_v    sta     ,x
        abx
        dec     rcount
        bne     fr_v
        rts
fr_wide cmpa    #12             12 or more: stack-blast
        lbhs    fr_fast
        ldb     fstride         2-11 on the screen: a PSHU kernel
        cmpb    #STRIDE         for that width, row by row
        lbeq    fr_mid
        bra     fr_row
fr_row  pshs    x
        lda     rw
        lsra                    A = words, carry = odd byte
        sta     wcount
        lda     rc              (loads leave carry alone)
        ldb     rc
        bcc     fr_w
        stb     ,x+             odd byte first
fr_w    tst     wcount
        beq     fr_next
fr_wl   std     ,x++
        dec     wcount
        bne     fr_wl
fr_next puls    x
        ldb     fstride
        abx                     on to the next row
        dec     rcount
        bne     fr_row
        rts

* --- column in the view buffer: 16 rows per pass, unrolled ---------
* vtab[r] enters the store sequence so exactly r rows are written.
fr_v96  pshs    u
vb_lp   ldb     rcount
        cmpb    #16
        blo     vb_rem
        jsr     v16             16 rows (A = colour)
        leax    16*STRIDE,x
        ldb     rcount
        subb    #16
        stb     rcount
        bne     vb_lp
        puls    u,pc
vb_rem  lslb
        ldu     #vtab
        ldu     b,u
        jsr     ,u
        puls    u,pc
v16     sta     15*STRIDE,x
v15     sta     14*STRIDE,x
v14     sta     13*STRIDE,x
v13     sta     12*STRIDE,x
v12     sta     11*STRIDE,x
v11     sta     10*STRIDE,x
v10     sta     9*STRIDE,x
v9      sta     8*STRIDE,x
v8      sta     7*STRIDE,x
v7      sta     6*STRIDE,x
v6      sta     5*STRIDE,x
v5      sta     4*STRIDE,x
v4      sta     3*STRIDE,x
v3      sta     2*STRIDE,x
v2      sta     STRIDE,x
v1      sta     ,x
v0      rts
vtab    fdb     v0,v1,v2,v3,v4,v5,v6,v7
        fdb     v8,v9,v10,v11,v12,v13,v14,v15


* --- 2-11 bytes wide on the screen: per row, PSHU the width from
* the row's end, then step U on to the next row's end ---------------
fr_mid  tst     rh              (no rows: nothing)
        beq     fm_x
        pshs    u
        ldb     rw
        leau    b,x             U = end of the first row
        lda     rh
        sta     rcount
        ldx     #kwtab-4        kernel for this width
        lslb
        ldx     b,x
        pshs    x               "jump" by RTS, with D = X = Y = colour
        lda     rc
        tfr     a,b
        tfr     d,x
        tfr     d,y
        rts
fm_x    rts
kwtab   fdb     kw2,kw3,kw4,kw5,kw6,kw7,kw8,kw9,kw10,kw11
kw2     pshu    d
        leau    STRIDE+2,u
        dec     rcount
        bne     kw2
        puls    u,pc
kw3     pshu    d
        sta     -1,u
        leau    -1,u
        leau    STRIDE+3,u
        dec     rcount
        bne     kw3
        puls    u,pc
kw4     pshu    d,x
        leau    STRIDE+4,u
        dec     rcount
        bne     kw4
        puls    u,pc
kw5     pshu    d,x
        sta     -1,u
        leau    -1,u
        leau    STRIDE+5,u
        dec     rcount
        bne     kw5
        puls    u,pc
kw6     pshu    d,x,y
        leau    STRIDE+6,u
        dec     rcount
        bne     kw6
        puls    u,pc
kw7     pshu    d,x,y
        sta     -1,u
        leau    -1,u
        leau    STRIDE+7,u
        dec     rcount
        bne     kw7
        puls    u,pc
kw8     pshu    d,x,y
        pshu    d
        leau    STRIDE+8,u
        dec     rcount
        bne     kw8
        puls    u,pc
kw9     pshu    d,x,y
        pshu    d
        sta     -1,u
        leau    -1,u
        leau    STRIDE+9,u
        dec     rcount
        bne     kw9
        puls    u,pc
kw10    pshu    d,x,y
        pshu    d,x
        leau    STRIDE+10,u
        dec     rcount
        bne     kw10
        puls    u,pc
kw11    pshu    d,x,y
        pshu    d,x
        sta     -1,u
        leau    -1,u
        leau    STRIDE+11,u
        dec     rcount
        bne     kw11
        puls    u,pc

* --- wide rows: PSHU 6 bytes at a time ------------------------------
* Per row: the rw mod 6 odd bytes at the start, then U = row end and
* a jump into an unrolled run of PSHU D,X,Y for the rest.
fr_fast pshs    u
        lda     rw              B = rw / 6, A = rw mod 6
        clrb
ff_div  cmpa    #6
        blo     ff_d1
        suba    #6
        incb
        bra     ff_div
ff_d1   ldy     #remreg         the odd bytes: one PSHU at the end of
        lda     a,y             each row (patched into the code below,
        sta     fr_rop+1        which is in RAM, as are the row step
        lslb                    and the entry)
        negb
        ldu     #pu_end
        leau    b,u
        stu     fr_jmp+1
        ldb     rw
        clra
        addd    #STRIDE
        std     fr_lea+2
        clra                    U = the end of the first row
        ldb     rw
        leau    d,x
        lda     rc              D = X = Y = the colour
        tfr     a,b
        tfr     d,x
        tfr     d,y
        bra     fr_jmp
pu_seq  pshu    d,x,y           27 x 6 = 162 bytes, enough for 160
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
pu_end
fr_rop  pshu    a               (patched: the odd bytes' registers)
fr_lea  leau    $1234,u         (patched: on to the next row's end)
        dec     rcount
        beq     fr_dn
fr_jmp  jmp     pu_end          (patched: this width's entry)
fr_dn   puls    u,pc
remreg  fcb     $00,$04,$06,$12,$16,$34   PSHU masks for 0-5 bytes

********************************************************************
* DrawRects: U -> list of x,y,w,h,colour entries ending with $FF
********************************************************************
* SplitOn / SplitOff: the split on, or off (the 225-line screen,
* before the disk is used: no FIRQs then). Each waits for two VBORDs
* (interrupts on); SplitOn puts the 200 lines in first, so that the
* VBORD the split is timed from comes at line 200.
SplitOn pshs    d,x
        ldx     #GFXSPL
        stx     vmode
        jsr     Vbl2
        ldx     #FirqS
        stx     splv
        lda     #1
        sta     spon
        puls    d,x,pc
SplitOff
        pshs    d,x
        clr     spon
        ldx     #FirqZ
        stx     splv
        ldx     #GFXFUL
        stx     vmode
        jsr     Vbl2
        puls    d,x,pc
Vbl2    lda     vbcnt
        adda    #2
vb_w    cmpa    vbcnt
        bne     vb_w
        rts

* Blit: U -> a panel icon (x in bytes, y, rows, then the address of
* its bytes, 6 a row: tools/panelicons.py; two icons can share them), drawn on the back screen at $6000; journalled
* in 3 bytes ($FD and U) when jfill is on, so the other screen gets it
* at Present. Keeps Y and U.
Blit    pshs    y,u
        tst     jfill
        beq     bl_go
        tst     jrep
        bne     bl_go
        ldx     jptr            (room for the whole entry)
        cmpx    #JEND-3
        bhi     bl_go
        lda     #$FD
        sta     ,x+
        stu     ,x++
        stx     jptr
bl_go   ldb     1,u             X = the icon's place
        lda     #STRIDE
        mul
        addd    #SCREEN
        tfr     d,x
        ldb     ,u
        abx
        lda     2,u             rows
        ldu     3,u
bl_lp   ldy     ,u++
        sty     ,x
        ldy     ,u++
        sty     2,x
        ldy     ,u++
        sty     4,x
        leax    STRIDE,x
        deca
        bne     bl_lp
        puls    y,u,pc

DrawRects
dr_lp   lda     ,u
        cmpa    #$FF
        beq     dr_done
        ldx     #rx
        ldb     #5
dr_cp   lda     ,u+
        sta     ,x+
        decb
        bne     dr_cp
        lda     rc              colour $01 means "sprc"
        cmpa    #$01
        bne     dr_d
        lda     sprc
        sta     rc
dr_d    cmpa    #$02            colour $02: dithered, black and dark
        bne     dr_f            grey in a checkerboard
        pshs    u
        jsr     Dither
        puls    u
        bra     dr_lp
dr_f    pshs    u
        jsr     FillRect
        puls    u
        bra     dr_lp
dr_done rts

* Dither: fill rx,ry,rw,rh with a black / dark grey checkerboard (a
* grey darker than any in the palette), a row at a time
Dither  lda     rh
        sta     dcnt
        lda     #1
        sta     rh
di3_lp  lda     #$05            pixels black, grey on even rows,
        ldb     ry              grey, black on odd ones
        bitb    #1
        beq     di3_1
        lda     #$50
di3_1   sta     rc
        jsr     FillRect
        inc     ry
        dec     dcnt
        bne     di3_lp
        rts

********************************************************************
* Text. Characters are 5x8 (the GIME's text shapes) in 6x8 cells (3 bytes wide).
*   tcol = byte column (0-157), trow = pixel row (any); PutChar
*   moves tcol on by 3
* SetColors: A = foreground, B = background (0-15)
* PutChar:   A = ASCII character, drawn at tcol/trow
* PutStr:    U -> zero-terminated string; advances tcol
* PrintAt:   jsr PrintAt / fcb col,row,fg,bg / fcc "text" / fcb 0
* PutNum2:   A = 0-99, printed as two digits
********************************************************************
SetColors
        cmpd    fg              the same colours as last time: the
        bne     sc_new          tables are already right
        tst     scok
        bne     sc_same
sc_new  sta     fg
        stb     bg
        inc     scok
        lda     bg              00: bg bg
        bsr     sc_hi
        ora     bg
        sta     ctab
        lda     bg              01: bg fg
        bsr     sc_hi
        ora     fg
        sta     ctab+1
        lda     fg              10: fg bg
        bsr     sc_hi
        ora     bg
        sta     ctab+2
        lda     fg              11: fg fg
        bsr     sc_hi
        ora     fg
        sta     ctab+3
        ldx     #ctab           ntab[n] = 2 screen bytes for the
        ldy     #ntab           4 pixels of font nibble n
        clra
sc_lp   pshs    a
        lsra
        lsra
        ldb     a,x
        stb     ,y+
        lda     ,s
        anda    #3
        ldb     a,x
        stb     ,y+
        puls    a
        inca
        cmpa    #16
        bne     sc_lp
sc_same rts
sc_hi   lsla
        lsla
        lsla
        lsla
        rts

PutChar ldb     trow            the log, AHEAD and the status rows:
        cmpb    #AHROW          into the text rows
        lbhs    TxtCh
        tst     jrep            journal it (not while replaying,
        bne     pc_0            nor below the split, hidden for now)
        ldb     trow
        cmpb    #SPLIT
        bhs     pc_0
        ldx     jptr            (room for the whole entry)
        cmpx    #JEND-5
        bhi     pc_0
        sta     ,x+
        ldb     tcol
        stb     ,x+
        ldb     trow
        stb     ,x+
        ldb     fg
        stb     ,x+
        ldb     bg
        stb     ,x+
        stx     jptr
pc_0    cmpa    #$61            fold lower case to upper case
        blo     pc_1
        cmpa    #$7A
        bhi     pc_1
        suba    #$20
pc_1    suba    #$20            font starts at space
        cmpa    #$40
        blo     pc_2
        clra                    anything else prints as a space
pc_2    ldb     #16
        mul                     D = glyph * 16 (the split font)
        addd    #FONT2
        tfr     d,u
        lda     trow            X = screen address of the cell
        ldb     #STRIDE
        mul
        addd    #SCREEN
        tfr     d,x
        ldb     tcol            (tcol: the byte column)
        abx
        ldy     #ntab           each font row: 4 pixels (2 bytes)
*                               from ntab, then 2 (1 byte) from ctab
        ldb     ,u+
        ldd     b,y
        std     ,x
        ldb     ,u+
        lda     b,y
        sta     2,x
        ldb     ,u+
        ldd     b,y
        std     160,x
        ldb     ,u+
        lda     b,y
        sta     162,x
        ldb     ,u+
        ldd     b,y
        std     320,x
        ldb     ,u+
        lda     b,y
        sta     322,x
        ldb     ,u+
        ldd     b,y
        std     480,x
        ldb     ,u+
        lda     b,y
        sta     482,x
        ldb     ,u+
        ldd     b,y
        std     640,x
        ldb     ,u+
        lda     b,y
        sta     642,x
        ldb     ,u+
        ldd     b,y
        std     800,x
        ldb     ,u+
        lda     b,y
        sta     802,x
        ldb     ,u+
        ldd     b,y
        std     960,x
        ldb     ,u+
        lda     b,y
        sta     962,x
        ldb     ,u+
        ldd     b,y
        std     1120,x
        ldb     ,u+
        lda     b,y
        sta     1122,x
        lda     tcol            on to the next cell
        adda    #3
        sta     tcol
        rts

PutStr  lda     ,u+
        beq     ps_done
        pshs    u
        jsr     PutChar
        puls    u
        bra     PutStr
ps_done rts

PrintAt puls    u               U -> inline data after the jsr
        lda     ,u+
        sta     tcol
        lda     ,u+
        sta     trow
        ldd     ,u++
        jsr     SetColors
        jsr     PutStr
        jmp     ,u              continue after the string

PutNum  cmpa    #10             A = 0-99, no leading zero
        bhs     PutNum2
        adda    #$30
        jmp     PutChar

PutNum2 clrb                    B = tens
pn_lp   cmpa    #10
        blo     pn_1
        suba    #10
        incb
        bra     pn_lp
pn_1    pshs    a
        tfr     b,a
        adda    #$30
        jsr     PutChar
        puls    a
        adda    #$30
        jmp     PutChar

********************************************************************
* LogLine: A = colour (10-15), X -> zero-terminated message.
* Scrolls the log (text rows 0-7, below the split) up a line and
* prints at the bottom. LogStart + LogPut (+ PutNum) build a line
* from pieces: PutChar sends trow LOGBOT to the text rows (LogCh).
********************************************************************
LogLine pshs    x
        bsr     LogStart
        puls    x
LogPut  jsr     SndMsg          (a message may have a sound)
        tfr     x,u             X -> more text for the same line
        jmp     PutStr

* LogStart: A = colour (10-15, the text's foregrounds); scroll the log
* and start a new bottom line
LogStart
        pshs    a
        jsr     LogScroll
        clr     tcol            (column 0: in line with the view)
        lda     #LOGBOT
        sta     trow
        puls    a
        clrb
        jmp     SetColors

* TxPgs: the text rows' pages for slot 5: A the shown screen's, B
* the hidden one's. Writing the shown one first leaves slot 5 as
* MapBack has it. (The MMU is never read back: bits 6-7 of a read
* aren't the register's, and with more than 512K they pick the bank.)
TxPgs   lda     #TXTPGB
        ldb     #TXTPGA
        tst     back
        beq     tp_x
        exg     a,b
tp_x    rts

* TxtStr: X -> text (0 ends), U -> where in the text rows (TXTA +
* row x 80 + column x 2), in colour tattr: into both screens' rows.
* Keeps X, U
TxtStr  pshs    x,u
        bsr     TxPgs
        pshs    b
        bsr     tx_one
        puls    a
        ldx     ,s
        ldu     2,s
        bsr     tx_one
        puls    x,u,pc
tx_one  sta     $FFA5
        ldb     tattr
tx_lp   lda     ,x+
        beq     tx_x
        std     ,u++
        bra     tx_lp
tx_x    rts
tattr   fcb     $10             the text's colour: palette 10 (white)
*                               on 0 (black)

* TxtCh: PutChar's text rows: A at column tcol of the row trow names
* (LOGBOT the log's bottom line, AHROW, STROW), in colour fg (10-15:
* attribute bits 5-3, on palette 0), in both screens' text rows (slot
* 5 holds each in turn); on a column. Keeps all
TxtCh   pshs    d,x
        ldb     tcol
        cmpb    #80
        bhs     lc_x
        ldb     trow            the row's address
        eorb    #$FF
        ldx     #trtab
        lda     b,x
        ldb     #160
        mul
        addd    #TXTA
        tfr     d,x
        ldb     tcol
        lslb
        abx
        lda     fg              the attribute
        suba    #8
        lsla
        lsla
        lsla
        anda    #$38
        ldb     trow            AHEAD and the status rows ($FC-$FE;
        cmpb    #AHROW          not the log's $FF): on dark grey
        blo     lc_a
        cmpb    #LOGBOT
        beq     lc_a
        ora     #TBGST
lc_a    sta     tatt
        bsr     TxPgs
        sta     $FFA5           the shown screen's
        pshs    b
        lda     1,s
        ldb     tatt
        std     ,x
        puls    b               then the hidden one's (as MapBack)
        stb     $FFA5
        lda     ,s
        ldb     tatt
        std     ,x
        inc     tcol
        lda     trow
        inca
        bne     lc_x
        ldb     tcol
        stb     loglen+LOGN-1
lc_x    puls    d,x,pc
trtab   fcb     LOGN-1,8,7      text rows of LOGBOT, STROW, AHROW
tatt    fcb     0
tcatt   fcb     0

* TxtClr: text row A blank, in both screens (keeps none); rows 7-8
* (AHEAD, status) on dark grey
TBGST   equ     5               their background: palette 5, dark grey
TxtClr  clr     tcatt
        cmpa    #LOGN
        blo     tc_0
        ldb     #TBGST
        stb     tcatt
tc_0    ldb     #160
        mul
        addd    #TXTA
        tfr     d,x
        jsr     TxPgs           (keeps X)
        bsr     tc_one          the shown screen's, then the hidden
        tfr     b,a             one's (slot 5 left as MapBack has it)
tc_one  sta     $FFA5
        pshs    x,b
        leau    160,x
        pshs    u
        lda     #$20            spaces, black (or dark grey) behind
        ldb     tcatt
tc_lp   std     ,x++
        cmpx    ,s
        blo     tc_lp
        leas    2,s
        puls    x,b,pc

* LogScroll: the log's rows up one in both screens, each row taking
* the next as wide as the longer of the two (lsq, 4 characters a
* step), and the bottom row cleared
LogScroll
        jsr     TxPgs           the shown screen's, then the hidden
        pshs    b               one's (slot 5 left as MapBack has it)
        bsr     lsc_one
        puls    a
        bsr     lsc_one
        ldx     #loglen         the lengths move up too
lsc_l   lda     1,x
        sta     ,x+
        cmpx    #loglen+LOGN-1
        blo     lsc_l
        clr     ,x
        rts
lsc_one sta     $FFA5
        clr     li
lsc_r   ldx     #loglen
        ldb     li
        abx
        lda     ,x
        cmpa    1,x
        bhs     lsc_1
        lda     1,x
lsc_1   tsta
        beq     lsc_n
        adda    #3              characters -> steps of 4
        lsra
        lsra
        sta     lpairs
        lda     li              the row's address
        ldb     #160
        mul
        addd    #TXTA
        tfr     d,x
        leau    160,x           the next row
lsc_cp  pulu    d,y             4 characters a pass
        std     ,x
        sty     2,x
        pulu    d,y
        std     4,x
        sty     6,x
        leax    8,x
        dec     lpairs
        bne     lsc_cp
lsc_n   inc     li
        lda     li
        cmpa    #LOGN-1
        blo     lsc_r
        ldb     loglen+LOGN-1   the bottom row: spaces
        beq     lsc_x
        ldx     #TXTA+(LOGN-1)*160
        lda     #$20
        pshs    b
        clrb
lsc_c   std     ,x++
        dec     ,s
        bne     lsc_c
        leas    1,s
lsc_x   rts

********************************************************************
* Status bar (rows 193-224, the extra lines of the 225-line mode).
* Top: heart, HP bar, HP; monsters left, locked doors left and
* traps found, each with an icon. Bottom: an icon and words for the
* first thing straight ahead and how far away it is.
* Each half is redrawn only when its values change; its rectangles
* and characters are journaled so both screens get them.
********************************************************************
DrawStatus jsr     KeyPeek
        inc     jfill
        lda     facing          --- the compass, bottom right
        cmpa    ocomp
        beq     st_top
        sta     ocomp
        lsla                    (in eighths of a turn)
        jsr     Compass
st_top  lda     hp              --- health, only when it changed
        cmpa    osg1
        lbeq    st_tch
        ldb     osg1
        sta     osg1
        clr     cdark           (the view may have left it set: the
*                               icons would lose all but their gold)
        cmpb    #$FF            first time (or the panel redrawn):
        bne     st_h1           the row, its frame and the heart
        ldu     #pnlhp
        jsr     DrawRects
        ldu     #pi_hrt
        jsr     Blit
st_h1   ldu     #pnlhpi         the bar's inside, then the bar: one
        jsr     DrawRects       byte per hit point
        lda     #107
        sta     rx
        lda     #24
        sta     ry
        lda     hp
        jsr     min1
        sta     rw
        lda     #6
        sta     rh
        ldb     #$CC            green over half, yellow over a
        lda     hp              quarter, red below
        lsla
        cmpa    #MAXHP
        bhi     st_b1
        ldb     #$BB
        lsla
        cmpa    #MAXHP
        bhi     st_b1
        ldb     #$DD
st_b1   stb     rc
        tst     hp
        beq     st_b2
        jsr     FillRect
st_b2   jsr     st_col          "nn/30" right of it
        ldd     #140*256+23
        std     tcol
        lda     hp
        jsr     PutNum2
        ldu     #s_max
        jsr     PutStr
st_tch  lda     fuel            --- the torch, only when it changed
        cmpa    osg1+2
        lbeq    st_bot
        ldb     osg1+2
        sta     osg1+2
        clr     cdark
        cmpb    #$FF            first time: the row and its frame
        bne     st_t0
        ldu     #pnltc
        jsr     DrawRects
        bra     st_ti
st_t0   tstb                    the icon only when the torch goes
        beq     st_ti           out or is lit again
        tsta
        bne     st_tb
st_ti   ldu     #pnltci
        jsr     DrawRects
        ldu     #pi_trc         lit or burnt out
        tst     fuel
        bne     st_t1
        ldu     #pi_tr0
st_t1   jsr     Blit
st_tb   ldu     #pnltcb         the bar's inside, then the bar: 30
        jsr     DrawRects       bytes for a fresh torch (99)
        lda     #107
        sta     rx
        lda     #38
        sta     ry
        lda     #6
        sta     rh
        lda     fuel
        ldb     #76             x 76/256, rounded up, so any fuel
        mul                     left shows
        addd    #255
        sta     rw
        beq     st_t2
        lda     #$BB
        ldb     fuel
        cmpb    #20
        bhi     st_t3
        lda     #$DD
st_t3   sta     rc
        jsr     FillRect
st_t2   jsr     st_col          "nn%" right of it, as the HP
        ldd     #140*256+37
        std     tcol
        lda     fuel
        jsr     PutNum2
        lda     #'%
        jsr     PutChar
        bra     st_bot
st_col  lda     #10             the figures: white on the panel
        ldb     #8
        jmp     SetColors
st_bot  jsr     Look            --- bottom half: what is ahead
        ldd     akind
        std     sg2
        ldd     amon
        std     sg2+2
        ldx     #sg2
        ldu     #osg2
        jsr     SigChg
        lbeq    st_x
        ldu     #stclr2
        jsr     DrawRects
        lda     #7              (and the words' row)
        jsr     TxtClr
        ldd     #100*256+76     the icon, left of the compass
        std     gx
        ldd     #6*256+12
        std     gw
        lda     akind
        cmpa    #2
        bne     st_i1
        ldx     #mcolor         a monster: its own shape and colour
        ldb     amon
        lda     b,x
        sta     sprc
        ldx     #micon          (its small icon: the full shapes
        lslb                    are in the view data page)
        ldu     b,x
        bra     st_i2
st_i1   cmpa    #10             a weapon: its own icon
        bne     st_i1b
        ldx     #wshape
        lda     amon
        lsla
        ldu     a,x
        bra     st_i2
st_i1b  ldx     #iconptr
        lsla
        ldu     a,x
        beq     st_i3
st_i2   jsr     DrawShape
st_i3   clra                    the words: text row 7
        ldb     #AHROW
        std     tcol
        lda     #15
        clrb
        jsr     SetColors
        ldu     #s_ahead
        jsr     PutStr
        lda     #10
        clrb
        jsr     SetColors
        lda     akind
        cmpa    #2
        bne     st_w1
        ldx     #mnames         monster: name and hit points
        lda     amon
        lsla
        ldu     a,x
        jsr     PutStr
        inc     tcol            (a space)
        lda     ahp
        jsr     PutNum
        ldu     #s_hp
        jsr     PutStr
        bra     st_w2
st_w1   cmpa    #10             a weapon: "A " and its name
        bne     st_w1b
        ldu     #s_a
        jsr     PutStr
        ldx     #wnames
        lda     amon
        lsla
        ldu     a,x
        jsr     PutStr
        bra     st_w2
st_w1b  ldx     #aheadw
        lsla
        ldu     a,x
        jsr     PutStr
        lda     akind           (no distance for an open passage or
        beq     st_x            darkness)
        cmpa    #11
        beq     st_x
st_w2   lda     #11             ", n AWAY"
        clrb
        jsr     SetColors
        ldu     #s_comma
        jsr     PutStr
        lda     adist
        jsr     PutNum
        ldu     #s_away
        jsr     PutStr
st_x    clr     jfill
        rts

* SigChg: compare the 4 bytes at X with the copy at U; copy them
* over and return Z clear if any changed
SigChg  clr     mt
        ldb     #4
sc_lq   lda     ,x+
        cmpa    ,u
        beq     sc_1
        inc     mt
sc_1    sta     ,u+
        decb
        bne     sc_lq
        tst     mt
        rts

* Look: the first thing straight ahead (up to 6 squares): akind =
* 0 passage, 1 wall, 2 monster (amon = type, ahp = its HP), 3 door,
* 4 locked door, 5 open door, 6 stairs, 7 key, 8 trap, 9 torch,
* 10 weapon, 11 darkness (past what the torch shows: lit squares and
* one of outline); adist
Look    lda     posx
        sta     cx
        lda     posy
        sta     cy
        clr     adist
        clr     akind
        clr     amon
        clr     ahp
lk_lp   lda     facing
        jsr     Step
        inc     adist
        lda     adist           past the torch's reach and the square
        cmpa    light           of outline beyond it: only darkness
        bls     lk_0
        lda     #11
        sta     akind
        rts
lk_0
        lda     cx
        ldb     cy
        jsr     GetCell
        tsta
        beq     lk_1
        lda     #1
        sta     akind
        rts
lk_1    lda     cx
        ldb     cy
        jsr     GetObj
        cmpa    #O_MON
        blo     lk_2
        anda    #$0F
        cmpa    #WRAITH         (a wraith further off goes unseen)
        bne     lk_m
        ldb     adist
        cmpb    #1
        bhi     lk_nx
lk_m    sta     amon
        lda     #2
        sta     akind
        lda     cx
        ldb     cy
        jsr     CellAddr
        lda     MHP-MAP,x
        sta     ahp
        rts
lk_2    cmpa    #O_WPN          a weapon: its type in amon
        bne     lk_3
        lda     cx
        ldb     cy
        jsr     CellAddr
        lda     MHP-MAP,x
        sta     amon
        lda     #10
        sta     akind
        rts
lk_3    ldx     #lkmap
        ldb     a,x
        beq     lk_nx
        stb     akind
        rts
lk_nx   lda     adist
        cmpa    #6
        lblo    lk_lp
        rts

lkmap   fcb     0,6,0,8,3,4,7,5,9,0,0,12  object code -> akind
iconptr fdb     0,shwall,0,shdoor,shlockd,shopen,shstair,shkey,shtrap
        fdb     shtorch,0,0     (10: a weapon, 11: darkness)
        fdb     obpot
aheadw  fdb     s_pass,s_wall,0,s_door,s_lock,s_open,s_stair,s_key,s_trap
        fdb     s_torch,0,s_dark,s_pot
pnlhp   fcb     97,20,62,13,$88     the health row, in the panel
        fcb     106,23,32,8,$55     its bar's frame
        fcb     $FF
pnlhpi  fcb     107,24,30,6,$00     the bar's inside
        fcb     $FF
pnltc   fcb     97,33,62,15,$88     the torch row
        fcb     106,37,32,8,$55     its bar's frame, the same size
        fcb     $FF
pnltci  fcb     98,34,6,14,$88      the torch icon's place
        fcb     $FF
pnltcb  fcb     107,38,30,6,$00     the bar's inside
        fcb     $FF
* Compass: A = heading in eighths of a turn (0 N, 1 NE, 2 E ...).
* A compass rose in the panel, right: N, E, S, W round a
* cross, with small marks between them; the arm you head along is
* yellow, and its letter too.
Compass sta     chead           (A: your way in eighths of a turn)
        ldu     #crose          the rose: four long arms, the north
        jsr     DrawRects       tipped red, and four diagonals
        ldx     #carm           then your way's arm in yellow
        lda     chead
        lsla
        ldu     a,x
        jmp     DrawRects
crose   fcb     139,98,21,30,$00   clear
        fcb     151,100,1,12,$55    N arm
        fcb     150,108,1,4,$05     (wider near the hub)
        fcb     152,108,1,4,$50
        fcb     151,114,1,12,$55    S arm
        fcb     150,114,1,4,$05
        fcb     152,114,1,4,$50
        fcb     152,112,7,2,$55     E arm
        fcb     144,112,7,2,$55     W arm
        fcb     153,109,1,2,$55     NE
        fcb     154,107,1,2,$55
        fcb     155,105,1,2,$55
        fcb     153,115,1,2,$55     SE
        fcb     154,117,1,2,$55
        fcb     155,119,1,2,$55
        fcb     149,115,1,2,$55     SW
        fcb     148,117,1,2,$55
        fcb     147,119,1,2,$55
        fcb     149,109,1,2,$55     NW
        fcb     148,107,1,2,$55
        fcb     147,105,1,2,$55
        fcb     151,100,1,3,$DD     north's tip, red
        fcb     151,112,1,2,$AA     hub
        fcb     $FF
carm    fdb     ca_n,ca_ne,ca_e,ca_se,ca_s,ca_sw,ca_w,ca_nw
ca_n    fcb     151,103,1,9,$BB
        fcb     $FF
ca_e    fcb     152,112,7,2,$BB
        fcb     $FF
ca_s    fcb     151,114,1,12,$BB
        fcb     $FF
ca_w    fcb     144,112,7,2,$BB
        fcb     $FF
ca_ne   fcb     153,109,1,2,$BB
        fcb     154,107,1,2,$BB
        fcb     155,105,1,2,$BB
        fcb     $FF
ca_se   fcb     153,115,1,2,$BB
        fcb     154,117,1,2,$BB
        fcb     155,119,1,2,$BB
        fcb     $FF
ca_sw   fcb     149,115,1,2,$BB
        fcb     148,117,1,2,$BB
        fcb     147,119,1,2,$BB
        fcb     $FF
ca_nw   fcb     149,109,1,2,$BB
        fcb     148,107,1,2,$BB
        fcb     147,105,1,2,$BB
        fcb     $FF
stclr2  fcb     99,75,8,14,$88      the AHEAD icon
        fcb     $FF

********************************************************************
* Info panel
********************************************************************
DrawStatic
        lda     #8              the status row: blank, then its
        jsr     TxtClr          words
        ldu     #labels         labels for the values DrawInfo shows
ds_lp   lda     ,u+
        cmpa    #$FF
        beq     ds_x
        sta     tcol
        ldd     ,u++            row, colour
        sta     trow
        tfr     b,a
        ldb     #8
        pshs    u
        jsr     SetColors
        puls    u
        jsr     PutStr
        bra     ds_lp
ds_x    rts

********************************************************************
* DrawInfo: print the panel values that changed since last time
* (each has a shadow copy), so a move usually prints a few digits.
* infotab: value, shadow, column, row, colour, kind
*   kind 0 = two digits, 1 = one digit
********************************************************************
DrawInfo jsr     DPmap           (DrawInfoD: in the view data page)
        jsr     DrawInfoD
        jmp     MapBack
* TimeShow: the play time on the panel of the screen shown, each second
* while the game waits (GetKey), not journalled; DrawInfo then prints
* it on the other screen too
TimeShow jsr    DPmap
        jsr     TimeShowD
        jmp     MapBack
* TimeShowD: the screen shown, its panel at $6000, and the time on it
TimeShowD
        ldb     back            the shown screen's first three pages
        eorb    #1              in slots 3-5
        ldx     #scrpg
        lda     b,x
        ldx     #$FFA3
        ldb     #3
ts_pg   sta     ,x+
        inca
        decb
        bne     ts_pg
        inc     jrep            (not journalled)
        inc     tsonly
        ldu     #tinfo
        jsr     di_lp
        clr     tsonly
        dec     jrep
        lda     #$FF            and again on the other screen, next
        sta     stm             time the panel is drawn
        sta     stm+1
        sta     stm+2
        rts

DrawInfoD
        jsr     KeyPeek
        ldu     #infotab
di_lp   ldx     ,u
        beq     di_x
        lda     ,x
        ldx     2,u
        cmpa    ,x
        beq     di_nx
        sta     ,x
        pshs    a,u
        ldd     4,u
        sta     tcol
        stb     trow
        lda     6,u
        ldb     #8
        jsr     SetColors
        puls    a,u
        pshs    u
        ldb     7,u
        bne     di_1
        jsr     PutNum2
        bra     di_d
di_1    jsr     PutNum
di_d    puls    u
di_nx   leau    8,u
        bra     di_lp
di_x    tst     tsonly          (only the time: done)
        lbne    di_r
        lda     wpn             the weapon in hand: icon and name
        cmpa    swpn
        lbeq    di_r
        sta     swpn
        inc     jfill           (journalled: both screens)
        ldu     #pwclr
        jsr     DrawRects
        ldx     #pwicon
        lda     wpn
        lsla
        ldu     a,x
        jsr     Blit
        ldu     #pi_key         a key and a potion, their counts
        jsr     Blit            beside them (infotab)
        ldu     #pi_pot
        jsr     Blit
        ldu     #pi_spt         and a spare torch
        jsr     Blit
        clr     jfill           (the name: the status row, not
        lda     #45             journalled)
        ldb     #STROW
        std     tcol
        lda     #10
        ldb     #8
        jsr     SetColors
        ldx     #wnames
        lda     wpn
        lsla
        ldu     a,x
        lda     ,u+             its first letter a capital,
        suba    #$20            padded to 6
di_w1   jsr     PutChar
        lda     ,u+
        bne     di_w1
di_wp   lda     tcol
        cmpa    #51
        bhs     di_r
        lda     #32
        jsr     PutChar
        bra     di_wp
di_r    rts
pwicon  fdb     pi_dag,pi_swd,pi_axe   the weapons' panel icons
pwclr   fcb     98,50,6,12,$88      the weapon's icon
        fcb     $FF

infotab fdb     level,slev      (the status rows' columns)
        fcb     6,STROW,10,0
        fdb     kills,skil
        fcb     16,STROW,10,0
        fdb     steps,sstp
        fcb     26,STROW,10,0
        fdb     keys,skey       (the panel: beside the key and the
        fcb     114,52,10,1     potion icons, in pixels; white as
        fdb     pots,spot       the bars' figures; tools/panelicons.py
        fcb     127,52,10,1     has the icons' places)
        fdb     tors,stor
        fcb     140,52,10,1
tinfo   fdb     clock+3,stm     the play time, h:mm:ss (the colons
        fcb     35,STROW,10,0   are labels)
        fdb     clock+2,stm+1
        fcb     38,STROW,10,0
        fdb     clock+1,stm+2
        fcb     41,STROW,10,0
        fdb     0

* The status row: words cyan (15), values white (10), as the
* Ahead line's label
labels  fcb     0,STROW,15      the status row (text row 8): column,
        fcc     "Level"         row, colour, words ($FF ends)
        fcb     0
        fcb     10,STROW,15
        fcc     "Kills"
        fcb     0
        fcb     20,STROW,15
        fcc     "Steps"
        fcb     0
        fcb     30,STROW,15
        fcc     "Time"
        fcb     0
        fcb     37,STROW,10
        fcc     ":"
        fcb     0
        fcb     40,STROW,10
        fcc     ":"
        fcb     0
        fcb     73,STROW,15
        fcc     "? Help"
        fcb     0
        fcb     $FF

********************************************************************
* Data
********************************************************************
* Palette, GIME RGB format (bits: R1 G1 B1 R0 G0 B0)
*  0 black  1 map floor  2 goblin  3 rat (dark olive $06)  4 walls
*  (light grey)  5 ceiling and floor (dark grey)  6 troll  7 known trap
*  8 panel  9 border  10 white  11 yellow  12 green  13 red/orc
*  14 wood (tan $31: doors, frames, torch)  15 cyan
palette
        fcb     $00,$01,$10,$06,$38,$07,$15,$2D
        fcb     $00,$1D,$3F,$36,$12,$27,$31,$1B

rects   fcb     0,0,160,200,$00     clear the screen (200 lines: the
*                               5th page, $34/$3F, is free; see mp_0)
        fcb     96,0,64,128,$88     info panel background (colour 8: black)
        fcb     $FF
mapedge fcb     95,0,1,128,$99      the map's edge on its right, by the
*                                   panel (the rule is below it)
        fcb     $FF

* Ceiling and floor bands, band heights and the view tables are made
* by tools/gen3d.py: see the end of the program.

* --- view3d begin (generated by tools/gen3d.py) ---
* generated by tools/gen3d.py -- do not edit
thstand fcb     43,26,18,14,12
thhalf  fcb     32,21,16,13,11
* Light: the torch lights r squares (bands 0..r-1) in one flat
* shade; beyond that only dotted outlines. Wall colour per band,
* and ceiling/floor rects, for r = 0-3 (standing and mid-step).
wl0     fcb     $00,$00,$00,$00,$00
wl1     fcb     $44,$00,$00,$00,$00
wl2     fcb     $44,$44,$00,$00,$00
wl3     fcb     $44,$44,$44,$00,$00
bgs0
        fcb     0,0,96,128,$00
        fcb     $FF
bgs1
        fcb     0,0,96,21,$55
        fcb     0,21,96,86,$00
        fcb     0,107,96,21,$55
        fcb     $FF
bgs2
        fcb     0,0,96,38,$55
        fcb     0,38,96,52,$00
        fcb     0,90,96,38,$55
        fcb     $FF
bgs3
        fcb     0,0,96,46,$55
        fcb     0,46,96,36,$00
        fcb     0,82,96,46,$55
        fcb     $FF
bgh0
        fcb     0,0,96,128,$00
        fcb     $FF
bgh1
        fcb     0,0,96,32,$55
        fcb     0,32,96,64,$00
        fcb     0,96,96,32,$55
        fcb     $FF
bgh2
        fcb     0,0,96,43,$55
        fcb     0,43,96,42,$00
        fcb     0,85,96,43,$55
        fcb     $FF
bgh3
        fcb     0,0,96,48,$55
        fcb     0,48,96,32,$00
        fcb     0,80,96,48,$55
        fcb     $FF
wltab   fdb     wl0,wl1,wl2,wl3
bgstab  fdb     bgs0,bgs1,bgs2,bgs3
bghtab  fdb     bgh0,bgh1,bgh2,bgh3
* --- view3d end ---

dirx    fcb     0,1,0,-1            N E S W
nb8x    fcb     0,1,1,1,0,-1,-1,-1  the 8 squares around
nb8y    fcb     -1,-1,0,1,1,1,0,-1
diry    fcb     -1,0,1,0

* Monsters: RAT, GOBLIN, ORC, TROLL
* Monsters, weakest first: RAT, SNAKE, SLIME, GOBLIN, SKELETON, ORC,
* TROLL
mnames  fdb     mn_rat,mn_snk,mn_slm,mn_gob,mn_skl,mn_orc,mn_trl
        fdb     mn_spd,mn_imp,mn_wrt,mn_vmp
* the types weakest first, as they come in deeper (mtype order)
mpool   fcb     0,1,2,7,3,8,4,5,6,9,10
mn_spd  fcc     "spider"
        fcb     0
mn_imp  fcc     "imp"
        fcb     0
mn_wrt  fcc     "wraith"
        fcb     0
mn_vmp  fcc     "vampire"
        fcb     0
mn_rat  fcc     "rat"
        fcb     0
mn_snk  fcc     "snake"
        fcb     0
mn_slm  fcc     "slime"
        fcb     0
mn_skl  fcc     "skeleton"
        fcb     0
mn_gob  fcc     "goblin"
        fcb     0
mn_orc  fcc     "orc"
        fcb     0
mn_trl  fcc     "troll"
        fcb     0
mhpini  fcb     5,6,8,9,11,14,20,7,10,15,22  hit points
mdmg    fcb     2,3,2,3,4,5,7,3,4,6,8       most damage per hit
mhit    fcb     6,5,7,6,6,6,7,4,4,3,5       your chance in 8 to hit it
mcolor  fcb     $33,$EE,$CC,$22,$AA,$DD,$66,$00,$77,$99,$11 colour (olive, tan, bright
*                                   green, green, bone white, red, sage;
*                                   black, magenta, pale blue, deep blue)
* Shapes: x0,y0,x1,y1 in 16ths of the box (times 16), colour.
* $01 = monster colour; $BB parts still show in the dark.
* Status bar icons (same format as the shapes above)
obpot   fcb     48,112,208,255,$DD  a potion: a round red flask,
        fcb     80,80,176,112,$DD   its shoulders,
        fcb     96,32,160,80,$99    a pale glass neck,
        fcb     96,0,160,32,$EE     a cork,
        fcb     80,144,112,192,$BB  and a glint (it shows in the dark)
        fcb     $FF
shtorch fcb     112,96,144,255,$EE
        fcb     80,16,176,96,$BB
        fcb     112,32,144,80,$DD
        fcb     $FF
shdagger fcb    112,64,144,160,$AA
        fcb     64,160,192,176,$BB
        fcb     112,176,144,255,$EE
        fcb     $FF
shsword fcb     112,0,144,176,$AA
        fcb     48,176,208,192,$BB
        fcb     112,192,144,255,$EE
        fcb     $FF
shaxe   fcb     112,32,144,255,$EE
        fcb     32,16,128,112,$AA
        fcb     16,32,32,96,$AA
        fcb     $FF
shdoor  fcb     32,0,224,255,$EE
        fcb     32,0,48,255,$00
        fcb     208,0,224,255,$00
        fcb     160,128,192,144,$BB
        fcb     $FF
shlockd fcb     32,0,224,255,$EE
        fcb     32,0,48,255,$00
        fcb     208,0,224,255,$00
        fcb     112,96,144,176,$BB
        fcb     $FF
shopen  fcb     32,0,64,255,$EE
        fcb     192,0,224,255,$EE
        fcb     32,0,224,32,$EE
        fcb     $FF
shwall  fcb     0,0,255,255,$44
        fcb     0,80,255,96,$00
        fcb     0,160,255,176,$00
        fcb     80,0,96,80,$00
        fcb     176,80,192,160,$00
        fcb     64,176,80,255,$00
        fcb     $FF
* Monsters: width (16ths of the corridor), height (quarters of the
* width), shape -- RAT, GOBLIN, ORC, TROLL
* (the shapes are in the view data page: drawn only in the 3D view)
montab  fcb     7,4
        fdb     shrat
        fcb     9,4
        fdb     shsnk
        fcb     10,2
        fdb     shslm
        fcb     5,11
        fdb     shgob
        fcb     5,12
        fdb     shskl
        fcb     6,12
        fdb     shorc
        fcb     8,11
        fdb     shtrl
        fcb     9,3             spider, imp, wraith, vampire
        fdb     shspd
        fcb     5,7
        fdb     shimp
        fcb     6,12
        fdb     shwrt
        fcb     6,12
        fdb     shvmp
* Status bar icons of the monsters (small, so coarse): same format
icsnk   fcb     0,192,255,255,$01   coils, raised neck and head
        fcb     32,144,224,192,$01
        fcb     64,96,192,144,$01
        fcb     144,32,208,96,$01
        fcb     112,0,240,48,$01
        fcb     144,16,176,32,$BB
        fcb     240,32,255,48,$DD
        fcb     32,208,224,224,$00
        fcb     64,160,192,176,$00
        fcb     $FF
icslm   fcb     64,0,192,64,$01     a low blob, gleaming eyes
        fcb     16,64,240,192,$01
        fcb     0,160,255,255,$01
        fcb     64,96,96,144,$BB
        fcb     160,96,192,144,$BB
        fcb     80,16,112,48,$AA
        fcb     $FF
icskl   fcb     80,0,176,48,$01     skull, glowing eyes, ribs, bones
        fcb     96,16,112,32,$BB
        fcb     144,16,160,32,$BB
        fcb     96,48,160,64,$01
        fcb     120,64,136,176,$01
        fcb     64,80,192,96,$01
        fcb     64,112,192,128,$01
        fcb     80,144,176,160,$01
        fcb     32,80,48,176,$01
        fcb     208,80,224,176,$01
        fcb     80,176,176,192,$01
        fcb     80,192,104,255,$01
        fcb     152,192,176,255,$01
        fcb     224,16,240,176,$55
        fcb     $FF
icrat   fcb     0,192,64,208,$55
        fcb     48,112,208,240,$01
        fcb     160,128,255,208,$01
        fcb     176,80,208,128,$01
        fcb     176,96,192,128,$77
        fcb     208,144,224,160,$BB
        fcb     240,176,255,192,$77
        fcb     64,240,96,255,$00
        fcb     160,240,192,255,$00
        fcb     $FF
icgob   fcb     0,16,64,48,$01
        fcb     192,16,255,48,$01
        fcb     64,0,192,80,$01
        fcb     80,32,112,48,$BB
        fcb     144,32,176,48,$BB
        fcb     96,64,160,80,$00
        fcb     16,80,64,176,$01
        fcb     192,80,240,176,$01
        fcb     64,80,192,176,$EE
        fcb     64,128,192,144,$00
        fcb     80,176,112,255,$01
        fcb     144,176,176,255,$01
        fcb     224,48,240,160,$AA
        fcb     $FF
icorc   fcb     64,16,192,80,$01
        fcb     48,0,208,32,$44
        fcb     80,32,112,48,$BB
        fcb     144,32,176,48,$BB
        fcb     80,64,96,80,$AA
        fcb     160,64,176,80,$AA
        fcb     32,80,224,160,$55
        fcb     0,80,32,176,$01
        fcb     224,80,255,176,$01
        fcb     32,144,224,160,$EE
        fcb     48,160,112,255,$01
        fcb     144,160,208,255,$01
        fcb     240,0,255,192,$EE
        fcb     208,16,240,64,$AA
        fcb     $FF
ictrl   fcb     80,0,176,64,$01
        fcb     96,16,112,32,$BB
        fcb     144,16,160,32,$BB
        fcb     96,48,160,64,$00
        fcb     32,64,224,176,$01
        fcb     0,64,32,208,$01
        fcb     224,64,255,208,$01
        fcb     64,144,192,192,$EE
        fcb     48,176,112,255,$01
        fcb     144,176,208,255,$01
        fcb     208,144,255,255,$EE
        fcb     $FF
micon   fdb     icrat,icsnk,icslm,icgob,icskl,icorc,ictrl
        fdb     icspd,icimp,icwrt,icvmp
icspd   fcb     64,64,192,160,$55   a body on eight legs, red eyes
        fcb     0,96,64,112,$55
        fcb     192,96,255,112,$55
        fcb     16,160,64,176,$55
        fcb     192,160,240,176,$55
        fcb     96,128,112,144,$DD
        fcb     144,128,160,144,$DD
        fcb     $FF
icimp   fcb     64,32,192,192,$01   horns, yellow eyes, wings
        fcb     64,0,96,32,$01
        fcb     160,0,192,32,$01
        fcb     96,64,112,96,$BB
        fcb     144,64,160,96,$BB
        fcb     0,96,64,160,$01
        fcb     192,96,255,160,$01
        fcb     $FF
icwrt   fcb     48,0,208,208,$01    a hood, eyes in the dark, rags
        fcb     80,32,176,96,$00
        fcb     96,48,112,64,$BB
        fcb     144,48,160,64,$BB
        fcb     $FF
icvmp   fcb     32,80,224,255,$01   a cape, a pale face, red eyes
        fcb     80,0,176,80,$AA
        fcb     80,0,176,16,$00
        fcb     96,32,112,48,$DD
        fcb     144,32,160,48,$DD
        fcb     $FF
shstair fcb     0,0,255,255,$00
        fcb     16,32,240,80,$44
        fcb     48,112,208,160,$55
        fcb     80,192,176,240,$55
        fcb     $FF
shkey   fcb     0,48,96,208,$BB
        fcb     32,96,64,160,$00
        fcb     96,112,255,144,$BB
        fcb     176,144,208,208,$BB
        fcb     224,144,255,192,$BB
        fcb     $FF
* a spiked pit: a red rim round a black hole, steel spikes in it
shtrap  fcb     0,112,255,255,$DD
        fcb     16,144,240,240,$00
        fcb     32,64,64,224,$44
        fcb     32,32,64,64,$AA
        fcb     96,32,128,224,$44
        fcb     96,0,128,32,$AA
        fcb     160,48,192,224,$44
        fcb     160,16,192,48,$AA
        fcb     208,80,240,224,$44
        fcb     208,48,240,80,$AA
        fcb     $FF


m_nosnd fcc     "Sound samples not loaded ("
m_nsc   fcc     "0)."
        fcb     0
m_hello1 fcc    "Welcome. The way out is ten levels down."
        fcb     0
m_enter fcc     "Arrows move, SPACE fights. ? for help."
        fcb     0
m_avoid fcc     "You step around the trap."
        fcb     0
m_youhit fcc    "You hit the "
        fcb     0
m_ymiss fcc     "You miss the "
        fcb     0
m_the   fcc     "The "
        fcb     0
m_dies  fcc     " dies."
        fcb     0
m_win   fcc     "Daylight! You are free."
        fcb     0
m_upon  fcc     " is upon you!"
        fcb     0
m_block fcc     " blocks your way!"
        fcb     0
m_sndon fcc     "Sound on."
        fcb     0
m_sndof fcc     "Sound off."
        fcb     0
m_smon  fcc     "Smooth steps on."
        fcb     0
m_smoff fcc     "Smooth steps off: one frame a move."
        fcb     0
m_6309  fcc     "6309 found: native mode."
        fcb     0
m_swing fcc     "You swing at empty air."
        fcb     0
m_hits  fcc     " hits you for "
        fcb     0
m_miss  fcc     " misses."
        fcb     0
m_dot   fcc     "."
        fcb     0
m_trap  fcc     "A spike trap hits you for "
        fcb     0
m_desc  fcc     "You descend to level "
        fcb     0
s_max   fcc     "/30"
        fcb     0
s_ahead fcc     "Ahead: "
        fcb     0
s_hp    fcc     " HP"
        fcb     0
s_comma fcc     ", "
        fcb     0
s_away  fcc     " away"
        fcb     0
s_pass  fcc     "an open passage"
        fcb     0
s_dark  fcc     "darkness"
        fcb     0
s_wall  fcc     "a wall"
        fcb     0
s_door  fcc     "a door"
        fcb     0
s_lock  fcc     "a locked door"
        fcb     0
s_open  fcc     "an open door"
        fcb     0
s_stair fcc     "stairs down"
        fcb     0
s_key   fcc     "a key"
        fcb     0
s_trap  fcc     "a trap"
        fcb     0
s_torch fcc     "a torch"
        fcb     0
s_pot   fcc     "a potion"
        fcb     0
s_a     fcc     "a "
        fcb     0
m_lower fcc     "Your torch burns lower."
        fcb     0
m_flick fcc     "Your torch is flickering."
        fcb     0
m_out   fcc     "Your torch burns out. It is dark!"
        fcb     0
m_torch fcc     "You light a fresh torch."
        fcb     0
m_lockdu fcc    "The door is locked. U unlocks it."
        fcb     0
m_nolock fcc    "There's no locked door ahead."
        fcb     0
m_ttake fcc     "You pick up a spare torch."
        fcb     0
m_tfull fcc     "You can't carry another torch."
        fcb     0
m_notor fcc     "You have no spare torch."
        fcb     0
m_pot   fcc     "You drink a healing potion."
        fcb     0
m_ptake fcc     "You pick up a healing potion."
        fcb     0
m_pfull fcc     "You can't carry another potion."
        fcb     0
m_nopot fcc     "You have no potion to drink."
        fcb     0
m_take  fcc     "You take the "
        fcb     0
m_leave fcc     "You leave the "
        fcb     0
* Weapons: DAGGER, SWORD, AXE
wnames  fdb     wn_dag,wn_swd,wn_axe
wn_dag  fcc     "dagger"
        fcb     0
wn_swd  fcc     "sword"
        fcb     0
wn_axe  fcc     "axe"
        fcb     0
wdmg    fcb     5,2,6,3,7,4         damage: range, least
whit    fcb     0,1,1               to hit: what each weapon adds
wshape  fdb     shdagger,shsword,shaxe
m_open  fcc     "You open the door."
        fcb     0
m_locked fcc    "The door is locked. Find a key."
        fcb     0
m_unlock fcc    "You unlock the door with a key."
        fcb     0
m_key   fcc     "You pick up a key."
        fcb     0
m_spot  fcc     "You spot a trap ahead!"
        fcb     0
m_found fcc     "Your search reveals a trap!"
        fcb     0
m_secret fcc    "You find a secret door!"
        fcb     0
m_hollow fcc    "This wall sounds hollow..."
        fcb     0
m_nothing fcc   "You search but find nothing."
        fcb     0
m_dead  fcc     "You have died."
        fcb     0
m_fwd   fcc     "You walk forward."  (not shown: picks the step sound)
        fcb     0
m_back  fcc     "You step back."
        fcb     0
m_mapon fcc     "You unfold your map."
        fcb     0
m_mapoff fcc    "You put the map away."
        fcb     0
m_bump  fcc     "Ouch! A wall blocks the way."
        fcb     0

* Player state
ldask   fcb     0               K or L pressed once: again does it
pendk   fcb     0               a key chosen from the menu
vflag   fcb     0               VIrq: a vertical blank since cleared
clkon   fcb     0               VIrq: the clock runs
* the split screen and the sound's timer (see FqSlow, FirqS)
sndvec  fdb     FirqN           the sound's FIRQ (the vector after a split)
sndv    fdb     FirqNT          its timer part
sndq    fdb     0               a sound to start at VBORD: its FIRQ,
sndqt   fdb     0               its timer part, its period (0: none)
sndqp   fcb     0
sqrn    fcb     0               and its restart's first count and the
sqrl    fcb     0               periods after (as rstn, rstl)
per     fcb     0               lines between sound samples (0: none)
frq     fcb     0               lines a frame: per's in it, and left over
frr     fcb     0
frl     fdb     263             lines a frame (SplitIni measures it)
scnt    fcb     0               timer events before the split's
sm      fcb     0               lines from that event to the split's line
spon    fcb     0               the split is on
splv    fdb     FirqZ           the split's FIRQ: FirqS, or FirqZ (off)
vmode   fdb     GFXFUL          $FF98/$FF99 at each VBORD
rstn    fcb     0               VBORD: restart the timer with this (0: no)
rstl    fcb     0               and these lines (less 1+cald) after
cald    fcb     0               1 on a 1986 GIME (its timer counts n+2)
adj     fcb     0               the split moved by keys (lines)
dadj    fcb     0               a move not yet applied (a sound playing)
ptab    rmb     16              for periods 2-5 (PtabMk): a frame in
*                               periods and lines over (frq, frr), the
*                               split's event counted from the first
*                               after a restart and the lines after it
vbcnt   fcb     0               VBORDs
fzt     fcb     0               FirqS: a tick taken at its end
lsec    fcb     $FF             the second the panel last showed
tsonly  fcb     0               DrawInfoD: the time only (TimeShow)
posx    fcb     1
posy    fcb     1
facing  fcb     2                   0 N, 1 E, 2 S, 3 W
steps   fcb     0
mapmode fcb     0                   1 = map shown instead of 3D view
bgptr   fdb     bgs3
back    fcb     1                   hidden screen: 0 = A, 1 = B
shp     fcb     $FF,$FF,$FF,$FF     shadows of the panel values
slev    equ     shp+1               ($FF: not shown yet)
skil    equ     shp+2
skey    equ     shp+3
sfac    fcb     $FF,$FF,$FF,$FF
stm     fcb     $FF,$FF,$FF         the time shown: hours, min, s
spx     equ     sfac+1
spy     equ     sfac+2
sstp    equ     sfac+3
jrep    fcb     0                   1 = replaying the journal
jfill   fcb     0                   1 = journal FillRect (status bar)
ocomp   fcb     $FF                 facing the compass shows
chead   fcb     0                   Compass: heading in eighths
mtot    fdb     0                   the map: open squares, those seen,
mseen   fdb     0
fihgt   fcb     0                   FloorItem: height, 16ths of the strip
endwin  fcb     0                   EndScreen: 1 you got out, 0 you died
akhook  fdb     0                   AnyKey: called each 1/60 s (0: none)
tsfc    fcb     0                   the title's torches: frames
wstep   fcb     0                   DoorBits: the window's bar spacing,
wx      fcb     0                   and the next column,
wcnt    fcb     0                   and the columns left
mwall   fcb     0                   this square a wall,
mawake  fcb     0                   monsters awake (hunting you)
swpn    fcb     $FF                 weapon the panel shows
spot    fcb     $FF                 potions the panel shows
stor    fcb     $FF                 spare torches the panel shows
osg1    fcb     $FF,$FF,$FF,$FF     status bar values last drawn
fuel    fcb     FRESH               torch: steps left
wpn     fcb     0                   weapon: 0 dagger, 1 sword, 2 axe
wcptr   fdb     wl3                 shading tables in use
bgmid   fdb     bgh3
osg2    fcb     $FF,$FF,$FF,$FF
jptr    fdb     JBUF
hp      fcb     MAXHP
keys    fcb     0
pots    fcb     0                   potions carried (0-MAXPOT)
tors    fcb     0                   spare torches carried (0-MAXTOR)
loglen  fcb     0,0,0,0,0,0,0       characters in each log line
level   fcb     1
kills   fcb     0
regen   fcb     0
tick    fdb     0
seed    fdb     1


* Work variables (rx..rc must stay in this order). Everything from
* here to varend is cleared at start: RAM holds garbage at power-on.
rmbbeg
rx      rmb     1
ry      rmb     1
rw      rmb     1
rh      rmb     1
rc      rmb     1
rcount  rmb     1
tcol    rmb     1
trow    rmb     1
fg      rmb     1
bg      rmb     1
scok    rmb     1               ctab/ntab are built (for fg/bg)
rowcnt  rmb     1
wcount  rmb     1
fpat    rmb     2
li      rmb     1
hskip   rmb     1
hdst    rmb     2
ssave   rmb     2
lpairs  rmb     1
lcnt    rmb     1
ldst    rmb     2
frem    rmb     1
frow    rmb     2
fentry  rmb     2
fbase   rmb     2
fstride rmb     1
ctab    rmb     4               (just before ntab: PutChar reaches it
ntab    rmb     32              with negative offsets)
cx      rmb     1
cy      rmb     1
tx      rmb     1
ty      rmb     1
dep     rmb     1
iswall  rmb     1
isright rmb     1
c0      rmb     1
c1      rmb     1
wcol    rmb     1
msg     rmb     2
sedge   rmb     1
ecur    rmb     1
front   rmb     1
sidel   rmb     4
sider   rmb     4
sbot    rmb     1
swid    rmb     1
vend    rmb     1
hx      rmb     1
hend    rmb     1
rcnt    rmb     1
rmod    rmb     1
ncount  rmb     1
gdir    rmb     1
nbrs    rmb     4
gcnt    rmb     1
oval    rmb     1
mtype   rmb     1
dmg     rmb     1
mcell   rmb     2
ahead   rmb     5
sprc    rmb     1
vx      rmb     1
vy      rmb     1
isback  rmb     1
tdir    rmb     1
mdep    rmb     1
oitem   rmb     1
mtyp    rmb     1
gx      rmb     1
gy      rmb     1
gw      rmb     1
gh      rmb     1
sfirst  rmb     1
dq      rmb     1
sg2     rmb     0                   akind, adist, amon, ahp
akind   rmb     1
adist   rmb     1
amon    rmb     1
ahp     rmb     1
dh4     rmb     1
found   rmb     1
nlock   rmb     1
ltmp    rmb     1
fcell   rmb     2
fdir    rmb     1
fnb     rmb     2
rmx     rmb     1               a room: top left, width, height
rmy     rmb     1
rmw     rmb     1
rmh     rmb     1
hidx    rmb     1               the hidden room's top left
light   rmb     1               squares the torch lights (0-3)
vmp     rmb     2               VisMark: entry, lines left, squares
vmn     rmb     1
vmc     rmb     1
vmsq    rmb     2               the square looked at (x,y)
hidy    rmb     1
nx      rmb     1
ny      rmb     1
nobj    rmb     1
sidelo  rmb     4
sidero  rmb     4
sdoor   rmb     1
dlo     rmb     1
dhi     rmb     1
frontobj rmb    1
fsave   rmb     4
fcol    rmb     1
cbot    rmb     1
cwid    rmb     1
cft     rmb     1
cfh     rmb     1
cdark   rmb     1
mx      rmb     1               mx,my and mw,mh must stay in order
my      rmb     1
mw      rmb     1
mh      rmb     1
mt      rmb     1

* 3D view (R3D)
vf      rmb     1               base direction of the view
vtbl    rmb     2               view table in use
thptr   rmb     2               band heights in use
wdx     rmb     4               world step per camera direction
wdy     rmb     4
cptr    rmb     2               cell record, face record
hmask   rmb     6               Occlude: faces hidden (bit per face)
frun    rmb     1               R3D: number of the next cell's first
fcur    rmb     1               face, and of this face
fptr    rmb     2
bwx     rmb     1               the cell being drawn, its status
bwy     rmb     1
bstat   rmb     1
nface   rmb     1
fkind   rmb     1               neighbour's status (the face kind)
nwx     rmb     1
nwy     rmb     1
sx      rmb     1
sy      rmb     1
tx2     rmb     1
ty2     rmb     1
hcur    rmb     2               half height, 8.8
ccol    rmb     1
colh    rmb     1
tmp1    rmb     1
dtop    rmb     1
dhgt    rmb     1
asol    rmb     1
bsol    rmb     1
ccx     rmb     1
gxw     rmb     2
sx0     rmb     2
rwd     rmb     2
xlimw   rmb     2
ylim    rmb     1
tmpw    rmb     2
tmp2    rmb     1
esshp   rmb     2               end screen picture
klatch  rmb     1               a key pressed while drawing (code)
nosmth  rmb     1               1: no in-between frames (T)
is6309  rmb     1               running on a 6309, in native mode
htn     rmb     1               HtGen: faces left in a cell
htst    rmb     2               HtGen: this face's table
htc     rmb     1               HtGen: columns left
colhp   rmb     2               this face's column heights (less c0)
ggz     rmb     1               GridGen: (ggz,ggn = n as 16 bits)
ggn     rmb     1
ggdx    rmb     1
ggdy    rmb     1
ggax    rmb     1
ggay    rmb     1
ggc     rmb     1
ggi     rmb     1
ggx0    rmb     1
ggy0    rmb     1
ggx     rmb     1
ggy     rmb     1
ggq     rmb     1
ggt     rmb     2
kmdir   rmb     1               the way you step
kmon    rmb     1               stepping into a monster's square
hmin    rmb     1               FastFace: the shortest column
ffxs    rmb     1               FastFace: first and last columns
ffxe    rmb     1
hsave   rmb     2               FastFace: first column's height
fwcnt   rmb     1               FastFace: sliver rows
fsec    rmb     1               search found a secret door
kheld   rmb     1               the last key is still down
tsoff   rmb     2               title: letter offset
tscol   rmb     1               title: letter colour
atkdir  rmb     1               map direction an attack comes from
hitt    rmb     4               per map direction: ticks left to show
hitc    rmb     4               ...its attack indicator, red hit/yellow miss
hd      rmb     1
clock   rmb     4               play time: frames, s, min, hours (VIrq)
foeo    rmb     4               monster on each side of your square
foeh    rmb     4               (by map direction), its hit points,
foehm   rmb     4               its home square
fside   rmb     1
ejp     rmb     2
ejs     rmb     1
vframe  rmb     1               stamp of the latest view
idleon  rmb     1               1 once a game is under way
ievent  rmb     1               the world changed while waiting
gkidle  rmb     1               GetKey last returned an idle event
itick   rmb     1               ticks (1/60 s) while waiting
actm    rmb     2               monster types acting this tick
acd     rmb     1               1/60 s until you can strike again
mcd     rmb     NMON            ticks to each type's next step
mcel    rmb     2               the monster acting: its square,
mdst    rmb     1               its distance from you, a neighbour
mdir    rmb     1
mnb     rmb     2
mfd     rmb     1               side search counter
fdist   rmb     1
aframe  rmb     1               idle animation frame of monsters
monvis  rmb     1               a monster is in the view
nmon    rmb     1               monsters near enough to act
mmi     rmb     1
mlist   rmb     32              their squares (16-bit)
mhome   rmb     1               home square of the one moving
mx0     rmb     1
my0     rmb     1
mx1     rmb     1
my1     rmb     1
mdx     rmb     1
mdy     rmb     1
cside   rmb     1               corner line: 0 left pixel, 1 right
cmask   rmb     1
cval    rmb     1
gptr    rmb     2               floor grid list in use
dcnt    rmb     1
cwu     rmb     1
cwv     rmb     1
dlcnt   rmb     1               dots left in a grid segment
rlen    rmb     1               run of columns waiting to be drawn:
rs      rmb     1               first column, length,
rtop    rmb     1               top row, height (in this order)
rhgt    rmb     1
rcolr   rmb     1               colour, lines (in this order)
rmode   rmb     1
qtop    rmb     1               the column to add, the same layout
qhgt    rmb     1
qcol    rmb     1
qmode   rmb     1
* (varend: first address after the program and its variables)
varend
ramend
********************************************************************
* The sound player. Loads at $5300 (where the level's arrays go
* later), runs from low RAM (LOWRUN), copied there at start. The GIME
* timer's FIRQ, every PSYN lines (3,140 times a second) while a sound
* plays, makes one sample: a square wave or noise at the part's pitch
* and volume, out to the 6-bit DAC. Every STICK samples the pitch and
* volume move on, and at the end of a part the next one starts. Only
* D is used (saved), and the rest of the program needn't know.
* Each sound FIRQ starts the same way: anything but the timer alone
* (a VBORD) goes to FqSlow; then the timer part (FirqT here) counts
* the events to the split's and puts its FIRQ in the vector for it.
********************************************************************
        org     IMGORG
lowimg
        phase   LOWRUN
Firq    std     <fsv
        lda     $FF93           acknowledge the timer
        anda    #$3F            (bits 6-7 aren't flags)
        cmpa    #$20            (anything else: FqSlow)
        lbne    FqSlow
FirqT   dec     scnt            the next event is the split's?
        bne     fq_go
        ldd     splv
        std     $FEF5
fq_go   ldd     fph
        addd    fstep
        std     fph
        bcc     fq_1
        ldb     flfsr           once round: the noise steps on
        lslb
        bcc     fq_0
        eorb    #$1D
fq_0    stb     flfsr
fq_1    tst     fnoise
        beq     fq_2
        lda     flfsr
fq_2    tsta                    the wave's high or low half
        bmi     fq_m
        lda     #$80
        adda    fvol
        bra     fq_o
fq_m    lda     #$80
        suba    fvol
fq_o    tst     fvol2           a second voice?
        beq     fq_w
        sta     fsmp
        ldd     fph2
        addd    fstep2
        std     fph2
        tsta
        bmi     fq_n2
        lda     fsmp
        adda    fvol2
        bra     fq_w
fq_n2   lda     fsmp
        suba    fvol2
fq_w    anda    #$FC            (the DAC is bits 2-7)
        sta     $FF20
        dec     fcnt
        beq     fq_t
        ldd     <fsv
        rti
fq_t    pshs    x,y             a tick: pitch and volume move on
        lda     #STICK
        sta     fcnt
        ldd     fstep
        addd    fdstep
        std     fstep
        lda     fvol
        suba    fdvol
        bcc     fq_3
        clra
fq_3    sta     fvol
        lda     fvol2
        suba    fdvol2
        bcc     fq_4
        clra
fq_4    sta     fvol2
        dec     fseg
        bne     fq_x
        ldx     sfxp            the next part
fq_nx   lda     ,x+
        beq     fq_e            (0: the end; $FF: a tune starts again)
        cmpa    #$FF
        bne     fq_p
        ldx     floop
        bra     fq_nx
fq_p    sta     fseg
        tst     fmus
        bne     fq_mu
        ldd     ,x++            a sound's part: pitch, its change,
        std     fstep           volume, its drop, noise
        ldd     ,x++
        std     fdstep
        ldd     ,x++
        sta     fvol
        stb     fdvol
        lda     ,x+
        sta     fnoise
        bra     fq_s
fq_mu   ldy     fnotes          a tune's part: a note for each voice
        ldb     ,x+             ($FF: carry on; 0: a rest)
        cmpb    #$FF
        beq     fq_u2
        clr     fvol
        tstb
        beq     fq_u2
        lslb
        ldd     b,y
        std     fstep
        lda     #MVOL1
        sta     fvol
fq_u2   ldb     ,x+
        cmpb    #$FF
        beq     fq_s
        clr     fvol2
        tstb
        beq     fq_s
        lslb
        ldd     b,y
        std     fstep2
        lda     #MVOL2
        sta     fvol2
fq_s    stx     sfxp
fq_x    puls    x,y
        ldd     <fsv
        rti
fq_e    clr     fvol            (nothing playing: Growl may)
        lda     #$80            all done: the DAC back to its middle,
        sta     $FF20           and no sound from here (SndEnd)
        clr     fvol2
        puls    x,y
        jmp     SndEnd

* Sfx: play sound A (1 up; 0: none), in place of anything playing
Sfx     tsta
        beq     sx_x
        tst     fquiet          (sound off: nothing)
        bne     sx_x
        tst     pcmok           a sampled one instead?
        beq     sx_syn
        jsr     PcmTry
        bcs     sx_x
sx_syn  pshs    d,x,y,cc
        jsr     SndStop         (what's playing stops now: no FIRQ
        clr     fmus            touches its state after this)
        clr     fvol2
        deca
        lsla
        ldx     #sfxtab
        ldx     a,x
        bra     sx_go
* Music: play the tune at X, once (over and over if it ends with $FF); SndOff
* stops it), B semitones lower than written
Music   tst     fquiet
        bne     sx_x
        pshs    d,x,y,cc
        jsr     SndStop
        lslb
        negb
        sex
        addd    #notes
        std     fnotes
        stx     floop
        lda     #1
        sta     fmus
        ldd     #0
        std     fdstep
        sta     fnoise
        lda     #MDV1
        sta     fdvol
        lda     #MDV2
        sta     fdvol2
sx_go   stx     sfxp
        clr     fpcm
        lda     #1              (its first part starts at the first
        sta     fseg            sample)
        sta     fcnt
        clr     fvol
        ldx     #Firq           the synthesizer's FIRQ, from the next
        ldy     #FirqT          VBORD (PcmPlay's is FirqP)
        lda     #PSYN
        jsr     SndQ
        puls    cc,d,x,y
sx_x    rts
* SndOff: silence
SndOff  jsr     SndStop
        clr     fpcm
        clr     fvol2
        rts

* SndMsg: X = a message: play its sound, if it has one (keeps all)
SndMsg  pshs    d,y
        ldy     #msgsfx
sn_lp   lda     2,y
        beq     sn_x
        cmpx    ,y
        beq     sn_hit
        leay    3,y
        bra     sn_lp
sn_hit  jsr     Sfx
sn_x    puls    d,y,pc

* --- sfx begin (generated by tools/sfx.py) ---
* each sound: parts of ticks, step, step change, volume, volume
* drop, noise; 0 ends it
sfxtab  fdb     sx_creak,sx_creak,sx_hurt,sx_pickup,sx_step,sx_rattle,sx_thud,sx_knock,sx_hit,sx_swish,sx_hurt,sx_dies,sx_pickup,sx_found,sx_fizzle,sx_step
sx_creak
        fcb     6,24,117,255,12,84,4,0
        fcb     5,18,192,0,209,76,4,0
        fcb     12,22,212,255,30,68,4,0
        fcb     0
sx_rattle
        fcb     3,195,172,0,0,108,24,1
        fcb     3,0,21,0,0,0,0,0
        fcb     3,195,172,0,0,108,24,1
        fcb     3,0,21,0,0,0,0,0
        fcb     5,163,15,0,0,96,20,1
        fcb     0
sx_thud
        fcb     12,7,86,255,178,120,8,0
        fcb     0
sx_knock
        fcb     4,13,11,255,48,108,28,0
        fcb     6,0,21,0,0,0,0,0
        fcb     4,13,11,255,48,108,28,0
        fcb     0
sx_hit
        fcb     5,130,115,239,178,120,20,1
        fcb     8,10,153,255,73,96,12,0
        fcb     0
sx_swish
        fcb     15,73,96,11,106,48,4,1
        fcb     0
sx_hurt
        fcb     18,19,145,255,82,120,8,0
        fcb     0
sx_dies
        fcb     32,34,62,255,21,112,4,0
        fcb     0
sx_pickup
        fcb     7,71,191,0,0,88,4,0
        fcb     12,107,159,0,0,88,8,0
        fcb     0
sx_found
        fcb     7,53,207,0,0,88,4,0
        fcb     7,71,191,0,0,88,4,0
        fcb     13,89,175,0,0,88,8,0
        fcb     0
sx_fizzle
        fcb     40,244,151,250,179,80,4,1
        fcb     0
sx_step
        fcb     3,73,96,242,106,24,8,1
        fcb     0
* the notes' phase steps, C1 to C6 (0: a rest)
notes   fdb     0
        fdb     683,723,766,812,860,911,965,1023,1084,1148,1216,1289
        fdb     1365,1446,1532,1623,1720,1822,1931,2045,2167,2296,2432,2577
        fdb     2730,2893,3065,3247,3440,3644,3861,4091,4334,4592,4865,5154
        fdb     5461,5785,6129,6494,6880,7289,7722,8182,8668,9184,9730,10308
        fdb     10921,11571,12259,12987,13760,14578,15445,16363,17336,18367,19459,20616
        fdb     21842
* tdown: parts of ticks, tune note, bass note; 0: the end
tdown
        fcb     16,34,15
        fcb     16,255,255
        fcb     16,35,255
        fcb     16,34,15
        fcb     32,255,255
        fcb     16,30,10
        fcb     16,255,255
        fcb     16,29,255
        fcb     16,27,10
        fcb     32,255,255
        fcb     48,0,15
        fcb     48,255,255
        fcb     0
* tdeath: parts of ticks, tune note, bass note; 0: the end
tdeath
        fcb     72,39,15
        fcb     72,37,255
        fcb     144,35,11
        fcb     72,34,6
        fcb     72,30,255
        fcb     144,27,15
        fcb     0
* twin: parts of ticks, tune note, bass note; 0: the end
twin
        fcb     28,39,15
        fcb     14,43,255
        fcb     42,46,22
        fcb     28,48,20
        fcb     14,46,255
        fcb     42,51,15
        fcb     28,50,22
        fcb     14,48,255
        fcb     42,46,17
        fcb     84,51,15
        fcb     0
* --- sfx end ---
* --- sfxmsg begin (generated by tools/sfx.py) ---
* each sound's sample (0: none), from sound 0
pcmof   fcb     0,22,23,25,29,30,26,5,27,1,4,24,10,6,9,28,7
* messages and the sound each plays (SndMsg); 0 ends
msgsfx
        fdb     m_open
        fcb     1
        fdb     m_unlock
        fcb     2
        fdb     m_locked
        fcb     6
        fdb     m_bump
        fcb     7
        fdb     m_hollow
        fcb     8
        fdb     m_youhit
        fcb     9
        fdb     m_swing
        fcb     10
        fdb     m_ymiss
        fcb     10
        fdb     m_miss
        fcb     10
        fdb     m_hits
        fcb     11
        fdb     m_trap
        fcb     3
        fdb     m_dies
        fcb     12
        fdb     m_key
        fcb     13
        fdb     m_take
        fcb     13
        fdb     m_pot
        fcb     13
        fdb     m_torch
        fcb     4
        fdb     m_secret
        fcb     14
        fdb     m_found
        fcb     14
        fdb     m_spot
        fcb     14
        fdb     m_out
        fcb     15
        fdb     m_lower
        fcb     5
        fdb     m_flick
        fcb     5
        fdb     m_fwd
        fcb     16
        fdb     m_back
        fcb     16
        fdb     m_avoid
        fcb     16
        fdb     0
        fcb     0
* --- sfxmsg end ---
lowtop
        dephase
lowend

* the tunes (read where they load: only played before the first level
* is made over them)
* --- tunes begin (generated by tools/sfx.py) ---
* tdread: parts of ticks, tune note, bass note; $FF: again
tdread
        fcb     20,0,15
        fcb     20,255,255
        fcb     20,255,15
        fcb     60,255,255
        fcb     20,39,15
        fcb     20,255,255
        fcb     20,255,15
        fcb     20,255,255
        fcb     40,42,255
        fcb     20,41,15
        fcb     20,255,255
        fcb     20,255,15
        fcb     60,255,255
        fcb     20,0,10
        fcb     20,255,255
        fcb     20,255,10
        fcb     60,255,255
        fcb     20,39,15
        fcb     20,255,255
        fcb     20,255,15
        fcb     20,255,255
        fcb     40,38,255
        fcb     20,39,10
        fcb     20,255,255
        fcb     20,255,10
        fcb     60,255,255
        fcb     20,0,15
        fcb     20,255,255
        fcb     20,255,15
        fcb     60,255,255
        fcb     20,35,15
        fcb     20,255,255
        fcb     20,255,15
        fcb     20,255,255
        fcb     40,34,255
        fcb     20,32,11
        fcb     20,255,255
        fcb     20,255,11
        fcb     60,30,255
        fcb     20,29,10
        fcb     20,255,255
        fcb     20,255,10
        fcb     20,255,255
        fcb     40,26,255
        fcb     20,27,15
        fcb     20,255,255
        fcb     20,255,15
        fcb     60,255,255
        fcb     20,0,15
        fcb     20,255,255
        fcb     20,255,15
        fcb     60,255,255
        fcb     $FF
* --- tunes end ---
********************************************************************
* TitleScreen: the start screen. DUNGEON in big block letters (with
* a shadow) over E S C A P E, a lit doorway between two torches, and a key to begin.
* How long you take to press it seeds the dice. It lives in the
* one-shot area (see the sound player): it is shown only before the
* first level is built over it.
********************************************************************
* GimeIni: set up the GIME (start only, so in the one-shot area)
GimeIni
* the video registers first: they count once INIT0 leaves CoCo 2
* mode, so the picture changes in one go; the colours last
        lda     #$80            graphics mode, 1 scan line per row
        sta     $FF98
        lda     #$3E            200 lines, 160 bytes/row, 16 colours
        sta     $FF99
        clr     $FF9A           black border
        clr     $FF9C           no vertical fine scroll
        ldd     #$C000          video start = $60000 / 8 (screen A)
        std     $FF9D
        clr     $FF9F           no HVEN, no horizontal offset
        lda     #$5C            CoCo 3 mode, MMU on, FExx constant,
        sta     $FF90           GIME FIRQs on (timer and VBORD: the
*                               split and the sound)
        clr     $FF91           MMU task 0; the timer on the line clock
        clr     $FF92           no GIME IRQs
        clr     $FF93           no GIME FIRQs
        lda     #$39            $2000-$5FFF: the normal RAM pages
        sta     $FFA1           (view buffer, map, stack)
        inca
        sta     $FFA2
        lda     #$30            physical pages $30-$33 ($60000-$67FFF)
        sta     $FFA3           -> logical $6000-$DFFF (the screen)
        inca
        sta     $FFA4
        inca
        sta     $FFA5
        inca
        sta     $FFA6

        ldx     #palette        load all 16 palette registers
        ldu     #$FFB0
pal_lp  lda     ,x+
        sta     ,u+
        cmpu    #$FFC0
        bne     pal_lp

        rts


* PcmChk: did PcmLoad read every sample? (plstage 5)
PcmChk  lda     plstage
        cmpa    #5
        bne     pc_x
        inc     pcmok
pc_x    rts

* PcmLoad: read SOUNDS.DAT (the sampled sounds, tools/pcm.py) from the
* disk the game came from into page PCMPG, through Disk BASIC's DSKCON,
* first thing at start (BASIC's low RAM is still intact). Track 17
* holds the FAT (sector 2) and the directory (3-11); a file is a chain
* of granules, 9 sectors each, two to a track. No Disk BASIC, or no
* such file, and the game makes do with its synthesized sounds.
* (Disk BASIC's RAM from $0800 holds what its NMI needs to finish a
* read, so only its sector buffers at $0600-$07FF are used.)
DCOPC   equ     $EA             DSKCON: operation (2 read), drive,
DCDRV   equ     $EB
DCTRK   equ     $EC             track, sector, buffer, status
DCSEC   equ     $ED
DCBPT   equ     $EE
DCSTA   equ     $F0
* LoadScr: the game's screen, cleared, with the title's picture on it
* and an empty bar, where PRESS ANY KEY will be, that fills as the
* samples load (pl_bar).
* Disk BASIC's pages go back afterwards: it still has the reading to do
LoadScr jsr     MapFront        screen A at $6000 (back is 1, B, as
*                               it loaded)
        jsr     ToBuffer
        inc     jrep            (no journal: it loaded as 0)
        clr     scok
        clr     rx              all black
        clr     ry
        ldd     #160*256+200    (200 lines: the 5th page stays free)
        std     rw
        clr     rc
        jsr     FillRect
        jsr     WaitVBL         (at the top of a frame)
        jsr     GimeIni         then show it (the 320 screen, A), and
*                               only then build the font: it goes in
*                               BASIC's text screen ($0400), which
*                               was what showed till now
        jsr     FontSp
        jsr     TitlePic
        lda     #BARX           the bar, empty
        sta     rx
        lda     #BARY
        sta     ry
        lda     #BARW
        sta     rw
        lda     #BARH
        sta     rh
        lda     #$55
        sta     rc
        jsr     FillRect
        ldx     #$FFA3          BASIC's pages back
        lda     #$3B
ls_pg   sta     ,x+
        inca
        cmpa    #$40
        bne     ls_pg
        rts
TSX     equ     32              the title's picture: centred (bytes)
BARX    equ     TSX+28          the loading bar: where PRESS ANY KEY
BARY    equ     115             goes (bytes, lines); its lines all in
BARW    equ     40              the screen's third page, at $A000
BARH    equ     4               while drawn (slot 5)
PcmLoad ldd     BTMAG           booted (DUNGEON.BIN): the screen is
        cmpd    #$A55A          up and the sounds read; else (GAME.BIN
        beq     pl_bt           LOADMed itself) the loading screen
        jsr     LoadScr
pl_bt   ldd     $C000           Disk BASIC starts "DK"
        cmpd    #$444B
        lbne    pl_x
        inc     plstage         (how far it got: 5 = all read)
        lda     #$37            for saving later: Disk BASIC's own
        sta     $FFA1           page (at $C000) copied to page $37,
        ldx     #$C000          and what its disk routine keeps in
        ldu     #$2000          RAM, into the image of LOW2 (still in
pl_cpy  ldd     ,x++            the view data, at $6000)
        std     ,u++
        cmpx    #$E000
        blo     pl_cpy
        lda     #$39
        sta     $FFA1
        ldx     #$097E
        ldu     #dbstash+L2IMG
        ldb     #12
pl_kp   lda     ,x+
        sta     ,u+
        decb
        bne     pl_kp
        ldd     $0109           its NMI handler: the jump BASIC's
        std     dbnmi+L2IMG     vector at $FEFD goes to, at $0109
        lda     $010B           (which the game uses): the jump goes
        sta     dbnmi+2+L2IMG   straight in $FEFD while saving
        lda     DCDRV
        sta     dbdrv+L2IMG
        inc     dskok+L2IMG
        ldd     BTMAG           booted: how far the boot got with the
        cmpd    #$A55A          sounds, and nothing more to read
        bne     pl_512
        clr     BTMAG
        lda     BTMAG+2
        sta     plstage
        lbra    pl_x
pl_512  lda     #$30            512K? (on 128K page $00 is $30 again)
        sta     $FFA1
        clr     $2000
        lda     #PCMPG
        sta     $FFA1
        lda     #$A5
        sta     $2000
        lda     #$30
        sta     $FFA1
        lda     $2000
        ldb     #$39
        stb     $FFA1
        tsta
        lbne    pl_x
        inc     plstage
        ldx     #$0600          the FAT, to $0600 (Disk BASIC's own
*                               sector buffers, $0600-$07FF: the rest
*                               of its RAM, the NMI's return among it,
*                               must be left alone)
        ldb     #2
        jsr     pl_rd
        lbne    pl_x
        inc     plstage
        ldb     #3              the directory, a sector at a time
pl_dir  ldx     #$0700
        jsr     pl_rd
        lbne    pl_x
pl_ent  lda     ,x              (0: deleted; $FF: the end)
        lbeq    pl_nx
        inca
        lbeq    pl_x
        ldu     #pl_nam
        pshs    x
        ldb     #11
pl_cmp  lda     ,x+
        cmpa    ,u+
        lbne    pl_ne
        decb
        bne     pl_cmp
        puls    x
        inc     plstage
        pshs    x               found: count its sectors, for the bar
        ldb     13,x            (9 a granule; the last, from the FAT)
        ldx     #$0600
        ldu     #0
pl_ct   lda     b,x
        cmpa    #$C0
        bhs     pl_ct1
        leau    9,u
        tfr     a,b
        bra     pl_ct
pl_ct1  anda    #$1F
        leau    a,u
        cmpu    #NPCMPG*32      (no more than the pages hold)
        bls     pl_ct2
        ldu     #NPCMPG*32
pl_ct2  stu     pltot
        puls    x
        ldb     13,x            found: its first granule
        lda     #PCMPG          into the pages from PCMPG, each at
        sta     pl_pg           $2000 in turn
        sta     $FFA1
        ldy     #$2000
pl_gr   pshs    b               a granule: its track and sector
        lsrb
        cmpb    #17             (track 17, the directory's, skipped)
        blo     pl_g1
        incb
pl_g1   stb     DCTRK
        lda     ,s
        anda    #1
        ldb     #9
        mul
        incb
        stb     DCSEC
        puls    b
        ldx     #$0600          what follows it, from the FAT
        lda     b,x
        ldb     #9              sectors in it: 9, or for the last
        cmpa    #$C0            ($C0 + n) n
        blo     pl_s
        tfr     a,b
        andb    #$1F
pl_s    pshs    a,b
pl_sec  cmpy    #$4000          a page full: the next
        blo     pl_s1
        lda     pl_pg
        inca
        cmpa    #PCMPG+NPCMPG   (no more than that)
        bhs     pl_end
        sta     pl_pg
        sta     $FFA1
        ldy     #$2000
pl_s1   bsr     pl_bar          the bar, a sector on
        tfr     y,x
        ldb     DCSEC
        bsr     pl_rd1
        bne     pl_end
        leay    256,y
        inc     DCSEC
        dec     1,s
        bne     pl_sec
        puls    a,b
        tfr     a,b             the next granule
        cmpa    #$C0
        blo     pl_gr
        inc     plstage
        bra     pl_dn
pl_end  leas    2,s
pl_dn   lda     #$39
        sta     $FFA1
pl_x    orcc    #$50            (in case DSKCON let interrupts in)
        clr     $FF40           the disk controller quiet: motor off,
        lda     #$3B            no NMI from it; and should one come,
        sta     $FEFD           it returns at once (RTI), as Disk
        rts                     BASIC's handler won't be there
pl_ne   puls    x
pl_nx   leax    32,x
        cmpx    #$0800
        lblo    pl_ent
        ldb     DCSEC
        incb
        cmpb    #12
        lblo    pl_dir
        bra     pl_x
* read sector B of track 17 (pl_rd) or of DCTRK (pl_rd1) to X; Z set if
* all went well
pl_rd   lda     #17
        sta     DCTRK
pl_rd1  stb     DCSEC
        stx     DCBPT
        lda     #2
        sta     DCOPC
        pshs    x,y,u
        ldx     $C004
        jsr     ,x
        puls    x,y,u
        tst     DCSTA
        rts
pl_pg   rmb     1
* pl_bar: a sector more read; the bar grows by BARW/pltot bytes
* (whole bytes, as the sum passes pltot), drawn in screen A's third
* page, put in slot 5 a moment (Disk BASIC's page $3D is there)
pl_bar  ldd     placc
        addd    #BARW
pb_lp   cmpd    pltot
        blo     pb_x
        subd    pltot
        pshs    cc,d,x          (no interrupt while BASIC's page is
        orcc    #$50            out: DSKCON may have let them in)
        lda     #$32
        sta     $FFA5
        ldx     #$6000+BARY*160+BARX
        ldb     plcol
        abx
        lda     #$BB            yellow
        sta     ,x
        sta     160,x
        sta     320,x
        sta     480,x
        lda     #$3D
        sta     $FFA5
        inc     plcol
        puls    cc,d,x
        bra     pb_lp
pb_x    std     placc
        rts
placc   fdb     0
pltot   fdb     1               (sectors in SOUNDS.DAT, at most what
plcol   fcb     0               fits: set once it's found)
plstage fcb     0
pl_nam  fcc     "SOUNDS  DAT"


TitleScreen
        jsr     ToBuffer
        bsr     TitlePic
        jsr     PrintAt
        fcb     TSX+28,113,10,0
        fcc     "PRESS ANY KEY"
        fcb     0
        jsr     Present
        ldx     #tdread         something dreadful, till a key,
        clrb                    while the torches burn
        jsr     Music
        ldx     #TsFlame
        stx     akhook
        jsr     AnyKey
        ldx     #0
        stx     akhook
        inc     jfill           the panel's place black again on both
        ldu     #rects+5        screens (journalled): the picture
        jsr     DrawRects       covered part of it
        clr     jfill
        jmp     SndOff
* TitlePic: the title's picture in the view (also the loading screen's)
TitlePic
        clr     rx              all the graphics black (the panel's
        clr     ry              too: the picture is centred)
        lda     #160
        sta     rw
        lda     #VIEWH
        sta     rh
        clr     rc
        jsr     FillRect
        ldd     #(TSX+1)*256+2  the shadow, one byte right, 2 rows down
        ldx     #$5500
        jsr     ts_let
        ldd     #TSX*256        then the letters, tan
        ldx     #$EE00
        jsr     ts_let
        jsr     PrintAt         under it, ESCAPE
        fcb     TSX+31,40,11,0
        fcc     "E S C A P E"
        fcb     0
        ldu     #tsdoor         the doorway and torches
        jsr     DrawRects
        jsr     PrintAt
        fcb     TSX+15,98,4,0
        fcc     "TANDY COLOR COMPUTER 3"
        fcb     0
        rts
* TsFlame: every 8/60 s the torches' flames change, drawn on the
* screen being shown (the right one a frame behind the left)
TsFlame inc     tsfc
        lda     tsfc
        anda    #7
        bne     tf_x
        lda     tsfc
        lsra
        lsra
        lsra
tf_m    cmpa    #3
        blo     tf_1
        suba    #3
        bra     tf_m
tf_1    ldx     #tsfl
        lsla
        ldu     a,x
        pshs    u
        jsr     MapFront
        jsr     ToBuffer
        puls    u
        jsr     DrawRects
        jsr     MapBack
tf_x    rts
tsfl    fdb     tsf0,tsf1,tsf2
* draw the letter list at offset A (bytes), B (rows) in colour X high
ts_let  std     tsoff
        tfr     x,d
        sta     tscol
        ldu     #shtitle
ts_lp   lda     ,u
        cmpa    #$FF
        beq     ts_rts
        adda    tsoff
        sta     rx
        lda     1,u
        adda    tsoff+1
        sta     ry
        ldd     2,u
        sta     rw
        stb     rh
        lda     tscol
        sta     rc
        pshs    u
        jsr     FillRect
        puls    u
        leau    4,u
        bra     ts_lp
ts_rts  rts

tsf0   fcb     TSX+29,57,4,13,$44
        fcb     TSX+29,62,4,8,$DD
        fcb     TSX+30,64,2,5,$BB
        fcb     TSX+30,59,2,3,$DD
        fcb     TSX+63,57,4,13,$44
        fcb     TSX+63,63,4,7,$DD
        fcb     TSX+64,65,2,4,$BB
        fcb     TSX+65,60,1,3,$DD
        fcb     TSX+64,61,1,2,$BB
        fcb     $FF
tsf1   fcb     TSX+29,57,4,13,$44
        fcb     TSX+29,63,4,7,$DD
        fcb     TSX+30,65,2,4,$BB
        fcb     TSX+31,60,1,3,$DD
        fcb     TSX+30,61,1,2,$BB
        fcb     TSX+63,57,4,13,$44
        fcb     TSX+63,61,4,9,$DD
        fcb     TSX+64,63,2,6,$BB
        fcb     TSX+64,58,1,3,$DD
        fcb     TSX+65,59,1,2,$DD
        fcb     $FF
tsf2   fcb     TSX+29,57,4,13,$44
        fcb     TSX+29,61,4,9,$DD
        fcb     TSX+30,63,2,6,$BB
        fcb     TSX+30,58,1,3,$DD
        fcb     TSX+31,59,1,2,$DD
        fcb     TSX+63,57,4,13,$44
        fcb     TSX+63,62,4,8,$DD
        fcb     TSX+64,64,2,5,$BB
        fcb     TSX+64,59,2,3,$DD
        fcb     $FF
tsdoor  fcb     TSX+28,48,40,46,$44     a stone wall
        fcb     TSX+28,48,40,1,$55      its top edge
        fcb     TSX+40,56,16,38,$EE     the doors (two leaves, as in the
        fcb     TSX+40,56,16,1,$00      game: barred windows, iron knobs)
        fcb     TSX+48,56,1,38,$0E
        fcb     TSX+42,61,4,8,$00
        fcb     TSX+42,61,3,8,$0E
        fcb     TSX+50,61,4,8,$00
        fcb     TSX+50,61,3,8,$0E
        fcb     TSX+46,75,1,4,$00
        fcb     TSX+50,75,1,4,$00
        fcb     TSX+30,70,2,10,$EE      torch handles
        fcb     TSX+64,70,2,10,$EE
        fcb     TSX+29,62,4,8,$DD       flames
        fcb     TSX+63,62,4,8,$DD
        fcb     TSX+30,64,2,5,$BB
        fcb     TSX+64,64,2,5,$BB
        fcb     $FF
shtitle
        fcb     7,10,8,4
        fcb     7,14,2,20
        fcb     15,14,2,20
        fcb     7,34,8,4
        fcb     19,10,2,24
        fcb     27,10,2,24
        fcb     21,34,6,4
        fcb     31,10,2,4
        fcb     39,10,2,12
        fcb     31,14,4,4
        fcb     31,18,2,20
        fcb     35,18,2,4
        fcb     37,22,4,4
        fcb     39,26,2,12
        fcb     45,10,8,4
        fcb     43,14,2,20
        fcb     47,22,6,4
        fcb     51,26,2,8
        fcb     45,34,8,4
        fcb     55,10,10,4
        fcb     55,14,2,8
        fcb     55,22,8,4
        fcb     55,26,2,8
        fcb     55,34,10,4
        fcb     69,10,6,4
        fcb     67,14,2,20
        fcb     75,14,2,20
        fcb     69,34,6,4
        fcb     79,10,2,4
        fcb     87,10,2,12
        fcb     79,14,4,4
        fcb     79,18,2,20
        fcb     83,18,2,4
        fcb     85,22,4,4
        fcb     87,26,2,12
        fcb     $FF

tuneend
********************************************************************
* LOW3: the split screen, resident at $0800 (copied there at start
* from here, the one-shot area; its start-up and test code is in the
* view work page, see far6img).
*
* The screen: graphics lines 0 to SPLIT-1, then TROWS text rows of
* 80 columns down to line 199. The GIME reads the screen start once a
* frame, so each screen's text rows follow its graphics lines in
* memory ($65000 for A, $7B000 for B). At VBORD the graphics mode goes
* back in; on the line before the split a timer FIRQ (FirqS) waits for
* that line's HBORD and writes the text mode in the border, as in
* split-demo v0.1.1: 1 line a row, then mid-line 8 lines a row. (40
* columns were tried: on a GIME87 any width change near the split
* either moved the text or spoilt its first line; test/split40 on the
* split40-test branch.)
*
* The timer runs on the line clock and times the sound as well: a
* sound's FIRQ comes every per lines (PSYN for the synthesizer, 2 or 3
* for samples), free-running, so the samples stay evenly spaced. The
* split falls on the sound's event at or before its line (scnt events
* on), and FirqS waits the sm lines left with SYNC on HBORD. With no
* sound the timer is restarted at each VBORD with the split's line.
* A sound starts or stops being timed only at a VBORD (SndQ, SndEnd).
********************************************************************
low3img
        phase   LOW3
* FqSlow: from a sound FIRQ, A = the FIRQ flags (not the timer
* alone). D is saved in fsv.
FqSlow  bita    #$08            VBORD?
        lbeq    fs_t
        ldb     sndq            restart the timer first (its count
        orb     sndq+1          starts in this line): for a sound
        beq     fs_r0           waiting, or the split with none
        ldb     sqrn            (only D is saved here)
        stb     $FF95
        clr     $FF94
        ldb     sqrl            (the periods after the first)
        bra     fs_r1
fs_r0   ldb     rstn
        beq     fs_nr
        stb     $FF95
        clr     $FF94
        ldb     rstl
fs_r1   stb     $FF95
        ldb     $FF93           a tick of the old count that came after
*                               $FF93 was read (above, at the FIRQ's
*                               start) but before this restart: dropped.
*                               Kept, it was taken for the new count's
*                               first (the split a tick early all
*                               through a sound) or, after a sound,
*                               went straight to FirqS: the split at
*                               this VBORD, and the next frame all text.
*                               On a real GIME87 the timer's ticks come
*                               late enough in a line to land there.
fs_nr   pshs    a,x
        inc     vbcnt
        ldd     vmode           the graphics mode for the next frame
        std     $FF98
        ldx     sndq            a sound waiting: it starts now
        beq     fs_nq
        stx     $FEF5
        stx     sndvec
        ldx     sndqt
        stx     sndv
        ldx     #0
        stx     sndq
        lda     sndqp           its period, and from ptab (worked
        sta     per             out beforehand: no time for it here,
        ldx     #ptab-8         where every event counts): a frame
        lsla                    in periods, and lines over; the
        lsla                    split's event and the lines after it
        leax    a,x
        ldd     ,x
        std     frq
        ldd     2,x
        sta     scnt
        stb     sm
        clr     dadj
        clr     rstn            (it runs free from now)
        puls    a,x
        bra     fs_rti          (a timer flag here was the old one's)
fs_nq   tst     per
        beq     fs_sil
        ldx     sndv            a sound has ended: no sound from the
        cmpx    #FirqNT         next VBORD (this frame's split is
        bne     fs_vx           still on its events)
        clr     per
        bsr     SilRst
        bra     fs_vx
fs_sil  clr     sm              no sound: the restart above timed the
        tst     spon            split
        beq     fs_vx
        ldx     #FirqS
        stx     $FEF5
fs_vx   puls    a,x
fs_t    bita    #$20            the timer too?
        beq     fs_rti
        fcb     $6E,$9F         JMP [sndv]
        fdb     sndv
fs_rti  ldd     <fsv
        rti

* SilRst: with no sound, restart the timer at each VBORD so that it
* comes on the line before the split (split-demo's reload)
SilRst  lda     #SPLIT+TOFF
        adda    adj
        suba    cald
        sta     rstn
        lda     #$FF            (and not again before the next VBORD)
        sta     rstl
        rts

* FirqS: the split's timer event, at the start of the line sm lines
* before the one the text starts after. HBORD's FIRQ goes on (it
* only wakes the SYNCs) and the timer's flag off, both before this
* line's HBORD, about 102 CPU cycles from its start (817 dots of
* 14.318 MHz after HS, XRoar's GIME87): up to 20 for the instruction
* it came in, 10 to come in, 4 for the jump at $FEF4 and 17 here.
FirqS   std     <fsv
        lda     #$38            HBORD, timer, VBORD
        sta     $FF93
        lda     $FF93           (clears the timer's flag)
        bita    #$08            a VBORD: no split came (see FqSlow)
        bne     fz_vb
        ldb     sm              lines to wait first
        beq     fz_1
fz_w    fcb     $13             SYNC: an HBORD
        lda     $FF93
        decb
        bne     fz_w
fz_1    ldd     #TXTM
        fcb     $13             SYNC: this line's HBORD
        std     $FF98           text from the next line on (in the border)
        ldb     #4              about 30 cycles on, in the middle of
fz_dl   decb                    the first text line: 8 lines a row
        bne     fz_dl
        lda     #TXTLPR
        sta     $FF98
        lda     #$28            HBORD off again (its flag too)
        sta     $FF93
        lda     $FF93           the next tick may be here already (it
        anda    #$20            comes while the split waits, with 2
        sta     fzt             lines a tick): counted now, it can't
*                               fold into a second (its sample is lost)
        bra     fz_bk
fz_vb   ldb     #$28
        stb     $FF93
        pshs    a               (only D is saved: no X here)
        ldd     sndvec
        std     $FEF5
        puls    a
        jmp     FqSlow
* FirqZ: the split's event with the split off
FirqZ   std     <fsv
        clr     fzt
        lda     $FF93
        bita    #$08
        bne     fz_vb
fz_bk   ldd     sndvec          the sound's FIRQ back
        std     $FEF5
        lda     per             a sound: its event for the next split
        beq     fz_go           is the frame's lines on
        lda     sm
        adda    frr
        adda    dadj
        clr     dadj
        ldb     frq
fz_m1   tsta
        bpl     fz_m2
        adda    per
        decb
        bra     fz_m1
fz_m2   cmpa    per
        blo     fz_m3
        suba    per
        incb
        bra     fz_m2
fz_m3   sta     sm
        tst     fzt             (a tick already taken: one less)
        beq     fz_m4
        decb
fz_m4   tfr     b,a             (the timer part counts this one too)
fz_go   sta     scnt
        fcb     $6E,$9F         JMP [sndv]
        fdb     sndv

* FirqN: no sound (its timer part counts the events, as the others)
FirqN   std     <fsv
        lda     $FF93
        anda    #$3F
        cmpa    #$20
        lbne    FqSlow
FirqNT  dec     scnt
        bne     fn_x
        ldd     splv
        std     $FEF5
fn_x    ldd     <fsv
        rti

* SndEnd: a sound's FIRQ, its sound over (D saved in fsv). If this
* event put the split's FIRQ in the vector, it stays (it puts sndvec
* back after it)
SndEnd  ldd     #FirqN
        std     sndvec
        ldd     $FEF5
        cmpd    #FirqS
        beq     se_1
        cmpd    #FirqZ
        beq     se_1
        ldd     #FirqN
        std     $FEF5
se_1    ldd     #FirqNT
        std     sndv
        ldd     <fsv
        rti

* SndStop: what's playing stops now; at the next VBORD the timer
* goes back to the split alone. Keeps all. Interrupts are off only
* for the vector's change: a long while off could hold the split's
* FIRQ up past its HBORD; each other store is one instruction, in
* an order that any FIRQ between them can take.
SndStop pshs    d,x,cc
        ldx     #0              no sound waiting
        stx     sndq
        ldx     #FirqN          what a split puts back after it
        stx     sndvec
        orcc    #$50
        ldx     $FEF5
        cmpx    #FirqS          (the split's FIRQ stays: it puts
        beq     so_1            sndvec back)
        cmpx    #FirqZ
        beq     so_1
        ldx     #FirqN
        stx     $FEF5
so_1    puls    cc
        pshs    cc
        ldx     #FirqNT
        stx     sndv
        tst     per
        bne     so_2
        jsr     SilRst
        bra     so_3
so_2    clr     rstn            (its events run on to the VBORD)
so_3    lda     #$80
        sta     $FF20
        puls    d,x,cc,pc

* SndQ: start the sound whose FIRQ is X (its timer part Y) at the
* next VBORD, a sample every A lines (3 at least on a 1986 GIME).
* The timer restarts there: its first event 4 lines on. sndq goes
* in last (one store): VBORD takes the rest only when it's set
SndQ    sty     sndqt
        ldb     cald
        addb    #2
        pshs    b
        cmpa    ,s+
        bhs     sq_1
        tfr     b,a
sq_1    sta     sndqp
        deca
        suba    cald
        sta     sqrl
        lda     #3
        suba    cald
        sta     sqrn
        stx     sndq
        rts

* Far6: run the routine at X in the view work page (there at $C000
* for it, see far6img); A and B in and out. Slot 6 goes back as
* MapBack has it (the MMU isn't read back: see TxPgs)
Far34   pshs    d               the same for the level generator, in
        lda     #FARPG          page $34 (see far34img)
        bra     f6_go
Far6    pshs    d
        lda     #DATAPG2
f6_go   sta     $FFA6
        ldd     ,s
        jsr     ,x
        std     ,s
        ldx     #scrpg
        lda     back
        lda     a,x
        adda    #3
        sta     $FFA6
        puls    d,pc
low3top
        dephase
low3end

* The font (ASCII $20-$5F), in the one-shot area too: it is split
* into FONT2 at start-up.
* --- font begin (generated by tools/genfont.py) ---
* the GIME's text shapes in 6-pixel cells: 8 rows a character, leftmost pixel in bit 7
font
        fcb     $00,$00,$00,$00,$00,$00,$00,$00   ' '
        fcb     $20,$20,$20,$20,$20,$00,$20,$00   '!'
        fcb     $50,$50,$50,$00,$00,$00,$00,$00   '"'
        fcb     $50,$50,$F8,$50,$F8,$50,$50,$00   '#'
        fcb     $20,$78,$A0,$70,$28,$F0,$20,$00   '$'
        fcb     $C0,$C8,$10,$20,$40,$98,$18,$00   '%'
        fcb     $40,$A0,$A0,$40,$A8,$90,$68,$00   '&'
        fcb     $20,$20,$40,$00,$00,$00,$00,$00   "'"
        fcb     $10,$20,$40,$40,$40,$20,$10,$00   '('
        fcb     $40,$20,$10,$10,$10,$20,$40,$00   ')'
        fcb     $00,$20,$A8,$70,$70,$A8,$20,$00   '*'
        fcb     $00,$20,$20,$F8,$20,$20,$00,$00   '+'
        fcb     $00,$00,$00,$00,$00,$20,$20,$40   ','
        fcb     $00,$00,$00,$F8,$00,$00,$00,$00   '-'
        fcb     $00,$00,$00,$00,$00,$00,$20,$00   '.'
        fcb     $00,$08,$10,$20,$40,$80,$00,$00   '/'
        fcb     $70,$88,$98,$A8,$C8,$88,$70,$00   '0'
        fcb     $20,$60,$20,$20,$20,$20,$70,$00   '1'
        fcb     $70,$88,$08,$70,$80,$80,$F8,$00   '2'
        fcb     $70,$88,$08,$10,$08,$88,$70,$00   '3'
        fcb     $10,$30,$50,$90,$F8,$10,$10,$00   '4'
        fcb     $F8,$80,$F0,$08,$08,$88,$70,$00   '5'
        fcb     $70,$80,$80,$F0,$88,$88,$70,$00   '6'
        fcb     $F8,$08,$10,$20,$40,$80,$80,$00   '7'
        fcb     $70,$88,$88,$70,$88,$88,$70,$00   '8'
        fcb     $70,$88,$88,$70,$08,$08,$70,$00   '9'
        fcb     $00,$00,$20,$00,$00,$20,$00,$00   ':'
        fcb     $00,$00,$20,$00,$00,$20,$20,$40   ';'
        fcb     $10,$20,$40,$80,$40,$20,$10,$00   '<'
        fcb     $00,$00,$F8,$00,$F8,$00,$00,$00   '='
        fcb     $40,$20,$10,$08,$10,$20,$40,$00   '>'
        fcb     $70,$88,$08,$10,$20,$00,$20,$00   '?'
        fcb     $70,$88,$08,$68,$98,$98,$70,$00   '@'
        fcb     $20,$50,$88,$88,$F8,$88,$88,$00   'A'
        fcb     $F0,$48,$48,$70,$48,$48,$F0,$00   'B'
        fcb     $70,$88,$80,$80,$80,$88,$70,$00   'C'
        fcb     $F0,$48,$48,$48,$48,$48,$F0,$00   'D'
        fcb     $F8,$80,$80,$E0,$80,$80,$F8,$00   'E'
        fcb     $F8,$80,$80,$E0,$80,$80,$80,$00   'F'
        fcb     $70,$88,$80,$80,$98,$88,$70,$00   'G'
        fcb     $88,$88,$88,$F8,$88,$88,$88,$00   'H'
        fcb     $70,$20,$20,$20,$20,$20,$70,$00   'I'
        fcb     $08,$08,$08,$08,$08,$88,$70,$00   'J'
        fcb     $88,$90,$A0,$C0,$A0,$90,$88,$00   'K'
        fcb     $80,$80,$80,$80,$80,$80,$F8,$00   'L'
        fcb     $88,$D8,$A8,$A8,$88,$88,$88,$00   'M'
        fcb     $88,$88,$C8,$A8,$98,$88,$88,$00   'N'
        fcb     $70,$88,$88,$88,$88,$88,$70,$00   'O'
        fcb     $F0,$88,$88,$F0,$80,$80,$80,$00   'P'
        fcb     $70,$88,$88,$88,$A8,$90,$68,$00   'Q'
        fcb     $F0,$88,$88,$F0,$A0,$90,$88,$00   'R'
        fcb     $70,$88,$80,$70,$08,$88,$70,$00   'S'
        fcb     $F8,$20,$20,$20,$20,$20,$20,$00   'T'
        fcb     $88,$88,$88,$88,$88,$88,$70,$00   'U'
        fcb     $88,$88,$88,$50,$50,$20,$20,$00   'V'
        fcb     $88,$88,$88,$88,$A8,$D8,$88,$00   'W'
        fcb     $88,$88,$50,$20,$50,$88,$88,$00   'X'
        fcb     $88,$88,$50,$20,$20,$20,$20,$00   'Y'
        fcb     $F8,$08,$10,$20,$40,$80,$F8,$00   'Z'
        fcb     $70,$40,$40,$40,$40,$40,$70,$00   '['
        fcb     $00,$80,$40,$20,$10,$08,$00,$00   '\\'
        fcb     $70,$10,$10,$10,$10,$10,$70,$00   ']'
        fcb     $20,$70,$A8,$20,$20,$20,$20,$00   '^'
        fcb     $00,$20,$40,$F8,$40,$20,$00,$00   '_'
* --- font end ---
imgend

********************************************************************
* Boot: what LOADM"DUNGEON" loads (DUNGEON.BIN, a few sectors). It
* takes the screen at once (graphics, all black), shows the title's
* picture with an empty bar (TITLE.DAT: LoadScr's screen, run-length
* coded by tools/mkimages.py), then reads GAME.BIN (the game, DECB
* blocks, stored as LOADM would) and, on 512K, SOUNDS.DAT into the
* samples' pages, itself, through Disk BASIC's DSKCON, the bar filling
* as the sectors come in. Then it starts the game, with a note at
* BTMAG: the sounds are in (PcmLoad then only keeps what saving needs).
* Everything it draws goes through slot 1 ($2000), so BASIC's own
* pages, where its interrupt code is (DSKCON may let interrupts in),
* never leave their places. It runs at BOOTORG, past the one-shot
* area: no game block loads there (mkimages checks).
********************************************************************
BOOTORG equ     $5B00
BTMAG   equ     $0400           the note: $A5,$5A, then plstage
TITLEN  equ     128*160         TITLE.DAT: the graphics lines 0-127
BTBAR   equ     $2000+BARY*160+BARX-$4000   the bar, page $32 in slot 1
        org     BOOTORG
boot    pshs    cc              (for bt_bas: back to BASIC)
        orcc    #$50            no interrupts (till DSKCON's)
        lda     #$39            BASIC's print hook back (an RTS), so
        sta     PRHOOK          it can print, and slot 1 as LOADM
        sta     bt_s1           has it
        lda     #$30            512K? (on 128K, page $00 is $30): the
        sta     $FFA1           game needs it, for its sounds
        clr     $2000
        lda     #PCMPG
        sta     $FFA1
        lda     #$A5
        sta     $2000
        lda     #$30
        sta     $FFA1
        lda     $2000
        ldb     #$39
        stb     $FFA1
        ldx     #bt_m512        (ldx sets Z by X: test A after it)
        tsta
        lbne    bt_bas
        ldx     #$0600          the FAT
        ldb     #2
        jsr     bt_rd
        ldx     #bt_mdsk
        tst     DCSTA
        lbne    bt_bas
        ldx     #bt_nsd         the sounds and the game there? (their
        jsr     bt_open         sectors, for the bar)
        ldx     #bt_msnd
        tsta                    (bt_open: A 0 if found)
        lbne    bt_bas
        ldd     bt_cnt
        cmpd    #NPCMPG*32
        lbhi    bt_bas
        std     bt_tot
        ldx     #bt_ngm
        jsr     bt_open
        ldx     #bt_mgam
        tsta
        lbne    bt_bas
        ldd     bt_tot
        addd    bt_cnt
        std     bt_tot
        sta     $FFD9           1.79 MHz (0.89 for DSKCON: bt_rd1)
        ldx     #$FFB0          the colours all black, then the
bt_p0   clr     ,x+             graphics screen (A, $60000), cleared
        cmpx    #$FFC0
        bne     bt_p0
        lda     #$80            (as GimeIni)
        sta     $FF98
        lda     #$3E
        sta     $FF99
        clr     $FF9A
        clr     $FF9C
        ldd     #$C000
        std     $FF9D
        clr     $FF9F
        lda     #$5C
        sta     $FF90
        lda     #$30
bt_cl   sta     $FFA1
        ldx     #$2000
        ldu     #0
bt_c1   stu     ,x++
        cmpx    #$4000
        blo     bt_c1
        inca
        cmpa    #$34
        blo     bt_cl
        ldx     #bt_ntl         the title's picture
        jsr     bt_open
        bne     bt_t9
        lda     #$30            (decoded into the screen's pages, in
        sta     bt_wp           slot 1, to TITLEN bytes: $32, $3000)
        sta     $FFA1
        ldy     #$2000
bt_t1   lda     bt_wp
        cmpa    #$30+TITLEN/$2000
        blo     bt_t0
        cmpy    #$2000+TITLEN-TITLEN/$2000*$2000
        lbhs    bt_t9
bt_t0   jsr     bt_get          a count: 0-127 a run of n+1, the
        tsta                    byte next; 128-255 (n-127) bytes
        bmi     bt_lit          as they are
        inca
        sta     bt_k
        jsr     bt_get
bt_run  jsr     bt_put
        dec     bt_k
        bne     bt_run
        bra     bt_t1
bt_lit  anda    #$7F
        inca
        sta     bt_k
bt_l1   jsr     bt_get
        jsr     bt_put
        dec     bt_k
        bne     bt_l1
        bra     bt_t1
bt_t9   ldx     #bt_pal         now the colours
        ldu     #$FFB0
bt_p1   lda     ,x+
        sta     ,u+
        cmpu    #$FFC0
        bne     bt_p1
        lda     #$39
        sta     $FFA1
        ldx     #bt_ngm         the game
        jsr     bt_open
        lbne    bt_err
        inc     bt_barf
bt_gm   jsr     bt_get          DECB blocks: 0, length, address,
        tsta                    bytes; $FF, 0, 0, where it starts
        bne     bt_gx
        jsr     bt_g2
        std     bt_len
        jsr     bt_g2
        tfr     d,u
bt_gb   jsr     bt_get
        sta     ,u+
        cmpu    #$FFA2          (a byte into $FFA1: slot 1 is that
        bne     bt_g1           page now, for the bar to put back)
        sta     bt_s1
bt_g1   ldx     bt_len
        leax    -1,x
        stx     bt_len
        bne     bt_gb
        bra     bt_gm
bt_gx   jsr     bt_g2
        jsr     bt_g2
        std     bt_ex
        lda     #$39
        sta     bt_s1
        sta     $FFA1
        ldx     #bt_nsd         the sounds
        jsr     bt_open
        lbne    bt_err
        lda     #PCMPG          into the pages from PCMPG, at $2000
        sta     bt_s1
        sta     $FFA1
        ldx     #$2000
        stx     bt_buf
        ldx     bt_cnt
        stx     bt_n
bt_s3   jsr     bt_sec
        lbne    bt_err
        ldd     bt_buf
        adda    #1
        cmpa    #$40
        blo     bt_s4
        inc     bt_s1           a page full: the next
        ldb     bt_s1
        stb     $FFA1
        lda     #$20
        clrb
bt_s4   std     bt_buf
        ldx     bt_n
        leax    -1,x
        stx     bt_n
        bne     bt_s3
        lda     #5              all read (5, as PcmLoad's plstage)
        sta     bt_stg
bt_go   orcc    #$50
        sta     $FFD8           (as LOADM leaves it)
        lda     #$39
        sta     $FFA1
        ldd     #$A55A          the note for the game
        std     BTMAG
        lda     bt_stg
        sta     BTMAG+2
        ldx     bt_ex
        jmp     ,x
* bt_bas: the message at X, by BASIC, and back to it (nothing changed)
bt_bas  lda     ,x+
        beq     bb_ret
        pshs    x
        ldu     $A002           (CHROUT)
        jsr     ,u
        puls    x
        bra     bt_bas
bb_ret  puls    cc,pc
bt_m512 fcc     "DUNGEON ESCAPE NEEDS A 512K COCO 3"
        fcb     13,0
bt_mdsk fcc     "DISK ERROR"
        fcb     13,0
bt_msnd fcc     "SOUNDS.DAT IS MISSING OR WRONG"
        fcb     13,0
bt_mgam fcc     "GAME.BIN IS MISSING"
        fcb     13,0
bt_err  lda     #$24            the game can't be read: a red border
        sta     $FF9A
bt_hang bra     bt_hang
bt_g2   jsr     bt_get          two bytes, high first, in D
        pshs    a
        jsr     bt_get
        tfr     a,b
        puls    a,pc
* bt_put: A into the screen at Y (slot 1, page bt_wp)
bt_put  sta     ,y+
        cmpy    #$4000
        blo     bp_1
        ldy     #$2000
        inc     bt_wp
        ldb     bt_wp
        stb     $FFA1
bp_1    rts
* bt_get: the file's next byte in A (a sector at a time into $0700)
bt_get  ldx     bt_bp
        cmpx    #$0800
        blo     bg_1
        ldx     #$0700
        stx     bt_buf
        jsr     bt_sec
        bne     bt_err
        ldx     #$0700
bg_1    lda     ,x+
        stx     bt_bp
        rts
* bt_open: find the file named at X (11 letters) in the directory; Z
* set if found: then its sectors counted (bt_cnt) and it is ready to
* read from its start
bt_open stx     bt_nm
        ldb     #3              (sectors 3-11 of track 17)
bo_dir  ldx     #$0700
        pshs    b
        jsr     bt_rd
        puls    b
        bne     bo_no
bo_ent  lda     ,x              (0: deleted; $FF: the end)
        beq     bo_nx
        inca
        beq     bo_no
        ldu     bt_nm
        pshs    b,x
        ldb     #11
bo_cmp  lda     ,x+
        cmpa    ,u+
        bne     bo_ne
        decb
        bne     bo_cmp
        puls    b,x
        ldb     13,x            found: its first granule
        stb     bt_gr
        ldx     #$0600          its sectors: 9 a granule, the last's
        ldu     #0              from the FAT
bo_ct   lda     b,x
        cmpa    #$C0
        bhs     bo_c1
        leau    9,u
        tfr     a,b
        bra     bo_ct
bo_c1   anda    #$1F
        leau    a,u
        stu     bt_cnt
        clr     bt_left         (bt_sec starts at bt_gr)
        lda     #1
        sta     bt_fst
        ldx     #$0800          (bt_get: nothing in the buffer)
        stx     bt_bp
        clra                    (Z: found)
        rts
bo_ne   puls    b,x
bo_nx   leax    32,x
        cmpx    #$0800
        blo     bo_ent
        incb
        cmpb    #12
        blo     bo_dir
bo_no   lda     #1              (Z clear: not there)
        rts
* bt_sec: the file's next sector into bt_buf, and the bar a step on
* (if it's on); Z set if all went well
bt_sec  tst     bt_left
        bne     bs_1
        ldb     bt_gr           a new granule: the first, or the
        ldx     #$0600          one the FAT says comes next
        tst     bt_fst
        bne     bs_0
        lda     b,x
        cmpa    #$C0
        lbhs    bs_no           (the file has no more)
        tfr     a,b
        stb     bt_gr
bs_0    clr     bt_fst
        lda     b,x             sectors in it: 9, or the last's
        cmpa    #$C0
        lda     #9
        blo     bs_9
        lda     b,x
        anda    #$1F
bs_9    sta     bt_left
        tfr     b,a             its track (17 skipped) and first
        lsra                    sector
        cmpa    #17
        blo     bs_t
        inca
bs_t    sta     bt_tk
        andb    #1
        lda     #9
        mul
        incb
        stb     bt_sc
bs_1    lda     bt_tk
        sta     DCTRK
        ldb     bt_sc
        ldx     bt_buf
        jsr     bt_rd1
        bne     bs_x
        inc     bt_sc
        dec     bt_left
        tst     bt_barf
        lbeq    bs_ok
        inc     bt_fc           the torches: the next flames every
        lda     bt_fc           2 sectors (as TsFlame's three, the
        lsra                    right a frame behind the left)
        bcs     bs_fl
bs_m3   cmpa    #3
        blo     bs_m4
        suba    #3
        bra     bs_m3
bs_m4   lsla
        ldx     #bt_fls
        ldx     a,x
        pshs    cc,u            (U: bt_gm's, where the game's bytes go)
        orcc    #$50
        lda     #$31            (their lines, 57-69, all in page $31)
        sta     $FFA1
        jsr     bt_rct
        lda     bt_s1
        sta     $FFA1
        puls    cc,u
bs_fl
        ldd     bt_acc          the bar: BARW bytes over bt_tot
        addd    #BARW           sectors
bb_lp   cmpd    bt_tot
        blo     bb_x
        subd    bt_tot
        pshs    cc,d
        orcc    #$50
        lda     #$32
        sta     $FFA1
        ldx     #BTBAR
        ldb     bt_col
        abx
        lda     #$BB
        sta     ,x
        sta     160,x
        sta     320,x
        sta     480,x
        lda     bt_s1
        sta     $FFA1
        inc     bt_col
        puls    cc,d
        bra     bb_lp
bb_x    std     bt_acc
bs_ok   clra
bs_x    rts
bs_no   lda     #1
        rts
* bt_rct: the rectangles at X (x byte, line, bytes, lines, colour;
* $FF ends) into page $31, in slot 1 (its lines 51-102 at $2000)
bt_rct  lda     ,x
        cmpa    #$FF
        beq     br_x
        ldb     1,x
        lda     #160
        mul
        tfr     d,u
        ldb     ,x              (x < 128: as a signed offset)
        leau    b,u
        ldb     3,x
br_r    pshs    b,u
        ldb     2,x
        lda     4,x
br_c    sta     ,u+
        decb
        bne     br_c
        puls    b,u
        leau    160,u
        decb
        bne     br_r
        leax    5,x
        bra     bt_rct
br_x    rts
bt_fls  fdb     bt_f0,bt_f1,bt_f2
bt_f0   fcb     TSX+29,57,4,13,$44
        fcb     TSX+29,62,4,8,$DD
        fcb     TSX+30,64,2,5,$BB
        fcb     TSX+30,59,2,3,$DD
        fcb     TSX+63,57,4,13,$44
        fcb     TSX+63,63,4,7,$DD
        fcb     TSX+64,65,2,4,$BB
        fcb     TSX+65,60,1,3,$DD
        fcb     TSX+64,61,1,2,$BB
        fcb     $FF
bt_f1   fcb     TSX+29,57,4,13,$44
        fcb     TSX+29,63,4,7,$DD
        fcb     TSX+30,65,2,4,$BB
        fcb     TSX+31,60,1,3,$DD
        fcb     TSX+30,61,1,2,$BB
        fcb     TSX+63,57,4,13,$44
        fcb     TSX+63,61,4,9,$DD
        fcb     TSX+64,63,2,6,$BB
        fcb     TSX+64,58,1,3,$DD
        fcb     TSX+65,59,1,2,$DD
        fcb     $FF
bt_f2   fcb     TSX+29,57,4,13,$44
        fcb     TSX+29,61,4,9,$DD
        fcb     TSX+30,63,2,6,$BB
        fcb     TSX+30,58,1,3,$DD
        fcb     TSX+31,59,1,2,$DD
        fcb     TSX+63,57,4,13,$44
        fcb     TSX+63,62,4,8,$DD
        fcb     TSX+64,64,2,5,$BB
        fcb     TSX+64,59,2,3,$DD
        fcb     $FF
* read sector B of track 17 (bt_rd) or of DCTRK (bt_rd1) to X; Z set if
* all went well; interrupts off again after (DSKCON may let them in)
bt_rd   lda     #17
        sta     DCTRK
bt_rd1  stb     DCSEC
        stx     DCBPT
        lda     #2
        sta     DCOPC
        pshs    x,y,u
        sta     $FFD8           (0.89 MHz, as LOADM has it)
        ldx     $C004
        jsr     ,x
        orcc    #$50
        sta     $FFD9
        puls    x,y,u
        tst     DCSTA
        rts
bt_pal  fcb     $00,$01,$10,$06,$38,$07,$15,$2D     (as palette)
        fcb     $00,$1D,$3F,$36,$12,$27,$31,$1B
bt_ntl  fcc     "TITLE   DAT"
bt_ngm  fcc     "GAME    BIN"
bt_nsd  fcc     "SOUNDS  DAT"
bt_s1   fcb     $39             what slot 1 holds for the load
bt_stg  fcb     0               how far (as plstage)
bt_barf fcb     0               the bar on
bt_fc   fcb     0               sectors, for the torches
bt_acc  fdb     0
bt_col  fcb     0
bt_tot  fdb     1
bt_cnt  fdb     0
bt_n    fdb     0
bt_k    fcb     0
bt_wp   fcb     0
bt_len  fdb     0
bt_ex   fdb     0
bt_bp   fdb     $0800
bt_buf  fdb     $0700
bt_nm   fdb     0
bt_gr   fcb     0
bt_fst  fcb     0
bt_left fcb     0
bt_tk   fcb     0
bt_sc   fcb     0
bootend

********************************************************************
* View data page. These tables are only read while the 3D view is
* being drawn, so they live in their own 8K page (physical $3B, which
* is where they load: the loader and LOADM put them at $6000) and R3D
* maps that page at $E000-$FDFF while it draws (the rows of the screen
* there, the status bar, are not touched by the view).
********************************************************************
DATAPG  equ     $35
        org     $E000
* --- view3d data begin (generated by tools/gen3d.py) ---
* generated by tools/gen3d.py -- do not edit
ocstand
        fcb     0,$10,$31,$9C,$53,$00,$00
        fcb     0,0,0,255,0,0,1,0,0,0,0,1,0,0,255,0
        fcb     0,$8A,$08,$02,$08,$00,$00
        fcb     0,0,1,0,0,0,0,1,0,0,255,0,0,0,0,255
        fcb     1,$00,$30,$9C,$02,$00,$00
        fcb     0,255,0,254,1,0,2,0,0,1,0,2,255,0,254,0
        fcb     1,$55,$82,$00,$00,$00,$00
        fcb     255,255,255,254,1,255,2,255,1,1,1,2,255,1,254,1
        fcb     1,$AA,$08,$02,$00,$00,$00
        fcb     1,255,1,254,1,1,2,1,255,1,255,2,255,255,254,255
        fcb     0,$8A,$08,$02,$00,$00,$00
        fcb     1,0,1,255,0,1,1,1,255,0,255,1,0,255,255,255
        fcb     2,$00,$30,$14,$00,$00,$00
        fcb     0,254,0,253,2,0,3,0,0,2,0,3,254,0,253,0
        fcb     0,$41,$80,$00,$00,$00,$00
        fcb     255,0,255,255,0,255,1,255,1,0,1,1,0,1,255,1
        fcb     0,$41,$80,$00,$00,$00,$00
        fcb     0,0,255,0,0,0,0,255,0,0,1,0,0,0,0,1
        fcb     2,$10,$02,$00,$00,$00,$00
        fcb     255,254,255,253,2,255,3,255,1,2,1,3,254,1,253,1
        fcb     $7F
        fdb     ocstand           (its occluders: see Occlude)
vstand
        fcb     4,253,0,246,76,19,76,2,4
        fcb     4,3,0,106,76,19,76,2,4
        fcb     4,254,1,10,76,19,76,2,4,43,66,0,4,12,171,255,188,0,2,0,255
        fcb     4,2,1,86,76,19,76,2,4,21,72,92,96,11,222,0,68,94,96,255,255
        fcb     3,254,1,0,79,24,78,4,3,56,55,0,16,14,57,0,0,0,11,5,1
        fcb     3,2,1,96,79,24,78,4,3,52,55,80,96,14,57,0,0,85,96,91,86
        fcb     4,255,1,29,76,19,76,2,4,63,66,16,22,14,0,255,142,18,21,19,18
        fcb     4,1,1,67,76,19,76,2,4,61,72,74,80,11,199,0,114,75,78,255,255
        fcb     2,254,1,240,84,32,82,8,2,8,39,0,7,18,73,0,0,7,7,255,255
        fcb     2,2,1,112,84,32,82,8,2,4,39,89,96,18,73,0,0,96,96,255,255
        fcb     3,255,2,24,79,24,78,4,3,60,55,16,37,14,57,0,0,21,32,27,22,63,50,7,16,18,0,255,142,10,14,12,10
        fcb     3,1,2,72,79,24,78,4,3,60,55,59,80,14,57,0,0,64,75,69,65,61,56,80,89,14,114,0,114,82,86,84,255
        fcb     4,0,2,48,76,19,76,2,4,61,72,57,59,12,171,1,85,57,58,255,255,63,66,37,39,14,0,254,171,38,39,38,38
        fcb     2,255,2,16,84,32,82,8,2,60,39,7,34,18,73,0,0,14,27,21,15,43,34,0,7,21,28,255,142,0,4,255,255
        fcb     2,1,2,80,84,32,82,8,2,60,39,62,89,18,73,0,0,69,82,75,70,21,40,89,96,18,114,0,114,92,96,255,255
        fcb     3,0,3,48,79,24,78,4,3,60,55,37,59,14,57,0,0,43,53,48,44,61,56,59,62,15,85,1,85,59,61,60,255,63,50,34,37,18,0,254,171,35,37,36,35
        fcb     1,255,1,0,95,48,90,17,1,56,23,0,29,25,154,0,0,0,19,10,2
        fcb     1,1,1,96,95,48,90,17,1,52,23,67,96,25,154,0,0,77,96,86,79
        fcb     2,0,3,48,84,32,82,8,2,60,39,34,62,18,73,0,0,41,55,48,43,61,40,62,67,19,85,1,85,63,65,64,255,63,34,29,34,24,171,254,171,31,33,32,31
        fcb     0,255,1,128,0,0,0,0,0,8,7,0,16,42,171,0,0,16,16,255,255
        fcb     0,1,1,128,0,0,0,0,0,4,7,80,96,42,171,0,0,96,96,255,255
        fcb     1,0,3,48,95,48,90,17,1,60,23,29,67,25,154,0,0,38,58,48,40,61,24,67,80,26,0,1,85,69,75,72,255,63,18,16,29,42,0,254,171,21,27,24,21
        fcb     0,0,3,128,0,0,0,0,0,60,7,16,80,42,171,0,0,32,64,48,35,5,8,80,96,43,85,1,85,96,96,255,255,43,2,0,16,63,85,254,171,0,10,255,255
        fcb     $7F
ochalf
        fcb     0,$00,$30,$9C,$53,$00,$00
        fcb     0,255,0,254,1,0,2,0,0,1,0,2,255,0,254,0
        fcb     0,$AA,$08,$02,$08,$00,$00
        fcb     0,255,1,255,1,0,1,1,0,1,255,1,255,0,255,255
        fcb     1,$55,$82,$00,$00,$00,$00
        fcb     255,254,255,253,2,255,3,255,1,2,1,3,254,1,253,1
        fcb     1,$AA,$08,$02,$00,$00,$00
        fcb     1,254,1,253,2,1,3,1,255,2,255,3,254,255,253,255
        fcb     0,$AA,$08,$02,$00,$00,$00
        fcb     1,255,1,254,1,1,2,1,255,1,255,2,255,255,254,255
        fcb     0,$45,$82,$00,$00,$00,$00
        fcb     255,255,255,254,1,255,2,255,1,1,1,2,255,1,254,1
        fcb     0,$45,$82,$00,$00,$00,$00
        fcb     0,255,255,255,1,0,1,255,0,1,1,1,255,0,255,1
        fcb     1,$00,$30,$9C,$02,$00,$00
        fcb     0,254,0,253,2,0,3,0,0,2,0,3,254,0,253,0
        fcb     2,$00,$30,$14,$00,$00,$00
        fcb     0,253,0,252,3,0,4,0,0,3,0,4,253,0,252,0
        fcb     2,$82,$00,$00,$00,$00,$00
        fcb     1,253,2,253,3,1,3,2,255,3,254,3,253,255,253,254
        fcb     $7F
        fdb     ochalf           (its occluders: see Occlude)
vhalf
        fcb     5,253,0,252,75,17,75,2,4
        fcb     5,3,0,100,75,17,75,2,4
        fcb     4,253,0,240,77,21,77,3,3
        fcb     4,3,0,112,77,21,77,3,3
        fcb     5,254,1,13,75,17,75,2,4,63,66,0,8,12,171,255,188,2,6,4,3
        fcb     5,2,1,83,75,17,75,2,4,61,72,88,96,10,205,0,68,90,94,92,93
        fcb     4,254,1,5,77,21,77,3,3,60,55,0,19,12,205,0,0,5,14,10,6
        fcb     4,2,1,91,77,21,77,3,3,60,55,77,96,12,205,0,0,82,91,86,83
        fcb     5,255,1,31,75,17,75,2,4,63,66,19,24,12,171,255,142,21,23,22,21
        fcb     5,1,1,65,75,17,75,2,4,61,72,72,77,10,228,0,114,73,75,74,255
        fcb     3,254,1,249,81,27,80,5,2,40,39,0,12,16,0,0,0,0,6,255,255
        fcb     3,2,1,103,81,27,80,5,2,20,39,84,96,16,0,0,0,90,96,255,91
        fcb     4,255,2,27,77,21,77,3,3,60,55,19,38,12,205,0,0,24,34,29,25,63,50,12,19,15,199,255,142,14,18,16,15
        fcb     4,1,2,69,77,21,77,3,3,60,55,58,77,12,205,0,0,62,72,67,63,61,56,77,84,13,28,0,114,78,82,80,81
        fcb     5,0,2,48,75,17,75,2,4,61,72,56,58,11,85,1,85,56,57,255,255,63,66,38,40,12,171,254,171,39,40,39,39
        fcb     2,254,0,227,89,38,85,11,1
        fcb     2,2,0,125,89,38,85,11,1
        fcb     3,255,2,21,81,27,80,5,2,60,39,12,36,16,0,0,0,18,30,24,19,63,34,0,12,21,28,255,142,4,10,7,4
        fcb     3,1,2,75,81,27,80,5,2,60,39,60,84,16,0,0,0,66,78,72,67,61,40,84,96,16,57,0,114,86,92,89,255
        fcb     4,0,3,48,77,21,77,3,3,60,55,38,58,12,205,0,0,43,53,48,44,61,56,58,60,14,0,1,85,58,59,255,255,63,50,36,38,15,85,254,171,37,38,37,37
        fcb     2,255,1,10,89,38,85,11,1,60,23,0,32,21,85,0,0,8,24,16,10
        fcb     2,1,1,86,89,38,85,11,1,60,23,64,96,21,85,0,0,72,88,80,74
        fcb     3,0,3,48,81,27,80,5,2,60,39,36,60,16,0,0,0,42,54,48,43,61,40,60,64,16,171,1,85,61,63,62,255,63,34,32,36,20,171,254,171,33,35,34,33
        fcb     1,255,1,240,106,64,96,32,0,40,7,0,24,32,0,0,0,0,12,255,255
        fcb     1,1,1,112,106,64,96,32,0,20,7,72,96,32,0,0,0,84,96,255,86
        fcb     2,0,3,48,89,38,85,11,1,60,23,32,64,21,85,0,0,40,56,48,42,61,24,64,72,22,0,1,85,65,69,67,255,63,18,24,32,31,85,254,171,27,31,29,27
        fcb     1,0,3,48,106,64,96,32,0,60,7,24,72,32,0,0,0,36,60,48,38,61,8,72,96,32,171,1,85,75,86,80,85,63,2,0,24,63,85,254,171,10,21,16,11
        fcb     $7F
ocdiag
        fcb     0,$2F,$3C,$2C,$C7,$32,$00
        fcb     0,0,1,0,0,0,0,1,0,0,255,0,0,0,0,255
        fcb     0,$C0,$43,$C3,$28,$4C,$00
        fcb     0,0,0,255,0,0,1,0,0,0,0,1,0,0,255,0
        fcb     1,$03,$0C,$08,$C1,$00,$00
        fcb     1,0,2,0,0,1,0,2,255,0,254,0,0,255,0,254
        fcb     2,$24,$10,$20,$02,$00,$00
        fcb     1,255,2,255,1,1,1,2,255,1,254,1,255,255,255,254
        fcb     1,$24,$10,$20,$02,$00,$00
        fcb     1,0,1,255,0,1,1,1,255,0,255,1,0,255,255,255
        fcb     1,$00,$03,$43,$20,$04,$00
        fcb     0,255,0,254,1,0,2,0,0,1,0,2,255,0,254,0
        fcb     2,$08,$04,$04,$00,$00,$00
        fcb     2,255,3,255,1,2,1,3,254,1,253,1,255,254,255,253
        fcb     3,$03,$0C,$00,$00,$00,$00
        fcb     3,255,4,255,1,3,1,4,253,1,252,1,255,253,255,252
        fcb     3,$20,$10,$00,$00,$00,$00
        fcb     2,254,3,254,2,2,2,3,254,2,253,2,254,254,254,253
        fcb     2,$20,$10,$00,$00,$00,$00
        fcb     2,255,2,254,1,2,2,2,254,1,254,2,255,254,254,254
        fcb     $7F
        fdb     ocdiag           (its occluders: see Occlude)
vdiag
        fcb     1,5,2,100,75,18,75,2,5,60,87,87,94,12,17,255,201,89,92,90,89,5,88,94,96,10,211,0,19,96,96,255,255
        fcb     2,4,2,74,75,18,75,2,5,60,87,61,71,12,32,255,218,64,69,66,64,61,88,71,87,10,210,0,23,74,82,78,255
        fcb     3,3,2,48,75,18,75,2,5,60,87,35,48,12,40,255,227,39,45,42,39,61,88,48,61,10,208,0,29,51,57,54,255
        fcb     4,2,2,22,75,18,75,2,5,60,87,9,25,12,45,255,233,14,22,18,14,61,88,25,35,10,206,0,38,27,32,30,255
        fcb     5,1,2,252,75,18,75,2,5,8,87,0,2,10,230,255,237,2,2,255,255,61,88,2,9,10,201,0,55,4,7,255,255
        fcb     1,4,2,93,77,21,77,3,4,60,71,78,87,13,253,255,201,80,85,83,81,21,72,87,96,12,68,0,23,92,96,255,255
        fcb     2,3,2,63,77,21,77,3,4,60,71,48,61,14,10,255,218,52,58,55,52,61,72,61,78,12,69,0,29,65,73,69,72
        fcb     3,2,2,33,77,21,77,3,4,60,71,18,35,14,16,255,227,23,31,27,24,61,72,35,48,12,70,0,38,38,44,41,255
        fcb     4,1,2,3,77,21,77,3,4,40,71,0,9,12,254,255,233,0,4,255,255,61,72,9,18,12,72,0,55,11,16,13,15
        fcb     0,4,0,119,80,25,79,4,3
        fcb     1,3,2,83,80,25,79,4,3,60,55,66,78,16,142,255,201,69,75,72,70,53,56,78,96,14,45,0,29,83,95,89,93
        fcb     2,2,2,48,80,25,79,4,3,60,55,30,48,16,175,255,218,35,44,40,36,61,56,48,66,14,47,0,38,52,61,56,60
        fcb     3,1,2,13,80,25,79,4,3,56,55,0,18,16,20,255,227,1,13,7,3,61,56,18,30,14,52,0,55,21,27,24,26
        fcb     4,0,0,233,80,25,79,4,3
        fcb     0,3,1,113,84,31,82,6,2,20,39,91,96,20,129,255,156,94,96,255,95
        fcb     1,2,2,70,84,31,82,6,2,60,39,48,66,20,102,255,201,53,62,58,54,61,40,66,91,16,212,0,38,71,84,77,83
        fcb     2,1,2,26,84,31,82,6,2,60,39,5,30,20,92,255,218,12,25,19,13,61,40,30,48,16,196,0,55,34,43,38,42
        fcb     3,0,1,239,84,31,82,6,2,41,40,0,5,18,241,0,100,0,2,255,1
        fcb     0,2,2,104,90,40,86,11,1,60,39,76,91,26,92,255,156,81,88,85,82,5,40,91,96,20,129,0,38,96,96,255,255
        fcb     1,1,2,48,90,40,86,11,1,60,39,20,48,26,97,255,201,28,42,36,30,61,40,48,76,20,156,0,55,54,68,60,66
        fcb     2,0,2,248,90,40,86,11,1,8,39,0,5,21,24,255,218,5,5,255,255,61,40,5,20,20,229,0,100,8,15,11,14
        fcb     0,1,2,88,100,56,93,24,1,60,23,48,76,37,76,255,156,57,71,64,59,21,24,76,96,26,151,0,55,86,96,255,255
        fcb     1,0,2,8,100,56,93,24,1,40,23,0,20,30,166,255,201,0,10,255,255,61,24,20,48,26,192,0,100,25,39,32,37
        fcb     0,0,2,128,0,0,0,0,0,56,7,0,48,56,10,255,156,5,37,23,9,53,8,48,96,37,176,0,100,59,91,73,87
        fcb     $7F
* band, the two squares, x0,y0,x1,y1
gsstand
        fcb     2,2,254,2,255,0,84,14,81
        fcb     0,0,255,0,0,0,127,32,106
        fcb     1,1,255,1,0,32,106,58,89
        fcb     2,2,255,2,0,58,89,69,81
        fcb     0,0,255,1,255,0,106,32,106
        fcb     0,0,0,1,0,32,106,160,106
        fcb     0,0,0,0,1,160,106,191,126
        fcb     0,0,1,1,1,160,106,191,106
        fcb     1,1,0,1,1,134,89,160,106
        fcb     2,2,0,2,1,123,81,134,89
        fcb     1,1,255,2,255,0,89,58,89
        fcb     1,1,0,2,0,58,89,134,89
        fcb     1,1,1,2,1,134,89,191,89
        fcb     2,2,1,2,2,178,81,191,84
        fcb     $FF
* band, the two squares, x0,y0,x1,y1
gshalf
        fcb     2,3,254,3,255,0,84,24,79
        fcb     0,1,255,1,0,0,127,48,95
        fcb     1,2,255,2,0,48,95,64,84
        fcb     2,3,255,3,0,64,84,72,79
        fcb     0,1,0,1,1,144,95,191,126
        fcb     1,2,0,2,1,128,84,144,95
        fcb     2,3,0,3,1,120,79,128,84
        fcb     0,1,255,2,255,0,95,48,95
        fcb     0,1,0,2,0,48,95,144,95
        fcb     0,1,1,2,1,144,95,191,95
        fcb     2,3,1,3,2,168,79,191,84
        fcb     1,2,255,3,255,0,84,64,84
        fcb     1,2,0,3,0,64,84,128,84
        fcb     1,2,1,3,1,128,84,191,84
        fcb     $FF
* band, the two squares, x0,y0,x1,y1
gsdiag
        fcb     0,0,0,1,0,0,119,69,106
        fcb     1,0,0,1,0,69,106,96,100
        fcb     0,0,0,0,1,123,106,191,119
        fcb     1,0,0,0,1,96,100,123,106
        fcb     1,0,1,1,1,96,100,152,90
        fcb     1,1,0,1,1,40,90,96,100
        fcb     1,0,2,1,2,152,90,157,89
        fcb     2,0,2,1,2,157,89,183,84
        fcb     1,2,0,2,1,35,89,40,90
        fcb     2,2,0,2,1,9,84,35,89
        fcb     2,0,3,1,3,183,84,191,82
        fcb     2,3,0,3,1,0,82,9,84
        fcb     1,1,0,2,0,0,94,40,90
        fcb     1,0,1,0,2,152,90,191,94
        fcb     1,1,1,2,1,40,90,48,89
        fcb     2,1,1,2,1,48,89,96,84
        fcb     1,1,1,1,2,144,89,152,90
        fcb     2,1,1,1,2,96,84,144,89
        fcb     2,1,2,2,2,96,84,117,81
        fcb     2,2,1,2,2,75,81,96,84
        fcb     2,2,0,3,0,0,84,9,84
        fcb     2,0,2,0,3,183,84,191,84
        fcb     2,2,1,3,1,9,84,39,81
        fcb     2,1,2,1,3,153,81,183,84
        fcb     $FF
sclose  fcb     48,114,77,101,27   centre, bottom, width, floor top, height
GSTANDSZ equ     665
GHALFSZ equ     701
GDIAGSZ equ     909
HTSZ    equ     1714               the faces' column heights (HtGen)
* vistab: u, v, number of lines, then each line: its length and
* the (u,v) squares it crosses; $80 ends
vistab
        fcb     0,255,1,0
        fcb     0,1,1,0
        fcb     1,255,2
        fcb     1,0,255
        fcb     1,1,0
        fcb     1,0,1
        fcb     0
        fcb     1,1,2
        fcb     1,0,1
        fcb     1,1,0
        fcb     2,254,1
        fcb     3,0,255,1,255,2,255
        fcb     2,255,3
        fcb     2,0,255,1,255
        fcb     2,1,0,1,255
        fcb     2,1,0,2,0
        fcb     2,0,1
        fcb     1,1,0
        fcb     2,1,2
        fcb     1,1,1
        fcb     2,1,0,2,0
        fcb     2,2,1
        fcb     3,0,1,1,1,2,1
        fcb     3,254,2
        fcb     4,0,255,1,255,2,255,2,254
        fcb     4,0,255,1,255,2,255,3,255
        fcb     3,255,4
        fcb     3,1,0,2,0,2,255
        fcb     3,1,0,2,0,3,0
        fcb     3,1,0,1,255,2,255
        fcb     3,0,255,1,255,2,255
        fcb     3,0,1
        fcb     2,1,0,2,0
        fcb     3,1,4
        fcb     3,0,1,1,1,2,1
        fcb     3,1,0,1,1,2,1
        fcb     3,1,0,2,0,3,0
        fcb     3,1,0,2,0,2,1
        fcb     3,2,2
        fcb     4,0,1,1,1,2,1,3,1
        fcb     4,0,1,1,1,2,1,2,2
        fcb     $80
* --- view3d data end ---
* (the help pages are here too: they are printed into the view and
* the panel, rows 0-127, so this page can be at $E000 meanwhile)
* the help pages: lines of x, row, colour, text; $FF ends a page
hlpgs   fdb     hlp1,hlp2,0
hlp1
        fcb     4,4,14
        fcc     "HELP: YOUR KEYS"
        fcb     0
        fcb     4,18,7
        fcc     "UP"
        fcb     0
        fcb     40,18,12
        fcc     "WALK, OR OPEN THE DOOR AHEAD"
        fcb     0
        fcb     4,27,7
        fcc     "DOWN"
        fcb     0
        fcb     40,27,12
        fcc     "STEP BACK"
        fcb     0
        fcb     4,36,7
        fcc     "LEFT RIGHT"
        fcb     0
        fcb     40,36,12
        fcc     "TURN"
        fcb     0
        fcb     4,45,7
        fcc     "SPACE"
        fcb     0
        fcb     40,45,12
        fcc     "ATTACK THE MONSTER YOU FACE"
        fcb     0
        fcb     4,54,7
        fcc     "S"
        fcb     0
        fcb     40,54,12
        fcc     "SEARCH FOR TRAPS AND SECRET DOORS"
        fcb     0
        fcb     4,63,7
        fcc     "M"
        fcb     0
        fcb     40,63,12
        fcc     "MAP ON OR OFF"
        fcb     0
        fcb     4,72,7
        fcc     "? OR H"
        fcb     0
        fcb     40,72,12
        fcc     "THIS HELP"
        fcb     0
        fcb     4,81,7
        fcc     "K  L"
        fcb     0
        fcb     40,81,12
        fcc     "SAVE, LOAD (ON THE MAP, L: LEGEND)"
        fcb     0
        fcb     4,90,7
        fcc     "ENTER BREAK"
        fcb     0
        fcb     40,90,12
        fcc     "MENU (SOUND, SMOOTH STEPS); PAUSE"
        fcb     0
        fcb     4,99,7
        fcc     "P  T"
        fcb     0
        fcb     40,99,12
        fcc     "DRINK A POTION; LIGHT A TORCH"
        fcb     0
        fcb     4,108,7
        fcc     "U"
        fcb     0
        fcb     40,108,12
        fcc     "UNLOCK THE DOOR AHEAD (USES A KEY)"
        fcb     0
        fcb     4,118,11
        fcc     "SPACE: MORE    ANY OTHER KEY: BACK TO THE GAME"
        fcb     0
        fcb     $FF
hlp2
        fcb     4,4,14
        fcc     "HELP: STAYING ALIVE"
        fcb     0
        fcb     4,20,10
        fcc     "YOUR TORCH BURNS DOWN AS TIME PASSES. CARRY UP"
        fcb     0
        fcb     4,30,10
        fcc     "TO 3 SPARES, AND 3 POTIONS: T AND P USE THEM."
        fcb     0
        fcb     4,44,10
        fcc     "A LOCKED DOOR NEEDS A KEY FROM THE SAME LEVEL."
        fcb     0
        fcb     4,54,10
        fcc     "A WALL THAT SOUNDS HOLLOW MAY HIDE A SECRET"
        fcb     0
        fcb     4,64,10
        fcc     "DOOR: SEARCH NEXT TO IT, PERHAPS MORE THAN ONCE."
        fcb     0
        fcb     4,74,10
        fcc     "SOME LEVELS HAVE A HIDDEN ROOM."
        fcb     0
        fcb     4,88,10
        fcc     "YOU HEAL SLOWLY AS YOU WALK. ON EACH LEVEL,"
        fcb     0
        fcb     4,98,10
        fcc     "FIND THE STAIRS DOWN. THE WAY OUT IS ON LEVEL 10."
        fcb     0
        fcb     4,108,10
        fcc     "FIGHTS HAPPEN IN YOUR SQUARE: WALK INTO A MONSTER'S."
        fcb     0
        fcb     4,118,11
        fcc     "ANY KEY: BACK TO THE GAME"
        fcb     0
        fcb     $FF
* LegendPg: the map's legend over the view. Runs here in the view
* data page, mapped at $E000 by k_legend; waits there for a key.
LegendPg
        jsr     ToBuffer
        clr     rx
        clr     ry
        ldd     #VIEWW*256+VIEWH
        std     rw
        clr     rc
        jsr     FillRect
        inc     jrep            (not journalled: redrawn after)
        ldu     #legend
kl_lp   lda     ,u+             x, row, colour, icon (0: none), text
        cmpa    #$FF
        beq     kl_sh
        sta     rx
        sta     tcol
        ldd     ,u++
        sta     ry
        sta     trow
        stb     rc              (the text's colour)
        ldx     ,u++
        beq     kl_t
        pshs    u
        tfr     x,u
        jsr     Icon
        puls    u
        lda     tcol            words to the right of the icon,
        adda    #6              a row higher
        sta     tcol
        dec     trow
kl_t    lda     rc
        clrb
        pshs    u
        jsr     SetColors
        puls    u
        jsr     PutStr
        bra     kl_lp
kl_sh   ldu     #mapedge        the map's frame stays
        jsr     DrawRects
        clr     jrep
        jsr     MapBack         show it; the torch flickers on while
        jsr     Present         it waits (AnyKey's hook)
        ldx     #LgFlk
        stx     akhook
        jsr     AnyKey
        ldx     #0
        stx     akhook
        jmp     k_fin2
* LgFlk: the torch's flicker every 4/60 s, as while the game waits
LgFlk   inc     itick
        lda     itick
        anda    #3
        bne     lf_x
        jsr     Flicker
        jmp     HBeat
lf_x    rts

* the icon for each object (0: none, just floor)
mapicn  fdb     0,mi_st,0,mi_tr,mi_dr,mi_lk,mi_ky,mi_op,mi_to,mi_wp,0
        fdb     mi_po

* MapPg: DrawMap's work, here in the view data page with its icons.
* Also counts the open squares, and those seen, for the caption.
MapPg   jsr     ToBuffer
        clra
        clrb
        std     mtot
        std     mseen
        sta     mawake
        clr     rx              the 8 rows below the map: black
        lda     #MAPW*5
        sta     ry
        ldd     #VIEWW*256+VIEWH-MAPW*5
        std     rw
        clr     rc
        jsr     FillRect
        ldd     #4*256+5        every cell is 4 bytes x 5 rows
        std     rw
        clr     cy
dm_row  clr     cx
dm_col  lda     cx              wall or open? (open squares are
        ldb     cy              counted)
        jsr     GetCell
        sta     mwall
        bne     dm_c1
        ldd     mtot
        addd    #1
        std     mtot
dm_c1   lda     cx              never seen: fog (black)
        ldb     cy
        jsr     CellAddr
        lda     OBJ-MAP,x       an awake monster (seen or not) is
        bpl     dm_c3           hunting you
        inc     mawake
dm_c3
        ldb     #$00
        tst     SEEN-MAP,x
        beq     dm_fill
        ldb     #$55            wall: dark grey
        tst     mwall
        bne     dm_fill
        ldd     mseen           an open square seen
        addd    #1
        std     mseen
        lda     cx              floor: what it holds (hidden traps
        ldb     cy              stay hidden)
        jsr     GetObj
        jsr     MapVis
        cmpa    #O_MON
        blo     dm_obj
        anda    #$0F            a monster: its own icon
        ldb     #20
        mul
        addd    #mi_m0
        bra     dm_ic
dm_obj  cmpa    #O_POT
        bhi     dm_flr
        lsla
        ldx     #mapicn
        ldd     a,x
        bne     dm_ic
dm_flr  ldb     #$44            open: light grey
dm_fill stb     rc
        jsr     CellXY
        jsr     FillRect
        bra     dm_5
dm_ic   tfr     d,u
        jsr     CellXY
        jsr     Icon
dm_5    inc     cx
        lda     cx
        cmpa    #MAPW
        lblo    dm_col
        inc     cy
        lda     cy
        cmpa    #MAPW
        lblo    dm_row

        lda     posx            the player: an arrow the way you face
        sta     cx
        lda     posy
        sta     cy
        jsr     CellXY
        lda     facing
        ldb     #20
        mul
        addd    #mi_pn
        tfr     d,u
        jsr     Icon

        inc     jrep            the caption below the map (not
        ldd     #0*256+119      journalled: the view is redrawn;
        std     tcol
        lda     #10
        clrb
        jsr     SetColors
        ldu     #s_seen
        jsr     PutStr
        ldd     mseen           percent seen = seen * 100 / open
        lslb
        rola
        lslb
        rola
        pshs    d               4x
        lslb
        rola
        lslb
        rola
        lslb
        rola
        pshs    d               32x
        lslb
        rola
        addd    ,s++            64x + 32x
        addd    ,s++            + 4x
        clr     mt
        ldx     mtot
        beq     dm_p1
dm_pc   cmpd    mtot
        blo     dm_p1
        subd    mtot
        inc     mt
        bra     dm_pc
dm_p1   lda     mt
        cmpa    #100
        blo     dm_p2
        ldu     #s_100
        jsr     PutStr
        bra     dm_p3
dm_p2   jsr     PutNum2
dm_p3   ldu     #s_pct
        jsr     PutStr
        ldx     #foeo           a monster in your square, or an
        ldd     ,x              attack just now: under attack
        ora     1,x
        ora     2,x
        ora     3,x
        ldx     #hitt
        ora     ,x
        ora     1,x
        ora     2,x
        ora     3,x
        ldu     #s_att
        ldb     #13
        tsta
        bne     dm_al
        ldu     #s_spot         else a monster hunting you
        ldb     #11
        tst     mawake
        beq     dm_na
dm_al   lda     #36
        sta     tcol
        tfr     b,a
        clrb
        pshs    u
        jsr     SetColors
        puls    u
        jsr     PutStr
dm_na
        ldd     #69*256+119     and the key for the legend (by the edge line)
        std     tcol
        lda     #12
        clrb
        jsr     SetColors
        ldu     #s_leg
        jsr     PutStr
        clr     jrep
        jmp     MapBack         the screen back at $E000

s_seen  fcc     "MAPPED "
        fcb     0
s_100   fcc     "100"
        fcb     0
s_pct   fcc     "%"
        fcb     0
s_leg   fcc     "L LEGEND"
        fcb     0
s_att   fcc     "ATTACKED!"
        fcb     0
s_spot  fcc     "SPOTTED!"
        fcb     0

* Icon: copy the 4x5-byte picture at U (in the data page) to the map
* cell at rx,ry
Icon    lda     ry
        ldb     fstride
        mul
        addd    fbase
        tfr     d,x
        ldb     rx
        abx
        ldb     #5
ic_lp   ldy     ,u++
        sty     ,x
        ldy     ,u++
        sty     2,x
        leax    STRIDE,x
        decb
        bne     ic_lp
        rts

* CellXY: rx,ry = top-left of map cell (cx,cy)
CellXY  lda     cx
        lsla
        lsla
        sta     rx
        lda     cy
        ldb     #5
        mul
        stb     ry
        rts

* Occlude (here in the view data page, called by R3D): hmask = the
* faces this view need not draw. Each occluder
* (made by gen3d.py, listed before the view's table) is a face that,
* if drawn as a lit wall or door, covers some faces drawn before it
* completely: if its square is open (or a doorway), the square beyond
* it rock or a door, and its shade band lit, those faces are skipped.
* Entries: band, 6 mask bytes, then for each facing the two squares'
* x, y offsets from the eye.
Occlude ldx     #hmask
        ldd     #0
        std     ,x
        std     2,x
        std     4,x
        ldy     vtbl
        ldy     -2,y
oc_lp   ldb     ,y              band (or $7F: the end)
        cmpb    #$7F
        beq     oc_x
        ldx     wcptr           lit?
        tst     b,x
        beq     oc_nx
        ldb     vf              this facing's offsets
        lslb
        lslb
        addb    #7
        leax    b,y
        lda     ,x              its square: open or a doorway
        adda    vx
        ldb     1,x
        addb    vy
        pshs    x,y
        jsr     CStat
        puls    x,y
        tsta
        beq     oc_1
        cmpa    #4
        bne     oc_nx
oc_1    lda     2,x             beyond: rock, or a closed door
        adda    vx
        ldb     3,x
        addb    vy
        pshs    y
        jsr     CStat
        puls    y
        cmpa    #1
        blo     oc_nx
        cmpa    #3
        bhi     oc_nx
        ldx     #hmask          it will be drawn: the faces it hides
        ldd     1,y
        ora     ,x
        orb     1,x
        std     ,x
        ldd     3,y
        ora     2,x
        orb     3,x
        std     2,x
        ldd     5,y
        ora     4,x
        orb     5,x
        std     4,x
oc_nx   leay    23,y
        bra     oc_lp
oc_x    rts

bitm    fcb     1,2,4,8,16,32,64,128

* DoorBits (in the view data page, called by DoFace): a closed or
* locked door's window, knob and keyhole
DoorBits
        lda     fkind           a closed or locked door: its window,
        cmpa    #4              knob and (locked) keyhole, lit only
        lbeq    db_x
        tst     wcol
        lbeq    db_x
        lda     #1
        sta     rw
* a barred window: half the door wide round its middle (2 bytes at
* least), 1/8 of the way down and 1/4 of it high, column by column so
* it leans with the door: black, with four wood bars spread evenly
        ldx     fptr
        ldb     10,x            the middle column
        cmpb    #$FF
        lbeq    fd_kb
        lda     9,x             width: half the door's columns
        suba    8,x
        lsra
        cmpa    #2
        lblo    fd_kb           (too small to see: no window)
        sta     wstep           (its width)
        lsra
        pshs    a
        subb    ,s+
        stb     wx              its left column
        clr     tmp2            (bars: every width/5 columns)
        lda     wstep
        sta     wcnt
fd_wc   ldb     wx              each column of it
        jsr     DoorAt
        stb     rx
        ldb     #8
        jsr     DFrac
        adda    dtop
        sta     ry
        ldb     #4
        jsr     DFrac
        sta     rh
        clr     rc
        lda     tmp2            a bar here?
        adda    #5
        cmpa    wstep
        blo     fd_w1
        suba    wstep
        ldb     wcnt
        cmpb    wstep           (not in its first column)
        beq     fd_w1
        ldb     #$0E
        stb     rc
fd_w1   sta     tmp2
        lda     #1
        sta     rw
        jsr     FillRect
        inc     wx
        dec     wcnt
        bne     fd_wc
* the knob: iron, round (3 bytes wide, its corners trimmed, kept on
* the door), half way down; on a narrow door just a dot
fd_kb   ldx     fptr
        ldb     11,x
        cmpb    #$FF
        lbeq    fd_pl
        lda     9,x
        suba    8,x
        cmpa    #3
        blo     fd_k3           (narrow: one byte)
        lda     8,x             centre between first+1 and last-1
        inca
        pshs    a
        cmpb    ,s+
        bhs     fd_k0
        tfr     a,b
fd_k0   lda     9,x
        suba    #2
        pshs    a
        cmpb    ,s+
        bls     fd_k2
        tfr     a,b
fd_k2   jsr     DoorAt
        decb
        stb     rx
        ldb     #10             1/10 of the door high, 3 rows at least
        jsr     DFrac
        cmpa    #3
        bhs     fd_k1
        lda     #3
fd_k1   sta     tmp2
        lda     dhgt
        lsra
        adda    dtop
        sta     ry
        lda     #1
        sta     rh
        ldx     #kn_end
        jsr     Pat3
        lda     tmp2
        suba    #2
        sta     rh
        ldx     #kn_mid
        jsr     Pat3
        lda     #1
        sta     rh
        ldx     #kn_end
        jsr     Pat3
        bra     fd_pl
fd_k3   jsr     DoorAt          a narrow door's knob: a byte, 1/12 high
        stb     rx
        ldb     #12
        jsr     DFrac
        sta     rh
        lda     dhgt
        lsra
        adda    dtop
        sta     ry
        lda     #1
        sta     rw
        clr     rc
        jsr     FillRect
fd_pl
        lda     fkind           a locked door: a brass padlock in the
        cmpa    #3              middle, a quarter of the door wide,
        bne     db_x            just below half way
        ldx     fptr
        ldb     10,x
        cmpb    #$FF
        beq     db_x
        jsr     DoorAt
        ldx     fptr
        lda     9,x
        suba    8,x
        cmpa    #4
        blo     db_x
        lsra
        lsra
        cmpa    #2
        bhs     fd_p1
        lda     #2
fd_p1   sta     gw
        lsra
        nega
        adda    ccol
        tfr     a,b
        clra
        std     gxw
        lda     gw              as tall as it is wide (2 rows a byte)
        lsla
        sta     gh
        ldb     #14             centred 1/14 below half way
        jsr     DFrac
        adda    dtop
        sta     gy
        lda     dhgt
        suba    gh
        lsra
        adda    gy
        sta     gy
        clr     cdark
        ldu     #obpadlk
        jsr     DrawShapeV
db_x    rts
kn_end  fcb     $E0,$00,$0E     knob (iron): top and bottom rows
kn_mid  fcb     $00,$00,$00

* Pat3: X = the colours of columns rx..rx+2, for rh rows from ry;
* then ry moves on past them
Pat3    lda     #1
        sta     rw
        lda     #3
        sta     tmp1
p3_lp   lda     ,x+
        sta     rc
        pshs    x
        jsr     FillRect
        puls    x
        inc     rx
        dec     tmp1
        bne     p3_lp
        lda     rx
        suba    #3
        sta     rx
        lda     ry
        adda    rh
        sta     ry
        rts

* Div: A = A / B (unsigned, by subtraction)
Div     pshs    b
        clr     tmp1
dz_lp   cmpa    ,s
        blo     dz_e
        suba    ,s
        inc     tmp1
        bra     dz_lp
dz_e    leas    1,s
        lda     tmp1
        rts

* DoorAt: B = a column of the door: ccol, colh, and the door's top
* (dtop: h/2 above the middle) and height (dhgt: h + h/2 - 1)
DoorAt  stb     ccol
        ldx     colhp
        lda     b,x
        sta     colh
        lsra
        sta     tmp1
        nega
        adda    #64
        sta     dtop
        lda     colh
        adda    tmp1
        deca
        sta     dhgt
        rts

* DFrac: A = dhgt / B (at least 1)
DFrac   pshs    b
        lda     dhgt
        clr     tmp1
df_lp   cmpa    ,s
        blo     df_e
        suba    ,s
        inc     tmp1
        bra     df_lp
df_e    leas    1,s
        lda     tmp1
        jmp     min1


* DkDoor: in the dark, a door or doorway in column ccol is only a
* dotted outline, like the walls': dots along its top (for a doorway,
* the top of the opening) and down its edges to the floor
DkDoor  lda     colh
        lsra
        sta     tmp1
        nega
        adda    #64
        sta     ry              the top of the door
        lda     fkind
        cmpa    #4
        bne     dk_1
        lda     colh            a doorway: below its lintel
        lsra
        lsra
        lsra
        jsr     min1
        adda    ry
        sta     ry
dk_1    jsr     DEdge
        tsta
        bne     dk_e
        lda     ccol            not an edge: a dot along the top
        sta     rx
        lda     #1
        sta     rw
        jmp     HDash
dk_e    ldb     #$0F            an edge: dots down it, on its outer
        stb     cmask           pixel, every 4th row to the floor
        ldb     #$50
        cmpa    #1
        beq     dk_2
        ldb     #$F0
        stb     cmask
        ldb     #$05
dk_2    stb     cval
        lda     #64
        adda    colh
        suba    ry
        sta     rh
        lda     ry
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     ccol
        abx
dk_lp   lda     ,x
        anda    cmask
        ora     cval
        sta     ,x
        leax    4*STRIDE,x
        lda     rh
        suba    #4
        sta     rh
        bhi     dk_lp
        rts

* the map's legend (k_legend): x, row, colour, icon (0: none), text, 0
legend  fcb     0,3,14
        fdb     0
        fcc     "WHAT THE MAP SHOWS"
        fcb     0
        fcb     0,16,10
        fdb     mi_pn
        fcc     "YOU"
        fcb     0
        fcb     0,26,10
        fdb     mi_st
        fcc     "STAIRS"
        fcb     0
        fcb     0,36,10
        fdb     mi_tr
        fcc     "TRAP"
        fcb     0
        fcb     0,46,10
        fdb     mi_dr
        fcc     "DOOR"
        fcb     0
        fcb     0,56,10
        fdb     mi_lk
        fcc     "LOCKED"
        fcb     0
        fcb     0,66,10
        fdb     mi_op
        fcc     "DOORWAY"
        fcb     0
        fcb     0,76,10
        fdb     mi_ky
        fcc     "KEY"
        fcb     0
        fcb     0,86,10
        fdb     mi_to
        fcc     "TORCH"
        fcb     0
        fcb     0,96,10
        fdb     mi_wp
        fcc     "WEAPON"
        fcb     0
        fcb     32,16,10
        fdb     mi_wl
        fcc     "WALL"
        fcb     0
        fcb     32,26,10
        fdb     mi_fl
        fcc     "FLOOR"
        fcb     0
        fcb     32,36,10
        fdb     mi_m0
        fcc     "RAT"
        fcb     0
        fcb     32,46,10
        fdb     mi_m1
        fcc     "SNAKE"
        fcb     0
        fcb     32,56,10
        fdb     mi_m2
        fcc     "SLIME"
        fcb     0
        fcb     32,66,10
        fdb     mi_m7
        fcc     "SPIDER"
        fcb     0
        fcb     32,76,10
        fdb     mi_m3
        fcc     "GOBLIN"
        fcb     0
        fcb     32,86,10
        fdb     mi_m8
        fcc     "IMP"
        fcb     0
        fcb     32,96,10
        fdb     mi_m4
        fcc     "SKELETON"
        fcb     0
        fcb     64,16,10
        fdb     mi_m5
        fcc     "ORC"
        fcb     0
        fcb     64,26,10
        fdb     mi_m9
        fcc     "WRAITH"
        fcb     0
        fcb     64,36,10
        fdb     mi_m6
        fcc     "TROLL"
        fcb     0
        fcb     64,46,10
        fdb     mi_m10
        fcc     "VAMPIRE"
        fcb     0
        fcb     64,56,10
        fdb     mi_po
        fcc     "POTION"
        fcb     0
        fcb     0,119,11
        fdb     0
        fcc     "ANY KEY: BACK"
        fcb     0
        fcb     $FF

* --- mapicons begin (generated by tools/mapicons.py) ---
mi_pn   fcb     $00,$0B,$B0,$00,$00,$BB,$BB,$00,$0B,$BB
        fcb     $BB,$B0,$00,$0B,$B0,$00,$00,$0B,$B0,$00
mi_pe   fcb     $00,$00,$B0,$00,$00,$00,$BB,$00,$0B,$BB
        fcb     $BB,$BB,$00,$00,$BB,$00,$00,$00,$B0,$00
mi_ps   fcb     $00,$0B,$B0,$00,$00,$0B,$B0,$00,$0B,$BB
        fcb     $BB,$B0,$00,$BB,$BB,$00,$00,$0B,$B0,$00
mi_pw   fcb     $00,$0B,$00,$00,$00,$BB,$00,$00,$BB,$BB
        fcb     $BB,$B0,$00,$BB,$00,$00,$00,$0B,$00,$00
mi_st   fcb     $CC,$CC,$CC,$CC,$00,$CC,$CC,$CC,$00,$00
        fcb     $CC,$CC,$00,$00,$00,$CC,$00,$00,$00,$00
mi_tr   fcb     $DD,$DD,$DD,$DD,$DA,$0A,$0A,$0D,$DA,$0A
        fcb     $0A,$0D,$D0,$00,$00,$0D,$DD,$DD,$DD,$DD
mi_dr   fcb     $EE,$E0,$0E,$EE,$EE,$E0,$0E,$EE,$EE,$E0
        fcb     $0E,$EE,$EE,$E0,$0E,$EE,$EE,$E0,$0E,$EE
mi_lk   fcb     $EE,$E0,$0E,$EE,$EE,$BB,$BB,$EE,$EE,$B0
        fcb     $0B,$EE,$EE,$BB,$BB,$EE,$EE,$E0,$0E,$EE
mi_op   fcb     $EE,$EE,$EE,$EE,$E4,$44,$44,$4E,$E4,$44
        fcb     $44,$4E,$E4,$44,$44,$4E,$EE,$EE,$EE,$EE
mi_ky   fcb     $44,$44,$44,$44,$4B,$B4,$44,$44,$B4,$4B
        fcb     $BB,$BB,$4B,$B4,$4B,$4B,$44,$44,$44,$44
mi_to   fcb     $44,$4D,$B4,$44,$44,$DB,$BD,$44,$44,$4D
        fcb     $D4,$44,$44,$4E,$E4,$44,$44,$4E,$E4,$44
mi_wp   fcb     $44,$44,$44,$44,$44,$B4,$44,$44,$EE,$BA
        fcb     $AA,$AA,$44,$B4,$44,$44,$44,$44,$44,$44
mi_po   fcb     $44,$4E,$E4,$44,$44,$49,$94,$44,$44,$DD
        fcb     $DD,$44,$4D,$DD,$DD,$D4,$44,$DD,$DD,$44
mi_m0   fcb     $44,$44,$44,$44,$44,$44,$43,$B4,$33,$33
        fcb     $33,$33,$44,$34,$43,$44,$44,$44,$44,$44
mi_m1   fcb     $44,$44,$44,$EB,$E4,$44,$EE,$EE,$EE,$4E
        fcb     $E4,$44,$4E,$EE,$44,$44,$44,$44,$44,$44
mi_m2   fcb     $44,$44,$44,$44,$44,$CC,$CC,$44,$4C,$0C
        fcb     $C0,$C4,$CC,$CC,$CC,$CC,$CC,$CC,$CC,$CC
mi_m3   fcb     $44,$22,$22,$44,$44,$B2,$B2,$44,$42,$22
        fcb     $22,$24,$44,$22,$22,$44,$44,$24,$42,$44
mi_m4   fcb     $44,$AA,$AA,$44,$44,$0A,$0A,$44,$44,$4A
        fcb     $A4,$44,$4A,$AA,$AA,$A4,$44,$A4,$4A,$44
mi_m5   fcb     $4D,$DD,$DD,$D4,$4D,$BD,$DB,$D4,$DD,$DD
        fcb     $DD,$DD,$4D,$DD,$DD,$D4,$4D,$D4,$4D,$D4
mi_m6   fcb     $66,$66,$66,$66,$6B,$66,$66,$B6,$66,$66
        fcb     $66,$66,$66,$66,$66,$66,$66,$64,$46,$66
mi_m7   fcb     $04,$04,$40,$40,$40,$00,$00,$04,$00,$D0
        fcb     $0D,$00,$40,$00,$00,$04,$04,$04,$40,$40
mi_m8   fcb     $47,$44,$44,$74,$47,$77,$77,$74,$47,$B7
        fcb     $7B,$74,$77,$77,$77,$77,$44,$74,$47,$44
mi_m9   fcb     $44,$99,$99,$44,$49,$00,$00,$94,$49,$B0
        fcb     $0B,$94,$49,$99,$99,$94,$49,$49,$94,$94
mi_m10  fcb     $44,$00,$00,$44,$44,$AA,$AA,$44,$4D,$AD
        fcb     $DA,$D4,$11,$11,$11,$11,$11,$11,$11,$11
mi_wl   fcb     $55,$55,$55,$55,$55,$55,$55,$55,$55,$55
        fcb     $55,$55,$55,$55,$55,$55,$55,$55,$55,$55
mi_fl   fcb     $44,$44,$44,$44,$44,$44,$44,$44,$44,$44
        fcb     $44,$44,$44,$44,$44,$44,$44,$44,$44,$44
* --- mapicons end ---
* --- DrawInfoD: the info panel's values (from DrawInfo) ------------
* --- K, L, the menu and pause (from main via k_data) ---------------
* DataKey: A = 11 L load, 13 K save (each asks first: pressed again
* straight after, it's done), 14 the menu, 15 pause, $40 save and $41
* load now (chosen from the menu)
DataKey cmpa    #14
        bhs     dk_now
        cmpa    ldask
        beq     dk_go
        sta     ldask
        ldx     #m_ldask
        cmpa    #11
        beq     dk_ask
        ldx     #m_svask
dk_ask  lda     #11
        jsr     LogLine
        jmp     ks_end
dk_go   cmpa    #11
        beq     dk_ld
        bra     dk_sv
dk_now  clr     ldask
        cmpa    #15
        blo     MenuD
        beq     PauseD
        cmpa    #$40
        beq     dk_sv
dk_ld   clr     ldask
        ldx     #s_dlod         (said below the view meanwhile)
        stx     dkmsg
        ldx     #LoadD
        jmp     Go36
dk_sv   clr     ldask
        ldx     #s_dsav
        stx     dkmsg
        ldx     #SaveD
        jmp     Go36

* PauseD: BREAK: nothing moves until a key is pressed
PauseD  ldx     #m_pause
        lda     #11
        jsr     LogLine
        jsr     WaitKey
        jmp     ks_end

* MenuD: ENTER or F1: the game menu, over the view and the panel, like
* the help pages. The game waits while it's up. A key 1-5 chooses
* (by handing main a key to act on), any other goes back
MenuD   jsr     ToBuffer
        clr     rx
        clr     ry
        ldd     #160*256+128
        std     rw
        clr     rc
        jsr     FillRect
        inc     jrep            (not journalled: redrawn after)
        ldu     #mnpg
        bsr     MnList
        ldu     #mn_son         the switches as they are
        tst     fquiet
        beq     mn_a
        ldu     #mn_soff
mn_a    bsr     MnList
        ldu     #mn_ton
        tst     nosmth
        beq     mn_b
        ldu     #mn_toff
mn_b    bsr     MnList
        clr     jrep
        jsr     ShowKey
        ldu     #400            which of 1-5 is down: looked for over
mk_try  ldx     #mnkeys         ~15 ms (a key's contact can bounce
        ldb     #$FD            just after AnyKey saw it)
mk_lp   stb     $FF02
        lda     $FF00
        bita    #$10
        beq     mk_got
        leax    1,x
        lslb
        orb     #1
        cmpb    #$BF            (past 5)
        bne     mk_lp
        leau    -1,u
        bne     mk_try
        jmp     kh_end0
mk_got  lda     ,x
        cmpa    #12             4, sound, and 5, smooth steps: switched
        bne     mk_g2           here, and the menu shows them again
        jsr     SndOff
        lda     fquiet
        eora    #1
        sta     fquiet
        bra     mk_g3
mk_g2   cmpa    #8
        bne     mk_g4
        lda     nosmth
        eora    #1
        sta     nosmth
mk_g3   jmp     MenuD
mk_g4   sta     pendk           the others: back to the game for them
        jmp     kh_end0
MnList  lda     ,u+             lines: x, row, colour, text, 0;
        cmpa    #$FF            $FF ends them
        beq     ml_x
        sta     tcol
        ldd     ,u++
        sta     trow
        tfr     b,a
        clrb
        pshs    u
        jsr     SetColors
        puls    u
        jsr     PutStr
        bra     MnList
ml_x    rts
mnkeys  fcb     $40,$41,9,12,8  what 1-5 do: the keys they stand for
mnpg    fcb     4,4,14
        fcc     "GAME MENU"
        fcb     0
        fcb     4,20,12
        fcc     "1  SAVE YOUR GAME"
        fcb     0
        fcb     4,30,12
        fcc     "2  LOAD YOUR SAVED GAME"
        fcb     0
        fcb     4,40,12
        fcc     "3  HELP"
        fcb     0
        fcb     4,50,12
        fcc     "4  SOUND:"
        fcb     0
        fcb     4,60,12
        fcc     "5  SMOOTH STEPS:"
        fcb     0
        fcb     4,92,10
        fcc     "THE GAME WAITS WHILE THIS MENU IS UP."
        fcb     0
        fcb     4,118,11
        fcc     "ANY OTHER KEY: BACK TO THE GAME"
        fcb     0
        fcb     $FF
mn_son  fcb     MNSTX,50,7
        fcc     "ON"
        fcb     0,$FF
mn_soff fcb     MNSTX,50,7
        fcc     "OFF"
        fcb     0,$FF
mn_ton  fcb     MNSTX,60,7
        fcc     "ON"
        fcb     0,$FF
mn_toff fcb     MNSTX,60,7
        fcc     "OFF"
        fcb     0,$FF
MNSTX   equ     60
m_ldask fcc     "Press L again to load your game."
        fcb     0
m_svask fcc     "Press K again to save your game."
        fcb     0
m_pause fcc     "Paused. Press any key."
        fcb     0
* GrowlD: the nearest monster within 7 steps (DIST, as the monsters
* last measured it) makes its noise, from the samples (10 + type),
* at a volume by its distance; not while another sound plays
GrowlD  jsr     Rand            the next in 1.5-3.6 s
        andb    #127
        addb    #90
        stb     gcd
        tst     pcmok
        beq     gl_none
        tst     fpcm            (something playing: not now)
        bne     gl_none
        tst     fvol
        bne     gl_none
        ldx     #OBJ
        ldd     #$08FF          nearest so far (8: none), its type
gl_scan   ldb     ,x
        cmpb    #O_MON
        blo     gl_next
        cmpa    DIST-OBJ,x
        bls     gl_next
        lda     DIST-OBJ,x
        andb    #$0F
        stb     gltyp
gl_next    leax    1,x
        cmpx    #OBJ+NCELL
        blo     gl_scan
        cmpa    #8
        bhs     gl_none
        ldx     #glvol
        lda     a,x
        sta     pvol
        ldb     gltyp
        addb    #11
        jsr     PcmPlay
gl_none    rts
glvol   fcb     0,0,1,1,2,2,3,3 volume by distance 0-7
gltyp   rmb     1
********************************************************************
* More of the player, copied to LOW2 at start: playing samples. It
* loads with the view data (at $6000, before that is copied to its
* page), so it takes no room from the one-shot area.
* Always mapped, and never in the samples' window ($2000-$3FFF).
********************************************************************
low2img
        phase   LOW2
* PcmTry: A = a sound: if it has a sample (pcmof), play that (at
* full volume) and return carry set; else carry clear. A blow that lands is a chop, a
* clank on bone (skeletons), a clang on armour (orcs); footsteps take
* turns. Called by Sfx.
PcmTry  pshs    d,x,cc
        ldx     #pcmof
        ldb     a,x
        beq     pt_no
        cmpb    #1
        bne     pt_go
        lda     mtype
        cmpa    #4
        bne     pt_1
        ldb     #3
pt_1    cmpa    #5
        bne     pt_go
        ldb     #2
pt_go   cmpb    #7              a footstep: left, right, left...
        bne     pt_g1
        lda     steps
        lsra
        bcc     pt_g1
        incb
pt_g1   clr     pvol
        bsr     PcmPlay
        puls    cc,d,x
        orcc    #1
        rts
pt_no   puls    cc,d,x
        andcc   #$FE
        rts

* PcmPlay: play sample B (from 1) at volume pvol (0 loudest-3)
pp_off  rts
PcmPlay tst     <fquiet         (sound off, N: no samples either; the
        bne     pp_off          growls and wake noises came here)
        pshs    d,x,y,cc
        lda     pvol            its volume table, at the page's end
        ldb     #64             ($3F00 + 64 x volume)
        mul
        stb     <fvlo
        ldb     2,s             (B, as it came)
        jsr     SndStop         (what's playing stops now: FirqP
*                               doesn't run, nor map its page, after;
*                               interrupts stay on while the page is
*                               at $2000: nothing they use is there)
        lda     #PCMPG          its page, start, end and period in
        sta     $FFA1           lines, from the table in the first page
        lda     #7
        mul
        addd    #$2000-3
        tfr     d,x
        lda     ,x+
        sta     fpg
        ldd     ,x              its start, patched into FirqP
        std     fp_ld+1
        lda     5,x
        ldb     #$39
        stb     $FFA1
        ldb     #1
        stb     fpcm
        clr     fvol            (a sound cut short is over)
        clr     fvol2
        ldx     #FirqP          the FIRQ for samples, from the next
        ldy     #FirqPT         VBORD
        jsr     SndQ
        puls    cc,d,x,y,pc

* Growl: once a VBL (Idle): now and then the nearest monster within
* 7 steps makes its noise, quieter the farther it is (GrowlD, in the
* view data page)
Growl   dec     gcd
        bne     gr_x
        lda     #DATAPG
        sta     $FFA7
        jsr     GrowlD
        jmp     MapBack
gr_x    rts
* WakeSnd: A = a monster's object byte: it has just woken to hunt
* you, and makes its noise, loud (keeps all)
WakeSnd tst     pcmok
        beq     ws_x
        pshs    d
        anda    #$0F
        tfr     a,b
        addb    #11
        clr     pvol
        jsr     PcmPlay
        puls    d
ws_x    rts
* FirqP: the FIRQ while a sample plays, one level each time. The
* sample's page goes in at $2000 for a moment (this is never what was
* interrupted: it runs below the stack); its address and its volume
* table entry are patched into the instructions themselves, so only D
* is used. A level is 0-63; $80 ends the sample.
FirqP   std     <fsv
        lda     $FF93           acknowledge the timer
        anda    #$3F            (bits 6-7 aren't flags)
        cmpa    #$20            (anything else: FqSlow)
        lbne    FqSlow
FirqPT  dec     scnt            the next event is the split's?
        bne     fp_go
        ldd     splv
        std     $FEF5
fp_go   lda     <fpg
        sta     $FFA1
fp_ld   ldb     $2000           the next level (address patched)
        bmi     fp_end
        addb    <fvlo           through the volume table
        stb     fp_tb+2
fp_tb   lda     $3F00           (low byte patched)
        sta     $FF20
        lda     #$39
        sta     $FFA1
        inc     fp_ld+2         on to the next
        bne     fp_x
        inc     fp_ld+1
fp_x    ldd     <fsv
        rti
fp_end  lda     #$39            the end: the program's page back,
        sta     $FFA1           the DAC to its middle, and no sound
        lda     #$80            from here (SndEnd)
        sta     $FF20
        clr     <fpcm
        jmp     SndEnd
* Sense: now and then (1 in 8 after a move) a hidden trap or a secret
* door next to you gives itself away as a feeling, without saying
* where: search to find it.
Sense   lda     #8
        jsr     RandN
        tsta
        bne     sn_x9
        clr     gdir
sn_lp9   ldb     gdir
        ldx     #dirx
        lda     b,x
        adda    posx
        ldx     #diry
        ldb     b,x
        addb    posy
        jsr     GetObj
        ldx     #m_draft
        cmpa    #O_SECRT
        beq     sn_say9
        ldx     #m_uneasy
        cmpa    #O_TRAP
        beq     sn_say9
        inc     gdir
        lda     gdir
        cmpa    #4
        blo     sn_lp9
sn_x9    rts
sn_say9  lda     #10
        jmp     LogLine
m_draft fcc     "You feel a faint draft."
        fcb     0
m_uneasy fcc    "Something feels wrong here."
        fcb     0
pvol    fcb     0               the next sample's volume (0-3)
* for saving: what Disk BASIC's disk routine keeps in RAM ($097E-$0989:
* where each drive's head is, its NMI's return...), the jump to its NMI
* handler (from $0109, where BASIC's vector at $FEFD leads) and the
* drive the game came from, as they were at start
dbstash rmb     12
dbnmi   rmb     3
dbdrv   rmb     1
dskok   fcb     0               Disk BASIC was there at start
* Go36: jump to X in the save page (the view work page at $E000)
Go36    ldb     #DATAPG2
        stb     $FFA7
        jmp     ,x
gcd     fcb     120             1/60 s to the next growl
low2top
        dephase
low2end
dataend

********************************************************************
* View work page: RAM only (physical $3C), mapped at $C000-$DFFF
* while the 3D view is drawn (screen rows 153 on: the view, rows 0-127,
* is below it). Filled at start-up: the floor grids' dots (GridGen)
* and each face's column half heights (HtGen).
********************************************************************
DATAPG2 equ     $36
        org     $C000
gstand  rmb     GSTANDSZ        the floor grids
ghalf   rmb     GHALFSZ
gdiag   rmb     GDIAGSZ
htbuf   rmb     HTSZ            the faces' column heights
data2end

********************************************************************
* The save page: saving and loading, and the end screen, from $F928
* in the view work page
* (mapped at $E000 by Go36). It loads straight there: the build puts
* a byte into the MMU ($FFA1) before it, so LOADM sees the work page
* at $2000, and another after it to put the program's page back (the
* org here only keeps it apart from the rest)
********************************************************************
        org     $A000           (only keeps it apart from the rest)
* The sprites (monsters and things on the floor), in the view work
* page ($36, at $C000 while the view is drawn) after the grids and
* heights, at SPRPG. They load straight there, with the save page
* after them (see below)
sprimg
        phase   SPRPG
* --- sprites begin (generated by tools/sprites.py) ---
* Monster and floor-thing shapes: rectangles x0,y0,x1,y1 (256ths of the box) and
* a colour; $01 = the monster's colour; $BB parts show in the dark
shrat   fcb     73,128,219,210,$01
        fcb     37,155,73,210,$01
        fcb     101,119,219,210,$01
        fcb     55,137,238,183,$01
        fcb     46,146,247,174,$01
        fcb     27,174,37,201,$01
        fcb     219,128,229,192,$01
        fcb     46,201,201,210,$55
        fcb     46,210,73,219,$55
        fcb     155,210,183,219,$55
        fcb     46,192,55,229,$55
        fcb     192,101,210,119,$77
        fcb     183,110,201,128,$77
        fcb     37,219,64,229,$77
        fcb     146,219,174,229,$77
        fcb     9,192,27,201,$77
        fcb     0,201,9,219,$77
        fcb     192,219,210,229,$77
        fcb     18,229,37,238,$77
        fcb     210,110,219,119,$77
        fcb     247,155,255,165,$77
        fcb     9,219,18,229,$77
        fcb     219,137,229,155,$00
        fcb     210,146,219,155,$00
        fcb     229,174,238,183,$AA
        fcb     247,174,255,183,$AA
        fcb     219,183,229,192,$AA
        fcb     210,137,219,146,$BB
        fcb     $FF
shsnk   fcb     27,192,247,255,$01
        fcb     110,37,165,101,$01
        fcb     64,165,201,255,$01
        fcb     91,55,183,82,$01
        fcb     18,201,255,247,$01
        fcb     128,110,146,255,$01
        fcb     101,46,174,91,$01
        fcb     119,146,155,255,$01
        fcb     46,174,219,255,$01
        fcb     110,155,165,255,$01
        fcb     37,183,238,255,$01
        fcb     9,229,18,247,$01
        fcb     18,247,27,255,$01
        fcb     18,238,255,247,$00
        fcb     27,210,247,219,$00
        fcb     46,183,229,192,$00
        fcb     128,82,146,91,$00
        fcb     101,64,110,73,$00
        fcb     165,64,174,73,$00
        fcb     137,110,146,128,$33
        fcb     137,137,146,155,$33
        fcb     155,192,165,210,$33
        fcb     219,219,229,238,$33
        fcb     128,128,137,137,$33
        fcb     128,155,137,165,$33
        fcb     119,165,128,174,$33
        fcb     64,174,73,183,$33
        fcb     91,174,101,183,$33
        fcb     137,174,146,183,$33
        fcb     165,174,174,183,$33
        fcb     64,192,73,201,$33
        fcb     110,192,119,201,$33
        fcb     201,192,210,201,$33
        fcb     46,201,55,210,$33
        fcb     82,201,91,210,$33
        fcb     119,201,128,210,$33
        fcb     192,201,201,210,$33
        fcb     229,201,238,210,$33
        fcb     37,219,46,229,$33
        fcb     82,219,91,229,$33
        fcb     128,219,137,229,$33
        fcb     174,219,183,229,$33
        fcb     55,229,64,238,$33
        fcb     110,229,119,238,$33
        fcb     165,229,174,238,$33
        fcb     101,55,119,64,$BB
        fcb     155,55,165,73,$BB
        fcb     165,55,174,64,$BB
        fcb     110,64,119,73,$BB
        fcb     128,101,146,110,$DD
        fcb     119,110,128,119,$DD
        fcb     146,110,155,119,$DD
        fcb     $FF
shslm   fcb     16,96,232,224,$01
        fcb     48,48,184,224,$01
        fcb     8,128,248,224,$01
        fcb     72,32,144,240,$01
        fcb     32,64,208,224,$01
        fcb     0,160,255,224,$01
        fcb     24,80,216,224,$01
        fcb     8,112,240,224,$01
        fcb     184,224,248,240,$22
        fcb     8,224,56,240,$22
        fcb     64,224,104,240,$22
        fcb     136,224,176,240,$22
        fcb     104,240,136,255,$22
        fcb     0,192,8,224,$22
        fcb     248,192,255,224,$22
        fcb     8,208,16,240,$22
        fcb     56,208,64,224,$22
        fcb     176,208,184,224,$22
        fcb     240,208,248,240,$22
        fcb     40,240,48,255,$22
        fcb     192,240,200,255,$22
        fcb     64,80,88,128,$BB
        fcb     144,80,168,128,$BB
        fcb     104,144,144,176,$00
        fcb     96,144,152,160,$00
        fcb     72,96,80,112,$00
        fcb     152,96,160,112,$00
        fcb     88,16,96,48,$AA
        fcb     96,16,104,32,$AA
        fcb     56,80,64,96,$AA
        fcb     $FF
shgob   fcb     55,21,201,78,$01
        fcb     55,185,110,249,$01
        fcb     165,185,219,249,$01
        fcb     18,107,238,156,$01
        fcb     91,7,165,185,$01
        fcb     37,36,219,57,$01
        fcb     73,14,183,85,$01
        fcb     0,28,37,36,$01
        fcb     219,28,238,43,$01
        fcb     201,156,238,164,$01
        fcb     110,185,128,199,$01
        fcb     146,185,165,199,$01
        fcb     238,28,255,36,$01
        fcb     18,36,37,43,$01
        fcb     55,92,201,185,$EE
        fcb     37,100,219,142,$EE
        fcb     238,149,255,164,$EE
        fcb     37,235,110,249,$00
        fcb     165,235,238,249,$00
        fcb     110,71,165,85,$00
        fcb     73,71,183,78,$00
        fcb     0,21,18,28,$00
        fcb     238,21,255,28,$00
        fcb     73,50,91,57,$00
        fcb     165,50,183,57,$00
        fcb     128,64,146,85,$00
        fcb     91,78,110,85,$00
        fcb     73,114,91,121,$00
        fcb     165,114,183,121,$00
        fcb     110,242,128,249,$00
        fcb     238,242,255,249,$00
        fcb     37,156,201,164,$55
        fcb     238,114,255,149,$AA
        fcb     91,71,110,78,$AA
        fcb     146,71,165,78,$AA
        fcb     55,43,73,57,$BB
        fcb     165,43,201,50,$BB
        fcb     73,43,91,50,$BB
        fcb     183,50,201,57,$BB
        fcb     110,156,128,164,$BB
        fcb     $FF
shskl   fcb     73,0,183,66,$01
        fcb     37,15,219,44,$01
        fcb     55,168,73,249,$01
        fcb     183,168,201,249,$01
        fcb     219,88,255,146,$01
        fcb     110,66,146,95,$01
        fcb     128,117,146,176,$01
        fcb     18,88,37,139,$01
        fcb     55,7,201,59,$01
        fcb     55,73,201,80,$01
        fcb     73,102,183,110,$01
        fcb     73,117,183,124,$01
        fcb     73,161,183,168,$01
        fcb     73,88,183,95,$01
        fcb     91,132,183,139,$01
        fcb     37,234,91,249,$01
        fcb     165,234,219,249,$01
        fcb     201,80,219,102,$01
        fcb     37,80,55,95,$01
        fcb     37,132,55,146,$01
        fcb     55,80,73,88,$01
        fcb     183,80,201,88,$01
        fcb     73,168,91,176,$01
        fcb     110,168,128,176,$01
        fcb     165,168,183,176,$01
        fcb     73,197,91,205,$01
        fcb     165,197,183,205,$01
        fcb     91,241,110,249,$01
        fcb     219,241,238,249,$01
        fcb     55,22,91,37,$00
        fcb     165,22,201,37,$00
        fcb     110,37,146,44,$00
        fcb     73,51,91,59,$00
        fcb     110,51,128,59,$00
        fcb     146,51,165,59,$00
        fcb     238,51,255,139,$55
        fcb     238,124,255,139,$EE
        fcb     73,29,91,37,$BB
        fcb     165,29,183,37,$BB
        fcb     $FF
shorc   fcb     48,88,192,168,$55
        fcb     80,0,176,168,$55
        fcb     32,101,255,141,$55
        fcb     48,13,208,74,$55
        fcb     240,88,255,162,$55
        fcb     32,88,208,141,$55
        fcb     192,148,208,249,$55
        fcb     64,7,192,81,$55
        fcb     16,94,224,141,$55
        fcb     48,34,208,74,$01
        fcb     48,168,112,249,$01
        fcb     144,168,208,249,$01
        fcb     0,101,32,148,$01
        fcb     208,101,240,148,$01
        fcb     80,74,176,88,$01
        fcb     64,74,192,81,$01
        fcb     48,27,208,34,$00
        fcb     48,236,128,249,$00
        fcb     144,236,224,249,$00
        fcb     80,61,176,67,$00
        fcb     112,54,144,67,$00
        fcb     80,40,96,47,$00
        fcb     160,40,176,47,$00
        fcb     80,108,96,115,$00
        fcb     160,108,176,115,$00
        fcb     32,243,48,249,$00
        fcb     224,243,240,249,$00
        fcb     208,74,255,88,$AA
        fcb     64,61,80,74,$AA
        fcb     176,61,192,74,$AA
        fcb     192,81,208,88,$AA
        fcb     224,88,240,94,$AA
        fcb     48,141,192,148,$EE
        fcb     64,34,80,47,$BB
        fcb     160,34,192,40,$BB
        fcb     80,34,96,40,$BB
        fcb     176,40,192,47,$BB
        fcb     112,141,128,148,$BB
        fcb     $FF
shtrl   fcb     77,8,179,188,$01
        fcb     64,68,128,248,$01
        fcb     51,68,205,143,$01
        fcb     0,98,38,166,$01
        fcb     141,188,192,248,$01
        fcb     218,98,255,196,$01
        fcb     26,75,230,105,$01
        fcb     64,15,192,60,$01
        fcb     90,0,166,188,$01
        fcb     13,83,38,173,$01
        fcb     38,68,218,105,$01
        fcb     230,83,243,203,$01
        fcb     179,143,192,248,$01
        fcb     64,151,192,181,$EE
        fcb     218,151,255,196,$EE
        fcb     243,136,255,203,$EE
        fcb     230,143,243,203,$EE
        fcb     51,233,128,248,$00
        fcb     141,233,205,248,$00
        fcb     90,53,166,60,$00
        fcb     77,23,102,38,$00
        fcb     154,23,179,38,$00
        fcb     115,45,141,60,$00
        fcb     77,90,90,98,$00
        fcb     166,90,179,98,$00
        fcb     128,166,141,173,$00
        fcb     38,241,51,248,$00
        fcb     205,241,218,248,$00
        fcb     243,173,255,203,$33
        fcb     230,188,243,203,$33
        fcb     77,53,90,60,$AA
        fcb     166,53,179,60,$AA
        fcb     77,30,90,38,$BB
        fcb     166,30,179,38,$BB
        fcb     $FF
shspd   fcb     73,37,183,110,$01
        fcb     101,24,155,183,$01
        fcb     64,49,192,98,$01
        fcb     91,134,165,171,$01
        fcb     91,24,165,122,$01
        fcb     82,110,174,122,$01
        fcb     0,85,9,110,$00
        fcb     55,85,73,98,$00
        fcb     183,85,201,98,$00
        fcb     247,85,255,110,$00
        fcb     55,122,73,134,$00
        fcb     183,122,201,134,$00
        fcb     82,146,91,171,$00
        fcb     165,146,174,171,$00
        fcb     101,183,119,195,$00
        fcb     137,183,155,195,$00
        fcb     27,49,37,61,$00
        fcb     219,49,229,61,$00
        fcb     18,61,27,73,$00
        fcb     37,61,46,73,$00
        fcb     210,61,219,73,$00
        fcb     229,61,238,73,$00
        fcb     9,73,18,85,$00
        fcb     46,73,55,85,$00
        fcb     201,73,210,85,$00
        fcb     238,73,247,85,$00
        fcb     46,98,55,110,$00
        fcb     201,98,210,110,$00
        fcb     37,110,46,122,$00
        fcb     210,110,219,122,$00
        fcb     27,122,37,134,$00
        fcb     219,122,229,134,$00
        fcb     18,134,27,146,$00
        fcb     46,134,55,146,$00
        fcb     73,134,82,146,$00
        fcb     174,134,183,146,$00
        fcb     201,134,210,146,$00
        fcb     229,134,238,146,$00
        fcb     9,146,18,158,$00
        fcb     37,146,46,158,$00
        fcb     210,146,219,158,$00
        fcb     238,146,247,158,$00
        fcb     0,158,9,171,$00
        fcb     27,158,37,171,$00
        fcb     219,158,229,171,$00
        fcb     247,158,255,171,$00
        fcb     18,171,27,183,$00
        fcb     73,171,82,183,$00
        fcb     174,171,183,183,$00
        fcb     229,171,238,183,$00
        fcb     9,183,18,195,$00
        fcb     64,183,73,195,$00
        fcb     183,183,192,195,$00
        fcb     238,183,247,195,$00
        fcb     0,195,9,207,$00
        fcb     55,195,64,207,$00
        fcb     192,195,201,207,$00
        fcb     247,195,255,207,$00
        fcb     46,207,55,219,$00
        fcb     201,207,210,219,$00
        fcb     37,219,46,232,$00
        fcb     210,219,219,232,$00
        fcb     27,232,37,244,$00
        fcb     219,232,229,244,$00
        fcb     101,146,119,171,$DD
        fcb     137,146,155,171,$DD
        fcb     $FF
shimp   fcb     73,21,165,171,$01
        fcb     37,32,201,75,$01
        fcb     55,96,183,160,$01
        fcb     73,171,110,224,$01
        fcb     128,171,165,224,$01
        fcb     0,117,238,128,$01
        fcb     55,21,183,85,$01
        fcb     0,96,18,139,$01
        fcb     219,96,238,139,$01
        fcb     37,0,55,21,$01
        fcb     183,0,201,21,$01
        fcb     37,128,201,139,$01
        fcb     165,213,201,224,$01
        fcb     55,11,73,85,$01
        fcb     165,11,183,85,$01
        fcb     18,107,37,128,$01
        fcb     201,107,219,128,$01
        fcb     238,181,255,192,$01
        fcb     219,192,238,203,$01
        fcb     201,203,219,213,$01
        fcb     55,213,73,235,$01
        fcb     91,64,146,75,$00
        fcb     55,224,91,235,$00
        fcb     146,224,183,235,$00
        fcb     73,43,91,53,$00
        fcb     146,43,165,53,$00
        fcb     73,64,91,75,$AA
        fcb     110,64,128,75,$AA
        fcb     146,64,165,75,$AA
        fcb     55,43,73,53,$BB
        fcb     165,43,183,53,$BB
        fcb     $FF
shwrt   fcb     55,12,201,146,$01
        fcb     37,18,219,67,$01
        fcb     91,0,165,152,$01
        fcb     37,110,219,146,$01
        fcb     18,55,238,67,$01
        fcb     0,61,18,98,$01
        fcb     238,61,255,98,$01
        fcb     37,146,55,165,$01
        fcb     201,146,219,165,$01
        fcb     110,152,128,171,$01
        fcb     73,6,183,146,$01
        fcb     146,152,165,165,$01
        fcb     18,67,37,73,$01
        fcb     219,67,238,73,$01
        fcb     55,146,73,152,$01
        fcb     183,146,201,152,$01
        fcb     91,152,110,158,$01
        fcb     91,18,165,49,$00
        fcb     73,24,183,43,$00
        fcb     0,85,18,98,$AA
        fcb     238,85,255,98,$AA
        fcb     91,30,110,37,$BB
        fcb     146,30,165,37,$BB
        fcb     $FF
shvmp   fcb     0,61,255,158,$01
        fcb     0,158,91,226,$01
        fcb     183,158,255,226,$01
        fcb     55,55,201,158,$01
        fcb     18,226,55,232,$01
        fcb     201,226,238,232,$01
        fcb     91,79,165,158,$00
        fcb     146,158,183,244,$00
        fcb     73,165,110,244,$00
        fcb     73,0,183,49,$00
        fcb     55,213,73,244,$00
        fcb     183,213,201,244,$00
        fcb     55,6,201,43,$00
        fcb     73,67,91,79,$00
        fcb     165,67,183,79,$00
        fcb     91,73,110,244,$00
        fcb     37,232,55,244,$00
        fcb     201,232,219,244,$00
        fcb     146,73,165,244,$00
        fcb     110,158,128,165,$00
        fcb     73,12,183,37,$AA
        fcb     91,43,165,55,$AA
        fcb     55,18,201,37,$AA
        fcb     55,37,91,43,$AA
        fcb     110,37,146,55,$AA
        fcb     165,37,183,49,$AA
        fcb     0,116,18,128,$AA
        fcb     238,116,255,128,$AA
        fcb     183,37,201,43,$AA
        fcb     73,43,91,49,$AA
        fcb     18,49,55,61,$DD
        fcb     201,49,238,61,$DD
        fcb     73,24,91,30,$DD
        fcb     165,24,183,30,$DD
        fcb     $FF
obtrap  fcb     0,128,255,255,$DD
        fcb     11,160,245,224,$00
        fcb     11,64,43,128,$AA
        fcb     75,64,107,128,$AA
        fcb     139,64,171,128,$AA
        fcb     203,64,235,128,$AA
        fcb     21,0,32,192,$AA
        fcb     85,0,96,192,$AA
        fcb     149,0,160,192,$AA
        fcb     213,0,224,192,$AA
        fcb     21,64,32,192,$44
        fcb     85,64,96,192,$44
        fcb     149,64,160,192,$44
        fcb     213,64,224,192,$44
        fcb     $FF
obstair fcb     0,0,255,255,$00
        fcb     11,43,245,85,$44
        fcb     32,128,224,171,$44
        fcb     64,213,192,255,$55
        fcb     $FF
obkey   fcb     85,64,255,128,$BB
        fcb     21,0,85,64,$BB
        fcb     21,192,85,255,$BB
        fcb     0,64,21,192,$BB
        fcb     85,128,107,192,$BB
        fcb     192,128,213,192,$BB
        fcb     235,128,255,192,$BB
        fcb     43,64,64,192,$00
        fcb     $FF
obtorch fcb     0,171,183,255,$EE
        fcb     183,43,238,213,$DD
        fcb     201,0,219,255,$DD
        fcb     238,85,255,128,$DD
        fcb     201,43,219,213,$BB
        fcb     219,85,238,128,$BB
        fcb     $FF
obdagr  fcb     80,128,176,192,$AA
        fcb     64,64,80,255,$BB
        fcb     48,128,64,192,$BB
        fcb     0,128,48,192,$EE
        fcb     $FF
obswrd  fcb     64,128,255,192,$AA
        fcb     0,128,48,192,$EE
        fcb     48,64,64,255,$BB
        fcb     $FF
obaxe   fcb     0,64,176,128,$EE
        fcb     176,0,208,255,$AA
        fcb     208,64,224,192,$AA
        fcb     224,128,240,192,$AA
        fcb     $FF
obpadlk fcb     0,96,255,255,$BB
        fcb     55,0,201,32,$AA
        fcb     37,16,73,96,$AA
        fcb     183,32,219,96,$AA
        fcb     201,16,219,96,$AA
        fcb     110,144,146,224,$00
        fcb     91,144,165,176,$00
        fcb     $FF
* --- sprites end ---
sprtop
        dephase
sprend
        phase   SVPG
* --- saving and loading, in the view work page ---------------------
* The saved game is DUNGEON.SAV on the game's disk (made by the build,
* SVSEC+1 sectors): sector 0 a stamp, then the player's state and the
* level, from SVBEG on. Disk BASIC's disk routine, DSKCON, does the
* reading and writing: for each go, its page goes back at $C000 (from
* the copy made at start in page $37), with what it keeps in RAM, its
* NMI vector and 0.89 MHz; the sound stops meanwhile.
SaveD   jsr     DskGo           (Disk BASIC, and the file)
        lbne    sv_say
        ldx     #svstamp        sector 0: the stamp
        ldu     #QBUF+512
        ldb     #10
sv_st   lda     ,x+
        sta     ,u+
        decb
        bne     sv_st
        ldx     #QBUF+512
        clrb
        lda     #3
        jsr     DskRw
        lbne    sv_err
        ldx     #SVBEG          then the game
        ldb     #1
sv_lp   lda     #3
        jsr     DskRw
        lbne    sv_err
        leax    256,x
        incb
        cmpb    #SVSEC+1
        blo     sv_lp
        ldx     #m_saved
        lda     #11
        lbra    sv_say
sv_err  ldx     #m_dkerr
        lda     #13
sv_say  tst     dskok           (without Disk BASIC, DskOn never ran:
        beq     sv_s2           nothing to put back)
        pshs    a,x
        jsr     DskOff
        puls    a,x
sv_s2   jsr     LogLine
        jmp     ks_end

* LoadD: load the saved game (asked first by DataKey)
LoadD
        jsr     DskGo
        lbne    sv_say
        ldx     #QBUF+512       its stamp: this version's save?
        clrb
        lda     #2
        jsr     DskRw
        lbne    sv_err
        ldx     #QBUF+512
        ldu     #svstamp
        ldb     #10
ld_st   lda     ,x+
        cmpa    ,u+
        lbne    ld_none
        decb
        bne     ld_st
        ldy     #keep           what the game keeps of now, not of
        ldu     #QBUF+768       then: which screen is hidden, the
ld_k1   ldx     ,y++            CPU, the log's state...
        beq     ld_rd
        ldb     ,y+
ld_k2   lda     ,x+
        sta     ,u+
        decb
        bne     ld_k2
        bra     ld_k1
ld_rd   ldx     #SVBEG
        ldb     #1
ld_lp   lda     #2
        jsr     DskRw
        lbne    ld_bad
        leax    256,x
        incb
        cmpb    #SVSEC+1
        blo     ld_lp
        jsr     ld_back
        clr     mapmode         the 3D view, everything drawn anew
        ldx     #shp            (the panel's shadows, the time's too)
        ldb     #11
        jsr     ld_ff
        ldx     #osg1
        ldb     #4
        jsr     ld_ff
        ldx     #osg2
        ldb     #4
        jsr     ld_ff
        lda     #$FF
        sta     swpn
        sta     spot
        sta     stor
        sta     ocomp
        ldx     #m_loaded
        lda     #11
        lbra    sv_say
ld_bad  jsr     ld_back         (half read: the game is in pieces;
        jsr     DskOff          a fresh game is safest)
        ldx     #m_dkerr
        lda     #13
        jsr     LogLine
        jmp     ks_new
ld_none ldx     #m_nosav
        lda     #13
        lbra    sv_say
ld_back ldy     #keep           put back what was kept
        ldu     #QBUF+768
lb_1    ldx     ,y++
        beq     lb_x
        ldb     ,y+
lb_2    lda     ,u+
        sta     ,x+
        decb
        bne     lb_2
        bra     lb_1
lb_x    rts
ld_ff   lda     #$FF
lf_1    sta     ,x+
        decb
        bne     lf_1
        rts

* DskGo: Disk BASIC in, and DUNGEON.SAV found (its first granule in
* svg); Z set if so, else X = what to say, A = its colour
DskGo   tst     dskok
        bne     dg_1
        ldx     #m_nodsk
        lda     #13
        andcc   #$FB
        rts
dg_1    jsr     DskOn
        lda     #17             the FAT
        sta     DCTRK
        ldx     #QBUF
        ldb     #2
        jsr     DskSec
        bne     dg_err
        ldb     #3              the directory
dg_dir  ldx     #QBUF+256
        jsr     DskSec
        bne     dg_err
dg_ent  lda     ,x
        beq     zdg_nx_
        inca
        beq     dg_no
        ldu     #s_savf
        pshs    x
        ldb     #11
dg_cmp  lda     ,x+
        cmpa    ,u+
        bne     dg_ne
        decb
        bne     dg_cmp
        puls    x
        lda     13,x
        sta     svg
        clra                    (Z: found)
        rts
dg_ne   puls    x
zdg_nx_   leax    32,x
        cmpx    #QBUF+512
        blo     dg_ent
        ldb     DCSEC
        incb
        cmpb    #12
        blo     dg_dir
dg_no   ldx     #m_nofil
        lda     #13
        andcc   #$FB
        rts
dg_err  ldx     #m_dkerr
        lda     #13
        andcc   #$FB
        rts

* DskOn / DskOff: the machine as DSKCON wants it, and back. What it
* keeps in RAM changes places with ours (and back again, the same way)
DskOn   jsr     SndOff
        jsr     TxPgs           the shown screen's text rows blank
        sta     $FFA5           first (all graphics meanwhile: they
        pshs    b               would show as coloured dots), the
        ldx     #TXTA           hidden one's kept; slot 5 back as
        ldd     #0              MapBack has it
dn_bl   std     ,x++
        cmpx    #TXTA+TROWS*160
        blo     dn_bl
        jsr     DkSay           and what is going on, drawn there
        puls    b
        stb     $FFA5
        jsr     SplitOff        (the 225-line screen meanwhile)
        orcc    #$50
        clr     $FF93           no GIME FIRQs: DSKCON lets interrupts
        lda     $FF93           in, and its FIRQ vector is an RTI
        sta     $FFD8           0.89 MHz, for real drives
* a 6309 back to 6809 mode: Disk BASIC's NMI handler patches the
* return address in its stack frame where a 6809 has it
        tst     is6309
        beq     dn_63
        fcb     $11,$3D,$00     LDMD #0
dn_63
        bsr     DskSwap
        lda     #$37            Disk BASIC at $C000
        sta     $FFA6
        rts
DskOff  orcc    #$50
        clr     $FF40           motor off
        tst     is6309
        beq     df_63
        fcb     $11,$3D,$01     LDMD #1: native mode again
df_63
        bsr     DskSwap
        ldx     #scrpg          slot 6 back as MapBack has it (the
        lda     back            MMU isn't read back: see TxPgs)
        lda     a,x
        adda    #3
        sta     $FFA6
        sta     $FFD9
        lda     #$28            the GIME's FIRQs (timer, VBORD) and
        sta     $FF93           the CPU's on again
        andcc   #$AF
        jsr     TxPgs           the shown screen's text rows back,
        sta     $FFA5           from the hidden one's (slot 4)
        stb     $FFA4
        ldx     #TXTA-$2000
        ldu     #TXTA
df_cp   ldd     ,x++
        std     ,u++
        cmpx    #TXTA-$2000+TROWS*160
        blo     df_cp
        ldx     #scrpg          slots 4 and 5 back as MapBack has them
        lda     back            (not MapBack itself: this runs in the
        lda     a,x             page it would map out of slot 7)
        inca
        sta     $FFA4
        inca
        sta     $FFA5
        jmp     SplitOn
DskSwap ldx     #$097E          its RAM, as it was at start
        ldu     #dbstash
        ldb     #12
        bsr     Swap
        ldx     #$FEFD          its NMI vector (ours is an RTI)
        ldb     #3
        bsr     Swap
        ldx     #$8A            ZERO, the delay, the FIRQ and IRQ
        ldu     #dbz            vectors (see dbz)
        ldb     #2
        bsr     Swap
        ldx     #$A7D1
        ldb     #7
        bsr     Swap
        ldx     #$FEF4
        ldb     #7
        bsr     Swap
        ldx     #DCOPC          its variables, where our sound player
        ldu     #QBUF+800       lives now
        ldb     #7
        bsr     Swap
        ldx     #$0700          (a write checks the sector by reading
        ldu     #QBUF+864       it to $0700, over half our font)
        clrb
Swap    lda     ,x
        pshs    a
        lda     ,u
        sta     ,x+
        puls    a
        sta     ,u+
        decb
        bne     Swap
        rts
* DskRw: A = 2 read, 3 write; sector B of DUNGEON.SAV, to or from X.
* Z set if all went well
DskRw   pshs    a,b,x
        lda     svg
dr_g    cmpb    #9              9 sectors to a granule
        blo     dr_1
        subb    #9
        ldx     #QBUF           follow the FAT
        lda     a,x
        cmpa    #68
        bhs     dr_bad
        bra     dr_g
dr_1    pshs    b
        tfr     a,b             its track: 2 granules each, 17 skipped
        lsrb
        cmpb    #17
        blo     dr_2
        incb
dr_2    stb     DCTRK
        anda    #1              its sector: 1-9 or 10-18
        ldb     #9
        mul
        addb    ,s+
        incb
        lda     ,s              the operation
        ldx     2,s
        jsr     DskSec1
        puls    a,b,x,pc
dr_bad  andcc   #$FB
        puls    a,b,x,pc
* DskSec: read sector B of track DCTRK to X (DskSec1: operation in A)
DskSec  lda     #2
DskSec1 stb     DCSEC
        sta     DCOPC
        stx     DCBPT
        lda     dbdrv
        sta     DCDRV
        pshs    x,y,u
        ldx     $C004
        jsr     ,x
        puls    x,y,u
        orcc    #$50            (it lets interrupts in)
        tst     DCSTA
        rts

* what a saved game must match: a stamp, and where things are
svstamp fcc     "DESV"
        fdb     SVBEG,varend,dataend
* what loading keeps of the game now: address, bytes (0 ends)
keep    fdb     back
        fcb     1
        fdb     is6309
        fcb     1
        fdb     nosmth
        fcb     1
        fdb     jptr
        fcb     2
        fdb     loglen
        fcb     LOGN
        fdb     jrep
        fcb     2
        fdb     akhook
        fcb     2
        fdb     idleon
        fcb     1
        fdb     tick
        fcb     2
        fdb     0
svg     fcb     0               DUNGEON.SAV's first granule
s_savf  fcc     "DUNGEON SAV"
m_saved fcc     "Game saved."
        fcb     0
m_loaded fcc    "Game loaded."
        fcb     0
m_dkerr fcc     "Disk error."
        fcb     0
m_nosav fcc     "There's no saved game yet."
        fcb     0
m_nofil fcc     "No DUNGEON.SAV on the disk."
        fcb     0
m_nodsk fcc     "Needs Disk BASIC."
        fcb     0
* What else DSKCON needs while it runs (changing places with what's
* there): BASIC's ZERO ($8A, its time-outs count from it), Color
* BASIC's delay at $A7D1 (it waits there for the motor), and, as it
* lets interrupts in, FIRQ and IRQ vectors that just return (the
* vertical blank's IRQ acknowledged: the game's clock stops)
dbz     fdb     0
dbdly   fcb     $9E,$8A         LDX <$8A
        fcb     $30,$1F         LEAX -1,X
        fcb     $26,$FC         BNE *-2
        fcb     $39             RTS
dbirq   fcb     $3B,$3B,$3B     FIRQ: RTI
        fcb     $B6,$FF,$02,$3B IRQ: LDA $FF02 (acknowledged), RTI
* EndD: the end screen (from EndScreen, which shows it)
EndD
        clr     idleon
        sta     endwin          (its music, at the end)
        pshs    a
        jsr     ToBuffer
        clr     rx
        clr     ry
        ldd     #VIEWW*256+VIEWH
        std     rw
        clr     rc
        jsr     FillRect
        puls    a
        tsta
        bne     es_win
        jsr     PrintAt
        fcb     28,10,13,0
        fcc     "YOU HAVE DIED"
        fcb     0
        jsr     PrintAt
        fcb     31,26,10,0
        fcc     "ON LEVEL "
        fcb     0
        ldx     #shskull
        bra     es_com
es_win  jsr     PrintAt
        fcb     15,10,11,0
        fcc     "YOU ESCAPED THE DEPTHS"
        fcb     0
        jsr     PrintAt
        fcb     28,26,10,0
        fcc     "ALL LEVELS "
        fcb     0
        ldx     #shchest
es_com  stx     esshp
        lda     level
        jsr     PutNum2
        clr     cdark           the picture
        ldd     #36*256+40
        std     gx
        ldd     #24*256+34
        std     gw
        ldu     esshp
        jsr     DrawShape
        jsr     PrintAt
        fcb     18,86,12,0
        fcc     "KILLS"
        fcb     0
        lda     #36
        sta     tcol
        lda     kills
        jsr     PutNum2
        jsr     PrintAt
        fcb     54,86,12,0
        fcc     "HP"
        fcb     0
        lda     #63
        sta     tcol
        lda     hp
        jsr     PutNum2
        jsr     PrintAt
        fcb     69,86,12,0
        fcc     "/30"
        fcb     0
        jsr     PrintAt         the time it took (play time only)
        fcb     28,98,14,0
        fcc     "TIME "
        fcb     0
        ldx     #clock+3        hours, minutes, seconds
ed_t    lda     ,x
        cmpa    #99
        bls     ed_t1
        lda     #99
ed_t1   pshs    x
        jsr     PutNum2
        puls    x
        cmpx    #clock+1
        beq     ed_tx
        lda     #$3A           :
        pshs    x
        jsr     PutChar
        puls    x
        leax    -1,x
        bra     ed_t
ed_tx
        jsr     PrintAt
        fcb     19,110,15,0
        fcc     "PRESS A KEY TO PLAY"
        fcb     0
        jmp     es_tail

shskull fcb     48,0,208,144,$AA    a skull
        fcb     80,144,176,208,$AA
        fcb     80,48,112,96,$00
        fcb     144,48,176,96,$00
        fcb     120,104,136,128,$00
        fcb     96,176,104,208,$00
        fcb     120,176,128,208,$00
        fcb     144,176,152,208,$00
        fcb     $FF
shchest fcb     16,64,240,255,$EE   a treasure chest, gold spilling out
        fcb     16,32,240,64,$EE
        fcb     16,128,240,144,$00
        fcb     112,112,144,176,$BB
        fcb     32,0,96,32,$BB
        fcb     128,8,224,32,$BB
        fcb     $FF

svaend

        dephase
* The split's start-up and test code, after the save page in the
* view work page, run there at $C000 (Far6)
far6img
        phase   svaend-$2000
* SplitIni: (start, interrupts off) measure the GIME by polling its
* flags: the lines in a frame (HBORDs from one VBORD to the next) and
* how its timer counts (a reload of 10: 11 lines on a GIME87, 12 on a
* 1986 GIME, as split-demo's calib); then the FIRQs: timer and VBORD
SplitIni
        lda     #$10            HBORD in $FF92, VBORD in $FF93
        sta     $FF92
        lda     #$08
        sta     $FF93
        lda     $FF92
        lda     $FF93
si_v    lda     $FF93           a VBORD (only bits 0-5 are flags:
        anda    #$08            the others are whatever was on the
        beq     si_v            bus)
        lda     $FF92
        ldx     #0
si_c    lda     $FF92           HBORDs to the next
        anda    #$10
        beq     si_n
        leax    1,x
si_n    lda     $FF93
        anda    #$08
        beq     si_c
        stx     frl
        lda     #$20            the timer in $FF93
        sta     $FF93
        ldd     #10
        stb     $FF95
        sta     $FF94
        lda     $FF93
si_t1   lda     $FF93           one event
        anda    #$20
        beq     si_t1
        lda     $FF92
        clrb
si_t2   lda     $FF92           HBORDs to the next
        anda    #$10
        beq     si_t3
        incb
si_t3   lda     $FF93
        anda    #$20
        beq     si_t2
        subb    #11
        cmpb    #1
        bls     si_t4
        clrb                    (anything else: the 1987 count)
si_t4   stb     cald
        clr     $FF95           the timer stopped
        clr     $FF94
        clr     $FF92
        lda     $FF92
        jsr     SilRst
        bsr     PtabMk
        lda     #$28            timer and VBORD on FIRQ
        sta     $FF93
        lda     $FF93
        rts

* PtabMk: ptab, for each period 2-5: lines a frame in periods and
* left over; and the split's event (a restart's first comes 4 lines
* on, SndQ) in periods, and the lines left to the split's line
PtabMk  ldx     #ptab
        lda     #2
pm_p    pshs    a
        clrb
        pshs    b               (S: count, period)
        ldd     frl
pm_1    subb    1,s
        bcc     pm_2
        suba    #1
        bcs     pm_3
pm_2    inc     ,s
        bra     pm_1
pm_3    addb    1,s
        lda     ,s
        std     ,x++
        clr     ,s
        lda     #SPLIT+TOFF-3
        adda    adj
pm_4    cmpa    1,s
        blo     pm_5
        suba    1,s
        inc     ,s
        bra     pm_4
pm_5    tfr     a,b
        lda     ,s+
        std     ,x++
        puls    a
        inca
        cmpa    #6
        blo     pm_p
        rts
far6top
        dephase
far6end

********************************************************************
* The level generator (Generate and its helpers), run from page $34,
* screen A's free 5th page, mapped at $C000 by Far34: it runs once a
* level, so it needn't take room in the program. Assembled here at
* $8100 (nothing else is) and loaded into page $34 (see mkimages).
* It uses only the program's RAM and routines (nothing at $C000-$FFFF).
* It starts 256 bytes into the page: after LOADM, before the game
* starts, BASIC maps page $34 at $0000 and writes its first two bytes
* (seen in XRoar's GIME log; the page is BASIC's own buffer)
********************************************************************
FARPG   equ     $34
        org     $8100
far34img
        phase   $C100
********************************************************************
* Generate: random maze on the odd cells (1,3,...,21) by depth-
* first search, a few extra openings so there are loops, then
* stairs, monsters and traps.
********************************************************************
Generate
        ldx     #MAP            all walls, no objects
gn_clr  lda     #1
        sta     ,x
        clr     OBJ-MAP,x
        clr     UNDER-MAP,x
        clr     SEEN-MAP,x      nothing seen yet
        leax    1,x
        cmpx    #MAP+NCELL
        bne     gn_clr

        clr     acd             ready to strike
        clr     foeo            nothing in your square
        clr     foeo+1
        clr     foeo+2
        clr     foeo+3
        ldx     #mcd            monster pace counters
        ldu     #mper
        ldb     #NMON
gn_mc   lda     ,u+
        sta     ,x+
        decb
        bne     gn_mc
        lda     #5              the hidden room: 3x3 on the maze
        jsr     RandN           cells, carved first so the maze goes
        lsla                    round it; x 1-9 (clear of the stairs),
        inca                    y 5-19 (clear of the start)
        sta     hidx
        sta     rmx
        lda     #8
        jsr     RandN
        lsla
        adda    #5
        sta     hidy
        sta     rmy
        ldd     #3*256+3
        std     rmw
        jsr     CarveRm
        lda     #1              start at 1,1
        ldb     #1
        jsr     SetFloor
        ldu     #DSTK
        ldd     #$0101
        std     ,u++
gn_loop cmpu    #DSTK           stack empty: maze done
        lbeq    gn_done
        ldd     -2,u            current cell = top of stack
        sta     cx
        stb     cy
        clr     ncount          list the unvisited cells 2 away
        clra
gn_dir  sta     gdir
        ldx     #dirx
        ldb     a,x
        lslb
        addb    cx
        stb     tx
        ldx     #diry
        ldb     a,x
        lslb
        addb    cy
        stb     ty
        lda     tx              inside 1..21?
        deca
        cmpa    #MAPW-3
        bhs     gn_nx
        lda     ty
        deca
        cmpa    #MAPW-3
        bhs     gn_nx
        lda     tx
        ldb     ty
        jsr     GetCell
        tsta
        beq     gn_nx           already carved
        ldx     #nbrs
        ldb     ncount
        lda     gdir
        sta     b,x
        inc     ncount
gn_nx   lda     gdir
        inca
        cmpa    #4
        blo     gn_dir
        lda     ncount
        bne     gn_go
        leau    -2,u            dead end: back up
        bra     gn_loop
gn_go   jsr     RandN           pick one at random
        ldx     #nbrs
        lda     a,x
        sta     gdir
        ldx     #dirx           carve the wall between...
        ldb     a,x
        addb    cx
        stb     tx
        ldx     #diry
        ldb     a,x
        addb    cy
        stb     ty
        lda     tx
        ldb     ty
        jsr     SetFloor
        lda     gdir            ...and the cell beyond
        ldx     #dirx
        ldb     a,x
        addb    tx
        stb     tx
        ldx     #diry
        ldb     a,x
        addb    ty
        stb     ty
        lda     tx
        ldb     ty
        jsr     SetFloor
        lda     tx
        ldb     ty
        std     ,u++
        jmp     gn_loop

gn_done lda     #30             knock out some walls between cells
        sta     gcnt
gn_lp   lda     #MAPW-3
        jsr     RandN
        inca
        sta     tx
        lda     #MAPW-3
        jsr     RandN
        inca
        sta     ty
        adda    tx              x+y odd = a wall between two cells
        bita    #1
        beq     gn_lnx
        lda     tx              (not into the hidden room)
        sta     rmx
        lda     ty
        sta     rmy
        ldd     #1*256+1
        std     rmw
        jsr     InHidR
        bne     gn_lnx
        lda     tx
        ldb     ty
        jsr     SetFloor
gn_lnx  dec     gcnt
        bne     gn_lp

        lda     #3              rooms: 3-5 of them, 2x3 to 3x5
        jsr     RandN
        adda    #3
        sta     gcnt
gr_lp   lda     #2              one side 2 or 3, the other 3 to 5
        jsr     RandN
        adda    #2
        sta     rmw
        lda     #3
        jsr     RandN
        adda    #3
        sta     rmh
        jsr     Rand            either way round
        andb    #1
        beq     gr_1
        lda     rmw
        ldb     rmh
        sta     rmh
        stb     rmw
gr_1    lda     #MAPW-1         top left: inside the outer wall
        suba    rmw
        jsr     RandN
        inca
        sta     rmx
        lda     #MAPW-1
        suba    rmh
        jsr     RandN
        inca
        sta     rmy
        jsr     InHidR          not into the hidden room
        bne     gr_nx
        bsr     CarveRm
gr_nx   dec     gcnt
        bne     gr_lp
        bra     gr_end
* InHidR: Z clear if the rectangle rmx,rmy (rmw x rmh) touches the
* hidden room or the walls round it (hidx-1..hidx+3, likewise y)
InHidR  lda     rmx             right of it?
        ldb     hidx
        addb    #3
        pshs    b
        cmpa    ,s+
        bhi     ih_no
        adda    rmw             left of it?
        ldb     hidx
        cmpa    hidx
        blo     ih_no
        lda     rmy             below it?
        ldb     hidy
        addb    #3
        pshs    b
        cmpa    ,s+
        bhi     ih_no
        adda    rmh             above it?
        cmpa    hidy
        blo     ih_no
        lda     #1
        rts
ih_no   clra
        rts
* CarveRm: open the room rmx,rmy (rmw x rmh)
CarveRm lda     rmy
        sta     ty
gr_row  lda     rmx
        sta     tx
        ldb     rmw
        stb     tmp2
gr_col  lda     tx
        ldb     ty
        jsr     SetFloor
        inc     tx
        dec     tmp2
        bne     gr_col
        inc     ty
        lda     ty
        suba    rmy
        cmpa    rmh
        blo     gr_row
        rts
gr_end

        lda     #2              the hidden room's secret door: on
        jsr     RandN           its right side, at its top or bottom
        lsla                    row
        adda    hidy
        tfr     a,b
        lda     hidx
        adda    #3
        jsr     CellAddr
        lda     #O_SECRT
        sta     OBJ-MAP,x
        lda     hidx            a spare torch inside
        inca
        ldb     hidy
        incb
        jsr     CellAddr
        lda     #O_TORCH
        sta     OBJ-MAP,x

        lda     level           secret doors: 3 + level/3 walls
        ldb     #85             between two cells ((A*85)>>8 = A/3)
        mul
        adda    #3
        sta     gcnt
gs_lp   lda     #MAPW-3
        jsr     RandN
        inca
        sta     tx
        lda     #MAPW-3
        jsr     RandN
        inca
        sta     ty
        adda    tx              x+y odd: a wall between two cells
        bita    #1
        beq     gs_lp
        lda     tx
        ldb     ty
        jsr     CellAddr
        tst     ,x              still rock, not already secret,
        beq     gs_lp           with open squares on both sides
        tst     -1,x            (rooms can leave walls with rock on
        bne     gs_ns           one side)
        tst     1,x
        beq     gs_ok
gs_ns   tst     -MAPW,x
        bne     gs_lp
        tst     MAPW,x
        bne     gs_lp
gs_ok
        lda     OBJ-MAP,x
        bne     gs_lp
        lda     #O_SECRT
        sta     OBJ-MAP,x
        dec     gcnt
        bne     gs_lp

        lda     #5              stairs: a cell in the far quarter
        jsr     RandN
        lsla
        adda    #13
        sta     tx
        lda     #5
        jsr     RandN
        lsla
        adda    #13
        tfr     a,b
        lda     #O_STAIR
        sta     oval
        lda     tx
        jsr     SetObj

        lda     level           doors: 8 + level/2, up to 12; the
        lsra                    first 1 (2 from level 3) are locked
        adda    #8
        cmpa    #12
        bls     gd_0
        lda     #12
gd_0    sta     gcnt
        lda     #1
        ldb     level
        cmpb    #3
        blo     gd_1
        inca
gd_1    sta     nlock
        sta     ltmp
gd_lp   jsr     RandFree        a free square between two cells
        lda     tx              (x+y odd), in a corridor: rock on
        adda    ty              both sides of it
        bita    #1
        beq     gd_lp
        lda     tx
        ldb     ty
        jsr     CellAddr
        tst     -1,x
        beq     gd_ns
        tst     1,x
        bne     gd_ok
gd_ns   tst     -MAPW,x
        beq     gd_lp
        tst     MAPW,x
        beq     gd_lp
gd_ok
        lda     #O_DOOR
        tst     ltmp
        beq     gd_2
        dec     ltmp
        lda     #O_LOCK
gd_2    sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        dec     gcnt
        bne     gd_lp

        jsr     Flood           where can you get without keys?
        jsr     CountFree
        cmpa    nlock
        bhs     gk_lp0
        ldx     #OBJ            not enough room: unlock them all
gk_un   lda     ,x
        cmpa    #O_LOCK
        bne     gk_un1
        lda     #O_DOOR
        sta     ,x
gk_un1  leax    1,x
        cmpx    #OBJ+NCELL
        bne     gk_un
        bra     gk_done
gk_lp0  lda     nlock           one key per locked door, all in
        sta     gcnt            the part you can reach without keys
gk_lp   lda     #MAPW-3         any reachable empty square but 1,1
        jsr     RandN
        inca
        sta     tx
        lda     #MAPW-3
        jsr     RandN
        inca
        ldb     tx
        exg     a,b
        jsr     CellAddr
        cmpx    #MAP+MAPW+1
        beq     gk_lp
        tst     ,x
        bne     gk_lp
        tst     OBJ-MAP,x
        bne     gk_lp
        tst     MHP-MAP,x
        beq     gk_lp
        lda     #O_KEY
        sta     OBJ-MAP,x
        dec     gcnt
        bne     gk_lp
gk_done
        jsr     RandFree        a spare torch on every level
        lda     #O_TORCH
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        lda     level           healing potions: one on every level,
        cmpa    #6              two from level 6
        blo     gp_1
        jsr     gp_pot
gp_1    jsr     gp_pot
        lda     level           a weapon from level 2: a sword,
        cmpa    #2              an axe from level 4; it lies in the
        blo     gw_done         hidden room
        lda     hidx
        adda    #2
        sta     tx
        lda     hidy
        adda    #2
        sta     ty
        lda     #O_WPN
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        lda     tx
        ldb     ty
        jsr     CellAddr
        lda     #1
        ldb     level
        cmpb    #4
        blo     gw_1
        inca
gw_1    sta     MHP-MAP,x
gw_done

        bsr     gn_cnt          monsters: 8 + level, up to 16
        inc     gcnt
        inc     gcnt
gm_lp   jsr     RandFree
        lda     level           the first min(level+2, 11) of the
        adda    #2              types, weakest first (mpool): rats,
*                               snakes and slimes on level 1, then
        cmpa    #NMON           one more each level
        bls     gm_1
        lda     #NMON
gm_1    jsr     RandN
        ldx     #mpool
        lda     a,x
        sta     mtype
        adda    #O_MON
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        ldx     #mhpini
        ldb     mtype
        lda     b,x
        pshs    a
        lda     tx
        ldb     ty
        jsr     CellAddr
        puls    a
        sta     MHP-MAP,x
        lda     #$88            its home: here (it wanders near it)
        sta     HOME-MAP,x
        dec     gcnt
        bne     gm_lp

        bsr     gn_cnt          traps: 6 + level, up to 14
gt_lp   jsr     RandFree
        lda     #O_TRAP
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        dec     gcnt
        bne     gt_lp
        rts

gp_pot  jsr     RandFree        a healing potion somewhere free
        lda     #O_POT
        sta     oval
        lda     tx
        ldb     ty
        jmp     SetObj
gn_cnt  lda     level
        adda    #6
        cmpa    #14
        bls     gc_1
        lda     #14
gc_1    sta     gcnt
        rts

********************************************************************
* Flood: mark (in the MHP array, used as scratch before monsters
* are placed) every square reachable from 1,1 without going through
* a locked door. Breadth-first, with a queue at DSTK.
* CountFree: A = number of marked squares with nothing on them,
* not counting the start square.
********************************************************************
Flood   ldx     #MHP
fl_clr  clr     ,x+
        cmpx    #MHP+NCELL
        bne     fl_clr
        ldu     #DSTK           read pointer
        ldy     #DSTK           write pointer
        ldd     #MAPW+1         1,1
        std     ,y++
        inc     MHP+MAPW+1
fl_lp   pshs    y
        cmpu    ,s++
        beq     fl_x
        ldd     ,u++
        std     fcell
        clr     fdir
fl_d    ldx     #nboff
        ldb     fdir
        lslb
        ldd     b,x
        addd    fcell
        std     fnb
        addd    #MAP
        tfr     d,x
        tst     ,x
        bne     fl_n            wall
        tst     MHP-MAP,x
        bne     fl_n            seen already
        lda     OBJ-MAP,x
        cmpa    #O_LOCK
        beq     fl_n            locked door
        inc     MHP-MAP,x
        ldd     fnb
        std     ,y++
fl_n    inc     fdir
        lda     fdir
        cmpa    #4
        blo     fl_d
        bra     fl_lp
fl_x    rts

CountFree
        clra
        ldx     #MAP+1
cf_lp   tst     MHP-MAP,x
        beq     cf_n
        tst     OBJ-MAP,x
        bne     cf_n
        cmpx    #MAP+MAPW+1
        beq     cf_n
        inca
        bne     cf_n            (255 is plenty)
        deca
cf_n    leax    1,x
        cmpx    #MAP+NCELL
        bne     cf_lp
        rts


* RandFree: tx,ty = random empty floor cell away from the start
RandFree
rf_lp   lda     #MAPW-3
        jsr     RandN
        inca
        sta     tx
        lda     #MAPW-3
        jsr     RandN
        inca
        sta     ty
        adda    tx
        cmpa    #5
        blo     rf_lp
        lda     tx
        ldb     ty
        jsr     GetCell
        tsta
        bne     rf_lp
        lda     tx
        ldb     ty
        jsr     GetObj
        tsta
        bne     rf_lp
        rts
far34top
        dephase
far34end

        end     start
