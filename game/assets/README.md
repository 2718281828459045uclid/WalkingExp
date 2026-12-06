# Exported assets

Files in this folder are written by export from the tools in `art-source/`. Godot imports them and writes a `.import` file beside each one; commit the `.import` files.

| Folder | Contents | Import notes |
|---|---|---|
| `textures/` | `.png` | Normal maps: set **Compress → Normal Map** in the Import dock. Flow maps (`tools/bake_flow_map.sh`, Lesson 24): **Compress → Lossless**, mipmaps off, **Detect 3D → Disabled**, so that the bytes stay as written. |
| `audio/samples/` | `.wav` (short sounds), `.ogg` (long loops) | Set loop points in the Import dock, not in code. Import as PCM (**Compress → Mode: Disabled**) when SuperCollider reads the same file: the bytes Godot plays are then the file's. |
| `audio/ir/` | Impulse responses for convolution reverb (Lesson 29) | Loaded by SuperCollider (`PartConv`), not by Godot: a `.gdignore` file keeps Godot from importing the folder; the Godot tools read the files with `WavFile`. Format: RIFF WAVE, 48 kHz, 32-bit IEEE float, 2 channels, unit mean energy per channel (the mean of Σ h² over the two channels is 1; each channel within 2 % of it), length 1.5 × RT60; `ir_manifest.json` lists the zones (id, name, file, rt60, wet_db, early_db, predelay) and the voice's fader and send. |
| `meshes/` | `.glb` | Rocks and terrain are procedural; this folder is for props. |
| `fonts/` | `.ttf`, `.otf` | For UI themes. Empty: the Lesson 33 theme uses `SystemFont`s (faces named in `src/ui/ui_theme_builder.gd`, resolved by the operating system), so no font file ships. A font file added here needs its license noted in this README (Lesson 33 E5). |

Files:

| File | Written by | Used by |
|---|---|---|
| `textures/tex_granite_detail_normal.png` | `tools/bake_normal_map.py` (defaults): fBm normal map, 512 × 512, one tile = 3.2 m | `detail_normal_texture` of `data/rocks/detail_rock_material.tres` (Lesson 20, detail source 3) |
| `textures/tex_dome_test_normal.png` | `tools/bake_normal_map.py --pattern domes --size 128 --output ...`: 4 × 4 spherical caps, rims tilted 45° | `normal_texture` of `data/debug/swatch_normal_map_material.tres` and `swatch_normal_map_flipped_material.tres` (Lesson 20 swatches) |
| `textures/tex_water_ripple_normal.png` | `tools/bake_normal_map.py --pattern fbm --size 256 --height 0.03 --scale 0.5 --octaves 4 --gain 0.55 --period 4 --output ...`: fBm ripples, one tile = 2 m, largest tilt 19.5° | `ripple_normal` of `data/water/stream_water_material.tres` (Lesson 25); `tex_water_ripple_normal` in `data/assets/asset_manifest.tres` (Lesson 30) |
| `audio/ir/ir_open_field.wav`, `ir_crawl_gap.wav`, `ir_hollow.wav`, `ir_climbing_face.wav`, `ir_manifest.json` | `tools/mix_assets.sh` (seed 29): image sources of a box plus an exponential noise tail per zone of `~mix.zones` in `audio/supercollider/29_mix.scd`, rendered by scsynth offline; RT60 0.8, 0.7, 1.8, 1.2 s | `\mixZoneReverb` of `29_mix.scd` (block 3 loads them); `tools/godot/mix_measure.gd`, `tools/godot/mix_godot.gd` |
| `audio/samples/vo_murmur_01.wav` | `tools/mix_assets.sh`: a formant-filtered pulse (hum, /ɑ/, /ɔ/, /ɛ/: the vowels of father, law, bed), 2.101 s, 48 kHz, 16-bit mono, peak −1 dBFS; imported as PCM | `stream` of `data/audio/vo_murmur_01.tres` (`VoiceSample`), which the Lesson 29 and 30 scenes assign to `Voice`; `vo_murmur_01` in `data/assets/asset_manifest.tres` (Lesson 30); `\mixSample` of `29_mix.scd` (block 3 loads it) |

The three normal maps are imported lossless with mipmaps, **Normal Map** enabled and **Detect 3D** off (their `.import` files), so that the editor does not change the settings on first use.

Naming: `<category>_<name>_<variant>.<ext>`, for example `tex_granite_normal.png`, `sfx_step_gravel_03.wav`.

Code does not reference these files by path. Resources in `game/data/` reference them, and scripts receive those Resources through exported properties (decision 0004). The measurement tools of Lesson 29 and `test_29_mix_scene.gd` read `audio/ir/` by path: they are not game code, and Godot does not import that folder.

## Swapping assets while the game runs (Lesson 30)

The Lesson 30 scene watches the files of `data/assets/asset_manifest.tres`. A re-exported file here changes in the game after the editor reimports it, which the editor does when its window regains focus; until then the HUD lists the name as "awaiting import". The game reads the import result in `.godot/imported/`, not the file here.

Files can also be tried without touching this folder: a file in the override folder `user://asset_overrides/` whose name without extension equals a manifest name (`vo_murmur_01.wav`, `tex_water_ripple_normal.png`) replaces that asset while it is there. Godot does not import `user://`; the registry loads `.png`, `.jpg`, `.webp`, `.wav`, `.ogg`, `.tres` and `.res` there at run time (no VRAM compression, no import settings). `tools/asset_overrides.sh put <file> <name>` copies a file in; `remove <name>` takes it out; `path` prints the folder (on macOS `~/Library/Application Support/Godot/app_userdata/WalkingExp/asset_overrides/`). Exported builds read the same folder in their own user data path.
