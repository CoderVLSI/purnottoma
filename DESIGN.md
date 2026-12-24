# Purushottama: The Twenty-Four Forms

Third-person 3D action game. Godot 4.7.2, GDScript, **GL Compatibility** renderer. Models: Bob scripts in `art/`.

## Rules of the story
- **Purushottama** is an original deity *inspired by* Narayana. Do not copy Narayana's iconography onto him: no
  conch/discus/mace/lotus set, no peacock-feather crown, no retelling of a traditional avatar. He has **eight arms** and
  eight weapons of his own (`data/weapons.json`). His other signs:
  twilight-indigo skin, ivory and vermilion cloth, a tall petal crown, a crescent-and-flame dawn mark, and the **Dawn Ring**,
  a broken circle of sixteen rays behind his shoulders which he also throws as a weapon.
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

## Files and owners
| Path | What |
|---|---|
| `art/lib`, `art/avatars/*.pipe` | shared body, one file per form. Build: `BOB=... python3 tools/build_models.py [--render DIR] [--view front\|face\|back\|side] name` |
| `art/world/*.pipe`, `art/foes/*.pipe`, `art/beings/*.pipe` | scenery, asuras, other beings |
| `assets/models/<name>.glb` | built models. Metres; face +Z in glTF; feet on y=0. Rigged ones have clips idle, run, attack, cast, bless (foes: idle, run, attack) |
| `assets/audio/{music,sfx,voice}/*.ogg` | audio. Voice files are optional: `voice/<line id>.ogg` |
| `data/*.json` | forms, stages, cutscene scripts; `story.json` and `people.json` are written by `tools/write_story.py` |
| `tools/legends.py` | the 24 battles, every weapon with its numbers, and the mortals; written to `data/legends.json` and `data/arms.json` |
| `art/world/vn_*.pipe`, `art/lib/vn.pipe`, `art/lib/crowd.pipe` | the buildings of the kingdom; the poses of its crowd |
| `assets/crowd/*.res` | light people for the crowd, from `tools/bake_crowd.gd` |
| `scripts/`, `scenes/` | game code. `arms.gd` and `shot.gd`: the weapons of the forms, `reticle.gd`: the aim |
Budget: a character under 1.8 MB and 48k triangles, a prop under 400 KB. No textures (vertex/plain materials only).
