import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cap3d as C
from PIL import Image, ImageDraw
S=C.S
KEYCOL={1:(3,8),2:(4,8),3:(5,8),4:(6,8),7:(7,8)}
def run(keys,setup):
    c=C.boot(); setup(c)
    frames=[]; st={'k':None,'q':list(keys)}
    def keyfn(col):
        k=st['k']
        if k and not (col>>KEYCOL[k][0])&1: return 0x7F&~KEYCOL[k][1]
        return 0x7F
    c.keyfn=keyfn
    # redraw once
    C.call(c,S['Redraw']); frames.append(('start',C.grab(c))); c.pc=S['main']; c.s=0x6000
    lab={1:'fwd',2:'back',3:'left',4:'right',5:'map',6:'search',7:'attack'}
    while True:
        if c.pc==S['Present'] and st['cur']: frames.append((st['cur'],C.grab(c)))
        c.step()
        if c.pc==S['gk_scan'] and st['k'] is None:
            if not st['q']: break
            st['k']=st['q'].pop(0); st['cur']=lab[st['k']]
        if c.pc==S['gk_hit']: st['k']=None
        st.setdefault('cur',None)
    return frames
if __name__=='__main__':
    M=[list("################") for _ in range(16)]
    for y in range(1,12): M[y][8]='.'
    for x in range(3,8): M[6][x]='.'
    for x in range(9,13): M[9][x]='.'
    def setup(c):
        C.setmap(c,M,{(7,6):4,(5,6):0x12,(8,3):0x11})
        for k,v in (('posx',8),('posy',7),('facing',0)): c.wr(S[k],v)
    fr=run([1,3,4,4],setup)
    os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'build'), exist_ok=True)
    C.sheet([(l+' %d'%i,im) for i,(l,im) in enumerate(fr)],os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'build', 'turn45_preview.png'),cols=4)
