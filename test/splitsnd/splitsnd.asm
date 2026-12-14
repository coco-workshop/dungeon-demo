* SPLITSND: a minimal standalone CoCo 3 test (not part of the game).
*
* Screen: the top 128 lines are 320x200x16 graphics (8 colour bars);
* below them, 80-column text with attributes (9 rows of 8 lines).
* The split is POLLED, with no timer: wait for VBORD, write the graphics
* mode; count HBORDs down to line 128, write the text mode.
* Sound: the GIME timer on the line clock fires a FIRQ every few lines;
* each one writes a square wave to the 6-bit DAC.
* Keys: 0 sound off; 1 a tick every ~2 lines; 2 the same plus an MMU
* write on each tick ($FFA1, as a sample player does); 3 a tick every
* ~5 lines; S split on/off.
* 6809 mode, 1.79 MHz. Licence: GPL-3.0-or-later

SPLITC  equ     63+128          HBORDs from VBORD (line 200) to line 128
TXT     equ     $9000           the text rows ($65000, after 128 lines)

        org     $0E00
start   orcc    #$50            no interrupts while we set up
        lds     #$0E00
        sta     $FFD9           1.79 MHz
        sta     $FFDF           all RAM
        lda     #$7E            FIRQ ($FFF6 -> $FEF4): JMP FirqH
        sta     $FEF4
        ldd     #FirqH
        std     $FEF5
        lda     #$5C            CoCo 3 mode, MMU on, GIME FIRQ on, GIME
        sta     $FF90           IRQ off, FExx constant
        clr     $FF91           task 0, timer on the line clock
        lda     #$18            HBORD and VBORD flags latch in $FF92
        sta     $FF92           (polled; the IRQ output is off)
        clr     $FF93           no FIRQ sources yet
        lda     #$34            PIA0: no field-sync IRQ; DAC selected
        sta     $FF01
        sta     $FF03
        lda     #$3C            PIA1: sound on
        sta     $FF23
        lda     #$80            the DAC in the middle
        sta     $FF20

        ldx     #pal            palette: 0-7 and 8-15 the same
        ldu     #$FFB0
pl      lda     ,x+
        sta     ,u+
        cmpu    #$FFC0
        blo     pl

        lda     #$80            graphics, 320x200x16, at $60000
        sta     $FF98
        lda     #$3E
        sta     $FF99
        clr     $FF9A
        clr     $FF9C
        ldd     #$C000
        std     $FF9D
        clr     $FF9F

        ldd     #$3031          pages $30-$33 at $4000-$BFFF
        std     $FFA2
        ldd     #$3233
        std     $FFA4

* graphics: 128 lines, each 8 bars of 20 bytes (colour c: byte c*$11)
        ldx     #$4000
gline   clra                    A = the bar's byte
gbar    ldb     #20
gbyte   sta     ,x+
        decb
        bne     gbyte
        adda    #$11
        cmpa    #$88
        bne     gbar
        cmpx    #TXT
        blo     gline

* text: 9 rows of spaces, white on black, then the words
        ldx     #TXT
        ldd     #$2038
tclr    std     ,x++
        cmpx    #TXT+9*160
        blo     tclr
        ldx     #msg0
        ldu     #TXT
        bsr     puts
        ldx     #msg1
        ldu     #TXT+2*160
        bsr     puts
        ldx     #msg2
        ldu     #TXT+3*160
        bsr     puts
        ldx     #msg3
        ldu     #TXT+6*160
        bsr     puts
        lbsr    show
        andcc   #$BF            FIRQ on (IRQ stays off)

* the main loop: the split, polled; the keys once a frame
main    lda     $FF92           wait for VBORD
        bita    #$08
        beq     main
        ldd     #$803E          graphics for the next frame
        std     $FF98
        bsr     keys
        tst     split
        beq     main
        ldb     #SPLITC
hb      lda     $FF92           count HBORDs
        bita    #$10
        beq     hb
        decb
        bne     hb
        ldd     #$0035          text, 80 columns, attributes, LPR 1
        std     $FF98
        ldb     #4              a moment later: 8 lines a row
hd      decb
        bne     hd
        lda     #$03
        sta     $FF98
        bra     main

puts    lda     ,x+
        beq     pu_x
        sta     ,u++
        bra     puts
pu_x    rts

* keys: bit 0-3 = '0'-'3' (row 4 of columns 0-3), bit 4 = 'S'
* (column 3, row 2); act on new presses only
keys    clrb
        lda     #$FE
        bsr     kcol
        bita    #$10
        bne     k1
        orb     #$01
k1      lda     #$FD
        bsr     kcol
        bita    #$10
        bne     k2
        orb     #$02
k2      lda     #$FB
        bsr     kcol
        bita    #$10
        bne     k3
        orb     #$04
k3      lda     #$F7
        bsr     kcol
        bita    #$10
        bne     k4
        orb     #$08
k4      bita    #$04
        bne     k5
        orb     #$10
k5      lda     #$FF
        sta     $FF02
        lda     kold            new = now and not old
        coma
        stb     kold
        pshs    b
        anda    ,s+
        beq     k_x
        bita    #$10
        beq     k6
        com     split
k6      anda    #$0F
        beq     k_sh
        ldb     #0              which of 0-3
k7      lsra
        bcs     k8
        incb
        bra     k7
k8      stb     mode
        bsr     setsnd
k_sh    bsr     show
k_x     rts
kcol    sta     $FF02
        lda     $FF00
        rts

* setsnd: the timer for the mode (0 off; 1, 2: value 1; 3: value 4)
setsnd  orcc    #$40
        clr     $FF93           the timer's FIRQ off
        lda     $FF93           (its flag too)
        lda     #$80
        sta     $FF20
        ldb     mode
        beq     ss_x
        ldx     #tval
        ldb     b,x
        stb     $FF95
        clr     $FF94           (this starts it)
        lda     #$20
        sta     $FF93
ss_x    andcc   #$BF
        rts
tval    fcb     0,1,1,4

* show: the mode and the split in text row 4
show    ldx     #mtxt
        ldb     mode
        lda     #24
        mul
        abx
        ldu     #TXT+4*160
        lbsr    puts
        ldx     #s_on
        tst     split
        bne     sh1
        ldx     #s_off
sh1     ldu     #TXT+4*160+2*30
        lbra    puts

* FirqH: the timer's FIRQ: a square wave to the DAC (toggles each
* tick); in mode 2 an MMU write each tick, as a sample player does
FirqH   pshs    a
        lda     $FF93           acknowledge
        lda     mode
        cmpa    #2
        bne     fq1
        lda     #$3A            another page at $2000 a moment
        sta     $FFA1
        lda     $2000
        lda     #$39            and the usual one back
        sta     $FFA1
fq1     lda     lvl
        eora    #$40
        sta     lvl
        sta     $FF20
        puls    a
        rti

lvl     fcb     $60
mode    fcb     0
split   fcb     $FF
kold    fcb     0
pal     fcb     $00,$24,$12,$36,$09,$2D,$1B,$3F
        fcb     $00,$24,$12,$36,$09,$2D,$1B,$3F
msg0    fcc     "SPLITSND - split screen + sound test (polled split, timer FIRQ sound)"
        fcb     0
msg1    fcc     "Keys: 0 sound off  1 every ~2 lines  2 same + MMU write  3 every ~5 lines"
        fcb     0
msg2    fcc     "      S split on/off"
        fcb     0
msg3    fcc     "Watch for whole frames of text (or graphics) flashing."
        fcb     0
mtxt    fcc     "Mode 0: sound off      "
        fcb     0
        fcc     "Mode 1: every ~2 lines "
        fcb     0
        fcc     "Mode 2: ~2 lines + MMU "
        fcb     0
        fcc     "Mode 3: every ~5 lines "
        fcb     0
s_on    fcc     "Split: on "
        fcb     0
s_off   fcc     "Split: off"
        fcb     0
        end     start
