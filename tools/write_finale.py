#!/usr/bin/env python3
"""Writes the three films of the last battle (fin_host, fin_merge, fin_dawn) and their sets into data/story.json, and all spoken lines of the
last battle into tools/voice_cast.json. Touches nothing else in the two files. tools/write_story.py keeps what is written here.
Figures by the hundred, flying lights and the hole in the sky are effects of scripts/cutscene/cutscene_host.gd."""
import json, os
T = os.path.dirname(os.path.abspath(__file__)); R = os.path.join(T, '..', 'data')
S = json.load(open(f'{R}/story.json')); BASE = json.load(open(f'{R}/cutscenes.json'))['sets']
def copy(o): return json.loads(json.dumps(o))
def L(i, who, text, at=0.4): return {"id": i, "speaker": who, "text": text, "at": at}
def fx(t, **k): return {"type": t, "at": k.pop("at", 0), **k}
def cam(a, b, la, lb, f=(42, 38), **k): return {"from": a, "to": b, "look_from": la, "look_to": lb, "fov": list(f), **k}
def snd(n, at=0, db=-2, **k): return fx("sfx", name=n, at=at, db=db, **k)
P, V, J, W = "purushottama", "vishvarupa", "jagadantaka", "pathika"

# ---------------------------------------------------------------- the words
LINES = dict(
    fh_01=("narrator", "Long after the last lamp was lit again, the ground began to shake, and did not stop."),
    fh_02=("narrator", "They came out of the dark between the worlds: the Rakshasas, more than there are numbers for."),
    fh_03=(J, "Six worlds I have eaten. This one is the last. Leave no stone, no seed, no name."),
    fh_04=("bhumi", "There are too many. Not even you can stand in every place."),
    fh_05=(P, "Then I will be in every place."),
    fh_06=("narrator", "And all of them came. Not one after another, as before. All of them, in the same breath."),
    fh_07=(P, "Choose any of my faces. It is I who look out of it."),
    fm_01=("narrator", "Then the host parted, and the one they were all afraid of came himself."),
    fm_02=(J, "Strike me, little gods. Every blow you have, I will eat."),
    fm_03=("narrator", "The arrow, the wave, the thunder, the horn: he swallowed them, and grew."),
    fm_04=(P, "He can eat a part. He has never met the whole."),
    fm_05=("narrator", "Twenty-four, and the one uncounted, and fourteen from the ages before names. They turned round, and went home into one."),
    fm_06=("narrator", "And the one who stood there had no end."),
    fm_07=(V, "You have eaten worlds, Jagadantaka. Look closely. Here they all are."),
    fd_01=(J, "I am the end! After me there is nothing!"),
    fd_02=(V, "After you there is morning."),
    fd_03=("narrator", "He struck once, with every hand there has ever been."),
    fd_04=("narrator", "And six worlds flew out of the dark, lit again, and found their old places in the sky."),
    fd_05=("narrator", "The drums fell silent. Those who had only followed out of fear sat down in the grass, and were forgiven."),
    fd_06=("bhumi", "It is still here. All of it. Listen, it is breathing."),
    fd_07=("narrator", "In the cities they remembered a long night, and thunder, and how early the birds began."),
    fd_08=("charu", "You there! You were out all night. What was it?"),
    fd_09=(P, "Morning, Charu. Come, or you will miss it."),
    fb_01=(J, "Still standing? Plant the standards of the night!"),
    fb_02=(J, "Captains! Break them!"),
    fb_03=(J, "So many faces. I will eat them one by one."),
    fb_04=(J, "No. It does not end. You do not end!"))
def say(i, at=0.4, who=None): return L(i, who or LINES[i][0], LINES[i][1], at)

# ---------------------------------------------------------------- the sets: one field in the evening, at the end of the night, and in the morning
EMBER = "#ff5a26"
FIELD = {"sky": {"top": "#0d0510", "mid": "#34101e", "horizon": "#a8381c", "below": "#1c0c10", "away": "#262250", "sun": "#ffa060", "cloud": "#561a18", "cloud_dark": "#0c0408", "sun_dir": [-0.2, 0.24, -1], "sun_size": 0.075,
                 "glow": 0.4, "rays": 0.22, "stars": 0.15, "clouds": 0.8, "bite": 0.55},
         "sun": {"dir": [-0.35, 0.55, -0.8], "color": "#ffb488", "energy": 1.6, "shadow_dist": 45}, "fill": {"dir": [0.4, 0.5, 1], "color": "#7f8ad8", "energy": 0.9},
         "ambient": "#5c5474", "ambient_energy": 0.5, "glow": 0.9, "saturation": 1.0, "contrast": 1.08, "fog": {"color": "#3e181a", "density": 0.0065},
         "ground": {"a": "#423e36", "b": "#4c3a32", "c": "#403a38", "amp": 0.0, "flat": 900, "size": 1000, "cells": 24, "seed": 4, "roads": 7, "road": "#7a6048"},
         "ridges": [{"dist": 640, "height": 60, "base": -6, "top": "#1c0c18", "bottom": "#54201c", "seed": 5}],
         "props": [{"model": "ea_grass", "count": 230, "ring": [5, 46], "scale": [0.8, 1.5], "seed": 9}, {"model": "ea_rock", "count": 12, "ring": [14, 52], "scale": [0.4, 1.0], "seed": 3},
                   {"model": "ea_deadtree", "count": 5, "ring": [40, 70], "arc": [70, 290], "scale": [1.0, 1.5], "seed": 8}]}
EVE = copy(FIELD)          # before it happens: a quiet evening, the sun still whole
EVE["sky"].update(away="#6a5a90", top="#1a1c44", mid="#7a4260", horizon="#ffa866", below="#4a3038", sun="#ffd09a", cloud="#d08070", cloud_dark="#4a2c48", clouds=0.45, stars=0.35, bite=0.0, glow=0.7)
EVE["sun"].update(color="#ffc090", energy=1.5); EVE["ambient"] = "#80709a"; EVE["fog"] = {"color": "#a86a5a", "density": 0.004}
EVE["ground"].update(a="#5a6a36", b="#7a7040", road="#a08a68"); EVE["ridges"][0].update(top="#5a3a58", bottom="#d08a68")
EVE["props"] = [EVE["props"][0], {"model": "ea_flower", "count": 60, "ring": [3, 24], "scale": [0.8, 1.4], "seed": 6}, EVE["props"][1]]
DAWN = copy(FIELD)
DAWN["sky"].update(away="#b8a0d0", top="#24408c", mid="#b884a8", horizon="#ffb070", below="#a88878", sun="#ffe0a8", cloud="#ffc8a8", cloud_dark="#8a6aa0", clouds=0.55, stars=0.0, bite=0.0, glow=0.55, rays=0.45, sun_dir=[-0.2, 0.13, -1], sun_size=0.045)
DAWN["sun"].update(dir=[-0.5, 0.45, -0.7], color="#ffc890", energy=1.6); DAWN["fill"].update(color="#a0a8f0", energy=0.75); DAWN["ambient"] = "#8c8cc0"; DAWN["ambient_energy"] = 0.5; DAWN["contrast"] = 1.03
DAWN["fog"] = {"color": "#d8a090", "density": 0.0026}; DAWN["ground"].update(a="#5f8a3c", b="#8aa04c", c="#7a7a50", road="#c0a880"); DAWN["ridges"][0].update(top="#6a6498", bottom="#d09a90")
DAWN["props"] = [{**FIELD["props"][0], "count": 280, "ring": [3, 46]}, {"model": "ea_flower", "count": 150, "ring": [2, 26], "scale": [0.8, 1.6], "seed": 6}, {"model": "ea_tree", "count": 5, "ring": [55, 90], "scale": [1.0, 1.6], "seed": 8}]
WHEEL = copy(FIELD); WHEEL["sky"].update(away="#4a3a78", horizon="#e08038", mid="#5a2638", glow=1.0, rays=0.8, sun="#ffd890"); WHEEL["fog"] = {"color": "#6a3a2a", "density": 0.004}; WHEEL["ambient"] = "#8a6a68"; WHEEL["sun"]["color"] = "#ffc080"
TOWN = copy(S["sets"]["lamp_town"]); TOWN["sky"].update(top="#2a4a98", mid="#c08cac", horizon="#ffb878", below="#b09080", sun="#ffe4b0", cloud="#ffd0b0", cloud_dark="#9474a4", clouds=0.55, stars=0.0, rays=0.45, glow=0.5, sun_dir=[-0.3, 0.14, -1], sun_size=0.045)
TOWN["sun"].update(dir=[-0.55, 0.5, -0.6], color="#ffc890", energy=1.7); TOWN["fill"].update(color="#a8acf4", energy=0.75); TOWN["ambient"] = "#9090c4"; TOWN["fog"] = {"color": "#d8a498", "density": 0.0028}
for q, (a, b) in zip(TOWN["ridges"], (("#7a70a4", "#d8a498"), ("#5a7468", "#b0a07c"))): q.update(top=a, bottom=b)
TOWN["lights"] = []; TOWN["props"] = [p for p in TOWN["props"] if p["model" if "model" in p else "models"] not in ("ea_hut", "ea_crop")] + [
    {"model": "vn_house", "places": [[[-9, 0, -9], 40, 1.0], [[10.5, 0, -8], -45, 1.0], [[-12, 0, -24], 65, 1.0]]}, {"model": "vn_house2", "places": [[[12, 0, -25], -60, 1.0], [[-20, 0, -38], 30, 1.0], [[20, 0, -42], -30, 1.0]]}]
VOID = {"sky": {"top": "#000000", "mid": "#000000", "horizon": "#010102", "below": "#000000", "sun": "#ffe0a0", "cloud": "#000000", "cloud_dark": "#000000", "sun_dir": [0, 0.1, -1], "sun_size": 0, "glow": 0, "rays": 0, "stars": 0, "clouds": 0},
        "sun": {"dir": [0.4, 0.7, 0.6], "color": "#000000", "energy": 0.0, "shadow": False}, "ambient": "#000000", "ambient_energy": 0.0, "glow": 1.0}
SETS = {"fin_eve": EVE, "last_field": FIELD, "last_wheel": WHEEL, "field_dawn": DAWN, "town_dawn": TOWN, "fin_void": VOID}

# ---------------------------------------------------------------- the cast by the hundred
AV = {f["id"]: f["sash"] for f in json.load(open(f"{R}/avatars.json"))}; AG = {a["id"]: a.get("tint", a.get("sash", "#ffd890")) for a in json.load(open(f"{R}/ages.json"))["ages"]}
SASH = {**AV, **AG, "lavanyamayi": json.load(open(f"{R}/uncounted.json")).get("sash", "#ffb0d0")}
# in the order in which the camera meets them: people in front, and now and then an animal between them
FORMS = ["dipadhara", "nishapaksha", "vrikshapala", "shashikesara", "sarasanga", "harinaksha", "chatushpada", "halayogi", "naukanatha", "himahamsa", "bijadhara", "chandrariksha", "indrachapa", "vanavaidya",
         "vajrashalka", "khadgavira", "meghadanta", "meghaveni", "girirupa", "urnanabha", "nadatanu", "vyaghrapada", "himadvipin", "mayurapaksha", "vajrakaya", "sagarapaksha", "lavanyamayi", "chakoraksha", "ghatapala", "darpanatma",
         "pavanapada", "madhusangha", "agnivastra", "himavarman", "anugamin", "tarakesha", "kalacharin", "vishvadipa", "nilakalapa"]
assert len(FORMS) == 39 and set(FORMS) == set(SASH), set(SASH) ^ set(FORMS)
def mix(a, b, k): return "#" + "".join("%02x" % round(int(a[i:i + 2], 16) * (1 - k) + int(b[i:i + 2], 16) * k) for i in (1, 3, 5))
COLORS = [mix(SASH[f], "#ffd890", 0.4) for f in FORMS]
FAR = ["rk_foot_far"] * 5 + ["rk_blade_far"] * 3 + ["rk_archer_far"] * 2 + ["rk_giant_far"]
NEAR = ["rk_foot"] * 4 + ["rk_blade"] * 2 + ["rk_archer", "rk_giant"]
def forms(arrange, **k): return fx("host", kinds=FORMS, each=True, arrange=arrange, **k)
def host(n, area, kinds=FAR, **k): return fx("host", count=n, area=area, kinds=kinds, **{"yaw": 0, **k})
def horde(n=7000, area=(-300, -430, 300, -150), **k): return fx("horde", count=n, area=list(area), **k)
def comets(a, b, **k): return fx("comets", **{"from": a, "to": b}, **k)
def shadow(at=(-34, -9, -235), scale=17, **k):      # his shape behind the host, too large to be seen well
    return {"model": J, "name": "lord", "at": list(at), "yaw": 0, "scale": scale, "clip": "idle", "speed": 0.3, "no_shadow": True, "rim": 0.55, "rim_color": "#ff6a30", **k}
RIFT = fx("rift", pos=[10, 62, -520], size=[760, 190], color=EMBER)
DUST = lambda z=-70, n=50, w=80, a=0.35: fx("smoke", count=n, area=[w, 7, 30], pos=[0, 0, z], size=5.0, amount=a, color="#5a2a1c", color2="#2c1414")
ASH = fx("motes", count=170, area=[40, 14, 40], color=EMBER, color2="#ffb060", size=0.045, speed=0.8)
HEART = {"model": "earth_heart", "at": [0, 0, 0], "yaw": 0}
GLOW = fx("light", pos=[0, 2.6, 0], color="#8ff0c0", energy=2.4, range=14, rise=0, fall=0)
LINE = {"line": [[-26, 0, -13], [26, 0, -13]], "rows": 2, "gap": -3.4}       # the 39 in two rows, looking north at the host
him = lambda x, z, yaw, **k: {"model": P, "name": "him", "at": [x, 0, z], "yaw": yaw, "clip": "idle", "rim": 0.6, "rim_color": "#ffd080", "glow_color": "#fff0c8", **k}
SPOTS = [[x, 0, z] for x, z in ((0, 0),)]

fin_host = {"shots": [
    # a quiet evening where all roads meet; the lamp trembles, and something begins to eat the sun
    {"set": "fin_eve", "music": "host", "dur": 10, "fade_in": 1.6, "cam": cam([1.5, 0.45, 4.6], [0.6, 1.5, 5.8], [-1.2, 1.3, -8], [-1.8, 2.6, -14], (44, 50), ease="in"),
     "actors": [{"model": "ea_lamp", "at": [-0.6, 0, 1.4], "yaw": 20}, {**HEART, "at": [3.4, 0, -5.5]}],
     "lines": [say("fh_01", 1.4)],
     "fx": [fx("light", pos=[-0.6, 1.6, 1.6], color="#ffb050", energy=2.6, range=7, rise=0.1), fx("light", pos=[3.4, 2.6, -5.5], color="#8ff0c0", energy=2.0, range=10, rise=0.1), fx("petals", count=26, area=[16, 4, 12], color="#fff0c0", color2="#ffc0a0"),
            fx("sky", param="bite", at=3.0, dur=7, **{"from": 0.02, "to": 0.62}), fx("env", at=3.6, dur=6.4, **{"from": 1.0, "to": 0.55}), fx("shake", at=2.2, dur=3, amount=0.02), snd("giant_step", 2.2, -12), snd("giant_step", 4.0, -9), snd("giant_step", 5.8, -6), snd("giant_step", 7.6, -3),
            fx("shake", at=4.0, dur=1.6, amount=0.05), fx("shake", at=5.8, dur=1.7, amount=0.08), fx("shake", at=7.6, dur=2.4, amount=0.14), snd("rk_drum", 6.4, -9), horde(4500, (-260, -330, 260, -210), at=6.0, to=[0, 5, 40], move=[6, 10])]},
    # the marching feet, and then how many they are
    {"set": "last_field", "dur": 11, "cam": cam([3.0, 1.0, -52], [0, 15, -43], [0.4, 1.9, -64], [-14, 26, -190], (46, 60), via=[2.4, 2.4, -46]),
     "lines": [say("fh_02", 1.2)],
     "fx": [host(34, [-15, -73, 15, -60], NEAR, clip="run", speed=0.62, to=[0, 0, 10], move=[0, 11], seed=3), host(480, [-62, -145, 62, -73], clip="run", speed=0.62, to=[0, 0, 10], move=[0, 11], seed=8, split=60), horde(9000, (-240, -400, 240, -138), to=[0, 0, 8], move=[0, 11]),
            fx("host", kinds=["rk_captain"], each=True, arrange={"spots": [[-7, 0, -66], [9, 0, -69]]}, clip="run", speed=0.55, to=[0, 0, 10], move=[0, 11], yaw=0), RIFT, DUST(-62, 40, 60), ASH, fx("shake", dur=11, amount=0.05), snd("rk_horn", 0.2, -2), snd("rk_drum", 0.5, -4), snd("rk_drum", 5.6, -5), snd("rk_roar", 7.6, -5)],
     "actors": [{"model": "rk_drum", "at": [-15, 0, -74], "to": [-15, 0, -64], "move": [0, 11], "yaw": 0}, {"model": "rk_standard", "at": [14, 0, -78], "to": [14, 0, -68], "move": [0, 11], "yaw": 0}, {"model": "rk_standard", "at": [-26, 0, -92], "to": [-26, 0, -82], "move": [0, 11], "yaw": 20}]},
    # his shadow, seen from between their spears
    {"set": "last_field", "dur": 11, "cam": cam([-4, 1.2, -84], [5, 2.4, -90], [-20, 28, -215], [-30, 52, -215], (58, 56)),
     "actors": [shadow(clip="roar", speed=0.35)],
     "lines": [say("fh_03", 1.0)],
     "fx": [host(230, [-45, -170, 60, -90], NEAR[:3] + FAR, yaw=180, clips=[["L1e", "roar", 1.2]], seed=12), horde(4800, (-300, -430, 300, -170)), RIFT, DUST(-130, 40, 120, 0.5), ASH, fx("motes", count=120, area=[60, 40, 40], pos=[10, 0, -150], color=EMBER, size=0.25),
            snd("giant_step", 0.3, -2), fx("shake", at=0.3, dur=1.6, amount=0.14), snd("rk_roar", "L1e", -2), fx("shake", at="L1e", dur=2.0, amount=0.1)]},
    # one, on the whole wide plain
    {"set": "last_field", "dur": 7.5, "cam": cam([3.4, 1.7, 7.6], [6.2, 5.4, 12.5], [-1.2, 3.3, -8], [-7, 12.0, -40], (54, 57)),
     "actors": [him(0.6, -9.5, 180), {"model": "bhumi", "name": "bhumi", "at": [4.3, 0, 3.0], "yaw": 238, "clip": "idle", "rim": 0.6, "rim_color": "#b9e08a"}, HEART, shadow()],
     "lines": [say("fh_04", 0.7)],
     "fx": [host(300, [-120, -140, 120, -72], split=80, seed=21), horde(7200, (-320, -400, 320, -140)), RIFT, GLOW, fx("light", pos=[2.2, 2.6, 4.6], color="#c8d0ff", energy=2.4, range=6, rise=0), ASH, snd("amb_wind", 0, -6), snd("rk_drum", 0.6, -10)]},
    {"set": "last_field", "dur": 6.0, "cam": {"orbit": {"center": [0, 0, -7.5], "radius": [4.2, 3.0], "deg": [205, 158], "height": [0.8, 1.35]}, "look_from": [0, 1.7, -7.5], "look_to": [0, 1.85, -7.5], "fov": [42, 38]},
     "actors": [him(0, -7.5, 180, clip="bless"), HEART],
     "lines": [say("fh_05", 0.8)],
     "fx": [GLOW, ASH, fx("glow", at="L1e-0.5", dur=2.2, actor="him", **{"from": 0, "to": 1}), fx("gather", at="L1e-1.0", dur=2.4, pos=[0, 1.6, -7.5], area=[9, 6, 9], count=320, color="#ffd070", color2="#ffffff"), snd("awaken", "L1e-0.6", -3),
            fx("halo", at="L1e-0.6", pos=[0, 1.8, -7.0], size=5, amount=0.9, rise=2.0, fall=0), fx("flash", at="end-0.3", dur=1.2, amount=1.0, color="#fff6e0")], "tail": 2.0},
    # the light breaks into thirty-nine, and they come down all along the field
    {"set": "last_field", "music": "allforms", "dur": 5.4, "cam": cam([6, 2.2, 14], [2, 5.0, 17], [0, 7, -10], [0, 3.5, -14], (62, 64), ease="out"),
     "actors": [HEART, shadow()],
     "fx": [fx("flash", dur=1.0, amount=1.0, color="#fff6e0"), comets([0, 1.8, -7.5], LINE, colors=COLORS, fly=2.3, stagger=0.035, arc=17, size=[0.9, 1.2], trail=12, tail=0.2, to_lift=1.2, dur=5.4), fx("burst", dur=2.4, pos=[0, 2, -7.5], area=[16, 12, 16], count=260, color="#ffd070", color2="#ffffff"),
            forms(LINE, yaw=180, appear=2.3, stagger=0.035, light=[[2.3, 1], [3.6, 0]], stretch=[[2.3, 1.5], [2.9, 1]], no_shadow=True), host(260, [-120, -140, 120, -74], split=80, seed=21), horde(6600, (-320, -400, 320, -140)), RIFT, GLOW, ASH,
            snd("all_forms", 0, -1), snd("transform", 2.4, -6), fx("shake", at=2.3, dur=1.6, amount=0.08), fx("light", pos=[0, 4, -7.5], energy=8, range=40, rise=0.1, fall=2.5, dur=4)]},
    # the long flight along their line
    {"set": "last_field", "dur": 17, "cam": cam([-29, 1.35, -17.4], [21.6, 1.5, -18.6], [-25, 1.35, -13], [24.0, 1.75, -13], (48, 50), ease="glide", via=[-3, 1.6, -19.0], dur=15.2),
     "lines": [say("fh_06", 1.2)],
     "fx": [forms(LINE, yaw=180, clips=[[0.4, "bless", 1.5]], solo={"nilakalapa": [[13.9, "cast"], [15.0, "bless", 0, "loop"]]}), GLOW, fx("motes", count=260, area=[74, 6, 16], pos=[0, 0, -13], color="#ffd890", color2="#ffffff", size=0.05), fx("light", pos=[0, 5, -22], color="#ffd8a0", energy=2.2, range=60, rise=0),
            snd("neigh", 3.0, -9), snd("trumpet", 8.0, -7), snd("peacock_call", 13.7, -5)],
     "actors": []},
    # and he among them; then the host begins to run
    {"set": "last_field", "dur": 5.4, "cam": cam([1.5, 1.45, -24.0], [0.8, 1.7, -22.9], [-0.35, 1.7, -20], [-0.2, 1.85, -20], (44, 38)),
     "actors": [him(0, -20, 172, clip="idle")],
     "lines": [say("fh_07", 0.7)], "tail": 1.2,
     "fx": [forms(LINE, yaw=180, no_shadow=True), ASH, fx("halo", pos=[0, 1.9, -19.0], size=3.2, amount=0.5, rise=1), fx("motes", count=90, area=[20, 5, 14], pos=[0, 0, -16], color="#ffd890")]},
    {"set": "last_field", "dur": 6.6, "fade_out": 0.7, "cam": cam([-2.6, 1.3, -15.2], [3.0, 7.4, 3.0], [-1, 6, -44], [-3, 4.5, -44], (56, 60)),
     "actors": [him(0, -20, 180, clip="idle"), shadow()],
     "fx": [forms(LINE, yaw=180, clips=[["end-1.7", "attack", 0.6]]), host(320, [-90, -130, 90, -66], split=60, seed=21, clip="idle", clips=[[1.2, "roar", 0.5], [2.4, "run", 0.8, "loop"]], to=[0, 0, 28], move=[2.6, 7.0], ease="in"), horde(6600, (-320, -400, 320, -132)), RIFT, ASH, DUST(-60),
            fx("halo", pos=[0, 1.9, -19.0], size=3.2, amount=0.5, rise=0), snd("rk_horn", 0.3, -3), snd("rk_roar", 1.2, -2), snd("rk_drum", 0.0, -5), fx("shake", at=2.4, dur=4.2, amount=0.09)]},
]}

# ---------------------------------------------------------------- the lord comes, and the forms become one
def lord(at, scale=2.6, **k): return {"model": J, "name": "lord", "at": at, "yaw": 0, "scale": scale, "clip": "idle", "speed": 0.7, "rim": 0.6, "rim_color": "#ff6a30", **k}
HOME = {"arc": [9.5, -170, 170], "center": [0, 0, -8], "rows": 2, "gap": 3.6}
VSTAND = [0, 0, -8]
fin_merge = {"shots": [
    {"set": "last_field", "music": "worldeater", "dur": 9.5, "fade_in": 0.6, "cam": cam([5, 24, -38], [1.5, 2.6, -50], [0, 4, -96], [0, 9, -92], (52, 54), via=[8, 9, -42]),
     "actors": [lord([0, 0, -165], 3.0, to=[0, 0, -92], move=[0, 9.5], clip="run", speed=0.4)],
     "lines": [say("fm_01", 0.8)],
     "fx": [host(250, [-64, -150, -0.5, -56], to=[-10, 0, 0], move=[0.4, 4.6], ease="inout", yaw=40, seed=31, split=70), host(250, [0.5, -150, 64, -56], to=[10, 0, 0], move=[0.4, 4.6], ease="inout", yaw=-40, seed=32, split=70),
            horde(4500, (-230, -400, 0, -146), to=[-14, 0, 0], move=[0.4, 5.5], ease="inout"), horde(4500, (0, -400, 230, -146), seed=4, to=[14, 0, 0], move=[0.4, 5.5], ease="inout"), RIFT, DUST(-90, 40, 40, 0.5), ASH] + [q for i in range(5) for q in (snd("giant_step", 0.9 + 1.8 * i, -8 + 1.5 * i), fx("shake", at=0.9 + 1.8 * i, dur=1.0, amount=0.05 + 0.03 * i))]},
    {"set": "last_field", "dur": 8.5, "cam": cam([6.3, 1.5, -21.2], [6.1, 1.2, -22.6], [1, 8.5, -44], [0.5, 11.5, -44], (56, 62)),
     "actors": [lord([1, 0, -44], 3.0, clip="idle", clips=[["L1e-0.4" if 0 else 6.0, "maw"]])],
     "lines": [say("fm_02", 0.8)],
     "fx": [forms({"line": [[-34, 0, -24], [34, 0, -24]], "rows": 2, "gap": -4}, yaw=180), host(180, [-90, -120, 90, -62], split=60, seed=33), horde(5400, (-300, -400, 300, -122)), RIFT, ASH, snd("rk_roar", 0.2, -4), snd("maw", 6.0, -2), fx("shake", at=6.0, dur=2.5, amount=0.08)]},
    # every blow goes into the mouth in his breast
    {"set": "last_field", "dur": 9.5, "cam": cam([-17, 3.2, -19], [-12, 2.4, -16], [-1, 9, -44], [0.5, 11, -44], (54, 58)),
     "actors": [lord([1, 0, -44], [3.0, 4.2], move=[1.5, 8.5], clip="maw")],
     "lines": [say("fm_03", 0.6)],
     "fx": [forms({"line": [[-34, 0, -24], [34, 0, -24]], "rows": 2, "gap": -4}, yaw=180, clips=[[0.5, "attack", 1.4], [2.4, "cast", 1.4], [4.4, "attack", 1.4]]),
            host(170, [-90, -120, 90, -62], split=60, seed=33), horde(4800, (-300, -400, 300, -122)), RIFT, ASH] +
           [comets([-9 + 2.5 * i, 1.6, -24], [1, 9.6, -40.5], at=0.8 + 0.12 * i, count=1, color="#ffe08a", fly=0.75, arc=2, size=[0.5, 0.6], trail=8, tail=0.4, ease="linear", dur=1.6) for i in range(5)] +
           [comets([-14, 1.0, -24], [1, 9.8, -40.5], at=2.2, count=42, stagger=0.012, color="#3a9cff", from_spread=[9, 0.8, 1], fly=1.3, arc=5, size=[0.8, 0.5], trail=9, tail=0.24, swirl=1.2, amount=0.7, dur=2.6),
            comets([-6, 40, -46], [1, 10.4, -40.5], at=4.0, count=3, stagger=0.16, color="#d0d8ff", fly=0.16, jag=3.2, size=[1.0, 0.9], trail=45, tail=1.0, ease="linear", dur=1.0), fx("flash", at=4.1, dur=0.5, amount=0.5, color="#dfe6ff"), snd("thunder", 4.0, -2),
            comets([10, 1.5, -24], [1, 10.8, -40.0], at=5.2, count=5, stagger=0.2, color="#ffb070", ring=True, fly=1.2, size=[2.4, 1.0], trail=1, tail=0.0, dur=2.6),
            comets({"line": [[-34, 0, -24], [34, 0, -24]], "rows": 2, "gap": -4}, [1, 11.4, -39.5], at=6.2, colors=COLORS, fly=1.1, stagger=0.02, arc=6, from_lift=1.4, size=[0.8, 0.4], trail=10, dur=3),
            snd("rk_arrow", 0.8, -4), snd("pow_wave", 2.2, -4), snd("horn_call", 5.1, -5), snd("pow_beam", 6.2, -6), snd("maw", 1.6, -5), snd("maw", 6.8, -2), fx("light", at=0.8, pos=[1, 10, -36], color=EMBER, energy=8, range=22, rise=1), fx("halo", at=0.8, pos=[1, 9.8, -39.5], size=5, amount=0.7, color=EMBER, rise=1, grow=[0.6, 1.8]),
            fx("shake", at=2, dur=7, amount=0.1)]},
    # he turns his back on the End of the World
    {"set": "last_field", "dur": 6.5, "cam": cam([-1.9, 1.25, -4.0], [-1.0, 1.5, -5.2], [0.4, 2.2, -10], [0.5, 2.25, -10], (52, 47)),
     "actors": [him(0.3, -8, 12, rim=0.9), lord([5, 0, -40], 4.2, clip="roar", speed=0.5)],
     "lines": [say("fm_04", 0.9)],
     "fx": [host(120, [-80, -110, 80, -56], split=60, seed=33), horde(4500, (-300, -400, 300, -112)), RIFT, ASH, fx("halo", pos=[0.3, 1.9, -9.2], size=3.0, amount=0.45, rise=1), fx("light", pos=[-0.8, 2.4, -5.6], color="#ffd8a0", energy=2.4, range=7, rise=0.2)]},
    # thirty-nine lights go home
    {"set": "last_field", "dur": 14, "cam": {"orbit": {"center": [0, 0, -8], "radius": [18.5, 11.5], "deg": [-46, 22], "height": [6.4, 2.6]}, "look_from": [0, 1.0, -9], "look_to": [0, 2.7, -8], "fov": [56, 48], "ease": "inout"},
     "actors": [him(0, -8, 0, clip="bless")],
     "lines": [say("fm_05", 0.7)],
     "fx": [forms(HOME, clips=[[0.6, "bless", 1.0]], light=[[3.4, 0], [4.6, 1]], stagger=0.14, turn=[[0.4, 0], [1.6, 180]], vanish=4.7, stretch=[[4.1, 1.0], [4.7, 1.5]], no_shadow=True),
            comets(HOME, [0, 1.8, -8], at=4.6, colors=COLORS, fly=2.0, stagger=0.14, arc=3.0, from_lift=1.3, to_lift=0, swirl=1.6, size=[1.3, 0.5], trail=12, tail=0.28, ease="in", dur=9.4),
            fx("glow", at=6.4, dur=5.6, actor="him", **{"from": 0, "to": 1}), fx("halo", at=6, pos=[0, 2.5, -8.4], size=4.6, amount=1.0, rise=6, fall=0, grow=[0.6, 1.2]), fx("light", pos=[-6, 7, 4], color="#ffd8b0", energy=5, range=26, rise=0), fx("light", at=5, pos=[0, 2.6, -7], energy=9, range=30, rise=7, fall=0),
            host(150, [-80, -110, 80, -52], split=60, seed=33), horde(4500, (-300, -400, 300, -112)), RIFT, ASH, fx("gather", at="end-3.0", dur=3.0, pos=[0, 1.8, -8], area=[16, 9, 16], count=420, color="#ffd070", color2="#ffffff"),
            snd("merge", 4.4, -1), snd("awaken", "end-2.6", -3), fx("shake", at="end-2.5", dur=2.5, amount=0.1), fx("flash", at="end-0.35", dur=1.4, amount=1.0, color="#fff6e0")]},
    # the form of all forms, from among the feet of the host
    {"set": "last_wheel", "music": "awakening", "dur": 10, "cam": cam([-8, 1.5, -46], [-4, 2.0, -52], [0, 7, -14], [0, 21.5, -14], (60, 70), ease="out"),
     "actors": [{"model": V, "name": "all", "at": [0, -3, -14], "to": [0, 0, -14], "move": [0, 5], "ease": "out", "yaw": 180, "scale": [4.5, 14.0], "no_shadow": True, "clip": "bless", "speed": 0.3, "rim": 0.8, "rim_color": "#ffd080", "glow_color": "#fff0c8"}],
     "lines": [say("fm_06", 2.6)],
     "fx": [fx("glow", dur=4.0, ease="out", actor="all", **{"from": 1, "to": 0}), fx("flash", dur=1.4, amount=1.0, color="#fff6e0"), fx("halo", pos=[0, 25, -6], size=52, amount=0.75, rise=4, fall=0), fx("light", pos=[-6, 26, -32], energy=12, range=70, rise=2, fall=0), fx("light", pos=[0, 5, -34], energy=6, range=50, rise=2, fall=0, color="#ffb870"),
            host(80, [-40, -46, 40, -24], NEAR, seed=41, clip="idle", clear=[[-8, -47, -4, -30, 1.6]], no_shadow=True), host(90, [-60, -58, 60, -22], FAR, seed=42, clear=[[-40, -36, 40, -36, 11]]), fx("motes", count=420, area=[90, 50, 60], pos=[0, 0, -24], size=0.16, color="#ffe0a0", color2="#ffffff"), fx("burst", dur=4, pos=[0, 14, -14], area=[60, 40, 60], count=360, size=0.5, color="#ffd070", color2="#ffffff"),
            snd("transform", 0, -1), fx("shake", dur=5, amount=0.1)]},
    {"set": "last_wheel", "dur": 10, "fade_out": 1.0, "fade_out_color": "#fff4dc", "cam": cam([13, 5.5, -70], [3, 20, -50], [1, 15, -14], [0, 24.5, -14], (62, 48), ease="inout"),
     "actors": [{"model": V, "name": "all", "at": [0, 0, -14], "yaw": 176, "scale": 13.0, "no_shadow": True, "clip": "bless", "speed": 0.3, "rim": 0.8, "rim_color": "#ffd080", "glow_color": "#fff0c8"}, lord([5, 0, -58], 2.2, yaw=8 if 0 else 6, clip="idle", speed=0.4)],
     "lines": [say("fm_07", 1.0)],
     "fx": [fx("halo", pos=[0, 27, -6], size=54, amount=0.75, rise=0.5, fall=0), fx("light", pos=[-6, 28, -32], energy=12, range=70, rise=0.2, fall=0), fx("light", pos=[0, 5, -34], energy=6, range=50, rise=0.2, fall=0, color="#ffb870"), host(70, [-50, -56, 50, -30], NEAR, seed=41, clip="idle", no_shadow=True),
            fx("motes", count=420, area=[90, 50, 60], pos=[0, 0, -24], size=0.16, color="#ffe0a0", color2="#ffffff"), snd("pow_dawn", "L1e-0.4", -6)]},
]}

# ---------------------------------------------------------------- the last blow, and the morning
WORLDS = [(-34, 33, -88, 8.0), (-15, 47, -95, 12.5), (3, 31, -86, 6.0), (19, 50, -98, 15.0), (36, 33, -88, 9.5), (52, 48, -96, 7.5)]
ARMS = {"rk_foot": ["shaft", "blade", "spine_", "tuft", "shield", "slats", "boss", "marks"], "rk_blade": ["knives", "grips"], "rk_archer": ["ashaft", "afl", "ahead", "bow", "bgrip", "bmark", "string"]}
def laid(m, at, yaw): return {"model": m, "name": m + "_arms", "only": ARMS[m], "at": at, "yaw": yaw, "pitch": 86, "clip": "idle", "speed": 0.0, "rim": 0.2}      # his weapons, beside him in the grass
MOONS = [{"model": "world_live", "at": [x * 1.5, y * 0.8 + 6, z - 60], "yaw": 30 * i, "scale": k * 0.8, "no_shadow": True, "clip": "", "rim": 1.0, "rim_color": "#ffffff"} for i, (x, y, z, k) in enumerate(WORLDS)]      # they are still there in the morning, over every roof
KN = {"clip": "fall", "offset": 2.95}
GIANT = {"model": V, "name": "all", "at": [0, 0, -14], "yaw": 180, "scale": 9.0, "no_shadow": True, "clip": "idle", "speed": 0.35, "rim": 0.8, "rim_color": "#ffd080", "glow_color": "#fff0c8"}
SKYLIGHT = [fx("light", pos=[-6, 24, -30], energy=11, range=60, rise=0, fall=0), fx("light", pos=[0, 5, -32], energy=5, range=45, rise=0, fall=0, color="#ffb870"), fx("halo", pos=[0, 20, -7], size=40, amount=0.75, rise=0, fall=0),
            fx("motes", count=320, area=[80, 40, 50], pos=[0, 0, -24], size=0.14, color="#ffe0a0", color2="#ffffff")]
fin_dawn = {"shots": [
    {"set": "last_wheel", "music": "worldeater", "dur": 6.5, "fade_in": 0.5, "cam": cam([5.5, 1.2, -27], [3.2, 2.0, -28.5], [0, 6.2, -40], [0, 8.6, -40], (58, 54)),
     "actors": [lord([0, 0, -40], 2.6, **KN)],
     "lines": [say("fd_01", 0.7)],
     "fx": [host(150, [-60, -100, 60, -54], split=60, seed=33), horde(3600, (-300, -400, 300, -112)), RIFT, ASH, DUST(-40, 30, 26, 0.5), snd("rk_roar", 0.1, -3), fx("shake", dur=3, amount=0.12), fx("light", pos=[2, 5, -31], color="#ffd8a0", energy=6, range=24, rise=0.2)]},
    {"set": "last_wheel", "dur": 6, "cam": cam([-7, 7, -41], [-2.6, 14.4, -29], [0, 14.0, -14], [0, 15.9, -14], (54, 42)),
     "actors": [GIANT], "lines": [say("fd_02", 1.2)], "fx": SKYLIGHT},
    # every hand there has ever been
    {"set": "last_wheel", "dur": 7.0, "cam": cam([-46, 6, -38], [-41, 4, -36], [0, 12, -27], [0, 14, -27], (56, 60)),
     "actors": [{**GIANT, "clip": "idle", "clips": [[2.6, "cast"]], "speed": 0.45, "at": [0, 0, -10]}, lord([0, 0, -46], 2.6, **KN)],
     "lines": [say("fd_03", 0.6)],
     "fx": SKYLIGHT[:3] + [host(130, [-20, -100, 60, -54], split=60, seed=33, yaw=0), horde(3000, (-20, -400, 300, -112)), ASH, comets([0, 22, -12], [0, 24, -16], at=0.6, count=60, stagger=0.045, from_spread=[60, 34, 40], fly=1.5, size=[0.5, 1.6], trail=10, tail=0.3, swirl=5, ease="in", color="#ffe0a0", dur=6),
             fx("halo", at=2.0, pos=[0, 24, -16], size=16, amount=1.0, rise=4, fall=0, grow=[0.4, 1.8]), fx("env", at="end-1.6", dur=1.5, **{"from": 1.0, "to": 0.02}), fx("sky", param="dark", at="end-1.7", dur=1.5, **{"from": 0, "to": 1}), snd("pow_charge", 1.4, -3), fx("shake", at=2.5, dur=6, amount=0.05)], "tail": 2.2, "fade_out": 0.3},
    # dark, and silence, and then a line of light
    {"set": "fin_void", "music": "none", "dur": 3.4, "cam": cam([0, 0, 10], [0, 0, 9], [0, 0, 0], [0, 0, 0], (40, 40)),
     "fx": [comets([0, 0, 0], [0, 0, 0], at=1.5, count=1, size=[0.12, 0.12], trail=1, fly=0.4, stay=True, dur=2, amount=0.9), comets([-14, 0, 0], [14, 0, 0], at=2.1, count=1, size=[0.35, 0.35], trail=60, tail=1.0, fly=0.35, ease="linear", stay=True, dur=1.3),
            fx("halo", at=2.35, pos=[0, 0, 0], size=14, amount=1.0, rise=0.7, fall=0, grow=[0.2, 2.6]), snd("last_blow", 2.1, 0), fx("flash", at=2.6, dur=2.6, amount=1.0, color="#ffffff"), fx("shake", at=2.1, dur=1.3, amount=0.12)], "fade_out": 0.35, "fade_out_color": "#ffffff"},
    # six worlds find their old places in the sky
    {"set": "field_dawn", "music": "worldsaved", "dur": 12, "fade_in": 1.8, "fade_in_color": "#ffffff", "cam": cam([8, 2.0, -14], [3, 3.2, -8], [0, 7, -40], [11, 32, -90], (58, 68), ease="inout"),
     "actors": [lord([0, 0, -40], 2.6, solid=0.0, rim_color="#ffe0b0", **KN)] + [{"model": "world_live", "name": f"w{i}", "at": [(-1.4 + 0.55 * i) * 2, 6.0, -38], "to": [x, y, z], "move": [1.0 + 0.55 * i, 8.0 + 0.4 * i], "ease": "inout", "arc": 6, "scale": [0.9, k], "yaw": 0, "spin": 14, "no_shadow": True, "rim": 1.0, "rim_color": "#d8ecff", "clip": ""} for i, (x, y, z, k) in enumerate(WORLDS)],
     "lines": [say("fd_04", 1.4)],
     "fx": [fx("sky", param="dark", dur=6, **{"from": 0.86, "to": 0.0}), fx("sky", param="stars", dur=12, **{"from": 1.0, "to": 0.25}), fx("env", dur=6, **{"from": 0.42, "to": 1.0}), fx("glow", at=1.0, dur=4.0, actor="lord", **{"from": 0, "to": 1}), fx("hide", at=5.4, actor="lord"),
            fx("souls", at=3.8, dur=7.5, pos=[0, 0, -40], area=[13, 34, 10], count=420, color="#ffe0a0", color2="#ffffff", size=0.24), fx("motes", count=160, area=[40, 16, 40], pos=[0, 0, -26], color="#ffe8c0", color2="#ffffff"), snd("world_break", 1.0, -4), snd("foe_dissolve", 3.8, -5), snd("heal", 7.5, -8)] +
           [comets([(-1.4 + 0.55 * i) * 2, 6.0, -38], [x, y, z], at=1.0 + 0.55 * i, count=1, color=c, fly=7.0 - 0.15 * i, arc=6, size=[1.2, 5.0], trail=16, tail=0.12, dur=9) for i, ((x, y, z, k), c) in enumerate(zip(WORLDS, ("#9fd8ff", "#ffe0a0", "#c0b0ff", "#a0f0c0", "#ffc0a0", "#d0f0ff")))]},
    # those who only followed out of fear
    {"set": "field_dawn", "dur": 10, "cam": cam([-4.6, 0.75, -9.5], [1.8, 1.25, -9.0], [-1.4, 0.8, -16], [1.5, 1.1, -17], (44, 46), ease="inout"),
     "actors": [{"model": m, "name": f"r{i}", "at": [x, 0, z], "yaw": y, "clip": "idle", "speed": 0.35, "sit": 1, "without": ARMS[m], "rim": 0.35, "rim_color": "#ffe0b0", "offset": i * 0.6} for i, (m, x, z, y) in enumerate([("rk_foot", -2.6, -14.2, 25), ("rk_blade", -0.7, -15.6, -8), ("rk_archer", 1.6, -14.4, -20)])] +
               [laid("rk_foot", [-2.6, 0.3, -12.9], 96), laid("rk_blade", [-0.6, 0.25, -14.1], 78), laid("rk_archer", [2.0, 0.3, -13.4], 88), {"model": "rk_drum", "at": [-5.6, 0, -19.5], "yaw": 50, "no_shadow": True}, {"model": "rk_standard", "at": [7.2, 0.5, -21], "yaw": 60, "pitch": -72, "no_shadow": True}],
     "lines": [say("fd_05", 0.8)],
     "fx": [host(120, [-55, -80, 55, -21], clip="idle", speed=0.3, stretch=0.6, jitter=60, split=60, seed=52), fx("petals", count=90, area=[22, 6, 16], pos=[0, 0, -14], color="#fff0d8", color2="#ffd0c0"), fx("motes", count=140, area=[24, 5, 18], pos=[0, 0, -14], color="#fff0b0"), snd("rk_drum", 0.0, -14), snd("standard_fall", 0.4, -9)]},
    {"set": "field_dawn", "dur": 9, "cam": cam([-1.7, 0.45, 5.4], [-0.9, 1.35, 4.3], [0.3, 0.7, 0], [0.3, 1.5, -1], (44, 38)),
     "actors": MOONS + [{"model": "bhumi", "at": [0.6, 0, 1.2], "yaw": -28, "clip": "bless", "speed": 0.7, "rim": 0.45, "rim_color": "#fff0b0"}, {**HEART, "at": [2.3, 0, -1.6]}],
     "lines": [say("fd_06", 1.0)],
     "fx": [fx("light", pos=[2.3, 2.6, -1.6], color="#8ff0c0", energy=2.4, range=9, rise=0), fx("petals", count=80, area=[14, 6, 12], color="#ffe0ea", color2="#fff0b8"), fx("motes", count=100, area=[12, 4, 10], color="#fff0a0"), snd("amb_forest", 0, -8), snd("heart_beat", 3.0, -4)]},
    # the city, that slept badly
    {"set": "town_dawn", "dur": 9, "cam": cam([-3, 9, 16], [1.5, 3.4, 9.5], [0, 3.2, -14], [0, 2.0, -12], (54, 48)),
     "actors": [{"model": "raghu", "at": [-4.6, 0, -4.2], "yaw": 60, "clip": "idle", "snap": True}, {"model": "amma", "at": [-3.2, 0, -3.6], "yaw": -60, "clip": "bless", "snap": True}, {"model": "kanu", "at": [5.5, 0, -7], "to": [0.5, 0, -1.5], "move": [1.5, 6.5], "yaw": -42, "clip": "run", "scale": 0.68, "snap": True}] +
               [{"model": "nd_cranefly", "at": [-22 - 3 * i, 9 + 1.3 * (i % 3), -20 - 4 * i], "to": [20 - 3 * i, 13 + 1.3 * (i % 3), -26 - 4 * i], "move": [0, 9], "yaw": 96, "clip": "flap", "offset": 0.3 * i} for i in range(5)],
     "lines": [say("fd_07", 0.8)],
     "fx": [fx("petals", count=50, area=[24, 8, 20], pos=[0, 0, -4], color="#fff0d8"), fx("motes", count=90, area=[24, 7, 20], pos=[0, 0, -4], color="#fff0c0"), snd("amb_forest", 0, -4)]},
    {"set": "town_dawn", "dur": 6, "cam": cam([-2.0, 1.55, 3.2], [-1.3, 1.5, 2.4], [0.6, 1.35, 0], [0.7, 1.4, 0], (42, 36)),
     "actors": [{"model": "charu", "name": "charu", "at": [0.9, 0, -0.2], "yaw": -38, "clip": "idle", "snap": True, "rim": 0.4, "rim_color": "#ffe8c0"}, {"model": W, "name": "way", "at": [-3.4, 0, 1.6], "to": [-0.95, 0, 1.15], "move": [0, 3.6], "clip": "run", "clips": [[3.5, "idle"]], "speed": 0.45, "yaw": 98, "snap": True, "rim": 0.4, "rim_color": "#ffe8c0"}],
     "lines": [say("fd_08", 0.9)],
     "fx": [fx("motes", count=60, area=[12, 5, 10], color="#fff0c0"), snd("amb_forest", 0, -6)]},
    {"set": "town_dawn", "dur": 13, "fade_out": 2.6, "fade_out_color": "#fff6e4", "cam": cam([1.7, 1.6, 2.5], [-0.4, 7.5, 13.5], [-0.8, 1.55, 1.0], [-0.6, 8.2, -20], (36, 50), ease="in"),
     "actors": MOONS + [{"model": W, "name": "way", "at": [-0.95, 0, 1.15], "to": [-1.2, 0, -13], "move": [5.0, 13], "yaw": [70, 180], "clip": "idle", "clips": [[5.2, "run"]], "speed": 0.5, "snap": True, "rim": 0.4, "rim_color": "#ffe8c0"},
                {"model": "charu", "name": "charu", "at": [0.9, 0, -0.2], "to": [0.2, 0, -12], "move": [5.8, 13], "yaw": [-60, 176], "clip": "idle", "clips": [[5.9, "run"]], "speed": 0.5, "snap": True, "rim": 0.4, "rim_color": "#ffe8c0"}] +
               [{"model": "nd_cranefly", "at": [14 + 2 * i, 10 + 1.1 * (i % 3), -30 - 4 * i], "to": [-20 + 2 * i, 14 + 1.1 * (i % 3), -40 - 4 * i], "move": [4, 13], "yaw": -96, "clip": "flap", "offset": 0.3 * i} for i in range(4)],
     "lines": [say("fd_09", 0.7)], "tail": 7.5,
     "fx": [fx("petals", count=70, area=[24, 8, 22], pos=[0, 0, -4], color="#fff0d8", color2="#ffd8d0"), fx("motes", count=90, area=[20, 6, 20], color="#fff0c0"), snd("amb_forest", 0, -4)]},
]}
FILMS = {"fin_host": fin_host, "fin_merge": fin_merge, "fin_dawn": fin_dawn}

spoken = [l["id"] for f in FILMS.values() for s in f["shots"] for l in s.get("lines", [])]
assert spoken == [k for k in LINES if not k.startswith("fb_")], spoken
S["cutscenes"] = {**{k: v for k, v in S["cutscenes"].items() if not k.startswith("fin_")}, **FILMS}
S["sets"] = {**{k: v for k, v in S["sets"].items() if k not in SETS and not k.startswith("fin_")}, **SETS}
def dump(o, d=0):       # the same shape as write_story.py
    if isinstance(o, dict) and d < 3: return "{\n" + ",\n".join(" " * (d + 1) + json.dumps(k) + ": " + dump(v, d + 1) for k, v in o.items()) + "\n" + " " * d + "}"
    if isinstance(o, dict) and "shots" in o: return '{"shots": [\n' + ",\n".join("    " + json.dumps(s, ensure_ascii=False) for s in o["shots"]) + ("\n   ], \"stage\": %d}" % o["stage"] if "stage" in o else "\n   ]}")
    return json.dumps(o, ensure_ascii=False)
open(f"{R}/story.json", "w").write(dump(S) + "\n")

C = os.path.join(T, 'voice_cast.json'); V0 = json.load(open(C))
V0["cast"].setdefault(J, {**V0["cast"]["tamoraja"], "tag": "[ancient, very deep, slow]", "pitch": 0.84})      # like the other great demon, but older and deeper
V0["lines"] = {k: v for k, v in V0["lines"].items() if k not in LINES}
V0["lines"].update({k: {"speaker": w, "text": t} for k, (w, t) in LINES.items()})
json.dump(V0, open(C, "w"), indent=1, ensure_ascii=False)
print(len(FILMS), "films,", sum(len(f["shots"]) for f in FILMS.values()), "shots,", len(LINES), "spoken lines")
