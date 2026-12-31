#!/usr/bin/env python3
"""Writes data/story.json (the creation, the eight teachings, the uncounted form) and data/people.json, data/legends.json, data/arms.json.
The teachings are retold in this game's own words; each names the verse it follows."""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from legends import LEGENDS, ARMS, MORTALS
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data')

def L(i, who, text, at=0.4): return {"id": i, "speaker": who, "text": text, "at": at}
def fx(t, **k): return {"type": t, "at": k.pop("at", 0), **k}
def cam(a, b, la, lb, f=(42, 38), **k): return {"from": a, "to": b, "look_from": la, "look_to": lb, "fov": list(f), **k}
P = "purushottama"
W2 = "pathika"      # the Wayfarer: his eight-armed form is sudurlabha, so the people (and most of the devas) see only this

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
    return {"model": m, "at": at, "yaw": yaw, "clip": clip, "snap": True, "rim": 0.3, "scale": 0.68 if m in ("kanu", "chhoti") else 1.0, "offset": round((len(m) * 7 + at[0]) % 3, 2), **k}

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
    him = {"model": W2, "at": at(1.1, 0, -0.5), "yaw": -38, "clip": "bless", "snap": True, "rim": 0.45}
    pre = f"te{n}"
    risen = {**asker, "clip": "bless" if who != "deva_king" else "idle", "yaw": 62}
    crowd = [{"model": m, "name": f"o{i}", "at": at(-2.5 - 1.2 * i, 0, -0.9 - 0.5 * i), "yaw": 60, "clip": "bless", "snap": True, "rim": 0.3, "offset": 0.8 + i, "scale": 0.68 if m in ("kanu", "chhoti") else 1.0} for i, m in enumerate(others)]
    teach[f"teach_{n}"] = {"stage": n, "shots": [
      {"set": st, "music": "vaikuntha", "dur": 8, "fade_in": 0.7, "cam": cam(at(0.8, eye + 0.1, 5.2), at(0.35, eye, 2.9), at(-0.75, eye + 1.15, 0.2), at(-0.85, eye - 0.05, 0.2), (44, 34), ease="inout"),
       "title": {"text": title, "sub": src, "at": 0.5, "dur": 4.4, "place": "top"}, "actors": [asker, him] + crowd, "lines": [L(pre + "_q", who if who != "deva" else ("gardener" if n == 5 else "gatekeeper"), q, 1.4)],
       "fx": [fx("motes", count=60, area=[12, 5, 10], pos=at(0, 0, 0))]},
      {"set": st, "dur": 10, "cam": cam(at(-0.9, 1.25, 3.1), at(-0.35, 1.5, 2.3), at(0.95, 1.6, -0.5), at(1.0, 1.66, -0.5), (40, 34)),
       "actors": [him, asker], "lines": [L(pre + "_a1", W2, ans[0], 0.5), L(pre + "_a2", W2, ans[1])],
       "fx": [fx("halo", pos=at(1.1, 1.75, -1.4), size=2.6, amount=0.22, rise=3), fx("motes", count=80, area=[9, 5, 8], pos=at(0, 0, 0))]},
      {"set": st, "dur": 8.5, "fade_out": 0.9, "fade_out_color": "#fff4dc", "cam": cam(at(-0.2, 1.3, 4.6), at(-0.4, 2.1, 6.8), at(-0.1, 1.2, 0), at(-0.4, 1.4, -1), (42, 46)),
       "actors": [risen, him] + crowd, "lines": [L(pre + "_a3", W2, ans[2], 0.5)],
       "fx": [fx("halo", pos=at(1.1, 1.75, -1.4), size=2.8, amount=0.28, rise=1), fx("petals", count=90, area=[14, 8, 11], pos=at(0, 0, 0), color="#ffd0b0", color2="#fff0e0"), fx("motes", count=110, area=[14, 6, 11], pos=at(0, 0, 0)), fx("sfx", at="end-2.5", name="heal", db=-9)]},
    ]}
    if st == "earth_shore":
        for sh in teach[f"teach_{n}"]["shots"]: sh["cam"] = slope(sh["cam"])
    index.append({"stage": n, "title": title, "source": src})

# Three of the twenty-four were also lived as human lives, with a mother, a brother, a wife, a friend. Two are long, one is short.
# A chapter is a list of shots: set, view, who stands left, who stands right (model or model:clip:scale), lines, then extra actors, fx, shot keys.
BOY = 0.66
def life(pre, chapter):
    shots = []; n = 0
    for i, c in enumerate(chapter):
        st, view, left, right, lines = c[:5]; more = c[5] if len(c) > 5 else {}
        def who(w, x, z, yaw, name):
            if not w: return []
            m, clip, k = (w.split(":") + ["", ""])[:3]; k = float(k or 1)
            return [{"model": m, "name": name, "at": [x, 0, z], "yaw": yaw, "clip": clip or "idle", "snap": True, "rim": 0.4, "scale": k, "offset": 0.0 if x < 0 else 1.1}]
        size = lambda w: float((w or "").split(":")[2]) if (w or "").count(":") > 1 else 1.0
        eye = 1.62 * max(size(left), size(right)); g = 1.62 - eye       # the camera kneels for a child
        v = {"wide": cam([1.9, 1.7, 6.6], [0.8, 1.45, 4.9], [0, 1.7, 0], [0, 1.35, 0], (44, 38)),
             "far": cam([-5.5, 2.2, 10.5], [-3.2, 1.9, 8.0], [0, 1.7, -2], [0, 1.5, -1], (50, 44)),
             "two": cam([-0.5, 1.5 - g, 3.5], [0.35, 1.5 - g, 3.2], [0, 1.42 - g, 0], [0, 1.45 - g, 0], (40, 36)),
             "left": cam([0.72, 1.62 - g, 2.5], [0.4, 1.58 - g, 2.05], [-0.62, 1.52 - g, 0], [-0.66, 1.54 - g, 0], (38, 34)),
             "right": cam([-0.72, 1.62 - g, 2.5], [-0.4, 1.58 - g, 2.05], [0.62, 1.52 - g, 0], [0.66, 1.54 - g, 0], (38, 34)),
             "leave": cam([-0.9, 1.4, 4.2], [-1.5, 2.3, 7.4], [0, 1.35, 0], [0, 1.7, -0.6], (42, 48)),
             "one": cam([1.5, 1.2, 4.3], [0.7, 1.6, 3.0], [0, 1.5, 0], [0, 1.6, 0], (42, 36))}[view]
        solo = not right
        ls = []
        for j, (sp, text) in enumerate(lines):
            n += 1; ls.append(L(f"{pre}_{n:02d}", sp, text, 1.0 if i == 0 and j == 0 else 0.6) if j == 0 else L(f"{pre}_{n:02d}", sp, text))
        sh = {"set": st, "dur": 5, "cam": v, "lines": ls,
              "actors": who(left, 0 if solo else -0.72, 0, 12 if solo else 62, "l") + who(right, 0.72, -0.05, -62, "r") + more.get("actors", []),
              "fx": [fx("motes", count=50, area=[12, 5, 9])] + more.get("fx", [])}
        if i == 0: sh.update(fade_in=0.8, music=more.get("music", "vaikuntha"))
        if i == len(chapter) - 1: sh.update(fade_out=0.9, fade_out_color="#fff4dc")
        sh.update(more.get("shot", {})); shots.append(sh)
    return shots
def prop(m, x, z, yaw=0, k=1.0, y=0): return {"model": m, "at": [x, y, z], "yaw": yaw, "scale": k}
def card(title, sub): return {"title": {"text": title, "sub": sub, "at": 0.4, "dur": 4.4, "place": "top"}}
def shades(n, seed, area=(-9, -13, 9, -7), **k): return {"models": ["asura_grunt", "asura_runner"], "crowd": {"count": n, "area": list(area), "face": [0, 0], "seed": seed, "gap": 2.0}, "clip": "idle", "rim": 0.4, "rim_color": "#8050d0", "snap": True, **k}
def folk(models, n, area, seed, **k): return {"models": models, "crowd": {"count": n, "area": list(area), "face": [0, 0], "seed": seed, "gap": 1.2}, "clip": "idle", "rim": 0.3, "snap": True, **k}
def become(form):      # the man is there until the light takes him, and then the form is
    return {"actors": [{"model": form, "name": "form", "at": [0, 0, 0], "yaw": 8, "clip": "bless", "snap": True, "rim": 0.6, "glow_color": "#fff0c8"}],
            "fx": [fx("glow", at=0, dur=2.6, ease="out", actor="form", **{"from": 1, "to": 0}), fx("flash", at=0, dur=1.1, amount=0.9, color="#fff0d0"), fx("halo", pos=[0, 1.7, -1.0], size=5, amount=0.8, rise=1.5), fx("light", pos=[0, 2.0, 1.6], energy=5, range=12, rise=1), fx("burst", dur=3, pos=[0, 1.4, 0], area=[8, 5, 8], count=260), fx("sfx", name="awaken")]}

LAMP = {"at": [2.1, 1.4, -1.1], "color": "#ffb050", "energy": 3.2, "range": 9}
def lamplit(base, *more, **k):
    s = json.loads(json.dumps(base)); s["props"] = s["props"] + [{"model": "ea_lamp", "places": [[[2.1, 0, -1.2], 20, 1.0], [[-3.6, 0, -4.5], 80, 1.0], [[5.4, 0, -6.5], 0, 1.0]] + list(more)}]; s["lights"] = [LAMP, {"at": [-3.6, 1.5, -4.3], "color": "#ffb050", "energy": 2.4, "range": 7}]; s.update(k); return s
EVENING = json.loads(json.dumps(VILLAGE)); EVENING["sky"].update(top="#141a48", mid="#5a4a86", horizon="#f0a070", below="#4a4060", sun="#ffc080", cloud="#c08aa0", cloud_dark="#342c54", stars=0.5, rays=0.2, clouds=0.45)
EVENING["sun"].update(color="#ffb088", energy=1.0); EVENING["fill"] = {"dir": [0.4, 0.6, 1], "color": "#8c94dc", "energy": 0.9}; EVENING["ambient"] = "#6c6c9c"; EVENING["ambient_energy"] = 0.55; EVENING["fog"] = {"color": "#70588a", "density": 0.007}; EVENING["saturation"] = 1.05
DARK = json.loads(json.dumps(EVENING)); DARK["sky"].update(top="#060a26", mid="#1c2458", horizon="#5a5a94", below="#141838", sun="#e8f0ff", cloud="#5a6498", cloud_dark="#141a3c", sun_dir=[-0.35, 0.33, -1], sun_size=0.03, glow=0.35, rays=0.0, stars=1.0, clouds=0.3)
DARK["sun"].update(color="#a8b8f8", energy=0.9); DARK["fill"] = {"dir": [0.4, 0.6, 1], "color": "#ffb878", "energy": 0.55}; DARK["ambient"] = "#4c5690"; DARK["fog"] = {"color": "#2c3464", "density": 0.009}
for rg, (t, b) in zip(DARK.get("ridges", []), (("#2c3868", "#4c5888"), ("#202c50", "#3c4870"))): rg.update(top=t, bottom=b)
PASS = json.loads(json.dumps(base["earth_mountain"])); PASS["props"] = [p for p in PASS["props"] if p.get("model") != "earth_heart"]; PASS["ground"].update(a="#c8d0e4", b="#e4e8f4", c="#7c7c94", flat=9)
PASS["sky"].update(top="#04060f", mid="#10163a", horizon="#2c3260", below="#0c0e20", sun="#7080b0", cloud="#28305a", cloud_dark="#080a18", stars=0.35, rays=0.0, sun_size=0.0); PASS["sun"].update(color="#90a4e8", energy=0.75); PASS["fill"] = {"dir": [-0.4, 0.6, 1], "color": "#7484d0", "energy": 0.7}; PASS["ambient"] = "#485488"; PASS["fog"] = {"color": "#1c2448", "density": 0.012}
PASS["clouds"][0].update(light="#38426c", shade="#141a38", sun="#5060a0")
for r in PASS["ridges"]: r.update(top="#1c2348", bottom="#38406c")
PDAWN = json.loads(json.dumps(base["earth_mountain"])); PDAWN["props"] = PASS["props"]; PDAWN["ground"] = PASS["ground"]; PDAWN["sky"].update(horizon="#ffd0a0", mid="#c08aa0", glow=0.9); PDAWN["sun"].update(color="#ffd8a8")
FIELD = json.loads(json.dumps(base["earth_fields"])); FIELD["props"] = [p for p in FIELD["props"] if p.get("model") != "earth_heart"]; FIELD.pop("lights", None)
FNIGHT = json.loads(json.dumps(FIELD)); FNIGHT["sky"].update(top="#070817", mid="#241c40", horizon="#5a3450", below="#141020", sun="#7a5080", cloud="#3c2c50", cloud_dark="#0c0a18", rays=0.0, stars=0.2); FNIGHT["sun"].update(color="#a090d8", energy=0.8); FNIGHT["fill"] = {"dir": [0.4, 0.6, 1], "color": "#8078c8", "energy": 0.7}; FNIGHT["ambient"] = "#504878"; FNIGHT["fog"] = {"color": "#2c2040", "density": 0.014}
SPRING = json.loads(json.dumps(FIELD)); SPRING["sky"].update(VILLAGE["sky"]); SPRING["ground"].update(a="#6a7a3c", b="#8a9a4c", cracks=0.0); SPRING["sun"] = VILLAGE["sun"]; SPRING["fog"] = VILLAGE["fog"]; SPRING["props"] = [{**p, "scale": [0.9, 1.3]} if p["model"] == "ea_crop" else p for p in SPRING["props"] if p["model"] != "ea_deadtree"] + [{"model": "ea_flower", "count": 80, "ring": [3, 15], "scale": [0.8, 1.4], "seed": 5}]
sets.update(lamp_town=lamplit(EVENING), lamp_night=lamplit(DARK), pass_night=lamplit(PASS), pass_dawn=lamplit(PDAWN), field_dusk=FIELD, field_night=FNIGHT, field_spring=SPRING)
HNIGHT = json.loads(json.dumps(base["svarga_bright"])); HNIGHT["sky"].update(top="#04061c", mid="#1b2160", horizon="#6a5aa8", below="#28305e", sun="#b4c2ff", cloud="#5a64a4", cloud_dark="#1a1f50", stars=1.0, clouds=0.35, rays=0.0, glow=0.3)
HNIGHT["sun"].update(color="#c4d0ff", energy=0.75); HNIGHT["fill"].update(color="#ffb868", energy=0.8); HNIGHT["ambient"] = "#5a5c9c"; HNIGHT["ambient_energy"] = 0.45; HNIGHT["fog"] = {"color": "#28305e", "density": 0.004}
HNIGHT["clouds"] = [{**c, "light": "#6a74b4", "shade": "#1c2050"} for c in HNIGHT.get("clouds", [])]
HNIGHT["props"] = [{"model": "an_lamptree", "at": [-13, -5, -46], "scale": 1.5}, {"model": "an_gate", "at": [24, -5, -60], "scale": 1.2}] + [{"model": "an_house2", "at": [x, -5, z], "yaw": 25 * x} for x, z in ((-30, -40), (-24, -52), (2, -50), (9, -44), (34, -42))] + [{"model": "an_lamp", "at": [x, 0, z], "yaw": 40} for x, z in ((-3.6, -2.6), (3.9, -3.2))]
HNIGHT["floors"] = [{**HNIGHT["floors"][0], "radius": 9, "a": "#8a8cb4", "b": "#6a6ca0", "glow": 0.25}]
sets["svarga_night"] = HNIGHT
sets["svarga_day"] = {**json.loads(json.dumps(base["svarga_bright"])), "props": HNIGHT["props"], "floors": [{**HNIGHT["floors"][0], "a": "#cfc4cc", "b": "#a49ccc"}]}
SETU = [{"model": "st_house", "at": [-17, -5, -24], "yaw": 40}, {"model": "st_house3", "at": [17, -5, -27], "yaw": -40}, {"model": "st_mast", "at": [-9, -4, -20], "yaw": 0}, {"model": "st_mast", "at": [11, -4, -19], "yaw": 20}, prop("st_lamp", -3.4, -2.6, 30, 1.0), prop("st_lamp", 3.7, -3.0, -30, 1.0)]      # the unfinished end, and behind it the last houses of the bridge
sets["setu_night"] = {**json.loads(json.dumps(HNIGHT)), "props": SETU}; sets["setu_dawn"] = {**json.loads(json.dumps(sets["svarga_day"])), "props": SETU}
sets["field_rest"] = json.loads(json.dumps(FNIGHT).replace("ea_deadtree", "ea_tree")); sets["field_rest"]["ground"].update(cracks=0.0, furrows=0.6)      # the same night after a good harvest
for nm, src in (("peak_night", DARK), ("peak_dawn", PDAWN)):       # the top of a needle of rock: snow, stars, and nothing round it but depth
    PK = json.loads(json.dumps(PDAWN)); PK["ground"] = {"a": "#c8d0e4", "b": "#e8ecf8", "c": "#7c7c94", "amp": 0.5, "freq": 0.1, "flat": 7, "flat_edge": 11, "seed": 31, "size": 27, "cells": 40}
    PK["props"] = [{"model": "ea_cliff", "places": [[[-70, -62, -110], 20, 6], [[46, -70, -140], 200, 7], [[-10, -84, -210], 90, 9], [[110, -60, -110], 60, 6]]}, prop("pk_cairn", -4.6, -3.4, 30, 1.1), prop("pk_flag", 4.4, -4.6, 0, 1.0), prop("pk_flag", 6.6, -3.2, 0, 0.85), prop("pk_lamp", 3.1, -2.4, 0, 1.0)]
    PK["lights"] = [{"at": [3.1, 2.2, -2.2], "color": "#ffb050", "energy": 2.4, "range": 7}]
    if nm == "peak_night":
        PK["sky"] = json.loads(json.dumps(DARK["sky"])); PK["sun"] = dict(DARK["sun"], energy=1.0); PK["fill"] = {"dir": [0.4, 0.6, 1], "color": "#ffc890", "energy": 0.6}; PK["ambient"] = "#5a669c"; PK["fog"] = {"color": "#2c3464", "density": 0.006}
        PK["clouds"][0].update(light="#5a6698", shade="#1c2450", sun="#8090c8")
        for r in PK["ridges"]: r.update(top="#4c5a90", bottom="#26305c", height=r["height"] * 0.5)
    sets[nm] = PK
snow = lambda n=260: fx("petals", count=n, area=[20, 9, 16], pos=[0, 0, -2], color="#ffffff", color2="#d8e4ff", size=0.05, speed=1.4)
wind = fx("sfx", name="amb_wind", db=-7)
B8 = f"idle:{BOY}"

TOWN = json.loads(json.dumps(VILLAGE)); TOWN["sky"].update(horizon="#ffd8a0", mid="#80a0c8"); TOWN["props"] = [p for p in TOWN["props"] if p.get("model") not in ("ea_tree", "ea_tree2")] + [{"model": "ea_hut", "count": 9, "ring": [9, 15], "scale": [1.1, 1.7], "seed": 3}, prop("sv_tower", -7, -16, 0, 0.5), prop("sv_pillar", -3.4, -5.5, 0, 0.5), prop("sv_pillar", 3.4, -5.5, 0, 0.5)]
RIVER = json.loads(json.dumps(NIGHT)); RIVER["sky"].update(top="#0a1020", mid="#1c2c40", horizon="#48607c", clouds=1.0); RIVER["sun"].update(color="#a0b8e0", energy=1.0); RIVER["saturation"] = 0.8
sets.update({"vk_town": TOWN, "river_night": RIVER})

LIVES = [
 {"form": "dipadhara", "teller": "ila", "name": "Ila, who was his mother", "call": "They say that one breath in Vaikuntha is a whole life on Earth. Sit. I will tell you his.", "done": "He never came home on time. Not once.",
  "title": "The Lamplighter's Son", "note": "Dipadhara, as a son, a brother and a husband", "chapters": [
   ("The Boy Who Asked", [
    ("lamp_town", "one", "ila", None, [("narrator", "One breath in Vaikuntha is a whole life on Earth. In the space of one such breath, he was born."), ("narrator", "Not to a king. To Ila, who lit the lamps on the mountain pass, so that strangers would not fall.")], {"shot": card("The Boy Who Asked", "The Lamplighter's Son · one of four")}),
    ("lamp_town", "right", "ila", "dipa:" + B8, [("dipa_boy", "Mother, the travellers never come back to thank you. Why do you light it for them?")], {"shot": {"cam": cam([-0.9, 1.25, 2.9], [-0.4, 1.15, 2.2], [0.5, 1.1, 0], [0.62, 1.05, 0], (40, 35))}}),
    ("lamp_town", "left", "ila:bless", "dipa:" + B8, [("ila", "Did the lamp ask you who was walking by? No. Then neither do I.")], {}),
    ("lamp_town", "two", "arun:idle:0.76", "dipa:" + B8, [("arun_boy", "Come on, little one. Up on my back. If you ever get lost, I will light the whole mountain to find you."), ("dipa_boy", "And if you get lost, Arun?"), ("arun_boy", "I am the elder. I do not get lost.")], {}),
    ("lamp_night", "leave", "dipa:bless:0.66", None, [("narrator", "That winter the oil ran out. The boy sat down beside the lamp, and all night long it did not go out."), ("narrator", "Ila saw, and she told no one. Let him be a child first, she thought. The rest can wait.")], {"actors": [{"model": "ila", "at": [-3.4, 0, -2.6], "yaw": 50, "clip": "sorrow", "snap": True, "rim": 0.3}], "fx": [fx("halo", at=2.0, pos=[2.1, 1.4, -1.6], size=3.4, amount=0.7, rise=3), fx("light", at=2.0, pos=[1.4, 1.6, 0.6], energy=3, range=7, rise=3, color="#ffc060"), fx("motes", at=2.0, count=120, area=[9, 5, 7], color="#ffd080")]}),
   ]),
   ("The Strongest Thing", [
    ("village_morning", "wide", "devan", "dipa:idle:0.8", [("narrator", "When he was twelve, he and Arun walked for nine days to the house of a teacher, as boys did then, to learn what a man ought to know."), ("teacher", "What is the strongest thing in the world? Bring it to me. You have until evening.")], {"actors": [{"model": "arun", "at": [1.9, 0, -0.5], "yaw": -58, "clip": "idle", "snap": True, "rim": 0.35, "scale": 0.88}], "shot": card("", "")}),
    ("village_dusk", "far", "dipa:idle:0.8", None, [("narrator", "One boy brought an axe. One brought a stone, and one, with difficulty, a bull. Dipa came back last, and his hands were empty.")], {"actors": [folk(["raghu", "kanu"], 5, (-5, -5, 5, -2.6), 4)]}),
    ("village_dusk", "right", "devan", "dipa:idle:0.8", [("dipa_boy", "I am sorry, sir. I forgot to look. There was a wall falling down on an old woman's hens, and I was holding up one end of it.")], {}),
    ("village_dusk", "left", "devan", "dipa:idle:0.8", [("teacher", "I see. And who is holding it up now?")], {}),
    ("village_dusk", "two", "devan:bless", "dipa:idle:0.8", [("dipa_boy", "Arun is. We take turns."), ("teacher", "Then there is nothing I can teach you but your letters. Sit down, child. And somebody go and help Arun.")], {}),
   ], "1b"),
   ("The Brother on the Mountain", [
    ("lamp_town", "far", "dipa", "arun", [("narrator", "When the old headman died, the whole town came to their door. They asked for Dipa."), ("narrator", "They did not ask for Arun, who had waited all his life to be asked.")], {"actors": [folk(["raghu", "meera", "devan"], 6, (-5, -5, 5, -2.4), 3)], "shot": card("The Brother on the Mountain", "The Lamplighter's Son · two of four")}),
    ("pass_night", "far", "arun:sorrow", None, [("narrator", "In the night Arun took his cloak and walked up into the snow, and something in the dark was glad of it.")], {"actors": [shades(6, 4)], "fx": [snow(), wind]}),
    ("pass_night", "left", "arun", "dipa", [("arun", "Go home. They have chosen their headman.")], {"fx": [snow()]}),
    ("pass_night", "right", "arun", "dipa", [("dipa", "Then they have chosen a man who does not leave his brother on a mountain.")], {"fx": [snow()]}),
    ("pass_night", "two", "arun", "dipa", [("arun", "Do you know what it is, to be the elder, and be stepped over?"), ("dipa", "No. Tell me. I have all night, and I brought the lamp.")], {"fx": [snow(), wind]}),
    ("pass_dawn", "two", "arun:bless", "dipa:bless", [("arun", "I told you once that I do not get lost."), ("dipa", "You were not lost. You were waiting for me.")], {}),
    ("lamp_town", "leave", "arun", "dipa", [("narrator", "After that, Arun kept the town by day, and Dipa kept the lamps by night. And no one could ever say which of the two was the greater.")], {"actors": [folk(["raghu", "meera", "devan"], 5, (-5, -5, 5, -2.6), 3, clip="bless")]}),
   ]),
   ("The Potter", [
    ("village_morning", "wide", "charu", "dipa", [("narrator", "All the lamps in that town were made by Charu the potter, who was afraid of nobody."), ("dipa", "This one leans.")], {"actors": [prop("ea_lamp", -2.0, -1.0), prop("ea_lamp", -2.9, -1.8, 60)], "shot": card("The Potter", "The Lamplighter's Son · three of four")}),
    ("village_morning", "left", "charu", "dipa", [("charu", "It leans toward whoever is cold. Which of us made it, lamplighter, you or I?")], {}),
    ("village_morning", "right", "charu", "dipa", [("dipa", "Then make me a thousand that lean. I shall need my whole life to light them.")], {}),
    ("village_morning", "two", "charu", "dipa:bless", [("charu", "Is that an order for lamps, or are you asking me to marry you?"), ("dipa", "Yes.")], {"fx": [fx("petals", at="L2", count=90, area=[12, 7, 9], color="#ffd070", color2="#ff9a60")]}),
    ("lamp_night", "wide", "charu", "dipa", [("narrator", "Nine years they shared one roof, one plate, and one argument about the chimney."), ("charu", "Dipa. In nine years I have never once bought oil. Did you think that I could not count?")], {}),
    ("lamp_night", "right", "charu", "dipa", [("dipa", "You knew. And you said nothing?")], {}),
    ("lamp_night", "left", "charu", "dipa", [("charu", "Everyone else needed you to be a light. I wanted there to be one house where you were only a man who came home tired.")], {"shot": {"fade_out": 0.9}}),
   ]),
   ("One Large Town", [
    ("pass_dawn", "far", "devan:sorrow", None, [("narrator", "He was headman for eleven years. In the eighth of them the people from beyond the pass came down through the snow. They were the same who had burned the barn, and they were carrying their children.")], {"actors": [folk(["meera", "raghu", "kanu"], 8, (-5, -5, 5, -1.6), 6, clip="sorrow")], "fx": [snow()], "shot": card("", "")}),
    ("lamp_town", "left", "arun", "dipa", [("arun", "They burned our barn, Dipa. When the wind is right I can still smell it.")], {}),
    ("lamp_town", "right", "arun", "dipa", [("dipa", "So can they. Look at them. Not one of them has lifted his eyes.")], {}),
    ("lamp_town", "two", "amma", "dipa", [("amma", "There is grain here for one town, headman. And I count two."), ("dipa", "Then count again, mother. It is one large town, and it is hungry. Begin with the children. Begin with theirs.")], {"actors": [folk(["raghu", "meera", "devan"], 5, (-5, -5, 5, -2.6), 3)]}),
    ("lamp_night", "two", "arun", "dipa:sorrow", [("narrator", "All that winter everyone was hungry, and nobody died."), ("arun", "Three days you have not eaten, and you thought that nobody was counting. A headman may starve if he likes. My brother may not. Open your mouth.")], {}),
    ("lamp_town", "leave", "arun:bless", "dipa:bless", [("narrator", "In the spring the strangers built the barn again. They built it larger, and they did not ask whose it was.")], {"actors": [folk(["raghu", "meera", "devan", "kanu"], 8, (-6, -5, 6, -2.6), 3, clip="bless")]}),
   ], "3b"),
   ("The Night of the Pass", [
    ("pass_night", "far", "devan:run", "meera:run", [("narrator", "Then the dark came over the mountain. Three hundred people ran before it toward the pass, with no moon to walk by.")], {"music": "battle", "actors": [shades(12, 8, (-11, -16, 11, -8)), folk(["raghu", "amma", "kanu"], 5, (-4, -4, 4, -1.4), 5, clip="sorrow")], "fx": [snow(), fx("sfx", at=1.0, name="boss_roar", db=-9)], "shot": card("The Night of the Pass", "The Lamplighter's Son · four of four")}),
    ("lamp_town", "left", "charu", "dipa", [("charu", "If you go up there as what you are, will you come back as what you are to me?")], {"shot": {"music": "vaikuntha"}}),
    ("lamp_town", "right", "charu", "dipa", [("dipa", "I do not know, Charu. I never wanted anything for myself before. I want to come back.")], {}),
    ("lamp_town", "two", "charu:bless", "dipa", [("charu", "Then go. I married a lamplighter. What would I say to him, if he stayed at home on the darkest night of all?")], {}),
   ], "4", {"place": 4, "ground": "pass", "mortal": "dipa_pass", "heart": "ea_lamp", "heart_name": "The lamp on the stone", "title": "Hold the pass until they are through", "waves": [[5, 3, 0, 0], [5, 4, 0, 1], [6, 4, 1, 1]]}),
   ("One Lamp", [
    ("pass_night", "one", "dipa:bless", None, [("narrator", "He had no strength left in his arms. And still they came, and there were a hundred people yet to pass."), ("dipa", "I am here. Look for the light, and walk to me.")], {"actors": [shades(9, 6)], "shot": card("", ""), "fx": [snow(), wind, fx("glow", at="end-2.2", dur=2.2, actor="l", **{"from": 0, "to": 1}), fx("gather", at="end-2.6", dur=2.6, pos=[0, 1.3, 0], area=[7, 5, 7], count=260, color="#ffc060", color2="#fff0c0")]}),
    ("pass_night", "wide", None, None, [("narrator", "He stood there from dusk until dawn. Three hundred came through, and he did not ask one of them for a name.")], {**become("dipadhara"), "actors": become("dipadhara")["actors"] + [{**prop("meera", -5.0, -1.9, 90), "to": [5.5, 0, -1.9], "move": [0.5, 9], "clip": "run", "snap": True, "speed": 0.8}, {**prop("raghu", -6.4, -2.4, 90), "to": [4.4, 0, -2.4], "move": [0.8, 9.6], "clip": "run", "snap": True, "speed": 0.8}, {**prop("kanu", -5.8, -1.5, 90, 0.68), "to": [5.0, 0, -1.5], "move": [0.3, 9], "clip": "run", "snap": True}], "shot": {"music": "awakening"}}),
    ("pass_dawn", "left", "arun", "dipadhara", [("arun", "You are burning down, little one. Get up on my back. I will carry you home.")], {"shot": {"music": "vaikuntha"}}),
    ("pass_dawn", "right", "arun:sorrow", "dipadhara:bless", [("dipadhara", "You already did, Arun. All my life.")], {"fx": [fx("glow", at="L1e-0.6", dur=3.4, actor="r", **{"from": 0, "to": 0.5}), fx("souls", at="L1e", dur=4, pos=[0.7, 0, 0], area=[2.4, 4, 2.4], count=130, color="#ffb050", color2="#ffe0a0", size=0.045)], "shot": {"dur": 7.5, "fade_out": 0.8, "fade_out_color": "#fff4dc"}}),
    ("lamp_town", "wide", "charu:bless", "ila", [("narrator", "In the morning there was only a lamp on the stone. It was still warm, and it leaned."), ("charu", "Leave it so. It leans toward whoever is cold.")], {"shot": {"fade_in": 0.8, "fade_in_color": "#fff4dc"}}),
    ("lamp_night", "leave", "charu", "ila:bless", [("narrator", "And in that town, to this day, the last one awake lights one lamp more than they need.")], {"actors": [folk(["raghu", "meera", "devan", "arun"], 6, (-5, -5, 5, -2.4), 7, clip="bless")], "fx": [fx("motes", count=150, area=[16, 6, 12], color="#ffd080")]}),
   ], "4b")]},
 {"form": "nadatanu", "teller": "bhanu", "name": "Bhanu, who was his friend", "call": "You wear his face when it suits you. Do you want to hear what he was like when we were boys?", "done": "Go on. Listen to someone, all the way to the end. He will turn up.",
  "title": "The Song You Can Hold", "note": "Nadatanu, as a son, a friend and a guide", "chapters": [
   ("The Mother Who Could Not Hear", [
    ("village_morning", "one", "sumati", None, [("narrator", "In another breath he was born beside a river, the son of Sumati, who had never heard a sound."), ("narrator", "He came into the world singing. She watched his mouth move, and wept, for she could see that it was beautiful.")], {"shot": card("The Mother Who Could Not Hear", "The Song You Can Hold · one of four")}),
    ("village_morning", "wide", "sumati", "nada:" + B8, [("narrator", "So when he was seven he built a harp with a great hollow belly, and he set her hand upon the wood."), ("nada_boy", "Here, Mother. Not with your ears. Here.")], {"fx": [fx("motes", at="L2", count=120, area=[7, 4, 6], color="#ffb0d8", color2="#ffe0a0", rise=2)]}),
    ("village_morning", "left", "sumati:bless", "nada:" + B8, [("sumati", "It is like a bee asleep inside a flower. Is this what everyone has been hearing, all this time?")], {}),
    ("village_morning", "right", "sumati:bless", "nada:" + B8, [("nada_boy", "No, Mother. They only hear it. You are holding it.")], {"shot": {"cam": cam([-0.9, 1.25, 2.9], [-0.4, 1.15, 2.2], [0.5, 1.1, 0], [0.62, 1.05, 0], (40, 35))}}),
   ]),
   ("The Night of the Goats", [
    ("village_morning", "wide", "bhanu:idle:0.72", "nada:" + B8, [("narrator", "And he had a friend. Bhanu, the drummer's son, who was loud, and loyal, and always hungry."), ("bhanu_boy", "Every goat in the village? A bell on every goat?")], {"shot": card("The Night of the Goats", "The Song You Can Hold · two of four")}),
    ("village_morning", "two", "bhanu:idle:0.72", "nada:" + B8, [("nada_boy", "Every goat, and every bell in tune. When the moon comes up they will all walk home, and it will be the greatest song that goats have ever played."), ("bhanu_boy", "They will beat us."), ("nada_boy", "They will laugh first. Then they will beat us.")], {}),
    ("lamp_night", "far", "bhanu:bless:0.72", "nada:bless:0.66", [("narrator", "The whole village laughed until the lamps went out. And then the two of them were beaten, but only a little.")], {"actors": [folk(["raghu", "meera", "devan", "amma"], 7, (-5, -5.5, 5, -2.6), 9)], "fx": [fx("sfx", at=0.5, name="ring_hit", db=-10), fx("sfx", at=1.1, name="ring_hit", db=-13), fx("sfx", at=1.5, name="ring_hit", db=-11)]}),
    ("lamp_night", "two", "bhanu:idle:0.72", "nada:" + B8, [("bhanu_boy", "Nada. When we are old and important, if I call you, will you still come?"), ("nada_boy", "Before you have finished calling.")], {}),
   ]),
   ("The King Who Wanted the Song", [
    ("vk_town", "wide", "raja", "nada", [("narrator", "When he was twenty he went down to the great city, and before the first evening was over the king had sent for him."), ("city_king", "Play it for me alone. You shall have a house with a golden roof, and no one else shall ever hear it again.")], {"shot": card("", "")}),
    ("vk_town", "right", "raja", "nada", [("nada", "Then I would have a house, and there would be no song in it.")], {}),
    ("vk_town", "left", "raja", "nada", [("city_king", "I could shut you up in the tower.")], {}),
    ("vk_town", "right", "raja", "nada", [("nada", "You could. It has a window.")], {}),
    ("vk_town", "far", "nada:bless", None, [("narrator", "By the third evening the whole market had moved, and stood under that window. By the fifth, so had the guards.")], {"actors": [folk(["raghu", "meera", "devan", "amma", "kanu"], 11, (-6, -5.5, 6, -2.2), 8, clip="bless")], "fx": [fx("motes", count=140, area=[14, 6, 9], color="#ffb0d8", color2="#ffe0a0", rise=2)]}),
    ("vk_town", "wide", "raja:sorrow", "amma", [("narrator", "On the seventh the king came down by himself, and sat on the ground among the people who sold onions."), ("city_king", "Move over a little, please.")], {"actors": [folk(["raghu", "meera", "devan"], 7, (-5, -5, 5, -2.2), 5)]}),
   ], "2b"),
   ("Before You Have Finished Calling", [
    ("river_night", "far", "bhanu:run", None, [("narrator", "On the night of Bhanu's wedding the river rose. It took the bridge, and the drums, and it took his little brother. And Bhanu went in after him.")], {"music": "boss", "fx": [fx("rain", count=360, area=[24, 12, 16], pos=[0, 0, -4], color="#c8dcff"), fx("sfx", at=0.4, name="thunder", db=-6), fx("flash", at=0.4, dur=0.5, amount=0.35, color="#d8e4ff")], "shot": card("", "")}),
    ("river_night", "far", "bhanu:sorrow", None, [("narrator", "He had the boy by the collar, and a root in his other hand, and the root was coming out of the bank. He called once. It was not even very loud."), ("bhanu", "Nada!")], {"fx": [fx("rain", count=300, area=[20, 12, 14], pos=[0, 0, -4], color="#c8dcff")]}),
    ("river_night", "two", "bhanu:sorrow", "nada", [("nada", "Give me the little one first. Now you. Other hand, Bhanu. The other one. You never did know your left from your right.")], {"fx": [fx("rain", count=240, area=[20, 12, 14], pos=[0, 0, -4], color="#c8dcff")]}),
    ("village_morning", "left", "bhanu", "nada", [("bhanu", "It is four days on foot from the city. I called you last night.")], {"shot": {"music": "vaikuntha"}}),
    ("village_morning", "right", "bhanu", "nada", [("nada", "You are always slow to call. I have known you since you were seven, so I set out early.")], {}),
    ("village_morning", "two", "bhanu", "nada:bless", [("bhanu", "And if you had not come?"), ("nada", "Then you would have held on a little longer, and been very angry with me. But you would have held on.")], {}),
    ("village_morning", "leave", "bhanu:bless", "nada:bless", [("narrator", "Bhanu never asked him how it was done. But after that night he did not call for him lightly. And so, years later, it mattered that he did.")], {"actors": [folk(["raghu", "meera", "devan"], 6, (-5, -5, 5, -2.4), 3, clip="bless")]}),
   ], "2c"),
   ("The Field Between", [
    ("field_dusk", "far", "bhanu", None, [("narrator", "The years went by, and the river grew thin. The two villages on its banks began to say the same word. Mine."), ("narrator", "Bhanu was a captain now, and his was the drum of war.")], {"actors": [folk(["raghu", "devan"], 7, (-8, -4, -3, -1), 3), folk(["devan", "raghu"], 7, (3, -9, 9, -6), 5)], "fx": [fx("sfx", at=1.0, name="boss_slam", db=-14), fx("sfx", at=2.4, name="boss_slam", db=-14), fx("sfx", at=3.8, name="boss_slam", db=-14)], "shot": card("The Field Between", "The Song You Can Hold · three of four")}),
    ("field_dusk", "left", "bhanu", "nada", [("bhanu", "You came. Good. Stand here with us, and tell me that we are in the right.")], {}),
    ("field_dusk", "right", "bhanu", "nada", [("nada", "I came because you called, Bhanu. Not because you are right.")], {}),
    ("field_dusk", "two", "bhanu", "nada", [("bhanu", "My brother's well is dry! What would you have me do, sing to him?"), ("nada", "I will not choose for you. I would be a poor friend if I took that away. Only listen first. Then beat your drum, if you still can.")], {}),
    ("field_dusk", "wide", "nada:bless", None, [("narrator", "He walked out between the two armies, and stood still, and played the song that mothers sing there when a child cannot sleep."), ("narrator", "Both banks knew it. Each of them had always thought that it was theirs.")], {"actors": [folk(["raghu", "devan"], 6, (-7, -4, -3, 0), 3), folk(["devan", "raghu"], 6, (3, -4, 7, 0), 5)], "fx": [fx("motes", count=160, area=[16, 5, 10], color="#ffb0d8", color2="#ffe0a0", rise=2)]}),
    ("field_dusk", "left", "bhanu:sorrow", "nada", [("bhanu", "My mother sang that. And so did his."), ("narrator", "A war drum is a heavy thing to put down. Bhanu put it down.")], {"shot": {"cam": cam([0.9, 1.3, 3.4], [0.5, 1.2, 2.9], [-0.6, 0.95, 0.1], [-0.6, 0.9, 0.1], (40, 36))}}),
   ]),
   ("The Noise", [
    ("field_night", "far", "bhanu", "nada", [("narrator", "But something had been feeding on that quarrel, and now it was hungry. It was made of noise, like every voice in the world shouting at once.")], {"music": "boss", "actors": [{"model": "asura_brute", "at": [-0.4, 0, -7.5], "yaw": 0, "scale": 1.9, "clip": "idle", "snap": True, "rim": 0.9, "rim_color": "#ff50a0"}, shades(9, 3, (-10, -15, 10, -9))], "fx": [fx("smoke", count=40, area=[14, 4, 6], pos=[0, 0, -8], size=1.8, amount=0.7, color="#180c20", color2="#40204a"), fx("sfx", at=0.6, name="boss_roar", db=-7), fx("shake", at=0.6, dur=2.5, amount=0.06)], "shot": card("The Last Note", "The Song You Can Hold · four of four")}),
    ("field_night", "left", "bhanu", "nada", [("bhanu", "My spear goes straight through it!")], {"fx": [fx("shake", dur=2, amount=0.04)]}),
    ("field_night", "right", "bhanu", "nada", [("nada", "It is made of nobody listening. Keep them singing, Bhanu. Whatever you hear, keep them in time.")], {}),
   ], "4", {"place": 3, "ground": "field_night", "mortal": "nada", "heart": "singers", "heart_name": "The singers", "title": "Do not let the song break", "waves": [[5, 2, 0, 1], [5, 3, 0, 2], [5, 4, 1, 2]]}),
   ("The Last Note", [
    ("field_night", "right", "bhanu:sorrow", "nada", [("bhanu", "They are losing their voices, Nada. I am losing mine."), ("nada", "I know. Rest now. I will take it from here.")], {"shot": card("", ""), "fx": [fx("glow", at="end-1.6", dur=1.6, actor="r", **{"from": 0, "to": 1})]}),
    ("field_night", "wide", None, None, [("narrator", "And he gave it the one note that he had been keeping, the first one, the one that lies under all the others."), ("narrator", "The noise heard itself, and was still.")], {**become("nadatanu"), "actors": become("nadatanu")["actors"] + [{"model": "asura_brute", "name": "noise", "at": [-0.4, 0, -7.5], "yaw": 0, "scale": 1.9, "clip": "idle", "speed": 0.4, "snap": True, "glow_color": "#ffd0e8"}], "fx": become("nadatanu")["fx"] + [fx("glow", at="L2-1.5", dur=2.0, actor="noise", **{"from": 0, "to": 1}), fx("hide", at="L2+0.6", actor="noise"), fx("souls", at="L2+0.3", dur=4, pos=[-0.4, 0, -7.5], area=[4, 6, 3], count=320, color="#ffc0e0", color2="#fff0d8", size=0.13), fx("sfx", at="L2+0.4", name="foe_dissolve", db=-6)], "shot": {"music": "awakening"}}),
    ("field_spring", "left", "bhanu", "nadatanu", [("bhanu", "Your hands are turning into light. Nada, stop it. You said that you would come when I called. How am I to call you now?")], {"shot": {"music": "vaikuntha"}}),
    ("field_spring", "right", "bhanu:sorrow", "nadatanu:bless", [("nadatanu", "Listen to someone, Bhanu. All the way to the end. I will be there before they have finished.")], {"fx": [fx("glow", at="L1e-0.6", dur=3.4, actor="r", **{"from": 0, "to": 0.5}), fx("souls", at="L1e", dur=4, pos=[0.7, 0, 0], area=[2.4, 4, 2.4], count=130, color="#ff90c8", color2="#ffd8a0", size=0.045)], "shot": {"dur": 7.5, "fade_out": 0.8, "fade_out_color": "#fff0f4"}}),
    ("village_morning", "wide", "bhanu", "sumati:bless", [("narrator", "Bhanu carried the harp home to Sumati. She laid her hand upon the wood."), ("sumati", "He is still humming.")], {"actors": [prop("ea_harp", 0.05, 0.25, -20)], "fx": [fx("motes", count=130, area=[8, 5, 7], color="#ffb0d8", color2="#ffe0a0")], "shot": {"fade_in": 0.8, "fade_in_color": "#fff0f4"}}),
   ], "4b")]},
 {"form": "halayogi", "teller": "raja", "name": "Pratap, who was a king, and then his pupil", "call": "It is a short story. He did not like long ones. Shall I?", "done": "I still bring my own lunch.",
  "title": "The King Who Held the Plough", "note": "Halayogi, as a teacher", "chapters": [
   ("The King Who Held the Plough", [
    ("field_dusk", "wide", "raja", "hala", [("narrator", "In a third breath he was a ploughman, already old, with one small field. A king's new road was to go straight through it."), ("raja", "Old man, do you know who I am?")], {"actors": [prop("ea_plough", 2.5, -0.9, 160)], "shot": card("The King Who Held the Plough", "Halayogi · a short tale")}),
    ("field_dusk", "right", "raja", "hala", [("hala", "Someone who is standing in my furrow. Do you know who you are?")], {}),
    ("field_dusk", "left", "raja", "hala", [("raja", "I am Pratap. All of this is mine, from here to the sea.")], {}),
    ("field_dusk", "right", "raja", "hala:bless", [("hala", "Then you will want to look after it. Take the other handle.")], {}),
    ("field_dusk", "far", "raja", "hala", [("narrator", "The king laughed, and took the handle. By noon he was not laughing."), ("narrator", "By evening he had turned the plough aside, all by himself, for the nest of a lark. And he did not know why his eyes were wet.")], {"actors": [prop("ea_plough", 0.0, 1.0, 180)]}),
    ("field_dusk", "two", "raja", "hala", [("hala", "The king in you says: mine. The hand that works only says: here. Which of the two was happy today?"), ("raja", "Teacher. May I come back tomorrow?"), ("hala", "Bring your own lunch.")], {}),
    ("field_spring", "leave", "raja:bless", None, [("narrator", "The road goes round that field. It still does, and travellers wonder at the bend."), ("narrator", "One spring the old man was gone. The plough stood waiting in the furrow, and a king took hold of it.")], {"actors": [prop("ea_plough", 1.5, -0.5, 150)], "fx": [fx("petals", count=90, area=[14, 8, 11], color="#ffe0a0", color2="#fff4e0")]}),
   ])]},
]
COUNT = ["one", "two", "three", "four", "five", "six", "seven", "eight"]
lives, tales = [], {}
for l in LIVES:
    ids = []
    n = len(l["chapters"]); plain = 0
    for k, c in enumerate(l["chapters"]):
        title, chapter = c[:2]; plain += len(c) == 2
        key = c[2] if len(c) > 2 else str(plain)          # the keys of the first four chapters are kept, since save files hold them
        i = f"life_{l['form']}_{key}"; ids.append({"id": i, "title": title, **({"battle": c[3]} if len(c) > 3 else {})}); tales[i] = {"shots": life(f"li_{l['form'][:2]}{key}", chapter)}
        if n > 1: tales[i]["shots"][0]["title"].update(text=title, sub=f"{l['title']}  ·  {COUNT[k]} of {COUNT[n - 1]}")
    lives.append({**{k: l[k] for k in ("form", "teller", "name", "call", "done", "title", "note")}, "chapters": ids})
# after the ending: the forms have gone home into the One, and a mother and a wife ask for theirs
tales["life_home"] = {"shots": life("li_home", [
    ("lamp_town", "wide", "ila", W2, [("ila", "They say that you all went back into him, all twenty-four. Then tell me, where is my boy?")], {"actors": [{"model": "charu", "at": [-1.9, 0, -0.5], "yaw": 60, "clip": "idle", "snap": True, "rim": 0.35}], "shot": card("Where the Wave Goes", "one more evening")}),
    ("lamp_town", "right", "ila", W2 + ":bless", [(P, "Where he always was, Mother. A wave goes home to the sea. It does not stop being water.")], {}),
    ("lamp_town", "left", "ila", W2, [("ila", "Hm. You do have his eyes. Have you eaten?")], {}),
    ("lamp_town", "two", "charu", W2, [("charu", "You are late, lamplighter."), (P, "The road was dark, Charu. I had to light it.")], {}),
    ("lamp_night", "leave", "charu:bless", W2 + ":bless", [("narrator", "And that night, all the lamps in the town leaned the same way.")], {"actors": [{"model": "ila", "at": [-1.8, 0, -0.6], "yaw": 60, "clip": "bless", "snap": True, "rim": 0.35}, {"model": "arun", "at": [2.4, 0, 0.3], "yaw": -70, "clip": "bless", "snap": True, "rim": 0.35}], "fx": [fx("motes", count=170, area=[16, 6, 12], color="#ffd080"), fx("sfx", at=1, name="heal", db=-8)]}),
])}

# ---- the eight-armed form is sudurlabha: how he goes among people, and the two who were ripe to see him as he is
def shown(a, more=()):      # the traveller is there until the light takes him, and then the one the sages wait for
    return {"actors": [{"model": P, "name": "him", "at": [0.75, 0, -0.5], "yaw": -24, "clip": "bless", "snap": True, "rim": 0.75, "rim_color": "#ffd080", "glow_color": "#fff0c8"}, *a],
            "fx": [fx("glow", at=0, dur=3.4, ease="out", actor="him", **{"from": 1, "to": 0}), fx("flash", dur=1.4, amount=0.9, color="#fff0d0"), fx("halo", pos=[0.75, 1.75, -1.6], size=6.5, amount=0.9, rise=2), fx("light", pos=[0.4, 2.2, 1.6], energy=6, range=14, rise=1.5, color="#ffdca0"),
                   fx("motes", count=260, area=[14, 8, 11], color="#ffe0a0", color2="#c0c8ff"), fx("petals", count=120, area=[14, 8, 11], color="#ffd070", color2="#fff4e0"), fx("sfx", name="awaken"), *more]}
turning = {"fx": [fx("glow", at="end-2.2", dur=2.2, actor="r", **{"from": 0, "to": 1}), fx("gather", at="end-2.8", dur=2.8, pos=[0.72, 1.3, 0], area=[8, 5, 8], count=300, color="#ffd070", color2="#fff4e0")]}
STONE = {"model": "vn_stone", "at": [1.75, 0, -1.3], "yaw": -25}
reveal = lambda c, t, sub: {"shot": {"cam": c, "tail": 1.4, "title": {"text": t, "sub": sub, "at": 1.6, "dur": 5.0, "place": "top"}}}
tales["sudurlabha"] = {"shots": life("su", [
    ("dawn_void", "one", P + ":bless", None, [("narrator", "The sages have a word for this form of his: sudurlabha. Very hard to come by."), ("narrator", "Some sit a thousand years for one glimpse of it, and the devas themselves go on longing.")], {"music": "vaikuntha", "shot": {"cam": cam([2.4, 1.0, 5.4], [1.0, 1.5, 3.7], [0, 1.6, 0], [0, 1.6, 0], (44, 38)), "title": {"text": "Sudurlabha", "sub": "very hard to behold", "at": 0.5, "dur": 5.0, "place": "top"}}, "fx": [fx("halo", pos=[0, 1.7, -1.2], size=5, amount=0.7, rise=2)]}),
    ("dawn_void", "wide", P + ":idle", None, [(P, "Whoever is weeping did not ask to be dazzled. They asked to be heard.")], {"shot": {"cam": cam([-1.1, 1.5, 2.9], [-0.5, 1.65, 2.1], [0, 1.66, 0], [0, 1.7, 0], (38, 32))}, "fx": [fx("glow", at="end-2.0", dur=2.0, actor="l", **{"from": 0, "to": 1}), fx("gather", at="end-2.6", dur=2.6, pos=[0, 1.3, 0], area=[8, 5, 8], count=260, color="#ffd070", color2="#fff4e0")]}),
    ("earth_green", "leave", W2 + ":idle", None, [("narrator", "So among people he goes as a traveller, with two hands and a dusty cloth. When one of them needs more than that, one form comes, the one that fits."), ("narrator", "Most of them will never know who it was that stopped to listen.")], {"fx": [fx("glow", at=0, dur=1.8, ease="out", actor="l", **{"from": 1, "to": 0})]}),
])}
tales["darshan_vanapura"] = {"shots": life("dv", [
    ("village_dusk", "wide", "vriddha", W2, [("narrator", "When the drums had gone home, the keeper of the stones was still sitting by the fourth."), ("vriddha", "Ninety years I have cut letters. Lately I read the spaces between them. That is where the story is.")], {"actors": [STONE], "shot": {**card("What the Keeper Saw", "in Vanapura, the City of Groves")}}),
    ("village_dusk", "left", "vriddha", W2, [("vriddha", "You have walked my streets for days, traveller, and the dust has not once stuck to you.")], {}),
    ("village_dusk", "right", "vriddha", W2, [(W2, "And what do you make of that, keeper?")], {}),
    ("village_dusk", "left", "vriddha", W2, [("vriddha", "Nothing. All my life I wanted things to be true. I am too old to want. I only look.")], {}),
    ("village_dusk", "right", "vriddha", W2, [(W2, "Then look.")], turning),
    ("village_dusk", "wide", None, None, [("narrator", "The devas had longed for this, and were told to wait. It was given to an old man who had stopped asking.")], {**shown([{"model": "vriddha", "at": [-1.5, 0, 0.9], "yaw": 130, "clip": "sorrow", "snap": True, "rim": 0.5}]), **reveal(cam([-3.4, 1.7, 7.0], [-2.4, 1.75, 5.9], [-0.1, 1.15, 0], [0.0, 1.25, 0], (46, 42)), "Darshan", "the beholding")}),
    ("village_dusk", "two", "vriddha:bless", W2, [("vriddha", "So it is you who has been reading my stones."), (W2, "Every one. There is a mistake in the second. I am fond of it.")], {}),
    ("village_dusk", "leave", "vriddha:bless", None, [("narrator", "He never cut a word of it on any stone. When they asked what he had seen, he said: a traveller. And he went on smiling until spring.")], {"actors": [STONE]}),
])}
tales["darshan_nadipura"] = {"shots": life("dn", [
    ("moon_lake", "wide", "ritambhara", W2, [("narrator", "The last light had gone out to sea, and she had not moved from her step."), ("ritambhara", "Forty years ago I asked this river to show me God. It said: water. So I stayed, to learn to hear better.")], {"shot": {**card("What the River Had Been Saying", "in Nadipura, the City of Ferries")}}),
    ("moon_lake", "right", "ritambhara", W2, [(W2, "All these days you have never asked me who I am.")], {}),
    ("moon_lake", "left", "ritambhara", W2, [("ritambhara", "One does not ask the sea whether it is wet. Sit, child. It must be lonely, to be loved by so many and recognised by none.")], {}),
    ("moon_lake", "right", "ritambhara", W2, [(W2, "Close your eyes, mother. And now do not.")], turning),
    ("moon_lake", "wide", None, None, [("narrator", "What sages have burned a thousand years to glimpse was sitting up late with an old woman, by the water.")], {**shown([{"model": "ritambhara", "at": [-1.5, 0, 0.9], "yaw": 130, "clip": "bless", "snap": True, "rim": 0.5}]), **reveal(cam([-3.4, 1.7, 7.0], [-2.4, 1.75, 5.9], [-0.1, 1.15, 0], [0.0, 1.25, 0], (46, 42)), "Darshan", "the beholding")}),
    ("moon_lake", "left", "ritambhara:bless", P, [("ritambhara", "Yes. That is what the water was trying to say.")], {}),
    ("moon_lake", "leave", "ritambhara:bless", None, [("narrator", "In the morning she was on her step again. She told no one, and no one asked. She was only an old woman looking at a river, and she was seeing it for the first time.")], {}),
])}

tales["darshan_dhanyapura"] = {"shots": life("dd", [
    ("field_rest", "wide", "unmesha:sorrow", W2, [("narrator", "The Long Table was cleared. But someone was still down in the stubble, on his knees, in the dark."), ("unmesha", "Sixty years I have lived on what the reapers drop. One grain, and then the next. It keeps the hands honest.")], {"shot": {**card("What the Blind Man Saw", "in Dhanyapura, the City of One Table")}}),
    ("field_rest", "right", "unmesha", W2, [(W2, "And how do you find them, without a light?")], {}),
    ("field_rest", "left", "unmesha", W2, [("unmesha", "I was born without one. I do not look for them. I wait until I know where they are. And you, traveller: you step upon the straw, and the straw does not break. For days I have wondered how to mention it politely.")], {}),
    ("field_rest", "right", "unmesha", W2, [(W2, "Put down the bag for a moment, grandfather. And look.")], turning),
    ("field_rest", "wide", None, None, [("narrator", "He had never seen a face, or a field, or the sun. He had nothing to compare it with. And so he saw it as it is.")], {**shown([{"model": "unmesha", "at": [-1.5, 0, 0.9], "yaw": 130, "clip": "bless", "snap": True, "rim": 0.5}]), **reveal(cam([-3.4, 1.7, 7.0], [-2.4, 1.75, 5.9], [-0.1, 1.15, 0], [0.0, 1.25, 0], (46, 42)), "Darshan", "the beholding")}),
    ("field_rest", "two", "unmesha:bless", W2, [("unmesha", "So that is what they mean, when they say: morning."), (W2, "Shall I leave you your eyes?"), ("unmesha", "What would I look at, after that? Leave me the grains. I know now whose hand they fall from.")], {}),
    ("field_spring", "leave", "unmesha:bless", None, [("narrator", "In the morning he was blind again, and gleaning, and in excellent spirits. He told no one. They only noticed that he had begun to wish each grain good day.")], {}),
])}

tales["darshan_animishapura"] = {"shots": life("da", [
    ("svarga_night", "wide", "nimila", W2, [("narrator", "All the lamps of heaven were burning again, and ten thousand eyes were open, looking out for him. He walked past them with a bag on his shoulder."), ("nimila", "You have come by the swan. I heard it set you down as if you weighed nothing at all. Or as if you weighed everything.")], {"shot": {**card("What the Closed Eyes Saw", "in Animishapura, the City That Does Not Blink")}}),
    ("svarga_night", "right", "nimila", W2, [(W2, "They tell me that you are the only one here who sleeps, grandmother.")], {}),
    ("svarga_night", "left", "nimila", W2, [("nimila", "Sleeps! I closed my eyes nine ages ago. Everybody was staring so hard. I thought that he might be shy.")], {}),
    ("svarga_night", "right", "nimila", W2, [(W2, "And has he come?"), ("nimila", "He has been sitting beside me for some time, I think.")], turning),
    ("svarga_night", "wide", None, None, [("narrator", "The devas long for this form, and never close their eyes, so as not to miss it. And she saw it without opening hers.")], {**shown([{"model": "nimila", "at": [-1.5, 0, 0.9], "yaw": 130, "clip": "bless", "snap": True, "rim": 0.5}]), **reveal(cam([-3.4, 1.7, 7.0], [-2.4, 1.75, 5.9], [-0.1, 1.15, 0], [0.0, 1.25, 0], (46, 42)), "Darshan", "the beholding")}),
    ("svarga_night", "two", "nimila:bless", P, [("nimila", "There you are. No, do not say anything. I only wished to know whether you were tired too."), (P, "A little.")], {}),
    ("svarga_day", "leave", "nimila", None, [("narrator", "In the morning the watch asked her if anyone had gone by. Only a traveller, she said. And she moved over a little on her stone, as one does for someone.")], {}),
])}

for sh in tales["darshan_animishapura"]["shots"][:-1]:      # the lamps burn
    sh["fx"] += [fx("halo", pos=[x, 2.55, z], size=1.1, amount=0.9, rise=0.1) for x, z in ((-3.6, -2.6), (3.9, -3.2))] + [fx("halo", pos=[-13, y, -46], size=r, amount=0.6, rise=0.1) for y, r in ((5, 17), (11, 13), (16, 8))]

# he has kept silent for sixty years, and he keeps silent now: it is the mountain that answers
tales["darshan_shikharapura"] = {"shots": life("ds", [
    ("peak_night", "wide", "nihshabda", W2, [("narrator", "The horns were still. Beyond the gorge, upon the needle, someone was still awake who had not blown one.")], {"shot": {**card("What the Silent Man Heard", "in Shikharapura, the City That Answers")}}),
    ("peak_night", "right", "nihshabda", W2, [(W2, "Sixty years, grandfather. Everyone here calls, and waits for the answer. And you?")], {}),
    ("peak_night", "left", "nihshabda", W2, [("narrator", "The old man put a finger to his lips. Then he pointed: not at the mountain. At the traveller.")], {}),
    ("peak_night", "right", "nihshabda", W2, [(W2, "Yes. You were the only one who asked who it is that answers.")], turning),
    ("peak_night", "wide", None, None, [("narrator", "So that was the one note more. It had been there every time. People had only been too glad of their own voice to notice.")], {**shown([{"model": "nihshabda", "at": [-1.5, 0, 0.9], "yaw": 130, "clip": "bless", "snap": True, "rim": 0.5}]), **reveal(cam([-3.4, 1.7, 7.0], [-2.4, 1.75, 5.9], [-0.1, 1.15, 0], [0.0, 1.25, 0], (46, 42)), "Darshan", "the beholding")}),
    ("peak_night", "two", "nihshabda:bless", P, [("nihshabda", "Oh."), (P, "That was very well said.")], {}),
    ("peak_dawn", "leave", "nihshabda:bless", None, [("narrator", "It was the only word that he spoke in sixty years, and nobody else heard it. In the morning they brought him tea. He was listening, as always. But now he was smiling, like someone who has been answered.")], {}),
])}

# every bridge is built from two sides: she has kept the one end clean, and he comes from the other
tales["darshan_setupura"] = {"shots": life("db", [
    ("setu_night", "wide", "setuka", W2, [("narrator", "The bridge ends there. Someone was sweeping the last step.")], {"shot": {**card("Who Comes from the Other Side", "in Setupura, the City Between")}}),
    ("setu_night", "left", "setuka", W2, [("setuka", "They say that it leads nowhere.")], {}),
    ("setu_night", "right", "setuka", W2, [(W2, "For whom do you sweep it?")], {}),
    ("setu_night", "left", "setuka", W2, [("setuka", "Every bridge is built from both sides. I only keep ours clean.")], {}),
    ("setu_night", "wide", None, None, [("narrator", "And out there, where no bridge was, someone came toward her.")], {**shown([{"model": "setuka", "at": [-1.5, 0, 0.9], "yaw": 130, "clip": "bless", "snap": True, "rim": 0.5}]), **reveal(cam([-3.4, 1.7, 7.0], [-2.4, 1.75, 5.9], [-0.1, 1.15, 0], [0.0, 1.25, 0], (46, 42)), "Darshan", "the beholding")}),
    ("setu_night", "two", "setuka:bless", P, [(P, "I have been building too. You swept so well that I could find the way."), ("setuka", "There is sand on your feet.")], {}),
    ("setu_dawn", "leave", "setuka", None, [("narrator", "In the morning it was swept again. She was expecting nobody. She was humming.")], {}),
])}

# ---- Anapaya, his consort: he goes, and she is why someone still dares to call
A = "anapaya"
tales["anapaya"] = {"shots": life("an", [
    ("vk_court", "wide", A, P, [(A, "You have dust on your feet again. Good. I was afraid that they might stop asking.")], {"music": "vaikuntha", "shot": {**card("Anapaya", "she who is never apart")}, "fx": [fx("motes", count=160, area=[14, 7, 11], color="#ffd0b0", color2="#fff0d8")]}),
    ("vk_court", "right", A, P, [(P, "Every time the gate closes behind me I think: now I have left her.")], {}),
    ("vk_court", "left", A, P, [(A, "And every time you find me there before you. In the woman who shares her last bread. In the hand that does not let go.")], {}),
    ("vk_court", "right", A, P, [(P, "The sages have counted my forms. No one has ever counted yours.")], {}),
    ("vk_court", "left", A, P, [(A, "There is nothing to count. I have only the one. I stay."), (A, "They think that it begins when you come. But before anyone can call, they must believe, for one breath, that they will be heard. That breath is me.")], {}),
    ("vk_court", "two", A + ":bless", P, [(P, "They ask me who you are. What shall I tell them?"), (A, "That I am never apart. And when they ask you where I live, do not point at the sky.")], {}),
    ("vk_court", "leave", A + ":bless", P + ":bless", [(A, "Go. Someone is about to call. And if one day the light in front of you goes out, do not turn round. I am holding it.")], {"fx": [fx("motes", count=220, area=[14, 7, 11], color="#ffd0b0", color2="#fff0d8"), fx("halo", pos=[0, 1.7, -1.6], size=6, amount=0.7, rise=2), fx("sfx", at=1, name="heal", db=-8)]}),
])}

for sh in grace["shots"][:2]:        # further up the beach, away from the Earth-Heart
    sh["cam"] = slope(sh["cam"])
    for v in [sh["cam"][k] for k in ("from", "to", "look_from", "look_to")] + [a["at"] for a in sh["actors"]]: v[0] += 3.4; v[2] += 4.5
    for f in sh["fx"]:
        if "pos" in f or "area" in f: q = f.get("pos", [0, 0, 0]); f["pos"] = [q[0] + 3.4, q[1], q[2] + 4.5]; f["snap"] = True
kept = json.load(open(f"{R}/story.json")); from_finale = lambda k: k.startswith("fin_") or k in ("last_field", "last_wheel", "field_dawn", "town_dawn")      # the last battle: tools/write_finale.py
story = {"_about": "Written by tools/write_story.py. Same format as cutscenes.json, which it adds to.", "teachings": index, "lives": lives, "cutscenes": {"creation": creation, "grace": grace, **teach, **tales}, "sets": sets}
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
 (4, "hima", "Hima", "hima", "He ate the snow off the mountain. Our spring has been silent for nine years.", "Hush. Listen. Water."),
 (4, "bir", "Bir", "bir", "I carried the sick up here to be safe. I could not carry them all.", "You carried the rest. Then I can put this down."),
 (4, "chhoti", "Chhoti", "chhoti", "I told my little sister that the thunder was only a hungry stomach. I was right.", "I will tell her it has eaten now, and gone to sleep."),
 (5, "vanika", "Vanika, a gardener", "deva", "I knew every flower here by name. I am forgetting the names.", "Night jasmine. Sky lotus. I have them. I have them all."),
 (5, "madhu", "Madhu, a singer", "deva", "They did not take my voice. They took the reason for it.", "Give me a moment. There is a song coming."),
 (5, "soma", "Soma, a cupbearer", "deva", "I poured out the last light to a wounded friend. It was not enough.", "Our friend stands up! It was enough. It was only slow."),
 (6, "dvara", "Dvara, a gatekeeper", "dvara", "I opened the gate. It called to me in my mother's voice.", "I will keep it still. And I will know her true voice now."),
 (6, "vira", "Vira, a guard", "viradeva", "I dropped my spear and ran. No one has said so. Everyone knows.", "Then let me stand here, at the place I ran from."),
 (6, "usha", "Usha, a lamplighter", "usha", "A thousand lamps, and each one I lit they blew out laughing.", "A thousand and one."),
 (7, "megha", "Megha, a cloud-mason", "deva", "I built this bridge so that no one would be alone. It broke under those who trusted it.", "It holds. Come across. Come, it holds."),
 (7, "pavan", "Pavan, a messenger", "deva", "I carried one message all this way: we need you. Then I forgot to whom.", "To you. It was to you."),
 (7, "lost_boy", "A boy who will not say his name", "kanu", "I was looking for my grandfather. They said that he went up. So I climbed.", "He is not here, is he? But I am not afraid now."),
 (8, "rishi", "Atri, a teacher", "devan", "I taught them to say light, light, light. In the dark the word was no use at all.", "Now I shall teach them to strike a flame."),
 (8, "rani", "Rani, of the court", "deva", "I bowed to Tamoraja. I told myself it was to keep the others safe.", "I will say it aloud, to all of them. Then I will help them mend the roof."),
 (8, "deepa", "Deepa, the last lamp", "meera", "I am the last. If I close my eyes, there is no one left who remembers the sun.", "You remember it too. Then I may sleep a little."),
]
json.dump([{"id": i, "stage": s, "name": n, "model": m, "grief": g, "thanks": t} for s, i, n, m, g, t in W], open(f"{R}/people.json", "w"), indent=1, ensure_ascii=False)
json.dump({"id": "lavanyamayi", "name": "Lavanyamayi", "meaning": "She Who Is Made of Grace", "stage": 0, "index": 25, "skin": "#c78a60", "cloth": "#8c1140", "sash": "#e2456f", "power": "Enchantment", "kind": "enchant", "line": "Look at me, and remember what you were before you were afraid."}, open(f"{R}/uncounted.json", "w"), indent=1)

# ---- why each form came: a cutscene before (need_*) and after (after_*) every battle
who = {i: dict(stage=st, name=n, model=m, grief=g, thanks=t) for st, i, n, m, g, t in W}
forms = {f["id"]: f for f in json.load(open(f"{R}/avatars.json"))}
place = {s["index"]: s["realm"] + "_" + s["id"] for s in json.load(open(f"{R}/stages.json"))}
def halves(text):       # two breaths instead of one long line
    parts = re.split(r"(?<=[.?!]) ", text); best = min(range(1, len(parts) + 1), key=lambda k: abs(len(" ".join(parts[:k])) - len(text) / 2))
    return [x for x in (" ".join(parts[:best]), " ".join(parts[best:])) if x]
extra = {}
for k, (form, title, pid, need, after, farewell) in enumerate(LEGENDS):
    f, q = forms[form], who[pid]; st = place[f["stage"]]; assert f["index"] == k + 1 and q["stage"] == f["stage"]
    ox, _, oz = OFF.get(st, [0, 0, 0]); z = 4.4 + oz; m = q["model"]; small = 0.68 if m in ("kanu", "chhoti") else 1.0; side = -1 if k % 2 else 1
    at = lambda x, y, zz: [round(x * side + ox, 2), y, round(zz + z, 2)]
    knee = m in ("meera", "amma", "kanu", "devan", "raghu", "hima", "bir", "chhoti"); eye = (0.95 if knee else 1.55) * (0.8 if small < 1 else 1)
    him = lambda x, zz, yaw, clip="bless", **o: {"model": form, "at": at(x, 0, zz), "yaw": yaw * side, "clip": clip, "snap": True, "rim": 0.5, **o}
    one = lambda x, zz, yaw, clip, **o: {"model": m, "name": "soul", "at": at(x, 0, zz), "yaw": yaw * side, "clip": clip, "snap": True, "rim": 0.35, "scale": small, **o}
    dark = {**shades(7, 11 + k, (-8, -7, 8, -2.5)), "rim": 0.7}
    smoke = fx("smoke", count=44, area=[16, 3, 6], pos=[ox, 0, oz - 3], size=1.6, amount=0.75, color="#140f1c", color2="#34263e")
    n1 = [L(f"need_{form}_{i + 1}", "narrator", x, 1.6 if i == 0 else 0.4) for i, x in enumerate(halves(need))]
    a1 = [L(f"after_{form}_{i + 3}", "narrator", x, 0.6 if i == 0 else 0.4) for i, x in enumerate(halves(after))]
    extra[f"need_{form}"] = {"shots": [
        {"set": st, "music": "earth" if f["stage"] < 5 else "svarga", "dur": 7, "fade_in": 0.6, "cam": cam(at(3.4, 1.5, 6.6), at(1.7, eye + 0.2, 4.4), at(0, eye + 0.5, -1), at(0, eye + 0.1, 0), (46, 38), ease="inout"),
         "title": {"text": title, "sub": f"for {q['name']}", "at": 0.4, "dur": 4.6, "place": "top"}, "actors": [one(0, 0, 20, "sorrow" if knee else "idle"), dark], "lines": n1, "fx": [smoke, fx("sfx", at=0.4, name="foe_spawn", db=-8)]},
        {"set": st, "dur": 5, "fade_out": 0.5, "cam": cam(at(-1.2, eye + 0.1, 2.9), at(-0.6, eye, 2.1), at(0.1, eye, 0), at(0.05, eye - 0.02, 0), (38, 33)),
         "actors": [one(0, 0, -18, "sorrow" if knee else "idle"), dark, {"model": W2, "at": at(1.5, 0, -2.6), "yaw": -25 * side, "clip": "idle", "snap": True, "rim": 0.45}], "lines": [L(f"grief_{pid}", pid, q["grief"], 0.5)],
         "fx": [smoke, fx("halo", at=1.2, pos=at(1.5, 1.7, -3.4), size=2.4, amount=0.25, rise=2.5)]}]}
    extra[f"after_{form}"] = {"shots": [
        {"set": st, "music": "vaikuntha", "dur": 6, "fade_in": 0.6, "cam": cam(at(-1.7, 1.5, 4.2), at(-1.0, 1.55, 3.3), at(0.2, 1.35, 0), at(0.15, 1.4, 0), (42, 37)),
         "actors": [one(-0.85, 0.1, 62, "bless" if m not in ("deva", "dvara", "usha", "viradeva") else "idle"), him(0.8, -0.1, -48)],
         "lines": [L(f"thanks_{pid}", pid, q["thanks"], 0.7), L(f"after_{form}_1", form, farewell)], "fx": [fx("motes", count=90, area=[10, 5, 8], pos=at(0, 0, 0)), fx("halo", pos=at(0.8, 1.7, -1.0), size=3.4, amount=0.4, rise=2)]},
        {"set": st, "dur": 7, "fade_out": 0.9, "fade_out_color": "#fff4dc", "cam": cam(at(1.0, 1.3, 4.4), at(1.9, 2.4, 8.2), at(0, 1.3, 0), at(0, 1.7, -1), (42, 48)),
         "actors": [one(-0.85, 0.1, 40, "bless" if m not in ("deva", "dvara", "usha", "viradeva") else "idle"), him(0.8, -0.1, -10, name="form", glow_color="#fff0c8")], "lines": a1,
         "fx": [fx("glow", at="end-3.4", dur=2.4, actor="form", **{"from": 0, "to": 1}), fx("hide", at="end-1.0", actor="form"), fx("souls", at="end-1.2", dur=1.2, pos=at(0.8, 0, -0.1), area=[2, 4, 2], count=160, color=f["sash"], color2="#fff0d0", size=0.07),
                fx("motes", count=110, area=[14, 6, 11], pos=at(0, 0, 0)), fx("petals", count=70, area=[14, 8, 11], pos=at(0, 0, 0), color="#ffd0b0", color2="#fff0e0"), fx("sfx", at=1.0, name="heal", db=-9)]}]}
    if st == "earth_shore":
        for sh in extra[f"need_{form}"]["shots"] + extra[f"after_{form}"]["shots"]: sh["cam"] = slope(sh["cam"])

# ---- the form of all forms, when the last light is gone from the court
C = json.load(open(f"{R}/cutscenes.json"))["cutscenes"]
ring = next(a for a in C["ending"]["shots"][3]["actors"] if a.get("forms"))
V = "vishvarupa"
extra["vishvarupa"] = {"shots": [
    {"set": "court_boss", "music": "boss", "dur": 7, "fade_in": 0.5, "cam": cam([2.2, 0.5, 2.6], [1.2, 0.7, 0.6], [0, 2.4, -6], [0, 3.2, -6], (50, 46), snap=True),
     "actors": [{"model": "tamoraja", "at": [0, 0, -6], "yaw": 0, "rim": 1.0, "rim_color": "#a060ff", "snap": True, "speed": 0.6}],
     "lines": [L("vi_01", "tamoraja", "I have drunk every lamp in heaven. There is no light left anywhere but you. So come, and be the last.", 0.8)],
     "fx": [fx("smoke", count=80, area=[16, 6, 10], pos=[0, 0, -7], size=2.0, amount=0.8, color="#06040c", color2="#20143a"), fx("shake", at=0.6, dur=3, amount=0.08), fx("sfx", at=0.4, name="boss_roar", db=-3)]},
    {"set": "court_boss", "dur": 7, "cam": cam([-1.3, 1.5, 2.6], [-0.5, 1.75, 0.9], [0.3, 1.7, -1.4], [0.3, 1.78, -1.4], (40, 32), snap=True),
     "actors": [{"model": P, "name": "him", "at": [0.3, 0, -1.4], "yaw": 6, "clip": "idle", "rim": 0.8, "snap": True, "glow_color": "#fff0c8"}],
     "lines": [L("vi_02", P, "You have looked for me behind one face after another.", 0.6), L("vi_03", P, "Now look at all of them.")],
     "fx": [fx("glow", at="end-2.6", dur=2.6, actor="him", **{"from": 0, "to": 1}), fx("gather", at="end-3.2", dur=3.2, pos=[0.3, 1.4, -1.4], area=[10, 7, 10], count=420, color="#ffd070", color2="#c0a0ff"), fx("flash", at="end-0.25", dur=1.2, amount=1.0, color="#fff6e0"), fx("sfx", at="end-2.8", name="awaken"), fx("shake", at="end-2.4", dur=2.4, amount=0.07)]},
    {"set": "void_stars", "music": "awakening", "dur": 11, "cam": {"orbit": {"center": [0, 0, 0], "radius": [10.5, 15.5], "deg": [-34, 10], "height": [0.8, 3.4]}, "look_from": [0, 4.6, 0], "look_to": [0, 4.9, 0], "fov": [46, 48], "ease": "out"},
     "title": {"text": "VISHVARUPA", "sub": "The Form of All Forms", "at": 1.0, "dur": 6.0, "place": "low"},
     "actors": [{"model": V, "name": "all", "at": [0, 0, 0], "yaw": 0, "scale": 3.4, "clip": "bless", "speed": 0.5, "rim": 0.6, "rim_color": "#ffd080", "glow_color": "#fff0c8"}],
     "lines": [L("vi_04", "narrator", "And he held nothing back.", 1.0), L("vi_05", "narrator", "In that one body were the forest and the shore, the field and the mountain, the sun and all the other suns. Everyone who had ever called to him was there, and no one was missing.")],
     "fx": [fx("glow", at=0, dur=2.6, ease="out", actor="all", **{"from": 1, "to": 0}), fx("flash", at=0, dur=1.2, amount=1.0, color="#fff6e0"), fx("halo", pos=[0, 5.4, -3], size=17, amount=0.7, rise=3), fx("light", pos=[0, 7, 9], energy=9, range=30, rise=2), fx("motes", count=420, area=[40, 24, 40], pos=[0, 0, 0], size=0.12, color="#ffe0a0", color2="#b0b8ff"), fx("burst", dur=4, pos=[0, 4.5, 0], area=[20, 14, 20], count=420, size=0.18), fx("shake", dur=1.6, amount=0.08)]},
    {"set": "void_stars", "dur": 9, "cam": cam([0.6, 6.3, 6.0], [0.2, 6.2, 4.2], [0, 5.9, 0], [0, 5.9, 0], (44, 38)),
     "actors": [{"model": V, "at": [0, 0, 0], "yaw": 0, "scale": 3.4, "clip": "idle", "speed": 0.5, "rim": 0.6, "rim_color": "#ffd080"}],
     "lines": [L("vi_06", "narrator", "The lamp was there, and the root, and the leaping deer. The ferry and the crane, the plough and the seed. Twenty-four fires upon one wheel, and he the wheel.", 0.6)],
     "fx": [fx("motes", count=260, area=[16, 14, 14], color="#ffe0a0", color2="#ffffff"), fx("halo", pos=[0, 5.6, -3], size=12, amount=0.6, rise=1), fx("light", pos=[1, 7, 7], energy=6, range=22, rise=0.5)]},
    {"set": "court_boss", "dur": 9, "fade_out": 0.8, "cam": cam([-3.4, 1.0, 6.5], [-2.4, 1.5, 7.4], [0.2, 3.6, -5], [0.2, 3.9, -5], (62, 62), snap=True),
     "actors": [{"model": V, "at": [1.6, 0, -8.5], "yaw": -14, "scale": 3.1, "clip": "bless", "speed": 0.5, "rim": 0.7, "rim_color": "#ffd080", "snap": True}, {"model": "tamoraja", "at": [-2.6, 0, -2.0], "yaw": 160, "scale": 0.62, "rim": 1.0, "rim_color": "#a060ff", "snap": True, "speed": 0.5}],
     "lines": [L("vi_07", "tamoraja", "So many eyes. And not one of them is angry.", 0.7), L("vi_08", V, "Do not be afraid. I am the end of the night, and I have come for you as well.")],
     "fx": [fx("motes", count=200, area=[20, 10, 14], pos=[0, 0, -4], color="#ffe0a0"), fx("light", pos=[0, 6, -2], color="#ffe0a0", energy=8, range=26, rise=1), fx("halo", pos=[1.6, 5.2, -11], size=13, amount=0.7, rise=1)]},
]}
story["cutscenes"].update(extra)
story["cutscenes"].update({k: v for k, v in kept["cutscenes"].items() if from_finale(k)}); story["sets"].update({k: v for k, v in kept["sets"].items() if from_finale(k)})
open(f"{R}/story.json", "w").write(dump(story) + "\n")
json.dump([{"form": f, "title": t, "person": p, "need": n, "after": a, "farewell": b} for f, t, p, n, a, b in LEGENDS], open(f"{R}/legends.json", "w"), indent=1, ensure_ascii=False)
json.dump({"arms": ARMS, "mortals": MORTALS}, open(f"{R}/arms.json", "w"), indent=1, ensure_ascii=False)

# ---- the casting sheet for the voices: every spoken line, kept in step with the story
cast_file = os.path.join(R, "..", "tools", "voice_cast.json"); V0 = json.load(open(cast_file)); cast = V0["cast"]
like = lambda a, b: cast.setdefault(a, {**cast[b]})
for f in forms: like(f, P)
like("vishvarupa", P); like(W2, P); like("ritambhara", "amma"); like("vriddha", "devan"); like("unmesha", "devan"); cast.setdefault("shore_f", {**cast["meera"], "tag": "[warmly]", "pitch": 0.98}); cast.setdefault("shore_m", {**cast["raghu"], "tag": "[warmly]", "pitch": 1}); cast.setdefault("anapaya", {**cast["meera"], "tag": "[tender]", "pitch": 1.03}); cast.setdefault("narrator_b", {**cast["meera"], "tag": "[warm]", "pitch": 1}); like("nimila", "amma"); like("nihshabda", "devan"); like("setuka", "amma"); like("teacher", "devan"); like("city_king", "raja")
for i, q in who.items():
    like(i, q["model"] if q["model"] not in ("deva", "dvara", "usha", "viradeva") else ("gardener" if i in ("vanika", "madhu", "usha", "rani", "megha") else "gatekeeper"))
old = V0["lines"]; new = {k: v for k, v in old.items() if not k.startswith(("li_", "su_", "dv_", "dn_", "dd_", "da_", "ds_", "db_", "an_", "need_", "after_", "grief_", "thanks_", "vi_"))}
for c, v in story["cutscenes"].items():
    if c.startswith(("life_", "need_", "after_")) or c in ("vishvarupa", "sudurlabha", "darshan_vanapura", "darshan_nadipura", "darshan_dhanyapura", "darshan_animishapura", "darshan_shikharapura", "darshan_setupura", "anapaya"):
        for sh in v["shots"]:
            for l in sh.get("lines", []):
                if l["speaker"] != "sumati": new[l["id"]] = {"speaker": "narrator_b" if l["speaker"] == "narrator" else l["speaker"], "text": l["text"]}      # Sumati speaks with her hands; these scenes have a second narrator
from shores import SHORES
for sh in SHORES: new["sh_" + sh["id"]] = {"speaker": "shore_" + sh["voice"], "text": sh["says"]}      # what is said on the six shores
new["an_hold"] = {"speaker": A, "text": "Not yet, my love. I am holding it."}      # in a battle, when the light goes out
V0["lines"] = new; json.dump(V0, open(cast_file, "w"), indent=1, ensure_ascii=False)
print(len(new), "spoken lines;", sum(not os.path.exists(os.path.join(R, "..", "assets/audio/voice", k + ".ogg")) for k in new), "not recorded")
