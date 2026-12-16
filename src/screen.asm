********************************************************************
* DrawMap: the whole 24x24 map, top down, in the 3D view area.
* Each cell is 4 bytes x 5 rows (8x5 pixels): the map is the view's
* full width and its top 120 rows; Redraw then frames it. Seen walls
* are dark grey and floors light grey; what is on a floor, and you,
* are little pictures (tools/mapicons.py).
* Seen: A = x, B = y: mark that square seen in this view (SEEN =
* the stamp of the last view it was seen in; 0 = never)
Seen    cmpa    #MAPW
        bhs     se2_x
        cmpb    #MAPW
        bhs     se2_x
        pshs    x
        jsr     CellAddr
        lda     vframe
        sta     SEEN-MAP,x
        puls    x
se2_x   rts

* MapVis: A = object at cx,cy -> what the map may show there: nothing
* on a square never seen; a monster only if it was in your last
* view (else whatever it stands on, if seen)
MapVis  pshs    a
        lda     cx
        ldb     cy
        jsr     CellAddr
        puls    a
        tst     SEEN-MAP,x
        beq     mv_0
        cmpa    #O_MON
        blo     mv_x
        ldb     SEEN-MAP,x
        cmpb    vframe
        bne     mv_u
        pshs    a               seen now: a wraith only if it is a
        anda    #$0F            square from you
        cmpa    #WRAITH
        puls    a
        bne     mv_x
        ldb     cx
        subb    posx
        bpl     mv_1
        negb
mv_1    pshs    b
        ldb     cy
        subb    posy
        bpl     mv_2
        negb
mv_2    addb    ,s+
        cmpb    #1
        bls     mv_x
mv_u    lda     UNDER-MAP,x
        anda    #$0F            (a weapon's type above: UndPut)
mv_x    rts
mv_0    clra
        rts

********************************************************************
DrawMap lda     #DATAPG         the map is drawn by MapPg, in the
        sta     $FFA7           view data page (mapped at $E000; the
        jmp     MapPg           map is in rows 0-127, below it)



********************************************************************
* Page flipping. Two screens: A (pages $30-$33, shown at $60000)
* and B ($34-$37, $68000). "back" is the hidden one; MapBack puts it
* in the screen window at $6000, where everything is drawn.
* Present: at vertical blank show the back screen, then make the
* other one the back and replay the text journal onto it, so the
* panel stays the same on both screens (the log, in the text rows,
* is written into both at once: LogCh).
* The journal records every character printed (char, column, row,
* fg, bg) above the split and every status bar rectangle ($FE +
* x,y,w,h,colour) above it.
********************************************************************
* DkSay: while the disk is used (the split off, the shown screen's
* text rows blanked and its third page in slot 5), what is going on,
* as graphics text below the view (line 144 is in that page)
DKROW   equ     144
DKCOL   equ     (160-20*3)/2
DkSay   ldd     #DKCOL*256+DKROW
        std     tcol
        lda     #11
        clrb
        jsr     SetColors
        ldu     dkmsg
        jmp     PutStr
dkmsg   fdb     s_dsav          what DskOn says (SaveD, LoadD set it)
s_dsav  fcc     " SAVING YOUR GAME..."
        fcb     0
s_dlod  fcc     "LOADING YOUR GAME..."
        fcb     0

Present jsr     KeyPeek         (a key pressed while drawing)
        jsr     MapBack         the rule between the pictures and the
        ldx     #SCREEN+(SPLIT-1)*STRIDE    text: the last graphics
        ldd     #RULEC*256+RULEC    line, the whole width, whatever
pr_ru   std     ,x++            was drawn there (view, map, help)
        cmpx    #SCREEN+SPLIT*STRIDE
        blo     pr_ru
        jsr     WaitVBL
        lda     #$C0            show the back screen: A at $60000,
        tst     back            B at $76000
        beq     pr_1
        lda     #$EC
pr_1    sta     $FF9D
        lda     back            swap
        eora    #1
        sta     back
        jsr     MapBack
        ldx     jptr            replay the journal on the new back
        cmpx    #JBUF
        lbeq    pr_x
        inc     jrep
        ldu     #JBUF
pr_lp   cmpu    jptr
        beq     pr_end
        lda     ,u+
        cmpa    #$FD
        bne     pr_rc
        pshs    u               a panel icon
        ldu     ,u
        jsr     Blit
        puls    u
        leau    2,u
        bra     pr_lp
pr_rc   cmpa    #$FE
        bne     pr_ls
        ldd     ,u++            a status bar rectangle
        std     rx
        ldd     ,u++
        std     rw
        lda     ,u+
        sta     rc
        pshs    u
        jsr     FillRect
        puls    u
        bra     pr_lp
pr_ls   pshs    a               a character
        ldd     ,u++
        sta     tcol
        stb     trow
        ldd     ,u++
        cmpa    fg
        bne     pr_sc
        cmpb    bg
        beq     pr_pc
pr_sc   pshs    u
        jsr     SetColors
        puls    u
pr_pc   puls    a
        pshs    u
        jsr     PutChar
        puls    u
        bra     pr_lp
pr_end  clr     jrep
        ldx     #JBUF
        stx     jptr
pr_x    rts

MapBack lda     back            map the hidden screen at $6000
        bra     mp_0
MapFront
        lda     back            map the shown one
        eora    #1
mp_0    ldx     #scrpg          the screen's first 4 pages at $6000-
        lda     a,x             $DFFF (200 lines: the split's 128 and
        sta     $FFA3           the text rows need only 3, but at
        inca                    start a whole 200 are cleared); $E000:
        sta     $FFA4           the view data page. The 5th page of
        inca                    each screen ($34, $3F up to the
        sta     $FFA5           constant page at $7FE00) is never
        inca                    mapped, drawn or shown: free
        sta     $FFA6
        lda     #DATAPG
        sta     $FFA7
        rts
scrpg   fcb     $30,$3B         first page of screen A, screen B

* WaitVBL: wait for the start of vertical blank
WaitVBL clr     vflag           VIrq sets it (or, with IRQs off,
bl_vbl  tst     vflag           at start, the PIA's flag)
        bne     bl_x
        lda     $FF03
        bpl     bl_vbl
        lda     $FF02
bl_x    rts

* FillRect target: the (hidden) screen; the view is drawn straight
* into it now that the screens are flipped
ToScreen
ToBuffer
        ldd     #SCREEN
        std     fbase
        lda     #STRIDE
        sta     fstride
        rts

* Skirt: after a FillRect, blacken the top and bottom rows of that
* rectangle (where a wall meets the ceiling and the floor).
* Ends: the same in colour rc.
Skirt   clr     rc
Ends    lda     ry
        adda    rh
        deca
        pshs    a               bottom row
        lda     #1
        sta     rh
        jsr     FillRect        top row
        puls    a
        sta     ry
        jmp     FillRect        bottom row

* VDash: dashed vertical line at rx from ry, rh rows long, colour rc
* (2 rows on, 2 rows off). Leaves rh = 2.
VDash   lda     ry
        adda    rh
        sta     vend            first row past the end
        lda     #2
        sta     rh
vd_lp   lda     ry
        adda    #2
        cmpa    vend
        bhi     vd_done         no room for another dash
        jsr     FillRect
        lda     ry
        adda    #4
        sta     ry
        cmpa    vend
        blo     vd_lp
vd_done rts

* HDash: dotted horizontal line at row ry, columns rx..rx+rw-1: a
* dark grey pixel (left half of the byte) in every even byte column,
* so one pixel in 4. Keeps rx, rw.
HDash   lda     ry
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     rx
        abx
        lda     rx
        sta     hx
        adda    rw
        sta     hend
hd_lp   lda     hx
        bita    #1
        bne     hd_nx
        lda     ,x
        anda    #$0F
        ora     #$50
        sta     ,x
hd_nx   leax    1,x
        inc     hx
        lda     hx
        cmpa    hend
        blo     hd_lp
        rts

* HEdges: dotted top and bottom edges of rectangle rx,ry,rw,rh
HEdges  lda     ry
        adda    rh
        deca
        sta     sbot
        lda     rw
        sta     swid
        jsr     HDash           top edge
        lda     sbot
        sta     ry
        lda     swid
        sta     rw
        jmp     HDash           bottom edge

********************************************************************
* FillRect: fill rx,ry (byte column, row), rw bytes x rh rows with
* the colour byte rc (colour n is n*$11), on the current target
* (fbase/fstride, see ToScreen/ToBuffer). rw and rh must be >= 1.
* Stores two bytes at a time.
********************************************************************
FillRect
        tst     jfill           status bar graphics are journaled
        beq     fr_go           so both screens get them
        tst     jrep            (not below the split: hidden for now)
        bne     fr_go
        lda     ry
        cmpa    #SPLIT
        bhs     fr_go
        ldx     jptr            (room for the whole entry: the journal
        cmpx    #JEND-6         ends where LOW2's code starts)
        bhi     fr_go
        lda     #$FE
        sta     ,x+
        ldd     rx
        std     ,x++
        ldd     rw
        std     ,x++
        lda     rc
        sta     ,x+
        stx     jptr
fr_go   lda     ry
        ldb     fstride
        mul                     D = row * stride
        addd    fbase
        tfr     d,x
        ldb     rx
        abx
        lda     rh
        sta     rcount
        lda     rw              one byte wide (wall columns)
        cmpa    #1
        bne     fr_wide
        lda     rc
        ldb     fstride
        cmpb    #STRIDE
        beq     fr_v96          on the screen: unrolled
fr_v    sta     ,x
        abx
        dec     rcount
        bne     fr_v
        rts
fr_wide cmpa    #12             12 or more: stack-blast
        lbhs    fr_fast
        ldb     fstride         2-11 on the screen: a PSHU kernel
        cmpb    #STRIDE         for that width, row by row
        lbeq    fr_mid
        bra     fr_row
fr_row  pshs    x
        lda     rw
        lsra                    A = words, carry = odd byte
        sta     wcount
        lda     rc              (loads leave carry alone)
        ldb     rc
        bcc     fr_w
        stb     ,x+             odd byte first
fr_w    tst     wcount
        beq     fr_next
fr_wl   std     ,x++
        dec     wcount
        bne     fr_wl
fr_next puls    x
        ldb     fstride
        abx                     on to the next row
        dec     rcount
        bne     fr_row
        rts

* --- column in the view buffer: 16 rows per pass, unrolled ---------
* vtab[r] enters the store sequence so exactly r rows are written.
fr_v96  pshs    u
vb_lp   ldb     rcount
        cmpb    #16
        blo     vb_rem
        jsr     v16             16 rows (A = colour)
        leax    16*STRIDE,x
        ldb     rcount
        subb    #16
        stb     rcount
        bne     vb_lp
        puls    u,pc
vb_rem  lslb
        ldu     #vtab
        ldu     b,u
        jsr     ,u
        puls    u,pc
v16     sta     15*STRIDE,x
v15     sta     14*STRIDE,x
v14     sta     13*STRIDE,x
v13     sta     12*STRIDE,x
v12     sta     11*STRIDE,x
v11     sta     10*STRIDE,x
v10     sta     9*STRIDE,x
v9      sta     8*STRIDE,x
v8      sta     7*STRIDE,x
v7      sta     6*STRIDE,x
v6      sta     5*STRIDE,x
v5      sta     4*STRIDE,x
v4      sta     3*STRIDE,x
v3      sta     2*STRIDE,x
v2      sta     STRIDE,x
v1      sta     ,x
v0      rts
vtab    fdb     v0,v1,v2,v3,v4,v5,v6,v7
        fdb     v8,v9,v10,v11,v12,v13,v14,v15


* --- 2-11 bytes wide on the screen: per row, PSHU the width from
* the row's end, then step U on to the next row's end ---------------
fr_mid  tst     rh              (no rows: nothing)
        beq     fm_x
        pshs    u
        ldb     rw
        leau    b,x             U = end of the first row
        lda     rh
        sta     rcount
        ldx     #kwtab-4        kernel for this width
        lslb
        ldx     b,x
        pshs    x               "jump" by RTS, with D = X = Y = colour
        lda     rc
        tfr     a,b
        tfr     d,x
        tfr     d,y
        rts
fm_x    rts
kwtab   fdb     kw2,kw3,kw4,kw5,kw6,kw7,kw8,kw9,kw10,kw11
kw2     pshu    d
        leau    STRIDE+2,u
        dec     rcount
        bne     kw2
        puls    u,pc
kw3     pshu    d
        sta     -1,u
        leau    -1,u
        leau    STRIDE+3,u
        dec     rcount
        bne     kw3
        puls    u,pc
kw4     pshu    d,x
        leau    STRIDE+4,u
        dec     rcount
        bne     kw4
        puls    u,pc
kw5     pshu    d,x
        sta     -1,u
        leau    -1,u
        leau    STRIDE+5,u
        dec     rcount
        bne     kw5
        puls    u,pc
kw6     pshu    d,x,y
        leau    STRIDE+6,u
        dec     rcount
        bne     kw6
        puls    u,pc
kw7     pshu    d,x,y
        sta     -1,u
        leau    -1,u
        leau    STRIDE+7,u
        dec     rcount
        bne     kw7
        puls    u,pc
kw8     pshu    d,x,y
        pshu    d
        leau    STRIDE+8,u
        dec     rcount
        bne     kw8
        puls    u,pc
kw9     pshu    d,x,y
        pshu    d
        sta     -1,u
        leau    -1,u
        leau    STRIDE+9,u
        dec     rcount
        bne     kw9
        puls    u,pc
kw10    pshu    d,x,y
        pshu    d,x
        leau    STRIDE+10,u
        dec     rcount
        bne     kw10
        puls    u,pc
kw11    pshu    d,x,y
        pshu    d,x
        sta     -1,u
        leau    -1,u
        leau    STRIDE+11,u
        dec     rcount
        bne     kw11
        puls    u,pc

* --- wide rows: PSHU 6 bytes at a time ------------------------------
* Per row: the rw mod 6 odd bytes at the start, then U = row end and
* a jump into an unrolled run of PSHU D,X,Y for the rest.
fr_fast pshs    u
        lda     rw              B = rw / 6, A = rw mod 6
        clrb
ff_div  cmpa    #6
        blo     ff_d1
        suba    #6
        incb
        bra     ff_div
ff_d1   ldy     #remreg         the odd bytes: one PSHU at the end of
        lda     a,y             each row (patched into the code below,
        sta     fr_rop+1        which is in RAM, as are the row step
        lslb                    and the entry)
        negb
        ldu     #pu_end
        leau    b,u
        stu     fr_jmp+1
        ldb     rw
        clra
        addd    #STRIDE
        std     fr_lea+2
        clra                    U = the end of the first row
        ldb     rw
        leau    d,x
        lda     rc              D = X = Y = the colour
        tfr     a,b
        tfr     d,x
        tfr     d,y
        bra     fr_jmp
pu_seq  pshu    d,x,y           27 x 6 = 162 bytes, enough for 160
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
        pshu    d,x,y
pu_end
fr_rop  pshu    a               (patched: the odd bytes' registers)
fr_lea  leau    $1234,u         (patched: on to the next row's end)
        dec     rcount
        beq     fr_dn
fr_jmp  jmp     pu_end          (patched: this width's entry)
fr_dn   puls    u,pc
remreg  fcb     $00,$04,$06,$12,$16,$34   PSHU masks for 0-5 bytes

********************************************************************
* DrawRects: U -> list of x,y,w,h,colour entries ending with $FF
********************************************************************
* SplitOn / SplitOff: the split on, or off (the 225-line screen,
* before the disk is used: no FIRQs then). Each waits for two VBORDs
* (interrupts on); SplitOn puts the 200 lines in first, so that the
* VBORD the split is timed from comes at line 200.
SplitOn pshs    d,x
        ldx     #GFXSPL
        stx     vmode
        jsr     Vbl2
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
        jsr     Vbl2
        puls    d,x,pc
Vbl2    lda     vbcnt
        adda    #2
vb_w    cmpa    vbcnt
        bne     vb_w
        rts

* Blit: U -> a panel icon (x in bytes, y, rows, then the address of
* its bytes, 6 a row: tools/panelicons.py; two icons can share them), drawn on the back screen at $6000; journalled
* in 3 bytes ($FD and U) when jfill is on, so the other screen gets it
* at Present. Keeps Y and U.
Blit    pshs    y,u
        tst     jfill
        beq     bl_go
        tst     jrep
        bne     bl_go
        ldx     jptr            (room for the whole entry)
        cmpx    #JEND-3
        bhi     bl_go
        lda     #$FD
        sta     ,x+
        stu     ,x++
        stx     jptr
bl_go   ldb     1,u             X = the icon's place
        lda     #STRIDE
        mul
        addd    #SCREEN
        tfr     d,x
        ldb     ,u
        abx
        lda     2,u             rows
        ldu     3,u
bl_lp   ldy     ,u++
        sty     ,x
        ldy     ,u++
        sty     2,x
        ldy     ,u++
        sty     4,x
        leax    STRIDE,x
        deca
        bne     bl_lp
        puls    y,u,pc

DrawRects
dr_lp   lda     ,u
        cmpa    #$FF
        beq     dr_done
        ldx     #rx
        ldb     #5
dr_cp   lda     ,u+
        sta     ,x+
        decb
        bne     dr_cp
        lda     rc              colour $01 means "sprc"
        cmpa    #$01
        bne     dr_d
        lda     sprc
        sta     rc
dr_d    cmpa    #$02            colour $02: dithered, black and dark
        bne     dr_f            grey in a checkerboard
        pshs    u
        jsr     Dither
        puls    u
        bra     dr_lp
dr_f    pshs    u
        jsr     FillRect
        puls    u
        bra     dr_lp
dr_done rts

* Dither: fill rx,ry,rw,rh with a black / dark grey checkerboard (a
* grey darker than any in the palette), a row at a time
Dither  lda     rh
        sta     dcnt
        lda     #1
        sta     rh
di3_lp  lda     #$05            pixels black, grey on even rows,
        ldb     ry              grey, black on odd ones
        bitb    #1
        beq     di3_1
        lda     #$50
di3_1   sta     rc
        jsr     FillRect
        inc     ry
        dec     dcnt
        bne     di3_lp
        rts

