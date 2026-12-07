"""Rough profile: cycles per key press by routine (the nearest label
starting with a capital letter at or below the PC), over the same
play as cmpcycles.py. Usage: python3 tools/prof.py [keys]"""
import sys,os,random,bisect; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from emu import CPU
import autopilot as A
from asm6809 import assemble
from cycles import cost
from paths import SRC, OUT
MW=A.MW
KEYCOL={1:(3,8),2:(4,8),3:(5,8),4:(6,8),5:(5,2),6:(3,4)}
def run(nkeys=60):
    _,S,_=assemble(open(SRC+'dungeon.asm').read())
    labs=sorted((v,k) for k,v in S.items() if k[0].isupper() and 0x0E00<=v<0x5300)
    addrs=[a for a,_ in labs]
    rng=random.Random(4); r=open(OUT+'DUNGEON.ccc','rb').read()
    st={'k':None,'wait':29}
    def keyfn(col):
        k=st['k']
        if k and not (col>>KEYCOL[k][0])&1: return 0x7F&~KEYCOL[k][1]
        return 0x7F
    c=CPU(bytearray(65536),keyfn,mmu=True); c.pc=0xC000
    for i,b in enumerate(r[:0x3E00]): c.wr(0xC000+i,b)
    c.rom_fe=r[0x3E00:0x3F00]; c.m[0xFF90]=0xCC   # the pack's last page: ROM only with MC3 off
    n=0; prof={}; counting=False; tot=0; frc=[None,0]
    while n<nkeys:
        if counting and not(S['GetKey']<=c.pc<S['gk_hit']+3) and c.pc<0xC000:
            cy=cost(c.rd,c.pc); i=bisect.bisect_right(addrs,c.pc)-1
            nm=labs[i][1] if i>=0 else '?'
            if c.pc==S['FillRect']:
                ra=c.rd16(c.s); j=bisect.bisect_right(addrs,ra)-1; frc[0]=labs[j][1]; frc[1]=c.s
            if frc[0] and c.s>frc[1]: frc[0]=None
            if nm=='FillRect' and frc[0]: nm='FillRect<'+frc[0]
            prof[nm]=prof.get(nm,0)+cy; tot+=cy
        c.step()
        if c.pc==S.get('ak_lp') and st['k'] is None: st['k']=1
        if c.pc==S.get('ak_got'): st['k']=None
        if c.pc==S['gk_scan'] and st['k'] is None:
            if st['wait']>0: st['wait']-=1; continue
            W=c.peek(S['MAP'],MW*MW); O=c.peek(S['OBJ'],MW*MW)
            x,y,f,keys=[c.peek(S[k])[0] for k in ('posx','posy','facing','keys')]
            k=1
            if sum(W):
                counting=True
                kc=[(i%MW,i//MW) for i in range(MW*MW) if O[i]==6]
                path=A.bfs(W,O,(x,y),keys>0,lambda p:p in kc) if kc else None
                if not path: path=A.bfs(W,O,(x,y),keys>0,lambda p:O[p[1]*MW+p[0]]==1)
                if path and len(path)>1:
                    nx,ny=path[1]; want=A.dirs.index((nx-x,ny-y)); k=1 if want==f else (4 if want==(f+1)&3 else 3)
                if rng.random()<0.15: k=rng.choice([3,4,2])
            st['k']=k; n+=1
        if c.pc==S['gk_hit']: st['k']=None
    return prof,tot,n-1
if __name__=='__main__':
    prof,tot,n=run(int(sys.argv[1]) if len(sys.argv)>1 else 60)
    print('total %.0f cycles per key'%(tot/n))
    for k,v in sorted(prof.items(),key=lambda t:-t[1])[:25]: print('%-12s %8.0f  %4.1f%%'%(k,v/n,100*v/tot))
