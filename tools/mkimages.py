import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from paths import SRC, OUT
from asm6809 import assemble
mem,S,exe=assemble(open(SRC+'dungeon.asm').read())
# split into contiguous blocks (gap of more than 256 bytes = new block)
addrs=sorted(mem); segs=[]; st=addrs[0]; pv=st
for a in addrs[1:]:
    if a-pv>256: segs.append((st,pv)); st=a
    pv=a
segs.append((st,pv))
blocks=[(lo,bytes(mem.get(a,0) for a in range(lo,hi+1))) for lo,hi in segs]
assert len(blocks)==3, segs
# the view data is assembled for $E000 (where it is mapped while the
# view is drawn) but loads at $6000: physical page $3B on a CoCo 3
assert blocks[2][0]==0xE000 and len(blocks[2][1])<=0x1E00, ('view data', hex(blocks[2][0]), len(blocks[2][1]))
blocks[2]=(0x6000,blocks[2][1])
binf=b''.join(bytes([0,len(g)>>8,len(g)&255,lo>>8,lo&255])+g for lo,g in blocks)
# the last block: a jump to the game at PRHOOK, which BASIC calls when
# it is about to print OK, so LOADM alone starts it (EXEC still works)
binf+=bytes([0,0,3,S['PRHOOK']>>8,S['PRHOOK']&255,0x7E,exe>>8,exe&255])
binf+=bytes([0xFF,0,0,exe>>8,exe&255])
(lo,game),(lo2,game2),(lo3,game3)=blocks
assert S['dataend']<=0xFE00, 'view data page full: $%04X'%S['dataend']
assert S['ramend']<=S['MAP'], 'program + variables run into the map: end $%04X'%S['ramend']
print('program + variables end $%04X (map at $%04X, %d bytes free)'%(S['ramend'],S['MAP'],S['MAP']-S['ramend']))
print('blocks',['$%04X-$%04X'%(a,a+len(g)-1) for a,g in blocks])
open(OUT+'DUNGEON.BIN','wb').write(binf)
import lzss
z1=lzss.compress_opt(game); z2=lzss.compress_opt(game2); z3=lzss.compress_opt(game3)
assert lzss.decompress(z1)[0]==game and lzss.decompress(z2)[0]==game2 and lzss.decompress(z3)[0]==game3
csrc="LOADADR equ $%04X\nLOADADR2 equ $%04X\nLOADADR3 equ $%04X\nEXECADR equ $%04X\n"%(lo,lo2,lo3,exe)+open(SRC+'cart.asm').read()
cm,CS,_=assemble(csrc)
loader=bytes(cm[a] for a in range(0xC000,max(cm)+1)); assert 0xC000+len(loader)==CS['payload']
rom=loader+z1+z2+z3
print('packed: program %d -> %d, font %d -> %d, view data %d -> %d'%(len(game),len(z1),len(game2),len(z2),len(game3),len(z3)))
size=8192 if len(rom)<=8192 else 16384      # 16K pack if it outgrows 8K
if len(rom)<=16128:                         # cart window $C000-$FEFF
    used=len(rom); rom=rom+b'\xFF'*(size-len(rom))
    print('cart image',len(rom),'bytes; used',used,'of 16128')
    open(OUT+'DUNGEON.ccc','wb').write(rom)
else:                                       # the game has outgrown a ROM pack:
    print('NO ROM PACK: the game packs to %d bytes, more than 16128'%len(rom))
    if os.path.exists(OUT+'DUNGEON.ccc'): os.remove(OUT+'DUNGEON.ccc')
# RS-DOS disk: 35 tracks x 18 sectors x 256
dsk=bytearray(b'\xFF'*35*18*256)
def sec(t,s): return (t*18+s-1)*256
fat=bytearray(256); fat[:68]=b'\xFF'*68
def gran_off(g): t=g//2; t=t+1 if t>=17 else t; return sec(t,1+(g%2)*9)
def addfile(name,ext,ftype,ascii_,data,slot,firstg):
    n=len(data); nsec=max(1,-(-n//256)); grans=-(-nsec//9)
    for i in range(grans):
        g=firstg+i; chunk=data[i*2304:(i+1)*2304]; o=gran_off(g)
        dsk[o:o+len(chunk)]=chunk
        fat[g]=g+1 if i<grans-1 else 0xC0+(nsec-9*(grans-1))
    last=n-256*(nsec-1)
    e=bytearray(32); e[0:8]=name.ljust(8).encode(); e[8:11]=ext.ljust(3).encode()
    e[11]=ftype; e[12]=ascii_; e[13]=firstg; e[14]=last>>8; e[15]=last&255
    o=sec(17,3)+slot*32; dsk[o:o+32]=e
    return firstg+grans
g=addfile('DUNGEON','BIN',2,0,binf,0,32)
o=sec(17,2); dsk[o:o+256]=fat
open(OUT+'DUNGEON.dsk','wb').write(dsk)
print("bin",len(binf),"cart loader",len(loader),"game",len(game),"dsk",len(dsk),"fat",list(fat[32:34]))
