********************************************************************
* The level generator (Generate and its helpers), run from page $34,
* screen A's free 5th page, mapped at $C000 by Far34: it runs once a
* level, so it needn't take room in the program. Assembled here at
* $8100 (nothing else is) and loaded into page $34 (see mkimages).
* It uses only the program's RAM and routines (nothing at $C000-$FFFF).
* It starts 256 bytes into the page: after LOADM, before the game
* starts, BASIC maps page $34 at $0000 and writes its first two bytes
* (seen in XRoar's GIME log; the page is BASIC's own buffer)
********************************************************************
FARPG   equ     $34
        org     $8100
far34img
        phase   $C100
********************************************************************
* Generate: random maze on the odd cells (1,3,...,21) by depth-
* first search, a few extra openings so there are loops, then
* stairs, monsters and traps.
********************************************************************
Generate
        ldx     #MAP            all walls, no objects
gn_clr  lda     #1
        sta     ,x
        clr     OBJ-MAP,x
        clr     UNDER-MAP,x
        clr     SEEN-MAP,x      nothing seen yet
        leax    1,x
        cmpx    #MAP+NCELL
        bne     gn_clr

        clr     acd             ready to strike
        clr     foeo            nothing in your square
        clr     foeo+1
        clr     foeo+2
        clr     foeo+3
        ldx     #mcd            monster pace counters
        ldu     #mper
        ldb     #NMON
gn_mc   lda     ,u+
        sta     ,x+
        decb
        bne     gn_mc
        lda     #5              the hidden room: 3x3 on the maze
        jsr     RandN           cells, carved first so the maze goes
        lsla                    round it; x 1-9 (clear of the stairs),
        inca                    y 5-19 (clear of the start)
        sta     hidx
        sta     rmx
        lda     #8
        jsr     RandN
        lsla
        adda    #5
        sta     hidy
        sta     rmy
        ldd     #3*256+3
        std     rmw
        jsr     CarveRm
        lda     #1              start at 1,1
        ldb     #1
        jsr     SetFloor
        ldu     #DSTK
        ldd     #$0101
        std     ,u++
gn_loop cmpu    #DSTK           stack empty: maze done
        lbeq    gn_done
        ldd     -2,u            current cell = top of stack
        sta     cx
        stb     cy
        clr     ncount          list the unvisited cells 2 away
        clra
gn_dir  sta     gdir
        ldx     #dirx
        ldb     a,x
        lslb
        addb    cx
        stb     tx
        ldx     #diry
        ldb     a,x
        lslb
        addb    cy
        stb     ty
        lda     tx              inside 1..21?
        deca
        cmpa    #MAPW-3
        bhs     gn_nx
        lda     ty
        deca
        cmpa    #MAPW-3
        bhs     gn_nx
        lda     tx
        ldb     ty
        jsr     GetCell
        tsta
        beq     gn_nx           already carved
        ldx     #nbrs
        ldb     ncount
        lda     gdir
        sta     b,x
        inc     ncount
gn_nx   lda     gdir
        inca
        cmpa    #4
        blo     gn_dir
        lda     ncount
        bne     gn_go
        leau    -2,u            dead end: back up
        bra     gn_loop
gn_go   jsr     RandN           pick one at random
        ldx     #nbrs
        lda     a,x
        sta     gdir
        ldx     #dirx           carve the wall between...
        ldb     a,x
        addb    cx
        stb     tx
        ldx     #diry
        ldb     a,x
        addb    cy
        stb     ty
        lda     tx
        ldb     ty
        jsr     SetFloor
        lda     gdir            ...and the cell beyond
        ldx     #dirx
        ldb     a,x
        addb    tx
        stb     tx
        ldx     #diry
        ldb     a,x
        addb    ty
        stb     ty
        lda     tx
        ldb     ty
        jsr     SetFloor
        lda     tx
        ldb     ty
        std     ,u++
        jmp     gn_loop

gn_done lda     #30             knock out some walls between cells
        sta     gcnt
gn_lp   lda     #MAPW-3
        jsr     RandN
        inca
        sta     tx
        lda     #MAPW-3
        jsr     RandN
        inca
        sta     ty
        adda    tx              x+y odd = a wall between two cells
        bita    #1
        beq     gn_lnx
        lda     tx              (not into the hidden room)
        sta     rmx
        lda     ty
        sta     rmy
        ldd     #1*256+1
        std     rmw
        jsr     InHidR
        bne     gn_lnx
        lda     tx
        ldb     ty
        jsr     SetFloor
gn_lnx  dec     gcnt
        bne     gn_lp

        lda     #3              rooms: 3-5 of them, 2x3 to 3x5
        jsr     RandN
        adda    #3
        sta     gcnt
gr_lp   lda     #2              one side 2 or 3, the other 3 to 5
        jsr     RandN
        adda    #2
        sta     rmw
        lda     #3
        jsr     RandN
        adda    #3
        sta     rmh
        jsr     Rand            either way round
        andb    #1
        beq     gr_1
        lda     rmw
        ldb     rmh
        sta     rmh
        stb     rmw
gr_1    lda     #MAPW-1         top left: inside the outer wall
        suba    rmw
        jsr     RandN
        inca
        sta     rmx
        lda     #MAPW-1
        suba    rmh
        jsr     RandN
        inca
        sta     rmy
        jsr     InHidR          not into the hidden room
        bne     gr_nx
        bsr     CarveRm
gr_nx   dec     gcnt
        bne     gr_lp
        bra     gr_end
* InHidR: Z clear if the rectangle rmx,rmy (rmw x rmh) touches the
* hidden room or the walls round it (hidx-1..hidx+3, likewise y)
InHidR  lda     rmx             right of it?
        ldb     hidx
        addb    #3
        pshs    b
        cmpa    ,s+
        bhi     ih_no
        adda    rmw             left of it?
        ldb     hidx
        cmpa    hidx
        blo     ih_no
        lda     rmy             below it?
        ldb     hidy
        addb    #3
        pshs    b
        cmpa    ,s+
        bhi     ih_no
        adda    rmh             above it?
        cmpa    hidy
        blo     ih_no
        lda     #1
        rts
ih_no   clra
        rts
* CarveRm: open the room rmx,rmy (rmw x rmh)
CarveRm lda     rmy
        sta     ty
gr_row  lda     rmx
        sta     tx
        ldb     rmw
        stb     tmp2
gr_col  lda     tx
        ldb     ty
        jsr     SetFloor
        inc     tx
        dec     tmp2
        bne     gr_col
        inc     ty
        lda     ty
        suba    rmy
        cmpa    rmh
        blo     gr_row
        rts
gr_end

        lda     #2              the hidden room's secret door: on
        jsr     RandN           its right side, at its top or bottom
        lsla                    row
        adda    hidy
        tfr     a,b
        lda     hidx
        adda    #3
        jsr     CellAddr
        lda     #O_SECRT
        sta     OBJ-MAP,x
        lda     hidx            a spare torch inside
        inca
        ldb     hidy
        incb
        jsr     CellAddr
        lda     #O_TORCH
        sta     OBJ-MAP,x

        lda     level           secret doors: 3 + level/3 walls
        ldb     #85             between two cells ((A*85)>>8 = A/3)
        mul
        adda    #3
        sta     gcnt
gs_lp   lda     #MAPW-3
        jsr     RandN
        inca
        sta     tx
        lda     #MAPW-3
        jsr     RandN
        inca
        sta     ty
        adda    tx              x+y odd: a wall between two cells
        bita    #1
        beq     gs_lp
        lda     tx
        ldb     ty
        jsr     CellAddr
        tst     ,x              still rock, not already secret,
        beq     gs_lp           with open squares on both sides
        tst     -1,x            (rooms can leave walls with rock on
        bne     gs_ns           one side)
        tst     1,x
        beq     gs_ok
gs_ns   tst     -MAPW,x
        bne     gs_lp
        tst     MAPW,x
        bne     gs_lp
gs_ok
        lda     OBJ-MAP,x
        bne     gs_lp
        lda     #O_SECRT
        sta     OBJ-MAP,x
        dec     gcnt
        bne     gs_lp

        lda     #5              stairs: a cell in the far quarter
        jsr     RandN
        lsla
        adda    #13
        sta     tx
        lda     #5
        jsr     RandN
        lsla
        adda    #13
        tfr     a,b
        lda     #O_STAIR
        sta     oval
        lda     tx
        jsr     SetObj

        lda     level           doors: 8 + level/2, up to 12; the
        lsra                    first 1 (2 from level 3) are locked
        adda    #8
        cmpa    #12
        bls     gd_0
        lda     #12
gd_0    sta     gcnt
        lda     #1
        ldb     level
        cmpb    #3
        blo     gd_1
        inca
gd_1    sta     nlock
        sta     ltmp
gd_lp   jsr     RandFree        a free square between two cells
        lda     tx              (x+y odd), in a corridor: rock on
        adda    ty              both sides of it
        bita    #1
        beq     gd_lp
        lda     tx
        ldb     ty
        jsr     CellAddr
        tst     -1,x
        beq     gd_ns
        tst     1,x
        bne     gd_ok
gd_ns   tst     -MAPW,x
        beq     gd_lp
        tst     MAPW,x
        beq     gd_lp
gd_ok
        lda     #O_DOOR
        tst     ltmp
        beq     gd_2
        dec     ltmp
        lda     #O_LOCK
gd_2    sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        dec     gcnt
        bne     gd_lp

        jsr     Flood           where can you get without keys?
        jsr     CountFree
        cmpa    nlock
        bhs     gk_lp0
        ldx     #OBJ            not enough room: unlock them all
gk_un   lda     ,x
        cmpa    #O_LOCK
        bne     gk_un1
        lda     #O_DOOR
        sta     ,x
gk_un1  leax    1,x
        cmpx    #OBJ+NCELL
        bne     gk_un
        bra     gk_done
gk_lp0  lda     nlock           one key per locked door, all in
        sta     gcnt            the part you can reach without keys
gk_lp   lda     #MAPW-3         any reachable empty square but 1,1
        jsr     RandN
        inca
        sta     tx
        lda     #MAPW-3
        jsr     RandN
        inca
        ldb     tx
        exg     a,b
        jsr     CellAddr
        cmpx    #MAP+MAPW+1
        beq     gk_lp
        tst     ,x
        bne     gk_lp
        tst     OBJ-MAP,x
        bne     gk_lp
        tst     MHP-MAP,x
        beq     gk_lp
        lda     #O_KEY
        sta     OBJ-MAP,x
        dec     gcnt
        bne     gk_lp
gk_done
        jsr     RandFree        a spare torch on every level
        lda     #O_TORCH
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        lda     level           healing potions: one on every level,
        cmpa    #6              two from level 6
        blo     gp_1
        jsr     gp_pot
gp_1    jsr     gp_pot
        lda     level           a weapon from level 2: a sword,
        cmpa    #2              an axe from level 4; it lies in the
        blo     gw_done         hidden room
        lda     hidx
        adda    #2
        sta     tx
        lda     hidy
        adda    #2
        sta     ty
        lda     #O_WPN
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        lda     tx
        ldb     ty
        jsr     CellAddr
        lda     #1
        ldb     level
        cmpb    #4
        blo     gw_1
        inca
gw_1    sta     MHP-MAP,x
gw_done

        jsr     gn_cnt          monsters: 8 + level, up to 16
        inc     gcnt
        inc     gcnt
gm_lp   jsr     RandFree
        lda     level           the first min(level+2, 11) of the
        adda    #2              types, weakest first (mpool): rats,
*                               snakes and slimes on level 1, then
        cmpa    #NMON           one more each level
        bls     gm_1
        lda     #NMON
gm_1    jsr     RandN
        ldx     #mpool
        lda     a,x
        sta     mtype
        adda    #O_MON
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        ldx     #mhpini
        ldb     mtype
        lda     b,x
        pshs    a
        lda     tx
        ldb     ty
        jsr     CellAddr
        puls    a
        sta     MHP-MAP,x
        lda     #$88            its home: here (it wanders near it)
        sta     HOME-MAP,x
        dec     gcnt
        bne     gm_lp

        bsr     gn_cnt          traps: 6 + level, up to 14
gt_lp   jsr     RandFree
        lda     #O_TRAP
        sta     oval
        lda     tx
        ldb     ty
        jsr     SetObj
        lda     level           spikes; from level 3 one in 3 poison,
        cmpa    #3              from level 5 one in 3 poison and one
        blo     gt_n            in 3 a teleporter
        lda     #3
        jsr     RandN
        tsta
        beq     gt_n
        ldb     #O_PTRAP
        deca
        beq     gt_k
        lda     level
        cmpa    #5
        blo     gt_n            (no teleporters yet: spikes)
        ldb     #O_TTRAP
gt_k    stb     OBJ-MAP,x       (SetObj leaves X at the cell)
gt_n    dec     gcnt
        bne     gt_lp
        rts

gp_pot  jsr     RandFree        a healing potion somewhere free
        lda     #O_POT
        sta     oval
        lda     tx
        ldb     ty
        jmp     SetObj
gn_cnt  lda     level
        adda    #6
        cmpa    #14
        bls     gc_1
        lda     #14
gc_1    sta     gcnt
        rts

********************************************************************
* Flood: mark (in the MHP array, used as scratch before monsters
* are placed) every square reachable from 1,1 without going through
* a locked door. Breadth-first, with a queue at DSTK.
* CountFree: A = number of marked squares with nothing on them,
* not counting the start square.
********************************************************************
Flood   ldx     #MHP
fl_clr  clr     ,x+
        cmpx    #MHP+NCELL
        bne     fl_clr
        ldu     #DSTK           read pointer
        ldy     #DSTK           write pointer
        ldd     #MAPW+1         1,1
        std     ,y++
        inc     MHP+MAPW+1
fl_lp   pshs    y
        cmpu    ,s++
        beq     fl_x
        ldd     ,u++
        std     fcell
        clr     fdir
fl_d    ldx     #nboff
        ldb     fdir
        lslb
        ldd     b,x
        addd    fcell
        std     fnb
        addd    #MAP
        tfr     d,x
        tst     ,x
        bne     fl_n            wall
        tst     MHP-MAP,x
        bne     fl_n            seen already
        lda     OBJ-MAP,x
        cmpa    #O_LOCK
        beq     fl_n            locked door
        inc     MHP-MAP,x
        ldd     fnb
        std     ,y++
fl_n    inc     fdir
        lda     fdir
        cmpa    #4
        blo     fl_d
        bra     fl_lp
fl_x    rts

CountFree
        clra
        ldx     #MAP+1
cf_lp   tst     MHP-MAP,x
        beq     cf_n
        tst     OBJ-MAP,x
        bne     cf_n
        cmpx    #MAP+MAPW+1
        beq     cf_n
        inca
        bne     cf_n            (255 is plenty)
        deca
cf_n    leax    1,x
        cmpx    #MAP+NCELL
        bne     cf_lp
        rts


* RandFree: tx,ty = random empty floor cell away from the start
RandFree
rf_lp   lda     #MAPW-3
        jsr     RandN
        inca
        sta     tx
        lda     #MAPW-3
        jsr     RandN
        inca
        sta     ty
        adda    tx
        cmpa    #5
        blo     rf_lp
        lda     tx
        ldb     ty
        jsr     GetCell
        tsta
        bne     rf_lp
        lda     tx
        ldb     ty
        jsr     GetObj
        tsta
        bne     rf_lp
        rts
far34top
        dephase
far34end

        end     start

