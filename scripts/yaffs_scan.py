#!/usr/bin/env python3
# Analisador YAFFS2 (meu, para mapear layout + achar configs). Lê dado não-confiável; rodar com -I.
import sys, struct, re

data = open(sys.argv[1], 'rb').read()
N = len(data)

def readname(off, noff):
    raw = data[off+noff:off+noff+64]
    z = raw.split(b'\x00')[0]
    if 1 <= len(z) <= 50 and all(32 <= c < 127 for c in z):
        return z.decode('ascii', 'replace')
    return None

# 1) descobrir o passo (chunk) contando object headers validos
cand_steps = [2048, 2112, 2048+16, 2048+64, 2048+128, 512, 528, 1024, 4096, 4224, 4096+128]
best = (0, 0, 10)
for step in cand_steps:
    for noff in (10, 12):
        hits = 0
        for off in range(0, min(N, 6_000_000), step):
            if off+16 > N: break
            t = struct.unpack('<I', data[off:off+4])[0]
            if t in (1, 2, 3, 4, 5) and readname(off, noff):
                hits += 1
        if hits > best[1]:
            best = (step, hits, noff)
    print(f"step={step} -> testado")
step, hits, noff = best
print(f"BEST step={step} hits={hits} name_off={noff}")

# 2) listar todos os objetos (offset, tipo, nome), destacando configs
if step == 0:
    print("nenhum layout detectado"); sys.exit(0)
objs = []
for off in range(0, N, step):
    if off+16 > N: break
    t = struct.unpack('<I', data[off:off+4])[0]
    if t in (1, 2, 3, 4, 5):
        nm = readname(off, noff)
        if nm:
            objs.append((off, t, nm))
print(f"total objetos: {len(objs)}")
print("=== nomes com module/switch/sms/config/xml/cfg ===")
for o, t, n in objs:
    if re.search(r'(?i)module|switch|sms|config|\.cfg|\.xml|net\.|global|feature|capab|mbb', n):
        print(f"{hex(o)} type={t} {n}")
print("=== amostra de 40 nomes ===")
for o, t, n in objs[:40]:
    print(f"{hex(o)} t{t} {n}")
