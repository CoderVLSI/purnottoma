#!/usr/bin/env python3
"""Writes data/fields.json: Dhanyapura, the City of One Table. Its streets, houses, fields, people and words.
Houses and granaries are set along the streets by a seeded search that keeps them off the streets, the fields and each other.
Afterwards run tools/kingdom_map.py fields to paint the ground."""
import json, math, os, random
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data')
rng = random.Random(9)
def to_seg(p, a, b):
    dx, dz = b[0]-a[0], b[1]-a[1]; l = dx*dx + dz*dz
    t = 0 if l == 0 else max(0, min(1, ((p[0]-a[0])*dx + (p[1]-a[1])*dz) / l))
    return math.hypot(p[0]-a[0]-t*dx, p[1]-a[1]-t*dz)

POT = [0, 6]; HALL = [0, -46]; GATE = [0, 70]; MILL = [57, -43]; WELL = [19, 31]; FLOOR = [-36, -22, 7.5]
NODES = {"G": [0, 76], "M0": [0, 62], "S": [0, 45], "PS": [0, 16.5], "PSE": [7.4, 13.4], "PE": [10.5, 6], "PNE": [7.4, -1.4], "PN": [0, -4.5], "PNW": [-7.4, -1.4], "PW": [-10.5, 6], "PSW": [-7.4, 13.4],
         "A1": [14, 10.8], "A2": [42, 10.8], "A3": [14, 1.2], "A4": [42, 1.2], "TE": [45, 6], "B1": [-14, 10.8], "B2": [-42, 10.8], "B3": [-14, 1.2], "B4": [-42, 1.2], "TW": [-45, 6],
         "S1": [18, 44], "S2": [35, 40], "S3": [36, 21], "E1": [64, 18], "E2": [70, -2], "E3": [66, -24], "R1": [-19, 45], "R2": [-36, 40], "R3": [-36, 21], "W1": [-64, 17], "W2": [-70, -4], "W3": [-65, -26],
         "N1": [0, -19], "H": [0, -35], "NE1": [18, -17], "NE2": [38, -15], "NE3": [42, -36], "NE4": [24, -53], "HE": [18, -37], "NW1": [-17, -17], "T1": [-27, -19], "T2": [-36, -11.5], "T3": [-46.5, -24], "T4": [-37, -32.5], "NW4": [-24, -53], "HW": [-18, -37]}
ROADS = [["G", "M0", 3.0], ["M0", "S", 3.2], ["S", "PS", 3.0]] + [[a, b, 2.4] for a, b in zip(["PS", "PSE", "PE", "PNE", "PN", "PNW", "PW", "PSW"], ["PSE", "PE", "PNE", "PN", "PNW", "PW", "PSW", "PS"])] \
      + [["PSE", "A1", 2.0], ["A1", "A2", 2.3], ["A2", "TE", 2.0], ["PNE", "A3", 2.0], ["A3", "A4", 2.3], ["A4", "TE", 2.0], ["PSW", "B1", 2.0], ["B1", "B2", 2.3], ["B2", "TW", 2.0], ["PNW", "B3", 2.0], ["B3", "B4", 2.3], ["B4", "TW", 2.0],
         ["S", "S1", 2.0], ["S1", "S2", 1.8], ["S2", "S3", 1.8], ["S3", "A2", 1.8], ["S3", "E1", 1.7], ["TE", "E1", 1.8], ["E1", "E2", 1.6], ["E2", "E3", 1.6], ["E3", "NE3", 1.7],
         ["S", "R1", 2.0], ["R1", "R2", 1.8], ["R2", "R3", 1.8], ["R3", "B2", 1.8], ["R3", "W1", 1.7], ["TW", "W1", 1.8], ["W1", "W2", 1.6], ["W2", "W3", 1.6], ["W3", "T3", 1.7],
         ["PN", "N1", 3.0], ["N1", "H", 3.4], ["N1", "NE1", 2.0], ["NE1", "NE2", 1.9], ["NE2", "A4", 1.7], ["NE2", "NE3", 1.8], ["NE3", "NE4", 1.7], ["NE4", "HE", 1.7], ["HE", "H", 2.0],
         ["N1", "NW1", 2.0], ["NW1", "T1", 1.9], ["T1", "T2", 1.8], ["T2", "B4", 1.7], ["T2", "T3", 1.7], ["T3", "T4", 1.7], ["T4", "T1", 1.7], ["T4", "NW4", 1.7], ["NW4", "HW", 1.7], ["HW", "H", 2.0]]
TABLES = [[s * x, 6, 0] for s in (1, -1) for x in (17, 23, 29, 35)]
PLOUGHED = [[51, 34, 5, 9], [-52, 33, 5, 9], [56, -9, 5, 9], [-57, -7, 5, 9]]      # the four fields that wait for a plough
FURROWS = [{"way": [[x - 2.6, z + 8.2], [x - 2.6, z - 8.2], [x + 2.6, z - 8.2], [x + 2.6, z + 8.2]]} for x, z, _, _ in PLOUGHED]
CROPS = [[-19, 31.5, 7, 5.5, 0], [28, -30, 5.5, 6, 0], [-50, -46, 6, 5, 40], [40, 57, 6, 5, -35], [-40, 57, 6, 5, 35]]
GARDENS = [[9.5, 29], [26, 21.6], [-55, 53], [25, -41.5], [-12, -27.5]]
BEDS = [[66, 33], [-25, -8.4], [51, -26.5], [-53, -33.5]]
TROUBLES = [[41.5, 30.5], [-9, 37], [-28, -40]]
SPEAKERS_AT = {"kedar": [3.0, -30.4], "unmesha": [-9.4, 26.4], "moti": [5.0, 11.4], "bela": [17, -22], "hariya": [-33.5, -18.6], "pipa": [12.6, 17.6]}
STONES_AT = [[7.4, 57], [-10.6, 19.0], [9.4, -31.6], [-45, 14.6]]
STALLS = [[s * 5.0, z] for z in (24.5, 40.5, 50) for s in (1, -1)] + [[5.2, -12], [-5.2, -12]]
LAMPS = [[4.2, 65], [-4.2, 65], [4.6, 55], [-4.6, 55], [4.4, 35], [-4.4, 35], [8.8, 17.6], [-8.8, 17.6], [13.4, -3.4], [-13.4, -3.4], [26, 14.2], [38, 14.2], [-26, 14.2], [-38, 14.2], [26, -2.2], [-26, -2.2], [48.6, 9.4], [-48.6, 9.4], [5.4, -25], [-5.4, -25], [28, 45], [-28, 45.6], [39.4, 31],
         [-39.4, 31], [55, 22.4], [-55, 21.8], [67, 8], [-67, 7], [62.4, -28], [30, -13], [44.6, -25], [33, -49], [-31, -46.4], [-44, -34], [-57, -27.6], [-21, -21.6]]

keep = [(POT, 14.5), (HALL, 16), (GATE, 8), (MILL, 6), (WELL, 5.6), (FLOOR[:2], 9)] + [(t[:2], 5) for t in TABLES] + [(p, 4.6) for p in GARDENS] + [(p, 3.6) for p in TROUBLES + BEDS] + [(p, 2.4) for p in STONES_AT + list(SPEAKERS_AT.values())] + [(p, 1.0) for p in LAMPS] + [(p, 2.4) for p in STALLS]
road_gap = lambda p: min(to_seg(p, NODES[a], NODES[b]) - w for a, b, w in ROADS)
def field_gap(p):
    out = 99
    for x, z, a, b, yaw in [f + [0] for f in PLOUGHED] + CROPS:
        c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw)); dx, dz = p[0]-x, p[1]-z; u, v = abs(dx*c - dz*s) - a, abs(dx*s + dz*c) - b
        out = min(out, math.hypot(max(u, 0), max(v, 0)) if max(u, v) > 0 else max(u, v))
    return out
houses = []
free = lambda p, r, near: all(math.dist(p, q) > r + k for q, k in keep) and all(math.dist(p, h[1:3]) > near for h in houses) and field_gap(p) > r + 0.6 and math.hypot(*p) < 76
for a, b, w in ROADS:
    A, B = NODES[a], NODES[b]; L = math.dist(A, B); n = int(L / 2)
    for i in range(n + 1):
        t = i / max(1, n); x, z = A[0] + (B[0]-A[0])*t, A[1] + (B[1]-A[1])*t; nx, nz = -(B[1]-A[1])/L, (B[0]-A[0])/L
        for s in (1, -1):
            p = [round(x + nx*s*(w + 4.7), 1), round(z + nz*s*(w + 4.7), 1)]
            if road_gap(p) > 4.0 and free(p, 3.2, 9.2): houses.append([rng.choice(["house", "house", "house2"]), *p])
for i in range(4000):     # and granaries in the gaps between them, like beehives
    if sum(h[0] == "granary" for h in houses) >= 20: break
    a, r = rng.random() * math.tau, 76 * math.sqrt(rng.random()); p = [round(math.cos(a)*r, 1), round(math.sin(a)*r, 1)]
    if 2.9 < road_gap(p) < 12 and free(p, 2.2, 6.4): houses.append(["granary", *p])

K = {"name": "Dhanyapura", "meaning": "The City of One Table", "called": "the kingdom of grain", "size": 180,
 "spawn": [0, 67.5], "night_from": [0, 27], "day_from": [0, -27], "night_at": [0, 12.6], "music": ["earth", "fields", "table"], "amb": "amb_fields",
 "nodes": NODES, "roads": ROADS, "paving": [[*POT, 5.0, 13.6], [0, -35, 0, 6.5], [*FLOOR[:2], 0, FLOOR[2]]], "tree": POT, "pot": POT, "hall": HALL, "gate": GATE, "mill": MILL, "well": WELL, "threshing": FLOOR,
 "tables": TABLES, "buildings": houses, "stalls": STALLS, "lamps": [], "more_lamps": LAMPS, "crops": CROPS, "ploughed": PLOUGHED, "troubles": TROUBLES,
 "furrows": FURROWS, "plough": [f["way"][0] for f in FURROWS], "gardens": GARDENS, "beds": BEDS,
 "ruler": "kedar", "sage": "unmesha", "festival_name": "The Long Table", "waiting": "Kedar is waiting before the Hall of the Granary", "speak": "Speak with Kedar, who eats last", "sage_hint": "Someone is still gleaning at the edge of the wheat",
 "sage_ready": "Everybody has gone to bed full, and here I am, on my knees in the dark. Forgive me, {you}. It is not hunger. There is one grain left. I can hear it. Would you stay until I have found it?",
 "sage_after": ["Good morning, {you}. I say it to every grain now, too. They are surprisingly polite.", "They ask me why I smile. I say that I slept well. I have not slept at all."],
 "stones": [
  {"at": STONES_AT[0], "title": "The First Pot", "text": "In the year without rain seven families camped here, and each of them hid what it had left. A stranger lit a fire under an empty pot, and sat down to wait, as if it were full. One onion came, in the dark. Then a cup of rice. By morning there was enough. Nobody ever learned who had been the first to be ashamed."},
  {"at": STONES_AT[1], "title": "One Table", "text": "We tried a wall. People quarrelled over who should be inside. So we built a table. When a child is born here it is made longer by one hand, and it has never once been made shorter."},
  {"at": STONES_AT[2], "title": "The One Who Eats Last", "text": "We have no crown. There is a ladle. Whoever holds it serves the rest, and does not sit down until everyone has been served. If ever a ruler of this city is found to be fat in a thin year, the ladle passes to a child."},
  {"at": STONES_AT[3], "title": "The Seven Seasons", "text": "For seven seasons nothing came up. Then one came who ploughed, and one who sowed, and one who only sat down. The first was for Raghu, who had lied to his children. The second was for Tara, who had nothing left to sell. The third was for those who could not walk to the table. So the table went to them.", "blank": "The clay of this stone has cracked before it was dry. There is not a word on it.", "need": 3}],
 "speakers": [
  {"id": "kedar", "name": "Kedar, who eats last", "at": SPEAKERS_AT["kedar"], "lines": [
   ["I still ring the bell for supper. They come. They sit down. We look at the table for a while, and then we all go home.", "Do not call me thin. It is the first time in my life that anyone has, and I do not care for it."],
   ["Raghu ploughed. You will say that it is only earth. I went down there last night and put my hand in it. It was warm.", "He told his children the truth, too. That was the harder field."],
   ["Tara came with her two hands shut, and opened them over my ladle. Nine seeds. I have carried full sacks that weighed less.", "We ate at the table last night. One leaf each. I had mine last. It was the biggest leaf, and I know very well who arranged that."],
   ["Listen to that. That is spoons.", "And there are still a few things that I cannot reach with a ladle, {you}. If those three should come by: a bit of ground, a few gardens, and some who are too ill to come and sit with us."],
   ["Did you get enough? Do not say yes to be polite. I can tell.", "Last night when I sat down at last there was a plate in front of me. Full, and still hot. Nobody will tell me who put it there. It was exactly what I like."]]},
  {"id": "unmesha", "name": "Unmesha, the Gleaner", "at": SPEAKERS_AT["unmesha"], "lines": [
   ["I live on what the reapers drop. This year they have dropped nothing, so I pick up the nothing. One must keep in practice."],
   ["Somebody has ploughed. I smelled it from the hill, and thought that it was my mother."],
   ["Two kinds of people go through a field, child: those who look for the harvest, and those who look for one grain. The second kind is never disappointed."],
   ["They are kind. They drop more than they need to, and think a blind man does not notice. I notice. I leave some for the larks, and think that they do not notice."],
   ["They kept a seat for me. They always do. I sat in it a while, so that it should not feel foolish."]]},
  {"id": "moti", "name": "Moti, the cook", "at": SPEAKERS_AT["moti"], "lines": [
   ["Stone soup without the soup. Mind your teeth."],
   ["I washed the pot. I have washed it every day for seven seasons. Today it looked as if it had noticed."],
   ["One leaf, for four hundred people! Do you know how thin one has to cut that? It is the best work I ever did."],
   ["Salt! Who took my salt? No, do not help me look, {you}. Sit. Eat. It is an order from the ladle."],
   ["I made nine kinds, and they talked right through all of them. That is how you know that it was good."]]},
  {"id": "bela", "name": "Bela, who cuts the wheat", "at": SPEAKERS_AT["bela"], "lines": [
   ["I sharpen the sickle every morning. There is nothing for it to do. I should like it to be ready to be asked."],
   ["Straight furrows, all but one. My grandmother says the crooked one is where he stopped for a lark."],
   ["It is up to my ankle. I walk round it as if it were asleep."],
   ["You cut low, and you leave the corners. The corners are for whoever comes by. Do not ask who. It is rude."],
   ["My back is broken and my hands are ruined. Ask me again tomorrow, it is wonderful."]]},
  {"id": "hariya", "name": "Hariya, at the threshing floor", "at": SPEAKERS_AT["hariya"], "lines": [
   ["We sweep it. There is only dust, but it is our dust."],
   ["The ox stood up today. Nobody told him to. He walked to the yoke and looked at us."],
   ["I dreamed of chaff. I woke up sneezing. I was so happy."],
   ["Stand on this side, or you will be wearing it home. The wind does the work. We only throw it up and tell it which is which."],
   ["I sat next to her. At the table. I passed her the bread. ...That is the whole story. Is it not a good one?"]]},
  {"id": "pipa", "model": "mini", "name": "Pipa, who is six", "at": SPEAKERS_AT["pipa"], "lines": [
   ["I am playing supper. You can have the green stone. It is the nice one."],
   ["I heard the ground snore. My brother says that is a plough."],
   ["My bean came up! It has a hat on!"],
   ["When my sister was born the table got this much longer. I got a splinter from it. It is my part of the table."],
   ["I stayed awake for all of it. I only closed my eyes to listen."]]}],
 "saved": [
  {"id": "raghu", "form": "halayogi", "name": "Raghu", "lines": ["I told them that I had not eaten. My eldest said: father, we knew. We were only waiting for you to be hungry out loud.", "There are four fields left that no ox will go into. The ground there remembers the salt. He would only have to walk it once, the old one with the plough. It listens to him."],
   "after": "Four fields, and one crooked furrow in each of them. I shall quarrel with anyone who tries to straighten them."},
  {"id": "tara", "model": "meera", "form": "bijadhara", "name": "Tara", "lines": ["I give a handful to every stranger. My sister says that I will be poor again. I tell her that I was poor when I kept it.", "Five gardens still lie bare. The people who had them went away, and their doors are shut. Would the one with the seeds walk round them? So that something is there, when they come home."],
   "after": "A woman came back yesterday, after three years. She stood at her gate and looked at the beans. Then she went in and put a pot on, as if she had only been to the well."},
  {"id": "dada", "model": "devan", "form": "vanavaidya", "name": "Dada Som", "lines": ["They came back, the young ones. All that noise! I complain about it from morning till night. It is the happiest I have ever been.", "But four of us are still lying down, and hear the spoons from far away. There is nothing to be done for them. That is just what I should like someone to come and do."],
   "after": "He did nothing at all, and he did it so well. Now there is somebody sitting there every night. They have made a list. They quarrel about whose turn it is."}],
 "deeds": [
  {"id": "plough", "title": "Four Furrows", "form": "halayogi", "battle": 1, "total": 4, "places": "plough", "prompt": "Take the plough", "done": "There is no field left that has forgotten what it is for"},
  {"id": "sow", "title": "Gardens for Those Who Went Away", "form": "bijadhara", "battle": 2, "total": 5, "places": "gardens", "prompt": "Sow, and walk once all the way round", "done": "Something is growing behind every shut door"},
  {"id": "sit", "title": "Those Who Hear the Spoons", "form": "vanavaidya", "battle": 3, "total": 4, "places": "beds", "prompt": "Sit down beside them, and breathe with them", "done": "No one in Dhanyapura is ill alone"}],
 "patients": [["amma", "Old Sukhi", "I was counting the ceiling. Then someone was counting with me."], ["gopal", "Nandu, a carter", "You did not tell me that I look well. Thank you. Everyone tells me that I look well."], ["lata", "Rekha", "I had been holding my breath since the spring. I had not noticed."], ["kanu", "Little Som", "Are you a doctor? No? Good."]],
 "chatter": [
  ["Do not say the word. The children hear it, and get hungry.", "I dreamed of bread. I will not say what kind. It was unkind enough.", "We boiled the belt."],
  ["It is turned! The whole of it! Smell your hands!", "He ploughed until it was dark, and then he thanked the ox.", "Do not walk there. It is asleep, but not like before."],
  ["Look, but do not breathe on it.", "It was that high this morning. Now it is that high.", "I had forgotten that green is a colour."],
  ["Have you eaten?", "You have not eaten.", "There is a road in the east that bends for no reason at all. Ask the old king about it. He blushes.", "Move up a little. No, the other way. There, now you belong to us.", "I am not fat, I am a good year.", "Take the end piece, {you}. The end piece is for guests.", "She counts us at supper. She is ninety-one, and she has not been wrong yet."],
  ["Pass it down! No, the other down!", "Who is that plate for? For whoever is late.", "I am not crying, it is the onions. They were yesterday.", "Sing the one with the ox in it!"]],
 "arrival": [["Dhanyapura, the City of One Table. There are four hundred doors here, and only one supper.", 6.5], ["No one has ever been asked whether they had earned it.", 4.0]],
 "festival": [["Kedar", "Seven families sat down here, and each had hidden something, and each of them thought it was the only one.", 6.5], ["Kedar", "So once a year we bring out what we were hiding. It is mostly pickles.", 5.5], ["Kedar", "There is one plate more than there are people. There always is. We do not know who it is for. We only know that they are welcome.", 7.0]]}

for what, l, least in (("trouble", TROUBLES, 0.3), ("garden", GARDENS, 3.0), ("bed", BEDS, 1.2), ("lamp", LAMPS, -0.9), ("stone", STONES_AT, 0.3), ("speaker", list(SPEAKERS_AT.values()), -3), ("crop", [c[:2] for c in CROPS], 4), ("mill", [MILL], 4), ("well", [WELL], 4)):
    for p in l:
        g = road_gap(p); f = field_gap(p) if what != "crop" else 9
        if math.hypot(*p) > 78 or g < least or f < 0.4: print("  check %s %s: street %.1f field %.1f" % (what, p, g, f))
for x, z, a, b in PLOUGHED:
    g = min(road_gap([x + u*a, z + v*b]) for u in (-1, 0, 1) for v in (-1, 0, 1))
    if g < 0.3: print("  field in the street", x, z, round(g, 1))
for x, z, a, b, yaw in CROPS:
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw)); g = min(road_gap([x + u*a*c + v*b*s, z - u*a*s + v*b*c]) for u in (-1, 0, 1) for v in (-1, 0, 1))
    if g < 0.3: print("  crop in the street", x, z, round(g, 1))
def dump(o):
    return "{\n" + ",\n".join(" " + json.dumps(k) + ": " + ("[\n  " + ",\n  ".join(json.dumps(x, ensure_ascii=False) for x in v) + "\n ]" if isinstance(v, list) and v and isinstance(v[0], (dict, list)) else json.dumps(v, ensure_ascii=False)) for k, v in o.items()) + "\n}\n"
open(f"{R}/fields.json", "w").write(dump(K))
import collections; print(collections.Counter(h[0] for h in houses))
