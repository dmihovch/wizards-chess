# Wizards Chess

Wizards Chess is a native single-player chess game in Odin and Raylib. Play against the built-in engine at three difficulty levels and read the opposing army's orders and reactions. The [development plan](development/README.md) covers living pieces, voice, personal rating, and the persistent roster.

## Run on Linux

Install Odin with its Raylib bindings, Clang, and the Linux OpenGL and X11 libraries. Launch the app from the repository root.

```sh
odin run .
```

To build the executable, run `odin build .`. Odin names the executable after the checkout folder and puts it in the repository root.

Choose a difficulty and color, then select **New game**. The app saves each committed move locally and opens the most recent game on restart. A solid green marker indicates a legal destination. An orange dashed marker indicates a move blocked by king safety. Right drag to orbit, scroll to zoom, and press **R** to reset.

The opposing commander can insist or choose a different legal move after a refusal. **Skip dialogue** advances to the recorded move. Use **Captions on** to turn the captions off.

## Run on Windows

Install Odin with its Raylib bindings and the Windows SDK. Launch the app from the repository root in PowerShell.

```powershell
odin run .
```

Use `odin build .` to produce the `.exe` in the repository root.

## Transfer your saves

Open **Save data**, enter a path for the archive, and choose **Export**. Copy the JSON file to the other machine. Open **Save data** there, enter the file's path, and choose **Import**. Confirm **Replace local data**. The app backs up an existing local profile before replacing it. An export includes the current game, earlier games, and their move and opponent order histories. [Local saves and archives](docs/data-migration.md)

## Checks

```sh
odin test shared/chess -warnings-as-errors
odin test shared/local_data -warnings-as-errors
odin test client -warnings-as-errors
odin test shared/match_contract -warnings-as-errors
odin test shared/voice_contract -warnings-as-errors
odin check . -target:windows_amd64 -warnings-as-errors
```

## Project guide

| Document | Scope |
| --- | --- |
| [Development specifications](development/README.md) | Engine, rating, roster, voice, and implementation gates |
| [Architecture](docs/architecture.md) | Local match authority, engine, and save repository |
| [Engine opponent](development/engine-opponent.md) | Difficulty, legal orders, and opposing piece reactions |
| [Local saves and archives](docs/data-migration.md) | Save location, export and import, and older files |
| [Chess rules](docs/chess-rules.md) | Legality, previews, and results |
| [Game design](docs/game-design.md) | Product behavior and inspiration |
| [Book research](docs/book-research.md) | First-book chess scene and later references |
| [Dialogue and voice](docs/dialogue-and-voice.md) | Optional provider contracts and owner recording workflow |
| [Deployment](docs/deployment.md) | Desktop build and packaging |
