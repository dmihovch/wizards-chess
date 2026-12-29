# Local saves and archives

The app stores the full local profile in `Wizards Chess/profile.json` under the operating system's per-user application data directory. Open **Save data** to see the resolved path. The profile contains the active game and earlier games. Each match stores player color, engine difficulty, ordered UCI moves and any accepted draw claim.

On Linux, the default is `~/.local/share/Wizards Chess/profile.json`. Set `XDG_DATA_HOME` before launch to choose a different base directory. Windows uses the local application data directory. macOS uses Application Support.

## Move data to another machine

1. Open **Save data** and choose an archive path. A relative path starts from the app's working directory. Select **Export** to write a versioned JSON archive. Choose a new file name if the destination exists.
2. Copy the archive to the destination machine. Open **Save data** in the app there and enter the copied file's path.
3. Choose **Import**, then **Replace local data**. The import validates the complete archive and all move histories. The app backs up any existing profile in a `profile-before-import-*.json` file beside the active save.
4. Return to **Play**. The last saved game in the imported profile is active.

An export and the active profile use the same format. A malformed archive, incompatible version, or invalid move leaves the previous save in place. The app stages file writes in the destination directory and publishes only a complete archive. The active profile uses a local lock while the app is open.

AI credentials are separate from game data. Configure them separately on each machine when a provider adapter is available.

## JSON archive versions

Version 2 adds the rules, engine preset and opponent policy versions, the opponent's match seed, and its order history. An order stores the zero-based ply before the move, the original and chosen UCI moves, and the piece's response. A final order at the current ply is pending. The app repeats the exchange on reopen and uses the saved chosen move.

The app accepts version 1 JSON archives and writes version 2 on the next successful save or export. Existing moves keep their order. A migrated match starts its opponent order history on the next engine turn and derives its seed from its index in the archive.

## Earlier development databases

SQLite files from the retired two-seat development prototype remain separate from this format. Preserve them as historical data. The earlier account and migration contracts are recorded in the [Gate 0 report](../development/gate-0.md).
