# Exported assets

Files in this folder are written by export from the tools in `art-source/`. Godot imports them and writes a `.import` file beside each one; commit the `.import` files.

| Folder | Contents | Import notes |
|---|---|---|
| `textures/` | `.png` | Normal maps: set **Compress → Normal Map** in the Import dock. Flow maps (`tools/bake_flow_map.sh`, Lesson 24): **Compress → Lossless**, mipmaps off, **Detect 3D → Disabled**, so that the bytes stay as written. |
| `audio/samples/` | `.wav` (short sounds), `.ogg` (long loops) | Set loop points in the Import dock, not in code. |
| `audio/ir/` | Impulse responses for convolution reverb | Loaded by SuperCollider, not by Godot. |
| `meshes/` | `.glb` | Rocks and terrain are procedural; this folder is for props. |
| `fonts/` | `.ttf`, `.otf` | Used by UI themes (Lesson 33). |

Files:

| File | Written by | Used by |
|---|---|---|
| `textures/tex_granite_detail_normal.png` | `tools/bake_normal_map.py` (defaults): fBm normal map, 512 × 512, one tile = 3.2 m | `detail_normal_texture` of `data/rocks/detail_rock_material.tres` (Lesson 20, detail source 3) |
| `textures/tex_dome_test_normal.png` | `tools/bake_normal_map.py --pattern domes --size 128 --output ...`: 4 × 4 spherical caps, rims tilted 45° | `normal_texture` of `data/debug/swatch_normal_map_material.tres` and `swatch_normal_map_flipped_material.tres` (Lesson 20 swatches) |
| `textures/tex_water_ripple_normal.png` | `tools/bake_normal_map.py --pattern fbm --size 256 --height 0.03 --scale 0.5 --octaves 4 --gain 0.55 --period 4 --output ...`: fBm ripples, one tile = 2 m, largest tilt 19.5° | `ripple_normal` of `data/water/stream_water_material.tres` (Lesson 25) |

The three normal maps are imported lossless with mipmaps, **Normal Map** enabled and **Detect 3D** off (their `.import` files), so that the editor does not change the settings on first use.

Naming: `<category>_<name>_<variant>.<ext>`, for example `tex_granite_normal.png`, `sfx_step_gravel_03.wav`.

Code does not reference these files by path. Resources in `game/data/` reference them, and scripts receive those Resources through exported properties (decision 0004).
