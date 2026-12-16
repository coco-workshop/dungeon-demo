********************************************************************
* Text. Characters are 5x8 (the GIME's text shapes) in 6x8 cells (3 bytes wide).
*   tcol = byte column (0-157), trow = pixel row (any); PutChar
*   moves tcol on by 3
* SetColors: A = foreground, B = background (0-15)
* PutChar:   A = ASCII character, drawn at tcol/trow
* PutStr:    U -> zero-terminated string; advances tcol
* PrintAt:   jsr PrintAt / fcb col,row,fg,bg / fcc "text" / fcb 0
* PutNum2:   A = 0-99, printed as two digits
********************************************************************
SetColors
        cmpd    fg              the same colours as last time: the
        bne     sc_new          tables are already right
        tst     scok
        bne     sc_same
sc_new  sta     fg
        stb     bg
        inc     scok
        lda     bg              00: bg bg
        bsr     sc_hi
        ora     bg
        sta     ctab
        lda     bg              01: bg fg
        bsr     sc_hi
        ora     fg
        sta     ctab+1
        lda     fg              10: fg bg
        bsr     sc_hi
        ora     bg
        sta     ctab+2
        lda     fg              11: fg fg
        bsr     sc_hi
        ora     fg
        sta     ctab+3
        ldx     #ctab           ntab[n] = 2 screen bytes for the
        ldy     #ntab           4 pixels of font nibble n
        clra
sc_lp   pshs    a
        lsra
        lsra
        ldb     a,x
        stb     ,y+
        lda     ,s
        anda    #3
        ldb     a,x
        stb     ,y+
        puls    a
        inca
        cmpa    #16
        bne     sc_lp
sc_same rts
sc_hi   lsla
        lsla
        lsla
        lsla
        rts

PutChar ldb     trow            the log, AHEAD and the status rows:
        cmpb    #AHROW          into the text rows
        lbhs    TxtCh
        tst     jrep            journal it (not while replaying,
        bne     pc_0            nor below the split, hidden for now)
        ldb     trow
        cmpb    #SPLIT
        bhs     pc_0
        ldx     jptr            (room for the whole entry)
        cmpx    #JEND-5
        bhi     pc_0
        sta     ,x+
        ldb     tcol
        stb     ,x+
        ldb     trow
        stb     ,x+
        ldb     fg
        stb     ,x+
        ldb     bg
        stb     ,x+
        stx     jptr
pc_0    cmpa    #$61            fold lower case to upper case
        blo     pc_1
        cmpa    #$7A
        bhi     pc_1
        suba    #$20
pc_1    suba    #$20            font starts at space
        cmpa    #$40
        blo     pc_2
        clra                    anything else prints as a space
pc_2    ldb     #16
        mul                     D = glyph * 16 (the split font)
        addd    #FONT2
        tfr     d,u
        lda     trow            X = screen address of the cell
        ldb     #STRIDE
        mul
        addd    #SCREEN
        tfr     d,x
        ldb     tcol            (tcol: the byte column)
        abx
        ldy     #ntab           each font row: 4 pixels (2 bytes)
*                               from ntab, then 2 (1 byte) from ctab
        ldb     ,u+
        ldd     b,y
        std     ,x
        ldb     ,u+
        lda     b,y
        sta     2,x
        ldb     ,u+
        ldd     b,y
        std     160,x
        ldb     ,u+
        lda     b,y
        sta     162,x
        ldb     ,u+
        ldd     b,y
        std     320,x
        ldb     ,u+
        lda     b,y
        sta     322,x
        ldb     ,u+
        ldd     b,y
        std     480,x
        ldb     ,u+
        lda     b,y
        sta     482,x
        ldb     ,u+
        ldd     b,y
        std     640,x
        ldb     ,u+
        lda     b,y
        sta     642,x
        ldb     ,u+
        ldd     b,y
        std     800,x
        ldb     ,u+
        lda     b,y
        sta     802,x
        ldb     ,u+
        ldd     b,y
        std     960,x
        ldb     ,u+
        lda     b,y
        sta     962,x
        ldb     ,u+
        ldd     b,y
        std     1120,x
        ldb     ,u+
        lda     b,y
        sta     1122,x
        lda     tcol            on to the next cell
        adda    #3
        sta     tcol
        rts

PutStr  lda     ,u+
        beq     ps_done
        pshs    u
        jsr     PutChar
        puls    u
        bra     PutStr
ps_done rts

PrintAt puls    u               U -> inline data after the jsr
        lda     ,u+
        sta     tcol
        lda     ,u+
        sta     trow
        ldd     ,u++
        jsr     SetColors
        jsr     PutStr
        jmp     ,u              continue after the string

PutNum  cmpa    #10             A = 0-99, no leading zero
        bhs     PutNum2
        adda    #$30
        jmp     PutChar

PutNum2 clrb                    B = tens
pn_lp   cmpa    #10
        blo     pn_1
        suba    #10
        incb
        bra     pn_lp
pn_1    pshs    a
        tfr     b,a
        adda    #$30
        jsr     PutChar
        puls    a
        adda    #$30
        jmp     PutChar

********************************************************************
* LogLine: A = colour (10-15), X -> zero-terminated message.
* Scrolls the log (text rows 0-7, below the split) up a line and
* prints at the bottom. LogStart + LogPut (+ PutNum) build a line
* from pieces: PutChar sends trow LOGBOT to the text rows (LogCh).
********************************************************************
LogLine pshs    x
        bsr     LogStart
        puls    x
LogPut  jsr     SndMsg          (a message may have a sound)
        tfr     x,u             X -> more text for the same line
        jmp     PutStr

* LogStart: A = colour (10-15, the text's foregrounds); scroll the log
* and start a new bottom line
LogStart
        pshs    a
        jsr     LogScroll
        clr     tcol            (column 0: in line with the view)
        lda     #LOGBOT
        sta     trow
        puls    a
        clrb
        jmp     SetColors

* TxPgs: the text rows' pages for slot 5: A the shown screen's, B
* the hidden one's. Writing the shown one first leaves slot 5 as
* MapBack has it. (The MMU is never read back: bits 6-7 of a read
* aren't the register's, and with more than 512K they pick the bank.)
TxPgs   lda     #TXTPGB
        ldb     #TXTPGA
        tst     back
        beq     tp_x
        exg     a,b
tp_x    rts

* TxtStr: X -> text (0 ends), U -> where in the text rows (TXTA +
* row x 80 + column x 2), in colour tattr: into both screens' rows.
* Keeps X, U
TxtStr  pshs    x,u
        bsr     TxPgs
        pshs    b
        bsr     tx_one
        puls    a
        ldx     ,s
        ldu     2,s
        bsr     tx_one
        puls    x,u,pc
tx_one  sta     $FFA5
        ldb     tattr
tx_lp   lda     ,x+
        beq     tx_x
        std     ,u++
        bra     tx_lp
tx_x    rts
tattr   fcb     $10             the text's colour: palette 10 (white)
*                               on 0 (black)

* TxtCh: PutChar's text rows: A at column tcol of the row trow names
* (LOGBOT the log's bottom line, AHROW, STROW), in colour fg (10-15:
* attribute bits 5-3, on palette 0), in both screens' text rows (slot
* 5 holds each in turn); on a column. Keeps all
TxtCh   pshs    d,x
        ldb     tcol
        cmpb    #80
        bhs     lc_x
        ldb     trow            the row's address
        eorb    #$FF
        ldx     #trtab
        lda     b,x
        ldb     #160
        mul
        addd    #TXTA
        tfr     d,x
        ldb     tcol
        lslb
        abx
        lda     fg              the attribute
        suba    #8
        lsla
        lsla
        lsla
        anda    #$38
        ldb     trow            AHEAD and the status rows ($FC-$FE;
        cmpb    #AHROW          not the log's $FF): on dark grey
        blo     lc_a
        cmpb    #LOGBOT
        beq     lc_a
        ora     #TBGST
lc_a    sta     tatt
        bsr     TxPgs
        sta     $FFA5           the shown screen's
        pshs    b
        lda     1,s
        ldb     tatt
        std     ,x
        puls    b               then the hidden one's (as MapBack)
        stb     $FFA5
        lda     ,s
        ldb     tatt
        std     ,x
        inc     tcol
        lda     trow
        inca
        bne     lc_x
        ldb     tcol
        stb     loglen+LOGN-1
lc_x    puls    d,x,pc
trtab   fcb     LOGN-1,8,7      text rows of LOGBOT, STROW, AHROW
tatt    fcb     0
tcatt   fcb     0

* TxtClr: text row A blank, in both screens (keeps none); rows 7-8
* (AHEAD, status) on dark grey
TBGST   equ     5               their background: palette 5, dark grey
TxtClr  clr     tcatt
        cmpa    #LOGN
        blo     tc_0
        ldb     #TBGST
        stb     tcatt
tc_0    ldb     #160
        mul
        addd    #TXTA
        tfr     d,x
        jsr     TxPgs           (keeps X)
        bsr     tc_one          the shown screen's, then the hidden
        tfr     b,a             one's (slot 5 left as MapBack has it)
tc_one  sta     $FFA5
        pshs    x,b
        leau    160,x
        pshs    u
        lda     #$20            spaces, black (or dark grey) behind
        ldb     tcatt
tc_lp   std     ,x++
        cmpx    ,s
        blo     tc_lp
        leas    2,s
        puls    x,b,pc

* LogScroll: the log's rows up one in both screens, each row taking
* the next as wide as the longer of the two (lsq, 4 characters a
* step), and the bottom row cleared
LogScroll
        jsr     TxPgs           the shown screen's, then the hidden
        pshs    b               one's (slot 5 left as MapBack has it)
        bsr     lsc_one
        puls    a
        bsr     lsc_one
        ldx     #loglen         the lengths move up too
lsc_l   lda     1,x
        sta     ,x+
        cmpx    #loglen+LOGN-1
        blo     lsc_l
        clr     ,x
        rts
lsc_one sta     $FFA5
        clr     li
lsc_r   ldx     #loglen
        ldb     li
        abx
        lda     ,x
        cmpa    1,x
        bhs     lsc_1
        lda     1,x
lsc_1   tsta
        beq     lsc_n
        adda    #3              characters -> steps of 4
        lsra
        lsra
        sta     lpairs
        lda     li              the row's address
        ldb     #160
        mul
        addd    #TXTA
        tfr     d,x
        leau    160,x           the next row
lsc_cp  pulu    d,y             4 characters a pass
        std     ,x
        sty     2,x
        pulu    d,y
        std     4,x
        sty     6,x
        leax    8,x
        dec     lpairs
        bne     lsc_cp
lsc_n   inc     li
        lda     li
        cmpa    #LOGN-1
        blo     lsc_r
        ldb     loglen+LOGN-1   the bottom row: spaces
        beq     lsc_x
        ldx     #TXTA+(LOGN-1)*160
        lda     #$20
        pshs    b
        clrb
lsc_c   std     ,x++
        dec     ,s
        bne     lsc_c
        leas    1,s
lsc_x   rts

