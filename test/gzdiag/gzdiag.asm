*************************************************************
* GZDIAG - a standalone CoCo 3 test (not part of the game): what the
* GIME's interrupt flags read in a FIRQ handler set up as GZSPLIT's.
* Ways 1 and 2 never switch to text, so the counts drawn in the
* graphics stay readable. A FIRQ storm (40 or more FIRQs in one PIA
* field) turns the GIME's FIRQs off and is shown.
*
* Keys (the counts start again):
*   1 LOOK  timer + VBORD on FIRQ, HBORD on IRQ (masked) as GZSPLIT;
*           the handler reads $FF93 twice, counts, and at VBORD
*           reloads the timer
*   2 SYNC  as 1, and on the timer's FIRQ a wait for HBORD (SYNC)
*   3 SPLIT as 2, and GZSPLIT's way 1 text switch after the SYNC
* The handler takes the timer flag first, as GZSPLIT does.
* Shown (hex, white), top line: way, PIA fields, FIRQs, storm (1 =
* yes), SYNCs; then a line for each $FF93 value seen (low 6 bits):
* value, times as the first read, times as the second read.
* In way 3 the counting makes the switch a couple of lines late, so
* the text starts at its third row (XRoar); it is the counts that matter.
* 1.79 MHz. Build: see build.sh. Licence: GPL-3.0-or-later
*************************************************************

SPLIT   equ     128
TOFF    equ     62
SCRBLK  equ     $30
SCR     equ     $4000
TXT     equ     SCR+SPLIT*160
VOFF    equ     SCRBLK*$400
GFXMODE equ     $803E
TXM1    equ     $0035

        org     $1C00
hist1   rmb     128             64 counts (16 bits): the first read
hist2   rmb     128             and the second
reload  rmb     2
calcnt  rmb     1
cald    rmb     1
var     rmb     1               1-3
pfrm    rmb     2               PIA fields ($FF03: not the GIME's)
nfirq   rmb     2
nsync   rmb     2
infrm   rmb     1               FIRQs in this PIA field
storm   rmb     1
f1      rmb     1
f2      rmb     1
keys    rmb     8
okeys   rmb     8
krow    rmb     1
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
        ldx     #SCR            the graphics black
        ldd     #0
cls     std     ,x++
        cmpx    #TXT
        blo     cls
        lbsr    txtfill
        lda     #$7E
        sta     $FEF4
        ldx     #firq
        stx     $FEF5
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
        lda     #1
        sta     var
        lbsr    arm

main    orcc    #$40            the PIA's field sync: a time base that
        lbsr    pchk            doesn't need the GIME's interrupts
        andcc   #$BF
        lbsr    kbd
        lbsr    show
        bra     main

* pchk: a PIA field sync since last time? (FIRQ masked)
pchk    tst     $FF03
        bpl     pc_x
        lda     $FF02
        ldd     pfrm
        addd    #1
        std     pfrm
        clr     infrm
pc_x    rts

* arm: counts cleared, the GIME's interrupts on
arm     orcc    #$40
        clr     $FF93
        lda     $FF93
        ldx     #hist1
ar0     clr     ,x+
        cmpx    #hist2+128
        blo     ar0
        clr     pfrm
        clr     pfrm+1
        clr     nfirq
        clr     nfirq+1
        clr     nsync
        clr     nsync+1
        clr     infrm
        clr     storm
        ldd     #GFXMODE
        std     $FF98
        lda     #$10            HBORD -> /IRQ (masked: wakes SYNC only)
        sta     $FF92
        lda     #$28            timer + VBORD -> /FIRQ
        sta     $FF93
        ldd     reload
        stb     $FF95
        sta     $FF94
        lda     $FF92
        lda     $FF93
        andcc   #$BF            FIRQ on (IRQ stays masked)
        rts

*************************************************************
* firq: count the flags as read, then the way's work
*************************************************************
firq    pshs    d,x
        lda     $FF93           the first read
        sta     f1
        lda     $FF93           and the second
        sta     f2
        lda     f1
        anda    #$3F
        lsla
        ldx     #hist1
        leax    a,x
        ldd     ,x
        addd    #1
        std     ,x
        lda     f2
        anda    #$3F
        lsla
        ldx     #hist2
        leax    a,x
        ldd     ,x
        addd    #1
        std     ,x
        ldd     nfirq
        addd    #1
        std     nfirq
        lbsr    pchk
        inc     infrm
        lda     infrm
        cmpa    #40
        blo     fq1
        clr     $FF93           a storm: the GIME's FIRQs off
        lda     #1
        sta     storm
        ldd     #GFXMODE
        std     $FF98
        bra     fq_x
fq1     lda     f1
        bita    #$20            the timer (taken first, as GZSPLIT)
        beq     fq_vb
        lda     var
        cmpa    #1
        beq     fq_x
        lda     $FF92           the HBORD flag left over off
        ldd     #TXM1
        sync
        ldx     #0              (way 2: nothing)
        tst     var
        lda     var
        cmpa    #3
        bne     fq_s
        ldd     #TXM1
        std     $FF98           text, LPR 1, from the next line
        ldb     #4              ~30 cycles on: LPR 8
fq_d    decb
        bne     fq_d
        lda     #$03
        sta     $FF98
fq_s    ldd     nsync
        addd    #1
        std     nsync
        bra     fq_x
fq_vb   bita    #$08
        beq     fq_x
        ldd     #GFXMODE        VBORD: graphics, the timer reloaded
        std     $FF98
        ldd     reload
        stb     $FF95
        sta     $FF94
fq_x    lda     $FF92
        puls    d,x
        rti

*************************************************************
* show: the counts, 2x size hex digits in the graphics
*************************************************************
LH      equ     12*160          a line of digits
show    ldx     #SCR+2*160+4
        lda     var
        lbsr    hex2
        leax    4,x
        ldd     pfrm
        lbsr    hex4
        leax    4,x
        ldd     nfirq
        lbsr    hex4
        leax    4,x
        lda     storm
        lbsr    hex2
        leax    4,x
        ldd     nsync
        lbsr    hex4
        ldx     #SCR+2*160+LH+4 the values seen
        clrb
sh1     pshs    b,x
        lslb
        ldx     #hist1
        ldd     b,x
        bne     sh2
        ldb     ,s
        lslb
        ldx     #hist2
        ldd     b,x
        beq     sh3
sh2     ldx     1,s
        lda     ,s
        lbsr    hex2
        leax    4,x
        ldb     ,s
        lslb
        pshs    x
        ldx     #hist1
        ldd     b,x
        puls    x
        lbsr    hex4
        leax    4,x
        ldb     ,s
        lslb
        pshs    x
        ldx     #hist2
        ldd     b,x
        puls    x
        lbsr    hex4
        ldx     1,s
        leax    LH,x
        stx     1,s
        cmpx    #SCR+2*160+8*LH (room for 7 lines)
        bhs     sh4
sh3     puls    b,x
        incb
        cmpb    #64
        blo     sh1
        rts
sh4     puls    b,x
        rts

* hex4: D at X (moves X on); hex2: A
hex4    pshs    b
        lbsr    hex2
        puls    a
hex2    pshs    a
        lsra
        lsra
        lsra
        lsra
        lbsr    digit
        puls    a
        anda    #$0F
* digit: A (0-15) at X, 5x2 lines of 3 pixels x2 (3 bytes, a gap)
digit   pshs    a,b,y,u
        ldb     #5
        mul
        ldu     #font
        leau    d,u
        lda     #5
        pshs    a
        pshs    x
dg1     ldb     ,u+
        lda     #$FF
        bitb    #4
        bne     dg2
        clra
dg2     sta     ,x
        sta     160,x
        lda     #$FF
        bitb    #2
        bne     dg3
        clra
dg3     sta     1,x
        sta     161,x
        lda     #$FF
        bitb    #1
        bne     dg4
        clra
dg4     sta     2,x
        sta     162,x
        leax    320,x
        dec     2,s
        bne     dg1
        puls    x
        leas    1,s
        leax    4,x
        puls    a,b,y,u,pc

font
        fcb     %111,%101,%101,%101,%111
        fcb     %010,%110,%010,%010,%111
        fcb     %111,%001,%111,%100,%111
        fcb     %111,%001,%111,%001,%111
        fcb     %101,%101,%111,%001,%001
        fcb     %111,%100,%111,%001,%111
        fcb     %111,%100,%111,%101,%111
        fcb     %111,%001,%001,%001,%001
        fcb     %111,%101,%111,%101,%111
        fcb     %111,%101,%111,%001,%111
        fcb     %111,%101,%111,%101,%101
        fcb     %110,%101,%110,%101,%110
        fcb     %111,%100,%100,%100,%111
        fcb     %110,%101,%101,%101,%110
        fcb     %111,%100,%111,%100,%111
        fcb     %111,%100,%111,%100,%100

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


* text below the split (seen only in way 3)
txtfill ldx     #TXT
        ldd     #$2000
tf0     std     ,x++
        cmpx    #TXT+9*160
        blo     tf0
        ldu     #rows
        clra
tf1     pshs    a
        ldb     #160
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


*************************************************************
* keys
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

* keyhit: A = row*8+column; 1-3 the way
keyhit  cmpa    #4*8+1
        blo     kh9
        cmpa    #4*8+3
        bhi     kh9
        suba    #4*8
        sta     var
        lbra    arm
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
        fcc     "Welcome. The way out is ten levels down. You have a torch, a dagger and 30 hp."
        fcb     0
    fcb     $10
        fcc     "THE TTTT OOOO HHHH ==== ____ TTTT OOOO HHHH ==== ____ TTTT OOOO HHHH ==== ____ T"
        fcb     0
    fcb     $28
        fcc     "Ouch! A wall blocks the way. lll ttt fff lll ttt fff lll ttt fff lll ttt fff ll"
        fcb     0
    fcb     $20
        fcc     "abcdefghijklmnopqrstuvwxyz 0123456789 !? abcdefghijklmnopqrstuvwxyz 0123456789"
        fcb     0
    fcb     $10
        fcc     "ABCDEFGHIJKLMNOPQRSTUVWXYZ []()<>+-*/=:; ABCDEFGHIJKLMNOPQRSTUVWXYZ []()<>+-*/="
        fcb     0
    fcb     $38
        fcc     "Ahead: a wall, 3 away"
        fcb     0
    fcb     $15
        fcc     "LEVEL 01  KILLS 00  STEPS 04  TIME 00:00:22  DAGGER  (grey back)              "
        fcb     0
    fcb     $10
        fcc     "Each row should read cleanly, 8 lines tall, with no stray line at the top."
        fcb     0
        end     start
