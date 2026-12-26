#!/usr/bin/env python3
"""Writes data/bridge.json: Setupura, the City Between, a city built on a bridge in Svarga. A spine that bends three times and widens into three
plazas, eight platforms on arms to its sides, houses that overhang the edge, five kite-towers, and the roads of the wind round, over and under it.
The same numbers serve bridge.gd, which builds the deck from them. Afterwards run tools/kingdom_map.py bridge to paint the street."""
import collections, json, math, os, random
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data')
rng = random.Random(7)
rd = lambda p: [round(q, 2) for q in p]
def to_seg(p, a, b):
    dx, dz = b[0]-a[0], b[1]-a[1]; l = dx*dx + dz*dz
    t = 0 if l == 0 else max(0, min(1, ((p[0]-a[0])*dx + (p[1]-a[1])*dz) / l))
    return math.hypot(p[0]-a[0]-t*dx, p[1]-a[1]-t*dz)
SOUTH, NORTH, STEP = 132, -122, 2                       # the gate, and where the finished part ends
GAP = [-8, -26]                                         # the broken middle span
W = 3 * math.pi / 260
mid = lambda z: 14 * math.sin(W * (130 - z))
bend = lambda z: -14 * W * math.cos(W * (130 - z))      # dx/dz
def bump(z, c, flat, soft):
    t = max(0, min(1, (flat + soft - abs(z - c)) / soft)); return t*t*(3 - 2*t)
half = lambda z: 8.2 + 6.6 * bump(z, 80, 11, 9) + 8.6 * bump(z, 20, 12, 9) + 6.2 * bump(z, -70, 10, 9) - 2.0 * max(0, min(1, (-104 - z) / 14))
def P(z, off, y=None):                                  # beside the middle of the bridge: off metres to the east
    n = math.hypot(1, bend(z)); p = [mid(z) + off / n, z - off * bend(z) / n]
    return rd(p) if y is None else rd([p[0], y, p[1]])
def along(p):                                           # where on the bridge a point lies: z, and how far to the side
    z = min((q / 4 for q in range(NORTH*4, SOUTH*4 + 1)), key=lambda q: math.dist(p, (mid(q), q)))
    n = math.hypot(1, bend(z)); return z, (p[0]-mid(z)) / n - (p[1]-z) * bend(z) / n
SPINE = [[*P(z, 0), round(half(z), 2)] for z in range(SOUTH, NORTH - 1, -STEP)]

# platforms on arms: z of the arm, side, length of the arm between the edges, radius
PLAT = [[106, -1, 9, 9.5, "the ferrymen's mooring"], [42, 1, 14, 8, "the lamp garden"], [54, -1, 9, 11, "the kite-makers' yard"], [-17, 1, 0, 10, "the masons' yard"],
        [-44, -1, 14, 8, "the singing garden"], [-52, 1, 9, 10, "the messengers' rest"], [-94, -1, 14, 8, "the last garden"], [-100, 1, 9, 9.5, "the north tower"]]
PLATFORMS, ARMS = [], []
for i, (z, s, l, r, name) in enumerate(PLAT):
    c = P(z, s * (27 if i == 3 else half(z) + l + r)); PLATFORMS.append([*c, r])
    for zz in ((2, -36) if i == 3 else (z,)):
        a = P(zz, s * (half(zz) - 1.2)); d = math.dist(a, c); b = rd([c[0] + (a[0]-c[0]) * (r-1.4) / d, c[1] + (a[1]-c[1]) * (r-1.4) / d])
        arm = {"a": a, "b": b, "half": 1.8, "to": i}
        if l == 14:                                     # broken: 8.8 metres are missing in its middle
            L = math.dist(a, b); arm["gap"] = [round(L/2 - 4.4, 2), round(L/2 + 4.4, 2)]
        ARMS.append(arm)
TOWERS = [0, 2, 3, 5, 7]                                # on which platforms the kite-towers stand
def out(i, d, turn=0.0):                                # a point on a platform, d metres from its middle, away from the bridge
    a = next(q for q in ARMS if q["to"] == i); c = PLATFORMS[i]; f = a["a"] if i != 3 else P(-17, 8); t = math.atan2(c[0]-f[0], c[1]-f[1]) + math.radians(turn)
    return rd([c[0] + math.sin(t)*d, c[1] + math.cos(t)*d])
TOWERS_AT = [[*out(i, 4.6), round(math.atan2(PLATFORMS[i][0]-out(i, 4.6)[0], PLATFORMS[i][1]-out(i, 4.6)[1]), 4)] for i in TOWERS]

NODES, ROADS = {}, []
def street(names, w):
    ROADS.extend([a, b, w] for a, b in zip(names, names[1:]))
south = []
for i, z in enumerate((118, 106, 97)): NODES[f"A{i}"] = P(z, 0); south.append(f"A{i}")
NODES["M0"] = NODES.pop("A0"); south[0] = "M0"
for s, n in ((-1, "W"), (1, "E")):                      # two streets over each of the outer plazas
    l = []
    for i, z in enumerate((90, 80, 70)): NODES[f"P{n}{i}"] = P(z, s*5.4); l.append(f"P{n}{i}")
    street(["A2"] + l + ["B0"], 1.9)
for i, z in enumerate((63, 54, 42)): NODES[f"B{i}"] = P(z, 0)
street(south, 2.4); street(["B0", "B1", "B2"], 2.4)
ring = []
HEARTH = P(20, 0); TURN = math.atan2(bend(20), 1)
for i in range(10):
    a = TURN + i * math.tau / 10; NODES[f"H{i}"] = rd([HEARTH[0] + math.sin(a)*8.6, HEARTH[1] + math.cos(a)*8.6]); ring.append(f"H{i}")
street(ring + ring[:1], 2.2); NODES["C0"] = P(3, 0); street(["B2", "H0"], 2.4); street(["H5", "C0"], 2.4); NODES["C1"] = P(-5, 0); street(["C0", "C1"], 2.2)
NODES["D0"] = P(-29, 0)
for i, z in enumerate((-36, -44, -52, -60)): NODES[f"D{i+1}"] = P(z, 0)
street([f"D{i}" for i in range(5)], 2.4)
for s, n in ((-1, "W"), (1, "E")):
    l = []
    for i, z in enumerate((-66, -74)): NODES[f"Q{n}{i}"] = P(z, s*5.0); l.append(f"Q{n}{i}")
    street(["D4"] + l + ["E0"], 1.9)
for i, z in enumerate((-83, -94, -100, -112)): NODES[f"E{i}"] = P(z, 0)
street([f"E{i}" for i in range(4)], 2.2)
at_z = {106: "A1", 42: "B2", 54: "B1", 2: "C0", -36: "D1", -44: "D2", -52: "D3", -94: "E1", -100: "E2"}
CROSS = []                                              # the ways that lead over a gap: only when there is ice in it
for i, (z, s, l, r, name) in enumerate(PLAT):
    c = PLATFORMS[i]; NODES[f"T{i}"] = rd([c[0], c[1]]) if i not in TOWERS else out(i, -1.2)
    for zz in ((2, -36) if i == 3 else (z,)):
        if i == 3:                                      # the masons' way bends where it meets the deck and the platform
            arm = next(q for q in ARMS if q["to"] == 3 and q["a"] == P(zz, s * (half(zz) - 1.2))); n = f"X{'S' if zz > 0 else 'N'}"
            NODES[n + "0"] = rd([arm["a"][0] + (arm["b"][0]-arm["a"][0]) * .06, arm["a"][1] + (arm["b"][1]-arm["a"][1]) * .06]); NODES[n + "1"] = arm["b"]; ROADS += [[at_z[zz], n + "0", 1.5], [n + "0", n + "1", 1.5], [n + "1", "T3", 1.5]]
        else: (CROSS if l == 14 else ROADS).append([at_z[zz], f"T{i}", 1.5])
CROSS.append(["C1", "D0", 2.2])
NODES["G"] = P(130, 0); ROADS.append(["G", "M0", 2.0])

# four gaps: where he begins, where he comes to, how many stones wide
def gap_of(i):
    a = next(q for q in ARMS if q["to"] == i); L = math.dist(a["a"], a["b"]); f = lambda d: rd([a["a"][0] + (a["b"][0]-a["a"][0])*d/L, a["a"][1] + (a["b"][1]-a["a"][1])*d/L]); return f(a["gap"][0]), f(a["gap"][1])
GAPS = [[*gap_of(1), 1], [P(GAP[0], 0), P(GAP[1], 0), 3], [*gap_of(4), 1], [*gap_of(6), 1]]
back = lambda a, b, d: rd([a[0] - (b[0]-a[0]) * d / math.dist(a, b), a[1] - (b[1]-a[1]) * d / math.dist(a, b)])
SPANS_AT = [back(a, b, 1.6) for a, b, _ in GAPS]
FAR = [out(1, 2.5, 50), P(-31.5, 3.4), out(4, 2.5, 50), out(6, 2.5, -50)]

GATE = P(128, 0); HALL = [*P(80, 15.4), round(-math.pi/2 + math.atan2(bend(80), 1), 4)]
TROUBLES = [P(66.5, 0.6), P(-3.6, 3.8), P(-101, -3.6)]
HEARTHS_AT = [P(112, 4.4), P(88, -10.4), P(59, -4.4), P(39.5, 4.6), P(-40, 4.4), P(-79, -9.0), P(-107, 3.9)]
SPEAKERS_AT = {"vayuna": P(80, 7.9), "setuka": P(-121.4, 1.2), "dhruvi": out(2, 5.0, 112), "tarka": out(0, 5.2, -110), "shila": out(3, 5.2, 120), "patrika": P(73, 9.0)}
STONES_AT = [P(121, -4.6), P(29.5, -9.6), P(-32, -4.4), P(-114, -3.6)]
STALLS = [P(89, 9.4), P(80, -11.6), P(73.5, -10.6), P(31, 11.6), P(22, 14.0), P(12.6, 12.8), P(23, -13.4), P(13.4, -13.0), P(-65, 10.4), P(-73, 10.8), P(-69, -11.0)]
MASTS = [P(80, 0), P(-70, 0), P(31.6, -13.6), P(8.4, 10.2), P(8.4, -10.2), P(100.5, 6.4), out(5, 6.4, 100), out(0, 6.8, 100)]
TREES = [out(1, 5.4, a) for a in (-60, 0, 100)] + [out(4, 5.4, a) for a in (-90, 0, 80)] + [out(6, 5.4, a) for a in (0, 75, -100)] + [P(94, 7.6), P(66.8, -8.4), P(35.4, -10.6), P(35.2, 9.6), P(-61.5, 7.6), P(-80.5, 7.8), out(2, 7.4, -70), out(3, 6.8, -50), out(5, 6.6, -80)]
# letters: where one lies, and to whom it goes
LETTERS_AT = [P(94.6, -6.3), P(27, 13.2), P(-37.5, -4.6), out(5, 5.4, -100), P(-90, 4.2)]
TO_AT = [P(6, -7.4), P(100, -4.6), P(-83.5, -3.4), out(2, 7.6, 62), P(46, -4.4)]
LETTERS = [
 {"to": "Beni, who bakes", "model": "kt_m", "text": "Beni! The bread that you gave me for the road was so hard that I hit a demon with it. It went away. Please send four more. Your brother.", "says": "He is alive! He is alive, and he still has something to say about my bread!"},
 {"to": "Suri, who keeps the first lamp", "model": "dv_f", "text": "I am the one who went past you every evening for eleven years and said good evening. I should have liked to say something else. I shall be there again on Thursday, and I shall say good evening.", "says": "Thursday. That was... is it Thursday today? Do I look like somebody on a Thursday?"},
 {"to": "Old Rauh, of the masons", "model": "ms_m", "text": "Master. You once told me that my arch would not stand. I was so angry that I built it eight times. The eighth is standing. I wanted you to know who built the first seven.", "says": "I never said that it would not stand. I said: not yet. ...Eight times. Give it here again."},
 {"to": "Chiti, who is seven", "model": "patra", "text": "Dear Chiti, the tooth has been received in good order. We have looked at it for a long time. It is a very good one. The moon has been told.", "says": "THE MOON KNOWS! I have to tell everybody! No. First I have to tell the hole."},
 {"to": "Whoever finds this", "model": "mg_f", "text": "I do not know anyone on the bridge. But someone there must be sad today, and has had no post. So this is for you. It is only a letter. I wrote it sitting in the sun.", "says": "I have carried letters for thirty years. This is the first one I ever got. Is that not silly, to cry in uniform."}]
SPANS = [
 {"mason": "Ila, a mason", "model": "ms_f", "name": "Harun, who waters the lamps", "who": "raghu", "says": "Nine weeks. I had eleven lamps to talk to, and they are good listeners. But they never once asked how I was."},
 {"mason": "Tolu, a mason", "model": "ms_m", "name": "Granny Mai, who is afraid of rope", "who": "amma", "says": "My sister lives over there. We have shouted across to each other every evening. We were quarrelling, so it was quite convenient. But now I should like to go over and lose."},
 {"mason": "Rekha, a mason", "model": "ms_f", "name": "Veena, who sings to bean plants", "who": "gn_f", "says": "They grew right across the hole, my beans, to see where you all were. Look at them. They were quicker than the council."},
 {"mason": "Bodo, a mason", "model": "ms_m", "name": "Sanju, who came to the wedding", "who": "kt_f", "says": "I only went in to fetch some flowers! Is the wedding over? Do not tell me. Did they keep me any cake? Do not tell me that either."}]

# the roads of the wind: loops, each point beside, over or under the bridge
def loop(l): return [rd(p) for p in l]
long_way = [P(z, -(half(z) + 9.5 + 2.0*math.sin(z/19)), 7 + 9*math.sin(z/17.0 + 0.6)) for z in range(104, -113, -12)]
long_way += [[-12, 14, -140], [4, 22, -152], [22, 20, -143]]
long_way += [P(z, half(z) + 10.5 + 2.0*math.sin(z/16), 6 + 9*math.sin(z/18.0 + 2.4)) for z in range(-110, 105, 12)]
long_way += [[26, 16, 124], [12, 25, 146], [-10, 24, 146], [-26, 16, 126]]
TURNS = 80.0                                            # metres along the bridge for once round it; it passes under the deck at 0, 80, -80
needle = []
for z in range(96, -105, -8):
    a = z / TURNS * math.tau
    needle.append(P(z, 25 * math.sin(a), 3.5 - 19.5 * math.cos(a)))
needle += [[*P(-114, -26, 6)], [-10, -6, -138], [6, -14, -139], [*P(-122, 2, -15)]]
needle += [P(z, 0, -15) for z in range(-108, 109, 12)] + [P(120, 6, -13), P(131, 18, -4), P(126, 32, 10), P(110, 33, 18)]
high = [[round(62 * math.sin(a), 2), round(40 + 6 * math.sin(2*a), 2), round(128 * math.cos(a), 2)] for a in (math.tau * i / 20 for i in range(20))]
TRIES = [[(1, 1)], [(0, 1)]]                            # (turns of pushing, seed): if the city changes, let it try others, (0 to 30, 1 to 3)
WINDS = [{"name": "The Long Way", "need": 1, "points": loop(long_way), "color": "#35b8a4", "tries": TRIES[0]}, {"name": "The Needle", "need": 1, "points": loop(needle), "color": "#f0784f", "tries": TRIES[1]}, {"name": "The High Road", "need": 2, "points": loop(high), "color": "#6f86ee", "tries": [(30, 1)]}]
PIERS = [z for z in (112, 72, 40, -40, -112)]
LANDINGS = [[*out(i, -1.4), 0, PLAT[i][4]] for i in TOWERS] + [[*P(83, -2.6), 1, "the House of Letters"], [*P(12.5, 7.4), 1, "the Great Hearth"], [*P(-66, 0.2), 1, "the northern plaza"], [*P(-116, 0), 1, "the unfinished end"]]

road_gap = lambda p: min(to_seg(p, NODES[a], NODES[b]) - w for a, b, w in ROADS + CROSS)
def edge(p):                                            # metres to the edge of the deck or of the platform
    z, o = along(p); d = [half(z) - abs(o)] + [r - math.dist(p, (x, zz)) for x, zz, r in PLATFORMS]; return max(d)
hall = [P(80 + x, 16.2) for x in (-6, 0, 6)]
keep = [(HEARTH, 5.4), (P(128, 5), 2.5), (P(128, -5), 2.5), (HALL[:2], 4)] + [(p, 5.6) for p in hall] + [(p, 3.0) for p in TROUBLES] + [(p, 2.0) for p in HEARTHS_AT] + [(p, 1.5) for p in SPEAKERS_AT.values()] + [(p, 1.5) for p in STONES_AT] + [(p, 1.8) for p in STALLS] + [(p, .8) for p in MASTS] + [(p, 1.0) for p in TREES]
keep += [(t[:2], 3.6) for t in TOWERS_AT] + [(p, 1.7) for p in LETTERS_AT + TO_AT] + [(p, 1.6) for p in FAR] + [(p, 2.0) for p in SPANS_AT] + [(l[:2], 2.6) for l in LANDINGS]
arms_free = lambda p, r: all(to_seg(p, a["a"], a["b"]) > r + 2.2 for a in ARMS)
free = lambda p, r: road_gap(p) > r and arms_free(p, r) and all(math.dist(p, q) > r + k for q, k in keep)
houses = []; SIZE = {"house": 3.4, "house2": 3.1, "house3": 3.6}
for s in (-1, 1):                                       # rows that overhang either edge
    z = 119.0
    while z > -108:
        kind = rng.choice(["house3", "house", "house3", "house2", "house3"]); w = SIZE[kind]; p = P(z, s * (half(z) + 0.7))
        if not (GAP[1] - w - 1 < z < GAP[0] + w + 1) and free(p, w - 0.25) and all(math.dist(p, h[1:3]) > w + SIZE[h[0]] + 0.55 for h in houses):
            houses.append([kind, *p]); z -= w * 2 + 0.3
        else: z -= 0.5
for i in (0, 2, 3, 5, 7, 1, 4, 6):                      # and one or two on the platforms
    n = 0
    for t in range(-150, 151, 6):
        kind = ["house2", "house"][(i + n) % 2]; w = SIZE[kind]; p = out(i, PLATFORMS[i][2] + 0.6, t)
        if n < 2 and free(p, w - 0.3) and arms_free(p, w + 1.0) and all(math.dist(p, h[1:3]) > w + SIZE[h[0]] + 0.6 for h in houses) and abs(along(p)[1]) > half(along(p)[0]) + 5: houses.append([kind, *p]); n += 1
LAMPS = []
for a, b, w in ROADS:
    if a[0] == "H" or b == "M0" and a == "G": continue
    A, B = NODES[a], NODES[b]; d = math.dist(A, B); n = max(1, round(d / 11))
    for k in range(n):
        t = (k + .5) / n; sg = 1 if len(LAMPS) % 2 else -1
        for q in (sg, -sg):
            p = rd([A[0] + (B[0]-A[0])*t - (B[1]-A[1])/d*(w+1.0)*q, A[1] + (B[1]-A[1])*t + (B[0]-A[0])/d*(w+1.0)*q])
            if edge(p) > 0.8 and road_gap(p) > 0.5 and all(math.dist(p, x) > c + 0.3 for x, c in keep) and all(math.dist(p, h[1:3]) > SIZE[h[0]] + 0.4 for h in houses) and all(math.dist(p, x) > 7 for x in LAMPS) and arms_free(p, -0.2): LAMPS.append(p); break
for i in range(10):
    a = TURN + (i + .5) * math.tau / 10; p = rd([HEARTH[0] + math.sin(a)*12, HEARTH[1] + math.cos(a)*12])
    if all(math.dist(p, x) > c + 0.3 for x, c in keep) and road_gap(p) > .4: LAMPS.append(p)

# the roads of the wind keep clear of everything that stands there
AIR = [(h[1], h[2], SIZE[h[0]] + 0.4, 11.0) for h in houses] + [(t[0], t[1], 3.2, 17.0) for t in TOWERS_AT] + [(*GATE, 6, 11), (*HALL[:2], 9, 13.5), (*HEARTH, 3.2, 6.5)] + [(*m, .4, 9) for m in MASTS]
def escape(p):                                          # the shortest way out of whatever is at p, or None
    x, y, z = p; best = None
    def way(cost, v):
        nonlocal best
        if cost > 0.01 and (best is None or cost < best[0]): best = (cost, v)
    s, o = near_z(x, z); hs = half(s); n = math.hypot(1, bend(s)); ea = (1 / n, -bend(s) / n); sg = 1 if o >= 0 else -1
    for cx, cz, r, top in AIR:
        d = math.dist((x, z), (cx, cz)) or .01
        if d < r + 3.6 and -4 < y < top + 2.6: way(top + 2.6 - y, (0, top + 2.6 - y, 0)); k = r + 3.6 - d; way(k * 1.3, ((x-cx)/d*k, 0, (z-cz)/d*k))
    for cx, cz, r in PLATFORMS:
        d = math.dist((x, z), (cx, cz)) or .01; reach = r + 2.6 if y > -9 else r * .5 + 2.6
        if d < reach and -21 < y < 5.5: way(5.5 - y, (0, 5.5 - y, 0)); k = reach - d; way(k * 1.1, ((x-cx)/d*k, 0, (z-cz)/d*k))
    if -125 < s < 134 and abs(o) < hs + 2.6 and -8.6 < y < 5.5:
        way(5.5 - y, (0, 5.5 - y, 0)); way(y + 8.6, (0, -8.6 - y, 0)); k = hs + 2.6 - abs(o); way(k, (ea[0]*sg*k, 0, ea[1]*sg*k))
    for zz in PIERS:
        if abs(s - zz) < 5 and y < -3 and 4.2 < abs(o) < 16.5:
            k = 4.2 - abs(o); way(-k, (ea[0]*sg*k, 0, ea[1]*sg*k)); k = 16.5 - abs(o); way(k, (ea[0]*sg*k, 0, ea[1]*sg*k))
    return best
def near_z(x, z):                                       # along(), quickly
    s = z
    for _ in range(5): b = bend(s); s += ((x - mid(s)) * b + z - s) / (1 + b * b)
    b = bend(s); return s, ((x - mid(s)) - (z - s) * b) / math.hypot(1, b)
LEAVE = [[t[0] + math.sin(t[2]) * 7.8, 18.5, t[1] + math.cos(t[2]) * 7.8] for t in TOWERS_AT]      # where a kite comes from its tower
def tamed(w, turns, seed):
    rng = random.Random(seed); pts = [list(p) for p in w["points"]]; n = len(pts); left = 1
    for turn in range(turns):
        move = [[0, 0, 0] for _ in pts]; left = 0
        for i in range(n):
            a, b, c, d = pts[i-1], pts[i], pts[(i+1) % n], pts[(i+2) % n]
            for k in range(8):
                t = k / 8; q = [.5*(2*b[j] + (c[j]-a[j])*t + (2*a[j]-5*b[j]+4*c[j]-d[j])*t*t + (3*b[j]-a[j]-3*c[j]+d[j])*t**3) for j in range(3)]
                e = escape(q)
                if e:
                    left += 1
                    for j in range(3):
                        for idx, f in ((i, 1-t), ((i+1) % n, t)):
                            v = e[1][j] * f * .55
                            if abs(v) > abs(move[idx][j]): move[idx][j] = v
        if not left: break
        for p, m in zip(pts, move):
            for j in range(3): p[j] += m[j]
    if left or w["name"] != "The High Road":            # what the pushing did not solve is found by trying, never making a sharp bend
        at_k = lambda a, b, c, d, t: [.5*(2*b[j] + (c[j]-a[j])*t + (2*a[j]-5*b[j]+4*c[j]-d[j])*t*t + (3*b[j]-a[j]-3*c[j]+d[j])*t**3) for j in range(3)]
        def bad(i):                                     # how badly the piece after point i touches, and how it bends there
            a, b, c, d = pts[i % n - 1], pts[i % n], pts[(i+1) % n], pts[(i+2) % n]
            return sum(.5 + e[0] for k in range(16) for e in [escape(at_k(a, b, c, d, k / 16))] if e)
        def bend_at(i): a, b, c = pts[i % n - 1], pts[i % n], pts[(i+1) % n]; return .02 * max(0, math.dist([a[j] + c[j] for j in range(3)], [2*b[j] for j in range(3)]) - 7) ** 2
        def steep(i): a, b = pts[i % n], pts[(i+1) % n]; return 3 * max(0, abs(a[1]-b[1]) / (math.dist(a[::2], b[::2]) + .1) - .75)      # no kite climbs a wall
        meet = 1 if w["name"] == "The Needle" else 0      # the ringed road begins at the second tower, and the others leave it room
        far1 = lambda: min(math.dist(at_k(pts[q-1], pts[q], pts[(q+1) % n], pts[(q+2) % n], k / 4), LEAVE[1]) for q in range(n) for k in range(4))
        room = lambda: .3 * (max(0, far1() - 4) if meet else max(0, 17 - far1()))
        cost = lambda i: room() + sum(bad(q) + steep(q) + bend_at(q) for q in range(i-3, i+4))
        for tries in range(9000):
            if tries % 200 == 0:
                sick = [i for i in range(n) if bad(i) > 0 or bend_at(i) > 1.2 or steep(i) > 0]
                if not sick and room() < .3: break
                sick = sick or list(range(n))
            i = rng.choice(sick) + rng.choice((-1, 0, 1, 2)); both = [i % n] + ([(i+1) % n] if rng.random() < .4 else []); old = [pts[q] for q in both]
            was = cost(i); s = rng.choice((.6, 2, 5))
            by = [rng.gauss(0, s) for _ in range(3)]
            for q in both: pts[q] = [v + w_ for v, w_ in zip(pts[q], by)]; pts[q][1] = max(-20, min(30, pts[q][1]))
            if cost(i) >= was:
                for q, o in zip(both, old): pts[q] = o
        bend = max(math.dist([pts[q-1][j] + pts[(q+1) % n][j] for j in range(3)], [2*pts[q][j] for j in range(3)]) for q in range(n))
        return [sum(1 for i in range(n) if bad(i) > 0), round(sum(map(steep, range(n))) + sum(map(bend_at, range(n))) + room(), 2)], pts, "touch and strain %s, sharpest bend %.0f, tower %.0f m" % ("%s", bend, far1())
    return [0, 0], pts, "%s"
for w in WINDS:                                         # some tries, and the best of them
    best = min((tamed(w, turns, seed) for turns, seed in w.pop("tries")), key=lambda q: q[0]); w["points"] = loop(best[1]); print(w["name"], best[2] % best[0])

K = {"name": "Setupura", "meaning": "The City Between", "called": "the city on the bridge", "place": 7, "size": 300, "curve": [14, round(W, 6), 130],
 "spawn": P(116, 0), "night_from": P(33, 0), "day_from": P(76, 4.6), "night_at": P(12.4, -5.0), "music": ["vaikuntha", "setu", "letters"], "amb": "amb_setu",
 "spine": SPINE, "step": STEP, "gap": GAP, "platforms": PLATFORMS, "arms": ARMS, "piers": [[*P(z, 0), round(math.atan2(bend(z), 1), 4)] for z in PIERS], "towers": TOWERS_AT, "end": [*P(NORTH, 0), round(math.pi + math.atan2(bend(NORTH), 1), 4)],
 "nodes": NODES, "roads": ROADS, "crossings": CROSS, "paving": [[*HEARTH, 0, 12.5], [*P(80, 0), 0, 8.5], [*P(-70, 0), 0, 8.0]] + [[x, z, 0, r - 1.5] for x, z, r in PLATFORMS], "tree": HEARTH, "hall": HALL, "gate": GATE,
 "winds": WINDS, "landings": LANDINGS, "buildings": houses, "stalls": STALLS, "masts": MASTS, "trees": TREES, "lamps": [], "more_lamps": LAMPS, "troubles": TROUBLES,
 "letters_at": LETTERS_AT, "to_at": TO_AT, "letters_text": LETTERS, "spans_at": SPANS_AT, "gaps": GAPS, "far_at": FAR, "spans_who": SPANS, "hearths_at": HEARTHS_AT,
 "ruler": "vayuna", "sage": "setuka", "sage_is": "her", "festival_name": "The Night of Letters", "waiting": "Vayuna is waiting before the House of Letters", "speak": "Speak with Vayuna, the Warden of the Way", "sage_hint": "At the far end the bridge stops, and leads to nothing. Someone is sweeping there",
 "sage_ready": "Good evening, {you}. Mind the broom. They think that I am a little mad, because I sweep where nobody comes. But one does sweep, does one not, when one is expecting somebody? Come and stand here a moment. There is room for two at the end.",
 "sage_after": ["It is a good clean end, this. I am very pleased with it.", "They asked me this morning when the bridge will be finished. I said: it met last night. They were very kind to me, and brought me soup."],
 "stones": [
  {"at": STONES_AT[0], "title": "The City Between", "text": "Over there it is beautiful, and here it is beautiful. But whoever is on the way is mostly cold. So we stopped in the middle, and put a kettle on. That is how this city was founded."},
  {"at": STONES_AT[1], "title": "The Law of the Bridge", "text": "Nobody owns the middle. Whoever comes from the left gives way, and whoever comes from the right gives way. If both are still standing there in the evening, they are to be given supper."},
  {"at": STONES_AT[2], "title": "On Winds", "text": "The south wind carries letters, the north wind answers, the east wind brings kites home, and the west wind forgets what it came for, and sits down with you for a while. Do not send it away. It is the oldest."},
  {"at": STONES_AT[3], "title": "Who Built the Last Span", "text": "The winds had forgotten which way to blow. Then someone ran by who needed no road, and a message remembered for whom it was. Somebody breathed on the air until one could walk on it. Somebody carried fire in his clothes to a boy who had stopped shivering. We have asked everyone. Nobody here has done it. So we have written down: somebody.", "blank": "A stone that has not been written on yet. The dust on it has been wiped away this morning.", "need": 3}],
 "speakers": [
  {"id": "vayuna", "name": "Vayuna, the Warden of the Way", "at": SPEAKERS_AT["vayuna"], "lines": [
   ["Stay on the right, traveller, and hold on to something. There is no wind today. That is just it. One leans against it all one's life, and then it is gone, and one falls over.", "Forty thousand letters lie in this house. I read out the addresses in the evening, so that they do not think that they have been forgotten. My coat is full of the urgent ones."],
   ["It blows! From the south, in the mornings, exactly as it says in the regulations! My sleeve waved at me. I had not seen it do that for a year.", "I lost the arm to a storm, long ago. People are always so sorry. But it was a very good storm, and there was a child at the other end."],
   ["They have found each other again, the two halves of us. It was only eighteen metres. You would not believe how far that is, when one cannot get across.", "Only it is so cold. A bridge has the night underneath it as well. We have wood. We have no fire that does not go out up here."],
   ["Listen to that! Four hundred kites, and every one of them has an opinion. This is what it sounds like when things arrive.", "If those who helped us come by again, {you}: there are five letters which nobody dares to carry, and four gaps, and seven cold hearths. I am not complaining. I am making a list."],
   ["I let one go too. It had been in the inside pocket for forty years. Now that pocket is empty. I keep putting my hand in, and it is quite warm.", "Do you know what nobody understands about bridges? They think it is a thing for getting to the other side."]]},
  {"id": "setuka", "name": "Setuka, who sweeps the end", "at": SPEAKERS_AT["setuka"], "lines": [
   ["No, it goes no further. People come as far as this, look down, and say: oh. Then they go home. Would you lift your foot, please? Thank you."],
   ["There was sand on the step this morning. We have no sand here. Now where does somebody walk, who has sand on his feet?"],
   ["They are mending the middle. Very fine. For the middle there was always somebody to mend it."],
   ["A hundred years I have been sweeping here. One sweeps in the evening, and in the morning it is clean. The others say: naturally. They do not know what it looks like in between."],
   ["They let such beautiful lights go. They all flew that way. Over my head, exactly. As if there were somebody there, who opens letters."]]},
  {"id": "dhruvi", "name": "Dhruvi, who is ten, and makes kites", "at": SPEAKERS_AT["dhruvi"], "lines": [
   ["This one is called Lightning, and this one is called Even Faster, and they are both hanging there like washing. Do not laugh. They can hear you."],
   ["IT IS BACK! Go to a kite-tower, quick, any of them! Stand on the board and hold on. The wind does the rest. Lean where you want to go. If you fall out of the wind, then you fall a bit, and then it catches you. It always does. I have tried it forty times. Do not tell my mother."],
   ["Have you been UNDER the bridge? Nobody ever looks at it from underneath. The masons have carved things there that nobody was meant to see. There is a duck."],
   ["I have hung rings along the Needle, fourteen of them! Fly through the golden one, and then I count. My best is thirty. I am allowed to count slowly."],
   ["I have made one for my grandmother that has no string. She always said: child, do hold on to it. This one I am allowed to let go."]]},
  {"id": "tarka", "name": "Old Tarka, a ferryman of the air", "at": SPEAKERS_AT["tarka"], "lines": [
   ["A ferryman of the air without a wind is a man on a balcony. I have seen a great deal of this balcony."],
   ["There she is, the old girl. She came round the corner as if she had only been to the shops. I said nothing. One does not ask."],
   ["There are three roads. The Long Way is for thinking. The Needle is for people who have thought enough. And the High Road, that is for Sundays."],
   ["When you are up there, let go with your hands, just once. Not with your feet. I had a passenger who mixed that up. She laughed all the way down, and the wind put her on the roof of the bakery."],
   ["I have taken so many people across. And last night I noticed that not one of them ever asked me whether I wanted to go too."]]},
  {"id": "shila", "model": "ms_f", "name": "Shila, who cuts cloud", "at": SPEAKERS_AT["shila"], "lines": [
   ["This is the masons' way, round the hole. One at a time, and do not look between the boards. There is nothing there, that is the trouble with it."],
   ["You have to cut a cloud in the morning, before it has made up its mind. In the evening it is rain, and one can only apologise."],
   ["He breathed, and it stood. I have hit it with every hammer I own. I am in love with that ice. There are four gaps still. He could do it alone, I suppose. But the last stone he has to be handed. That is not a rule. It is only that otherwise it does not hold."],
   ["Whoever goes over the ice takes off his shoes. I have found eleven pairs this morning. People simply forget to come back for them."],
   ["Megha has taken an apprentice. Megha! Who used to say: give it here, I will do it myself. They have built a bench. It is quite crooked. They are very proud."]]},
  {"id": "patrika", "model": "mg_f", "name": "Patrika, who sorts the letters", "at": SPEAKERS_AT["patrika"], "lines": [
   ["We sort them by how much they weigh in the hand. Not on the scales. In the hand. You understand me."],
   ["Four hundred went out this morning! This one says only: well? Nothing else. For three years somebody has been waiting to be asked: well?"],
   ["This one here is addressed to: the lady with the laugh, somewhere in the middle. It took us ten minutes. We know everyone here by how they laugh."],
   ["You do not look like someone who gets many letters, traveller. Shall I have a look under your name? ...You need not tell me. I shall look under: comes by on foot."],
   ["Nobody has ever sent a letter to the one who brings them all together. I noticed that last night. So I wrote: thank you. No address. It was the first to be gone."]]}],
 "saved": [
  {"id": "pavan", "model": "deva", "form": "pavanapada", "name": "Pavan", "lines": ["I tell it to everyone now, the message. We need you. They look round to see if someone is standing behind them. Then they stand up a little straighter.", "Five letters are lying about which no messenger will carry. The way goes over the roofs. There was one here who has no need of a road. He would only have to run, and not to stop."],
   "after": "Five letters, and I ran after him the whole way, underneath, in the street! I did not catch up with him once. It was the best day I have had since I forgot where I was going."},
  {"id": "megha", "model": "deva", "form": "himavarman", "name": "Megha", "lines": ["I have looked at my old plans. They are very good plans. In all of them there is a single small figure, holding everything up. I had drawn myself.", "There are four gaps still. If he comes who breathes on the air: let him go ahead, and we shall carry the last stone after him. Tell him that I insist. Tell him I have learned to insist on that."],
   "after": "It holds, and I do not even know which stone was mine. You cannot imagine how well one sleeps."},
  {"id": "lost_boy", "model": "kanu", "form": "agnivastra", "name": "The boy who climbed", "lines": ["I am not cold any more. I only sit here because somebody has to know when people are cold. I can tell. I am quite good at it now.", "There are seven hearths and none of them has a fire. The fires always blow out. But his was in his coat, and it did not blow out. You get it at the big one, in the middle."],
   "after": "This one is mine. I put the wood on. An old man sat down here yesterday, and I moved over. He said: thank you, my boy. Just like that. My boy."}],
 "deeds": [
  {"id": "letters", "title": "What Nobody Dares to Carry", "form": "pavanapada", "battle": 1, "total": 5, "places": "letters_at", "prompt": "Take the letter, and run", "done": "There is no letter left on the bridge that has not arrived"},
  {"id": "spans", "title": "Made with Somebody", "form": "himavarman", "battle": 2, "total": 4, "places": "spans_at", "prompt": "Breathe on the air, and walk on", "done": "One can go everywhere on foot, and no one is cut off"},
  {"id": "hearths", "title": "A Fire for Every Hundred Steps", "form": "agnivastra", "battle": 3, "total": 7, "places": "hearths_at", "prompt": "Put down the fire", "done": "From one end of the bridge to the other, there is always a fire in sight"}],
 "extras": [{"id": "rings", "total": 14}, {"id": "best", "total": 100000}],
 "warmed": ["Oh. Oh, that is good.", "Move up. There is room for one more.", "I had forgotten that I have toes.", "Has anyone got a kettle?", "Nobody speak for a moment, please. I am just being warm.", "Is one allowed to stay here? That is what it is for.", "I sit at the last one. Someone always comes, and then I move over."],
 "chatter": [
  ["Not a breath. I have had this kite in my hand since the spring.", "I wrote to my son. The letter is lying over there, on the heap. I can see it from here.", "To the other side? Round by the masons' way. One at a time.", "Cold, is it not? It comes up through the boards."],
  ["Hold your hat! No, hold mine!", "I have had a letter! It is from last year. She asks what I would like to eat on Sunday.", "It went straight past me, like somebody who has remembered something.", "Smell that! That is bread, and it is coming from the RIGHT DIRECTION."],
  ["Take off your shoes, if you go over the ice. It is not a rule. One simply does.", "My feet are cold, but they are cold on both sides. That is progress.", "I was only going to stay for one night. That was in my grandfather's time."],
  ["Keep right, keep right! Oh, it is you, {you}. Keep where you like.", "To which side do you belong? I ask only because here nobody does.", "Look out below! ...It was only a bun.", "Where are you going? No, do not say. It is so much nicer when one asks only how it is on the way.", "My mother was from the south shore, and my father was from the north. They met at this lamp. It is not much of a lamp.", "Did you see the one on the big kite? He waved! I think that he waved.", "Letters! Letters! Nothing for you, but have a good morning!", "Whoever says that it is windy has only just come. We call this air.", "She sweeps the end, the old one. Every day. One lets her. She is so happy with it.", "The deva next door and the farmer across the street play dice for each other's umbrella."],
  ["I do not know if one spells it like that. She will know what I mean.", "To my father. He could not read. I have drawn him the house.", "Do you want to hold mine for a moment, {you}? I am not quite ready yet.", "Let it go gently. It is not a goodbye. It is only post."]],
 "arrival": [["Setupura, the City Between. Two shores of heaven, and over the gulf a bridge. And upon it a people who would live neither here nor there, but on the way.", 8.5], ["But the winds have forgotten which way to blow. Letters lie where they fell, the bridge is broken in the middle, and the hearths are out. A traveller comes over the first span.", 8.5]],
 "festival": [["Vayuna", "Everybody has somebody to whom one cannot write any more. Tonight we write all the same. You need not show it to anyone.", 7.5], ["", "Nobody counted. Nobody gave a sign. One after another they opened their hands.", 7.0], ["Vayuna", "And now... wait for it. It always comes when nobody pushes.", 6.0], ["", "Then the wind came, and took them all at once.", 8.5]]}

for what, l, least, rim in (("trouble", TROUBLES, -9, 1.8), ("hearth", HEARTHS_AT, 0.8, 1), ("stone", STONES_AT, 0.6, .9), ("speaker", list(SPEAKERS_AT.values()), -0.4, .9), ("stall", STALLS, 1.0, 1.0), ("mast", MASTS, 0.5, .7), ("tree", TREES, 0.6, .9), ("tower", [t[:2] for t in TOWERS_AT], 1.6, 1.8), ("letter", LETTERS_AT, -.5, 1), ("receiver", TO_AT, 0.0, 1), ("far", FAR, -.8, 1)):
    for p in l:
        if road_gap(p) < least or edge(p) < rim: print("  check %s %s: street %.1f edge %.1f" % (what, p, road_gap(p), edge(p)))
for i, (p, r) in enumerate(keep):
    for q, s in keep[i+1:]:
        if math.dist(p, q) < (r + s) * 0.62 and p not in hall and p != HALL[:2]: print("  close: %s %.1f and %s %.1f: %.1f" % (p, r, q, s, math.dist(p, q)))
def dump(o):
    return "{\n" + ",\n".join(" " + json.dumps(k) + ": " + ("[\n  " + ",\n  ".join(json.dumps(x, ensure_ascii=False) for x in v) + "\n ]" if isinstance(v, list) and v and isinstance(v[0], (dict, list)) and k != "spine" else json.dumps(v, ensure_ascii=False)) for k, v in o.items()) + "\n}\n"
open(f"{R}/bridge.json", "w").write(dump(K))
print(collections.Counter(h[0] for h in houses), len(LAMPS), "lamps", len(NODES), "nodes", len(TREES), "trees")
