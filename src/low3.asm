********************************************************************
* LOW3: the split screen, resident at $0800 (copied there at start
* from here, the one-shot area; its start-up and test code is in the
* view work page, see far6img).
*
* The screen: graphics lines 0 to SPLIT-1, then TROWS text rows of
* 80 columns down to line 199. The GIME reads the screen start once a
* frame, so each screen's text rows follow its graphics lines in
* memory ($65000 for A, $7B000 for B). At VBORD the graphics mode goes
* back in; on the line before the split a timer FIRQ (FirqS) waits for
* that line's HBORD and writes the text mode in the border, as in
* split-demo v0.1.1: 1 line a row, then mid-line 8 lines a row. (40
* columns were tried: on a GIME87 any width change near the split
* either moved the text or spoilt its first line; test/split40 on the
* split40-test branch.)
*
* The timer runs on the line clock and times the sound as well: a
* sound's FIRQ comes every per lines (PSYN for the synthesizer, 2 or 3
* for samples), free-running, so the samples stay evenly spaced. The
* split falls on the sound's event at or before its line (scnt events
* on), and FirqS waits the sm lines left with SYNC on HBORD. With no
* sound the timer is restarted at each VBORD with the split's line.
* A sound starts or stops being timed only at a VBORD (SndQ, SndEnd).
********************************************************************
low3img
        phase   LOW3
* FqSlow: from a sound FIRQ, A = the FIRQ flags (not the timer
* alone). D is saved in fsv.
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
        ldb     $FF93           a tick of the old count that came after
*                               $FF93 was read (above, at the FIRQ's
*                               start) but before this restart: dropped.
*                               Kept, it was taken for the new count's
*                               first (the split a tick early all
*                               through a sound) or, after a sound,
*                               went straight to FirqS: the split at
*                               this VBORD, and the next frame all text.
*                               On a real GIME87 the timer's ticks come
*                               late enough in a line to land there.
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
*                               fold into a second (its sample is lost)
        bra     fz_bk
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

* Far6: run the routine at X in the view work page (there at $C000
* for it, see far6img); A and B in and out. Slot 6 goes back as
* MapBack has it (the MMU isn't read back: see TxPgs)
Far34   pshs    d               the same for the level generator, in
        lda     #FARPG          page $34 (see far34img)
        bra     f6_go
Far6    pshs    d
        lda     #DATAPG2
f6_go   sta     $FFA6
        ldd     ,s
        jsr     ,x
        std     ,s
        ldx     #scrpg
        lda     back
        lda     a,x
        adda    #3
        sta     $FFA6
        puls    d,pc
* KaStair: SPACE with nothing ahead to fight (k_attack): on the
* stairs, take them, unless a monster in your square blocks the way;
* anywhere else, back (here for room in main: LOW3 stays)
KaStair lda     posx
        ldb     posy
        jsr     GetObj
        cmpa    #O_STAIR
        bne     kt_x
        ldx     #foeo
        clrb
kt_f    tst     b,x
        bne     kt_b
        incb
        cmpb    #4
        blo     kt_f
        leas    2,s             (not back: down the stairs)
        jmp     k_stair
kt_b    leas    2,s             (nor here: "... blocks your way!")
        jmp     km_blk
kt_x    rts
m_stdn  fcc     "Stairs! SPACE takes them."
        fcb     0
low3top
        dephase
low3end

* The font (ASCII $20-$5F), in the one-shot area too: it is split
* into FONT2 at start-up.
* --- font begin (generated by tools/genfont.py) ---
* the GIME's text shapes in 6-pixel cells: 8 rows a character, leftmost pixel in bit 7
font
        fcb     $00,$00,$00,$00,$00,$00,$00,$00   ' '
        fcb     $20,$20,$20,$20,$20,$00,$20,$00   '!'
        fcb     $50,$50,$50,$00,$00,$00,$00,$00   '"'
        fcb     $50,$50,$F8,$50,$F8,$50,$50,$00   '#'
        fcb     $20,$78,$A0,$70,$28,$F0,$20,$00   '$'
        fcb     $C0,$C8,$10,$20,$40,$98,$18,$00   '%'
        fcb     $40,$A0,$A0,$40,$A8,$90,$68,$00   '&'
        fcb     $20,$20,$40,$00,$00,$00,$00,$00   "'"
        fcb     $10,$20,$40,$40,$40,$20,$10,$00   '('
        fcb     $40,$20,$10,$10,$10,$20,$40,$00   ')'
        fcb     $00,$20,$A8,$70,$70,$A8,$20,$00   '*'
        fcb     $00,$20,$20,$F8,$20,$20,$00,$00   '+'
        fcb     $00,$00,$00,$00,$00,$20,$20,$40   ','
        fcb     $00,$00,$00,$F8,$00,$00,$00,$00   '-'
        fcb     $00,$00,$00,$00,$00,$00,$20,$00   '.'
        fcb     $00,$08,$10,$20,$40,$80,$00,$00   '/'
        fcb     $70,$88,$98,$A8,$C8,$88,$70,$00   '0'
        fcb     $20,$60,$20,$20,$20,$20,$70,$00   '1'
        fcb     $70,$88,$08,$70,$80,$80,$F8,$00   '2'
        fcb     $70,$88,$08,$10,$08,$88,$70,$00   '3'
        fcb     $10,$30,$50,$90,$F8,$10,$10,$00   '4'
        fcb     $F8,$80,$F0,$08,$08,$88,$70,$00   '5'
        fcb     $70,$80,$80,$F0,$88,$88,$70,$00   '6'
        fcb     $F8,$08,$10,$20,$40,$80,$80,$00   '7'
        fcb     $70,$88,$88,$70,$88,$88,$70,$00   '8'
        fcb     $70,$88,$88,$70,$08,$08,$70,$00   '9'
        fcb     $00,$00,$20,$00,$00,$20,$00,$00   ':'
        fcb     $00,$00,$20,$00,$00,$20,$20,$40   ';'
        fcb     $10,$20,$40,$80,$40,$20,$10,$00   '<'
        fcb     $00,$00,$F8,$00,$F8,$00,$00,$00   '='
        fcb     $40,$20,$10,$08,$10,$20,$40,$00   '>'
        fcb     $70,$88,$08,$10,$20,$00,$20,$00   '?'
        fcb     $70,$88,$08,$68,$98,$98,$70,$00   '@'
        fcb     $20,$50,$88,$88,$F8,$88,$88,$00   'A'
        fcb     $F0,$48,$48,$70,$48,$48,$F0,$00   'B'
        fcb     $70,$88,$80,$80,$80,$88,$70,$00   'C'
        fcb     $F0,$48,$48,$48,$48,$48,$F0,$00   'D'
        fcb     $F8,$80,$80,$E0,$80,$80,$F8,$00   'E'
        fcb     $F8,$80,$80,$E0,$80,$80,$80,$00   'F'
        fcb     $70,$88,$80,$80,$98,$88,$70,$00   'G'
        fcb     $88,$88,$88,$F8,$88,$88,$88,$00   'H'
        fcb     $70,$20,$20,$20,$20,$20,$70,$00   'I'
        fcb     $08,$08,$08,$08,$08,$88,$70,$00   'J'
        fcb     $88,$90,$A0,$C0,$A0,$90,$88,$00   'K'
        fcb     $80,$80,$80,$80,$80,$80,$F8,$00   'L'
        fcb     $88,$D8,$A8,$A8,$88,$88,$88,$00   'M'
        fcb     $88,$88,$C8,$A8,$98,$88,$88,$00   'N'
        fcb     $70,$88,$88,$88,$88,$88,$70,$00   'O'
        fcb     $F0,$88,$88,$F0,$80,$80,$80,$00   'P'
        fcb     $70,$88,$88,$88,$A8,$90,$68,$00   'Q'
        fcb     $F0,$88,$88,$F0,$A0,$90,$88,$00   'R'
        fcb     $70,$88,$80,$70,$08,$88,$70,$00   'S'
        fcb     $F8,$20,$20,$20,$20,$20,$20,$00   'T'
        fcb     $88,$88,$88,$88,$88,$88,$70,$00   'U'
        fcb     $88,$88,$88,$50,$50,$20,$20,$00   'V'
        fcb     $88,$88,$88,$88,$A8,$D8,$88,$00   'W'
        fcb     $88,$88,$50,$20,$50,$88,$88,$00   'X'
        fcb     $88,$88,$50,$20,$20,$20,$20,$00   'Y'
        fcb     $F8,$08,$10,$20,$40,$80,$F8,$00   'Z'
        fcb     $70,$40,$40,$40,$40,$40,$70,$00   '['
        fcb     $00,$80,$40,$20,$10,$08,$00,$00   '\\'
        fcb     $70,$10,$10,$10,$10,$10,$70,$00   ']'
        fcb     $20,$70,$A8,$20,$20,$20,$20,$00   '^'
        fcb     $00,$20,$40,$F8,$40,$20,$00,$00   '_'
* --- font end ---
* the floor grids' segments, for GridGen at start-up (one-shot)
* --- view3d grids begin (generated by tools/gen3d.py) ---
* generated by tools/gen3d.py -- do not edit
* band, the two squares, x0,y0,x1,y1
gsstand
        fcb     2,2,254,2,255,0,84,14,81
        fcb     0,0,255,0,0,0,127,32,106
        fcb     1,1,255,1,0,32,106,58,89
        fcb     2,2,255,2,0,58,89,69,81
        fcb     0,0,255,1,255,0,106,32,106
        fcb     0,0,0,1,0,32,106,160,106
        fcb     0,0,0,0,1,160,106,191,126
        fcb     0,0,1,1,1,160,106,191,106
        fcb     1,1,0,1,1,134,89,160,106
        fcb     2,2,0,2,1,123,81,134,89
        fcb     1,1,255,2,255,0,89,58,89
        fcb     1,1,0,2,0,58,89,134,89
        fcb     1,1,1,2,1,134,89,191,89
        fcb     2,2,1,2,2,178,81,191,84
        fcb     $FF
* band, the two squares, x0,y0,x1,y1
gshalf
        fcb     2,3,254,3,255,0,84,24,79
        fcb     0,1,255,1,0,0,127,48,95
        fcb     1,2,255,2,0,48,95,64,84
        fcb     2,3,255,3,0,64,84,72,79
        fcb     0,1,0,1,1,144,95,191,126
        fcb     1,2,0,2,1,128,84,144,95
        fcb     2,3,0,3,1,120,79,128,84
        fcb     0,1,255,2,255,0,95,48,95
        fcb     0,1,0,2,0,48,95,144,95
        fcb     0,1,1,2,1,144,95,191,95
        fcb     2,3,1,3,2,168,79,191,84
        fcb     1,2,255,3,255,0,84,64,84
        fcb     1,2,0,3,0,64,84,128,84
        fcb     1,2,1,3,1,128,84,191,84
        fcb     $FF
* band, the two squares, x0,y0,x1,y1
gsdiag
        fcb     0,0,0,1,0,0,119,69,106
        fcb     1,0,0,1,0,69,106,96,100
        fcb     0,0,0,0,1,123,106,191,119
        fcb     1,0,0,0,1,96,100,123,106
        fcb     1,0,1,1,1,96,100,152,90
        fcb     1,1,0,1,1,40,90,96,100
        fcb     1,0,2,1,2,152,90,157,89
        fcb     2,0,2,1,2,157,89,183,84
        fcb     1,2,0,2,1,35,89,40,90
        fcb     2,2,0,2,1,9,84,35,89
        fcb     2,0,3,1,3,183,84,191,82
        fcb     2,3,0,3,1,0,82,9,84
        fcb     1,1,0,2,0,0,94,40,90
        fcb     1,0,1,0,2,152,90,191,94
        fcb     1,1,1,2,1,40,90,48,89
        fcb     2,1,1,2,1,48,89,96,84
        fcb     1,1,1,1,2,144,89,152,90
        fcb     2,1,1,1,2,96,84,144,89
        fcb     2,1,2,2,2,96,84,117,81
        fcb     2,2,1,2,2,75,81,96,84
        fcb     2,2,0,3,0,0,84,9,84
        fcb     2,0,2,0,3,183,84,191,84
        fcb     2,2,1,3,1,9,84,39,81
        fcb     2,1,2,1,3,153,81,183,84
        fcb     $FF
* --- view3d grids end ---
imgend

