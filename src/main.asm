start   ldd     BTMAG           started by the loader (DUNGEON.BIN),
        cmpd    #$A55A          the sounds read? else say so, and
        lbne    NoBoot          back to BASIC
        orcc    #$50            interrupts off: we own the machine
        lda     #$39            (RTS: put BASIC's print hook back)
        sta     PRHOOK
        lds     #$0E00          stack below the program ($0C00-$0DFF)
        jsr     DbKeep          what saving needs of Disk BASIC,
*                               while it is still there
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
        tst     back            (A, shown: nothing, as the loader cleared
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
        clr     psnn            (not poisoned)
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
        clr     skipok
        cmpa    #11             11 L: the map's legend (while the map
        beq     mn_l            is up), else load the saved game
        cmpa    #16             16 P: drink a potion
        lbeq    k_drink
        cmpa    #17             17 T: light a spare torch
        lbeq    k_light
        cmpa    #13             14 ENTER or F1 the menu, 15 BREAK pause
        bhs     k_data          (13, K, no more: saving and loading are
*                               the menu's alone)
*                               ($40, $41: the menu's save and load)
        tsta                    0: something happened while waiting
        lbeq    k_fin2          (a monster moved or struck): redraw
        cmpa    #6              6 S
        lbeq    k_search
        cmpa    #7              7 space: attack
        lbeq    k_attack
        cmpa    #8              8 smooth steps on or off (the menu)
        lbeq    k_smth
        cmpa    #12             12 sound on or off (the menu)
        lbeq    k_snd
        bra     mn_1
mn_l    tst     mapmode         11 L: the map's legend, while the map
        lbne    k_legend        is up (else nothing)
        jmp     main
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
        inc     skipok          (the final picture may be left out)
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
        inc     skipok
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
        lbeq    k_shut          a door: SPACE opens it
        cmpa    #O_LOCK
        lbeq    k_lock          locked: SPACE unlocks it, with a key
        cmpa    #O_MON          a monster there: you step into its
        blo     km_go           square, where it stands on the side
        inc     kmon            you came in towards
km_go   lda     mapmode         animate the step (unless the map is
        ora     nosmth          up, or smooth steps are off, or keys
        ora     kahead          are pressed ahead of the drawing): a
        ora     klatch          frame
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
        inc     skipok          (its in-between frame shown: +1)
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
        jsr     UndGet          what it stood on, back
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
        cmpa    #O_STAIR        the stairs: SPACE takes them
        beq     k_onst
        jsr     IsHid           a hidden trap springs
        lbeq    k_trap
        cmpa    #O_KEY
        lbeq    k_key
        cmpa    #O_TORCH
        lbeq    k_torch
        cmpa    #O_WPN
        lbeq    k_wpn
        cmpa    #O_POT
        lbeq    k_pot
        jsr     IsKnw           a trap found: stepped round
        bne     k_plain
        ldx     #m_avoid
        bra     k_ok
k_plain ldx     msg             a plain step: its sound, not logged
        jsr     SndMsg          (the view shows it)
        lda     kmon            no monster came in: the final picture
        bne     k_pl2           may be left out (k_fin)
        inc     skipok
k_pl2   jmp     k_fin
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

k_onst  ldx     #m_stdn
        lda     #12
k_log   jsr     LogLine
k_fin   tst     hp              look ahead for traps (if alive)
        beq     k_fin2
        jsr     Spot
        jsr     Sense           (and maybe a feeling about this place)
        lda     skipok          a plain step or turn (+1) whose in-
        cmpa    #2              between frame is up (+1), with the next
        bne     k_fin2          key already pressed: on to it, its
        tst     klatch          picture left out (the next draws in full)
        lbne    main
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
k_close lda     #O_DOOR         an open door ahead: SPACE shuts it
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        ldx     #m_close
        lda     #10
        jmp     k_log
k_shut  ldx     #m_shut         walking into a shut door: it stays
        lda     #10             shut (SPACE opens it)
        jmp     k_log
k_lock  ldx     #m_locked       walking into a locked door: it stays
        lda     #13             shut (SPACE unlocks it, with a key)
        tst     keys
        lbeq    k_log
        ldx     #m_lockdu
        jmp     k_log
* k_space: SPACE with nothing to fight ahead: a door ahead comes
* before the stairs you stand on (to take them, face away from it):
* the door ahead opened (or, open, shut again), or unlocked with a key
* (still shut: SPACE again opens it); a monster in your square blocks
* them all. No door ahead: the stairs if you stand on them (KaStair),
* else a swing at empty air
k_sp0   jsr     KaStair         no door ahead: on the stairs, down them
        jmp     ka_sw           (LOW3); else a swing at the air
k_space lda     facing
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
        cmpa    #O_DOOR
        beq     k_sp1
        cmpa    #O_OPEN
        beq     k_sp1
        cmpa    #O_LOCK
        bne     k_sp0
k_sp1   ldx     #foeo           a monster in your square: not now
        clrb
k_sp2   tst     b,x
        lbne    km_blk
        incb
        cmpb    #4
        blo     k_sp2
        cmpa    #O_DOOR
        lbeq    k_door
        cmpa    #O_OPEN
        beq     k_close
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
        tst     psnn            poisoned: cured too
        lbeq    k_log
        clr     psnn
        ldb     #$FE            (the bar's colour back)
        stb     osg1
        ldx     #m_cure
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
        jsr     IsHid
        bne     ks_nx
        inca                    (found: hidden + 1)
        sta     oval
        lda     #2              1 in 2 chance to find each one
        jsr     RandN
        tsta
        beq     ks_nx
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

