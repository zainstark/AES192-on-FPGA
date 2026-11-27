def gmul(a,b):
    p=0
    for _ in range(8):
        if b&1: p^=a
        hi=a&0x80; a=(a<<1)&0xFF
        if hi: a^=0x1B
        b>>=1
    return p
def inv(a):
    return 0 if a==0 else next(x for x in range(1,256) if gmul(a,x)==1)
def sbox(a):
    x=inv(a); y=x
    for i in range(1,5): y^=((x<<i)|(x>>(8-i)))&0xFF
    return y^0x63
sb=[sbox(i) for i in range(256)]
isb=[0]*256
for i,v in enumerate(sb): isb[v]=i
#for i in range(256): print(f"8'h{i:02x}: sbox_out = 8'h{sb[i]:02x};")
# repeat for isb to build the inverse table
for i in range(256): print(f"8'h{i:02x}: isb_out = 8'h{isb[i]:02x};")