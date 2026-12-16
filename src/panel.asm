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
st_top  bsr     HpPanel         --- health, only when it changed
st_tch  jsr     TorchPanel      --- the torch, only when it changed
        lbra    st_bot
* HpPanel: the heart, the bar and its figure, if hp changed (osg1 $FE:
* the bar again, for its colour)
HpPanel lda     hp
        cmpa    osg1
        lbeq    hpn_x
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
        ldb     #$77            poisoned: purple
        tst     psnn
        bne     st_b1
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
hpn_x   rts
* TorchShow: the torch's gauge redrawn straight onto both screens (a
* unit burnt, the light the same: no redraw of the view needed)
TorchShow
        pshs    d,x,y,u
        inc     jrep            (not journalled: drawn on each)
        lda     osg1+2
        pshs    a
        jsr     MapFront
        bsr     TorchPanel
        puls    a
        sta     osg1+2
        jsr     MapBack
        bsr     TorchPanel
        dec     jrep
        puls    d,x,y,u,pc
* TorchPanel: the torch's icon, bar and figure, if fuel changed
TorchPanel
        lda     fuel
        cmpa    osg1+2
        beq     tpn_x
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
tpn_x    rts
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

