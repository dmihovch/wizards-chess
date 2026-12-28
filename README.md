# Wizards Chess

Wizards Chess is an online desktop chess game about commanding a roster of living pieces. The client and authoritative server use Odin. Raylib renders the angled board. Windows and Linux are the first release targets. macOS follows.

## Repository

| Directory | Purpose |
| --- | --- |
| [client/](client/) | Native application, input, camera, models, and network client |
| [server/](server/) | Authoritative match commands, sessions, and SQLite storage |
| [shared/](shared/) | Chess rules, match replay, and native protocol |
| [assets/](assets/) | Owner-supplied chess models and their license files |
| [docs/](docs/) | Architecture, development setup, research, and migration |
| [development/](development/) | Product specifications and parallel implementation gates |

## Run on Linux

Install the Odin toolchain with `vendor:raylib` and `vendor:curl`, Clang, and the Linux SQLite, curl, OpenGL, and X11 runtime libraries. This repository was built with Odin `dev-2026-11:47a5e4666`. Run from the repository root so the client can find the models.

```sh
mkdir -p build var
odin build server -out:build/wizards-server
odin build client -out:build/wizards-chess
./build/wizards-server --dev var/native-dev.sqlite
```

In two other terminals, launch `./build/wizards-chess`. Sign in as different test usernames, such as `player_one` and `player_two`. In the first client, create a match and copy its code. In the second, paste the code and choose **Join match**. Each client controls only its seat. To resume a match after a restart, sign in under the same test username and join using its match code.

A solid green marker indicates a legal destination. An orange dashed marker indicates a move the piece could make if king safety allowed it. Right drag to rotate, scroll to zoom, and press **R** to reset. Castling, en passant, promotion, checkmate, and draw state use the shared rules package.

The current implementation supports local development over loopback. Google, GitHub, Discord, Steam distribution, public hosting, rated results, friends, trust, and AI voice have implementation gates. Existing account and match data follow the [migration plan](docs/data-migration.md).

## Windows client build

With the Odin toolchain and the Windows SDK installed, run this from the repository root in PowerShell. For local development on Windows, use the [Linux server commands](#run-on-linux) inside WSL 2 and keep localhost forwarding enabled. Build and run the client from a Windows checkout. The initial headless deployment target is Linux. [WSL networking](https://learn.microsoft.com/en-us/windows/wsl/networking#accessing-linux-networking-apps-from-windows-localhost)

```powershell
New-Item -ItemType Directory -Force build
odin build client -out:build/wizards-chess.exe
.\build\wizards-chess.exe
```

Pass the development server's port as the client's first argument if it differs from 8080. The matching server port is its optional final argument.

## Checks

```sh
odin test shared/chess -warnings-as-errors
odin test server -warnings-as-errors
odin check client -target:windows_amd64 -warnings-as-errors
odin build client -out:build/wizards-chess -warnings-as-errors
odin build server -out:build/wizards-server -warnings-as-errors
```

## Project guide

| Document | Scope |
| --- | --- |
| [Development specifications](development/README.md) | Elo, roster, trust, friends, AI, voice, native scene, and implementation gates |
| [Game design](docs/game-design.md) | Product behavior and tabletop inspiration |
| [Book research](docs/book-research.md) | First-book chess scene and later references |
| [Architecture](docs/architecture.md) | Native runtime and authority boundaries |
| [Chess rules](docs/chess-rules.md) | Legality, previews, result coverage, and future rated rules |
| [Authentication](docs/authentication.md) | Development fixtures, Google, GitHub, Discord, and Steam |
| [Data migration](docs/data-migration.md) | Preservation and verification of prior accounts and games |
| [Native protocol](shared/native-protocol.md) | Development commands and response semantics |
| [Dialogue and voice](docs/dialogue-and-voice.md) | Provider contracts and owner recording workflow |
| [Deployment](docs/deployment.md) | Release gates, low-cost hosting, and database migration |
