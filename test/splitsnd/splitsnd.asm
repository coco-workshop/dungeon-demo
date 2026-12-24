* SPLITSND: a minimal standalone CoCo 3 test (not part of the game).
*
* Screen: the top 128 lines are 320x200x16 graphics (8 colour bars);
* below them, 80-column text with attributes (9 rows of 8 lines).
* One FIRQ handler does everything, reading $FF93 once per interrupt:
* VBORD writes the graphics mode; HBORD (every line) counts down to
* line 128 and writes the text mode; the GIME timer (on the line clock,
* every few lines) writes a square wave to the 6-bit DAC. $FF92 is never
* used (on a real GIME87 reading $FF93 seems to clear its flags too).
* Keys: 0 sound off; 1 a tick every ~2 lines; 2 the same plus an MMU
* write on each tick ($FFA1, as a sample player does); 3 a tick every
* ~5 lines; S split on/off; M the main loop rewrites an MMU slot
* ($FFA6) non-stop, as a game's drawing does; P the PIA field-sync IRQ
* on (its handler reads $FF02); T the split timed by the GIME timer, as
* the game does: restarted at each VBORD (one long count with no sound;
* a first tick 4 lines on, then every ~2 or ~5 lines with sound), the
* split on the last tick before its line, HBORDs polled for the rest;
* L a long tick handler (about 60 more cycles: about 100 a tick, as
* the game's sample player).
* 6809 mode, 1.79 MHz. Licence: GPL-3.0-or-later

SPLITC  equ     63+128          HBORDs from VBORD to line 128 (the last
*                               one waited for in the border)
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
        lda     #$7E            IRQ ($FFF8 -> $FEF7): JMP IrqH
        sta     $FEF7
        ldd     #IrqH
        std     $FEF8
        lda     #$5C            CoCo 3 mode, MMU on, GIME FIRQ on, GIME
        sta     $FF90           IRQ off, FExx constant
        clr     $FF91           task 0, timer on the line clock
        clr     $FF92           no GIME IRQs
        lda     #$18            FIRQ: HBORD and VBORD (the timer too
        sta     $FF93           when the sound is on)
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
        andcc   #$AF            FIRQ and IRQ on (the PIA's IRQ only
*                               with P)

* the main loop: sleep until a FIRQ (or, with M, rewrite slot 6 all
* the time); the keys once a frame
main    tst     churn
        bne     mchurn
        fcb     $13             SYNC
        bra     mchk
mchurn  lda     #$36            slot 6: page $36, then $3E (BASIC's)
        sta     $FFA6
        lda     #$3E
        sta     $FFA6
mchk    tst     vflag
        beq     main
        clr     vflag
        bsr     keys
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
        lbsr    kcol
        bita    #$10
        bne     k1
        orb     #$01
k1      lda     #$FD
        lbsr    kcol
        bita    #$10
        bne     k2
        orb     #$02
k2      lda     #$FB
        lbsr    kcol
        bita    #$10
        bne     k3
        orb     #$04
k3      lda     #$F7
        lbsr    kcol
        bita    #$10
        bne     k4
        orb     #$08
k4      bita    #$04
        bne     k4b
        orb     #$10
k4b     lda     #$DF            col 5: 'M' (row 1)
        lbsr    kcol
        bita    #$02
        bne     k4c
        orb     #$20
k4c     lda     #$FE            col 0: 'P' (row 2)
        lbsr    kcol
        bita    #$04
        bne     k4d
        orb     #$40
k4d     lda     #$EF            col 4: 'T' (row 2), 'L' (row 1)
        lbsr    kcol
        bita    #$02
        bne     k4e
        com     lnew
k4e     bita    #$04
        bne     k5
        orb     #$80
k5      lda     #$FF
        sta     $FF02
        lda     lnew            L: a new press toggles the long handler
        clr     lnew
        tsta
        beq     kl1
        tst     lold
        bne     kl2
        com     longh
        lbsr    show
kl2     lda     #1
        bra     kl3
kl1     clra
kl3     sta     lold
        lda     kold            new = now and not old
        coma
        stb     kold
        pshs    b
        anda    ,s+
        beq     k_x
        bita    #$10
        beq     k6
        com     split
k6      bita    #$20
        beq     k6b
        com     churn
k6b     bita    #$80
        beq     k6e
        com     tmode
        pshs    a
        lbsr    setsnd
        puls    a
k6e     bita    #$40
        beq     k6c
        pshs    a
        com     pirq
        lda     #$34            the PIA's field-sync IRQ off, or on
        tst     pirq
        beq     k6d
        inca
k6d     sta     $FF03
        lda     $FF02           (its flag off)
        puls    a
k6c     anda    #$0F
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

* setsnd: the timer for the mode (0 off; 1, 2: value 1; 3: value 4);
* with T, VBORD restarts it (timer and VBORD on FIRQ, no HBORD)
setsnd  orcc    #$40
        tst     tmode
        beq     ss_n
        lda     #$28
        sta     $FF93
        lda     #$80
        sta     $FF20
        andcc   #$BF
        rts
ss_n    lda     #$18            the timer's FIRQ off
        sta     $FF93
        lda     #$80
        sta     $FF20
        ldb     mode
        beq     ss_x
        ldx     #tval
        ldb     b,x
        stb     $FF95
        clr     $FF94           (this starts it)
        lda     #$38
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
        lbsr    puts
        ldx     #m_on
        tst     churn
        bne     sh2
        ldx     #m_off
sh2     ldu     #TXT+4*160+2*44
        lbsr    puts
        ldx     #p_on
        tst     pirq
        bne     sh3
        ldx     #p_off
sh3     ldu     #TXT+4*160+2*58
        lbsr    puts
        ldx     #t_on
        tst     tmode
        bne     sh4
        ldx     #t_off
sh4     ldu     #TXT+5*160
        lbsr    puts
        ldx     #l_on
        tst     longh
        bne     sh5
        ldx     #l_off
sh5     ldu     #TXT+5*160+2*44
        lbra    puts

* IrqH: the PIA's field-sync IRQ: acknowledged, as a game's would be
IrqH    lda     $FF02
        rti

* FirqH: every FIRQ: $FF93 read once, then each flag in it handled
FirqH   pshs    d
        lda     $FF93           (acknowledges all)
        sta     fflg
        tst     tmode           T: the timer-timed split
        lbne    FirqT
        bita    #$10            HBORD first: a line; the split's? (one
        beq     fh1             held up with VBORD is the old frame's)
        dec     lcnt
        bne     fh1
        tst     split
        beq     fh1
fhw     lda     $FF93           the next HBORD (polled: its write lands
        bita    #$10            in the border, as it should)
        beq     fhw
        ldd     #$0035          text, 80 columns, attributes, LPR 1
        std     $FF98
        ldb     #4              a moment later: 8 lines a row
fhd     decb
        bne     fhd
        lda     #$03
        sta     $FF98
fh1     lda     fflg            VBORD: graphics for the next frame, and
        bita    #$08            the count to the split
        beq     fh2
        ldd     #$803E
        std     $FF98
        ldb     #SPLITC
        stb     lcnt
        inc     vflag
fh2     lda     fflg            the timer: a sound tick
        bita    #$20
        beq     fh_x
* the timer's tick: a square wave to the DAC (toggles each tick); in
* mode 2 an MMU write each tick, as a sample player does
        lda     mode
fh3
        cmpa    #2
        bne     fq1
        lda     #$3A            another page at $2000 a moment
        sta     $FFA1
        lda     $2000
        lda     #$39            and the usual one back
        sta     $FFA1
fq1     tst     longh           L: about 60 cycles more (a tick of
        beq     fq2             about 100, as the game's sample player)
        lda     #12
fqd     deca
        bne     fqd
fq2     lda     lvl
        eora    #$40
        sta     lvl
        sta     $FF20
fh_x    puls    d
        rti

* FirqT: T on. VBORD: graphics; the timer restarted (no sound: one
* count to the split's tick; sound: a first tick 4 lines on, then every
* period). A tick: the split's (HBORDs polled for the lines left, then
* the text mode), and with sound a DAC level
FirqT   lda     fflg
        bita    #$08
        beq     ft1
        ldd     #$803E          graphics for the next frame
        std     $FF98
        inc     vflag
        ldx     #trs1           the restart for this mode: first count,
        ldb     mode            the period, ticks to the split's, HBORDs
        lslb                    after it
        lslb
        abx
        ldb     ,x
        stb     $FF95
        clr     $FF94           (this starts it)
        ldb     1,x
        stb     $FF95
        ldd     2,x
        sta     tcnt
        stb     trem
        lda     $FF93           (a tick before the restart: dropped)
        puls    d
        rti
ft1     bita    #$20            a tick?
        beq     ft_x
        dec     tcnt
        bne     ft2
        tst     split
        beq     ft2
        lda     #$38            the split's: HBORD flags on, and polled
        sta     $FF93
        lda     $FF93
        ldb     trem
        incb
ftw     lda     $FF93
        bita    #$10
        beq     ftw
        decb
        bne     ftw
        ldd     #$0035          text, 80 columns, attributes, LPR 1
        std     $FF98
        ldb     #4              a moment later: 8 lines a row
ftd     decb
        bne     ftd
        lda     #$03
        sta     $FF98
        lda     #$28            HBORD off again
        sta     $FF93
        lda     $FF93
ft2     lda     mode            the sound's level
        lbne    fh3
ft_x    puls    d
        rti
* per mode: first count, period (values), ticks to the split's, lines
* after it (GIME87: a count of n is n+1 lines)
trs1    fcb     189,$FF,1,0     0: no sound, one long count
        fcb     3,1,94,0        1: every 2 lines
        fcb     3,1,94,0        2: the same (with the MMU write)
        fcb     3,4,38,1        3: every 5 lines
tmode   fcb     0
longh   fcb     0
lnew    fcb     0
lold    fcb     0
tcnt    fcb     0
trem    fcb     0
lvl     fcb     $60
fflg    fcb     0
lcnt    fcb     0
vflag   fcb     0
mode    fcb     0
split   fcb     $FF
kold    fcb     0
churn   fcb     0
pirq    fcb     0
pal     fcb     $00,$24,$12,$36,$09,$2D,$1B,$3F
        fcb     $00,$24,$12,$36,$09,$2D,$1B,$3F
msg0    fcc     "SPLITSND 5 - split screen + sound test (one FIRQ: VBORD, HBORD, timer)"
        fcb     0
msg1    fcc     "Keys: 0 sound off  1 every ~2 lines  2 same + MMU write  3 every ~5 lines"
        fcb     0
msg2    fcc     "      S split  M MMU churn  P PIA IRQ  T timer split  L long handler"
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
m_on    fcc     "MMU churn: on "
        fcb     0
m_off   fcc     "MMU churn: off"
        fcb     0
p_on    fcc     "PIA IRQ: on "
        fcb     0
p_off   fcc     "PIA IRQ: off"
        fcb     0
t_on    fcc     "Timer split (T): on  - the game's method"
        fcb     0
t_off   fcc     "Timer split (T): off - HBORD count       "
        fcb     0
l_on    fcc     "Long handler (L): on "
        fcb     0
l_off   fcc     "Long handler (L): off"
        fcb     0
        end     start
