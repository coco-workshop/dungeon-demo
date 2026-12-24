* SPLITG: a standalone CoCo 3 test (not part of the game) that runs the
* game's own split-screen and sound-timer code (gamecode.inc, copied
* verbatim from Dungeon Escape's LOW3 and SplitIni/PtabMk) over colour
* bars and an 80-column text area, with a tone player shaped like the
* game's sample player (FirqP). A sound of about 0.8 s starts every 1.25 s
* (through SndQ, at VBORD), as the game's idle build plays its samples.
* Keys: 0 no sounds; 1 a tick every 2 lines; 2 the same plus an MMU write
* each tick (as FirqP maps the sample page); 3 every 5 lines; 4 every 3
* lines; S split on/off; M MMU churn in the main loop; P PIA field-sync
* IRQ; C continuous: each sound lasts about 7.5 s (a start and a stop
* 6 times less often); D the candidate fix: after VBORD restarts the
* timer, $FF93 read once more (an old tick that slipped in, dropped).
* 6809 mode, 1.79 MHz. Licence: GPL-3.0-or-later

SPLIT   equ     128             (as the game)
TROWS   equ     9
TOFF    equ     62
GFXSPL  equ     $803E
GFXFUL  equ     $807E
TXTM    equ     $0035
TXTLPR  equ     $03
fsv     equ     $60             direct page (DP 0): FIRQ's saved D
TXT     equ     $9000           text rows ($65000) at $9000

        org     $0E00
start   orcc    #$50
        lds     #$0E00
        clra
        tfr     a,dp
        sta     $FFD9
        sta     $FFDF
        lda     #$7E            FIRQ -> FirqN (the game's start)
        sta     $FEF4
        ldd     #FirqN
        std     $FEF5
        lda     #$7E            IRQ -> IrqH
        sta     $FEF7
        ldd     #IrqH
        std     $FEF8
        lda     #$5C
        sta     $FF90
        clr     $FF91           timer on the line clock
        clr     $FF92
        clr     $FF93
        lda     #$34
        sta     $FF01
        sta     $FF03
        lda     #$3C
        sta     $FF23
        lda     #$80
        sta     $FF20
        ldx     #pal
        ldu     #$FFB0
pl      lda     ,x+
        sta     ,u+
        cmpu    #$FFC0
        blo     pl
        ldd     #GFXFUL
        std     $FF98
        clr     $FF9A
        clr     $FF9C
        ldd     #$C000
        std     $FF9D
        clr     $FF9F
        ldd     #$3031
        std     $FFA2
        ldd     #$3233
        std     $FFA4
        ldx     #$4000          8 colour bars, 128 lines
gline   clra
gbar    ldb     #20
gbyte   sta     ,x+
        decb
        bne     gbyte
        adda    #$11
        cmpa    #$88
        bne     gbar
        cmpx    #TXT
        blo     gline
        ldx     #TXT
        ldd     #$2038
tclr    std     ,x++
        cmpx    #TXT+9*160
        blo     tclr
        ldx     #msg0
        ldu     #TXT
        lbsr    puts
        ldx     #msg1
        ldu     #TXT+2*160
        lbsr    puts
        ldx     #msg2
        ldu     #TXT+3*160
        lbsr    puts
        ldx     #msg3
        ldu     #TXT+7*160
        lbsr    puts
        jsr     SplitIni        (the game's: frame lines, timer type)
        lbsr    show
        andcc   #$AF
        jsr     SplitOn

main    tst     churn
        bne     mchurn
        fcb     $13             SYNC
        bra     mchk
mchurn  lda     #$36
        sta     $FFA6
        lda     #$3E
        sta     $FFA6
mchk    lda     vbcnt           a new frame?
        cmpa    mvb
        beq     main
        sta     mvb
        lbsr    keys
        tst     cont            C: the next only when this one ends
        beq     mn75
        tst     per
        bne     main
        ldd     sndq
        bne     main
        bra     mn1
mn75    inc     fcnt75          a sound every 75 frames
        lda     fcnt75
        cmpa    #75
        blo     main
mn1
        clr     fcnt75
        ldb     mode
        beq     main
        lbsr    PlayT
        bra     main

* PlayT: a tone through the game's SndQ, as PcmPlay starts a sample
PlayT   jsr     SndStop
        ldx     #plen
        tst     cont
        beq     pt1
        ldx     #plenc
pt1     lslb
        ldd     b,x
        std     tcnt
        ldx     #pper
        ldb     mode
        lda     b,x
        ldx     #FirqP
        ldy     #FirqPT
        jmp     SndQ
pper    fcb     0,2,2,5,3
plen    fdb     0,6000,6000,2400,4000
plenc   fdb     0,59000,59000,23600,39300

* FirqP: shaped as the game's sample player: the timer alone, else
* FqSlow; the split's event count; then one level to the DAC (with an
* MMU write each tick in mode 2); its end by SndEnd
FirqP   std     <fsv
        lda     $FF93
        anda    #$3F
        cmpa    #$20
        lbne    FqSlow
FirqPT  dec     scnt
        bne     fp_go
        ldd     splv
        std     $FEF5
fp_go   lda     mode
        cmpa    #2
        bne     fp_1
        lda     #$3A
        sta     $FFA1
        lda     $2000
        lda     #$39
        sta     $FFA1
fp_1    lda     lvl
        eora    #$40
        sta     lvl
        sta     $FF20
        ldd     tcnt
        subd    #1
        std     tcnt
        beq     fp_end
        ldd     <fsv
        rti
fp_end  lda     #$80
        sta     $FF20
        jmp     SndEnd

IrqH    lda     $FF02
        rti

puts    lda     ,x+
        beq     pu_x
        sta     ,u++
        bra     puts
pu_x    rts

* keys: 0-4 the mode, S split, M churn, P PIA IRQ (new presses only)
keys    clrb
        lda     #$FE            col 0: '0' (row 4), 'P' (row 2)
        lbsr    kcol
        bita    #$10
        bne     k0
        orb     #$01
k0      bita    #$04
        bne     k1
        orb     #$40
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
k3      lda     #$F7            col 3: '3' (row 4), 'S' (row 2)
        lbsr    kcol
        bita    #$10
        bne     k3b
        orb     #$08
k3b     bita    #$04
        bne     k3c
        orb     #$10
k3c     bita    #$01            'C' (row 0)
        bne     k4
        pshs    d
        lda     cnew
        bne     k3d
        com     cont
        lbsr    show
k3d     lda     #1
        sta     cnew
        puls    d
        bra     k4x
k4      clr     cnew
k4x
        lda     #$EF            col 4: '4' (row 4), 'D' (row 0)
        lbsr    kcol
        bita    #$01
        bne     k4d
        pshs    d
        lda     dnew
        bne     k4c
        com     fixd
        lbsr    show
k4c     lda     #1
        sta     dnew
        puls    d
        bra     k4e
k4d     clr     dnew
k4e     bita    #$10
        bne     k5
        orb     #$80
k5      lda     #$DF            col 5: 'M' (row 1)
        lbsr    kcol
        bita    #$02
        bne     k6
        orb     #$20
k6      lda     #$FF
        sta     $FF02
        lda     kold
        coma
        stb     kold
        pshs    b
        anda    ,s+
        beq     k_x
        bita    #$10
        beq     k7
        pshs    a
        com     split
        beq     k7a
        jsr     SplitOn
        bra     k7b
k7a     jsr     SplitOff
k7b     puls    a
k7      bita    #$20
        beq     k8
        com     churn
k8      bita    #$40
        beq     k9
        pshs    a
        com     pirq
        lda     #$34
        tst     pirq
        beq     k8a
        inca
k8a     sta     $FF03
        lda     $FF02
        puls    a
k9      clrb
        bita    #$01
        bne     km
        incb
        bita    #$02
        bne     km
        incb
        bita    #$04
        bne     km
        incb
        bita    #$08
        bne     km
        incb
        bita    #$80
        beq     k_sh
km      stb     mode
        jsr     SndStop
        clr     fcnt75
k_sh    bsr     show
k_x     rts
kcol    sta     $FF02
        lda     $FF00
        rts

* show: the settings on text row 4, the measured frame lines and timer
* type on row 5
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
sh1     ldu     #TXT+4*160+2*26
        lbsr    puts
        ldx     #m_on
        tst     churn
        bne     sh2
        ldx     #m_off
sh2     ldu     #TXT+4*160+2*40
        lbsr    puts
        ldx     #p_on
        tst     pirq
        bne     sh3
        ldx     #p_off
sh3     ldu     #TXT+4*160+2*58
        lbsr    puts
        ldx     #c_on
        tst     cont
        bne     sh4
        ldx     #c_off
sh4     ldu     #TXT+6*160
        lbsr    puts
        ldx     #d_on
        tst     fixd
        bne     sh5
        ldx     #d_off
sh5     ldu     #TXT+6*160+2*46
        lbsr    puts
        ldx     #f_txt
        ldu     #TXT+5*160
        lbsr    puts
        lda     frl             (3 hex digits)
        anda    #$0F
        bsr     hexd
        lda     frl+1
        bsr     hex2
        ldx     #c_txt
        ldu     #TXT+5*160+2*20
        lbsr    puts
        lda     cald
hex2    pshs    a
        lsra
        lsra
        lsra
        lsra
        bsr     hexd
        puls    a
        anda    #$0F
hexd    adda    #'0
        cmpa    #'9
        bls     hx1
        adda    #7
hx1     sta     ,u++
        rts

lvl     fcb     $60
mode    fcb     0
split   fcb     $FF
churn   fcb     0
pirq    fcb     0
kold    fcb     0
mvb     fcb     0
fcnt75  fcb     0
cont    fcb     0
fixd    fcb     0
dnew    fcb     0
cnew    fcb     0
tcnt    fdb     0
pal     fcb     $00,$24,$12,$36,$09,$2D,$1B,$3F
        fcb     $00,$24,$12,$36,$09,$2D,$1B,$3F
msg0    fcc     "SPLITG - the game's split + sound timer code, verbatim, over bars"
        fcb     0
msg1    fcc     "Keys: 0 no sounds  1 tick/2 lines  2 same + MMU write  3 /5 lines  4 /3 lines"
        fcb     0
msg2    fcc     "      S split  M MMU churn  P PIA IRQ  C continuous  D fix"
        fcb     0
msg3    fcc     "Watch for whole frames of text, or the text rows shifting."
        fcb     0
mtxt    fcc     "Mode 0: no sounds      "
        fcb     0
        fcc     "Mode 1: tick / 2 lines "
        fcb     0
        fcc     "Mode 2: /2 lines + MMU "
        fcb     0
        fcc     "Mode 3: tick / 5 lines "
        fcb     0
        fcc     "Mode 4: tick / 3 lines "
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
f_txt   fcc     "Frame lines: $"
        fcb     0
c_txt   fcc     "Timer type (cald): "
        fcb     0
c_on    fcc     "Continuous (C): on  - a sound every ~7.5 s "
        fcb     0
c_off   fcc     "Continuous (C): off - a sound every 1.25 s"
        fcb     0
d_on    fcc     "Fix (D): ON "
        fcb     0
d_off   fcc     "Fix (D): off"
        fcb     0

* --- the game's code and variables, verbatim -----------------------
        include gamecode.inc

sndvec  fdb     FirqN
sndv    fdb     FirqNT
sndq    fdb     0
sndqt   fdb     0
sndqp   fcb     0
sqrn    fcb     0
sqrl    fcb     0
per     fcb     0
frq     fcb     0
frr     fcb     0
frl     fdb     263
scnt    fcb     0
sm      fcb     0
spon    fcb     0
splv    fdb     FirqZ
vmode   fdb     GFXFUL
rstn    fcb     0
rstl    fcb     0
cald    fcb     0
adj     fcb     0
dadj    fcb     0
ptab    rmb     16
vbcnt   fcb     0
fzt     fcb     0
        end     start
