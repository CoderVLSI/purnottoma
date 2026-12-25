# Purushottama: The Twenty-Four Forms

Third-person 3D action game. Godot 4.7.2, GDScript, **GL Compatibility** renderer. Models: Bob scripts in `art/`.

## Rules of the story
- **Purushottama** is an original deity *inspired by* Narayana. Do not copy Narayana's iconography onto him: no
  conch/discus/mace/lotus set, no peacock-feather crown, no retelling of a traditional avatar. He has **eight arms** and
  eight weapons of his own (`data/weapons.json`). His other signs:
  twilight-indigo skin, ivory and vermilion cloth, a tall petal crown, a crescent-and-flame dawn mark, and the **Dawn Ring**,
  a broken circle of sixteen rays behind his shoulders which he also throws as a weapon.
- **His eight-armed form is sudurlabha**, very hard to behold. It is never shown to ordinary people: not in a street, not in a scene with the
  freed, not in their words. Among people he is the **Wayfarer** (`pathika`): two arms, a staff, a gourd. Whoever may see the eight arms:
  the devas at a distance and those in Vaikuntha, the asuras (once the people are out of the arena), and one accomplished sage in each
  kingdom, once, after all is done (`darshan_<kingdom>`). They keep it to themselves. In code: `world.veiled`, `Game.veil`.
- The three human lives are original too (`LIVES` in `tools/write_story.py`): they share the spirit of the epics (duty, friendship,
  teaching), not their plots. No exile, no abduction, no charioteer.
- The 24 forms (`data/avatars.json`) are new. They are benevolent, dignified, protective. Never comic, never gory.
- **No new realms.** Only three places exist: **Vaikuntha** (his home and the hub), **Earth**, and **Svarga** (home of the devas).
  The eight stages in `data/stages.json` are spots on Earth (1-4) or in Svarga (5-8).
- Asuras are smoke and cracked stone; when beaten they dissolve into light (released, not killed).

## Flow
Title > creation and opening cutscenes > Vaikuntha hub (walk, 24 shrines, gate) > one of 24 battles > back to Vaikuntha.
A battle belongs to **one person and one form** (`tools/legends.py`): place intro (first battle of a place) > `need_<form>` > wave 1 as
Purushottama with his eight weapons > the awakening > waves 2 and 3 as that form with its own weapon > `after_<form>`. No second form
ever appears in a battle. The third battle of places 4 and 8 ends with a boss, fought as Purushottama; when Tamoraja has drunk the last
light, Vishvarupa comes. After the third battle of a place: a teaching; after place 2 Lavanyamayi; after places 1, 3 and 5 the first
chapter of a human life; after battle 24 the ending. The eight weapons belong to Purushottama alone.
The player protects the **Earth-Heart** (Earth) or **Deva-Flame** (Svarga) in the middle of the arena.

## The forest kingdom
Vanapura is on Earth, around the ground of battles 1 to 3; it changes nothing in the order of the story. It opens from the place menu of the
gate. `data/kingdom.json` holds all of it: crossings and streets, buildings, people, words, tasks. `kingdom.gd` builds it at the level
`Game.battles` (0 to 3): sky, dead trees, stalls, size of the crowd. `Game.kingdom` saves what was done. A battle begun there returns there.
The crowd (`crowd.gd`, `shaders/crowd.gdshader`) is one MultiMesh for each kind of person, with the bones in a texture; phones show fewer
people, without shadows. Budget on a phone: about as many draw calls as a battle (800).

## The river kingdom
Nadipura is on Earth too, around battles 4 to 6, and follows the same rules: `data/river.json` (written by `tools/write_river.py`), `river.gd`
(`RiverKingdom extends Kingdom`), `Game.town` 1, saved as `river` beside `kingdom`. Its water is a picture of depths (`river_water.png`):
the ground shader cuts it out, `settle()` keeps feet out of it, bridges are rectangles that carry. Tall sails stay at sea; only the ferry
and the small lights pass under the bridges. A further kingdom needs its JSON, a class for what is special, and a line in `Game.towns`,
`TOWN_KEYS` and `main.kingdom()`.

Beyond its sea lie the six shores (`tools/shores.py`, `shore.gd`), island towns of invented peoples inspired by real civilizations. Rules:
no copied monument, no idol, no caricature; the sayings are our own paraphrases and name the text that they follow; the history of each has one
kind stranger without a name, and nobody there ever learns who it was. They add no realm (all of it is Earth) and do not count for the
kingdom's three tasks, so the story does not wait for them. A shore's detail is drawn only from nearby; its light is seen from everywhere.
The crowd hands the graphics card only the people in view (`crowd.gd`).

## The kingdom of grain
Dhanyapura (battles 7 to 9): `data/fields.json` (written by `tools/write_fields.py`), `fields.gd` (`FieldsKingdom extends Kingdom`), `Game.town` 2,
saved as `fields`. The plough goes ahead of him and lays the furrow in slots along his way; a garden has twelve parts, each green when he has
passed it; a breath with the sick takes five seconds and a miss costs nothing. Houses are drawn by quarters of the town, plants by eighths.

## The city of the devas
Animishapura (battles 16 to 18, place 6): `data/heaven.json` (written by `tools/write_heaven.py`), `heaven.gd` (`HeavenKingdom extends Kingdom`),
`Game.town` 3, saved as `heaven`. A kingdom names its place on the map (`"place"`, else its number), and `Game.place_of()` gives it. It is in Svarga
and adds no realm. The devas never blink (*animisha*), always looking out for him, and see only the Wayfarer; Nimila, who closed her eyes, sees him.
The ground is round isles and bridge strips, and `settle()` holds him on them. A swan has her own steering (`_fly`, run after the player), keeps
above the roofs by `_least()` and sets down at four landing places; one of them is the sage's isle, which no bridge reaches. Any world may set
`archery` and `marks`: then the bow can be drawn where nobody fights. Only a full draw lights a lamp. No task can be lost.

## The city that answers
Shikharapura (battles 10 to 12, place 4): `data/mountain.json` (written by `tools/write_mountain.py`), `mountain.gd` (`MountainKingdom extends
Kingdom`), `Game.town` 4, saved as `mountain`. The only ground that is not flat: `World.ground(p)` gives its height (0 everywhere else), and the
player, the crowd and the camera all ask it. Five terraces are cut out of the plan by four polylines (`edges`); a ramp is a strip in front of a wall,
and `settle()` holds everyone behind `_walls`. A step of more than 1.6 m is never taken, so nobody falls or climbs through a wall.
A rock is pushed by walking (only by Girirupa), ice breaks for one who has run four metres without turning (Khadgavira), a fear flees more slowly
the longer it is chased (Vyaghrapada). No task can be lost. Snow is one material (`pk_snow`) in every model, shown when three battles are won.
The city is about calling and being heard. The extra note in the echo is Purushottama. Only Nihshabda, silent for sixty years, has asked who it is
that answers; the beholding is given to him, and he says one word.

## Anapaya
His consort, original like him: she has one form and stays, he has many and goes. She is the breath before a call, the courage to believe
that one will be heard. Two arms, an open hand and a lamp. In code: `hub.gd` (`HERS`, her words by places won), cutscene `anapaya`, `Game.met`,
`Stage._held()`: once in every battle she holds the light when he falls or the heart goes out. She never appears on Earth as herself.

## Files and owners
| Path | What |
|---|---|
| `art/lib`, `art/avatars/*.pipe` | shared body, one file per form. Build: `BOB=... python3 tools/build_models.py [--render DIR] [--view front\|face\|back\|side] name` |
| `art/world/*.pipe`, `art/foes/*.pipe`, `art/beings/*.pipe` | scenery, asuras, other beings |
| `assets/models/<name>.glb` | built models. Metres; face +Z in glTF; feet on y=0. Rigged ones have clips idle, run, attack, cast, bless (foes: idle, run, attack) |
| `assets/audio/{music,sfx,voice}/*.ogg` | audio. Voice files are optional: `voice/<line id>.ogg` |
| `data/*.json` | forms, stages, cutscene scripts; `story.json` and `people.json` are written by `tools/write_story.py` |
| `tools/legends.py` | the 24 battles, every weapon with its numbers, and the mortals; written to `data/legends.json` and `data/arms.json` |
| `art/world/vn_*.pipe`, `art/world/nd_*.pipe`, `art/world/dh_*.pipe`, `art/lib/vn.pipe`, `art/lib/crowd.pipe` | the buildings of the three kingdoms; the poses of its crowd |
| `assets/crowd/*.res` | light people for the crowd, from `tools/bake_crowd.gd` |
| `scripts/`, `scenes/` | game code. `arms.gd` and `shot.gd`: the weapons of the forms, `reticle.gd`: the aim |
Budget: a character under 1.8 MB and 48k triangles, a prop under 400 KB. No textures (vertex/plain materials only).
