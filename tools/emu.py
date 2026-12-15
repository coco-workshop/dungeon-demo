# minimal 6809 interpreter: only what the demo uses; flat 64K memory
class CPU:
    # mmu=True: GIME MMU task 0 ($FFA0-$FFA7, 8K blocks) over 512K of
    # physical RAM; $FE00-$FEFF is the constant page, $FF00+ is I/O.
    def __init__(s,mem,keyfn,mmu=False):
        s.m=mem; s.a=s.b=s.x=s.y=s.u=s.s=s.pc=0; s.N=s.Z=s.V=s.C=0; s.col=0xFF; s.keyfn=keyfn
        s.Ef=s.H=0; s.Fm=s.Im=1         # E, H; FIRQ and IRQ masks (set at reset)
        s.tcount=0; s.tpend=0; s.nfirq=0; s.dac=[]   # GIME timer, FIRQs taken, DAC writes
        # the GIME's lines: IPL instructions a line, LF lines a frame;
        # HBORD each line, VBORD after the active lines, the timer on
        # the line clock (TINS 0); flags latch only if enabled
        s.line=0; s.lin=0; s.lcount=0; s.firqf=0; s.irqf=0; s.nsplit=0
        s.mmu=mmu
        if mmu:
            s.phys=bytearray(512*1024)
            for i in range(8): mem[0xFFA0+i]=0x38+i
    @property
    def cc(s): return s.Ef<<7|s.Fm<<6|s.H<<5|s.Im<<4|s.N<<3|s.Z<<2|s.V<<1|s.C
    @cc.setter
    def cc(s,v):
        s.Ef,s.Fm,s.H,s.Im,s.N,s.Z,s.V,s.C=v>>7&1,v>>6&1,v>>5&1,v>>4&1,v>>3&1,v>>2&1,v>>1&1,v&1
    ram128=False    # a 128K CoCo 3: pages $00-$2F are the same RAM as $30-$3F
    def tr(s,a):
        if a>=0xFE00: return 0x3F*8192+(a&0x1FFF)
        pg=s.m[0xFFA0+(a>>13)]&0x3F
        if s.ram128: pg|=0x30
        return pg*8192+(a&0x1FFF)
    def peek(s,a,n=1):
        if not s.mmu: return bytes(s.m[a:a+n])
        return bytes(s.phys[s.tr((a+i)&0xFFFF)] for i in range(n))
    def display(s):
        st=(s.m[0xFF9D]<<8|s.m[0xFF9E])*8
        return bytes(s.phys[st:st+160*225]) if s.mmu else None
    def rd(s,a):
        a&=0xFFFF
        if a==0xFF00: return s.keyfn(s.col)
        if a==0xFF03: return s.m[a]|(0x80 if getattr(s,'vs',1) else 0)
        if a==0xFF02: s.vs=0; return s.m[a]
        if a==0xFF93:                           # FIRQ flags: reading clears them
            if not s.lineclk(): v=0x20 if s.tpend else 0; s.tpend=0; return v
            v=s.firqf|0x80; s.firqf=0; return v  # (bits 6-7 aren't flags: here
        if a==0xFF92: v=s.irqf|0x80; s.irqf=0; return v
        # the MMU isn't to be read back: on a real machine bits 6-7 of a
        # read aren't the register's (and pick the bank past 512K)
        assert not (s.mmu and 0xFFA0<=a<0xFFB0 and getattr(s,'started',0)), 'MMU read at $%04X (pc $%04X)'%(a,s.pc)   # the bus's last byte, $9x, as XRoar)
        if s.mmu and a<0xFF00: return s.phys[s.tr(a)]
        return s.m[a]
    def wr(s,a,v):
        a&=0xFFFF; v&=0xFF
        if a==0xFF02: s.col=v
        if a==0xFF20 and getattr(s,'logdac',0): s.dac.append(v)
        if a==0xFF94: s.tcount=0                # writing the high byte starts the timer
        if s.mmu and a<0xFF00: s.phys[s.tr(a)]=v; return
        s.m[a]=v
        if a==0xFF94:                           # (on the line clock: reload + 1, GIME87)
            r=(s.m[0xFF94]&15)<<8|s.m[0xFF95]; s.lcount=r+1 if r else 0
        if a==0xFF93:
            s.firqf&=v
            # (test option) a write to $FF93 in the line the timer fired
            # latches its flag again, as a real GIME might
            if s.relatch and v&0x20 and s.line==getattr(s,'tline',-1): s.firqf|=0x20
        if a==0xFF92: s.irqf&=v
    IPL=25; LF=263; relatch=False
    def lineclk(s): return s.mmu and not s.m[0xFF91]&0x20
    def flag(s,bit):
        if s.m[0xFF93]&bit: s.firqf|=bit
        if s.m[0xFF92]&bit: s.irqf|=bit
    def newline(s):
        s.line+=1
        if s.line>=s.LF: s.line=0; s.vs=1
        if s.lineclk() and s.lcount>0:
            s.lcount-=1
            if s.lcount==0:
                s.tline=s.line
                s.flag(0x20); r=(s.m[0xFF94]&15)<<8|s.m[0xFF95]; s.lcount=r+1 if r else 0
        act={0:192,1:200,3:225}.get(s.m[0xFF99]>>5&3,200)
        if s.line==act: s.flag(0x08)          # VBORD: early in its line
    def tick(s):
        s.lin+=1
        if s.lin>=s.IPL: s.lin=0; s.newline()
        if s.lin==s.IPL*51//114: s.flag(0x10)   # HBORD: 51 of 114 cycles on
    def rd16(s,a): return s.rd(a)<<8|s.rd(a+1)
    def wr16(s,a,v): s.wr(a,v>>8); s.wr(a+1,v)
    def f8(s): v=s.rd(s.pc); s.pc=(s.pc+1)&0xFFFF; return v
    def f16(s): v=s.rd16(s.pc); s.pc=(s.pc+2)&0xFFFF; return v
    def nz8(s,v): s.N=v>>7&1; s.Z=int(v&0xFF==0)
    def nz16(s,v): s.N=v>>15&1; s.Z=int(v&0xFFFF==0)
    def getr(s,i): return [s.x,s.y,s.u,s.s][i]
    def setr(s,i,v):
        v&=0xFFFF
        if i==0: s.x=v
        elif i==1: s.y=v
        elif i==2: s.u=v
        else: s.s=v
    def ea_idx(s):
        pb=s.f8(); r=pb>>5&3; R=s.getr(r)
        if pb==0x9F: return s.rd16(s.f16())     # [address]
        if not pb&0x80:
            o=pb&0x1F; o=o-32 if o&0x10 else o; return (R+o)&0xFFFF
        t=pb&0x1F
        if t==0: s.setr(r,R+1); return R
        if t==1: s.setr(r,R+2); return R
        if t==4: return R
        if t==5: return (R+(s.b-256 if s.b>127 else s.b))&0xFFFF
        if t==6: return (R+(s.a-256 if s.a>127 else s.a))&0xFFFF
        if t==0xB: return (R+(s.a<<8|s.b))&0xFFFF
        if t==8: o=s.f8(); return (R+(o-256 if o>127 else o))&0xFFFF
        if t==9: o=s.f16(); return (R+o)&0xFFFF
        raise Exception('idx %02x'%pb)
    def ea(s,mode):     # 1 direct (DP is 0 here), 2 indexed, 3 extended
        return s.ea_idx() if mode==2 else (s.f8() if mode==1 else s.f16())
    def sub8(s,a,b):
        r=a-b; s.C=int(r<0); s.V=int(((a^b)&(a^r))>>7&1); r&=0xFF; s.nz8(r); return r
    def add8(s,a,b):
        r=a+b; s.C=r>>8&1; s.V=int((~(a^b)&(a^r))>>7&1); r&=0xFF; s.nz8(r); return r
    def push(s,v): s.s=(s.s-1)&0xFFFF; s.wr(s.s,v)
    def pull(s): v=s.rd(s.s); s.s=(s.s+1)&0xFFFF; return v
    dsk=None        # an RS-DOS disk image: Disk BASIC's DSKCON (reads) at $C100
    def dskcon(s):
        t,sec=s.rd(0xEC),s.rd(0xED); buf=s.rd(0xEE)<<8|s.rd(0xEF)
        o=(t*18+sec-1)*256
        # Disk BASIC keeps what its NMI needs to finish a read at $0982:
        # a read over it crashes a real machine
        assert not (buf<=0x0986 and buf+256>0x0982), 'DSKCON buffer $%04X over Disk BASIC\'s NMI vector'%buf
        # what the real one needs: BASIC's ZERO at $8A, Color BASIC's
        # delay at $A7D1, and FIRQ/IRQ vectors that are safe to take
        assert s.rd(0x8A)==0 and s.rd(0x8B)==0, 'DSKCON: ZERO ($8A) is not 0'
        assert all(s.rd(0xA7D1+i)==v for i,v in enumerate((0x9E,0x8A,0x30,0x1F,0x26,0xFC,0x39))), 'DSKCON: no delay routine at $A7D1'
        assert s.rd(0xFEF4)==0x3B and (s.rd(0xFEF7)==0x3B or s.rd(0xFEF7)==0xB6 and s.rd(0xFEFA)==0x3B), 'DSKCON: unsafe FIRQ/IRQ vectors'
        # it lets interrupts in: a GIME FIRQ left on would come back for
        # ever (the RTI there doesn't clear its flag)
        assert not (s.m[0xFF90]&0x10 and s.m[0xFF93]), 'DSKCON: GIME FIRQs on ($FF93=$%02X)'%s.m[0xFF93]
        nmi=s.rd(0xFEFD),s.rd(0xFEFE)<<8|s.rd(0xFEFF)
        assert nmi[0]==0x16 and nmi[1]==0x0209 and s.rd(0x0109)==0x7E or nmi[0]==0x7E and 0xC000<=nmi[1]<0xE000, 'DSKCON: the NMI does not lead to its handler'
        if s.rd(0xEA)==3:                       # write
            for i in range(256): s.dsk[o+i]=s.rd((buf+i)&0xFFFF)
        else:
            for i in range(256): s.wr((buf+i)&0xFFFF,s.dsk[o+i])
        s.wr(0xF0,0)
        s.pc=s.rd(s.s)<<8|s.rd(s.s+1); s.s=(s.s+2)&0xFFFF   # RTS
    def step(s):
        if s.dsk is not None and s.pc==0xC100 and (not s.mmu or s.m[0xFFA6]&0x3F in (0x37,0x3E)): s.dskcon(); return   # DSKCON (Disk BASIC's page at $C000)
        # GIME timer: counts at 3.58 MHz (about 9 counts per instruction
        # here); its FIRQ, when enabled and not masked, goes via $FEF4
        per=s.m[0xFF94]<<8|s.m[0xFF95]
        if per and s.mmu and not s.lineclk():
            s.tcount+=9
            if s.tcount>=per: s.tcount-=per; s.tpend=1
            if s.tpend and not s.Fm and s.m[0xFF90]&0x10 and s.m[0xFF93]&0x20:
                s.push(s.pc&0xFF); s.push(s.pc>>8); s.Ef=0; s.push(s.cc)
                s.Fm=s.Im=1; s.pc=0xFEF4; s.nfirq+=1; s.tpend=0
                s.firqack=True
        if s.lineclk():
            s.tick()
            if s.firqf&s.m[0xFF93] and not s.Fm and s.m[0xFF90]&0x10:
                s.push(s.pc&0xFF); s.push(s.pc>>8); s.Ef=0; s.push(s.cc)
                s.Fm=s.Im=1; s.pc=0xFEF4; s.nfirq+=1
        else:
            s.vn=getattr(s,'vn',0)+1
            if s.vn>=6600: s.vn=0; s.vs=1
        # the vertical blank's IRQ (PIA0 CB1 enabled, IRQs not masked):
        # the whole state, through $FEF7
        if getattr(s,'vs',1) and s.m[0xFF03]&1 and not s.Im and s.mmu:
            for v in (s.pc&0xFF,s.pc>>8,s.u&0xFF,s.u>>8,s.y&0xFF,s.y>>8,s.x&0xFF,s.x>>8,0,s.b,s.a): s.push(v)
            s.Ef=1; s.push(s.cc); s.Im=1; s.pc=0xFEF7; s.nirq=getattr(s,'nirq',0)+1
        op=s.f8()
        if op==0x16:
            o=s.f16(); s.pc=(s.pc+o)&0xFFFF; return
        if op in(0x10,0x11):
            op2=s.f8(); full=op<<8|op2
            if op==0x10 and 0x20<=op2<=0x2F:
                o=s.f16()
                t={0x2A:not s.N,0x2B:bool(s.N),0x2C:s.N==s.V,0x2D:s.N!=s.V,0x2E:(not s.Z) and s.N==s.V,0x2F:bool(s.Z) or s.N!=s.V,0x22:not s.C and not s.Z,0x23:bool(s.C or s.Z),0x25:bool(s.C),0x24:not s.C,0x27:bool(s.Z),0x26:not s.Z}[op2]
                if t: s.pc=(s.pc+o)&0xFFFF
                return
            if full==0x104F:            # CLRD on a 6309; a 6809 ignores the
                if getattr(s,'h6309',False): s.b=0   # prefix: CLRA
                s.a=0; s.nz8(0); s.V=0; s.C=0; return
            if full==0x113D and getattr(s,'h6309',False):   # LDMD #n (6309)
                s.md=s.f8(); return
            if full==0x10B6 and getattr(s,'h6309',False):   # LDW ext (6309)
                s.w=s.rd16(s.f16()); s.nz16(s.w); return
            if getattr(s,'h6309',False) and full in (0x1186,0x1196,0x11B6,0x11B7,0x11E6,0x11DB,0x11F7,0x11F6,0x105C):
                # the 6309's E, F and W, as the sample FIRQ uses them
                e=getattr(s,'e',0); f=getattr(s,'f',0); w=getattr(s,'w',0)
                if full==0x105C: w=(w+1)&0xFFFF; s.nz16(w); s.w=w; return
                if full==0x1186: e=s.f8()
                elif full==0x1196: e=s.rd(s.f8())
                elif full==0x11B6: e=s.rd(s.f16())
                elif full==0x11B7: s.wr(s.f16(),e); s.nz8(e); return
                elif full==0x11E6:
                    pb=s.f8(); assert pb==0x8F, 'only ,W'; f=s.rd(w)
                elif full==0x11F6: f=s.rd(s.f16())
                elif full==0x11DB: f=s.add8(f,s.rd(s.f8()))
                elif full==0x11F7: s.wr(s.f16(),f); s.nz8(f); return
                if full in (0x1186,0x1196,0x11B6): s.e=e; s.nz8(e); s.V=0
                else: s.f=f; s.nz8(f); s.V=0 if full in (0x11E6,0x11F6) else s.V
                return
            if full==0x1138 and getattr(s,'h6309',False):   # TFM r0+,r1+ (6309)
                pb=s.f8(); regs={1:'x',2:'y',3:'u'}
                r0,r1=regs[pb>>4],regs[pb&15]
                while s.w:
                    s.wr(getattr(s,r1),s.rd(getattr(s,r0)))
                    setattr(s,r0,(getattr(s,r0)+1)&0xFFFF); setattr(s,r1,(getattr(s,r1)+1)&0xFFFF)
                    s.w-=1
                return
            if full in(0x10AF,0x10BF):
                ea=s.ea(2 if full==0x10AF else 3); s.wr16(ea,s.y); s.nz16(s.y); return
            if full in(0x11A3,0x11B3):
                v=s.rd16(s.ea(2 if full==0x11A3 else 3)); r=s.u-v; s.C=int(r<0); s.nz16(r&0xFFFF); return
            if full in(0x10FF,0x10EF):
                ea=s.ea(3 if full==0x10FF else 2); s.wr16(ea,s.s); return
            if full in(0x10FE,0x10EE):
                ea=s.ea(3 if full==0x10FE else 2); s.s=s.rd16(ea); return
            if full in(0x1083,0x1093,0x10A3,0x10B3):
                mode=(full>>4)&3; v=s.f16() if mode==0 else s.rd16(s.ea(mode)); a=s.a<<8|s.b; d=a-v
                s.C=int(d<0); d&=0xFFFF; s.V=int(((a^v)&(a^d))>>15&1); s.nz16(d); return
            if full in(0x109E,0x10AE,0x10BE):
                v=s.rd16(s.ea({0x109E:1,0x10AE:2,0x10BE:3}[full])); s.y=v; s.nz16(v); return
            if full==0x108C:
                v=s.f16(); r=s.y-v; s.C=int(r<0); s.nz16(r&0xFFFF); return
            if full in(0x108E,0x10CE,0x1183):
                v=s.f16()
                if full==0x108E: s.y=v; s.nz16(v)
                elif full==0x10CE: s.s=v; s.nz16(v)
                else: r=s.u-v; s.C=int(r<0); s.nz16(r&0xFFFF)
                return
            raise Exception('op %04x at %04x'%(full,s.pc))
        hi,lo=op>>4,op&15
        # inherent
        if op==0x3A: s.x=(s.x+s.b)&0xFFFF; return
        if op==0x1D: s.a=0xFF if s.b&0x80 else 0; s.nz16(s.a<<8|s.b); return
        if op==0x3D: r=s.a*s.b; s.a,s.b=r>>8,r&0xFF; s.Z=int(r==0); s.C=s.b>>7&1; return
        if op==0x39: s.pc=s.pull()<<8|s.pull(); return
        if op==0x1A:
            v=s.f8(); s.cc=s.cc|v; return          # orcc
        if op==0x1C:
            v=s.f8(); s.cc=s.cc&v; return          # andcc
        if op==0x12: return                         # nop
        if op==0x13:                               # sync: wait for an interrupt line
            for _ in range(s.IPL*s.LF*2):
                if s.firqf and s.m[0xFF90]&0x10 or s.irqf and s.m[0xFF90]&0x20 or getattr(s,'vs',0) and s.m[0xFF03]&1: break
                s.tick()
            else: raise Exception('SYNC never woke at %04x'%s.pc)
            return
        if op==0x3B:                               # rti
            s.cc=s.pull()
            if s.Ef:
                s.a=s.pull(); s.b=s.pull(); s.dp=s.pull()
                s.x=s.pull()<<8|s.pull(); s.y=s.pull()<<8|s.pull(); s.u=s.pull()<<8|s.pull()
            s.pc=s.pull()<<8|s.pull(); return
        if op==0x1D: s.a=0xFF if s.b&0x80 else 0; s.nz16(s.a<<8|s.b); return
        if op==0x1E:
            pb=s.f8()
            if pb==0x89 or pb==0x98: s.a,s.b=s.b,s.a; return
            r1,r2=pb>>4,pb&15
            g=lambda r:{0:(s.a<<8|s.b),1:s.x,2:s.y,3:s.u,4:s.s}[r]
            def st(r,v):
                if r==0: s.a,s.b=v>>8,v&255
                else: s.setr(r-1,v)
            v1,v2=g(r1),g(r2); st(r1,v2); st(r2,v1); return
        if op==0x1F:
            pb=s.f8(); src,dst=pb>>4,pb&15
            g={0:lambda:s.a<<8|s.b,1:lambda:s.x,2:lambda:s.y,3:lambda:s.u,4:lambda:s.s,8:lambda:s.a,9:lambda:s.b}[src]()
            if dst==6: s.w=g; return       # TFR r,W (6309)
            if dst==0: s.a,s.b=g>>8&0xFF,g&0xFF
            elif dst==8: s.a=g&0xFF
            elif dst==9: s.b=g&0xFF
            else: s.setr(dst-1,g)
            return
        if op in(0x36,0x37):
            pb=s.f8()
            regs=[(0x80,'pc',16),(0x40,'s',16),(0x20,'y',16),(0x10,'x',16),(0x08,'dp',8),(0x04,'b',8),(0x02,'a',8),(0x01,'cc',8)]
            if op==0x36:
                for bit,n,w in regs:
                    if pb&bit:
                        v=getattr(s,n,0)
                        if w==16: s.u=(s.u-1)&0xFFFF; s.wr(s.u,v&0xFF); s.u=(s.u-1)&0xFFFF; s.wr(s.u,v>>8)
                        else: s.u=(s.u-1)&0xFFFF; s.wr(s.u,v)
            else:
                for bit,n,w in reversed(regs):
                    if pb&bit:
                        if w==16: v=s.rd(s.u)<<8|s.rd(s.u+1); s.u=(s.u+2)&0xFFFF
                        else: v=s.rd(s.u); s.u=(s.u+1)&0xFFFF
                        setattr(s,n,v)
            return
        if op in(0x34,0x35):
            pb=s.f8()
            regs=[(0x80,'pc',16),(0x40,'u',16),(0x20,'y',16),(0x10,'x',16),(0x08,'dp',8),(0x04,'b',8),(0x02,'a',8),(0x01,'cc',8)]
            if op==0x34:
                for bit,n,w in regs:
                    if pb&bit:
                        v=getattr(s,n,0)
                        if w==16: s.push(v&0xFF); s.push(v>>8)
                        else: s.push(v)
            else:
                for bit,n,w in reversed(regs):
                    if pb&bit:
                        if w==16: v=s.pull()<<8; v|=s.pull()
                        else: v=s.pull()
                        setattr(s,n,v)
            return
        if 0x20<=op<=0x2F or op==0x8D:
            o=s.f8(); o=o-256 if o>127 else o
            if op==0x8D: s.push(s.pc&0xFF); s.push(s.pc>>8); s.pc=(s.pc+o)&0xFFFF; return
            t={0x2B:bool(s.N),0x2C:s.N==s.V,0x2D:s.N!=s.V,0x2E:(not s.Z) and s.N==s.V,0x2F:bool(s.Z) or s.N!=s.V,0x23:bool(s.C or s.Z),0x20:True,0x24:not s.C,0x2A:not s.N,0x22:not s.C and not s.Z,0x25:bool(s.C),0x26:not s.Z,0x27:bool(s.Z)}[op]
            if t: s.pc=(s.pc+o)&0xFFFF
            return
        if op in(0x30,0x31,0x32,0x33):
            e=s.ea_idx()
            if op==0x30: s.x=e
            elif op==0x33: s.u=e; return
            elif op==0x32: s.s=e; return
            else: s.y=e
            s.Z=int(e==0); return
        if hi in(4,5):
            reg='a' if hi==4 else 'b'; v=getattr(s,reg)
            if lo==0: r=s.sub8(0,v)
            elif lo==4: s.C=v&1; r=v>>1; s.nz8(r)
            elif lo==7: s.C=v&1; r=(v>>1)|(v&0x80); s.nz8(r)
            elif lo==3: r=(~v)&0xFF; s.nz8(r); s.C=1; s.V=0
            elif lo==6: c=s.C; s.C=v&1; r=(v>>1)|(c<<7); s.nz8(r)
            elif lo==8: s.C=v>>7&1; r=(v<<1)&0xFF; s.nz8(r)
            elif lo==9: c=s.C; s.C=v>>7&1; r=((v<<1)|c)&0xFF; s.nz8(r)
            elif lo==0xA: r=(v-1)&0xFF; s.nz8(r)
            elif lo==0xC: r=(v+1)&0xFF; s.nz8(r)
            elif lo==0xD: r=v; s.nz8(r); s.V=0
            elif lo==0xF: r=0; s.nz8(0); s.C=0
            else: raise Exception('op %02x'%op)
            setattr(s,reg,r); return
        if hi in(0,6,7):
            e=s.ea({0:1,6:2,7:3}[hi])
            if lo==0xE: s.pc=e; return
            v=s.rd(e)
            if lo==0xF: s.wr(e,0); s.nz8(0); s.C=0
            elif lo==0xC: r=(v+1)&0xFF; s.wr(e,r); s.nz8(r)
            elif lo==0xA: r=(v-1)&0xFF; s.wr(e,r); s.nz8(r)
            elif lo==0xD: s.nz8(v)
            elif lo==8: r=(v<<1)&0xFF; s.C=v>>7&1; s.wr(e,r); s.nz8(r)
            else: raise Exception('op %02x'%op)
            return
        if hi>=8:
            mode=hi&3; isb=hi>=0xC
            def operand8():
                return s.f8() if mode==0 else s.rd(s.ea(mode))
            def operand16():
                return s.f16() if mode==0 else s.rd16(s.ea(mode))
            if lo==0xD and not isb: e=s.ea(mode); s.push(s.pc&0xFF); s.push(s.pc>>8); s.pc=e; return
            if lo==0x3 and isb:
                v=operand16(); a=s.a<<8|s.b; d=a+v; s.C=d>>16&1; d&=0xFFFF; s.V=int((~(a^v)&(a^d))>>15&1); s.a,s.b=d>>8,d&0xFF; s.nz16(d); return
            if lo==0x3 and not isb:
                v=operand16(); a=s.a<<8|s.b; d=a-v; s.C=int(d<0); d&=0xFFFF; s.V=int(((a^v)&(a^d))>>15&1); s.a,s.b=d>>8,d&0xFF; s.nz16(d); return
            if lo==0xC and isb: v=operand16(); s.a,s.b=v>>8,v&0xFF; s.nz16(v); return
            if lo==0xC and not isb: v=operand16(); r=s.x-v; s.C=int(r<0); s.nz16(r&0xFFFF); return
            if lo==0xD and isb: e=s.ea(mode); s.wr16(e,s.a<<8|s.b); s.nz16(s.a<<8|s.b); s.V=0; return
            if lo==0xE: v=operand16(); s.nz16(v); setattr(s,'u' if isb else 'x',v); return
            if lo==0xF and not isb: e=s.ea(mode); s.wr16(e,s.x); return
            if lo==0xF and isb: e=s.ea(mode); s.wr16(e,s.u); return
            reg='b' if isb else 'a'; R=getattr(s,reg)
            if lo==7: e=s.ea(mode); s.wr(e,R); s.nz8(R); return
            v=operand8()
            if lo==6: setattr(s,reg,v); s.nz8(v)
            elif lo==0: setattr(s,reg,s.sub8(R,v))
            elif lo==1: s.sub8(R,v)
            elif lo==0xB: setattr(s,reg,s.add8(R,v))
            elif lo==4: r=R&v; s.nz8(r); setattr(s,reg,r)
            elif lo==5: s.nz8(R&v)
            elif lo==0xA: r=R|v; s.nz8(r); setattr(s,reg,r)
            elif lo==8: r=R^v; s.nz8(r); setattr(s,reg,r)
            else: raise Exception('op %02x'%op)
            return
        raise Exception('op %02x at %04x'%(op,(s.pc-1)&0xFFFF))
