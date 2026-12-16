********************************************************************
* More of the player, copied to LOW2 at start: playing samples. It
* loads with the view data (at $6000, before that is copied to its
* page), so it takes no room from the one-shot area.
* Always mapped, and never in the samples' window ($2000-$3FFF).
********************************************************************
low2img
        phase   LOW2
* PcmTry: A = a sound: if it has a sample (pcmof), play that (at
* full volume) and return carry set; else carry clear. A blow that lands is a chop, a
* clank on bone (skeletons), a clang on armour (orcs); footsteps take
* turns. Called by Sfx.
PcmTry  pshs    d,x,cc
        ldx     #pcmof
        ldb     a,x
        beq     pt_no
        cmpb    #1
        bne     pt_go
        lda     mtype
        cmpa    #4
        bne     pt_1
        ldb     #3
pt_1    cmpa    #5
        bne     pt_go
        ldb     #2
pt_go   cmpb    #7              a footstep: left, right, left...
        bne     pt_g1
        lda     steps
        lsra
        bcc     pt_g1
        incb
pt_g1   clr     pvol
        bsr     PcmPlay
        puls    cc,d,x
        orcc    #1
        rts
pt_no   puls    cc,d,x
        andcc   #$FE
        rts

* PcmPlay: play sample B (from 1) at volume pvol (0 loudest-3)
pp_off  rts
PcmPlay tst     <fquiet         (sound off, N: no samples either; the
        bne     pp_off          growls and wake noises came here)
        pshs    d,x,y,cc
        lda     pvol            its volume table, at the page's end
        ldb     #64             ($3F00 + 64 x volume)
        mul
        stb     <fvlo
        ldb     2,s             (B, as it came)
        jsr     SndStop         (what's playing stops now: FirqP
*                               doesn't run, nor map its page, after;
*                               interrupts stay on while the page is
*                               at $2000: nothing they use is there)
        lda     #PCMPG          its page, start, end and period in
        sta     $FFA1           lines, from the table in the first page
        lda     #7
        mul
        addd    #$2000-3
        tfr     d,x
        lda     ,x+
        sta     fpg
        ldd     ,x              its start, patched into FirqP
        std     fp_ld+1
        lda     5,x
        ldb     #$39
        stb     $FFA1
        ldb     #1
        stb     fpcm
        clr     fvol            (a sound cut short is over)
        clr     fvol2
        ldx     #FirqP          the FIRQ for samples, from the next
        ldy     #FirqPT         VBORD
        jsr     SndQ
        puls    cc,d,x,y,pc

* Growl: once a VBL (Idle): now and then the nearest monster within
* 7 steps makes its noise, quieter the farther it is (GrowlD, in the
* view data page)
Growl   dec     gcd
        bne     gr_x
        lda     #DATAPG
        sta     $FFA7
        jsr     GrowlD
        jmp     MapBack
gr_x    rts
* WakeSnd: A = a monster's object byte: it has just woken to hunt
* you, and makes its noise, loud (keeps all)
WakeSnd pshs    d
        anda    #$0F
        tfr     a,b
        addb    #11
        clr     pvol
        jsr     PcmPlay
        puls    d,pc
* FirqP: the FIRQ while a sample plays, one level each time. The
* sample's page goes in at $2000 for a moment (this is never what was
* interrupted: it runs below the stack); its address and its volume
* table entry are patched into the instructions themselves, so only D
* is used. A level is 0-63; $80 ends the sample.
FirqP   std     <fsv
        lda     $FF93           acknowledge the timer
        anda    #$3F            (bits 6-7 aren't flags)
        cmpa    #$20            (anything else: FqSlow)
        lbne    FqSlow
FirqPT  dec     scnt            the next event is the split's?
        bne     fp_go
        ldd     splv
        std     $FEF5
fp_go   lda     <fpg
        sta     $FFA1
fp_ld   ldb     $2000           the next level (address patched)
        bmi     fp_end
        addb    <fvlo           through the volume table
        stb     fp_tb+2
fp_tb   lda     $3F00           (low byte patched)
        sta     $FF20
        lda     #$39
        sta     $FFA1
        inc     fp_ld+2         on to the next
        bne     fp_x
        inc     fp_ld+1
fp_x    ldd     <fsv
        rti
fp_end  lda     #$39            the end: the program's page back,
        sta     $FFA1           the DAC to its middle, and no sound
        lda     #$80            from here (SndEnd)
        sta     $FF20
        clr     <fpcm
        jmp     SndEnd
* Sense: now and then (1 in 8 after a move) a hidden trap or a secret
* door next to you gives itself away as a feeling, without saying
* where: search to find it.
Sense   lda     #8
        jsr     RandN
        tsta
        bne     sn_x9
        clr     gdir
sn_lp9   ldb     gdir
        ldx     #dirx
        lda     b,x
        adda    posx
        ldx     #diry
        ldb     b,x
        addb    posy
        jsr     GetObj
        ldx     #m_draft
        cmpa    #O_SECRT
        beq     sn_say9
        ldx     #m_uneasy
        cmpa    #O_TRAP
        beq     sn_say9
        inc     gdir
        lda     gdir
        cmpa    #4
        blo     sn_lp9
sn_x9    rts
sn_say9  lda     #10
        jmp     LogLine
m_draft fcc     "You feel a faint draft."
        fcb     0
m_uneasy fcc    "Something feels wrong here."
        fcb     0
pvol    fcb     0               the next sample's volume (0-3)
* for saving: what Disk BASIC's disk routine keeps in RAM ($097E-$0989:
* where each drive's head is, its NMI's return...), the jump to its NMI
* handler (from $0109, where BASIC's vector at $FEFD leads) and the
* drive the game came from, as they were at start
dbstash rmb     12
dbnmi   rmb     3
dbdrv   rmb     1
dskok   fcb     0               Disk BASIC was there at start
* Go36: jump to X in the save page (the view work page at $E000)
Go36    ldb     #DATAPG2
        stb     $FFA7
        jmp     ,x
gcd     fcb     120             1/60 s to the next growl
low2top
        dephase
low2end
dataend

