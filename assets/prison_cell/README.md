# Holding Cell 01 — source assets

Original cell assets for Arrest and Jail, modeled in Blender 5.3.0. This directory contains editable Blender sources and GLB interchange assets. The game conversion and fixed-world placement are built separately; see [Development](../../docs/DEVELOPMENT.md). Players should install the runtime ZIP instead of these assets.

![Cutaway preview](previews/overview.png)

## Design

The interior is approximately **6 × 5 × 3.1 metres**, with the entrance facing Blender local -Y. It includes a concrete shell, grey-green lower wall panels, nonslip floor, separate roof, hinged barred metal door, bed and bedding, sanitary fixtures, bench, shelf, vents, pipes, lighting details, and a call button.

The original geometry budget was roughly 25,000 triangles without LODs; use `manifest.json` and `validation.json` for exact recorded counts. The source geometry and textures are original, with procedural textures and geometric sign lettering. Game conversion also uses vanilla resource templates; the original source model should not be confused with every resource used by the runtime.

## Files

| Path | Contents |
|---|---|
| `source/holding_cell.blend` | Editable scene, all walls/roof, closed door, cameras, lights |
| `exports/holding_cell_visual.glb` | Complete visual model, embedded textures, door pivot, interaction anchors |
| `exports/holding_cell_shell.glb` | Shell, fixed fixtures/details, anchors; excludes separate door/bed/sanitary modules |
| `exports/holding_cell_door.glb` | Door and hinge hierarchy |
| `exports/holding_cell_bed.glb` | Separate bed module |
| `exports/holding_cell_sanitary.glb` | Separate sanitary module |
| `exports/holding_cell_collision_proxies.glb` | Simple box proxies, not cooked game collision |
| `textures/*.png` | Original 512 × 512 concrete, floor, and mattress base colours |
| `previews/*.png` | Cutaway, interior, top, exterior renders |
| `manifest.json` | Units, dimensions, anchors, hinge, geometry budget, collision proxies |
| `validation.json` | Export validation results |

Cutaway renders hide the roof and some walls for visibility; those parts remain in the source/exports. Preview lighting is Blender lighting, not exported runtime lighting.

## Coordinates and collision

The origin is at the centre of the interior floor, with Z up and metre units. These are **model-local coordinates**, not CET world teleport coordinates. The following are original source anchors, not the current native bed/door configuration:

| Anchor | Blender local position (m) | Original purpose |
|---|---|---|
| `ANCHOR_cell_spawn` | (0, 0.10, 0.04) | Admission point |
| `ANCHOR_bed_interact` | (-1.30, 0.88, 0.04) | Bedside interaction |
| `ANCHOR_gate_inside` | (0, -1.72, 0.04) | Inside release interaction |
| `ANCHOR_release_outside` | (0, -3.85, 0.04) | Corridor release point |

glTF uses Y up: Blender `(x, y, z)` maps to glTF `(x, z, -y)`. Apply the placed entity's transform to obtain world coordinates. `DOOR_HINGE` is at Blender local `(-0.68, -2.67, 0)`, with a reference opening angle of -100° around Z. This metadata does not supply a game controller or animation.

Proxies describe the floor, corridor, walls, roof, furniture, and sanitary fixtures. Keep `COL_Door_Moving` separate from static shell collision so it cannot permanently seal the doorway. GLB does not automatically provide REDengine collision; conversion must create and validate game collision resources. Anchor/proxy checks do not prove player-capsule clearance, camera clearance, or NPC navigation.

The runtime now uses a native bed/door and fixed-world collision. Use the current manifests, layout, and game builders as authority for runtime dimensions/anchors, rather than treating the early source preview as the complete installed facility.

## Rebuilding source assets

From the repository root, using the configured local Blender path:

```powershell
& 'D:\SteamLibrary\steamapps\common\Blender\blender.exe' --background --factory-startup --python tools/build_cell.py
python tools/validate_cell.py
python tools/package_cell.py
```

Append `-- --no-render` to the Blender command to skip preview rendering. The builder regenerates Blender/GLB assets, textures, and manifests using Blender's Python/NumPy. It does not install the mod. Build and validate game resources separately before packaging a gameplay release.

Tools: [WolvenKit](https://github.com/WolvenKit/WolvenKit) and [Cyberpunk Blender IO Suite](https://github.com/WolvenKit/Cyberpunk-Blender-add-on).
