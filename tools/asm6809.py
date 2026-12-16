import re,sys
# opcode tables: (imm, dir, idx, ext)  None = mode not available
T={
'lda':(0x86,0x96,0xA6,0xB6),'sta':(None,0x97,0xA7,0xB7),'ldb':(0xC6,0xD6,0xE6,0xF6),'stb':(None,0xD7,0xE7,0xF7),
'adda':(0x8B,0x9B,0xAB,0xBB),'addb':(0xCB,0xDB,0xEB,0xFB),'suba':(0x80,0x90,0xA0,0xB0),'subb':(0xC0,0xD0,0xE0,0xF0),
'cmpa':(0x81,0x91,0xA1,0xB1),'cmpb':(0xC1,0xD1,0xE1,0xF1),'anda':(0x84,0x94,0xA4,0xB4),'ora':(0x8A,0x9A,0xAA,0xBA),
'bita':(0x85,0x95,0xA5,0xB5),'orb':(0xCA,0xDA,0xEA,0xFA),'cmpx':(0x8C,0x9C,0xAC,0xBC),'eora':(0x88,0x98,0xA8,0xB8),'eorb':(0xC8,0xD8,0xE8,0xF8),'bitb':(0xC5,0xD5,0xE5,0xF5),'andb':(0xC4,0xD4,0xE4,0xF4),
'addd':(0xC3,0xD3,0xE3,0xF3),'subd':(0x83,0x93,0xA3,0xB3),'cmpd':(0x1083,0x1093,0x10A3,0x10B3),'ldd':(0xCC,0xDC,0xEC,0xFC),'std':(None,0xDD,0xED,0xFD),'ldx':(0x8E,0x9E,0xAE,0xBE),'stx':(None,0x9F,0xAF,0xBF),
'ldu':(0xCE,0xDE,0xEE,0xFE),'stu':(None,0xDF,0xEF,0xFF),'ldy':(0x108E,0x109E,0x10AE,0x10BE),'sty':(None,0x109F,0x10AF,0x10BF),'lds':(0x10CE,0x10DE,0x10EE,0x10FE),'sts':(None,0x10DF,0x10EF,0x10FF),
'cmpu':(0x1183,0x1193,0x11A3,0x11B3),'cmpy':(0x108C,0x109C,0x10AC,0x10BC),
'clr':(None,0x0F,0x6F,0x7F),'lsl':(None,0x08,0x68,0x78),'asl':(None,0x08,0x68,0x78),'inc':(None,0x0C,0x6C,0x7C),'dec':(None,0x0A,0x6A,0x7A),'tst':(None,0x0D,0x6D,0x7D),
'jmp':(None,0x0E,0x6E,0x7E),'jsr':(None,0x9D,0xAD,0xBD),'leax':(None,None,0x30,None),'leay':(None,None,0x31,None),'leau':(None,None,0x33,None),'leas':(None,None,0x32,None),
}
W16={'subd','cmpd','cmpy','cmpx','addd','ldd','ldx','ldu','ldy','lds','cmpu'}
INH={'abx':0x3A,'lsla':0x48,'asla':0x48,'lslb':0x58,'clra':0x4F,'clrb':0x5F,'deca':0x4A,'decb':0x5A,'inca':0x4C,
     'incb':0x5C,'nega':0x40,'rolb':0x59,'rorb':0x56,'negb':0x50,'lsra':0x44,'lsrb':0x54,'tsta':0x4D,'mul':0x3D,'rts':0x39,'rola':0x49,'rora':0x46,'tstb':0x5D,'sex':0x1D,'asra':0x47,'asrb':0x57,'rti':0x3B}
IMM8={'orcc':0x1A,'andcc':0x1C}
LBR={'lble':0x102F,'lbge':0x102C,'lblt':0x102D,'lbgt':0x102E,'lbmi':0x102B,'lblo':0x1025,'lbhi':0x1022,'lbls':0x1023,'lbhs':0x1024,'lbeq':0x1027,'lbne':0x1026,'lbra':0x16}
BR={'bls':0x23,'bra':0x20,'bcc':0x24,'bhs':0x24,'bpl':0x2A,'bhi':0x22,'blo':0x25,'bcs':0x25,'bne':0x26,'beq':0x27,'bsr':0x8D,'bmi':0x2B,'bge':0x2C,'blt':0x2D,'bgt':0x2E,'ble':0x2F}
RC={'d':0,'x':1,'y':2,'u':3,'s':4,'pc':5,'a':8,'b':9,'cc':10,'dp':11}
PB={'cc':1,'a':2,'b':4,'d':6,'dp':8,'x':0x10,'y':0x20,'u':0x40,'s':0x40,'pc':0x80}
RR={'x':0,'y':1,'u':2,'s':3}
def parse(src):
    out=[]
    for n,line in enumerate(src.split('\n'),1):
        if not line.strip() or line[0]=='*' or line.lstrip().startswith(';'): continue
        m=re.match(r'^(\S*)\s*(.*)$',line); label=m.group(1) or None; rest=m.group(2)
        if label and line[0].isspace(): label=None
        if not rest: out.append((n,label,None,'')); continue
        p=rest.split(None,1); op=p[0].lower(); tail=p[1] if len(p)>1 else ''
        if op=='fcc':
            q=tail[0]; operand=tail[:tail.index(q,1)+1]
        elif op in INH: operand=''
        else: operand=tail.split()[0] if tail.split() else ''
        out.append((n,label,op,operand))
    return out
def ev(e,S,strict):
    e=e.strip()
    def sym(m):
        s=m.group(0)
        if s in S: return str(S[s])
        if strict: raise KeyError(s)
        return '0'
    x=re.sub(r'\$([0-9A-Fa-f]+)',lambda m:str(int(m.group(1),16)),e)
    x=re.sub(r"'(.)",lambda m:str(ord(m.group(1))),x)
    x=re.sub(r'[A-Za-z_][A-Za-z_0-9]*',sym,x)
    return int(eval(x.replace('/','//')))
def assemble(src):
    L=parse(src); S={}
    seen={}
    for n,label,op,opd in L:              # a label defined twice is an error
        if label:
            if label in seen: raise SystemExit('line %s: label %s already defined at line %s'%(n,label,seen[label]))
            seen[label]=n
    for pas in (0,1):
        strict=pas==1; pc=0; mem={}; start=None; exe=None; off=0
        for n,label,op,opd in L:
            if op=='equ': S[label]=ev(opd,S,strict); continue
            if label: 
                if pas==0 and label in S and S[label]!=pc and op!='equ': pass
                S[label]=pc
            if op is None: continue
            b=[]
            try:
              if op=='org': pc=ev(opd,S,strict); continue
              if op=='phase': v=ev(opd,S,strict); off=pc-v; pc=v; continue    # assemble for v, store here
              if op=='dephase': pc+=off; off=0; continue
              if op=='end': exe=ev(opd,S,strict) if opd else None; break
              if op=='rmb': pc+=ev(opd,S,strict); continue
              if op=='fcb': b=[ev(v,S,strict)&0xFF for v in opd.split(',')]
              elif op=='fcc': b=[ord(c) for c in opd[1:-1]]
              elif op in INH: b=[INH[op]]
              elif op in IMM8: b=[IMM8[op],ev(opd[1:],S,strict)&0xFF]
              elif op in LBR:
                  t=ev(opd,S,strict); c=LBR[op]; n=2 if c<0x100 else 4
                  bo=(t-(pc+(3 if c<0x100 else 4)))&0xFFFF
                  b=([c] if c<0x100 else [c>>8,c&0xFF])+[bo>>8,bo&0xFF]
              elif op=='fdb':
                  b=[]
                  for v in opd.split(','): w=ev(v,S,strict)&0xFFFF; b+=[w>>8,w&0xFF]
              elif op in BR:
                  t=ev(opd,S,strict); bo=t-(pc+2)
                  if strict and not -128<=bo<=127: raise ValueError('branch out of range')
                  b=[BR[op],bo&0xFF]
              elif op in('tfr','exg'):
                  r1,r2=[RC[r.lower()] for r in opd.split(',')]; b=[0x1F if op=='tfr' else 0x1E,r1<<4|r2]
              elif op in('pshs','puls','pshu','pulu'):
                  v=0
                  for r in opd.lower().split(','): v|=PB[r]
                  b=[{'pshs':0x34,'puls':0x35,'pshu':0x36,'pulu':0x37}[op],v]
              elif op in T:
                  imm,dr,idx,ext=T[op]
                  def opc(c): return [c>>8,c&0xFF] if c>0xFF else [c]
                  if opd.startswith('#'):
                      v=ev(opd[1:],S,strict)
                      b=opc(imm)+([v>>8&0xFF,v&0xFF] if op in W16 else [v&0xFF])
                  elif ',' in opd:
                      o,r=opd.split(','); r=r.lower()
                      if r.endswith('++'): pb=0x81|RR[r[:-2]]<<5; post=[]
                      elif r.endswith('+'): pb=0x80|RR[r[:-1]]<<5; post=[]
                      else:
                          rr=RR[r]<<5; o=o.strip()
                          if o=='': pb=0x84|rr; post=[]
                          elif o.lower()=='a': pb=0x86|rr; post=[]
                          elif o.lower()=='b': pb=0x85|rr; post=[]
                          elif o.lower()=='d': pb=0x8B|rr; post=[]
                          else:
                              v=ev(o,S,strict)
                              if -16<=v<=15: pb=rr|(v&0x1F); post=[]
                              elif -128<=v<=127: pb=0x88|rr; post=[v&0xFF]
                              else: pb=0x89|rr; post=[v>>8&0xFF,v&0xFF]
                      b=opc(idx)+[pb]+post
                  elif opd.startswith('<') and dr is not None:   # direct page (DP is 0)
                      v=ev(opd[1:],S,strict); b=opc(dr)+[v&0xFF]
                  else:
                      v=ev(opd,S,strict); b=opc(ext)+[v>>8&0xFF,v&0xFF]
              else: raise ValueError('unknown op '+op)
            except Exception as e:
                if strict: raise SystemExit('line %d: %s %s: %s'%(n,op,opd,e))
                b=[0]*4
            if start is None: start=pc
            for i,v in enumerate(b): mem[pc+off+i]=v
            pc+=len(b)
    return mem,S,exe
if __name__=='__main__':
    mem,S,exe=assemble(open(sys.argv[1]).read())
    lo=min(mem); hi=max(mem)
    data=bytes(mem.get(a,0) for a in range(lo,hi+1))
    binf=bytes([0,len(data)>>8,len(data)&255,lo>>8,lo&255])+data+bytes([0xFF,0,0,exe>>8,exe&255])
    open(sys.argv[2],'wb').write(binf)
    print("load $%04X-$%04X (%d bytes) exec $%04X"%(lo,hi,len(data),exe))
    import json; json.dump(S,open(sys.argv[2]+'.sym','w'))


# ---- source files: dungeon.asm includes the rest (lwasm's include) ----
import os as _os
_INC=re.compile(r'^\s+include\s+"([^"]+)"\s*$', re.I)
def load(path):
    """the source with its includes in place, and each line's file:line"""
    out=[]; where=[]
    def go(p):
        d=_os.path.dirname(p)
        for i,l in enumerate(open(p).read().split('\n')):
            m=_INC.match(l)
            if m: go(_os.path.join(d,m.group(1)))
            else: out.append(l); where.append('%s:%d'%(_os.path.basename(p),i+1))
    go(path)
    return '\n'.join(out), where
def assemble_file(path):
    """assemble(path's source, includes in place); errors name file:line"""
    text,where=load(path)
    try: return assemble(text)
    except SystemExit as e:
        msg=re.sub(r'line (\d+)',lambda m:where[int(m.group(1))-1] if 0<int(m.group(1))<=len(where) else m.group(0),str(e))
        raise SystemExit(msg)
