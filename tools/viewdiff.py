"""Compare the 3D view drawn by two builds over many random views of
generated levels (all light levels, all three viewpoints, with the
monsters and objects of the level). Usage:
  python3 tools/viewdiff.py OLD.ccc OLD.asm NEW.ccc NEW.asm [views]"""
import sys, os, random; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from emu import CPU
from asm6809 import assemble
MW=24
def booted(ccc, asm):
    _,S,_=assemble(open(asm).read()); r=open(ccc,'rb').read()
    st={'k':0}
    c=CPU(bytearray(65536),lambda col:0x77 if st['k'] else 0x7F,mmu=True); c.pc=0xC000
    for i,b in enumerate(r[:0x3E00]): c.wr(0xC000+i,b)
    c.rom_fe=r[0x3E00:0x3F00]; c.m[0xFF90]=0xCC   # the pack's last page: ROM only with MC3 off
    while c.pc!=S['gk_scan']:
        if c.pc==S.get('ak_lp',-1): st['k']=1
        if c.pc==S.get('ak_got',-1): st['k']=0
        c.step()
    c.keyfn=lambda col:0x7F
    return c,S
def call(c,a):
    c.s=0x5F00; c.push(0); c.push(0); c.pc=a; n=0
    while c.pc!=0:
        c.step(); n+=1
        if n>5_000_000: raise SystemExit('runaway %04x'%c.pc)
def shot(c,S,x,y,f,mode,fuel):
    for k,v in (('posx',x),('posy',y),('facing',f),('fuel',fuel)): c.wr(S[k],v)
    if mode=='STAND': call(c,S['DrawView'])
    else:
        c.wr(S['vx'],x); c.wr(S['vy'],y); c.wr(S['vf'],f); call(c,S['SetShade'])
        t={'HALF':('vhalf','thhalf'),'DIAG':('vdiag','thstand')}[mode]
        c.wr16(S['vtbl'],S[t[0]]); c.wr16(S['thptr'],S[t[1]])
        if mode=='HALF': c.wr16(S['bgptr'],c.rd16(S['bgmid']))
        call(c,S['R3D'])
    return bytes(c.peek(0x6000+r*160,96) for r in range(128)) if False else b''.join(c.peek(0x6000+r*160,96) for r in range(128))
if __name__=='__main__':
    a=booted(sys.argv[1],sys.argv[2]); b=booted(sys.argv[3],sys.argv[4])
    n=int(sys.argv[5]) if len(sys.argv)>5 else 60
    # same level in both: copy the map, objects and hp from build A to B
    for nm in ('MAP','OBJ','MHP'):
        for i in range(MW*MW): b[0].wr(b[1][nm]+i,a[0].rd(a[1][nm]+i))
    rng=random.Random(1); bad=0
    W=[i for i in range(MW*MW) if a[0].rd(a[1]['MAP']+i)==0]
    for k in range(n):
        i=rng.choice(W); x,y=i%MW,i//MW; f=rng.randrange(4)
        mode=rng.choice(['STAND','STAND','HALF','DIAG']); fuel=rng.choice([0,20,40,90])
        sa=shot(*a,x,y,f,mode,fuel); sb=shot(*b,x,y,f,mode,fuel)
        if sa!=sb:
            bad+=1; d=[j for j in range(len(sa)) if sa[j]!=sb[j]]
            print('DIFF',x,y,f,mode,fuel,len(d),'first at row %d col %d'%(d[0]//96,d[0]%96))
    print(n,'views,',bad,'differ')
