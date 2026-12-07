"""LZSS for the DUNGEON cartridge loader.
Stream: a control byte, then 8 items, MSB first: bit 0 = one literal
byte; bit 1 = a match of two bytes: hhhhLLLL oooooooo, offset = hhhh
oooooooo back from the output (1-4095), length = LLLL + 3 (3-18).
A match with offset 0 ends the stream."""
def compress(data):
    out=bytearray(); i=0; n=len(data)
    heads={}
    items=[]
    def add(p):
        if p+3<=n: heads.setdefault(bytes(data[p:p+3]),[]).append(p)
    while i<n:
        best=(0,0)
        for p in reversed(heads.get(bytes(data[i:i+3]),[])):
            off=i-p
            if off>4095: break
            l=0
            while l<18 and i+l<n and data[p+l]==data[i+l]: l+=1
            if l>best[0]: best=(l,off)
            if l==18: break
        if best[0]>=3:
            items.append(('m',best[1],best[0]))
            for k in range(best[0]): add(i+k)
            i+=best[0]
        else:
            items.append(('l',data[i])); add(i); i+=1
    items.append(('m',0,3))
    for j in range(0,len(items),8):
        grp=items[j:j+8]; ctl=0; body=bytearray()
        for k,it in enumerate(grp):
            if it[0]=='m':
                ctl|=0x80>>k; off,l=it[1],it[2]
                body+=bytes([(off>>8)<<4|(l-3),off&255])
            else: body.append(it[1])
        out.append(ctl); out+=body
    return bytes(out)
def decompress(src):
    out=bytearray(); i=0
    while True:
        ctl=src[i]; i+=1
        for k in range(8):
            if ctl&(0x80>>k):
                a,b=src[i],src[i+1]; i+=2
                off=(a>>4)<<8|b; l=(a&15)+3
                if off==0: return bytes(out),i
                for _ in range(l): out.append(out[-off])
            else: out.append(src[i]); i+=1

def compress_opt(data):
    """same format, optimal parse (shortest stream) by dynamic programming"""
    n=len(data); INF=1<<30
    # candidate matches at each position: best length for each offset is enough;
    # keep for each length 3..18 the smallest offset (any offset costs the same)
    heads={}; cand=[None]*n
    for i in range(n):
        m={}
        for p in reversed(heads.get(bytes(data[i:i+3]),[])) if i+3<=n else []:
            off=i-p
            if off>4095: break
            l=0
            while l<18 and i+l<n and data[p+l]==data[i+l]: l+=1
            for L in range(3,l+1):
                if L not in m: m[L]=off
            if l==18: break
        cand[i]=m
        if i+3<=n: heads.setdefault(bytes(data[i:i+3]),[]).append(i)
    # cost in bits: literal 9, match 17
    cost=[INF]*(n+1); cost[n]=0; choice=[None]*n
    for i in range(n-1,-1,-1):
        best=9+cost[i+1]; ch=('l',)
        for L,off in cand[i].items():
            c=17+cost[i+L]
            if c<best: best=c; ch=('m',off,L)
        cost[i]=best; choice[i]=ch
    items=[]; i=0
    while i<n:
        ch=choice[i]
        if ch[0]=='l': items.append(('l',data[i])); i+=1
        else: items.append(ch); i+=ch[2]
    items.append(('m',0,3))
    out=bytearray()
    for j in range(0,len(items),8):
        grp=items[j:j+8]; ctl=0; body=bytearray()
        for k,it in enumerate(grp):
            if it[0]=='m':
                ctl|=0x80>>k; off,l=it[1],it[2]
                body+=bytes([(off>>8)<<4|(l-3),off&255])
            else: body.append(it[1])
        out.append(ctl); out+=body
    return bytes(out)
