#!/usr/bin/env python3
"""Writes data/story.json (the creation, the eight teachings, the uncounted form) and data/people.json.
The teachings are retold in this game's own words; each names the verse it follows."""
import json, os
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data')

def L(i, who, text, at=0.4): return {"id": i, "speaker": who, "text": text, "at": at}
def fx(t, **k): return {"type": t, "at": k.pop("at", 0), **k}
def cam(a, b, la, lb, f=(42, 38), **k): return {"from": a, "to": b, "look_from": la, "look_to": lb, "fov": list(f), **k}
P = "purushottama"

VOID = {"sky": {"top": "#000004", "mid": "#010108", "horizon": "#02020c", "below": "#000004", "sun": "#ffe0a0", "cloud": "#060614", "cloud_dark": "#010106", "sun_dir": [0, 0.1, -1], "sun_size": 0, "glow": 0.0, "rays": 0, "stars": 0, "clouds": 0},
        "sun": {"dir": [0.4, 0.7, 0.6], "color": "#ffdca0", "energy": 0.35, "shadow": False}, "fill": {"dir": [-0.4, 0.4, -1], "color": "#ffc070", "energy": 1.1}, "ambient": "#3a3860", "ambient_energy": 0.25, "glow": 1.0}
STARS = json.loads(json.dumps(VOID)); STARS["sky"].update(top="#03051c", mid="#141040", horizon="#3a2060", below="#0a0824", stars=1.0, clouds=0.25, cloud="#4a3078", cloud_dark="#100c30")
FIRE = json.loads(json.dumps(VOID)); FIRE["sky"].update(top="#1a0408", mid="#7a1c08", horizon="#ff9a30", below="#5a1404", sun="#fff0b0", cloud="#ff8a30", cloud_dark="#3a0a08", sun_size=0.12, glow=1.0, rays=0.9, clouds=0.8, stars=0.3)
SEA = {"sky": {"top": "#101c3c", "mid": "#30506e", "horizon": "#a8c0c8", "below": "#28404c", "sun": "#fff0d0", "cloud": "#a8b8c8", "cloud_dark": "#2a3850", "sun_dir": [0, 0.12, -1], "sun_size": 0.03, "glow": 0.5, "rays": 0.5, "stars": 0.1, "clouds": 0.9},
       "sun": {"dir": [0.2, 0.5, -0.8], "color": "#dcecff", "energy": 1.4, "shadow": False}, "fill": {"dir": [0, 0.5, 1], "color": "#80a0d0", "energy": 0.6}, "ambient": "#7890a8", "ambient_energy": 0.6, "glow": 0.7, "fog": {"color": "#8098a8", "density": 0.004},
       "water": {"at": [0, 0, 0], "deep": "#0c3448", "low": "#90b0b8", "high": "#305070", "sun": "#ffffff", "foam": "#e0f0f0", "wave": 0.9, "glitter": 1.0, "ripple": 1.2}}
base = json.load(open(f'{R}/cutscenes.json'))["sets"]
VILLAGE = json.loads(json.dumps(base["earth_green"])); VILLAGE["props"] = [p for p in VILLAGE["props"] if p.get("model") != "earth_heart"]; VILLAGE.pop("lights", None)
DUSK = json.loads(json.dumps(VILLAGE)); DUSK["sky"].update(top="#1c1c34", mid="#5a3048", horizon="#d8663a", below="#3a2430", sun="#ff8a50", cloud="#a05050", cloud_dark="#241c30", clouds=0.8, rays=0.1)
DUSK["sun"].update(color="#ff8850", energy=1.1); DUSK["ambient"] = "#605878"; DUSK["ambient_energy"] = 0.5; DUSK["saturation"] = 0.85; DUSK["fog"] = {"color": "#6a3c44", "density": 0.012}
NIGHT = json.loads(json.dumps(DUSK)); NIGHT["sky"].update(top="#05060f", mid="#14142a", horizon="#3a2a48", below="#0c0c18", sun="#806090", cloud="#2a2440", cloud_dark="#08080f", stars=0.0); NIGHT["sun"].update(color="#8090d0", energy=0.7); NIGHT["fill"] = {"dir": [0.4, 0.6, 1], "color": "#6070b0", "energy": 0.5}; NIGHT["ambient"] = "#404868"; NIGHT["fog"] = {"color": "#1c1a30", "density": 0.02}; NIGHT["saturation"] = 0.65
MOON = {"sky": {"top": "#060a2a", "mid": "#28205e", "horizon": "#a0609a", "below": "#1c1844", "sun": "#f0f4ff", "cloud": "#b088c8", "cloud_dark": "#201c4c", "sun_dir": [0.0, 0.26, -1], "sun_size": 0.085, "glow": 0.7, "rays": 0.35, "stars": 1.0, "clouds": 0.4},
        "sun": {"dir": [-0.55, 0.55, 0.75], "color": "#ffe6d8", "energy": 1.6}, "fill": {"dir": [0.5, 0.5, -0.9], "color": "#a0b4ff", "energy": 1.7}, "ambient": "#9080b8", "ambient_energy": 0.55, "glow": 0.95,
        "water": {"at": [0, -0.12, 0], "deep": "#141c58", "low": "#b070a8", "high": "#241e5c", "sun": "#f4f0ff", "foam": "#e8d8f0", "wave": 0.05, "glitter": 1.0, "ripple": 0.6},
        "floors": [{"at": [0, 0, 0], "radius": 3.4, "a": "#e8c0d0", "b": "#c890b8", "inlay": "#ffe0a8", "glow": 0.7, "rough": 0.2}],
        "props": [{"model": "ea_flower", "count": 90, "ring": [2.7, 3.3], "scale": [0.8, 1.6], "seed": 4}]}
sets = {"void": VOID, "void_stars": STARS, "first_fire": FIRE, "first_sea": SEA, "village_morning": VILLAGE, "village_dusk": DUSK, "village_night": NIGHT, "moon_lake": MOON}

def person(m, at, yaw, clip="idle", **k):
    return {"model": m, "at": at, "yaw": yaw, "clip": clip, "snap": True, "rim": 0.3, "scale": 0.68 if m == "kanu" else 1.0, "offset": round((len(m) * 7 + at[0]) % 3, 2), **k}

creation = {"shots": [
 {"set": "void", "music": "vaikuntha", "dur": 10, "fade_in": 2.5, "cam": cam([0, 1.5, 9], [0, 1.5, 7.5], [0, 1.6, 0], [0, 1.6, 0]),
  "lines": [L("cr_01", "narrator", "Before the first morning there was no earth, and no sky above it. There was not even nothing.", 1.6), L("cr_02", "narrator", "No death, and so nothing deathless. No sign to tell the night from the day.")],
  "fx": [fx("halo", at=5, pos=[0, 1.6, -3], size=1.0, amount=0.35, rise=4, color="#ffcf8a")]},
 {"set": "void", "dur": 9, "cam": cam([0, 1.6, 7.5], [0, 1.7, 5.2], [0, 1.6, 0], [0, 1.6, 0]),
  "actors": [{"model": P, "at": [0, 0, 0], "yaw": 0, "clip": "bless", "rim": 0.75, "rim_color": "#ffc870", "solid": 0.1, "speed": 0.5}],
  "lines": [L("cr_03", "narrator", "Only the One was there, breathing without breath.", 0.8), L("cr_04", "narrator", "And in the One a wish stirred, the first seed of the mind: may I be many.")],
  "fx": [fx("halo", pos=[0, 1.7, -0.9], size=5, amount=0.8, rise=4, color="#ffcf8a"), fx("motes", at=2, count=160, area=[10, 6, 8], color="#ffd890", rise=4), fx("gather", at="end-3.2", dur=3.2, pos=[0, 1.6, 0], area=[9, 6, 9], count=300), fx("flash", at="end-0.2", dur=1.2, amount=1.0), fx("sfx", at="end-1.4", name="awaken")]},
 {"set": "void_stars", "dur": 7, "cam": cam([0, 2, 0], [0, 4, -6], [0, 5, -20], [2, 14, -20], (62, 52)),
  "lines": [L("cr_05", "narrator", "From that One came space, wide enough for everything. And from space, the wind.", 0.9)],
  "fx": [fx("burst", dur=4, pos=[0, 5, -14], area=[26, 14, 20], count=420, size=0.16, color2="#90a0ff"), fx("motes", at=1, count=300, area=[50, 26, 40], pos=[0, 2, -22], size=0.11, speed=2.4, color="#c0d0ff", color2="#ffe0b0"), fx("sfx", at=0.6, name="amb_wind", db=-2)]},
 {"set": "first_fire", "dur": 5, "cam": cam([0, 2, 0], [0, 3, -5], [0, 5, -20], [0, 5, -20], (56, 48)),
  "lines": [L("cr_06", "narrator", "From the wind, fire.", 0.5)],
  "fx": [fx("flash", dur=0.8, amount=0.8, color="#ffb050"), fx("motes", count=360, area=[40, 20, 30], pos=[0, 0, -18], size=0.16, speed=3.0, color="#ffb040", color2="#ff5a20"), fx("sfx", at=0, name="pow_aura", db=-3), fx("shake", dur=3, amount=0.06)]},
 {"set": "first_sea", "dur": 5.6, "cam": cam([0, 5, 8], [0, 2.4, 2], [0, 2, -20], [0, 3, -20], (54, 50)),
  "lines": [L("cr_07", "narrator", "From the fire, water.", 0.6)],
  "fx": [fx("rain", count=420, area=[34, 16, 30], pos=[0, 0, -12], color="#d8ecff"), fx("sfx", name="amb_shore", db=0), fx("sfx", at=0.3, name="thunder", db=-6), fx("flash", at=0.3, dur=0.5, amount=0.4, color="#d8e4ff")]},
 {"set": "village_morning", "dur": 9.5, "cam": cam([0, 9, 24], [0, 2.2, 13], [0, 2, -14], [0, 1.6, -8], (56, 46)),
  "lines": [L("cr_08", "narrator", "From the water, earth. From the earth, green things. From green things, food.", 0.6), L("cr_09", "narrator", "And from food, warm and wondering, people.")],
  "actors": [person("raghu", [-3.2, 0, 1.0], 30), person("meera", [0.6, 0, 0.6], -15), person("amma", [2.3, 0, 1.2], -30), person("kanu", [-0.9, 0, 2.0], 10), person("devan", [4.2, 0, 0.2], -30)],
  "fx": [fx("petals", at=1, count=90, area=[24, 9, 18], color="#fff0b8", color2="#ffd0e0", rise=2), fx("sfx", name="amb_forest", db=-4)]},
 {"set": "village_morning", "dur": 11, "cam": cam([-3.4, 1.4, 5.6], [2.4, 1.5, 5.2], [-1.6, 1.15, 0.8], [1.4, 1.25, 0.8], (40, 40), ease="inout"),
  "lines": [L("cr_10", "narrator", "They gave names to one another. Meera. Raghu. Old Amma. Devan, and little Kanu, who never stood still.", 0.5), L("cr_11", "narrator", "They shared one fire. And in each other's eyes they half remembered the One in whom they began.")],
  "actors": [person("raghu", [-3.0, 0, 0.7], 55), person("kanu", [-1.7, 0, 1.6], 160, "run", speed=0.8, to=[-0.4, 0, 0.2], move=[1, 4.5], clips=[[4.4, "idle"]]), person("meera", [0.4, 0, 0.6], -10, "idle"), person("amma", [1.7, 0, 0.9], -20, "bless"), person("devan", [3.0, 0, 0.3], -45)],
  "fx": [fx("motes", count=70, area=[14, 5, 10], color="#fff0b0")]},
 {"set": "village_dusk", "dur": 9.5, "cam": cam([-2.2, 1.5, 6.4], [-1.4, 1.35, 5.4], [0.2, 1.5, 0], [0.4, 1.7, -1.5], (42, 46)),
  "lines": [L("cr_12", "narrator", "Then came a hungry year. And someone, afraid, said a new word: mine.", 0.6), L("cr_13", "narrator", "Where the word fell, a shadow stood up.")],
  "actors": [person("devan", [-1.3, 0, 1.0], 60), person("raghu", [1.2, 0, 1.0], -60), {"model": "asura_brute", "at": [0.3, -3.2, -3.4], "to": [0.3, 0, -3.4], "move": [5.6, 9], "yaw": 0, "clip": "idle", "rim": 0.6, "rim_color": "#a060ff"}],
  "fx": [fx("smoke", at="L2-0.4", count=50, area=[7, 3, 4], pos=[0.3, 0, -3], size=1.4, color="#1a1024", color2="#38204a", rise=1.5), fx("sfx", at="L2+0.6", name="boss_roar", db=-8), fx("shake", at="L2+0.6", dur=2, amount=0.05)]},
 {"set": "village_night", "dur": 11, "cam": cam([3.6, 1.0, 6.0], [1.4, 0.95, 4.4], [0, 0.8, 0], [-0.1, 0.8, 0], (44, 36)),
  "lines": [L("cr_14", "narrator", "The asuras were born of that fear, and they fed on it. They took the harvest, then the rivers, then the songs.", 0.5), L("cr_15", "meera", "My child is cold. Is anyone there? Is anyone at all still there?")],
  "actors": [person("meera", [0, 0, 0.6], 25, "sorrow"), person("amma", [-1.7, 0, -0.4], 40, "sorrow"), person("raghu", [1.7, 0, -1.0], -10, "sorrow"), {"models": ["asura_grunt", "asura_runner"], "crowd": {"count": 7, "area": [-9, -13, 9, -8], "face": [0, 0], "seed": 4, "gap": 2.2}, "clip": "idle", "rim": 0.4, "rim_color": "#8050d0", "snap": True}],
  "fx": [fx("smoke", count=44, area=[20, 3, 8], pos=[0, 0, -8], size=1.7, amount=0.8, color="#0c0a14", color2="#241c38"), fx("light", pos=[0.3, 1.6, 2.6], color="#90a0ff", energy=1.6, range=6)]},
 {"set": "void_stars", "dur": 6, "fade_out": 1.2, "fade_out_color": "#fff4dc", "cam": cam([0, 1.75, 2.6], [0, 1.78, 1.7], [0, 1.72, 0], [0, 1.72, 0], (36, 32)),
  "lines": [L("cr_16", "narrator", "And the One, who had never once looked away, opened his eyes.", 0.5)],
  "actors": [{"model": P, "at": [0, 0, 0], "yaw": 0, "clip": "idle", "rim": 0.7, "rim_color": "#ffd080"}],
  "fx": [fx("halo", at=1, pos=[0, 1.7, -0.9], size=4.6, amount=0.9, rise=3.5), fx("light", at=1, pos=[0, 1.8, 1.8], energy=4, range=6, rise=3), fx("motes", count=90, area=[6, 4, 5])]},
]}

grace = {"shots": [
 {"set": "earth_shore", "music": "earth", "dur": 9, "fade_in": 0.5, "cam": cam([3.4, 1.1, 6.4], [2.2, 1.2, 5.0], [0, 1.1, 0], [0, 1.0, 0.4], (42, 36)),
  "lines": [L("gr_01", "narrator", "The battle was won. But the last of the asuras did not flee and did not fight. They only shook, and hid their faces.", 0.5)],
  "actors": [{"model": "asura_runner", "at": [0, 0, 1.2], "yaw": 40, "clip": "idle", "speed": 0.4, "rim": 0.4, "rim_color": "#80a0ff", "snap": True}, {"model": "asura_grunt", "at": [-2, 0, 0], "yaw": 70, "clip": "idle", "speed": 0.4, "snap": True}, {"model": "asura_grunt", "at": [1.6, 0, -0.8], "yaw": 0, "clip": "idle", "speed": 0.4, "snap": True}],
  "fx": [fx("smoke", count=20, area=[8, 1.4, 5], size=1.1, amount=0.5, color="#1a1424", color2="#302440")]},
 {"set": "earth_shore", "dur": 7, "cam": cam([-1.4, 1.2, 4.6], [-0.8, 1.6, 3.4], [0, 1.6, 0], [0, 1.65, 0], (40, 36)),
  "lines": [L("gr_02", P, "No weapon reaches this. What is afraid must be shown something it would rather be.", 0.6)],
  "actors": [{"model": P, "at": [0, 0, 0], "yaw": -15, "clip": "bless", "rim": 0.5, "snap": True}],
  "fx": [fx("glow", at="end-2.4", dur=2.4, actor=P, **{"from": 0, "to": 1}), fx("gather", at="end-3.0", dur=3.0, pos=[0, 1.3, 0], area=[7, 5, 7], count=300, color="#ffb0d0", color2="#fff0f8"), fx("flash", at="end-0.25", dur=1.0, amount=1.0, color="#ffeaf4"), fx("sfx", at="end-2.6", name="awaken")]},
 {"set": "moon_lake", "music": "awakening", "dur": 8, "cam": {"orbit": {"center": [0, 0, 0], "radius": [4.6, 6.4], "deg": [-48, -4], "height": [0.5, 1.5]}, "look_from": [0, 1.0, 0], "look_to": [0, 1.45, 0], "fov": [40, 38], "ease": "out"},
  "lines": [L("gr_03", "narrator", "The moon came down to the water to see. Even the tide forgot to turn.", 0.9)],
  "actors": [{"model": "lavanyamayi", "at": [0, 0, 0], "yaw": 0, "clip": "bless", "rim": 0.45, "rim_color": "#ffd0e8", "glow_color": "#fff0f6", "solid": 1}],
  "fx": [fx("glow", at=0.3, dur=2.4, ease="out", **{"from": 1, "to": 0}), fx("burst", dur=3, pos=[0, 1.2, 0], area=[8, 5, 8], count=320, color="#ffb0d0", color2="#ffe8c0", size=0.11), fx("petals", count=150, area=[14, 9, 12], color="#ff9ac0", color2="#fff0f6"), fx("motes", count=140, area=[14, 6, 12], color="#ffe0f0", color2="#c8d8ff"), fx("sfx", name="form_change", db=-4)]},
 {"set": "moon_lake", "dur": 8, "cam": cam([1.1, 1.65, 2.9], [0.55, 1.72, 2.15], [0.3, 1.66, 0], [0.26, 1.70, 0], (34, 30)),
  "title": {"text": "Lavanyamayi", "sub": "She Who Is Made of Grace", "note": "THE FORM NO ONE COUNTED", "at": 1.0, "dur": 6.2, "place": "right"},
  "lines": [L("awaken_lavanyamayi", "lavanyamayi", "Look at me, and remember what you were before you were afraid.", 1.2)],
  "actors": [{"model": "lavanyamayi", "at": [0, 0, 0], "yaw": 14, "clip": "idle", "rim": 0.45, "rim_color": "#ffd0e8"}],
  "fx": [fx("petals", count=70, area=[8, 6, 7], color="#ff9ac0", color2="#fff0f6"), fx("motes", count=90, area=[8, 5, 7], color="#ffe0f0")]},
 {"set": "moon_lake", "dur": 9.5, "fade_out": 0.8, "fade_out_color": "#fff0f6", "cam": cam([-5.2, 1.6, 7.4], [-3.6, 2.4, 7.8], [0, 1.1, 0.8], [0, 1.8, 0], (46, 44)),
  "lines": [L("gr_04", "narrator", "They looked. One by one they laid their anger down, for it had grown too heavy to hold beside her.", 0.6)],
  "actors": [{"model": "lavanyamayi", "at": [0, 0, -0.6], "yaw": -8, "clip": "bless", "rim": 0.45, "rim_color": "#ffd0e8"}] + [{"model": m, "name": f"soul{i}", "at": [x, 0, z], "yaw": y, "clip": "idle", "speed": 0.5, "glow_color": "#fff0e0", "rim": 0.3} for i, (m, x, z, y) in enumerate([("asura_grunt", -1.9, 1.5, 135), ("asura_runner", 0.4, 2.4, 190), ("asura_grunt", 2.1, 1.1, 230)])],
  "fx": [fx("glow", at=3.4 + i, dur=2.0, actor=f"soul{i}", **{"from": 0, "to": 1}) for i in range(3)] + [fx("hide", at=5.4 + i, actor=f"soul{i}") for i in range(3)] + [fx("souls", at=4.4, dur=5, pos=[0, 0, 1.4], area=[3.4, 5, 2.4], count=300, color="#ffe0c0", color2="#ffd0e8", size=0.1), fx("petals", count=100, area=[14, 8, 12], color="#ff9ac0", color2="#fff0f6"), fx("sfx", at=5.2, name="heal", db=-6)]},
]}

# stage, set, asker model, kneels?, title, source, question, answers (three), who listens
T = [
 (1, "earth_forest", "meera", 1, "What Fire Cannot Burn", "after the Bhagavad Gita 2.22 to 2.25",
  "My house is ash. Everything I love can burn. Is there anything that cannot?",
  ["A worn cloth is put away, and a new one taken up. So it is with bodies.", "But the one who wears them no blade can cut, no fire burn, no water drown, no wind wither.", "Grieve, Meera. Love grieves. Only do not think that what you loved was ever the ash."], ["amma", "kanu"]),
 (2, "earth_shore", "devan", 0, "The Sea That Does Not Spill", "after the Bhagavad Gita 2.14 and 2.70",
  "One year the sea fills my net. The next, it takes my brother. How does a man live between the two?",
  ["Heat and cold, gladness and sorrow: they come, they go, they do not stay. Meet them standing.", "Every river runs into the sea, and still the sea is not shaken from its shore.", "Let joy come in, and let pain come in. Be the one who is wide enough for both."], ["raghu", "meera"]),
 (3, "earth_fields", "raghu", 1, "The Ploughing Is Yours", "after the Bhagavad Gita 2.47 and 2.48",
  "I ploughed. I sowed. I watched the sky. Nothing grew. Why should I plough again?",
  ["The work is yours, Raghu. What comes of it never was.", "So do not work only for the harvest. And do not, from fear of losing it, lay down the plough.", "Give the whole of your heart to the furrow, and give the harvest to me. You will find the plough is lighter."], ["devan", "amma"]),
 (4, "earth_mountain", "amma", 0, "What the Hungry One Wanted", "after the Isha Upanishad 1",
  "He swallowed forests and rivers, and he was still starving. Child, what would have filled him?",
  ["Nothing he could close his hand on.", "All of this, whatever moves in this moving world, is wrapped in the One. It cannot be owned. It can only be loved.", "Let go, and it is all yours to enjoy. Clutch it, and you will starve at the feast."], ["raghu", "kanu"]),
 (5, "svarga_garden", "deva", 0, "No One Is Hateful to Me", "after the Bhagavad Gita 9.29 and the Isha Upanishad 6",
  "Lord, we sang to you, and the asuras cursed you. Yet you set them free as gently as you healed us. Do you not love us more?",
  ["I am the same in every being. None is hateful to me, and none is my favourite.", "The sun does not ask whose window it is.", "See yourself in all that lives, and all that lives in yourself. After that, whom could you hate?"], ["deva"]),
 (6, "svarga_gates", "deva", 1, "The Gate Within", "after the Bhagavad Gita 6.5 and 6.6",
  "Ten thousand years I guarded this gate, and still fear walked in. Who was the enemy I did not see?",
  ["It did not come by the gate. It was already inside, speaking in your own voice.", "The mind that is mastered is the best of friends. The same mind, unmastered, fights you like a foe.", "So lift yourself by yourself. Do not let yourself sink. Stand up, keeper. That was the first gate, and you have just opened it."], ["deva"]),
 (7, "svarga_bridge", "kanu", 0, "The Question the Boy Asked", "after the Katha Upanishad 1.1.20, 1.2.18 to 20 and 1.3.14",
  "When someone dies, some people say they still are. Some say they are not. Nobody will tell me. Which is it?",
  ["You have asked the best question there is, and it takes a brave heart to want the answer.", "The one who knows, inside you, was never born and does not die. Smaller than the smallest, greater than the greatest, it rests in the heart of every creature.", "The way to it is narrow as a razor's edge. So wake up, little one. Get up. Find those who know, and learn."], ["deva"]),
 (8, "svarga_bright", "deva_king", 0, "Salt in the Water", "after the Chandogya Upanishad 6.13 and the Brihadaranyaka Upanishad 1.3.28",
  "When the darkness left Tamoraja, I looked in his face, and it was yours. Then who was he? And who am I?",
  ["Stir salt into water, and look for it. You will not see it. Yet taste from the top, the middle, the bottom: salt.", "So it is with what is real. It is hidden in all of this, and all of this has it for its self. And that is what you are.", "Then pray as the first people prayed. From the unreal, lead me to the real. From darkness, lead me to light. From death, lead me to what does not die."], ["deva", "bhumi"]),
]
teach, index = {}, []
slope = lambda c: {**c, **{k: [c[k][0], round(c[k][1] + 1.85, 2), c[k][2]] for k in ("from", "to", "look_from", "look_to")}}      # the shore stands higher here
OFF = {"earth_mountain": [0, 0, 0], "earth_shore": [0, 0, 1]}
for n, st, who, kneel, title, src, q, ans, others in T:
    ox, _, oz = OFF.get(st, [0, 0, 0]); z = 4.4 + oz
    at = lambda x, y, zz: [round(x + ox, 2), y, round(zz + z, 2)]
    small = who == "kanu"; eye = 0.85 if kneel else (1.0 if small else 1.5)
    asker = {"model": who, "at": at(-1.0, 0, 0.2), "yaw": 62, "clip": ("sorrow" if who != "deva" else "idle") if kneel else ("bless" if who in ("deva", "amma") else "idle"), "sit": 0, "snap": True, "rim": 0.35, "scale": 0.68 if small else 1.0}
    him = {"model": P, "at": at(1.1, 0, -0.5), "yaw": -38, "clip": "bless", "snap": True, "rim": 0.45}
    pre = f"te{n}"
    risen = {**asker, "clip": "bless" if who != "deva_king" else "idle", "yaw": 62}
    crowd = [{"model": m, "name": f"o{i}", "at": at(-2.5 - 1.2 * i, 0, -0.9 - 0.5 * i), "yaw": 60, "clip": "bless", "snap": True, "rim": 0.3, "offset": 0.8 + i, "scale": 0.68 if m == "kanu" else 1.0} for i, m in enumerate(others)]
    teach[f"teach_{n}"] = {"stage": n, "shots": [
      {"set": st, "music": "vaikuntha", "dur": 8, "fade_in": 0.7, "cam": cam(at(0.8, eye + 0.1, 5.2), at(0.35, eye, 2.9), at(-0.75, eye + 1.15, 0.2), at(-0.85, eye - 0.05, 0.2), (44, 34), ease="inout"),
       "title": {"text": title, "sub": src, "at": 0.5, "dur": 4.4, "place": "top"}, "actors": [asker, him] + crowd, "lines": [L(pre + "_q", who if who != "deva" else ("gardener" if n == 5 else "gatekeeper"), q, 1.4)],
       "fx": [fx("motes", count=60, area=[12, 5, 10], pos=at(0, 0, 0))]},
      {"set": st, "dur": 10, "cam": cam(at(-0.9, 1.25, 3.1), at(-0.35, 1.5, 2.3), at(0.95, 1.6, -0.5), at(1.0, 1.66, -0.5), (40, 34)),
       "actors": [him, asker], "lines": [L(pre + "_a1", P, ans[0], 0.5), L(pre + "_a2", P, ans[1])],
       "fx": [fx("halo", pos=at(1.1, 1.75, -1.4), size=3.4, amount=0.5, rise=3), fx("motes", count=80, area=[9, 5, 8], pos=at(0, 0, 0))]},
      {"set": st, "dur": 8.5, "fade_out": 0.9, "fade_out_color": "#fff4dc", "cam": cam(at(-0.2, 1.3, 4.6), at(-0.4, 2.1, 6.8), at(-0.1, 1.2, 0), at(-0.4, 1.4, -1), (42, 46)),
       "actors": [risen, him] + crowd, "lines": [L(pre + "_a3", P, ans[2], 0.5)],
       "fx": [fx("halo", pos=at(1.1, 1.75, -1.4), size=4.2, amount=0.65, rise=1), fx("petals", count=90, area=[14, 8, 11], pos=at(0, 0, 0), color="#ffd0b0", color2="#fff0e0"), fx("motes", count=110, area=[14, 6, 11], pos=at(0, 0, 0)), fx("sfx", at="end-2.5", name="heal", db=-9)]},
    ]}
    if st == "earth_shore":
        for sh in teach[f"teach_{n}"]["shots"]: sh["cam"] = slope(sh["cam"])
    index.append({"stage": n, "title": title, "source": src})

for sh in grace["shots"][:2]:        # further up the beach, away from the Earth-Heart
    sh["cam"] = slope(sh["cam"])
    for v in [sh["cam"][k] for k in ("from", "to", "look_from", "look_to")] + [a["at"] for a in sh["actors"]]: v[0] += 3.4; v[2] += 4.5
    for f in sh["fx"]:
        if "pos" in f or "area" in f: q = f.get("pos", [0, 0, 0]); f["pos"] = [q[0] + 3.4, q[1], q[2] + 4.5]; f["snap"] = True
story = {"_about": "Written by tools/write_story.py. Same format as cutscenes.json, which it adds to.", "teachings": index, "cutscenes": {"creation": creation, "grace": grace, **teach}, "sets": sets}
def dump(o, d=0):
    if isinstance(o, dict) and d < 3: return "{\n" + ",\n".join(" " * (d + 1) + json.dumps(k) + ": " + dump(v, d + 1) for k, v in o.items()) + "\n" + " " * d + "}"
    if isinstance(o, dict) and "shots" in o: return '{"shots": [\n' + ",\n".join("    " + json.dumps(s, ensure_ascii=False) for s in o["shots"]) + ("\n   ], \"stage\": %d}" % o["stage"] if "stage" in o else "\n   ]}")
    return json.dumps(o, ensure_ascii=False)
open(f"{R}/story.json", "w").write(dump(story) + "\n")

W = [  # stage, id, name, model, what they suffered, what they say when free
 (1, "meera", "Meera", "meera", "I hid my baby from the smoke. I have no milk left, and no song.", "She is laughing. Do you hear? She is laughing."),
 (1, "amma", "Old Amma", "amma", "I planted these trees the day I was married. They screamed when they fell.", "Then I shall plant again. I am only eighty."),
 (1, "kanu", "Kanu", "kanu", "I ran to bring help. I got lost. I was supposed to bring help.", "You came! So I did bring help!"),
 (2, "devan", "Devan", "devan", "The black tide took my brother's boat. I keep mending his net.", "I will cast his net tomorrow, and mine beside it."),
 (2, "jala", "Jala", "meera", "I sell salt. Now the sea leaves only ash. What does one do with ash?", "It tastes of salt again. Oh, it tastes of salt!"),
 (2, "bhola", "Bhola", "raghu", "I left my neighbours in the water, and swam. I hear them every night.", "They are alive? All of them? Let me go to them."),
 (3, "raghu", "Raghu", "raghu", "Three harvests gone. I gave my children my share and told them I had eaten.", "Tonight we will all eat, and I will not lie about it."),
 (3, "tara", "Tara", "meera", "I sold my bangles, then the ox, then the seed. There was nothing else to sell.", "One seed was stuck in my hem. Look. One seed."),
 (3, "dada", "Dada Som", "devan", "The young ones left to look for food. I stayed, so someone would be here if they came back.", "Footsteps on the road. I know those footsteps."),
 (4, "hima", "Hima", "amma", "He ate the snow off the mountain. Our spring has been silent for nine years.", "Hush. Listen. Water."),
 (4, "bir", "Bir", "devan", "I carried the sick up here to be safe. I could not carry them all.", "You carried the rest. Then I can put this down."),
 (4, "chhoti", "Chhoti", "kanu", "I told my little sister that the thunder was only a hungry stomach. I was right.", "I will tell her it has eaten now, and gone to sleep."),
 (5, "vanika", "Vanika, a gardener", "deva", "I knew every flower here by name. I am forgetting the names.", "Night jasmine. Sky lotus. I have them. I have them all."),
 (5, "madhu", "Madhu, a singer", "deva", "They did not take my voice. They took the reason for it.", "Give me a moment. There is a song coming."),
 (5, "soma", "Soma, a cupbearer", "deva", "I poured out the last light to a wounded friend. It was not enough.", "Our friend stands up! It was enough. It was only slow."),
 (6, "dvara", "Dvara, a gatekeeper", "deva", "I opened the gate. It called to me in my mother's voice.", "I will keep it still. And I will know her true voice now."),
 (6, "vira", "Vira, a guard", "deva", "I dropped my spear and ran. No one has said so. Everyone knows.", "Then let me stand here, at the place I ran from."),
 (6, "usha", "Usha, a lamplighter", "deva", "A thousand lamps, and each one I lit they blew out laughing.", "A thousand and one."),
 (7, "megha", "Megha, a cloud-mason", "deva", "I built this bridge so that no one would be alone. It broke under those who trusted it.", "It holds. Come across. Come, it holds."),
 (7, "pavan", "Pavan, a messenger", "deva", "I carried one message all this way: we need you. Then I forgot to whom.", "To you. It was to you."),
 (7, "lost_boy", "A boy who will not say his name", "kanu", "I was looking for my grandfather. They said that he went up. So I climbed.", "He is not here, is he? But I am not afraid now."),
 (8, "rishi", "Atri, a teacher", "devan", "I taught them to say light, light, light. In the dark the word was no use at all.", "Now I shall teach them to strike a flame."),
 (8, "rani", "Rani, of the court", "deva", "I bowed to Tamoraja. I told myself it was to keep the others safe.", "I will say it aloud, to all of them. Then I will help them mend the roof."),
 (8, "deepa", "Deepa, the last lamp", "meera", "I am the last. If I close my eyes, there is no one left who remembers the sun.", "You remember it too. Then I may sleep a little."),
]
json.dump([{"id": i, "stage": s, "name": n, "model": m, "grief": g, "thanks": t} for s, i, n, m, g, t in W], open(f"{R}/people.json", "w"), indent=1, ensure_ascii=False)
json.dump({"id": "lavanyamayi", "name": "Lavanyamayi", "meaning": "She Who Is Made of Grace", "stage": 0, "index": 25, "skin": "#c78a60", "cloth": "#8c1140", "sash": "#e2456f", "power": "Enchantment", "kind": "enchant", "line": "Look at me, and remember what you were before you were afraid."}, open(f"{R}/uncounted.json", "w"), indent=1)
