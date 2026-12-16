"""Render chosen views with the real asm code in the emulator."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from paths import SRC, OUT
from emu import CPU
from asm6809 import assemble, assemble_file
from PIL import Image, ImageDraw
_,S,_=assemble_file(SRC+'dungeon.asm')
def boot(snd=False):
    """start the game to its first key wait; snd: from the disk, with the
    sampled sounds read as on a 512K machine"""
    import loadgame
    mem=bytearray(65536)
    c=CPU(mem,lambda col:0x7F,mmu=True)
    loadgame.start(c,loadgame.game(OUT),open(OUT+'DUNGEON.DSK','rb').read() if snd else None)
    n=0; st={'k':0}          # press a key at the title and level screens
    c.keyfn=lambda col:0x77 if st['k'] else 0x7F
    while c.pc!=S['gk_scan']:
        if c.pc==S['ak_lp']: st['k']=1
        if c.pc==S['ak_got']: st['k']=0
        c.step(); n+=1
    c.keyfn=lambda col:0x7F
    return c
def call(c,addr,maxn=3_000_000):
    c.s=0x5F00; c.push(0x00); c.push(0x00)   # return to $0000
    c.pc=addr; n=0
    while c.pc!=0:
        c.step(); n+=1
        if n>maxn: raise SystemExit('runaway at %04x'%c.pc)
    return n
def setmap(c,rows,objs):
    W=S['MAPW']             # rows smaller than the map: the rest is rock
    for y in range(W):
        for x in range(W):
            r=rows[y][x] if y<len(rows) and x<len(rows[y]) else '#'
            c.wr(S['MAP']+y*W+x,1 if r=='#' else 0); c.wr(S['OBJ']+y*W+x,0)
    for (x,y),o in objs.items(): c.wr(S['OBJ']+y*W+x,o)
def pal(c):
    def rgb(v): return (85*(((v>>5)&1)<<1|((v>>2)&1)),85*(((v>>4)&1)<<1|((v>>1)&1)),85*(((v>>3)&1)<<1|(v&1)))
    return [rgb(c.m[0xFFB0+i]) for i in range(16)]
def grab(c):
    P=pal(c); f=c.peek(0x6000,160*128)
    im=Image.new('RGB',(192,128)); px=im.load()
    for yy in range(128):
        for xx in range(96): b=f[yy*160+xx]; px[2*xx,yy]=P[b>>4]; px[2*xx+1,yy]=P[b&15]
    return im.resize((384,256),Image.NEAREST)
def view(c,x,y,f,mode):
    for k,v in (('posx',x),('posy',y),('facing',f)): c.wr(S[k],v)
    if mode=='STAND': return call(c,S['DrawView'])
    c.wr(S['vx'],x); c.wr(S['vy'],y); c.wr(S['vf'],f)
    call(c,S['SetShade'])
    t={'HALF':('vhalf','thhalf'),'DIAG':('vdiag','thstand')}[mode]
    c.wr16(S['vtbl'],S[t[0]]); c.wr16(S['thptr'],S[t[1]])
    if mode=='HALF': c.wr16(S['bgptr'],c.rd16(S['bgmid']))
    return call(c,S['R3D'])
def sheet(shots,path,cols=4):
    rows=(len(shots)+cols-1)//cols
    W=Image.new('RGB',(cols*392,rows*278),(50,50,50)); d=ImageDraw.Draw(W)
    for j,(lab,im) in enumerate(shots):
        x0=(j%cols)*392; y0=(j//cols)*278
        W.paste(im,(x0,y0+20)); d.text((x0+4,y0+4),lab,fill=(255,255,255))
    W.save(path)
if __name__=='__main__':
    M=[list("################") for _ in range(16)]
    for y in range(1,12): M[y][8]='.'
    for x in range(3,8): M[6][x]='.'
    for x in range(9,13): M[9][x]='.'
    for x in range(9,14): M[3][x]='.'
    c=boot()
    shots=[]
    O_DOOR,O_LOCK,O_OPEN,O_MON,O_KEY,O_STAIR=4,5,7,0x10,6,1
    for objs,lab in (({(7,6):O_DOOR,(12,9):O_LOCK,(8,2):O_MON+1,(11,3):O_KEY},'closed'),({(7,6):O_OPEN,(5,6):O_MON+3,(8,9):O_STAIR},'open')):
        setmap(c,M,objs)
        for x,y,f,mode in ((8,6,0,'STAND'),(8,6,3,'DIAG'),(8,6,3,'STAND'),(8,7,0,'HALF'),(8,9,2,'STAND'),(8,9,1,'DIAG'),(8,9,2,'DIAG'),(8,4,0,'STAND')):
            n=view(c,x,y,f,mode); shots.append(('%s %s (%d,%d) f%d  %dk steps'%(lab,mode,x,y,f,n//1000),grab(c)))
    sheet(shots,'/tmp/cap3d.png')
