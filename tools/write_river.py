#!/usr/bin/env python3
"""Writes data/river.json: Nadipura, the City of Ferries. Its water, streets, houses, people and words.
North of it, over the sea, lie six shores of other peoples (tools/shores.py), which are reached by boat.
Houses are set along the streets by a seeded search that keeps them off the water, the streets and each other.
Afterwards run tools/kingdom_map.py river to paint the ground."""
import json, math, os, random
from shores import SHORES, HARBOUR
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data')
rng = random.Random(7)

# ---- the water: channels as points with a half width; the sea lies north of SEA
SEA = -66
CHANNELS = [
    {"id": "river", "half": 9.0, "points": [[230, 56], [100, 24], [60, 14], [30, 6], [0, 4], [-28, 0], [-46, -16], [-52, -40], [-56, -75], [-58, -120]]},
    {"id": "canal", "half": 3.0, "points": [[20, 2], [24, -30], [20, -80]]},
    {"id": "east", "half": 3.0, "points": [[84, 20], [86, -10], [84, -40], [86, -80]]},
    {"id": "west", "half": 3.0, "points": [[-90, -14], [-94, -46], [-92, -80]]},
]
def smooth(p, n=3):       # the same corner cutting as in river.gd
    for _ in range(n):
        q = [p[0]]
        for a, b in zip(p, p[1:]):
            q += [[a[0]*.75 + b[0]*.25, a[1]*.75 + b[1]*.25], [a[0]*.25 + b[0]*.75, a[1]*.25 + b[1]*.75]]
        p = q + [p[-1]]
    return p
CURVES = [(smooth(c["points"]), c["half"]) for c in CHANNELS]
def to_seg(p, a, b):
    dx, dz = b[0]-a[0], b[1]-a[1]; l = dx*dx + dz*dz
    t = 0 if l == 0 else max(0, min(1, ((p[0]-a[0])*dx + (p[1]-a[1])*dz) / l))
    return math.hypot(p[0]-a[0]-t*dx, p[1]-a[1]-t*dz)
def dry(p):               # metres to the nearest water, negative in it
    return min([min(to_seg(p, a, b) for a, b in zip(c, c[1:])) - w for c, w in CURVES] + [p[1] - SEA])

SIDE, SOUTH, ROUND = 134, 80, 38       # how far the city goes to both sides and to the south, and how round its corners are
def inside(p, margin=0):
    x, z = abs(p[0]) - (SIDE - ROUND), p[1] - (SOUTH - ROUND)
    return math.hypot(max(x, 0), max(z, 0)) < ROUND - margin
NODES = {"G": [0, 76], "M0": [0, 62], "PS": [0, 45], "PSE": [7.8, 41.8], "PE": [11, 34], "PNE": [7.8, 26.2], "PN": [0, 23], "PNW": [-7.8, 26.2], "PW": [-11, 34], "PSW": [-7.8, 41.8],
         "BS": [0, 17.5], "BN": [0, -10], "HN": [0, -24], "H": [0, -35],
         "E1": [17, 21], "E2": [34.6, 21.5], "E3": [54, 31], "E4": [40, 43], "E5": [20, 47],
         "W1": [-18, 18.5], "W2": [-39, 14], "W3": [-60, -4], "W4": [-61.5, -27], "W5": [-67, -36.5], "S1": [-20, 45], "S2": [-38, 41], "S3": [-57, 24],
         "N1": [-14, -17], "N2": [-26, -21], "N3": [-37, -33], "N4": [-32, -50], "Q1": [-17, -60], "Q2": [14, -60.5],
         "C1": [12, -19.5], "C2": [30, -19.5], "C3": [15.6, -48], "C5": [29, -48], "X1": [42.5, -8], "X2": [59, -14], "X3": [62, -36], "X4": [45, -57.5],
         # the Harbour of All Shores, in the east
         "F1": [74, -14], "F2": [98, -12], "F3": [112, -10], "F4": [125, -20], "F5": [124, -42], "F6": [104, -57], "F7": [71, -57.5], "F8": [101, -34], "J1": [106, -62.5], "J2": [122, -61], "B1": [113, 14.6], "B2": [107.6, 38.4],
         # the orchards, south-east of the river
         "U1": [73, 45], "U2": [92, 48], "U3": [110, 53], "U4": [98, 67], "U5": [76, 69], "U6": [52, 62], "U7": [28, 66],
         # the West Bank, and the Boatbuilders' Isle between the river and the new canal
         "V1": [-80, 0], "V2": [-104, -5], "V3": [-123, -14], "V4": [-121, -40], "V5": [-108, -55], "V6": [-77, -52], "V7": [-106, -28], "V8": [-78, -27],
         # and the gardens in the south-west
         "T1": [-79, 32], "T2": [-103, 26], "T3": [-122, 12], "T4": [-107, 48], "T5": [-82, 62], "T6": [-52, 66], "T7": [-26, 64], "J3": [-12, -62.8]}
ROADS = [["G", "M0", 3.0], ["M0", "PS", 3.2], ["PS", "PSE", 2.4], ["PSE", "PE", 2.4], ["PE", "PNE", 2.4], ["PNE", "PN", 2.4], ["PN", "PNW", 2.4], ["PNW", "PW", 2.4], ["PW", "PSW", 2.4], ["PSW", "PS", 2.4],
         ["PN", "BS", 3.2], ["BS", "BN", 2.6], ["BN", "HN", 3.0], ["HN", "H", 3.4],
         ["BS", "E1", 2.0], ["E1", "E2", 2.0], ["E2", "E3", 1.8], ["E3", "E4", 1.8], ["E4", "E5", 1.8], ["E5", "PSE", 2.0],
         ["BS", "W1", 2.0], ["W1", "W2", 1.9], ["W2", "W3", 1.8], ["W3", "W4", 1.6], ["W4", "W5", 1.5], ["PSW", "S1", 2.0], ["S1", "S2", 1.8], ["S2", "S3", 1.8], ["S3", "W3", 1.6],
         ["BN", "N1", 2.0], ["N1", "N2", 1.9], ["N2", "N3", 1.8], ["N3", "W4", 1.5], ["N3", "N4", 1.7], ["N4", "Q1", 1.7], ["Q1", "Q2", 2.0], ["Q2", "C3", 1.6],
         ["BN", "C1", 1.9], ["C1", "C2", 1.4], ["C3", "C5", 1.4], ["C2", "C5", 1.7], ["C2", "X1", 1.8], ["E2", "X1", 1.5], ["X1", "X2", 1.8], ["X2", "X3", 1.8], ["X3", "X4", 1.7], ["X4", "C5", 1.6],
         ["X2", "F1", 1.8], ["F1", "F2", 1.6], ["F2", "F3", 2.0], ["F3", "F4", 2.0], ["F4", "F5", 2.0], ["F5", "F6", 2.0], ["F6", "F7", 1.6], ["F7", "X4", 1.7], ["X3", "F8", 1.6], ["F2", "F8", 2.2], ["F8", "F5", 2.0], ["F8", "F6", 2.4], ["F6", "J1", 2.0], ["J1", "J2", 2.0], ["J2", "F5", 1.8], ["F3", "B1", 2.0], ["B1", "B2", 1.6],
         ["B2", "U3", 2.0], ["E3", "U1", 1.8], ["U1", "U2", 1.8], ["U2", "B2", 1.8], ["U3", "U4", 1.8], ["U4", "U5", 1.8], ["U5", "U6", 1.8], ["U6", "U7", 1.8], ["U7", "M0", 2.0], ["E4", "U6", 1.8], ["U1", "U5", 1.7],
         ["W3", "V1", 1.8], ["V1", "V2", 1.8], ["V2", "V3", 1.8], ["V3", "V4", 1.8], ["V4", "V5", 1.8], ["V5", "V6", 1.6], ["V6", "W5", 1.7], ["V2", "V7", 1.7], ["V7", "V5", 1.7], ["V7", "V8", 1.6], ["V8", "V1", 1.7], ["V8", "V6", 1.7],
         ["S3", "T1", 1.8], ["T1", "T2", 1.8], ["T2", "T3", 1.8], ["T3", "V3", 1.8], ["T2", "T4", 1.8], ["T4", "T5", 1.8], ["T5", "T6", 1.8], ["T6", "T7", 1.8], ["T7", "M0", 2.0], ["T1", "T5", 1.7], ["S2", "T6", 1.7], ["Q1", "J3", 1.8]]
CROSSINGS = [["nd_bridge", "river", 0, 4], ["nd_bridge2", "river", 38, 8.1], ["nd_bridge2", "river", -49.5, -30], ["nd_bridge3", "canal", 22.5, -19.5], ["nd_bridge3", "canal", 22.5, -48], ["nd_bridge2", "river", 110.3, 26.5], ["nd_bridge3", "east", 85.8, -13], ["nd_bridge3", "east", 84.2, -35], ["nd_bridge3", "east", 84.8, -57.3], ["nd_bridge3", "west", -92, -27.5], ["nd_bridge3", "west", -93.6, -53.5]]
PIERS = [[106, -75.5, 0, 10.5], [122, -73.5, 0, 8.5], [-12, -74.5, 0, 9.5]]      # wooden piers into the sea: middle, turn, half length
BOATS = [[102.4, -80, -90], [-8.4, -80, -90]]                                 # and the two boats that anyone may take
FIRST = [0, 34]; HALL = [0, -46]; LIGHT = [36, -61.5]; GATE = [0, 70]; BARGE = [-30, 25]
FERRY = [                 # where the passenger waits, where they want to go, and the way over the water
    {"a": [-15, 13.2], "b": [-12.5, -9], "way": [[-14.6, 9.6], [-14, 2], [-13, -5.4]]},
    {"a": [57, 24.4], "b": [61.5, 3.0], "way": [[58, 20.6], [59.6, 13], [60.8, 6.6]]},
    {"a": [-58.6, -17.6], "b": [-36.6, -24.4], "way": [[-54.6, -18.6], [-47, -21.6], [-40.6, -23.4]]},
    {"a": [-63.4, -44], "b": [-41.6, -48], "way": [[-59.6, -44.6], [-52.8, -46], [-45.6, -47.4]]},
    {"a": [6, -63.8], "b": [46, -63.4], "way": [[7, -68.6], [17, -75], [34, -75], [45, -68.6]]}]
STILL = [[70, 28.6], [59, -52], [-37, -61.5], [-29, 11.4]]
CISTERNS = [[24, 34], [-27, 33.5], [-20, -31], [50, -27], [-70, 9]]
TROUBLES = [[11, 18.6], [-31, -38], [35, -27]]
SPEAKERS_AT = {"tarini": [2.9, -36.6], "ritambhara": [-8.6, 14.6], "nabin": [23, 17.6], "ruma": [2.9, 1.5], "dara": [-25.5, 21.6], "tuli": [14.6, 38.4]}
STONES_AT = [[7.6, 58], [-6.9, 21.6], [9.6, -36.4], [-6, -63.4], [97, -52.6]]
STALLS = [[s * 4.5, z] for z in (-5.2, -0.6, 4.0, 8.6, 13.2) for s in (1, -1)]
LAMPS = [[4.2, 65], [-4.2, 65], [4.4, 52], [-4.4, 52], [13.6, 30], [-13.6, 30], [13.6, 42], [-13.6, 42], [5.4, 19.8], [-5.4, 19.8], [7.6, -12], [-7.6, -12], [5.6, -29], [-5.6, -29], [27, 24.4], [45, 23], [30, 47.4],
         [-28, 20], [-49, 8], [-64, -12], [-30, 46], [-48, 36], [-20, -24], [-35.4, -43], [-6, -62], [6, -57.4], [16.6, -16], [28, -34], [51, -8], [64, -25], [53, -47]]
PLAZA = [101, -34]

keep = [(PLAZA, 9), (HARBOUR["at"], 3)] + [(p[:2], 5) for p in PIERS] + [(FIRST, 14.5), (HALL, 15), (LIGHT, 6), (GATE, 8), (BARGE, 5)] + [(f["a"], 3) for f in FERRY] + [(f["b"], 3) for f in FERRY] + [(p, 3.6) for p in STILL + TROUBLES] + [(p, 3.4) for p in CISTERNS] \
     + [(p, 2.6) for p in STONES_AT + list(SPEAKERS_AT.values())] + [(p, 1.2) for p in LAMPS] + [(c[2:], 14 if c[0] == "nd_bridge" else (12 if c[0] == "nd_bridge2" else 6)) for c in CROSSINGS]

road_gap = lambda p: min(to_seg(p, NODES[a], NODES[b]) - w for a, b, w in ROADS)
houses = []
OLD = len(LAMPS)          # lamps for the new streets, every sixteen metres, now on one side and now on the other
for a, b, w in ROADS:
    if a[0] not in "FUVTJB" and b[0] not in "FUVTJ" or a in ("BS", "BN") and b[0] not in "FUVTJ": continue
    A, B = NODES[a], NODES[b]; L = math.dist(A, B); n = int(L / 16)
    for i in range(n):
        t = (i + 0.5) / n; s = 1 if (i + len(LAMPS)) % 2 else -1
        p = [round(A[0] + (B[0]-A[0])*t - (B[1]-A[1])/L*s*(w + 0.9), 1), round(A[1] + (B[1]-A[1])*t + (B[0]-A[0])/L*s*(w + 0.9), 1)]
        if dry(p) > 1.2 and road_gap(p) > 0.5 and all(math.dist(p, q) > 7 for q in LAMPS) and all(math.dist(p, q) > r for q, r in keep) and inside(p, 2): LAMPS.append(p)
keep += [(p, 1.2) for p in LAMPS[OLD:]]
free = lambda p, r, near: all(math.dist(p, q) > r + k for q, k in keep) and all(math.dist(p, h[1:3]) > near for h in houses)
for a, b, w in ROADS:     # houses that look into the streets
    A, B = NODES[a], NODES[b]; L = math.dist(A, B); n = int(L / 2)
    for i in range(n + 1):
        t = i / max(1, n); x, z = A[0] + (B[0]-A[0])*t, A[1] + (B[1]-A[1])*t; nx, nz = -(B[1]-A[1])/L, (B[0]-A[0])/L
        for s in (1, -1):
            p = [round(x + nx*s*(w + 4.7), 1), round(z + nz*s*(w + 4.7), 1)]
            if road_gap(p) > 4.0 and dry(p) > 5.0 and free(p, 3.2, 9.4) and inside(p, 4.5):
                if p[0] > 88 and p[1] < 12:        # in the harbour quarter the peoples of the six shores have built as they do at home
                    houses.append([SHORES[len(houses) % 6]["id"] + "_house", *p])
                elif len(houses) < 400 and (math.hypot(*p) < 76 or rng.random() < 0.8): houses.append([rng.choice(["house", "house", "house2"]), *p])
for c, w in CURVES[:1]:   # and houses on stilts, with their feet in the river
    d = 0
    for a, b in zip(c, c[1:]):
        l = math.dist(a, b); k = max(1, int(l / 2))
        for i in range(k):
            t = i / k; x, z = a[0] + (b[0]-a[0])*t, a[1] + (b[1]-a[1])*t; nx, nz = -(b[1]-a[1])/l, (b[0]-a[0])/l
            for s in (1, -1):
                p = [round(x + nx*s*(w - 2.2), 1), round(z + nz*s*(w - 2.2), 1)]
                if inside(p, 4) and p[1] > SEA + 8 and road_gap(p) > 3.4 and road_gap(p) < 14 and free(p, 3.4, 9.0): houses.append(["stilt", *p])

K = {"name": "Nadipura", "meaning": "The City of Ferries", "called": "the kingdom on the river", "size": 300, "sea": SEA, "water_size": 720, "bounds": [SIDE, SOUTH, ROUND], "piers": PIERS, "boats": BOATS, "shores": SHORES, "harbour": HARBOUR,
 "extras": [{"id": "shores", "title": "What the River Carried Away", "total": 6}], "channels": CHANNELS, "crossings": CROSSINGS,
 "spawn": [0, 67.5], "night_from": [0, 50.5], "day_from": [0, -29], "night_at": [0, 45.4], "music": ["earth", "river", "boats"], "amb": "amb_shore",
 "nodes": NODES, "roads": ROADS, "paving": [[*FIRST, 6.0, 14.0], [0, -36, 0, 6.5], [-3, -62, 0, 5], [*PLAZA, 0, 7.5]], "tree": FIRST, "first": FIRST, "hall": HALL, "light": LIGHT, "gate": GATE, "barge": BARGE,
 "buildings": houses, "stalls": STALLS, "lamps": [], "more_lamps": LAMPS, "troubles": TROUBLES, "ferry": [f["a"] for f in FERRY], "crossing": FERRY, "still": STILL, "cisterns": CISTERNS,
 "ruler": "tarini", "sage": "ritambhara", "festival_name": "The Night of Small Boats", "waiting": "Tarini is waiting at the Steershouse", "speak": "Speak with Tarini, the Steerswoman", "sage_hint": "Ritambhara is still sitting by the river",
 "sage_ready": "Listen. No, there is nothing to hear. That is what I mean. Forty years, and tonight it has stopped talking to me. I think, {you}, that it has finished. Will you sit?",
 "sage_after": ["You are up early, child. So am I. Look at it. Just look at it.", "What did it say in the end? It said: water. But you should have heard how."],
 "stones": [
  {"at": STONES_AT[0], "title": "The First Boat", "text": "There were two villages, and they hated each other across the water. One night a woman on this side went into labour, and the only midwife lived on that side. Somebody rowed. No one has ever agreed on who it was. We built the city round the boat."},
  {"at": STONES_AT[1], "title": "The Two Doors", "text": "Every house in Nadipura has a door to the street and a door to the water. The street door may be locked. The water door never is. Whoever comes out of a river at night has already explained enough."},
  {"at": STONES_AT[2], "title": "The Oar Is Not Inherited", "text": "We have no king. The city follows whoever has carried the most people across without losing one. If a boat is lost they hand back the oar, and no one blames them, and everyone brings them supper."},
  {"at": STONES_AT[3], "title": "The Black Tide", "text": "The tide came in black, and it did not go out. Then came one who rowed, and one who stood still and listened, and one who rained. They were not asked for by the city. They were asked for by Devan, by Bhola, and by Jala. The city was simply standing next to them.", "blank": "This stone is wet. The words have not dried on it yet.", "need": 3},
  {"at": STONES_AT[4], "title": "Somebody Rowed", "text": "Six shores, and not one of them has the name. A jar of seed, a pair of sandals, a voice in the fog, a guest between two brothers, one flower on a raft, wood at the door. We had an oar. We thought that the story was ours. It is so much better that it is not.", "blank": "An empty stone. Sindhu had it set up, and will not say what for.", "shores": 6}],
 "speakers": [
  {"id": "tarini", "name": "Tarini, the Steerswoman", "at": SPEAKERS_AT["tarini"], "lines": [
   ["Eleven thousand crossings, and I never lost one. Then the tide turned black, and I lost forty in an hour.", "I put down the oar. The law says so. They will not pick it up. They keep setting it back at my door, the fools."],
   ["One of the ferries is moving. I did not order it. I stood and watched it like a girl.", "Devan is on it. He is mending a net that does not need mending. Good."],
   ["Bhola's neighbours walked in out of the reeds this morning. All of them, and hungry. I counted them four times.", "Forty lost, thirty-nine found. Do not tell me that is enough. I know what one is."],
   ["The fortieth was asleep in a salt barge. Asleep! I have never been so angry, or so happy.", "The water is sweet, the boats are out, and I have been handed an oar again. If those three should pass this way, {you}: some small things are still undone, and they are the kind that no one likes to ask for."],
   ["Do you know what they shout at me now, when I go past? \"Forty!\" It is the best title anyone ever had.", "Somebody rowed, that first night. We still do not know who. I have stopped needing to."]]},
  {"id": "ritambhara", "name": "Ritambhara, who sits by the river", "at": SPEAKERS_AT["ritambhara"], "lines": [
   ["They tell me to come away from the water. But it is ill, child. One does not leave the room."],
   ["It is running again on the far side. Slowly, like someone who has just been told that they may get up."],
   ["The one who came with the cranes sat here a while. We did not talk. It was the best conversation I have had in years."],
   ["Forty years I have sat on this step. People think that I am waiting for something. I have not the heart to tell them it is already here."],
   ["They float a light for each one they love. I had only one light, so I told it to be for everybody. It seemed to manage."]]},
  {"id": "nabin", "name": "Nabin, a ferryman", "at": SPEAKERS_AT["nabin"], "lines": [
   ["No crossing today. No crossing yesterday. Ask me about tomorrow, tomorrow."],
   ["Did you see that oar? One stroke, and the tide went back like a dog that has been spoken to!", "I have rowed since I was nine. I went home and looked at my hands."],
   ["Two coppers to the other side. Free if you are going to see your mother. Everyone is always going to see their mother."],
   ["Five people still stand on the banks and will not get into a boat. I do not blame them. I would not get in with me either, not yet."],
   ["Not one boat stays tied tonight. If you see one that is, untie it. It is only shy."]]},
  {"id": "ruma", "name": "Ruma, who sells fish", "at": SPEAKERS_AT["ruma"], "lines": [
   ["Fish? What fish? I am selling the basket."],
   ["Three small ones, and one of them winked at me. I threw it back. We must start somewhere."],
   ["Fresh! Fresh! So fresh that it is rude to you!"],
   ["You, {you}! You look like someone who eats standing up. Sit. Eat. The bridge will not leave without you."],
   ["No fish tonight. Tonight they get to look at the lights as well."]]},
  {"id": "dara", "name": "Dara, who builds boats", "at": SPEAKERS_AT["dara"], "lines": [
   ["I burn my own boats for firewood. That one is my best. I am burning it last."],
   ["I found a plank that is not black. One. I have been walking round it all day."],
   ["A boat is only a promise with holes in it. My work is the holes."],
   ["That big one goes to sea in the spring. I have not told her yet how far."],
   ["I made four hundred small ones, out of leaves. My finest work, and it will be gone by morning. You should always build a few like that."]]},
  {"id": "tuli", "model": "mini", "name": "Tuli, who is seven", "at": SPEAKERS_AT["tuli"], "lines": [
   ["I am not crying. It is the river that is on my face."],
   ["My uncle says a man came with an oar as long as a street. I said, how did he turn round?"],
   ["If you stand on one leg for long enough, a crane comes. Watch. ...It takes a long time."],
   ["I am going to be Steerswoman. I have carried nine people already. Eight were dolls."],
   ["My boat has your name on it, {you}. I did not know how to spell it, so I drew you a door."]]}],
 "saved": [
  {"id": "devan", "form": "naukanatha", "name": "Devan", "lines": ["I cast my brother's net this morning, and mine beside it. His caught more. It always did.", "There are five who were left on the wrong bank that night. They wait, and they will not step into any boat of ours. They would step into his, the one with the great oar."],
   "after": "The last one over was old Hari. He got out, kissed the bank, and asked when the next boat went back. That is how I knew that it was over."},
  {"id": "bhola", "model": "raghu", "form": "sarasanga", "name": "Bhola", "lines": ["My neighbours are alive, and they are not angry, and I do not know where to put my face.", "There are four places on the shore where I still hear someone. I run from them. Would the crane go, and stand still there, and find out what they want?"],
   "after": "So they were not calling me to account. They were only saying good night. All this time I ran away from people who were saying good night."},
  {"id": "jala", "model": "meera", "form": "meghaveni", "name": "Jala", "lines": ["It tastes of salt again! The sea, I mean. It should. But so do the cisterns, and they should not.", "Five of them, and the whole city drinks from those. The rain knew what to do last time. I was hoping it would remember the way."],
   "after": "Taste it. No, taste it! Nothing. It tastes of nothing at all! I sell salt, and I tell you that is the finest thing in the world."}],
 "deeds": [
  {"id": "ferry", "title": "The Last Passengers", "form": "naukanatha", "battle": 1, "total": 5, "places": "ferry", "prompt": "Take them across", "done": "No one is waiting on the wrong bank any more"},
  {"id": "still", "title": "Those Who Said Good Night", "form": "sarasanga", "battle": 2, "total": 4, "places": "still", "wait": 1, "prompt": "Stand still, and listen", "done": "The river is only a river again"},
  {"id": "rain", "title": "Sweet Water", "form": "meghaveni", "battle": 3, "total": 5, "places": "cisterns", "prompt": "Let it rain", "done": "All of Nadipura drinks sweet water"}],
 "passengers": [["amma", "He held out his hand, and I was in the boat before I remembered that I was afraid."], ["kanu", "Can we go round again?"], ["gopal", "I had a goat with me when I came. Do not ask."], ["charu", "Forty days I looked at my own roof. It leaks. I am so glad."], ["vriddha", "I was not waiting for a boat, you know. I was waiting for a good one."]],
 "voices": [["A voice from the water", "Bhola? You swam well. We were proud of you. Good night."], ["A voice from the reeds", "Tell my wife the money is behind the third brick. And tell her that she was right about the roof."], ["A voice from the sea", "It was not cold. Everyone worries that it was cold. Good night."], ["A small voice", "Somebody was singing on the bank, so we knew which way home was. Good night."]],
 "chatter": [
  ["Stay off the steps. The water bites.", "Forty. They say forty.", "I left the water door open. Someone might still come."],
  ["A boat! I heard an oar!", "The tide went back as far as my gate. It was ashamed, I think.", "Do not drink it yet."],
  ["The cranes are back, and they are looking at us as if we were late.", "My neighbour walked in at breakfast and asked where his bowl was.", "Nobody speaks of the ash. We sweep it."],
  ["Mind your feet, the steps are wet. They are always wet. It is a river.", "Which bank am I from? Both. My bed is on that one.", "I am not lost, {you}. I am going the pretty way.", "He proposed to her in the middle of the bridge, so that neither family could say it was on their side.", "If you are going over, take this pot. If you are not, take it anyway.", "She has carried nine people, and eight were dolls. I was the ninth."],
  ["Do not blow on it! Let it go by itself.", "That one is mine. No, that one. They all look like mine.", "Look, it has caught up with the others.", "Whisper something to it. Not aloud!"]],
 "arrival": [["Nadipura, the City of Ferries. Nothing here belongs to only one bank, and every house has a door that opens on the water.", 6.5], ["That door is never locked.", 4.0]],
 "horizon": [["Sindhu", "Six lights. I can see all six from the end of the pier. I have never seen that before.", 6.0], ["Sindhu", "They speak differently, and they build differently, and they salt their fish in ways that I do not wish to discuss.", 6.5], ["Sindhu", "And every one of them has a story about somebody who came when it was worst, and helped, and would not leave a name.", 7.0], ["Sindhu", "We all thought it was only ours.", 5.0]],
 "festival": [["Tarini", "The first boat went out at night, for someone in pain, and we never learned who was rowing.", 6.5], ["Tarini", "So once a year nobody rows. We light them, and we let them go, and we trust the water with them.", 6.5], ["Tarini", "Put it down gently. Now open your hand. That is the difficult part. There.", 6.5]]}

def check(what, p, least):
    d = dry(p)
    if not inside(p, 1) or d < least: print("  too near the water or too far out: %s %s %.1f" % (what, p, d))
for n, p in NODES.items(): check("node " + n, p, 1.0)
for q, l in (("trouble", TROUBLES), ("still", STILL), ("cistern", CISTERNS), ("lamp", LAMPS), ("stone", STONES_AT), ("speaker", list(SPEAKERS_AT.values())), ("ferry", [f[k] for f in FERRY for k in "ab"])):
    for p in l:
        if q == "speaker" and p[0] == 2.9 and p[1] == 1.5: continue
        check(q, p, 0.6)
def dump(o):
    return "{\n" + ",\n".join(" " + json.dumps(k) + ": " + ("[\n  " + ",\n  ".join(json.dumps(x, ensure_ascii=False) for x in v) + "\n ]" if isinstance(v, list) and v and isinstance(v[0], (dict, list)) else json.dumps(v, ensure_ascii=False)) for k, v in o.items()) + "\n}\n"
open(f"{R}/river.json", "w").write(dump(K))
print(len(houses), "houses,", sum(h[0] == "stilt" for h in houses), "of them on stilts; ", {k: round(dry(v), 1) for k, v in (("still0", STILL[0]), ("still1", STILL[1]), ("still2", STILL[2]), ("still3", STILL[3]))})
