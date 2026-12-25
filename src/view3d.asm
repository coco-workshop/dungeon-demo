********************************************************************
* The 3D view. The player stands in the middle of a square. Views
* come from tables made by tools/gen3d.py (at the end of the program):
* for each of three viewpoints -- standing (vstand), half way through
* a step (vhalf) and half way through a turn, at 45 degrees (vdiag) --
* the cells around the eye, far to near, with the screen columns of
* the faces of each cell that the eye can see.
*
* Cell record: u, v (cells forward and to the right of the origin),
*   number of faces, then what stands in the middle of it: centre
*   column (signed, $80 = out of sight), bottom row, width of a cell
*   there, floor strip top row and height, shade band; then faces.
* Face record (12 bytes): flags (bits 0-1 direction of the neighbour
*   0 ahead 1 right 2 back 3 left, bit 2/3 left/right end is a real
*   corner, bit 4/5 left/right door edge is in view), corner dirs
*   (bits 0-1 towards the left end, 2-3 towards the right end) and
*   shade band (bits 4-6: from the depth of the face's middle),
*   first column, end column, half height h (8.8) at the first
*   column, h step per column (8.8), door columns (first, end),
*   keyhole column, knob column ($FF = none).
*
* A face is drawn when the neighbour is rock or a closed door, or an
* open doorway seen from outside it: each column in the grey of its
* depth band (from h), black where it meets the ceiling and floor,
* a door or doorway in its middle half, and a corner line at an end
* where the walls change direction. Then what stands in the cell.
* Nearer cells are drawn over farther ones.
********************************************************************
DrawView
        jsr     SetShade
        lda     posx
        sta     vx
        lda     posy
        sta     vy
        lda     facing
        sta     vf
        ldd     #vstand
        std     vtbl
        ldd     #gstand
        std     gptr
        ldd     #thstand
        std     thptr
        jsr     R3D
        jsr     VisMark         what you see goes on the map
* the attack indicator: a small rough arrow at the middle of the edge
* of the view the last attack came from, pointing at it; red for a
* hit, yellow for a miss. Strips 2, 6 and 10 pixels across (1, 3 and 5
* bytes: odd byte counts keep it symmetric), or 2, 4 and 8 rows tall
* on the sides.
        clr     hd              each map direction with an attack
dv_d    ldx     #hitt           showing: an arrow on the side of the
        ldb     hd              view it is on now
        tst     b,x
        beq     dv_n
        ldx     #foeo           (unless nothing is there now: it
        tst     b,x             died, or you moved away. Then the
        bne     dv_s            arrow goes at once)
        ldx     #hitt
        clr     b,x
        bra     dv_n
dv_s
        ldx     #hitc
        lda     b,x
        sta     rc
        tfr     b,a
        suba    facing
        anda    #3
        ldx     #hitarr
        ldb     #12             3 strips of 4 bytes each
        mul
        abx
        ldb     #3
dv_lp   pshs    b,x
        ldd     ,x
        sta     rx
        stb     ry
        ldd     2,x
        sta     rw
        stb     rh
        jsr     FillRect
        puls    b,x
        leax    4,x
        decb
        bne     dv_lp
dv_n    inc     hd
        lda     hd
        cmpa    #4
        blo     dv_d
dv_x    rts
*                x,y,w,h: tip, middle, base
hitarr  fcb     47,1,1,2,46,3,3,2,45,5,5,2                  front (top)
        fcb     VIEWW-2,63,1,2,VIEWW-3,62,1,4,VIEWW-4,60,1,8  right
        fcb     47,VIEWH-3,1,2,46,VIEWH-5,3,2,45,VIEWH-7,5,2  behind
        fcb     1,63,1,2,2,62,1,4,3,60,1,8                  left

********************************************************************
* DrawMid: the in-between frame of a step. A,B = the rear cell of
* the two; the eye is on the edge between it and the cell ahead.
* Shaded as seen from the front cell, so only the geometry changes
* on the last frame.
********************************************************************
DrawMid sta     vx
        stb     vy
        jsr     SetShade
        lda     facing
        sta     vf
        ldd     bgmid
        std     bgptr
        ldd     #vhalf
        std     vtbl
        ldd     #ghalf
        std     gptr
        ldd     #thhalf
        std     thptr
        jsr     R3D
        jmp     Present

* SetShade: wall and band colours for the torch: lit, or (burnt out)
* one shade darker, so you see a step less far
SetShade
        clrb                    B = light: squares the torch reaches
        lda     fuel
        beq     ss_1
        incb
        cmpa    #25
        bls     ss_1
        incb
        cmpa    #50
        bls     ss_1
        incb
        cmpa    #75
        bls     ss_1
        incb
ss_1    stb     light           (squares lit, for the map's fog)
        lslb
        ldx     #wltab
        ldx     b,x
        ldy     #bgstab
        ldy     b,y
        ldu     #bghtab
        ldu     b,u
        stx     wcptr
        sty     bgptr
        stu     bgmid
        rts

********************************************************************
* TurnAnim: A = 0 turning left, 1 turning right (facing already
* changed). The in-between frame is the view from the same square
* turned 45 degrees: half way between the old and the new facing.
********************************************************************
TurnAnim
        tst     mapmode         (not on the map, nor with smooth
        bne     ta_x            steps off, nor with keys pressed ahead
        tst     nosmth          of the drawing; A, the way of the turn,
        bne     ta_x            must survive this)
        tst     kahead
        bne     ta_x
        tst     klatch
        bne     ta_x
        pshs    a
        jsr     SetShade
        lda     facing          the diagonal view looks between vf
        tst     ,s+             and the direction to its right:
        beq     ta_1            left turn: vf = the new facing
        deca                    right turn: vf = the old facing
        anda    #3
ta_1    sta     vf
        lda     posx
        sta     vx
        lda     posy
        sta     vy
        ldd     #vdiag
        std     vtbl
        ldd     #gdiag
        std     gptr
        ldd     #thstand
        std     thptr
        jsr     R3D
        lda     vf              the compass turns half way too: the
        lsla                    diagonal between vf and its right
        inca
        inc     jrep            (this frame only: not journalled)
        jsr     Compass
        clr     jrep
        jsr     Present
        inc     skipok          (its in-between frame shown: +1)
ta_x    rts

********************************************************************
* R3D: draw the view from origin cell vx,vy, base direction vf, with
* table vtbl, band heights thptr, bands bgptr, wall colours wcptr.
********************************************************************
R3D     ldd     #DATAPG2*256+DATAPG the view work page at $C000 and
        sta     $FFA6           the data page at $E000
        stb     $FFA7
        bsr     R3Db
        jmp     MapBack         (and the screen back)
R3Db    jsr     KeyPeek
        clr     monvis          (set when a monster is drawn)
        inc     vframe          a new view: its own stamp (never 0)
        bne     r3_v
        inc     vframe
r3_v
        jsr     ToBuffer
        ldu     bgptr           ceiling and floor bands
        jsr     DrawRects
r3_ns
        bsr     SetWd
        jsr     Occlude         the faces nearer walls will hide
        bra     r3_wd
* SetWd: the world step for each camera direction (vf)
SetWd   clrb
r3_d    tfr     b,a             direction (ahead, right, back, left)
        adda    vf
        anda    #3
        ldx     #dirx
        lda     a,x
        ldx     #wdx
        sta     b,x
        tfr     b,a
        adda    vf
        anda    #3
        ldx     #diry
        lda     a,x
        ldx     #wdy
        sta     b,x
        incb
        cmpb    #4
        blo     r3_d
        rts
r3_wd   jsr     DrawGrid        dotted square edges on the floor
r3_ng
        clr     frun            faces are numbered in table order
        ldu     vtbl
r3_cell jsr     KeyPeek         (a tap during drawing)
        lda     ,u
        cmpa    #$7F
        bne     r3_c1
        jmp     DrawFoe
r3_c1   stu     cptr
        lda     ,u              world x = vx + u*ahead + v*right
        ldb     wdx
        jsr     SMul
        sta     tmp1
        lda     1,u
        ldb     wdx+1
        jsr     SMul
        adda    tmp1
        adda    vx
        sta     bwx
        lda     ,u              world y likewise
        ldb     wdy
        jsr     SMul
        sta     tmp1
        lda     1,u
        ldb     wdy+1
        jsr     SMul
        adda    tmp1
        adda    vy
        sta     bwy
        lda     bwx
        ldb     bwy
        jsr     CStat
        sta     bstat
        ldu     cptr
        lda     2,u
        sta     nface
        ldb     frun            this cell's first face's number
        stb     fcur
        addb    2,u
        stb     frun
        leax    9,u
        stx     fptr
        lda     bstat           inside rock or a closed door: nothing
        beq     r3_f            to see
        cmpa    #4
        bne     r3_nx
r3_f    tst     nface
        beq     r3_sp
        lda     fcur            hidden behind a nearer wall: skip it
        inc     fcur
        tfr     a,b
        lsrb
        lsrb
        lsrb
        anda    #7
        ldx     #bitm
        lda     a,x
        ldx     #hmask
        anda    b,x
        bne     r3_hid
        jsr     DoFace
r3_hid  ldx     fptr
        leax    12,x
        stx     fptr
        dec     nface
        bra     r3_f
r3_sp   jsr     DoSprite
r3_nx   ldu     cptr            next record
        lda     2,u
        ldb     #12
        mul
        addd    #9
        leau    d,u
        lbra    r3_cell


* CellW: A = u, B = v (cells ahead, to the right) -> A = x, B = y
CellW   sta     cwu
        stb     cwv
        ldb     wdx
        jsr     SMul
        sta     tmp1
        lda     cwv
        ldb     wdx+1
        jsr     SMul
        adda    tmp1
        adda    vx
        pshs    a
        lda     cwu
        ldb     wdy
        jsr     SMul
        sta     tmp1
        lda     cwv
        ldb     wdy+1
        jsr     SMul
        adda    tmp1
        adda    vy
        tfr     a,b
        puls    a,pc

* SMul: A = n (signed), B = -1, 0 or 1 -> A = n*B
SMul    tstb
        beq     sm_0
        bpl     sm_x
        nega
sm_x    rts
sm_0    clra
        rts

* CStat: A = x, B = y -> A = 0 open, 1 rock (or off the map),
* 2 closed door, 3 locked door, 4 open doorway
CStat   cmpa    #MAPW
        bhs     cs_1
        cmpb    #MAPW
        bhs     cs_1
        jsr     CellAddr        (X = its map cell)
        lda     ,x
        bne     cs_1
        lda     OBJ-MAP,x
        cmpa    #O_MON          a monster: what it stands on
        blo     cs_0
        lda     UNDER-MAP,x
        anda    #$0F            (a weapon's type above: UndPut)
cs_0    cmpa    #O_DOOR
        beq     cs_2
        cmpa    #O_LOCK
        beq     cs_3
        cmpa    #O_OPEN
        beq     cs_4
        clra
        rts
cs_1    lda     #1
        rts
cs_2    lda     #2
        rts
cs_3    lda     #3
        rts
cs_4    lda     #4
        rts

* StatDir: A = camera direction -> the cell that way from sx,sy:
* tx2,ty2 = where, A = its CStat
StatDir ldx     #wdx
        ldb     a,x
        addb    sx
        stb     tx2
        ldx     #wdy
        ldb     a,x
        addb    sy
        stb     ty2
        lda     tx2
        jmp     CStat

********************************************************************
* FastFace: step 1 of DoFace for a lit wall (or door) face. The rows
* every column covers (the shortest column's) are one rectangle,
* filled a row at a time with PSHU; each column then adds only its
* own top and bottom slivers and the black ceiling and floor lines,
* written straight to the screen.
********************************************************************
FastFace
        lda     2,x             all of its columns
        sta     ffxs
        ldb     3,x
        decb
        stb     ffxe
        lda     6,x             hmin: its shortest column (HtGen)
        sta     hmin
        cmpa    #2              the middle: rows 64-hmin+1 to
        blo     ff_cl           64+hmin-2, one rectangle
        lsla
        suba    #2
        sta     rh
        lda     #65
        suba    hmin
        sta     ry
        lda     ffxs
        sta     rx
        nega
        adda    ffxe
        inca
        sta     rw
        lda     wcol
        sta     rc
        jsr     FillRect
ff_cl   lda     ffxs
        sta     ccol
ff_lp   ldx     colhp           each column: its slivers
        ldb     ccol
        lda     b,x
        sta     colh
        lda     #64             top: the black line at 64-h,
        suba    colh            then h-hmin rows of wall
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     ccol
        abx
        clr     ,x
        leax    STRIDE,x
        lda     colh
        suba    hmin
        sta     fwcnt
        sta     rcount
        lda     wcol
        jsr     fr_v96
        lda     #63             bottom: h-hmin rows of wall from
        adda    hmin            64+hmin-1, then the black line
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     ccol
        abx
        lda     fwcnt
        sta     rcount
        ldb     #STRIDE
        mul
        leau    d,x
        clr     ,u
        lda     wcol
        jsr     fr_v96
        inc     ccol
        lda     ccol
        cmpa    ffxe
        bls     ff_lp
        jmp     fc_s2

********************************************************************
* VisMark: the map's fog. Your square and the eight round you are
* always seen; ahead, each square of vistab (made by gen3d.py) within
* the light that has a clear line of sight: every square on one of
* its lines is open (floor or an open doorway). Walls block the view.
********************************************************************
VisMark lda     #DATAPG         (vistab is in the view data page)
        sta     $FFA7
        lda     posx            you see your own square
        ldb     posy
        jsr     Seen
        ldb     #7              and the walls and doors all round you
r3_nb   pshs    b               (diagonals too) go on the map, light
        ldx     #nb8x           or not
        lda     b,x
        adda    posx
        ldx     #nb8y
        ldb     b,x
        addb    posy
        pshs    d
        jsr     CStat
        tsta
        puls    d
        beq     r3_nb1
        jsr     Seen
r3_nb1  puls    b
        decb
        bpl     r3_nb
* then the squares ahead that are in line of sight and lit:
        ldd     #vistab         line of sight and in the light
        std     vmp
vm_lp   ldu     vmp
        lda     ,u
        cmpa    #$80
        lbeq    vm_x
        cmpa    light           beyond the light: skip
        bhi     vm_sk
        ldb     1,u             the square itself
        jsr     CellW
        std     vmsq
        jsr     CStat
        cmpa    #4
        beq     vm_op
        tsta
        beq     vm_op
        ldu     vmp             a wall or door: as far as the light;
        lda     ,u              at its edge, only facing a lit square
        cmpa    light           (one nearer, open)
        blo     vm_ln
        deca
        ldb     1,u
        jsr     CellW
        jsr     CStat
        cmpa    #4
        beq     vm_ln
        tsta
        beq     vm_ln
        bra     vm_sk
vm_op   ldu     vmp             open floor: only nearer than the edge
        lda     ,u              of the light
        cmpa    light
        bhs     vm_sk
vm_ln   ldu     vmp             try each line of sight
        lda     2,u
        sta     vmn
        leau    3,u
vm_l1   lda     ,u+             its length
        sta     vmc
        beq     vm_see
vm_l2   lda     ,u              each square it crosses must be open
        ldb     1,u
        pshs    u
        jsr     CellW
        jsr     CStat
        puls    u
        leau    2,u
        cmpa    #4
        beq     vm_l3
        tsta
        bne     vm_bl
vm_l3   dec     vmc
        bne     vm_l2
vm_see  ldd     vmsq            a clear line: it is seen
        jsr     Seen
        bra     vm_sk
vm_bl   dec     vmc             blocked: skip the rest of this line
        beq     vm_bn
        leau    2,u
        bra     vm_bl
vm_bn   dec     vmn             and try the next
        bne     vm_l1
vm_sk   ldu     vmp             next square: skip its lines
        lda     2,u
        sta     vmn
        leau    3,u
vm_s1   lda     ,u+
        lsla
        leau    a,u
        dec     vmn
        bne     vm_s1
        stu     vmp
        lbra    vm_lp
vm_x    jmp     MapBack         (the screen back at $E000)

********************************************************************
* DoFace: face record fptr of cell bwx,bwy
********************************************************************
DoFace  ldx     fptr
        lda     bwx
        sta     sx
        lda     bwy
        sta     sy
        lda     ,x
        anda    #3
        jsr     StatDir
        sta     fkind
        lda     tx2             remember the neighbour
        sta     nwx
        lda     ty2
        sta     nwy
        lda     fkind
        beq     df_no           open: no face
        cmpa    #4
        bne     df_go
        lda     bstat           a doorway is framed only seen from
        cmpa    #4              outside it
        bne     df_go
df_no   rts
df_go   ldx     fptr
        lda     1,x             the face's shade band (bits 4-6)
        lsra
        lsra
        lsra
        lsra
        anda    #7
        cmpa    light           beyond the torch's reach and the one
        bhi     df_no           square of outline past it: dark
        ldy     wcptr
        lda     a,y
        sta     wcol
df_dk
df_dw   ldd     4,x             its column heights
        std     colhp
        lda     2,x
        sta     ccol
        clr     rlen
        tst     wcol            a lit wall or door face: fast path
        beq     fc_lp
        lda     fkind
        cmpa    #4
        lbne    FastFace
* 1) the wall, column by column; columns alike are filled together
fc_lp   jsr     ColH            colh = this column's half height
        lda     wcol
        sta     qcol
        lda     #64             top row
        suba    colh
        sta     qtop
        lda     colh            full height: 2h rows
        lsla
        sta     qhgt
        lda     #1              black lines at ceiling and floor,
        tst     wcol            or dots in the dark
        bne     fc_1
        lda     #2
fc_1    sta     qmode
        lda     fkind           a doorway column: only the wall above
        cmpa    #4              it (h - h/2 rows)
        bne     fc_2
        jsr     InDoor
        beq     fc_2
        lda     colh
        lsra
        nega
        adda    colh
        sta     qhgt
        inc     qmode           top line only
        inc     qmode
fc_2    jsr     RunCol
fc_nx   inc     ccol
        lda     ccol
        ldx     fptr
        cmpa    3,x
        blo     fc_lp
        jsr     Flush

* 2) a door or a doorway's wood, over its columns
fc_s2   lda     fkind
        cmpa    #2
        lblo    fc_cor
        ldx     fptr
        lda     8,x
        sta     ccol
fd_lp   ldx     fptr
        lda     ccol
        cmpa    9,x
        lbhs    fd_end
        ldx     colhp
        lda     a,x
        sta     colh
        tst     wcol            in the dark: only a dotted outline
        bne     fd_lit          (DkDoor, in the data page)
        jsr     DkDoor
        lbra    fd_nx
fd_lit  lda     colh
        lsra
        sta     tmp1
        nega
        adda    #64
        sta     qtop            the door's top: h/2 above the middle
        clr     qmode
        lda     fkind           a closed door: a black line on top
        cmpa    #4
        beq     fd_q
        lda     #3
        sta     qmode
fd_q
        lda     #$EE
        sta     qcol
        jsr     DEdge
        sta     tmp2
        lda     fkind
        cmpa    #4
        beq     fd_dw
        lda     colh            door: down to the floor line, black at
        adda    tmp1            its edges, else wood
        deca
        jsr     min1
        sta     qhgt
        lda     tmp2            edges: a one-pixel black line on the
        beq     fd_run          outer side of the byte
        ldb     #$0E
        cmpa    #1
        beq     fd_e
        ldb     #$E0
fd_e    stb     qcol
        bra     fd_run
fd_dw   lda     colh            doorway: a post at its edges, else
        adda    tmp1            just the lintel
        sta     qhgt
        tst     tmp2
        bne     fd_run
        lda     colh
        lsra
        lsra
        lsra
        jsr     min1
        sta     qhgt
fd_run  jsr     RunCol
fd_nx   inc     ccol
        lbra    fd_lp
fd_end  jsr     Flush
        jsr     DoorBits        window, knob, keyhole (data page)
* 3) corner lines. Left end: unless the wall carries on flat.
fc_cor  ldx     fptr
        lda     ,x
        bita    #4
        beq     cn_r
        lda     1,x
        anda    #3
        jsr     Corner
        clr     cside
        tst     asol
        beq     cn_l1
        tst     bsol
        bne     cn_l1
        tst     wcol            the wall carries on flat: a dotted
        beq     cn_r            seam where the squares meet (lit only)
        ldx     fptr
        lda     2,x
        jsr     Seam
        bra     cn_r
cn_l1   clr     cside
        ldx     fptr
        lda     2,x
        tfr     a,b
        jsr     CLine
cn_r    ldx     fptr            right end: only an outside corner
        lda     ,x              (an inside corner gets its line from
        bita    #8              the other wall's left end)
        beq     cn_x
        lda     1,x
        lsra
        lsra
        anda    #3
        jsr     Corner
        lda     asol
        ora     bsol
        bne     cn_x
        clr     cside           (the line goes on the first pixel past
        ldx     fptr            the face, the same pixel a wall starting
        lda     3,x             there would use: never two side by
        cmpa    #VIEWW          side)
        bhs     cn_x
        tfr     a,b
        decb
        jmp     CLine
cn_x    rts

* InDoor: Z clear if column ccol is in the door's columns
InDoor  ldx     fptr
        lda     ccol
        cmpa    8,x
        blo     id_n
        cmpa    9,x
        bhs     id_n
        lda     #1
        rts
id_n    clra
        rts

* RunCol: column ccol, rows qtop.. (qhgt), colour qcol, lines qmode
* (0 none, 1 black top and bottom, 2 dotted top and bottom, 3 black
* top, 4 dotted top). Joins the run of columns before it when they
* match, else draws that run first.
RunCol  lda     rlen
        beq     rc_new
        adda    rs
        cmpa    ccol
        bne     rc_fl
        ldd     qtop
        cmpd    rtop
        bne     rc_fl
        ldd     qcol
        cmpd    rcolr
        bne     rc_fl
        inc     rlen
        rts
rc_fl   jsr     Flush
rc_new  lda     ccol
        sta     rs
        ldd     qtop
        std     rtop
        ldd     qcol
        std     rcolr
        lda     #1
        sta     rlen
        rts

* Flush: draw the run of columns waiting, if any
Flush   lda     rlen
        lbeq    fl3_x
        lda     rs
        sta     rx
        lda     rlen
        sta     rw
        ldd     rtop
        sta     ry
        stb     rh
        lda     rcolr
        sta     rc
        jsr     FillRect
        lda     rmode
        beq     fl3_d
        ldb     #1
        stb     rh
        clr     rc
        cmpa    #2
        beq     fl3_dt
        cmpa    #4
        beq     fl3_dt
        jsr     FillRect        black lines
        lda     rmode
        cmpa    #1
        bne     fl3_d
        lda     rtop
        adda    rhgt
        deca
        sta     ry
        jsr     FillRect
        bra     fl3_d
fl3_dt  lda     #DASHC          dotted lines
        sta     rc
        jsr     HDash
        lda     rmode
        cmpa    #2
        bne     fl3_d
        lda     rtop
        adda    rhgt
        deca
        sta     ry
        lda     rlen
        sta     rw
        jsr     HDash
fl3_d   clr     rlen
fl3_x   rts

* ColH: A = colh = half height of column ccol (1-64), from the
* face's table (HtGen); X = fptr
ColH    ldx     colhp
        ldb     ccol
        lda     b,x
        sta     colh
        ldx     fptr
        rts

* DEdge: A = 1 if column ccol is the door's left edge, 2 its right
* edge (when in view), else 0
DEdge   ldx     fptr
        ldb     ccol
        cmpb    8,x
        bne     de_1
        lda     ,x
        bita    #$10
        bne     de_y
de_1    incb
        cmpb    9,x
        bne     de_n
        lda     ,x
        bita    #$20
        bne     de_r
de_n    clra
        rts
de_y    lda     #1
        rts
de_r    lda     #2
        rts

* Corner: A = camera direction along the face towards one end.
* bsol = 1 if the cell that way from this cell is rock or a closed
* door; asol = 1 if the cell that way from the neighbour is (or is
* an open doorway, whose frame lies flat with the wall).
Corner  pshs    a
        lda     bwx
        sta     sx
        lda     bwy
        sta     sy
        lda     ,s
        jsr     StatDir
        clrb
        tsta
        beq     co_1
        cmpa    #4
        beq     co_1
        incb
co_1    stb     bsol
        lda     nwx
        sta     sx
        lda     nwy
        sta     sy
        puls    a
        jsr     StatDir
        clrb
        tsta
        beq     co_2
        incb
co_2    stb     asol
        rts

* CLine: corner line in column A, one pixel wide, as tall as column
* B of the face: the left pixel of the byte at a face's left end, and
* of the byte just past its right end (cside 0). Black, or dashed dark grey in the dark.
CLine   sta     rx              B = the column whose height it takes
        ldx     colhp
        lda     b,x
        sta     colh
        ldb     #64
        subb    colh
        stb     ry
        ldb     colh
        lslb
        stb     rh
        lda     ry              X = the top of the line
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     rx
        abx
        lda     #$0F            keep the right pixel, draw the left
        ldb     #$50
        tst     cside
        beq     cl_1
        lda     #$F0            keep the left, draw the right
        ldb     #$05
cl_1    sta     cmask
        stb     cval
        tst     wcol
        beq     cl_dk0
cl_lit  lda     ,x
        anda    cmask
        sta     ,x
        leax    STRIDE,x
        dec     rh
        bne     cl_lit
        rts
cl_dk0  clrb                    dots: 1 row on, 3 off
cl_dk   cmpb    #1
        bhs     cl_d2
        lda     ,x
        anda    cmask
        ora     cval
        sta     ,x
cl_d2   incb
        andb    #3
        leax    STRIDE,x
        dec     rh
        bne     cl_dk
        rts

* Seam: dotted one-pixel line down the left pixel of column A of
* this face (where two squares of a flat wall meet): every other row
Seam    sta     rx
        ldx     colhp
        lda     a,x
        sta     colh
        deca                    (h-1)/2 dots, every 4th row from 65-h
        lsra                    (not over the ceiling and floor lines)
        sta     rh
        beq     se_x
        lda     #65
        suba    colh
        ldb     #STRIDE
        mul
        addd    fbase
        tfr     d,x
        ldb     rx
        abx
se_lp   lda     ,x
        anda    #$0F
        sta     ,x
        leax    STRIDE*4,x
        dec     rh
        bne     se_lp
se_x    rts

********************************************************************
* HtGen: at start-up, work out each face's column half heights from
* its 8.8 first height and step (as ColH once did, every frame) into
* htbuf, and put in its record (bytes 4-7) instead: the table's
* address less its first column, and its shortest column.
********************************************************************
HtGen   ldy     #htbuf
        ldu     #vstand
        bsr     ht_tbl
        ldu     #vhalf
        bsr     ht_tbl
        ldu     #vdiag
ht_tbl  lda     ,u              each cell: u, v, faces, 6 sprite bytes
        cmpa    #$7F
        beq     ht_x
        lda     2,u
        sta     htn
        leau    9,u
ht_f    tst     htn
        beq     ht_tbl
        dec     htn
        sty     htst            this face: its table starts here
        ldd     4,u
        std     hcur
        lda     #64
        sta     hmin
        lda     3,u             its columns
        suba    2,u
        sta     htc
        beq     ht_d
ht_c    ldd     hcur            (hcur + $80) / 256, 1-64
        addd    #$80
        cmpa    #64
        bls     ht_1
        lda     #64
ht_1    tsta
        bne     ht_2
        inca
ht_2    sta     ,y+
        cmpa    hmin
        bhs     ht_3
        sta     hmin
ht_3    ldd     hcur
        addd    6,u
        std     hcur
        dec     htc
        bne     ht_c
ht_d    ldb     2,u             the record: the table less its first
        clra                    column, and the shortest
        std     tmpw
        ldd     htst
        subd    tmpw
        std     4,u
        lda     hmin
        sta     6,u
        clr     7,u
        leau    12,u
        bra     ht_f
ht_x    rts

********************************************************************
* GridGen: at start-up, expand the grids' segments (end points) into
* their dots, every 4 pixels along the longer axis: per segment band,
* squares, count, then floor and ceiling screen offsets per dot (bit
* 15: the right pixel). In the view data page, mapped at $E000 here.
********************************************************************
GridGen ldd     #DATAPG2*256+DATAPG
        sta     $FFA6
        stb     $FFA7
        jsr     HtGen
        ldx     #gsstand
        ldy     #gstand
        bsr     gg_one
        ldx     #gshalf
        ldy     #ghalf
        bsr     gg_one
        ldx     #gsdiag
        ldy     #gdiag
        bsr     gg_one
        jmp     MapBack
gg_one  lda     ,x
        sta     ,y
        cmpa    #$FF
        lbeq    gg_x
        ldd     1,x             the two squares
        std     1,y
        ldd     3,x
        std     3,y
        clr     ggdx            dx, dy: sizes (0-191) and signs
        lda     7,x             (ggdx/ggdy set: going back)
        suba    5,x
        bcc     gg_1
        nega
        inc     ggdx
gg_1    sta     ggax
        clr     ggdy
        ldb     8,x
        subb    6,x
        bcc     gg_2
        negb
        inc     ggdy
gg_2    stb     ggay
        cmpa    ggay            n = the larger size
        bhs     gg_3
        lda     ggay
gg_3    sta     ggn
        lsra                    count = n/4 + 1
        lsra
        inca
        sta     5,y
        sta     ggc
        lda     5,x
        sta     ggx0
        lda     6,x
        sta     ggy0
        pshs    x
        leay    6,y
        clr     ggi
gg_dot  ldb     ggax            x = x0 +- (|dx|*i + n/2) / n
        bsr     gg_st
        tst     ggdx
        beq     gg_4
        negb
gg_4    addb    ggx0
        stb     ggx
        ldb     ggay            y likewise
        bsr     gg_st
        tst     ggdy
        beq     gg_5
        negb
gg_5    addb    ggy0
        stb     ggy
        lda     ggy             floor: y*160 + x/2 (+ $8000: right)
        bsr     gg_off
        std     ,y++
        lda     #127            ceiling: (127-y)*160 + x/2
        suba    ggy
        bsr     gg_off
        std     ,y++
        lda     ggi
        adda    #4
        sta     ggi
        dec     ggc
        bne     gg_dot
        puls    x
        leax    9,x
        lbra    gg_one
gg_x    rts
* gg_st: B = |d| -> B = (|d|*i + n/2) / n (0 if n = 0)
gg_st   lda     ggi
        mul
        std     ggt
        ldb     ggn
        lsrb
        clra
        addd    ggt
        std     ggt
        clr     ggq
        tst     ggn
        beq     gs_x
gs_dv   ldd     ggt             (by repeated subtraction: start-up
        subd    ggz             only; ggz:ggn is n as 16 bits)
        bcs     gs_x
        std     ggt
        inc     ggq
        bra     gs_dv
gs_x    ldb     ggq
        rts
* gg_off: A = row -> D = row*160 + x/2, bit 15 if x is odd
gg_off  ldb     #160
        mul
        std     ggt
        ldb     ggx
        lsrb
        clra
        addd    ggt
        std     ggt
        lda     ggx
        anda    #1
        beq     go_x
        lda     ggt
        ora     #$80
        sta     ggt
go_x    ldd     ggt
        rts

********************************************************************
* DrawGrid: the edges of the squares on the floor, and mirrored on
* the ceiling, as dotted black lines, from list gptr: per segment the
* band it lies in, the two squares it lies between (cells ahead and
* right), the number of dots and their screen offsets (precomputed by
* gen3d.py); only lit parts between squares with open floor.
********************************************************************
DrawGrid jsr     KeyPeek
        ldu     gptr
dg_lp   lda     ,u
        cmpa    #$FF
        beq     dg_x
        ldb     ,u              lit?
        ldx     wcptr
        tst     b,x
        beq     dg_nx
        lda     1,u             and on open floor (either square)?
        ldb     2,u
        jsr     CellW
        jsr     CStat
        tsta
        beq     dg_go
        cmpa    #4
        beq     dg_go
        lda     3,u
        ldb     4,u
        jsr     CellW
        jsr     CStat
        tsta
        beq     dg_go
        cmpa    #4
        bne     dg_nx
dg_go   lda     5,u             the dots: floor and ceiling
        sta     dlcnt
        leau    6,u
dg_dl   ldd     ,u++
        bsr     DDot
        ldd     ,u++
        bsr     DDot
        dec     dlcnt
        bne     dg_dl
        bra     dg_lp
dg_nx   lda     5,u             skip its dots
        ldb     #4
        mul
        addd    #6
        leau    d,u
        bra     dg_lp
dg_x    rts

* DDot: D = screen offset of a dot (bit 15: the right pixel): black
DDot    bmi     dd_r
        addd    fbase
        tfr     d,x
        lda     ,x
        anda    #$0F
        sta     ,x
        rts
dd_r    anda    #$7F
        addd    fbase
        tfr     d,x
        lda     ,x
        anda    #$F0
        sta     ,x
        rts

* DrawFoe: your square has room for a monster on each side (foeo,
* by map direction): the one on the side you face stands just in
* front of you
DrawFoe ldd     vtbl            seen only standing, facing its side
        cmpd    #vstand
        bne     dfo_x
        lda     posx            the stairs, if you stand on them: at
        ldb     posy            your feet, where a monster in your
        jsr     GetObj          square would stand (in front of it)
        cmpa    #O_STAIR
        bne     dfo_m
        bsr     dfo_c
        ldu     #obstair
        lda     #12
        sta     fihgt
        ldb     #8
        jsr     FloorItem
dfo_m   ldx     #foeo
        ldb     vf
        lda     b,x
        beq     dfo_x
        sta     oitem
        bsr     dfo_c
        inc     monvis
        lda     oitem
        anda    #$0F
        jmp     DrawMon
dfo_x   rts
* dfo_c: the place in your square (sclose) as the sprites' cell
dfo_c   ldx     #sclose
        lda     ,x
        sta     ccx
        ldd     1,x
        std     cbot
        ldd     3,x
        std     cft
        clr     cdark           (your own square is lit while the
        ldx     wcptr           torch burns)
        tst     ,x
        bne     dfc_x
        inc     cdark
dfc_x   rts

********************************************************************
* DoSprite: what stands in cell bwx,bwy (record cptr): stairs, key,
* known trap, torch, weapon or a monster. In the dark only the
* gleam of eyes (gold parts) shows.
********************************************************************
DoSprite
        ldu     cptr
        lda     3,u
        cmpa    #$80
        lbeq    qsp_x
        sta     ccx
        ldb     8,u
        cmpb    light           (no further than the walls show)
        lbhi    qsp_x
        ldx     wcptr
        clr     cdark
        tst     b,x
        bne     qsp_1
        inc     cdark
qsp_1
qsp_sn  ldd     4,u             bottom row, cell width
        std     cbot
        ldd     6,u             floor strip
        std     cft
        lda     bwx
        ldb     bwy
        jsr     GetObj
        sta     oitem
        tst     cdark
        lbne    qsp_mon
        cmpa    #O_STAIR
        bne     qsp_1b
        ldu     #obstair
        lda     #12
        sta     fihgt
        ldb     #8
        jmp     FloorItem
qsp_1b   cmpa    #O_KEY
        bne     qsp_2
        ldu     #obkey
        lda     #12
        sta     fihgt
        ldb     #4
        jmp     FloorItem
qsp_2    ldu     #obtrap
        cmpa    #O_KTRAP
        beq     qsp_2t
        ldu     #obpsn
        cmpa    #O_KPTRP
        beq     qsp_2t
        ldu     #obtel
        cmpa    #O_KTTRP
        bne     qsp_3
qsp_2t   lda     #20
        sta     fihgt
        ldb     #8
        jmp     FloorItem
qsp_3    cmpa    #O_TORCH
        bne     qsp_4
        ldu     #obtorch
        lda     #18
        sta     fihgt
        ldb     #5
        jmp     FloorItem
qsp_4    cmpa    #O_POT
        bne     qsp_4w
        ldu     #obpot
        lda     #24
        sta     fihgt
        ldb     #4
        jmp     FloorItem
qsp_4w   cmpa    #O_WPN
        bne     qsp_mon
        lda     bwx             which weapon (its type is in MHP)
        ldb     bwy
        jsr     CellAddr
        ldb     MHP-MAP,x
        lslb
        ldx     #obwpn
        ldu     b,x
        lda     #12
        sta     fihgt
        ldb     #5
        jmp     FloorItem
obwpn   fdb     obdagr,obswrd,obaxe
qsp_mon lda     oitem
        cmpa    #O_MON
        blo     qsp_x
        anda    #$0F
        cmpa    #WRAITH         a wraith shows only a square away
        bne     qsp_m1
        ldu     cptr
        ldb     1,u
        bpl     qsp_m0
        negb
qsp_m0  addb    ,u
        cmpb    #1
        bhi     qsp_x
qsp_m1  inc     monvis
        jmp     DrawMon
qsp_x    rts

********************************************************************
* DrawMon: monster type A standing in the middle of the cell (cbot,
* cwid, ccx from DoSprite). Its box is kw/16 of a cell wide and kh/4
* of that tall; the shape is drawn in it.
********************************************************************
DrawMon sta     mtyp
        ldx     #mcolor
        lda     a,x
        sta     sprc
        ldx     #montab         kw, kh, shape
        ldb     mtyp
        lslb
        lslb
        abx
        lda     cwid
        ldb     ,x
        mul
        lsra                    D/16
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        tfr     b,a
        jsr     min1
        sta     gw
        ldb     1,x             height = width * kh / 4
        mul
        lsra
        rorb
        lsra
        rorb
        tstb
        bne     dmo_1
        incb
dmo_1   stb     gh
        ldu     2,x
        ldb     gw
        lsrb
        jsr     SetGX
        tst     aframe          idle animation: every other half
        beq     dmo_3           second it crouches a little (feet
        lda     gh              stay on the floor)
        lsra
        lsra
        lsra
        inca
        nega
        adda    gh
        jsr     min1
        sta     gh
dmo_3   lda     cbot            standing on the floor line
        inca
        suba    gh
        bcc     dmo_2
        clra
dmo_2   sta     gy
        bra     DrawShapeV

* FloorItem: shape U, B = width in 16ths of a cell, lying in the
* middle of the cell's floor strip
FloorItem
        lda     cwid
        mul
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        tfr     b,a
        jsr     min1
        sta     gw
        lda     cfh             fihgt/16 of the strip deep, standing
        ldb     fihgt           on the floor 7/8 of the way down it
        mul
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        lsra
        rorb
        tfr     b,a
        jsr     min1
        sta     gh
        ldb     gw
        lsrb
        jsr     SetGX
        lda     cfh
        lsra
        lsra
        lsra
        nega
        adda    cfh
        adda    cft
        suba    gh
        sta     gy
        bra     DrawShapeV

* SetGX: gxw = ccx (signed) - B
SetGX   clr     tmpw
        stb     tmpw+1
        ldb     ccx
        sex
        subd    tmpw
        std     gxw
        rts

********************************************************************
* DrawShape: draw shape U scaled into the box gx,gy,gw,gh. A shape
* is a list of rectangles x0,y0,x1,y1 (16ths of the box, stored
* times 16) and a colour; $01 = the monster's colour, $FF ends it.
* In the dark (cdark) only the gold/yellow ($BB) parts are drawn.
* DrawShapeV: the same in the 3D view, with gxw a signed column;
* parts are clipped to the view.
********************************************************************
DrawShape
        clra
        ldb     gx
        std     gxw
        ldd     #160
        std     xlimw
        lda     #255
        sta     ylim
        bra     sh_lp
DrawShapeV
        ldd     #VIEWW
        std     xlimw
        lda     #VIEWH
        sta     ylim
sh_lp   lda     ,u
        cmpa    #$FF
        lbeq    sh_x
        lda     4,u
        cmpa    #$01
        bne     sh_1
        lda     sprc
sh_1    tst     cdark
        beq     sh_2
        cmpa    #$BB
        lbne    sh_nx
sh_2    sta     rc
        lda     gw              x0
        ldb     ,u
        mul
        tfr     a,b
        clra
        addd    gxw
        std     sx0
        lda     gw              width x1 - x0, at least 1
        ldb     2,u
        mul
        tfr     a,b
        clra
        addd    gxw
        subd    sx0
        tstb
        bne     sh_3
        incb
sh_3    std     rwd
        ldd     sx0             clip on the left...
        bpl     sh_4
        addd    rwd
        lble    sh_nx
        std     rwd
        ldd     #0
        std     sx0
sh_4    ldd     sx0             ...and on the right
        cmpd    xlimw
        lbge    sh_nx
        addd    rwd
        subd    xlimw
        ble     sh_5
        std     tmpw
        ldd     rwd
        subd    tmpw
        std     rwd
sh_5    lda     sx0+1
        sta     rx
        lda     rwd+1
        sta     rw
        lda     gh              y0
        ldb     1,u
        mul
        adda    gy
        sta     ry
        cmpa    ylim
        bhs     sh_nx
        lda     gh              y1 - y0
        ldb     3,u
        mul
        adda    gy
        suba    ry
        jsr     min1
        sta     rh
        adda    ry              clip at the bottom
        bcs     sh_6
        cmpa    ylim
        bls     sh_7
sh_6    lda     ylim
        suba    ry
        sta     rh
sh_7    pshs    u
        jsr     FillRect
        puls    u
sh_nx   leau    5,u
        lbra    sh_lp
sh_x    rts

min1    tsta                    A = max(A, 1)
        bne     mn_x
        inca
mn_x    rts
********************************************************************
* Redraw: the 3D view, or the map when map mode is on
********************************************************************
Redraw  tst     mapmode
        bne     rd_map
        jmp     DrawView
rd_map  inc     vframe          the map: first look around, so what
        bne     rd_m1           you pass is seen
        inc     vframe
rd_m1   jsr     SetShade
        lda     posx
        sta     vx
        lda     posy
        sta     vy
        lda     facing
        sta     vf
        jsr     SetWd
        jsr     VisMark
        jsr     DrawMap
        ldu     #mapedge        then frame it
        jmp     DrawRects

