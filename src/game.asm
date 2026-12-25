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
sp_1    jsr     IsHid
        bne     sp_nx
        inca                    (found: hidden + 1)
        sta     oval
        lda     dep             a chance of 1 in 2 x (distance + 1)
        inca
        lsla
        jsr     RandN
        tsta
        bne     sp_nx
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
ka_ahd  jmp     k_space         a door ahead first, then the stairs
ka_sw   ldx     #wrec           an empty swing takes as long as a blow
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
k_trap  inca                    now it is known (hidden + 1)
        sta     oval
        pshs    a
        lda     posx
        ldb     posy
        jsr     SetObj
        puls    a
        cmpa    #O_KPTRP
        lbeq    k_tpsn
        cmpa    #O_KTTRP
        lbeq    k_ttel
        lda     #4              spikes: 2-5 damage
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
        tst     endwin          you died: the scream ("You have died.")
        bne     es_mu           plays out, then 2 s more before any
es_w1   tst     fpcm            key counts (AnyKey wants a key let
        bne     es_w1           go and pressed after this)
        ldb     #120
es_w2   jsr     WaitVBL
        decb
        bne     es_w2
es_mu   ldx     #tdeath         a dirge, or daylight, till a key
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
        clr     kahead
        lda     pendk           a key chosen from the menu
        beq     gk_00
        clr     pendk
        rts
gk_00   lda     klatch          a key pressed while the last move was
        beq     gk_0            being drawn: act on it now (pressed
        clr     klatch          ahead: its in-between frame skipped)
        inc     kahead
        rts
gk_0    tst     gkidle          back after an idle event: no key to
        beq     gk_rel          wait for
        clr     gkidle
        bra     gk_scan
gk_rel  tst     klatch          (a new key, while the last is held)
        bne     gk_00
        bsr     GkTick          the world goes on while a key is held
        beq     gk_r1
        clra                    something to show: return 0, and wait
        rts                     for the key to go up again after it
gk_r1   clra                    drive every column low (a STA: CLR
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
        bsr     GkTick
        beq     gk_s1
        lda     #1              something to show: return 0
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

* GkTick: a vertical blank since the last look: 1/60 s of the world
* goes by (Idle), a new second shown. NE (ievent cleared) when there's
* something to show
GkTick  tst     vflag
        beq     gt_x
        clr     vflag
        jsr     Idle
        lda     clock+1         a new second: show it
        cmpa    lsec
        beq     gt_ie
        sta     lsec
        jsr     TimeShow
gt_ie   tst     ievent
        beq     gt_x
        clr     ievent
        andcc   #$FB            NE
        rts
gt_x    orcc    #$04            EQ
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
        inc     ipend           (play frames for Idle to catch up on)
        bne     vi_cl
        dec     ipend
vi_cl
        ldx     #clock
        ldb     #60             60 frames, seconds and minutes: carry
vi_c    inc     ,x              to the next
        cmpb    ,x+
        bne     vi_k
        clr     -1,x
        cmpx    #clock+3
        blo     vi_c
        inc     ,x              hours
vi_k    ldb     wallc           Flicker's colour 4 for the walls
        bmi     vi_k2
        stb     $FFB4
        ldb     #$FF
        stb     wallc
vi_k2   pshs    a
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
        fcb     $FF,$40         (none: K saved; the menu does now)
        fcb     $DE,$40         ENTER or F1 (row 6, columns 0 and 5)
        fcb     $FB,$40         BREAK (row 6, column 2)
        fcb     $FE,$04         P (row 2, column 0)
        fcb     $EF,$04         T (row 2, column 4): light a torch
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
* is under way), it runs a tick (IdleT) for every frame of play since
* the last time: VIrq counts them while the clock runs, drawing a
* move included, so the world keeps real time however fast you move.
* The torch burns and flickers, monsters in view stir, and monsters
* near you hunt you down, each type at its own pace. Sets ievent when
* the view needs drawing again.
********************************************************************
Idle    lda     ipend           not too many at once (a long wait
        cmpa    #120            with the clock running: 2 s at most)
        bls     il_lp
        lda     #120
        sta     ipend
il_lp   pshs    cc              a tick for every play frame since the
        orcc    #$50            last time (VIrq counts them, ipend):
        lda     ipend           the world keeps time while moves are
        beq     il_x            drawn, and catches up after
        dec     ipend
        puls    cc
        bsr     IdleT
        tst     ievent          something to show (a blow, ...): shown
        beq     il_lp           first, the rest of the catching up
        rts                     after it (blows don't bunch up)
il_x    puls    cc,pc
* IdleT: one tick (1/60 s) of the world
IdleT   tst     idleon
        lbeq    id_x
        tst     hp
        lbeq    id_x
        tst     acd             your arm recovers from a blow
        beq     id_ac
        dec     acd
id_ac   jsr     FoeAtk          the monsters in your square strike
        jsr     PsnTick         the poison works
        ldx     #hitt           attack indicators time out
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
        bne     id_2b           its light reaches 4 squares, 3 from
        lda     fuel            75, 2 from 50, 1 from 25, none at 0
        beq     id_2b
        deca
        sta     fuel
        ldx     #m_lower        the light changes at 75, 50, 25, 0:
        ldb     #11             a redraw and a message; otherwise
        cmpa    #75             only the gauge (TorchShow), so no
        beq     id_f2           redraw holds up a key
        cmpa    #50
        beq     id_f2
        ldx     #m_flick
        cmpa    #25
        beq     id_f2
        ldx     #m_out
        ldb     #13
        tsta
        beq     id_f2
        jsr     TorchShow
        bra     id_2b
id_f2   inc     ievent          (redraw: the gauge and the light)
        tfr     b,a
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

* FoeAtk: each tick, a monster on each side of your square strikes
* when its own count (facd) runs out, then waits its pace (mper) or
* ATKGAP, whichever is longer; one just come in waits ATKHOLD first;
* after any blow the others wait ATKSTAG at least (blows come apart)
FoeAtk  ldb     #3
fa_lp   ldx     #foeo
        lda     b,x
        ldy     #facd
        tsta
        bne     fa_m
        lda     #ATKHOLD        nobody there: the next one waits
        sta     b,y
        bra     fa_n
fa_m    tst     b,y
        beq     fa_go
        dec     b,y
        bra     fa_n
fa_go   anda    #$0F
        sta     mtype
        stb     atkdir
        pshs    b
        jsr     MonAttack
        inc     ievent
        puls    b
        ldx     #mper
        lda     mtype
        lda     a,x
        cmpa    #ATKGAP
        bhs     fa_s
        lda     #ATKGAP
fa_s    deca                    (it counts down to 0, then strikes)
        ldy     #facd
        sta     b,y
        pshs    b               and the others wait ATKSTAG at least:
        ldb     #3              no two blows on the same tick
fa_st   lda     b,y
        cmpa    #ATKSTAG
        bhs     fa_s2
        lda     #ATKSTAG
        sta     b,y
fa_s2   decb
        bpl     fa_st
        puls    b
fa_n    decb
        bpl     fa_lp
        rts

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
fk_w    sta     wallc           (set by VIrq, in the vertical blank:
*                               not written during the picture)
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
MonAct  jsr     PFlood          (those in your square: FoeAtk)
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
        jsr     UndGet          what it stood on, back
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
MoveMon jsr     UndPut          the new square: keep what is there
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
        jsr     UndGet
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
ej_put  jsr     UndPut          (X = the map cell) keep what is there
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

