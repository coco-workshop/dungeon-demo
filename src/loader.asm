********************************************************************
* Boot: what LOADM"DUNGEON" loads (DUNGEON.BIN, a few sectors). It
* takes the screen at once (graphics, all black), shows the title's
* picture with an empty bar (TITLE.DAT: TitlePic's picture, run-length
* coded by tools/mkimages.py), then reads GAME.BIN (the game, DECB
* blocks, stored as LOADM would) and, on 512K, SOUNDS.DAT into the
* samples' pages, itself, through Disk BASIC's DSKCON, the bar filling
* as the sectors come in. Then it starts the game, with a note at
* BTMAG: the sounds are in (the game then only keeps, DbKeep, what
* saving needs of Disk BASIC; started without it, it says so).
* Everything it draws goes through slot 1 ($2000), so BASIC's own
* pages, where its interrupt code is (DSKCON may let interrupts in),
* never leave their places. It runs at BOOTORG, past the one-shot
* area: no game block loads there (mkimages checks).
********************************************************************
BOOTORG equ     $5B00
BTMAG   equ     $0400           the note: $A5,$5A
TITLEN  equ     128*160         TITLE.DAT: the graphics lines 0-127
BTBAR   equ     $2000+BARY*160+BARX-$4000   the bar, page $32 in slot 1
        org     BOOTORG
boot    pshs    cc              (for bt_bas: back to BASIC)
        orcc    #$50            no interrupts (till DSKCON's)
        lda     #$39            BASIC's print hook back (an RTS), so
        sta     PRHOOK          it can print, and slot 1 as LOADM
        sta     bt_s1           has it
        lda     #$30            512K? (on 128K, page $00 is $30): the
        sta     $FFA1           game needs it, for its sounds
        clr     $2000
        lda     #PCMPG
        sta     $FFA1
        lda     #$A5
        sta     $2000
        lda     #$30
        sta     $FFA1
        lda     $2000
        ldb     #$39
        stb     $FFA1
        ldx     #bt_m512        (ldx sets Z by X: test A after it)
        tsta
        lbne    bt_bas
        ldx     #$0600          the FAT
        ldb     #2
        jsr     bt_rd
        ldx     #bt_mdsk
        tst     DCSTA
        lbne    bt_bas
        ldx     #bt_nsd         the sounds and the game there? (their
        jsr     bt_open         sectors, for the bar)
        ldx     #bt_msnd
        tsta                    (bt_open: A 0 if found)
        lbne    bt_bas
        ldd     bt_cnt
        cmpd    #NPCMPG*32
        lbhi    bt_bas
        std     bt_tot
        ldx     #bt_ngm
        jsr     bt_open
        ldx     #bt_mgam
        tsta
        lbne    bt_bas
        ldd     bt_tot
        addd    bt_cnt
        std     bt_tot
        sta     $FFD9           1.79 MHz (0.89 for DSKCON: bt_rd1)
        ldx     #$FFB0          the colours all black, then the
bt_p0   clr     ,x+             graphics screen (A, $60000), cleared
        cmpx    #$FFC0
        bne     bt_p0
        lda     #$80            (as GimeIni)
        sta     $FF98
        lda     #$3E
        sta     $FF99
        clr     $FF9A
        clr     $FF9C
        ldd     #$C000
        std     $FF9D
        clr     $FF9F
        lda     #$5C
        sta     $FF90
        lda     #$30
bt_cl   sta     $FFA1
        ldx     #$2000
        ldu     #0
bt_c1   stu     ,x++
        cmpx    #$4000
        blo     bt_c1
        inca
        cmpa    #$34
        blo     bt_cl
        ldx     #bt_ntl         the title's picture
        jsr     bt_open
        bne     bt_t9
        lda     #$30            (decoded into the screen's pages, in
        sta     bt_wp           slot 1, to TITLEN bytes: $32, $3000)
        sta     $FFA1
        ldy     #$2000
bt_t1   lda     bt_wp
        cmpa    #$30+TITLEN/$2000
        blo     bt_t0
        cmpy    #$2000+TITLEN-TITLEN/$2000*$2000
        lbhs    bt_t9
bt_t0   jsr     bt_get          a count: 0-127 a run of n+1, the
        tsta                    byte next; 128-255 (n-127) bytes
        bmi     bt_lit          as they are
        inca
        sta     bt_k
        jsr     bt_get
bt_run  jsr     bt_put
        dec     bt_k
        bne     bt_run
        bra     bt_t1
bt_lit  anda    #$7F
        inca
        sta     bt_k
bt_l1   jsr     bt_get
        jsr     bt_put
        dec     bt_k
        bne     bt_l1
        bra     bt_t1
bt_t9   ldx     #bt_pal         now the colours
        ldu     #$FFB0
bt_p1   lda     ,x+
        sta     ,u+
        cmpu    #$FFC0
        bne     bt_p1
        lda     #$39
        sta     $FFA1
        ldx     #bt_ngm         the game
        jsr     bt_open
        lbne    bt_err
        inc     bt_barf
bt_gm   jsr     bt_get          DECB blocks: 0, length, address,
        tsta                    bytes; $FF, 0, 0, where it starts
        bne     bt_gx
        jsr     bt_g2
        std     bt_len
        jsr     bt_g2
        tfr     d,u
bt_gb   jsr     bt_get
        sta     ,u+
        cmpu    #$FFA2          (a byte into $FFA1: slot 1 is that
        bne     bt_g1           page now, for the bar to put back)
        sta     bt_s1
bt_g1   ldx     bt_len
        leax    -1,x
        stx     bt_len
        bne     bt_gb
        bra     bt_gm
bt_gx   jsr     bt_g2
        jsr     bt_g2
        std     bt_ex
        lda     #$39
        sta     bt_s1
        sta     $FFA1
        ldx     #bt_nsd         the sounds
        jsr     bt_open
        lbne    bt_err
        lda     #PCMPG          into the pages from PCMPG, at $2000
        sta     bt_s1
        sta     $FFA1
        ldx     #$2000
        stx     bt_buf
        ldx     bt_cnt
        stx     bt_n
bt_s3   jsr     bt_sec
        lbne    bt_err
        ldd     bt_buf
        adda    #1
        cmpa    #$40
        blo     bt_s4
        inc     bt_s1           a page full: the next
        ldb     bt_s1
        stb     $FFA1
        lda     #$20
        clrb
bt_s4   std     bt_buf
        ldx     bt_n
        leax    -1,x
        stx     bt_n
        bne     bt_s3
bt_go   orcc    #$50
        sta     $FFD8           (as LOADM leaves it)
        lda     #$39
        sta     $FFA1
        ldd     #$A55A          the note for the game
        std     BTMAG
        ldx     bt_ex
        jmp     ,x
* bt_bas: the message at X, by BASIC, and back to it (nothing changed)
bt_bas  lda     ,x+
        beq     bb_ret
        pshs    x
        ldu     $A002           (CHROUT)
        jsr     ,u
        puls    x
        bra     bt_bas
bb_ret  puls    cc,pc
bt_m512 fcc     "DUNGEON ESCAPE NEEDS A 512K COCO 3"
        fcb     13,0
bt_mdsk fcc     "DISK ERROR"
        fcb     13,0
bt_msnd fcc     "SOUNDS.DAT IS MISSING OR WRONG"
        fcb     13,0
bt_mgam fcc     "GAME.BIN IS MISSING"
        fcb     13,0
bt_err  lda     #$24            the game can't be read: a red border
        sta     $FF9A
bt_hang bra     bt_hang
bt_g2   jsr     bt_get          two bytes, high first, in D
        pshs    a
        jsr     bt_get
        tfr     a,b
        puls    a,pc
* bt_put: A into the screen at Y (slot 1, page bt_wp)
bt_put  sta     ,y+
        cmpy    #$4000
        blo     bp_1
        ldy     #$2000
        inc     bt_wp
        ldb     bt_wp
        stb     $FFA1
bp_1    rts
* bt_get: the file's next byte in A (a sector at a time into $0700)
bt_get  ldx     bt_bp
        cmpx    #$0800
        blo     bg_1
        ldx     #$0700
        stx     bt_buf
        jsr     bt_sec
        bne     bt_err
        ldx     #$0700
bg_1    lda     ,x+
        stx     bt_bp
        rts
* bt_open: find the file named at X (11 letters) in the directory; Z
* set if found: then its sectors counted (bt_cnt) and it is ready to
* read from its start
bt_open stx     bt_nm
        ldb     #3              (sectors 3-11 of track 17)
bo_dir  ldx     #$0700
        pshs    b
        jsr     bt_rd
        puls    b
        bne     bo_no
bo_ent  lda     ,x              (0: deleted; $FF: the end)
        beq     bo_nx
        inca
        beq     bo_no
        ldu     bt_nm
        pshs    b,x
        ldb     #11
bo_cmp  lda     ,x+
        cmpa    ,u+
        bne     bo_ne
        decb
        bne     bo_cmp
        puls    b,x
        ldb     13,x            found: its first granule
        stb     bt_gr
        ldx     #$0600          its sectors: 9 a granule, the last's
        ldu     #0              from the FAT
bo_ct   lda     b,x
        cmpa    #$C0
        bhs     bo_c1
        leau    9,u
        tfr     a,b
        bra     bo_ct
bo_c1   anda    #$1F
        leau    a,u
        stu     bt_cnt
        clr     bt_left         (bt_sec starts at bt_gr)
        lda     #1
        sta     bt_fst
        ldx     #$0800          (bt_get: nothing in the buffer)
        stx     bt_bp
        clra                    (Z: found)
        rts
bo_ne   puls    b,x
bo_nx   leax    32,x
        cmpx    #$0800
        blo     bo_ent
        incb
        cmpb    #12
        blo     bo_dir
bo_no   lda     #1              (Z clear: not there)
        rts
* bt_sec: the file's next sector into bt_buf, and the bar a step on
* (if it's on); Z set if all went well
bt_sec  tst     bt_left
        bne     bs_1
        ldb     bt_gr           a new granule: the first, or the
        ldx     #$0600          one the FAT says comes next
        tst     bt_fst
        bne     bs_0
        lda     b,x
        cmpa    #$C0
        lbhs    bs_no           (the file has no more)
        tfr     a,b
        stb     bt_gr
bs_0    clr     bt_fst
        lda     b,x             sectors in it: 9, or the last's
        cmpa    #$C0
        lda     #9
        blo     bs_9
        lda     b,x
        anda    #$1F
bs_9    sta     bt_left
        tfr     b,a             its track (17 skipped) and first
        lsra                    sector
        cmpa    #17
        blo     bs_t
        inca
bs_t    sta     bt_tk
        andb    #1
        lda     #9
        mul
        incb
        stb     bt_sc
bs_1    lda     bt_tk
        sta     DCTRK
        ldb     bt_sc
        ldx     bt_buf
        jsr     bt_rd1
        bne     bs_x
        inc     bt_sc
        dec     bt_left
        tst     bt_barf
        lbeq    bs_ok
        inc     bt_fc           the torches: the next flames every
        lda     bt_fc           2 sectors (as TsFlame's three, the
        lsra                    right a frame behind the left)
        bcs     bs_fl
bs_m3   cmpa    #3
        blo     bs_m4
        suba    #3
        bra     bs_m3
bs_m4   lsla
        ldx     #bt_fls
        ldx     a,x
        pshs    cc,u            (U: bt_gm's, where the game's bytes go)
        orcc    #$50
        lda     #$31            (their lines, 57-69, all in page $31)
        sta     $FFA1
        jsr     bt_rct
        lda     bt_s1
        sta     $FFA1
        puls    cc,u
bs_fl
        ldd     bt_acc          the bar: BARW bytes over bt_tot
        addd    #BARW           sectors
bb_lp   cmpd    bt_tot
        blo     bb_x
        subd    bt_tot
        pshs    cc,d
        orcc    #$50
        lda     #$32
        sta     $FFA1
        ldx     #BTBAR
        ldb     bt_col
        abx
        lda     #$BB
        sta     ,x
        sta     160,x
        sta     320,x
        sta     480,x
        lda     bt_s1
        sta     $FFA1
        inc     bt_col
        puls    cc,d
        bra     bb_lp
bb_x    std     bt_acc
bs_ok   clra
bs_x    rts
bs_no   lda     #1
        rts
* bt_rct: the rectangles at X (x byte, line, bytes, lines, colour;
* $FF ends) into page $31, in slot 1 (its lines 51-102 at $2000)
bt_rct  lda     ,x
        cmpa    #$FF
        beq     br_x
        ldb     1,x
        lda     #160
        mul
        tfr     d,u
        ldb     ,x              (x < 128: as a signed offset)
        leau    b,u
        ldb     3,x
br_r    pshs    b,u
        ldb     2,x
        lda     4,x
br_c    sta     ,u+
        decb
        bne     br_c
        puls    b,u
        leau    160,u
        decb
        bne     br_r
        leax    5,x
        bra     bt_rct
br_x    rts
bt_fls  fdb     bt_f0,bt_f1,bt_f2
bt_f0   fcb     TSX+29,57,4,13,$44
        fcb     TSX+29,62,4,8,$DD
        fcb     TSX+30,64,2,5,$BB
        fcb     TSX+30,59,2,3,$DD
        fcb     TSX+63,57,4,13,$44
        fcb     TSX+63,63,4,7,$DD
        fcb     TSX+64,65,2,4,$BB
        fcb     TSX+65,60,1,3,$DD
        fcb     TSX+64,61,1,2,$BB
        fcb     $FF
bt_f1   fcb     TSX+29,57,4,13,$44
        fcb     TSX+29,63,4,7,$DD
        fcb     TSX+30,65,2,4,$BB
        fcb     TSX+31,60,1,3,$DD
        fcb     TSX+30,61,1,2,$BB
        fcb     TSX+63,57,4,13,$44
        fcb     TSX+63,61,4,9,$DD
        fcb     TSX+64,63,2,6,$BB
        fcb     TSX+64,58,1,3,$DD
        fcb     TSX+65,59,1,2,$DD
        fcb     $FF
bt_f2   fcb     TSX+29,57,4,13,$44
        fcb     TSX+29,61,4,9,$DD
        fcb     TSX+30,63,2,6,$BB
        fcb     TSX+30,58,1,3,$DD
        fcb     TSX+31,59,1,2,$DD
        fcb     TSX+63,57,4,13,$44
        fcb     TSX+63,62,4,8,$DD
        fcb     TSX+64,64,2,5,$BB
        fcb     TSX+64,59,2,3,$DD
        fcb     $FF
* read sector B of track 17 (bt_rd) or of DCTRK (bt_rd1) to X; Z set if
* all went well; interrupts off again after (DSKCON may let them in)
bt_rd   lda     #17
        sta     DCTRK
bt_rd1  stb     DCSEC
        stx     DCBPT
        lda     #2
        sta     DCOPC
        pshs    x,y,u
        ldb     #4              4 tries (DSKCON's own retries in each)
bt_rt   sta     $FFD8           (0.89 MHz, as LOADM has it)
        pshs    b
        ldx     $C004
        jsr     ,x
        orcc    #$50
        puls    b
        sta     $FFD9
        tst     DCSTA
        beq     bt_rk
        decb
        bne     bt_rt
bt_rk   puls    x,y,u
        tst     DCSTA
        rts
bt_pal  fcb     $00,$01,$10,$06,$38,$07,$15,$2D     (as palette)
        fcb     $00,$1D,$3F,$36,$12,$27,$31,$1B
bt_ntl  fcc     "TITLE   DAT"
bt_ngm  fcc     "GAME    BIN"
bt_nsd  fcc     "SOUNDS  DAT"
bt_s1   fcb     $39             what slot 1 holds for the load
bt_barf fcb     0               the bar on
bt_fc   fcb     0               sectors, for the torches
bt_acc  fdb     0
bt_col  fcb     0
bt_tot  fdb     1
bt_cnt  fdb     0
bt_n    fdb     0
bt_k    fcb     0
bt_wp   fcb     0
bt_len  fdb     0
bt_ex   fdb     0
bt_bp   fdb     $0800
bt_buf  fdb     $0700
bt_nm   fdb     0
bt_gr   fcb     0
bt_fst  fcb     0
bt_left fcb     0
bt_tk   fcb     0
bt_sc   fcb     0
bootend

