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
Title > creation and opening cutscenes > Vaikuntha hub (walk, 24 shrines, gate) > stage intro cutscene > 3 waves, an awakening of one form
after each wave (short cutscene) > boss in 4 and 8 with intro cutscene > a teaching > (after stage 2: Lavanyamayi awakens) > back to Vaikuntha > ending cutscene after stage 8.
The player protects the **Earth-Heart** (Earth) or **Deva-Flame** (Svarga) in the middle of the arena.

## Files and owners
| Path | What |
|---|---|
| `art/lib`, `art/avatars/*.pipe` | shared body, one file per form. Build: `BOB=... python3 tools/build_models.py [--render DIR] [--view front\|face\|back\|side] name` |
| `art/world/*.pipe`, `art/foes/*.pipe`, `art/beings/*.pipe` | scenery, asuras, other beings |
| `assets/models/<name>.glb` | built models. Metres; face +Z in glTF; feet on y=0. Rigged ones have clips idle, run, attack, cast, bless (foes: idle, run, attack) |
| `assets/audio/{music,sfx,voice}/*.ogg` | audio. Voice files are optional: `voice/<line id>.ogg` |
| `data/*.json` | forms, stages, cutscene scripts; `story.json` and `people.json` are written by `tools/write_story.py` |
| `scripts/`, `scenes/` | game code |
Budget: a character under 1.8 MB and 48k triangles, a prop under 400 KB. No textures (vertex/plain materials only).
