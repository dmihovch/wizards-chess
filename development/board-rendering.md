# Native board rendering and animation

The client uses Odin with Raylib. The scene is 3D with an angled orthographic camera, a flat board with square coordinates, and a native 2D interface above the scene. A 2.5D presentation can use this 3D geometry and fixed default framing. Free orbit and close inspection require models that remain recognizable from multiple angles. [Odin Raylib bindings](https://github.com/odin-lang/Odin/tree/master/vendor/raylib), [Raylib camera and model API](https://www.raylib.com/cheatsheet/cheatsheet.html)

## Development slice

The native client loads the supplied low-poly GLB models from `assets/` and fits their bounds to the tiles. Labelled primitives appear when a model is missing or fails validation. Some bundled Raylib builds skip embedded JPEG albedo. In that case dark pieces use a solid tint. Test PNG albedo on the owner's next export. The default camera faces the player's seat. Right drag rotates, the wheel zooms, and **R** resets the camera. The pointer ray intersects the board plane. Movement and capture playback derives from confirmed history, including the separate victim square for en passant.

The playtest has a flat coordinate grid in Play and Match review. Arrow keys move the logical square focus. Enter or Space selects a square or confirms a displayed move. **I** inspects a friendly piece on either turn. **R** or manual orbit exits inspection. **Reduce motion**, **Close-ups**, and **Skip animation** change presentation while the board follows committed receipts.

The desktop interface uses the bundled Almendra Bold face for controls, captions, and board labels. The window and panel backgrounds use a light gray.

## Playtest behavior

- Compare angled orthographic and mild perspective views with the same positions. Verify square readability, depth occlusion, silhouette recognition, and promotion controls with the human playing either color.
- Keep square selection, focus, legal previews, blocked previews, and promotion independent of the camera. Offer a native flat view and keyboard navigation that use the same command path. Use distinct markers with and without color.
- Inspect a piece on either turn. Frame its current square and expose **Talk** without creating a move. Reset returns to the current seat's default orientation. Steering or zooming exits automatic framing.
- Treat capture close-ups as optional. **Skip**, reduced-motion settings, or restoring a save settle to the authoritative position immediately. The match clock and input follow local match state even if a prior animation is playing.
- Render the latest revision on reconnect and deduplicate by event identity. A delayed, stale, or rejected move produces no capture playback.

| Event | Presentation |
| --- | --- |
| Quiet move | Interpolate one piece and settle on the destination. |
| Standard capture | Stage the attack and reaction at the victim's square. An optional close-up frames both models. |
| En passant | Move to the committed destination. Stage the victim at its distinct capture square. |
| Castling | Use one event with separate king and rook paths. |
| Promotion | Use the move's announced role while retaining the persistent piece identity. |
| Result | Play an original reaction according to policy and keep the terminal board available. |

## Owner asset contract

Use GLB/glTF 2.0 for the first rigged sample. Manifest entries describe piece role, side variant, model file, footprint, model origin and scale, idle and move loops, optional attack and hit clips, and audio or caption cues. The owner chooses silhouettes, art direction, animation timing, and choreography. Test rig and animation import in Raylib with the owner's sample before standardizing joint or clip names. Missing clips fall back to board movement and authored captions. [Khronos glTF](https://www.khronos.org/gltf/), [Raylib GLB loading example](https://github.com/raysan5/raylib/blob/master/examples/models/models_loading_gltf.c)

## Platform acceptance

Measure startup, texture and GPU memory, input, frame pacing, and cleanup on Windows and Linux first. Test native resize, DPI, near and far rank picking, camera reset, en passant, two castling directions, and a replay gap. Run with and without a locally loaded dialogue model at the target hardware configuration. macOS follows after Windows and Linux packaging, audio, and input acceptance.
