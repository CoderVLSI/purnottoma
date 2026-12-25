#!/usr/bin/env python3
"""Writes data/mountain.json: Shikharapura, the City That Answers, on the mountain. Five terraces one above the other, held by walls, with ramps along
the walls, a channel for the water of the spring, rope baskets up and a sledge run down. The same numbers serve mountain.gd, which builds the ground
from them. Afterwards run tools/kingdom_map.py mountain to paint the streets."""
import collections, json, math, os, random
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data')
rng = random.Random(21)
rd = lambda p: [round(p[0], 2), round(p[1], 2)]
def to_seg(p, a, b):
    dx, dz = b[0]-a[0], b[1]-a[1]; l = dx*dx + dz*dz
    t = 0 if l == 0 else max(0, min(1, ((p[0]-a[0])*dx + (p[1]-a[1])*dz) / l))
    return math.hypot(p[0]-a[0]-t*dx, p[1]-a[1]-t*dz)
HEIGHTS = [0, 9, 19, 30, 42]
SOUTH, NORTH = 100, -80
SIDES = [[SOUTH, 78], [NORTH, 66]]                 # how wide the city is at either end: z, half its width
# the walls: each is the south edge of a terrace, seen from above, from west to east. Straight where a ramp leans on it
EDGES = [[[-90, 61], [-12, 61], [-8, 65], [16, 65], [20, 58], [90, 58]],
         [[-90, 24], [-13, 24], [-9, 28], [13, 28], [17, 21], [90, 21]],
         [[-90, -11], [-12, -11], [-9, -7], [10, -7], [12.5, -14], [90, -14]],
         [[-90, -45], [-6, -45], [-4.5, -41], [9.6, -41], [10.6, -46.5], [90, -46.5]]]
RAMP, LANDING = 4.4, 5.0
RAMPS = [[1, -14, -46], [1, 23, 55], [2, -56, -20], [2, 60, 24], [3, -14, -53], [3, 20, 57], [4, -55, -12], [4, 57, 16]]    # to which terrace, x of its foot, x of its head
CHANNEL = 8.0
def edge(i, x):
    e = EDGES[i-1]
    for a, b in zip(e, e[1:]):
        if a[0] <= x <= b[0]: return a[1] + (b[1]-a[1]) * (x-a[0]) / (b[0]-a[0])
    return e[0][1] if x < e[0][0] else e[-1][1]
low = lambda i, x: SOUTH if i == 0 else edge(i, x)           # the south and north end of a terrace
high = lambda i, x: NORTH if i == 4 else edge(i+1, x)
half = lambda z: SIDES[1][1] + (SIDES[0][1]-SIDES[1][1]) * (z-NORTH) / (SOUTH-NORTH)
band = lambda p: sum(1 for i in (1, 2, 3, 4) if p[1] <= edge(i, p[0]))
RAMPS = [[i, a, b, edge(i, a)] for i, a, b in RAMPS]

NODES, ROADS = {}, []
XS = {0: [-68, -50, -33, -17, 0, 26, 40, 58, 71], 1: [-68, -48.5, -34, -17, 0, 20, 36, 57.5, 69], 2: [-59, -42, -30, -17.5, 0, 21.5, 38, 52, 65], 3: [-55.5, -42, -28, -11, 0, 18, 34, 56.5, 62], 4: [-58, -44, -26, -9.5, 0, 13.5, 30, 46, 58]}
for i in range(5):
    s, n = [], []
    for j, x in enumerate(XS[i]):
        zs = low(i, x) - (13 if i == 0 else 7.5); zn = high(i, x) + (12 if i == 4 else 8.6)
        if x == 0: zs = low(i, x) - (13 if i in (0, 4) else 9.5); zn = high(i, x) + (12 if i == 4 else 8.6)
        NODES[f"S{i}{j}"] = rd([x, zs]); NODES[f"N{i}{j}"] = rd([x, zn]); s.append(f"S{i}{j}"); n.append(f"N{i}{j}")
    for l in (s, n): ROADS += [[a, b, 1.7] for a, b in zip(l, l[1:])]
    ROADS += [[s[j], n[j], 1.7 if j == 4 else 1.4] for j in (0, 2, 4, 6, 8)]
def nearest(i, row, x): return min((k for k in NODES if k[0] == row and k[1] == str(i)), key=lambda k: abs(NODES[k][0]-x))
for k, (i, a, b, z) in enumerate(RAMPS):
    s = 1 if b > a else -1
    NODES[f"F{k}"] = rd([a - 3*s, z + RAMP/2]); NODES[f"H{k}"] = rd([b + LANDING/2*s, z + RAMP/2])
    ROADS += [[f"F{k}", nearest(i-1, "N", a - 3*s), 1.5], [f"F{k}", f"H{k}", 1.7], [f"H{k}", nearest(i, "S", b + LANDING/2*s), 1.5]]
NODES["G"] = [0, 98]; NODES["M0"] = NODES.pop("S04"); ROADS = [["M0" if a == "S04" else a, "M0" if b == "S04" else b, w] for a, b, w in ROADS] + [["G", "M0", 2.0]]

HUB = [-4, 9]; HORN = [1, -47.5]; HALL = [-28, -73.5]; SPRING = [CHANNEL, -77.5]; MILL = [11.5, 80]; GATE = [0, 94]
BASKETS = [{"name": "to the fourth terrace", "a": [-73, 84], "b": [-65, -27], "over": [-71, 17, 12.5]}, {"name": "over the gorge", "a": [-62.6, -63], "b": [-107.5, -50]}]     # over: a mast on the way, and its height
ROCK = {"at": [-112, -49], "r": 7.0, "h": 50.0}                                 # the pinnacle beyond the gorge
SLEDGE = {"top": [61.5, -60], "foot": [72.5, 88], "from": -60, "to": 90, "middle": 90, "sway": 13, "turns": 2.25, "bells": 9}
TROUBLES = [[-26, 47], [3.4, -72], [44, -31.5]]
ICE = [[CHANNEL, z] for z in (-62, -31.5, 2.5, 44, 74.5)]                        # one in the channel of every terrace, from above to below
BURDENS = [[-52, 36.5, -40, 41], [47, 10, 33.5, 5], [-36, -29.5, -21.5, -26], [36, 79, 48.5, 75]]    # where a rock lies, and where it would hold something
FEARS = [[-51, 76], [33, 42], [-30, 7], [57, 2], [-14, -29], [36, -61]]
SPEAKERS_AT = {"ghosha": [-9.5, 15.5], "nihshabda": [-115, -49], "urna": [-22, 45.6], "tushar": [57, -57], "meruka": [-70.6, 79.6], "guddu": [20.5, 9]}
STONES_AT = [[6.4, 90.5], [-14.5, 11.5], [-6.2, -48.5], [-110.5, -45]]
STALLS = [[-8, 75.8], [14.6, 73.4], [-24, 73.4], [31, 70.6], [-9.5, 50.4], [14.6, 48.4], [-14, 3.2], [14.6, 11.4], [-16.5, -20.8], [13.5, -24]]
YAKS = [[-60, 74, 0.7], [52, 82, 4.0], [-61, 41, 2.0], [50, 38, 5.2], [55, 10.5, 1.0], [-50, -25, 3.3], [-49, -58, 0.4], [52, -64, 2.6]]
BASINS = [[4.0, 77], [4.0, 39.6], [13.2, 5.4], [4.0, -29.4]]
LAMPS = []
for a, b, w in ROADS:
    A, B = NODES[a], NODES[b]; d = math.dist(A, B); n = max(1, round(d / 13))
    if a[0] in "FH" and b[0] in "FH": continue
    for k in range(n):
        t = (k + .5) / n; sg = 1 if (k + len(LAMPS)) % 2 else -1
        LAMPS.append(rd([A[0] + (B[0]-A[0])*t - (B[1]-A[1])/d*(w+.9)*sg, A[1] + (B[1]-A[1])*t + (B[0]-A[0])/d*(w+.9)*sg]))

road_gap = lambda p: min(to_seg(p, NODES[a], NODES[b]) - w for a, b, w in ROADS)
def rim(p):                                         # metres to the nearest wall, ramp, or side of the city
    x, z = p; i = band(p); d = [half(z) - abs(x), SOUTH - z, z - NORTH]
    for e in EDGES: d += [to_seg(p, a, b) for a, b in zip(e, e[1:])]
    for j, a, b, ez in RAMPS:
        s = 1 if b > a else -1; x0, x1 = sorted((a, b + LANDING*s))
        if i == j - 1: d.append(math.hypot(max(x0-x, 0, x-x1), max(z-ez-RAMP, 0)))
    return min(d)
rope = lambda p: min(to_seg(p, BASKETS[0]["a"], BASKETS[0]["over"]), to_seg(p, BASKETS[0]["over"], BASKETS[0]["b"]), to_seg(p, BASKETS[1]["a"], BASKETS[1]["b"]))
keep = [(HUB, 12.5), (HORN, 5.6), (GATE, 6.5), (MILL, 4.4), (SPRING, 5), (SLEDGE["top"], 4), (SLEDGE["foot"], 4)] + [([HALL[0]+x, HALL[1]], 6.0) for x in (-7, 0, 7)] + [(b[e], 4.0) for b in BASKETS for e in "ab"] + [(p, 3.4) for p in TROUBLES]
keep += [(p, 2.4) for p in ICE] + [(b[:2], 2.6) for b in BURDENS] + [(b[2:], 2.6) for b in BURDENS] + [(p, 5.5) for p in FEARS] + [(p, 2.2) for p in SPEAKERS_AT.values()] + [(p, 2.0) for p in STONES_AT] + [(p, 2.6) for p in STALLS] + [(p[:2], 2.4) for p in YAKS] + [(p, 2.8) for p in BASINS]
free = lambda p, r, wall=0.0: road_gap(p) > r and rim(p) > r + wall and abs(p[0]-CHANNEL) > r + 1.6 and rope(p) > r + 1.8 and all(math.dist(p, q) > r + k for q, k in keep) and all(to_seg(p, b[:2], b[2:]) > r + 1.9 for b in BURDENS)
LAMPS = [p for p in LAMPS if free(p, 0.35, 0.5)]; houses = []
cand = []
for i in range(5):
    for x10 in range(-740, 741, 11):
        x = x10 / 10
        for z in (low(i, x) - 13.4, high(i, x) + 14.4, high(i, x) + 3.6, low(i, x) - 3.9, low(i, x) - 7.6): cand.append(([x, z], i))
for i in range(5):                                  # and wherever there is still room
    for x in range(-74, 75, 2):
        for z in range(int(high(i, x)), int(low(i, x)), 2): cand.append(([x, z], i))
order = {}
for p, i in cand:
    p = rd(p)
    if not free(p, 3.35, 0.2): continue
    kind = rng.choice(["tower"] + ["house"]*4 + ["house2"]*4 + ["house3"]*3); near = [h for h in houses if math.dist(p, h[1:3]) < 7.0]
    if not near and not (kind == "tower" and any(h[0] == "tower" and math.dist(p, h[1:3]) < 34 for h in houses)): houses.append([kind, *p])
LAMPS = [p for p in LAMPS if all(math.dist(p, h[1:3]) > 4.0 for h in houses)]
kept = []
for p in LAMPS:
    if all(math.dist(p, q) > 7 for q in kept): kept.append(p)
LAMPS = kept

K = {"name": "Shikharapura", "meaning": "The City That Answers", "called": "the city on the mountain", "place": 4, "size": 240,
 "spawn": [0, 86], "night_from": [-4, 22.5], "day_from": [-4, 21], "night_at": [-9, 17.5], "music": ["earth", "dhvani", "answers"], "amb": "amb_dhvani",
 "heights": HEIGHTS, "south": SOUTH, "north": NORTH, "sides": SIDES, "edges": EDGES, "ramps": RAMPS, "ramp": RAMP, "landing": LANDING, "channel": CHANNEL,
 "nodes": NODES, "roads": ROADS, "paving": [[*HUB, 0, 10.8], [*HORN, 0, 7.0], [HALL[0], HALL[1]+7, 0, 5.5], [0, 84, 0, 5.0]], "tree": HUB, "hall": HALL, "horn": HORN, "spring": SPRING, "mill": MILL, "gate": GATE, "basins": BASINS,
 "baskets": BASKETS, "rock": ROCK, "sledge": SLEDGE, "buildings": houses, "stalls": STALLS, "lamps": [], "more_lamps": LAMPS, "yaks": YAKS, "troubles": TROUBLES,
 "burdens_at": BURDENS, "ice_at": ICE, "fears_at": FEARS,
 "ruler": "ghosha", "sage": "nihshabda", "sage_is": "him", "festival_name": "The Night of Answers", "waiting": "Ghosha is waiting in the middle of the city, on the third terrace", "speak": "Speak with Ghosha, who keeps the Great Horn", "sage_hint": "Beyond the gorge, on a needle of rock, sits a man who has not spoken for sixty years. A basket goes there from the highest terrace",
 "sage_ready": "(He looks at {you} for a long time. Then he moves a little to one side, so that there is room on the stone. He puts one finger to his ear: listen.)",
 "sage_after": ["(He laughs without any sound, until he has to wipe his eyes.)", "(He points at the mountain. He points at your chest. He shrugs, as if to say: I told you so. He has told no one.)"],
 "stones": [
  {"at": STONES_AT[0], "title": "The City That Answers", "text": "The first who came up here was lost in the snow. She called out: is anyone there? And from the other side of the valley somebody said: there. She built her house on the spot. It is still the shortest prayer we have."},
  {"at": STONES_AT[1], "title": "How to Call", "text": "Call once. Then be quiet for as long as it takes to breathe three times. Most people who say that the mountain does not answer were still talking."},
  {"at": STONES_AT[2], "title": "The Rule of the Rope", "text": "No one carries more than they weigh. No one walks alone above the third wall. If someone below you cries out, you were never in a hurry."},
  {"at": STONES_AT[3], "title": "The Extra Note", "text": "For nine years we called, and nothing came back. Then somebody took the weight from Bir. Somebody ran at the black wall until it gave up. Somebody made the dark afraid of our children. That night we blew the Great Horn, and it was answered, with one note more than we had blown. The horn-keepers have looked everywhere for that note. It is not in the horn.", "blank": "A flat stone, with nothing on it. Someone has swept the snow off it, very carefully, every day.", "need": 3}],
 "speakers": [
  {"id": "ghosha", "name": "Ghosha, who keeps the Great Horn", "at": SPEAKERS_AT["ghosha"], "lines": [
   ["You climbed all that way, traveller, and I have nothing to offer you but steps. More steps. There was snow, and water, and an answer. All three have been eaten.", "I blow the horn every evening. That is my office. Nothing comes back. I tell the people that it was a little late today, the answer, and very soft."],
   ["Did you hear that? No, not an answer. But the great rock over the path groaned and then it stopped. As when somebody sits down after a long day.", "Bir is asleep. He has been asleep for two days. We walk past his door on our toes, all four thousand of us."],
   ["Water! It ran past my feet and I took off my hat to it. Then it came to the ice and stood still. It is a polite sort of water.", "And at night there is still something that growls. I say that it is the wind. The children look at me, and they are sorry for me."],
   ["It snowed! And this morning I coughed, and the mountain coughed back! I sat down upon the steps and wept into my beard. It is a very good beard for that.", "If those who helped us come by again, {you}: there are rocks that lie where they are no use, and ice in our channel, and six small fears who have not heard that it is over."],
   ["Four thousand people called out what they had never dared to say. And the mountain said all of it back, and it did not sound terrible at all.", "There was one note too many. I have blown that horn for forty years, I know what I put into it. Who has added something?"]]},
  {"id": "nihshabda", "name": "Nihshabda, who has not spoken for sixty years", "at": SPEAKERS_AT["nihshabda"], "lines": [
   ["(He lays his hand flat on the rock, as one does with a sick animal, and shakes his head.)"],
   ["(He holds up one finger. Then he goes back to listening.)"],
   ["(He cups both hands, and drinks something that is not there yet. He seems to enjoy it.)"],
   ["(A snowflake has settled on his nose. He is looking at it with both eyes.)"],
   ["(He has been smiling since last night. He puts a finger to his lips, although it is you who said nothing.)"]]},
  {"id": "urna", "model": "tr_f", "name": "Urna, who weaves", "at": SPEAKERS_AT["urna"], "lines": [
   ["I weave rings. One for each call, and round it a second one for the answer. For nine years I have left the second ring out."],
   ["Bir carried my mother up here. She talked the whole way. He said that she weighed nothing. She weighed a good deal, my mother."],
   ["My wool is washed! In water! I had been beating it with a stick and calling that clean."],
   ["Look: here it begins again, the second ring. One can see exactly where. I am not going to hide it."],
   ["There is a third ring in the cloth now. I did not mean to. It came out so nicely that I left it."]]},
  {"id": "tushar", "model": "hd_m", "name": "Tushar, who minds the high pastures", "at": SPEAKERS_AT["tushar"], "lines": [
   ["This is the sledge run. It is the best in the world. There is no snow. So at present it is a hill with a railing."],
   ["The oxen came down by themselves and stood before my door. They do not ask for much. They only look at you."],
   ["I put a sledge at the top, just in case. One must give the snow a reason."],
   ["SNOW! Sit down, hold on, lean where you want to go. There are nine bells hung over the run. Nobody has ever rung all nine. Well. My grandmother."],
   ["I went down eleven times in the dark. The mountain laughs exactly as I do. I had never noticed it before."]]},
  {"id": "meruka", "model": "po_m", "name": "Meruka, who pulls the rope", "at": SPEAKERS_AT["meruka"], "lines": [
   ["Up? Get in. I have pulled this rope since I was twelve. I can tell by the pull what a person has on their mind."],
   ["You are lighter than you look. No, that was not a compliment. It was a surprise."],
   ["The rope sings when it is wet. I had forgotten what it was called, the song."],
   ["The basket over the gorge goes empty every morning, with bread in it. It comes back with a flower. He never writes anything."],
   ["Last night I pulled up a traveller who weighed as much as the whole mountain. And then nothing. I must look at that rope."]]},
  {"id": "guddu", "name": "Guddu, who shouts", "at": SPEAKERS_AT["guddu"], "lines": [
   ["HALLO! ...You see? Nobody. My grandfather says that there used to be a boy over there who said it too."],
   ["HALLO! ...I think that he moved a little."],
   ["HALLO! ...I have washed my ears. With water. Perhaps it was that."],
   ["HALLO! ...HE SAID IT! He said hallo! He has exactly my voice, the poor boy, he must have a cold as well!"],
   ["I asked him if he was lonely over there. He asked me too. So now we are not."]]}],
 "saved": [
  {"id": "bir", "form": "girirupa", "name": "Bir", "lines": ["I slept. When I woke, I looked for the weight, as you feel for a tooth that is gone. Somebody else is holding it. He does it so quietly that people hang their washing on him.", "There are four rocks still lying where they fell. Four of our walls lean, and have nothing to lean on. I would push them. But I have promised someone to ask first."],
   "after": "I carry one basket now. Apples. When it gets heavy I say: this is heavy. And then somebody comes. All my life I thought that this was a secret."},
  {"id": "hima", "form": "khadgavira", "name": "Hima", "lines": ["Hush. There. You hear? It took nine years to get so quiet that I could hear it coming.", "But black ice lies across the channel on every terrace. I have tried salt, and I have tried shouting at it. It needs somebody who does not know how to turn aside."],
   "after": "It is down at the mill, and the wheel goes round. My father built that wheel. I had told it: just a little longer. For nine years I told it that, every morning, with an oil can."},
  {"id": "chhoti", "form": "vyaghrapada", "name": "Chhoti", "lines": ["I told my sister that I met it, and that it asked after her. She wanted to know what it had on its feet. Stripes, I said.", "But there are six little fears left. They live behind the houses. They were its children, I think. You need not hurt them. You only have to run after them until they see how silly it is."],
   "after": "One of the fears lives under my sister's bed now. It is very small, and it is afraid of mice. We leave a light on for it."}],
 "deeds": [
  {"id": "burdens", "title": "What Is Heavy", "form": "girirupa", "battle": 1, "total": 4, "places": "burdens_at", "prompt": "Lean against the rock, and walk", "done": "Four walls have something to lean on. So had the rocks all along"},
  {"id": "ice", "title": "The Wall That Gave Way", "form": "khadgavira", "battle": 2, "total": 5, "places": "ice_at", "prompt": "Take a run, and do not turn aside", "done": "The water runs from the spring to the mill, and the wheel turns"},
  {"id": "fears", "title": "What the Dark Is Afraid Of", "form": "vyaghrapada", "battle": 3, "total": 6, "places": "fears_at", "prompt": "Run after it", "done": "All the children of the mountain are asleep, and nothing growls but the tiger"}],
 "caught": ["Boo, says the tiger, quite softly.", "It was only a shadow, and it has found its cat.", "It squeaked!", "It was much more afraid than the child.", "It has run home, wherever fears live.", "And that was the last of them."],
 "chatter": [
  ["Mind the step. And the next one. And the other four hundred.", "It is so quiet that I can hear my knees.", "We do not call any more. It is embarrassing, when no one answers."],
  ["Set your load down under the big rock. It is glad to, they say.", "Hush! Bir is asleep.", "He took the whole mountain upon his back, and asked the man: is that better?"],
  ["Have you tasted it? It tastes of nothing at all! Wonderful!", "It walked through. There was a wall, and it simply went on walking.", "Bow your head when you drink. It is only because the rock is low."],
  ["Is anyone there? ...There! Did you hear it? There!", "Snow on your shoulders, {you}! That brings luck. Here everything brings luck, today.", "Sleep now, little one, the tiger has come.", "You are out of breath, traveller. That is how one greets the city.", "Up on the left, down on the left, and always let the one with the load go first.", "My neighbour lives above me, my cousin above that, and above her only weather.", "What did the mountain say to you? You need not tell me.", "I called my own name, and it came back sounding much more friendly.", "Hot tea! With butter! Do not look at it, drink it!", "The one on the needle? He is listening for something. Nobody knows for what. We send him bread."],
  ["I said that I was sorry. It took me thirty years, and one breath.", "Now me! No, you first. No, both of us!", "Did you hear? It said it back, and it put something to it.", "Stamp! Harder! The mountain likes it."]],
 "arrival": [["Shikharapura, the City That Answers. Whoever called out here was answered, from the other side of the valley, for as long as anyone can remember.", 8.0], ["Then something sat down upon the summit, and ate the snow, and the water, and at last the echo. For nine years no one has answered. A traveller comes up the steps.", 8.0]],
 "festival": [["Ghosha", "I shall blow once. Then we are quiet for three breaths. You know how it goes. You have never known me to be so nervous.", 6.5], ["", "One horn, over the whole valley.", 4.5], ["", "And someone answers.", 5.5], ["Ghosha", "Now all of you! Whatever you have not said! It can bear it!", 6.0]]}

for what, l, least, wall in (("trouble", TROUBLES, -9, 2), ("ice", ICE, 0.6, 2), ("stone", STONES_AT[:3], 0.6, 1), ("speaker", [SPEAKERS_AT[k] for k in SPEAKERS_AT if k != "nihshabda"], -0.6, 1), ("stall", STALLS, 1.0, 1.6), ("rock", [b[:2] for b in BURDENS], -1, 2), ("hollow", [b[2:] for b in BURDENS], 1.0, 1.7), ("fear", FEARS, -9, 3), ("yak", [y[:2] for y in YAKS], 0.8, 1.6), ("basin", BASINS, 1.0, 2), ("hall", [[HALL[0]+x, HALL[1]] for x in (-7, 0, 7)], 4.5, 4), ("mill", [MILL], 3.0, 3)):
    for p in l:
        if road_gap(p) < least or rim(p) < wall: print("  check %s %s: street %.1f wall %.1f" % (what, p, road_gap(p), rim(p)))
allp = [(f"keep{i}", q, k) for i, (q, k) in enumerate(keep)]
for i, (n, p, r) in enumerate(allp):
    for m, q, s in allp[i+1:]:
        if math.dist(p, q) < (r + s) * 0.72: print("  close: %s %s and %s %s %.1f" % (n, p, m, q, math.dist(p, q)))
def dump(o):
    return "{\n" + ",\n".join(" " + json.dumps(k) + ": " + ("[\n  " + ",\n  ".join(json.dumps(x, ensure_ascii=False) for x in v) + "\n ]" if isinstance(v, list) and v and isinstance(v[0], (dict, list)) else json.dumps(v, ensure_ascii=False)) for k, v in o.items()) + "\n}\n"
open(f"{R}/mountain.json", "w").write(dump(K))
print(collections.Counter(h[0] for h in houses), collections.Counter(band(h[1:3]) for h in houses), len(LAMPS), "lamps", len(NODES), "nodes")
