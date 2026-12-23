# Purushottama: The Twenty-Four Forms

A third-person 3D action game for **Godot 4.7** about Purushottama, an original eight-armed deity inspired by Narayana.
From Vaikuntha he goes out to protect Earth and the devas, and awakens twenty-four new forms on the way.

- **Eight arms, eight new weapons**, each with its own attack
- **Twenty-four original forms**, each with its own model and power
- **Three places only:** Vaikuntha (the hub), Earth (4 battles) and Svarga (4 battles), with two bosses
- **In-engine cutscenes:** opening, every stage, both bosses, an awakening for each form, and an ending
- **Everything 3D is modelled in code** with [Bob](https://github.com/bndrwe/bob); music and effects are synthesised by a script

## Play
Open the folder in Godot 4.7 or newer (standard build) and press F5.

| | Keyboard and mouse | Gamepad |
|---|---|---|
| Move, look | WASD, mouse | sticks |
| Attack, power | left click, right click or R | X, Y |
| Jump, dodge | Space, Shift | A, B |
| Weapon | 1 to 8, wheel | D-pad left/right |
| Change form, all forms | Q/E, Tab | LB/RB, Back |
| Interact, pause | F, Esc | D-pad up, Start |

Keep the Earth-Heart (or the Deva-Flame) alight. A form awakens after each of a stage's three waves.

## Rebuild the assets
```sh
BOB=/path/to/bob python3 tools/build_models.py              # all models from art/
BOB=/path/to/bob python3 tools/build_models.py vajrakaya    # one
python3 tools/make_audio.py                                 # music and effects (numpy, ffmpeg)
```
Voice acting is optional: put `assets/audio/voice/<line id>.ogg` in place (ids in `data/cutscenes.json`) and the cutscenes
time themselves to it. Without it they run with subtitles.

## Test
```sh
godot --headless --import
godot --headless --fixed-fps 30 --path . res://tests/smoke.tscn -- logic     # weapons, powers, data
godot --headless --fixed-fps 30 --path . res://tests/smoke.tscn -- stage 1   # a bot plays a stage
```

This is a new story, not scripture. Design notes: [DESIGN.md](DESIGN.md). Bob is MIT licensed by its author.
