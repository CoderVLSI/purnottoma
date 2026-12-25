#!/usr/bin/env python3
"""Writes data/heaven.json: Animishapura, the City That Does Not Blink, the city of the devas in Svarga. Its isles, bridges, streets, houses,
lamps, people and words. The streets run in rings on every isle and over the bridges between them; houses are set along them by a search that keeps
them off the streets, the edge and each other. Afterwards run tools/kingdom_map.py heaven to paint the ground."""
import collections, json, math, os, random
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data')
rng = random.Random(16)
rd = lambda p: [round(p[0], 2), round(p[1], 2)]
def to_seg(p, a, b):
    dx, dz = b[0]-a[0], b[1]-a[1]; l = dx*dx + dz*dz
    t = 0 if l == 0 else max(0, min(1, ((p[0]-a[0])*dx + (p[1]-a[1])*dz) / l))
    return math.hypot(p[0]-a[0]-t*dx, p[1]-a[1]-t*dz)
# id: middle, radius, radius of its ring of street
ISLES = {"C": [[0, 0], 40, 28.5], "N": [[0, -78], 24, 11.5], "E": [[70.5, -28.5], 22, 11], "B": [[53.2, 51.4], 20, 9.5], "S": [[0, 70], 16, 7.5], "W": [[-68.6, -27.7], 20, 10], "L": [[-55.4, 53.5], 23, 9.5], "Q": [[-126, 14], 9, 0]}
mid = lambda a, b, ra, rb: rd([a[0] + (b[0]-a[0]) * (ra + (math.dist(a, b) - ra - rb) / 2) / math.dist(a, b), a[1] + (b[1]-a[1]) * (ra + (math.dist(a, b) - ra - rb) / 2) / math.dist(a, b)])
for n, a, b in (("h1", "N", "E"), ("h2", "E", "B"), ("h3", "N", "W"), ("h4", "W", "L")): ISLES[n] = [mid(ISLES[a][0], ISLES[b][0], ISLES[a][1], ISLES[b][1]), 6, 0]
SPANS = [("S", "C"), ("C", "N"), ("C", "E"), ("C", "B"), ("C", "W"), ("C", "L"), ("N", "h1"), ("h1", "E"), ("E", "h2"), ("h2", "B"), ("N", "h3"), ("h3", "W"), ("W", "h4"), ("h4", "L")]
ang = lambda a, b: math.atan2(b[0]-a[0], b[1]-a[1])
on = lambda c, r, a: rd([c[0] + math.sin(a)*r, c[1] + math.cos(a)*r])
NODES, ROADS, at_ring = {}, [], {}
for k, (c, r, ring) in ISLES.items():
    dirs = sorted({round(ang(c, ISLES[b if a == k else a][0]) % math.tau, 4) for a, b in SPANS if k in (a, b)})
    if ring == 0:
        if k != "Q": NODES[k] = c; at_ring.update({(k, d): k for d in dirs})
        continue
    if k == "S": dirs.append(0.0 if 0.0 not in dirs else 0.0); dirs = sorted(set(dirs))
    allof = []
    for i, d in enumerate(dirs):                  # crossings in between, so that the ring is round
        gap = (dirs[(i+1) % len(dirs)] - d) % math.tau or math.tau; m = max(1, math.ceil(gap / (0.62 if k == "C" else 0.8)))
        allof += [((d + gap*j/m) % math.tau, j == 0, d) for j in range(m)]
    names = []
    for i, (a, end, d) in enumerate(allof):
        n = f"{k}{i}"; NODES[n] = on(c, ring, a); names.append(n)
        if end: at_ring[(k, d)] = n
    ROADS += [[a, b, 2.2 if k == "C" else 1.8] for a, b in zip(names, names[1:] + names[:1])]
    if k == "C":                                  # and a second ring round the Lamp Tree
        inner = []
        for i in range(8):
            n = f"T{i}"; NODES[n] = on(c, 12.5, i * math.tau / 8); inner.append(n)
        ROADS += [[a, b, 2.2] for a, b in zip(inner, inner[1:] + inner[:1])]
BRIDGES = []
for a, b in SPANS:
    A, B = ISLES[a], ISLES[b]; d = math.dist(A[0], B[0]); t = ang(A[0], B[0]); gap = d - A[1] - B[1]
    key = lambda k, x: at_ring[min((q for q in at_ring if q[0] == k), key=lambda q: abs(math.remainder(q[1] - x, math.tau)))]
    ROADS.append([key(a, t), key(b, t + math.pi), 1.6])
    BRIDGES.append([*on(A[0], A[1] + gap/2, t), round(t, 4), round((gap + 2.4) / 2, 2)])   # middle, direction, half its length
for i, d in ((0, 0.0), (2, math.pi/2), (4, math.pi), (6, -math.pi/2)):       # four spokes between the two rings of the middle
    ROADS.append([f"T{i}", min((n for n in NODES if n[0] == "C"), key=lambda n: math.dist(NODES[n], on([0, 0], 28.5, d))), 2.0])
NODES["G"] = [0, 90]; NODES["M0"] = next(NODES[n] for n in NODES if n[0] == "S" and abs(NODES[n][0]) < 0.1 and NODES[n][1] > 70)
ROADS = [[("M0" if NODES[a] == NODES["M0"] and a != "G" else a), ("M0" if NODES[b] == NODES["M0"] and b != "G" else b), w] for a, b, w in ROADS]
NODES = {n: p for n, p in NODES.items() if n == "M0" or p != NODES["M0"]}; ROADS.append(["G", "M0", 1.6])

I = lambda k, r, deg: on(ISLES[k][0], r, math.radians(deg))         # degrees from the south, toward the east
TREE = [0, 0]; GATE = I("S", 13.2, 0); GREAT = I("N", 18.5, 180); STAGE = ISLES["E"][0]; FOUNTAIN = ISLES["W"][0]
out = lambda k: math.degrees(ang([0, 0], ISLES[k][0]))
HALL = I("L", 16.4, out("L"))
PERCHES = [ISLES["B"][0], I("N", 18.4, 90), I("W", 15.6, out("W") + 58), I("Q", 3.6, 90)]
TROUBLES = [I("N", 6.0, 180), I("E", 16.4, out("E") - 8), I("W", 15.2, out("W") - 14)]
POSTS = [I("N", 21.6, -120), I("E", 19.6, out("E") + 36), I("B", 17.6, out("B")), I("L", 20.6, out("L") + 62)]
LANTERNS = [[*I(k, ISLES[k][1] + d, out(k) + a), h] for k, d, a, h in (("E", 13, 4, 9), ("E", 17, 44, 13), ("E", 15, -40, 11), ("N", 14, 52, 14), ("N", 16, -58, 12), ("B", 13, 20, 8.5), ("B", 17, -34, 12), ("L", 14, 40, 10), ("L", 15, -44, 13), ("W", 14, 14, 11))]
STANDS = [[*I(k, ISLES[k][1] - 2.4, out(k) + a), l] for k, a, l in (("E", 16, [0, 1, 2]), ("N", 128, [3, 4]), ("B", -18, [5, 6]), ("L", -50, [7, 8]), ("W", 14, [9]))]     # where one can see them well
PAIRS_AT = [I("C", 20.4, 62), I("E", 16.6, out("E") + 84), I("B", 15.0, out("B") - 62), I("W", 15.0, out("W") - 72), I("C", 20.4, 243)]
SPEAKERS_AT = {"jagriti": I("N", 15.4, 22), "nimila": I("Q", 4.6, 262), "svara": I("E", 7.2, out("E") + 180), "hamsika": I("B", 5.4, out("B") + 150), "kanaka": I("C", 17.2, 200), "kshana": I("C", 17.0, 18)}
STONES_AT = [I("S", 11.6, 62), I("N", 15.2, -40), I("C", 33.6, 158), I("Q", 5.6, 330)]
STALLS = [I("B", 14.4, out("B") + a) for a in (60, 82, 104, -92, -120)] + [I("C", 17.6, a) for a in (40, 140, 222, 318)]
LAMPS = [I(k, ISLES[k][2] + 3.0, a + s) for k, s, n in (("N", 0, 45), ("E", 10, 45), ("B", 20, 60), ("W", 0, 45), ("L", 10, 60), ("S", 30, 60)) for a in range(0, 360, n)] + [I("C", 15.6, a + 22.5) for a in range(0, 360, 45)] + [I("C", 32, a + 9) for a in range(0, 360, 30)] + [I(h, 4.4, 40 + 90*i) for i, h in enumerate(("h1", "h2", "h3", "h4"))]

road_gap = lambda p: min(to_seg(p, NODES[a], NODES[b]) - w for a, b, w in ROADS)
edge = lambda p: max(r - math.dist(p, c) for c, r, _ in ISLES.values())      # metres to the edge of the isle
turn = ang(HALL, [0, 0]); hall = [on(HALL, x, turn + math.pi/2) for x in (-8, 0, 8)]
keep = [(TREE, 9), (GREAT, 0)] + [(on(GREAT, x, math.pi/2), 4.0) for x in range(-12, 13, 4)] + [(p, 6.2) for p in hall] + [(GATE, 4), (STAGE, 7), (FOUNTAIN, 6)] + [(p, 4.6) for p in PERCHES] + [(p, 3.0) for p in TROUBLES] + [(p, 2.6) for p in POSTS + PAIRS_AT] + [(p[:2], 2.2) for p in STANDS] + [(p, 2.0) for p in STONES_AT + list(SPEAKERS_AT.values())] + [(p, 2.4) for p in STALLS]
free = lambda p, r: road_gap(p) > r and edge(p) > r and all(math.dist(p, q) > r + k for q, k in keep)
LAMPS = [p for p in LAMPS if free(p, 0.4)]; houses = []
for k in ("C", "N", "E", "B", "W", "L", "S"):
    c, r, ring = ISLES[k]
    for rr in ([36.2, 20.4] if k == "C" else [r - 4.0]):
        for i in range(120):
            p = on(c, rr, math.radians(i * 3 + 7))
            kind = rng.choice(["house", "house", "house2"]); w = 3.4 if kind == "house" else 3.0
            if free(p, w) and all(math.dist(p, h[1:3]) > (8.6 if kind == "house" else 7.8) for h in houses): houses.append([kind, *p])
LAMPS = [p for p in LAMPS if all(math.dist(p, h[1:3]) > 4.0 for h in houses)]

K = {"name": "Animishapura", "meaning": "The City That Does Not Blink", "called": "the city of the devas", "place": 6, "size": 220,
 "spawn": I("S", 9.6, 0), "night_from": [0, 20.6], "day_from": [0, -17], "night_at": [0, 10.6], "music": ["vaikuntha", "animisha", "blink"], "amb": "amb_animisha",
 "nodes": NODES, "roads": ROADS, "paving": [[0, 0, 0, 10.4], [*ISLES["E"][0], 0, 8.4], [*ISLES["W"][0], 0, 7.2], [*ISLES["N"][0], 0, 9.4], [*HALL, 0, 8.0]], "tree": TREE, "hall": [*HALL, round(turn, 4)], "gate": GATE, "great": GREAT, "stage": STAGE, "fountain": FOUNTAIN,
 "isles": [[*c, r] for c, r, _ in ISLES.values()], "bridges": BRIDGES, "perches": PERCHES, "buildings": houses, "stalls": STALLS, "lamps": [], "more_lamps": LAMPS, "troubles": TROUBLES,
 "posts": POSTS, "sky_lamps": LANTERNS, "stands": STANDS, "pairs_at": PAIRS_AT,
 "ruler": "jagriti", "sage": "nimila", "sage_is": "her", "festival_name": "The One Blink", "waiting": "Jagriti is waiting before the Gates of the Devas", "speak": "Speak with Jagriti, who keeps the Long Watch", "sage_hint": "Far in the west, where no bridge goes, someone sits with closed eyes. A swan knows the way",
 "sage_ready": "Good evening, {you}. I am afraid that the view is wasted on me. But there is room on this stone for two, and it is a long time since anybody sat here without asking me what I am waiting for.",
 "sage_after": ["Is it morning? Do not tell me. I like to guess.", "The watch asked me whether anyone had gone by. A traveller, I said. They wrote it down. They write everything down."],
 "stones": [
  {"at": STONES_AT[0], "title": "The City That Does Not Blink", "text": "When the first lamp was lit, someone had to look after it. So the devas learned not to close their eyes. A blink is very short. But it is long enough for a lamp to go out."},
  {"at": STONES_AT[1], "title": "Why There Are No Doors", "text": "The Gates of the Devas have no doors. It was discussed for nine hundred years. A door, we found, keeps out only those who knock."},
  {"at": STONES_AT[2], "title": "What We Are Looking Out For", "text": "For enemies, say the young ones. For him, say the old ones. No one has ever closed an eye here, so as not to miss him. No one has seen him yet. It is thought that he will be very bright."},
  {"at": STONES_AT[3], "title": "The Blink", "text": "Once, all of us blinked. When we looked again the lamps were out, and each of us believed to have been the only one. Then somebody stood where Vira had stood. Somebody lit Usha's lamp, from farther off than one can see. Somebody held up a mirror to the voice at the gate. Now we close our eyes once a year, and we do it on purpose, and together.", "blank": "There is a stone here with nothing on it. Whoever set it up is still thinking.", "need": 3}],
 "speakers": [
  {"id": "jagriti", "name": "Jagriti, who keeps the Long Watch", "at": SPEAKERS_AT["jagriti"], "lines": [
   ["You came up by the small stair, traveller? Then it is still there. Good. Write that down, somebody. ...There is nobody. I will write it down.", "I have kept this watch since there was something to watch over. I blinked. I have told no one. Now I have told you."],
   ["Vira is back at the gate. I passed there four times tonight, and each time I pretended to be looking at something else. Vira was standing so straight.", "I have an entry in the book for that hour. It says: everyone ran. I am going to add my own name to it."],
   ["Usha's lamps are burning. From here one can count them. I have counted them eleven times. It is not mistrust. It is only so nice to do.", "But something still walks about with our faces. Yesterday I greeted myself upon the bridge. I was rather short with me."],
   ["All three have told me what they did, and all three thought that they were the only one. It seems to be the most common thing in heaven.", "If those who helped us come by again, {you}: there are posts where no one dares to stand, and lamps that no hand can reach, and a few people of whom there are two."],
   ["I slept. An hour, on a chair. I had always thought of it as a kind of falling. It is a kind of being carried.", "We look and look for him, you know. If you should meet him on the road, down there: tell him that we have left the gate open. Tell him that it has no door."]]},
  {"id": "nimila", "name": "Nimila, whose eyes are closed", "at": SPEAKERS_AT["nimila"], "lines": [
   ["Mind the step. There is none, but people here do so like to be warned."],
   ["Three swans went over this morning, and one was humming. They have begun again, then."],
   ["They think that I am asleep. The children put flowers on me, to see if I notice. I have never been so well dressed."],
   ["They stare into the dark to keep it away. It makes the eyes very tired, and the dark very important."],
   ["All of them at once! I heard it. Ten thousand pairs of eyelids. It sounded like one single wing."]]},
  {"id": "svara", "model": "gn_f", "name": "Svara, who sings first", "at": SPEAKERS_AT["svara"], "lines": [
   ["We are not singing. We are humming, so that the silence should not get ideas."],
   ["There was a sound from the gate. As when somebody hits a mountain, and the mountain is not offended. I have it in the drums now."],
   ["He let the string go so slowly! I have asked everyone for that note. No one can sing it. One has to stop wanting it first."],
   ["Sit down, {you}. We start again from the beginning whenever anyone comes late. That is why no one has ever heard the end."],
   ["Somebody yawned in the second row. In heaven! We are writing a song about it."]]},
  {"id": "hamsika", "model": "dv_f", "name": "Hamsika, who combs the swans", "at": SPEAKERS_AT["hamsika"], "lines": [
   ["They have put their heads under their wings, and will not come out. I tell them that it is only dark. They say: exactly."],
   ["She lifted her head this morning, looked at the gate, and asked for her breakfast. You may ride, if you do not mind that she is still a little cross. Tell her where by leaning."],
   ["Hold on when she turns. She does not like to be told that she is high up. She thinks that the rest is low down."],
   ["There is one place in the west where the bridges do not go. She flies there by herself, on her free evenings. I do not know whom she visits."],
   ["During the Blink they all opened their eyes. Somebody has to, they said."]]},
  {"id": "kanaka", "model": "dv_m", "name": "Kanaka, who mends lamps", "at": SPEAKERS_AT["kanaka"], "lines": [
   ["This one is only out of oil. This one is out of courage. The second kind takes longer."],
   ["Usha brings me the glass, and I bring her the bad jokes. We have not much oil. So we manage with that."],
   ["Look up there! And I had said that it could not be done. It is very pleasant to be wrong so brightly."],
   ["The outermost ones still hang dark, out over the edge, where no ladder goes. An archer could do it. But not one who is in a hurry: a hasty arrow only rings the glass. Draw it all the way."],
   ["I put out eleven hundred lamps last night, with my own fingers, and I was not afraid. Then I lit them again. My fingers are quite black. I may not wash them."]]},
  {"id": "kshana", "name": "Kshana, who is four hundred years old, and small", "at": SPEAKERS_AT["kshana"], "lines": [
   ["I am not frightened. I am only holding on to this lamp so that it does not fall."],
   ["Vira showed me how to stand. You put your feet in, and then you do not go away. That is all of it!"],
   ["Do you want to have a staring contest? You will lose. Everybody loses. I have been in one since before the moon."],
   ["Usha says I may light the lowest one. It is the most important. All the others are standing on it."],
   ["I closed them, and it was still there when I opened them. Everything! Even you!"]]}],
 "saved": [
  {"id": "vira", "model": "viradeva", "form": "vajrakaya", "name": "Vira", "lines": ["I stand here, where I ran from. The first night I was so ashamed that I looked at my feet. That is how I found out that somebody had been standing here before me.", "There are four more posts, at the outer edge. No one will take them. The whispering has stayed there. One cannot hit it. One can only look at it. He would know how."],
   "after": "All the posts are taken. When someone is new I tell them: it will come from behind, and it will know your name. Turn round. It has nothing else."},
  {"id": "usha", "form": "indrachapa", "name": "Usha", "lines": ["A thousand and one, and I have dropped only two of them since. One was on purpose, to see if I still minded.", "But the ten farthest are still out. They hang over nothing at all, and swing. My ladder is long. It is not that long. Do you know where he is, the one with the bow?"],
   "after": "Now one can see us from the Earth. I asked a swan. She says that down there they make wishes on us. So I polish them."},
  {"id": "dvara", "form": "darpanatma", "name": "Dvara", "lines": ["I open for everyone, and I ask everyone the one question. A little girl told me: when no one is looking I am a horse. I let her in at once.", "But there are still five here of whom there are two. I have looked and looked. The faces are perfect. Only a mirror could say which is which. Or somebody who listens to how they wait."],
   "after": "It was so simple. The one who was in a hurry was never the real one. I have thought about it ever since. I walk much more slowly now."}],
 "deeds": [
  {"id": "posts", "title": "The Empty Posts", "form": "vajrakaya", "battle": 1, "total": 4, "places": "posts", "prompt": "Stand in the footprints, and look at whatever comes", "done": "There is someone at every post, and nothing whispers there"},
  {"id": "lanterns", "title": "The Lamps No Hand Can Reach", "form": "indrachapa", "battle": 2, "total": 10, "places": "sky_lamps", "prompt": "", "done": "All the lamps of heaven are burning, and one more"},
  {"id": "faces", "title": "Whose Face Is This?", "form": "darpanatma", "battle": 3, "total": 5, "places": "pairs_at", "prompt": "", "done": "There is only one of everybody, and that is enough"}],
 "whispers": [["You ran.", "Yes. And here I stand."], ["Everyone knows.", "Then no one need whisper."], ["You were never brave.", "No. I was afraid, and I stayed."], ["You would run again.", "Perhaps. Not today."], ["They only pretend to have forgotten.", "How kind of them."], ["They should have sent somebody better.", "They did not. They sent me."], ["Look at your hands. They shake.", "They are holding on."], ["No one would miss you.", "I am not here to be missed."], ["What are you even for?", "For this."]],
 "pairs": [
  {"model": "wt_f", "name": "Ira, of the watch", "true": "I am Ira. But take your time. In your place I should want to be sure, too.", "false": "I am Ira! That one is false! Quickly, before she gets away!", "thanks": "Thank you. I had begun to look at my own hands, and wonder."},
  {"model": "gn_m", "name": "Talin, who plays the flute", "true": "It is not a bad face, is it? I do not mind lending it for a while. Look as long as you like.", "false": "Why do you hesitate? Everyone else saw at once who I am. I was told that you were wise.", "thanks": "He played quite well, you know. Only much too fast."},
  {"model": "dv_f", "name": "Sumana, who weaves clouds", "true": "They have even got the scar right. I fell off a cloud. Ask us both if it hurt, and see who laughs.", "false": "I have the scar, look, here! What more do you want? There is no time for questions.", "thanks": "I shall weave you something. It will take a year. You are not in a hurry, I noticed that."},
  {"model": "dv_m", "name": "Ritu, who counts the seasons", "true": "If you cannot tell, let us both go in, and give the other one something warm. They look as cold as I feel.", "false": "If you cannot tell, then punish us both! Go on! What are you waiting for?", "thanks": "Poor thing. It never once asked for anything. It only demanded."},
  {"model": "kshana", "name": "Anu, who is small", "true": "I am Anu. The other one can be Anu too, until you know. We could take turns.", "false": "Give me your hand. Come. Come now. Everybody is waiting for you already.", "thanks": "Oh. I had just begun to like having somebody my size."}],
 "chatter": [
  ["Did you see that? No? Nor did I. I was looking the whole time.", "Do not say the word blink.", "I lit a lamp and it apologised."],
  ["Somebody is standing at the gate!", "It is all right to have run. It was in the book this morning. Page one.", "He was struck by all of it, and he looked at each one as if it were a guest."],
  ["Look up! No, farther up.", "One arrow, and he took his time.", "I greeted my sister, and then I met my sister."],
  ["A traveller! What is it like, to sleep? Does one feel it?", "We are looking out for him. He will be very bright, they say. Mind, {you}, you are standing in my view.", "Swans to the left, please.", "Who are you when no one is looking? I am still working on my answer.", "It is a very old city. That bridge is new. It is only nine thousand.", "Is it true that down there everything is on the ground?", "I have been awake since the beginning. May I say something? I am a little tired.", "You have dust on your feet! Real dust! May I look at it?"],
  ["Now? Is it now? Tell me when.", "I am going to do it. I am really going to do it.", "Hold my hand. No, not that I need it.", "And if everything is gone? Then we shall light it again. We know how."]],
 "arrival": [["Animishapura, the City That Does Not Blink. Ten thousand pairs of eyes look out from here, and have not closed since the first lamp was lit.", 8.0], ["They are looking out for him. He came up by the small stair, with a bag on his shoulder, and wiped his feet.", 6.5]],
 "festival": [["Jagriti", "We were so proud of never closing our eyes. Then we found out what it was. We did not trust anyone.", 7.0], ["Jagriti", "So tonight, once, for the length of a breath. All of us together. Put out the lamps. And... now.", 6.5], ["", "It was completely dark in heaven, and nothing happened to anyone.", 5.0], ["Jagriti", "Look. It is all still here. Somebody was awake.", 6.0]]}

for what, l, least, rim in (("trouble", TROUBLES, -9, 2), ("post", POSTS, 1.2, 1.6), ("pair", PAIRS_AT, 1.4, 2), ("stone", STONES_AT, 0.8, 1), ("speaker", list(SPEAKERS_AT.values()), -0.5, 1), ("perch", PERCHES, -9, 3.6), ("stall", STALLS, 1.0, 1.6)):
    for p in l:
        if road_gap(p) < least or edge(p) < rim: print("  check %s %s: street %.1f edge %.1f" % (what, p, road_gap(p), edge(p)))
allp = [("stand", p[:2], 1.2) for p in STANDS] + [("post", p, 1.3) for p in POSTS] + [("pair", p, 1.6) for p in PAIRS_AT] + [("stone", p, .9) for p in STONES_AT] + [("speaker " + n, p, .5) for n, p in SPEAKERS_AT.items()] + [("perch", p, 3.6) for p in PERCHES] + [("stall", p, 1.6) for p in STALLS] + [("trouble", p, 1.8) for p in TROUBLES] + [("hall", p, 5) for p in hall] + [("great", on(GREAT, x, math.pi/2), 2.6) for x in (-8, 8)]
for i, (n, p, r) in enumerate(allp):
    for m, q, s in allp[i+1:]:
        if n != m and math.dist(p, q) < r + s + 0.8: print("  close: %s %s and %s %s %.1f" % (n, p, m, q, math.dist(p, q)))
def dump(o):
    return "{\n" + ",\n".join(" " + json.dumps(k) + ": " + ("[\n  " + ",\n  ".join(json.dumps(x, ensure_ascii=False) for x in v) + "\n ]" if isinstance(v, list) and v and isinstance(v[0], (dict, list)) else json.dumps(v, ensure_ascii=False)) for k, v in o.items()) + "\n}\n"
open(f"{R}/heaven.json", "w").write(dump(K))
print(collections.Counter(h[0] for h in houses), len(LAMPS), "lamps", len(NODES), "nodes", [round(b[3]*2, 1) for b in BRIDGES])
