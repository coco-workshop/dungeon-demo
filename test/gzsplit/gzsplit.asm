*************************************************************
* GZSPLIT - a standalone CoCo 3 test (not part of the game): ways of
* switching from 16-colour graphics (lines 0-127) to 80-column text
* (9 rows below) as Dungeon Escape does, to find one that gives clean
* text on a GIME-Z as well as a GIME87. Timing as in the game: a
* timer FIRQ on the line before the split, SYNC on HBORD ($FF92, IRQ
* masked), the writes in the border; VBORD puts graphics back.
*
* Keys: 1-5 the way of switching (shown on the bottom row):
*   1 GAME  text with 1 line per row (LPR 1) in the border, then
*           LPR 8 about 33 cycles into the first text line (the game)
*   2 ONE8  text with LPR 8 at once, in the border
*   3 WIN   text with LPR 1 in the border, then d NOPs (UP/DOWN,
*           0-59), then LPR 8
*   4 TWICE text with LPR 8 at once, and LPR 8 again at the end of
*           the first text line
*   5 VOFF  as 2, and $FF9D/$FF9E pointed at the text in the border
*           (put back at VBORD)
*   N 6309 native mode on/off (a 6309 only; the game runs native)
* The first version (62fce34) left the timer stopped until the first
* VBORD and took the timer's flag first: on a GIME-Z its handler never
* got to the VBORD side (the whole screen stayed text, the keys dead;
* GZDIAG, which starts the timer first, saw normal flags there). Now
* the timer starts before the FIRQs and VBORD is taken first.
* Memory round the screen is labelled with its own physical address
* (lblfill), so wrong text shows where the GIME fetched it from.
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
var     rmb     1               1-5
ph      rmb     3               lblfill: the physical address
lend    rmb     2
dly     rmb     1               way 3: NOPs before LPR 8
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
        lbsr    lblfill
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
        ldd     reload          the timer started before the FIRQs
        stb     $FF95           go on (see below)
        sta     $FF94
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
TXM1    equ     $0035           $FF98/$FF99: text LPR 1, 80 col, attributes
TXM8    equ     $0335           text LPR 8
TVOFF   equ     ((SCRBLK*$2000)+(TXT-SCR))/8   $FF9D/$FF9E: the text

firq1   sta     fsave
        lda     $FF93
        bita    #$08            VBORD first, as the game
        lbne    vbord
        lda     $FF92           clear the HBORD flag left over
        stb     fsave+1
        ldd     #TXM1
        sync
        std     $FF98           LPR 1 from the next line
        ldb     #4              ~30 cycles on: LPR 8, mid-line
md1     decb
        bne     md1
        lda     #$03
        sta     $FF98
        lbra    fexit

firq2   sta     fsave
        lda     $FF93
        bita    #$08            VBORD first, as the game
        lbne    vbord
        lda     $FF92
        stb     fsave+1
        ldd     #TXM8
        sync
        std     $FF98
        lbra    fexit

firq3   sta     fsave
        lda     $FF93
        bita    #$08            VBORD first, as the game
        lbne    vbord
        lda     $FF92
        stb     fsave+1
        stx     fsavx
        ldx     sledp           (into the NOPs: d of them run)
        ldd     #TXM1
        sync
        std     $FF98
        jmp     ,x
sled    fill    $12,60          60 NOPs
sledend lda     #$03
        sta     $FF98
        ldx     fsavx
        lbra    fexit

firq4   sta     fsave
        lda     $FF93
        bita    #$08            VBORD first, as the game
        lbne    vbord
        lda     $FF92
        stb     fsave+1
        ldd     #TXM8
        sync
        std     $FF98
        lda     $FF92           this line's HBORD flag off
        ldd     #TXM8
        sync                    the end of the first text line
        std     $FF98
        lbra    fexit

firq5   sta     fsave
        lda     $FF93
        bita    #$08            VBORD first, as the game
        lbne    vbord
        lda     $FF92
        stb     fsave+1
        ldd     #TXM8
        sync
        std     $FF98
        ldd     #TVOFF
        std     $FF9D
        lbra    fexit

fexit   lda     $FF92
        lda     fsave
        ldb     fsave+1
        rti

vbord   stb     fsave+1
        ldd     #GFXMODE
        std     $FF98
        ldd     #VOFF
        std     $FF9D
        ldd     reload
        stb     $FF95
        sta     $FF94
        ldd     frame
        addd    #1
        std     frame
        lda     fsave
        ldb     fsave+1
        rti

ftab    fdb     firq1,firq2,firq3,firq4,firq5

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
* text: 9 rows of 80 columns (160 bytes a row), as the game's log
*************************************************************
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

* status (row 8): the way, d, CPU
status  ldd     #sledend        the NOPs for d
        subb    dly
        sbca    #0
        std     sledp
        ldx     #TXT+8*160
        ldd     #$2012
st0     std     ,x++
        cmpx    #TXT+9*160
        blo     st0
        ldx     #TXT+8*160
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
        ldb     #'0-1
st2     incb
        suba    #10
        bhs     st2
        adda    #10+'0
        stb     ,x++
        sta     ,x++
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
        ldx     #TXT+8*160+2*50
st5     lda     ,u+
        beq     st6
        sta     ,x++
        bra     st5
st6     rts


*************************************************************
* lblfill: memory around the screen labelled with its own physical
* address, in 80-column text cells of 16 bytes (5 hex digits and 3
* spaces, the colours alternating), so that text fetched from the
* wrong place says where it came from. Graphics ($60000-$64FFF), the
* test's own text rows and the program's blocks are left alone.
*************************************************************
lblfill ldu     #lbtab
lf0     lda     ,u+             the block
        cmpa    #$FF
        lbeq    lf9
        sta     $FFA5           in slot 5 ($A000)
        tfr     a,b             its physical address: block x $2000
        lsra
        lsra
        lsra
        sta     ph
        andb    #7
        lslb
        lslb
        lslb
        lslb
        lslb
        stb     ph+1
        ldd     ,u++            + the start offset
        tfr     d,x
        adda    ph+1
        sta     ph+1
        stb     ph+2
        ldd     ,u++            the end offset
        addd    #$A000
        std     lend
        leax    $A000,x
lf1     lda     #$38            the colours by cell
        ldb     ph+2
        bitb    #$10
        beq     lf2
        lda     #$11
lf2     pshs    a
        lda     ph              5 hex digits
        lbsr    lfdig
        lda     ph+1
        lsra
        lsra
        lsra
        lsra
        lbsr    lfdig
        lda     ph+1
        lbsr    lfdig
        lda     ph+2
        lsra
        lsra
        lsra
        lsra
        lbsr    lfdig
        lda     ph+2
        lbsr    lfdig
        puls    b
        lda     #$20
        std     ,x++
        std     ,x++
        std     ,x++
        ldd     ph+1            on 16
        addd    #16
        std     ph+1
        bcc     lf3
        inc     ph
lf3     cmpx    lend
        blo     lf1
        lbra    lf0
lf9     lda     #SCRBLK+3
        sta     $FFA5
        rts
* lfdig: A's low nibble as a hex digit at X, attribute at 2,s
lfdig   anda    #$0F
        adda    #'0
        cmpa    #'9
        bls     lfd1
        adda    #7
lfd1    ldb     2,s
        std     ,x++
        rts
* blocks to label: block, start offset, end offset
lbtab   fcb     $20
        fdb     0,$2000
        fcb     $21
        fdb     0,$2000
        fcb     $22
        fdb     0,$2000
        fcb     $23
        fdb     0,$2000
        fcb     $24
        fdb     0,$2000
        fcb     $25
        fdb     0,$2000
        fcb     $26
        fdb     0,$2000
        fcb     $27
        fdb     0,$2000
        fcb     $28
        fdb     0,$2000
        fcb     $29
        fdb     0,$2000
        fcb     $2A
        fdb     0,$2000
        fcb     $2B
        fdb     0,$2000
        fcb     $2C
        fdb     0,$2000
        fcb     $2D
        fdb     0,$2000
        fcb     $2E
        fdb     0,$2000
        fcb     $2F
        fdb     0,$2000
        fcb     SCRBLK+2        after the test's 9 text rows
        fdb     (TXT-SCR-$4000)+9*160,$2000
        fcb     $33
        fdb     0,$2000
        fcb     $34
        fdb     0,$2000
        fcb     $35
        fdb     0,$2000
        fcb     $36
        fdb     0,$2000
        fcb     $37
        fdb     0,$2000
        fcb     $3A
        fdb     0,$2000
        fcb     $3B
        fdb     0,$2000
        fcb     $3C
        fdb     0,$2000
        fcb     $3D
        fdb     0,$2000
        fcb     $FF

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
keyhit  cmpa    #4*8+1          '1'-'5'
        blo     kh2
        cmpa    #4*8+5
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
        cmpa    #59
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
vnames  fcc     "1 GAME2 ONE83 WIN 4 TWIC5 VOFF"
snat    fcc     "6809"
        fcb     0
snat2   fcc     "6309 NATIVE"
        fcb     0
snat3   fcc     "6309 EMU"
        fcb     0
shelp   fcc     "1-5 WAY  UP/DOWN d  N NATIVE"
        fcb     0
        end     start
