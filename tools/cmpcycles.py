import sys,random,os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib
from emu import CPU
import autopilot as A
from asm6809 import assemble
from cycles import cost
MW=A.MW
KEYCOL={1:(3,8),2:(4,8),3:(5,8),4:(6,8),5:(5,2),6:(3,4)}
def measure(asmfile,ccc,nkeys=120):
    _,S,_=assemble(open(asmfile).read())
    rng=random.Random(4); r=open(ccc,'rb').read(); mem=bytearray(65536)
    st={'k':None,'wait':29}
    def keyfn(col):
        k=st['k']
        if k and not (col>>KEYCOL[k][0])&1: return 0x7F&~KEYCOL[k][1]
        return 0x7F
    c=CPU(mem,keyfn,mmu=True); c.pc=0xC000
    for i,b in enumerate(r[:0x3E00]): c.wr(0xC000+i,b)
    c.rom_fe=r[0x3E00:0x3F00]; c.m[0xFF90]=0xCC   # the pack's last page: ROM only with MC3 off
    n=0; cyc=0; counting=False
    while n<nkeys:
        if counting and not(S['GetKey']<=c.pc<S['gk_hit']+3): cyc+=cost(c.rd,c.pc)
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
    return cyc
if __name__=='__main__':
    print('%s: approx %.0f cycles per keypress'%(sys.argv[1],measure(sys.argv[2],sys.argv[3])/119))
