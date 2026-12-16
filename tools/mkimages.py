import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from paths import SRC, OUT
from lwasm import assemble, assemble_file
mem,S,exe=assemble_file(SRC+'dungeon.asm')
# the boot (DUNGEON.BIN, what LOADM loads) is apart: it loads the rest
bt0,bt1=S['BOOTORG'],S['bootend']
boot=bytes(mem.pop(a) for a in range(bt0,bt1))
assert bt1<=0x6000 and S['imgend']<=bt0, 'the boot must sit between the one-shot area and $6000'
n=S['tsdoor']-S['tsf0']
assert bytes(mem[S['tsf0']+i] for i in range(n))==boot[S['bt_f0']-bt0:S['bt_f0']-bt0+n], "the boot's flames differ from TsFlame's"
assert bytes(mem[S['palette']+i] for i in range(16))==bytes(mem.get(S['bt_pal']+i,boot[S['bt_pal']-bt0+i]) for i in range(16)), "the boot's colours differ from palette"
# split into contiguous blocks (gap of more than 256 bytes = new block)
addrs=sorted(mem); segs=[]; st=addrs[0]; pv=st
for a in addrs[1:]:
    if a-pv>256: segs.append((st,pv)); st=a
    pv=a
segs.append((st,pv))
blocks=[(lo,bytes(mem.get(a,0) for a in range(lo,hi+1))) for lo,hi in segs]
# the view data is assembled for $E000 (where it is mapped while the
# view is drawn) but loads at $6000: physical page $3B on a CoCo 3
assert blocks[-1][0]==0xE000 and len(blocks[-1][1])<=0x1E00, ('view data', hex(blocks[-1][0]), len(blocks[-1][1]))
# the sprites and the save page (assembled at $A000 for the view work page)
assert S['svaend']<=0xFE00, 'save page full: $%04X'%S['svaend']
assert S['sprtop']<=S['SVPG']-0x2000, 'sprites run into the save page'
assert all(lo+len(g)<=0x6000 for lo,g in blocks[:-1] if lo not in (0xA000,0x8100)), 'a block runs past $6000'
# the level generator (assembled at $8000, run at $C000 from page $34)
fg=[g for lo,g in blocks if lo==0x8100]   # (256 bytes in: BASIC writes the page's first two bytes after LOADM)
assert len(fg)==1 and len(fg[0])<=0x2000 and S['far34top']<=0xE000, 'the level generator must fit page $34'
blocks[-1]=(0x6000,blocks[-1][1])
# the save page loads straight into the view work page: a byte into the
# MMU first maps that page at $2000 for LOADM, and another maps the
# program's page back (nothing loads in BASIC's text screen, so nothing
# shows; nothing loads above $7E00 either, where BASIC's stack is)
sv=[g for lo,g in blocks if lo==0xA000][0]
order=[(lo,g) for lo,g in blocks if lo not in (0xA000,0x8100)]
order+=[(0xFFA1,bytes([0x36])),(S['SPRPG']-0xA000,sv),(0xFFA1,bytes([0x39]))]
order+=[(0xFFA1,bytes([S['FARPG']])),(0x2100,fg[0]),(0xFFA1,bytes([0x39]))]
for lo,g in order:
    assert lo>=0xFF00 or lo+len(g)<=bt0 or lo>=bt1, 'a game block runs over the boot'
gamef=b''.join(bytes([0,len(g)>>8,len(g)&255,lo>>8,lo&255])+g for lo,g in order)
gamef+=bytes([0xFF,0,0,exe>>8,exe&255])
# DUNGEON.BIN: the boot, then a jump to it at PRHOOK, which BASIC calls
# when it is about to print OK, so LOADM alone starts it (EXEC works too)
be=S['boot']
binf=bytes([0,len(boot)>>8,len(boot)&255,bt0>>8,bt0&255])+boot
binf+=bytes([0,0,3,S['PRHOOK']>>8,S['PRHOOK']&255,0x7E,be>>8,be&255])
binf+=bytes([0xFF,0,0,be>>8,be&255])
game=[g for lo,g in blocks if lo==0x0E00][0]
assert S['dataend']<=0xFE00, 'view data page full: $%04X'%S['dataend']
assert S['lowtop']<=0x0400, 'sound player runs past $0400: $%04X'%S['lowtop']
assert S['imgend']<=0x6000, 'one-shot area runs past $6000: $%04X'%S['imgend']
assert S['ramend']<=S['IMGORG'], 'program runs into the one-shot area: $%04X'%S['ramend']
assert S['data2end']<=S['SPRPG'] and S['sprtop']<=0xE000, 'view work page full'
assert S['low2top']<=0x0D80, 'LOW2 runs past $0D80: $%04X'%S['low2top']
assert S['low3top']<=S['JBUF'], 'LOW3 runs into the journal: $%04X'%S['low3top']
assert S['spr2top']<=0xE000, 'the split code and sprites2 run past the view work page: $%04X'%S['spr2top']
assert S['sprtop']==S['SVPG']-0x2000, 'the save page must follow the sprites'
print('LOW3 ends $%04X (%d bytes free); view work page %d bytes free'%(S['low3top'],S['JBUF']-S['low3top'],0xE000-S['spr2top']))
assert S['ramend']<=S['MAP'], 'program + variables run into the map: end $%04X'%S['ramend']
print('program + variables end $%04X (map at $%04X, %d bytes free)'%(S['ramend'],S['MAP'],S['MAP']-S['ramend']))
print('page $34 (level generator): %d bytes used, %d free'%(S['far34top']-0xC100,0xE000-S['far34top']))
print('blocks',['$%04X-$%04X'%(a,a+len(g)-1) for a,g in blocks])
open(OUT+'DUNGEON.BIN','wb').write(binf)
open(OUT+'GAME.BIN','wb').write(gamef)
# TITLE.DAT: the loading screen's graphics lines 0-127: the title's
# picture as TitlePic draws it (in the test emulator) and an empty bar, run-length coded for the boot: n 0-127,
# a run of n+1 of the next byte; n 128-255, n-127 bytes as they are
def title_dat():
    import loadgame
    from emu import CPU
    c=CPU(bytearray(65536),lambda col:0x7F,mmu=True)
    loadgame.start(c,OUT+'GAME.BIN')
    c.wr(S['jrep'],1)                       # (no journal)
    for r in ('MapFront','ToBuffer','FontSp','TitlePic'):
        c.s=0x0D00; c.push(0); c.push(0); c.pc=S[r]; n=0
        while c.pc!=0:
            c.step(); n+=1
            assert n<5_000_000, '%s runaway at $%04X'%(r,c.pc)
    for y in range(S['BARY'],S['BARY']+S['BARH']):   # the empty bar
        for x in range(S['BARX'],S['BARX']+S['BARW']): c.phys[0x60000+y*160+x]=0x55
    scr=bytes(c.phys[0x60000:0x60000+S['TITLEN']])
    out=bytearray(); i=0; lit=bytearray()
    def flush():
        while lit:
            k=min(len(lit),128); out.append(127+k); out.extend(lit[:k]); del lit[:k]
    while i<len(scr):
        j=i
        while j<len(scr) and scr[j]==scr[i] and j-i<128: j+=1
        if j-i>=3: flush(); out+=bytes([j-i-1,scr[i]]); i=j
        else: lit.append(scr[i]); i+=1
    flush()
    # check: decode it back
    d=bytearray(); k=0
    while k<len(out):
        n=out[k]; k+=1
        if n<128: d+=bytes([out[k]])*(n+1); k+=1
        else: d+=out[k:k+n-127]; k+=n-127
    assert bytes(d)==scr
    return bytes(out)
titled=title_dat()
# RS-DOS disk: 35 tracks x 18 sectors x 256
dsk=bytearray(b'\xFF'*35*18*256)
def sec(t,s): return (t*18+s-1)*256
fat=bytearray(256); fat[:68]=b'\xFF'*68
def gran_off(g): t=g//2; t=t+1 if t>=17 else t; return sec(t,1+(g%2)*9)
FREE=list(range(32,68))+list(range(31,-1,-1))   # granules, as RS-DOS hands them out
def addfile(name,ext,ftype,ascii_,data,slot,firstg=None):
    n=len(data); nsec=max(1,-(-n//256)); grans=-(-nsec//9)
    assert grans<=len(FREE), 'the disk is full'
    gs=[FREE.pop(0) for _ in range(grans)]
    for i,g in enumerate(gs):
        chunk=data[i*2304:(i+1)*2304]; o=gran_off(g)
        dsk[o:o+len(chunk)]=chunk
        fat[g]=gs[i+1] if i<grans-1 else 0xC0+(nsec-9*(grans-1))
    firstg=gs[0]
    last=n-256*(nsec-1)
    e=bytearray(32); e[0:8]=name.ljust(8).encode(); e[8:11]=ext.ljust(3).encode()
    e[11]=ftype; e[12]=ascii_; e[13]=firstg; e[14]=last>>8; e[15]=last&255
    o=sec(17,3)+slot*32; dsk[o:o+32]=e
    return None
g=addfile('DUNGEON','BIN',2,0,binf,0,32)
g=addfile('TITLE','DAT',1,0,titled,3,g)
g=addfile('GAME','BIN',2,0,gamef,4,g)
# the sampled sounds (tools/pcm.py), as they go in their page: the game
# reads SOUNDS.DAT itself at start (PcmLoad)
snd=open(os.path.join(SRC,'sounds.snd'),'rb').read()
g=addfile('SOUNDS','DAT',1,0,snd,1,g)
# the saved game (K saves, L loads): the game writes into it, so it is
# made here at its full size, empty (it starts "DESV" once saved)
g=addfile('DUNGEON','SAV',1,0,bytes(256*(S['SVSEC']+1)),2,g)
o=sec(17,2); dsk[o:o+256]=fat
open(OUT+'DUNGEON.DSK','wb').write(dsk)
print("boot",len(binf),"title",len(titled),"game",len(gamef),"dsk",len(dsk))
