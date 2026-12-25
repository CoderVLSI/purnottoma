#!/usr/bin/env python3
"""Build GLBs from the Bob scripts in art/. Usage: build_models.py [--render DIR] [--bob PATH] [names...]"""
import argparse, os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A = argparse.ArgumentParser(); A.add_argument('names', nargs='*'); A.add_argument('--render'); A.add_argument('--no-glb', action='store_true')
A.add_argument('--bob', default=os.environ.get('BOB', 'bob')); A.add_argument('-j', type=int, default=3); A.add_argument('--view', default='front'); A.add_argument('--clip', default='bless'); A.add_argument('--crowd', help='write light people with the clips of a crowd into this folder, for tools/bake_crowd.gd')
a = A.parse_args()
rd = lambda p: re.sub(r'^#include (\w+)$', lambda m: rd(f'lib/{m[1]}.pipe'), open(os.path.join(R, 'art', p)).read(), flags=re.M)
CAM = {'front': '(1.3,-3.6,1.5)', 'back': '(-1.6,3.4,1.7)', 'face': '(0.25,-1.0,1.78)', 'side': '(3.6,-0.5,1.4)'}
def avatar(name, kind='avatars'):
    head, _, extra = rd(f'{kind}/{name}.pipe').partition('#--- parts')
    s = rd('lib/head.pipe')
    # a header line replaces the default of the same name
    names = set(re.findall(r'^(\w+)\s*=', head, re.M))
    s = '\n'.join(l for l in s.split('\n') if not (m := re.match(r'(\w+)\s*=', l)) or m[1] not in names)
    val = lambda k: float(re.findall(rf'^{k}\s*=\s*([\d.]+)', s + '\n' + head, re.M)[-1])
    s += '\n' + head + rd('lib/body.pipe')
    if val('human'): s += rd('lib/face.pipe')
    if val('human') and val('hair_len') > 0: s += rd('lib/hair.pipe')
    if val('crown_n') > 0: s += rd('lib/crown.pipe')
    if re.search(r'^sits\s*=', head, re.M):      # a form that can sit down beside someone, in the pose of the crowd
        s = re.sub(r'^clips\(.*$', lambda m: m[0].replace(', once', ', sit=2.4, once'), s, flags=re.M)
        s = re.sub(r'^p = if_cast.*$', lambda m: '_v = sin(2*pi*t/2.4)\n' + re.search(r'^_pq = .*$', rd('lib/crowd.pipe'), re.M)[0] + '\n' + m[0].replace('p = if_cast', 'p = _pq if clip=="sit" else (if_cast', 1) + ')', s, flags=re.M)
    if kind == 'people':        # plain folk: lighter meshes, no gold, their own clips and poses
        s = re.sub(r'^clips\(.*$', 'clips("idle", "run", %sbless=3.0, sorrow=4.0)' % ('"attack", ' if 'fighter' in head else ''), s, flags=re.M)
        s = re.sub(r'^p = if_cast.*$', lambda m: (rd('lib/people.pipe').strip().rpartition('\np = ')[0] + '\n' + rd('lib/crowd.pipe').strip() if a.crowd else rd('lib/people.pipe').strip()), s, flags=re.M)
        if a.crowd: s = re.sub(r'^clips\(.*$', 'clips("idle", "walk", bless=3.0, cheer=1.2, sit=2.4, talk=2.4)', s, flags=re.M)
        s = re.sub(r'^(armlets|collar|belt|anklets|bracelets|sash_trim|earrings|mark)\s*=.*\n', '', s, flags=re.M)
        s = s.replace('remesh(0.016)', 'remesh(0.022)').replace('remesh(0.017)', 'remesh(0.024)')
    return s + extra
def one(path):
    kind, name = os.path.split(path)
    s = avatar(name, kind) if kind in ('avatars', 'people') else rd(path + '.pipe')
    with tempfile.TemporaryDirectory() as d:
        out = os.path.join(a.crowd or os.path.join(R, 'assets/models'), name + '.glb'); f = os.path.join(d, name + '.pipe'); err = ''
        open(f, 'w').write(s)
        if not a.no_glb:
            p = subprocess.run([a.bob, 'eval', '-q', '--fps', '20', '--out', out] + ([] if 'clips(' in s else ['--scene']) + [f], capture_output=True, text=True); err += p.stdout + p.stderr
            if p.returncode: return f'FAIL {name}\n{err}'
        if a.render:
            os.makedirs(a.render, exist_ok=True)
            if 'clips(' in s:
                s2 = re.sub(r'^clips\(.*$', f'clip="{a.clip}"', s, flags=re.M).replace('p = jiggle', '#p = jiggle')
                look = '(0,0,1.72)' if a.view == 'face' else '(0,0,1.05)'
                s2 += f'\nworld(top=(0.35,0.4,0.6),horizon=(0.8,0.75,0.7),strength=0.8)\nsun(dir=(0.5,0.9,-0.9),strength=3)\ncamera({CAM[a.view]},{look},fov=36)\nrender(size=(480,640),spp=12)\n'
                open(f, 'w').write(s2)
            p = subprocess.run([a.bob, 'eval', '-q', '--frames', '1', '--render', os.path.join(a.render, f'{name}_{a.view}.png'), f], capture_output=True, text=True); err += p.stdout + p.stderr
            if p.returncode: return f'FAIL {name}\n{err}'
        return f'ok {name} {os.path.getsize(out)//1024 if os.path.exists(out) else 0} KB {err.strip()}'
allp = [f'{k}/{f[:-5]}' for k in sorted(os.listdir(os.path.join(R, 'art'))) if k != 'lib' and os.path.isdir(os.path.join(R, 'art', k)) for f in sorted(os.listdir(os.path.join(R, 'art', k))) if f.endswith('.pipe')]
todo = [p for p in allp if not a.names or os.path.basename(p) in a.names]
bad = 0
with ThreadPoolExecutor(a.j) as ex:
    for r in ex.map(one, todo): print(r, flush=True); bad |= r.startswith('FAIL')
sys.exit(bad)
