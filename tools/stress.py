"""Stress test: boot the ROM pack with RAM full of random bytes (as a
real machine has), then press random keys at random moments, for
different lengths of time. Stops if the program runs away (PC out of
the program) or gets stuck (no key wait for 8 million instructions),
and saves the final screen. Usage: python3 tools/stress.py SEED KEYS"""
import os,sys,random,bisect; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from emu import CPU
import autopilot as A
S=A.S
labs=sorted((v,k) for k,v in S.items() if 0xE00<=v<0x6000); AD=[a for a,_ in labs]
KEYCOL={1:(3,8),2:(4,8),3:(5,8),4:(6,8),5:(5,2),6:(3,4),7:(7,8),11:(4,2),13:(3,2),14:(0,0x40),15:(2,0x40),16:(0,4),17:(4,4),18:(5,4)}
seed=int(sys.argv[1]); nk=int(sys.argv[2])
rng=random.Random(seed)
st={'k':None}
def keyfn(col):
    k=st['k']
    if k and not (col>>KEYCOL[k][0])&1: return 0x7F&~KEYCOL[k][1]
    return 0x7F
c=CPU(bytearray(65536),keyfn,mmu=True)
for i in range(len(c.phys)): c.phys[i]=rng.getrandbits(8)
import loadgame
loadgame.start(c,loadgame.game(A.OUT))
n=0; since=0; hold=0
while n<nk:
    c.step(); since+=1
    if hold:
        hold-=1
        if hold==0: st['k']=None
    if c.pc==S['ak_lp'] and st['k'] is None: st['k']=1; hold=3000
    if c.pc==S['gk_scan']:
        since=0
        if st['k'] is None and rng.random()<0.02:
            st["k"]=rng.choice([3,4,3,4,1,2,1,1,11,13,14,15,16,17,18]); hold=rng.choice([300,3000,30000,200000]); n+=1
    if since>8_000_000:
        print('STUCK after',n,'keys'); tr=[]
        for _ in range(3000):
            i=bisect.bisect_right(AD,c.pc)-1; tr.append(labs[i][1]); c.step()
        print(' '.join(dict.fromkeys(tr))); print('pc %04x s %04x'%(c.pc,c.s)); break
    if not (0x0E00<=c.pc<0x4BC0 or 0xE000<=c.pc<0xFE00 or 0x0020<=c.pc<0x0400 or 0x0C00<=c.pc<0x0D80 or 0x4C00<=c.pc<0x6000 or c.pc>=0xFEF4 and c.pc<0xFEFB
            or 0x0800<=c.pc<S['JBUF'] or S['svaend']-0x2000<=c.pc<0xE000 or 0xC000<=c.pc<S['far34top']):   # LOW3; the split's code in the view work page; the level generator (page $34)
        print('WILD pc %04x after %d keys'%(c.pc,n)); sys.exit(1)
else: print('ok',n)
from PIL import Image
import cap3d as C
P=C.pal(c); a=((c.m[0xFF9D]<<8)|c.m[0xFF9E])*8
im=Image.new('RGB',(320,225)); px=im.load()
for y in range(225):
    for x in range(160):
        b=c.phys[a+y*160+x]; px[2*x,y]=P[b>>4]; px[2*x+1,y]=P[b&15]
import tempfile
im.resize((640,450)).save(os.path.join(tempfile.gettempdir(),'stress_%d.png'%seed))
