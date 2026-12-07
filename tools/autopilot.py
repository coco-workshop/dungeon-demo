"""Autopilot: plays the cartridge in the emulator (heads for keys, then
the stairs), checks every level it generates, and stops on a wild PC or
stack. Usage: python3 tools/autopilot.py KEYPRESSES"""
import sys,random,os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from emu import CPU
from asm6809 import assemble
from paths import SRC, OUT
_,S,_=assemble(open(SRC+'dungeon.asm').read())
MW=S["MAPW"]
KEYCOL={1:(3,8),2:(4,8),3:(5,8),4:(6,8),5:(5,2),6:(3,4),7:(7,8)}
dirs=[(0,-1),(1,0),(0,1),(-1,0)]
def bfs(W,O,start,passlock,goal):
    prev={start:None};q=[start]
    while q:
        p=q.pop(0)
        if goal(p): 
            path=[p]
            while prev[path[-1]] is not None: path.append(prev[path[-1]])
            return path[::-1]
        for dx,dy in dirs:
            n=(p[0]+dx,p[1]+dy); i=n[1]*MW+n[0]
            if W[i]==0 and n not in prev and (passlock or O[i]!=5): prev[n]=p;q.append(n)
    return None
def check(W,O):
    locks=sum(1 for v in O if v==5); keys=sum(1 for v in O if v==6)
    reach=bfs(W,O,(1,1),False,lambda p:False)
    # reachable set without locks
    seen={(1,1)};q=[(1,1)]
    while q:
        x,y=q.pop()
        for dx,dy in dirs:
            n=(x+dx,y+dy);i=n[1]*MW+n[0]
            if W[i]==0 and O[i]!=5 and n not in seen: seen.add(n);q.append(n)
    keycells=[(i%MW,i//MW) for i in range(MW*MW) if O[i]==6]
    assert all(k in seen for k in keycells),'key behind lock'
    assert keys==locks,(keys,locks)
    st=[(i%MW,i//MW) for i in range(MW*MW) if O[i]==1]; assert len(st)==1
    assert bfs(W,O,(1,1),True,lambda p:p==st[0]),'stairs unreachable'
    return locks,sum(1 for v in O if v==4)
def run(seedwait,maxkeys,want_frames=False):
    r=open(OUT+'DUNGEON.ccc','rb').read()
    class M:            # logical memory through the MMU
        def __getitem__(self,i):
            if isinstance(i,slice): return c.peek(i.start,i.stop-i.start)
            return c.rd(i)
    mem=M()
    st={'k':None,'wait':seedwait}
    def keyfn(col):
        k=st['k']
        if k and not (col>>KEYCOL[k][0])&1: return 0x7F&~KEYCOL[k][1]
        return 0x7F
    c=CPU(bytearray(65536),keyfn,mmu=True); c.pc=0xC000
    for i,b in enumerate(r[:0x3E00]): c.wr(0xC000+i,b)
    c.rom_fe=r[0x3E00:0x3F00]; c.m[0xFF90]=0xCC   # the pack's last page: ROM only with MC3 off
    n=0;info=[];levels={};frames=[]
    while n<maxkeys:
        c.step()
        if not (0xC000<=c.pc<0xC100 or 0x0E00<=c.pc<0x5300): raise SystemExit('PC wild %04x'%c.pc)
        if c.pc==S['ak_lp'] and st['k'] is None: st['k']=1   # title, level, end screens
        if c.pc==S['ak_got']: st['k']=None
        if c.pc==S['gk_scan'] and st['k'] is None:
            if st['wait']>0: st['wait']-=1; continue
            W=mem[S['MAP']:S['MAP']+MW*MW]; O=mem[S['OBJ']:S['OBJ']+MW*MW]
            x,y,f=mem[S['posx']],mem[S['posy']],mem[S['facing']]
            lv=mem[S['level']]; keys=mem[S['keys']]
            if want_frames: frames.append((bytes(mem[S['SCREEN']:S['SCREEN']+160*192]),lv,keys,mem[S['hp']]))
            k=1
            if sum(W):
                sig=(lv,bytes(W))
                if sig not in levels: levels[sig]=check(W,O)
                kc=[(i%MW,i//MW) for i in range(MW*MW) if O[i]==6]
                path=None
                if kc: path=bfs(W,O,(x,y),keys>0,lambda p:p in kc)
                if not path: path=bfs(W,O,(x,y),keys>0,lambda p:O[p[1]*MW+p[0]]==1)
                if path and len(path)>1:
                    nx,ny=path[1]; want=dirs.index((nx-x,ny-y))
                    k=1 if want==f else (4 if want==(f+1)&3 else 3)
                    if want==f and O[ny*MW+nx]>=0x10 and O[ny*MW+nx]&0x7F<0x17: k=7
                foes=[mem[S['foeo']+d] for d in range(4)]
                if any(foes):     # a monster in your square: face it and fight
                    want=foes.index(next(v for v in foes if v)) if not foes[f] else f
                    k=7 if want==f else (4 if want==(f+1)&3 else 3)
                else: k=random.choice([1,3,4,6])
                if random.random()<0.05: k=6
            st['k']=k; n+=1; info.append((lv,mem[S['hp']],keys))
        if c.pc==S['gk_hit']: st['k']=None
        if c.pc==S['NewGame']: st['g']=1
        if st.get('g') and not (0x0C00<=c.s<=0x0E00): raise SystemExit('stack %04x at %04x'%(c.s,c.pc))
    return info,levels,frames
if __name__=='__main__':
    random.seed(5)
    for sw in [3,77]:
        info,levels,_=run(sw,int(sys.argv[1]))
        print('seedwait',sw,'max level',max(i[0] for i in info),'deaths',sum(1 for a,b in zip(info,info[1:]) if b[1]==30 and a[1]==0),
              'levels checked',len(levels),'locks/doors per level',list(levels.values())[:6])
