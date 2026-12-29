# Architecture

The native Odin app hosts the chess authority and presents it through Raylib. One human plays a built-in engine. Both sides commit through `shared/chess`. A bounded worker owns a snapshot and the committed move history while the engine adapter searches. The app discards replies from superseded match revisions.

| Package | Responsibility |
| --- | --- |
| Repository root | Executable entry point for `odin run .` and `odin build .` |
| `client/` | Game flow, desktop input, local commits, model loading, and presentation |
| `shared/chess/` | Position, previews, legal moves, outcomes, and bounded engine search |
| `shared/local_data/` | Versioned archives, replay validation, result settlement, roster projection, import and export |
| `shared/match_contract/` | Match types, opponent order policy, piece identity and progression fixtures |
| `shared/voice_contract/` | Optional dialogue and speech adapter contracts and local stream fixtures |

The app saves an opponent order and its resolution before displaying the first caption. A move becomes visible after its new history is saved. A failed commit restores the previous position and preserves any pending order for retry. The current match is the last item in the profile. Resuming derives the board and outcome from the saved move history and restarts any pending exchange.

A terminal move or draw claim publishes the result and rating receipt in the same write. The app rebuilds roster totals and move links from settled games with the Remember pieces setting. Obliviate matches contribute to personal rating and appear in Match review.

The local profile is the durable source of game state. Players can move it between machines through explicit export and import. Optional AI providers may process prompts or audio when configured. Their requests and API keys are separate from the save repository. [Saves and export format](data-migration.md), [AI and voice](../development/ai-and-voice.md)
