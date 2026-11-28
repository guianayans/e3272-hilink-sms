#!/usr/bin/env python3
# Extrator YAFFS2 (meu). Layout 2048+16 (packed_tags2_tags_only: seq,objId,chunkId,nBytes).
# Lê dado nao-confiavel; rodar com -I. Uso: yaffs_extract.py <img> <outdir>
import sys, struct, os

img, outdir = sys.argv[1], sys.argv[2]
data = open(img, 'rb').read()
CHUNK, OOB = 2048, 16
STEP = CHUNK + OOB
n = len(data) // STEP

objects = {}   # objId -> dict
# (objId,chunkId) -> (seq, dataoffset, nbytes) mantendo o seq mais alto
chunkmap = {}
for i in range(n):
    base = i * STEP
    oob = data[base+CHUNK:base+STEP]
    seq, objId, chunkId, nBytes = struct.unpack('<IIII', oob)
    if objId == 0 or objId == 0xffffffff:
        continue
    key = (objId, chunkId)
    prev = chunkmap.get(key)
    if prev and prev[0] > seq:
        continue
    chunkmap[key] = (seq, base, nBytes)

# headers (chunkId 0)
for (objId, chunkId), (seq, base, nBytes) in chunkmap.items():
    if chunkId == 0:
        chunk = data[base:base+CHUNK]
        t = struct.unpack('<I', chunk[0:4])[0]
        parent = struct.unpack('<I', chunk[4:8])[0]
        name = ''
        for no in (10, 12):
            cand = chunk[no:no+256].split(b'\x00')[0]
            if cand and all(32 <= c < 127 for c in cand):
                name = cand.decode('ascii', 'replace')
                break
        objects[objId] = {'type': t, 'parent': parent, 'name': name}

def path(oid):
    parts = []
    seen = set()
    while oid and oid not in seen:
        seen.add(oid)
        o = objects.get(oid)
        if not o or not o.get('name'):
            break
        parts.append(o['name'])
        oid = o.get('parent', 0)
        if oid == 1:
            break
    return '/'.join(reversed(parts))

os.makedirs(outdir, exist_ok=True)
nf = 0
allpaths = []
for objId, o in objects.items():
    p = path(objId)
    if not p:
        continue
    allpaths.append(('D' if o['type'] == 3 else 'F', p))
    if o['type'] == 1:  # regular file
        full = os.path.join(outdir, p)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, 'wb') as f:
            cids = sorted(cid for (oi, cid) in chunkmap if oi == objId and cid > 0)
            for cid in cids:
                _, base, nb = chunkmap[(objId, cid)]
                f.write(data[base:base+nb])
        nf += 1
print(f"arquivos extraidos: {nf} / objetos: {len(objects)}")
print("=== paths com config/module/sms/app/web/online ===")
import re
for t, p in sorted(allpaths, key=lambda x: x[1]):
    if re.search(r'(?i)module|switch|sms|config|\.cfg|\.xml|app|web|online|www|global|feature|mbb|capab|\.json', p):
        print(t, p)
