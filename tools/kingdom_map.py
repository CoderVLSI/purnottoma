#!/usr/bin/env python3
"""Paints the streets of a kingdom from data/kingdom.json or data/river.json: red = trodden earth, green = paving, blue = light of the lamps at night.
A kingdom with water also gets NAME_water.png: how deep in the water a point lies, 0.5 at the bank.   kingdom_map.py [kingdom | river]"""
import json, os, struct, sys, zlib
import numpy as np
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = sys.argv[1] if len(sys.argv) > 1 else 'kingdom'
K = json.load(open(os.path.join(R, 'data', NAME + '.json')))
N, SIZE = 1024, float(K['size'])
c = (np.arange(N) + 0.5) / N * SIZE - SIZE / 2
X, Z = np.meshgrid(c, c)
rng = np.random.default_rng(3)
def noise(cell):
    n = int(SIZE / cell) + 2; g = rng.random((n, n)); u = (X + SIZE / 2) / cell; v = (Z + SIZE / 2) / cell
    i, j = u.astype(int), v.astype(int); a, b = u - i, v - j; a, b = a*a*(3-2*a), b*b*(3-2*b)
    return (g[j, i]*(1-a) + g[j, i+1]*a)*(1-b) + (g[j+1, i]*(1-a) + g[j+1, i+1]*a)*b
rag = (noise(3.0) - 0.5) * 1.6 + (noise(0.9) - 0.5) * 0.7
def seg(a, b):
    ax, az, bx, bz = *a, *b; d = np.array([bx-ax, bz-az]); t = np.clip(((X-ax)*d[0] + (Z-az)*d[1]) / max(1e-6, d @ d), 0, 1)
    return np.hypot(X-ax-t*d[0], Z-az-t*d[1])
soft = lambda d, w, f=0.9: np.clip((w - d) / f + 0.5, 0, 1)
path = np.zeros((N, N)); pave = np.zeros((N, N)); lamp = np.zeros((N, N))
for a, b, w in K['roads']:
    path = np.maximum(path, soft(seg(K['nodes'][a], K['nodes'][b]) + rag, w))
for x, z, r0, r1 in K['paving']:
    d = np.hypot(X-x, Z-z); pave = np.maximum(pave, np.minimum(soft(d, r1, 0.4), soft(-d, -r0, 0.4)))
for b in K['buildings']:
    if b[0] != 'stilt': path = np.maximum(path, soft(np.hypot(X-b[1], Z-b[2]) + rag, 5.2, 1.6))
for x, z in K['lamps'] + K['more_lamps']:
    lamp += np.exp(-((X-x)**2 + (Z-z)**2) / (2 * 3.4**2))
x, z = K['tree']; lamp += 0.9 * np.exp(-((X-x)**2 + (Z-z)**2) / (2 * 9.0**2))
img = (np.clip(np.stack([path, pave, lamp], -1), 0, 1) * 255).astype(np.uint8)
def save(img, name, kind):
    raw = b''.join(b'\0' + r.tobytes() for r in img)
    ch = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    out = os.path.join(R, 'assets/textures', name + '.png'); os.makedirs(os.path.dirname(out), exist_ok=True)
    open(out, 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', img.shape[1], img.shape[0], 8, kind, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw, 9)) + ch(b'IEND', b''))
    print(out, os.path.getsize(out) // 1024, 'KB')
save(img, NAME + '_paths', 2)
if 'channels' in K:
    W = float(K['water_size']); c = (np.arange(N) + 0.5) / N * W - W / 2; X, Z = np.meshgrid(c, c)
    deep = K['sea'] - Z
    for q in K['channels']:
        p = q['points']
        for _ in range(3):      # the same corner cutting as in river.gd
            p = [p[0]] + [[a[0]*u + b[0]*(1-u), a[1]*u + b[1]*(1-u)] for a, b in zip(p, p[1:]) for u in (.75, .25)] + [p[-1]]
        for a, b in zip(p, p[1:]): deep = np.maximum(deep, q['half'] - seg(a, b))
    save((np.clip(0.5 + deep / 8.0, 0, 1) * 255).astype(np.uint8)[..., None], NAME + '_water', 0)
