*************************************************************
* SPLIT40 - a standalone CoCo 3 test (not part of the game): ways of
* switching from 16-colour graphics (lines 0-127) to 40-column text
* (9 rows below), to find which leaves every text line clean on a
* GIME87. Timing as in Dungeon Escape and split-demo: a timer FIRQ on
* the line before the split, SYNC on HBORD ($FF92, IRQ masked), the
* writes in the border; VBORD (FIRQ) puts graphics back.
*
* Keys: 1-6 the way of switching (shown on the bottom row):
*   1 GAME  text as 80 col LPR 1, mid-line LPR 8, next border 40 col
*           (Dungeon Escape 31f9703); UP/DOWN delay that last write
*           by d x 5 cycles
*   2 80COL the same without the 40-column write (stays 80 col)
*   3 ROW1  the same, 40 col written at the border before row 1
*   4 MID40 text as 80 col LPR 1, mid-line LPR 8 + 40 col (dfec384)
*   5 IN40  text as 40 col LPR 1, mid-line LPR 8 (52698b0)
*   6 ONE40 text as 40 col LPR 8 at once
*   7 WIN   text as 80 col LPR 1 in the border, then d NOPs (UP/DOWN)
*           on, 40 col LPR 8: between the address moving on and the
*           first text line's picture
*   N 6309 native mode on/off (a 6309 only; the game runs native)
* 1.79 MHz. Build: see build.sh. Licence: GPL-3.0-or-later
*************************************************************

SPLIT   equ     128
TOFF    equ     62
SCRBLK  equ     $30
SCR     equ     $4000
TXT     equ     SCR+SPLIT*160   $9000 (phys $65000)
VOFF    equ     SCRBLK*$400
GFXMODE equ     $803E

        org     $1E00
frame   rmb     2
reload  rmb     2
calcnt  rmb     1
cald    rmb     1
var     rmb     1               1-6
dly     rmb     1               variant 1: delay, 5-cycle steps
is63    rmb     1
nat     rmb     1
cnt     rmb     1
keys    rmb     8
okeys   rmb     8
krow    rmb     1
fsave   rmb     2
fsavx   rmb     2
sledp   rmb     2
STACK   equ     $1F00

        org     $2000
start   orcc    #$50
        lds     #STACK
        lda     #$34
        sta     $FF01
        sta     $FF03
        lda     $FF00
        lda     $FF02
        lda     #$7C
        sta     $FF90
        clr     $FF91
        clr     $FF92
        clr     $FF93
        ldx     #$FFA0
        ldu     #mmutab
mmu     lda     ,u+
        sta     ,x+
        cmpx    #$FFA8
        bne     mmu
        sta     $FFDF
        sta     $FFD9
        ldx     #$FFB0
        ldu     #paltab
pal     lda     ,u+
        sta     ,x+
        cmpx    #$FFC0
        bne     pal
        lda     #$7E
        sta     $FEF4
        ldx     #firq1
        stx     $FEF5
        clr     is63            a 6309? (CLRD there; a 6809 clears A)
        clr     nat
        ldd     #$FFFF
        fcb     $10,$4F
        tstb
        bne     s09
        inc     is63
s09     lbsr    drawbg
        lbsr    txtfill
        lda     #1
        sta     var
        clr     dly
        lbsr    status
        ldd     #GFXMODE
        std     $FF98
        clr     $FF9A
        clr     $FF9B
        clr     $FF9C
        ldd     #VOFF
        std     $FF9D
        clr     $FF9F
        lbsr    calib
        ldd     #SPLIT+TOFF
        subb    cald
        sbca    #0
        std     reload
        clr     frame
        clr     frame+1
        lda     #$10            HBORD -> /IRQ (masked: wakes SYNC only)
        sta     $FF92
        lda     #$28            timer + VBORD -> /FIRQ
        sta     $FF93
        lda     $FF92
        lda     $FF93
        andcc   #$BF

main    lda     frame+1
wfr     cmpa    frame+1
        beq     wfr
        lbsr    kbd
        bra     main

*************************************************************
* FIRQ handlers, one per way (the vector is set to the chosen one)
*************************************************************
firq1
        sta     fsave
        lda     $FF93
        bita    #$20
        lbeq    vbord
        lda     $FF92           clear the HBORD flag left over
        stb     fsave+1
        ldd     #$0035
        sync
        std     $FF98           80 col, LPR 1, from the next line
        ldb     #4              ~30 cycles on: LPR 8, mid-line
md1    decb
        bne     md1
        lda     #$03
        sta     $FF98
        lda     $FF92           this line's HBORD flag off
        tst     dly
        bne     f1d
        ldb     #$25
        sync                    this line's HBORD
        stb     $FF99           40 col from the next line
        lbra    fexit
f1d     ldb     #$25
        sync
        lda     dly             (12 cycles more than d = 0, then 5 a step)
f1l     deca
        bne     f1l
        stb     $FF99
        lbra    fexit

firq2
        sta     fsave
        lda     $FF93
        bita    #$20
        lbeq    vbord
        lda     $FF92           clear the HBORD flag left over
        stb     fsave+1
        ldd     #$0035
        sync
        std     $FF98
        ldb     #4              ~30 cycles on: LPR 8, mid-line
md2    decb
        bne     md2
        lda     #$03
        sta     $FF98
        lbra    fexit

firq3
        sta     fsave
        lda     $FF93
        bita    #$20
        lbeq    vbord
        lda     $FF92           clear the HBORD flag left over
        stb     fsave+1
        ldd     #$0035
        sync
        std     $FF98
        ldb     #4              ~30 cycles on: LPR 8, mid-line
md3    decb
        bne     md3
        lda     #$03
        sta     $FF98
        lda     #7              HBORDs at the end of text lines 0-6
        sta     cnt
f3l     lda     $FF92
        sync
        dec     cnt
        bne     f3l
        lda     $FF92
        ldb     #$25
        sync                    the end of line 7: row 1 next
        stb     $FF99
        lbra    fexit

firq4
        sta     fsave
        lda     $FF93
        bita    #$20
        lbeq    vbord
        lda     $FF92           clear the HBORD flag left over
        stb     fsave+1
        ldd     #$0035
        sync
        std     $FF98
        ldb     #4
f4l     decb
        bne     f4l
        ldd     #$0325
        std     $FF98
        lbra    fexit

firq5
        sta     fsave
        lda     $FF93
        bita    #$20
        lbeq    vbord
        lda     $FF92           clear the HBORD flag left over
        stb     fsave+1
        ldd     #$0025
        sync
        std     $FF98
        ldb     #4              ~30 cycles on: LPR 8, mid-line
md4    decb
        bne     md4
        lda     #$03
        sta     $FF98
        lbra    fexit

firq6
        sta     fsave
        lda     $FF93
        bita    #$20
        lbeq    vbord
        lda     $FF92           clear the HBORD flag left over
        stb     fsave+1
        ldd     #$0325
        sync
        std     $FF98

fexit   lda     $FF92
        lda     fsave
        ldb     fsave+1
        rti

vbord   stb     fsave+1
        ldd     #GFXMODE
        std     $FF98
        ldd     reload
        stb     $FF95
        sta     $FF94
        ldd     frame
        addd    #1
        std     frame
        lda     fsave
        ldb     fsave+1
        rti

* 7 WIN: text as 80 col LPR 1 in the border (the address moves on by
* a graphics line at the next line's start), then d NOPs on, 40 col
* and LPR 8 at once: after that move but before the first text line's
* picture, if d is right
firq7
        sta     fsave
        lda     $FF93
        bita    #$20
        lbeq    vbord
        lda     $FF92
        stb     fsave+1
        stx     fsavx
        ldx     sledp           (into the NOPs: d of them run)
        ldd     #$0035
        sync
        std     $FF98
        jmp     ,x
sled    nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
        nop
sledend ldd     #$0325
        std     $FF98
        ldx     fsavx
        lbra    fexit

ftab    fdb     firq1,firq2,firq3,firq4,firq5,firq6,firq7

*************************************************************
* calib (split-demo): 0 = 1987 GIME timer count, 1 = 1986
*************************************************************
CALR    equ     10
calib   lda     #$10
        sta     $FF92
        lda     #$20
        sta     $FF93
        ldd     #CALR
        stb     $FF95
        sta     $FF94
        lda     $FF93
        lda     $FF92
cal1    sync
        lda     $FF93
        bita    #$20
        bne     cal2
        lda     $FF92
        bra     cal1
cal2    lda     $FF92
        clr     calcnt
cal3    sync
        lda     $FF93
        bita    #$20
        bne     cal4
        lda     $FF92
        inc     calcnt
        bra     cal3
cal4    clr     $FF95
        clr     $FF94
        clr     $FF92
        clr     $FF93
        lda     $FF92
        lda     $FF93
        lda     calcnt
        suba    #CALR+1
        cmpa    #1
        bls     cal5
        clra
cal5    sta     cald
        rts

*************************************************************
* graphics: 16 colour bands; the last line white
*************************************************************
drawbg  ldx     #SCR
        clrb
dbl     tfr     b,a
        lsra
        lsra
        lsra
        anda    #$0F
        pshs    b
        ldb     #$11
        mul
        tfr     b,a
        puls    b
        cmpb    #SPLIT-1
        bne     dbn
        lda     #$99
dbn     ldy     #160
dbx     sta     ,x+
        leay    -1,y
        bne     dbx
        incb
        cmpb    #SPLIT
        bne     dbl
        rts

*************************************************************
* text: 9 rows of 40 columns (80 bytes a row), as the game's log
*************************************************************
txtfill ldx     #TXT
        ldd     #$2000
tf0     std     ,x++
        cmpx    #TXT+9*160
        blo     tf0
        ldu     #rows
        clra
tf1     pshs    a
        ldb     #80
        mul
        addd    #TXT
        tfr     d,x
        ldb     ,u+             attribute
tf2     lda     ,u+
        beq     tf3
        std     ,x++
        bra     tf2
tf3     puls    a
        inca
        cmpa    #8
        blo     tf1
        rts

* status (row 8): the way, d, native
status  ldd     #sledend        the NOPs for d
        subb    dly
        sbca    #0
        std     sledp
        ldx     #TXT+8*80
        ldd     #$2012
st0     std     ,x++
        cmpx    #TXT+9*80
        blo     st0
        ldx     #TXT+8*80
        lda     var
        deca
        ldb     #6
        mul
        ldu     #vnames
        leau    d,u
        ldb     #6
st1     lda     ,u+
        sta     ,x++
        decb
        bne     st1
        leax    2,x
        lda     #'d
        sta     ,x++
        lda     #'=
        sta     ,x++
        lda     dly
        adda    #'0
        cmpa    #'9
        bls     st2
        adda    #7
st2     sta     ,x++
        leax    2,x
        ldu     #snat
        tst     is63
        beq     st3
        ldu     #snat3
        tst     nat
        beq     st3
        ldu     #snat2
st3     lda     ,u+
        beq     st4
        sta     ,x++
        bra     st3
st4     ldu     #shelp
        ldx     #TXT+8*80+2*24
st5     lda     ,u+
        beq     st6
        sta     ,x++
        bra     st5
st6     rts

*************************************************************
* keys: new presses only
*************************************************************
kbd     ldx     #keys
        ldb     #$FE
kb1     stb     $FF02
        lda     $FF00
        coma
        anda    #$7F
        sta     ,x+
        rolb
        orb     #1
        cmpx    #keys+8
        bne     kb1
        lda     #$FF
        sta     $FF02
        clrb
kb2     ldx     #okeys
        lda     b,x
        coma
        ldx     #keys
        anda    b,x
        beq     kb5
        pshs    b
        clr     krow
kb3     lsra
        bcc     kb4
        pshs    a
        lda     krow
        lsla
        lsla
        lsla
        adda    1,s
        lbsr    keyhit
        puls    a
kb4     inc     krow
        tsta
        bne     kb3
        puls    b
kb5     incb
        cmpb    #8
        bne     kb2
        ldx     #keys
        ldu     #okeys
kb6     lda     ,x+
        sta     ,u+
        cmpx    #keys+8
        bne     kb6
        rts

* keyhit: A = row*8+column
keyhit  cmpa    #4*8+1          '1'-'7'
        blo     kh2
        cmpa    #4*8+7
        bhi     kh2
        suba    #4*8
        sta     var
        deca
        lsla
        ldx     #ftab
        ldx     a,x
        orcc    #$40            (no FIRQ while the vector changes)
        stx     $FEF5
        andcc   #$BF
        lbra    status
kh2     cmpa    #3*8+3          UP: d + 1
        bne     kh3
        lda     dly
        cmpa    #15
        bhs     kh9
        inc     dly
        lbra    status
kh3     cmpa    #3*8+4          DOWN: d - 1
        bne     kh4
        tst     dly
        beq     kh9
        dec     dly
        lbra    status
kh4     cmpa    #1*8+6          N: native mode on/off (6309)
        bne     kh9
        tst     is63
        beq     kh9
        com     nat
        tst     nat
        beq     kh5
        fcb     $11,$3D,$01     LDMD #1
        lbra    status
kh5     fcb     $11,$3D,$00     LDMD #0
        lbra    status
kh9     rts

*************************************************************
* data
*************************************************************
mmutab  fcb     $38,$39,SCRBLK,SCRBLK+1,SCRBLK+2,SCRBLK+3,$3E,$3F
* as Dungeon Escape: text foregrounds 8-15, backgrounds 0-7
paltab  fcb     $00,$01,$10,$06,$38,$07,$15,$2D
        fcb     $00,$1D,$3F,$36,$12,$27,$31,$1B
* rows 0-7: attribute (fg bits 5-3 = palette 8-15, bg 0-7), text
rows    fcb     $18
        fcc     "Welcome. The way out is ten levels down."
        fcb     0
        fcb     $10
        fcc     "THE TTTT OOOO HHHH ==== ____ TTTT OOOO H"
        fcb     0
        fcb     $28
        fcc     "Ouch! A wall blocks the way. lll ttt fff"
        fcb     0
        fcb     $20
        fcc     "abcdefghijklmnopqrstuvwxyz 0123456789 !?"
        fcb     0
        fcb     $10
        fcc     "ABCDEFGHIJKLMNOPQRSTUVWXYZ []()<>+-*/=:;"
        fcb     0
        fcb     $38
        fcc     "Ahead: a wall, 3 away"
        fcb     0
        fcb     $15
        fcc     "LEVEL 01  KILLS 00  STEPS 04 (grey back)"
        fcb     0
        fcb     $10
        fcc     "Look at the top line of each row."
        fcb     0
vnames  fcc     "1 GAME2 80CO3 ROW14 MID45 IN406 ONE47 WIN "
snat    fcc     "6809"
        fcb     0
snat2   fcc     "6309 NATIVE"
        fcb     0
snat3   fcc     "6309 EMU"
        fcb     0
shelp   fcc     "1-7 UP/DN N"
        fcb     0
        end     start
