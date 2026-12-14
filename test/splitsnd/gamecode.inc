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
        tst     fixd            TEST (D): a tick of the old count that
        beq     fs_nr           came after $FF93 was read above, but
        ldb     $FF93           before the restart: dropped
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
        bra     fz_bk           fold into a second (its sample is lost)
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

* SplitOn / SplitOff: the split on, or off (the 225-line screen,
* before the disk is used: no FIRQs then). Each waits for two VBORDs
* (interrupts on); SplitOn puts the 200 lines in first, so that the
* VBORD the split is timed from comes at line 200.
SplitOn pshs    d,x
        ldx     #GFXSPL
        stx     vmode
        bsr     Vbl2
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
        bsr     Vbl2
        puls    d,x,pc
Vbl2    lda     vbcnt
        adda    #2
vb_w    cmpa    vbcnt
        bne     vb_w
        rts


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
