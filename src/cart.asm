********************************************************************
* CART.ASM - ROM pack loader for DUNGEON
* The CoCo 3 autostarts a cartridge at $C000. This unpacks the game
* (assembled for $0E00, plus its font block at $5C00 and its view
* data, which loads at $6000: physical page $3B) into RAM and
* jumps to it; the game then switches the machine to all-RAM mode
* itself.
*
* The build (tools/mkimages.py) packs each block with LZSS
* (tools/lzss.py) and appends the three streams after "payload".
* A stream is a control byte, then 8 items, high bit first:
*   bit 0: one literal byte
*   bit 1: a match, two bytes hhhhLLLL oooooooo: copy LLLL+3 bytes
*          from hhhhoooooooo bytes back in the output; offset 0 ends
*          the stream.
********************************************************************
ZCTL    equ     $5FF0           control byte being shifted out
ZCNT    equ     $5FF1           items left under it
ZLEN    equ     $5FF2           bytes left to copy in a match
ZOFF    equ     $5FF3           match offset (2 bytes)

        org     $C000
cstart  orcc    #$50
        lda     #$C4            MC3 off: $FE00-$FEFF shows the pack's
        sta     $FF90           ROM, not the constant RAM page (BASIC
*                               turns it on for its vectors), so the
*                               last 256 bytes of the pack can be read
*                               (interrupts are off; the game sets
*                               $FF90 itself when it starts)
        lds     #$5FF0          (stack and unpacker variables up in
*                               the game's stack page, clear of it)
        ldx     #payload
        ldu     #LOADADR
        bsr     Unpack
        ldu     #LOADADR2       second block (the font), whose
        bsr     Unpack          stream follows the first
        ldu     #LOADADR3       third: the view data, into the RAM
        bsr     Unpack          at $6000 (page $3B), where it stays
        jmp     EXECADR

* Unpack: stream at X -> output at U. Returns X past the stream.
Unpack
uz_ctl  lda     ,x+             next control byte
        sta     ZCTL
        lda     #8
        sta     ZCNT
uz_bit  lsl     ZCTL            next item: literal or match?
        bcs     uz_mat
        lda     ,x+             literal
        sta     ,u+
uz_nx   dec     ZCNT
        bne     uz_bit
        bra     uz_ctl
uz_mat  lda     ,x              length
        anda    #$0F
        adda    #3
        sta     ZLEN
        lda     ,x+             offset
        lsra
        lsra
        lsra
        lsra
        ldb     ,x+
        std     ZOFF
        beq     uz_end          offset 0: end of the stream
        tfr     u,d             copy from U - offset
        subd    ZOFF
        tfr     d,y
uz_cp   lda     ,y+
        sta     ,u+
        dec     ZLEN
        bne     uz_cp
        bra     uz_nx
uz_end  rts
payload
        end     cstart
