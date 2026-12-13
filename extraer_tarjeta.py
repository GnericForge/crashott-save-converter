import struct, pathlib, json, hashlib, argparse
parser=argparse.ArgumentParser(description='Extrae archivos de una tarjeta PS2; no convierte aún el guardado a Xbox 360.')
parser.add_argument('tarjeta', type=pathlib.Path)
parser.add_argument('salida', type=pathlib.Path)
args=parser.parse_args()
src=args.tarjeta
b=src.read_bytes()
assert b.startswith(b'Sony PS2 Memory Card Format ')
page,ppc=struct.unpack_from('<HH',b,40)
clusters,alloc,end,root=struct.unpack_from('<IIII',b,48)
stride=len(b)//(clusters*ppc)
assert stride in (page,page+page//32)
d=b''.join(b[i:i+page] for i in range(0,len(b),stride))
cs=page*ppc
def cluster(n):
    assert 0<=n<clusters
    return d[n*cs:(n+1)*cs]
ifcs=struct.unpack_from('<32I',d,80)
fat=[]
for i in ifcs:
    if len(fat)>=clusters: break
    if i==0xffffffff: break
    for j in struct.unpack('<'+'I'*(cs//4),cluster(i)):
        if len(fat)>=clusters: break
        if j==0xffffffff: break
        fat.extend(struct.unpack('<'+'I'*(cs//4),cluster(j)))
def chain(c):
    seen=set(); out=bytearray()
    while c!=0x7fffffff:
        assert c not in seen and 0<=c<len(fat)
        seen.add(c); out.extend(cluster(c+alloc))
        n=fat[c]; assert n&0x80000000
        c=n&0x7fffffff
    return bytes(out)
out=args.salida; out.mkdir(parents=True,exist_ok=False)
manifest=[]
def walk(c,p='',count=None):
    data=chain(c)
    if count is None: count=struct.unpack_from('<I',data,4)[0]
    for n in range(count):
        e=data[n*512:(n+1)*512]
        mode=struct.unpack_from('<H',e)[0]
        if not mode&0x8000: continue
        name=e[64:96].split(b'\0')[0].decode('ascii','replace')
        if name in ('.','..'): continue
        assert '/' not in name and '\\' not in name
        size,start=struct.unpack_from('<I',e,4)[0],struct.unpack_from('<I',e,16)[0]
        path=p+'/'+name if p else name
        if mode&0x20: walk(start,path,size)
        elif mode&0x10:
            content=chain(start)[:size]
            dest=out/path; dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(content)
            manifest.append(dict(path=path,size=size,sha256=hashlib.sha256(content).hexdigest()))
walk(root)
print(json.dumps(manifest,indent=2))
(out/'manifest.json').write_text(json.dumps(manifest,indent=2))

