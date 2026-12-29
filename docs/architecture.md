# Architecture

The native Odin app hosts the chess authority and presents it through Raylib. One human plays a built-in engine. Both sides commit through `shared/chess`. The engine runs bounded search on a worker and returns a candidate for the current match generation and ply.

| Package | Responsibility |
| --- | --- |
| Repository root | Executable entry point for `odin run .` and `odin build .` |
| `client/` | Game flow, desktop input, local commits, model loading, and presentation |
| `shared/chess/` | Position, previews, legal moves, outcomes, and bounded engine search |
| `shared/local_data/` | Versioned match archives, replay validation, atomic writes, import and export |
| `shared/match_contract/` | Reusable types and fixtures for later match and progression work |
| `shared/voice_contract/` | Optional dialogue and speech adapter contracts and local stream fixtures |

A move becomes visible after its new history is saved. If saving fails, the app restores the previous position and leaves the old save available. The current match is the last item in the profile. Resuming derives the board and outcome from the saved move history.

The local profile is the durable source of game state. Players can move it between machines through explicit export and import. Optional AI providers may process prompts or audio when configured. Their requests and API keys are separate from the save repository. [Saves and export format](data-migration.md), [AI and voice](../development/ai-and-voice.md)
