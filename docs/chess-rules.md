# Chess rules and analysis

## Rules baseline

The Go rules adapter uses `github.com/corentings/chess/v2` for legal move generation, check, castling, en passant, promotion, and game outcomes. The browser receives legal UCI moves such as `e2e4` or `a7a8n` and uses SAN such as `Nf3` in the move record. Authoritative material is counted from the resulting board. The capture record identifies the removed piece and square, including the square behind an en passant destination. A promotion changes on-board material even if it takes no piece. [Go rules dependency](https://github.com/CorentinGS/chess), [FIDE Laws of Chess](https://handbook.fide.com/chapter/e012023)

On a player's turn, every friendly piece can be selected. Solid outlines mark playable destinations. Dashed outlines mark moves blocked by king safety, including moves from pinned pieces and castling blocked by check. Previews respect occupied squares, castling rights, and en passant availability. The server accepts moves from the legal list.

The first pass covers checkmate, stalemate, the rules library’s insufficient-material detection, automatic fivefold and seventy-five-move draws, and claims based on the current position at three repetitions or fifty moves by each side. An intended move that would establish a draw claim, a draw by agreement, resignation, and clocks are future work. Full adjudication also needs dead positions beyond material-only detection and a repetition check that accounts for pinned pawns that cannot legally take en passant. The pinned dependency currently checks pawn adjacency when it hashes that right. [FIDE rules articles 5 and 9](https://handbook.fide.com/chapter/e012023), [rules dependency source](https://github.com/CorentinGS/chess/blob/v2.7.0/position.go)

## Stockfish proposal

Use Stockfish via UCI for candidate evaluation and future engine opponents. For an assisted preview, validate the proposed move against the current Go position, then send the initial position with the committed move sequence to a bounded UCI worker. Evaluate the best available root move and the candidate from the same root using `searchmoves` for the candidate. Use a comparable depth or budget and retain depth, score bounds, mate distance, and a short principal variation. A suggested alternative must come from the legal move list for that revision. [Stockfish UCI protocol](https://github.com/official-stockfish/Stockfish/wiki/UCI-Protocol-and-Stockfish-Commands)

Normalize scores to the moving side. Keep mate scores distinct from centipawns. Treat missing and low-confidence results as unknown. A sacrifice requires verified material at risk and compensation evidence such as a forced mate or a favorable resulting evaluation. The game server derives these facts from validated moves, engine output, and board state. Ask the language model to phrase those facts in character.

Start evaluation with a short time budget and measure p50 and p95 on the chosen host. Coalesce duplicate candidate requests, cancel obsolete searches, and cache by engine version, position and history, candidate, and search settings. Separate intro-level play budgets from the short analysis pass. Move validation succeeds while the worker is down.

## Fair play

Enable engine-backed advice in practice, assisted matches with a disclosed setting for both players, and post-game analysis. In competitive unassisted play, generate color commentary from already-public committed events and withhold move previews, hidden tactical detail, and engine scores until the result. Use post-game engine evidence for progression so competitive sessions have no path to hidden advice.

Before opening rated play, test king safety, castling through check, en passant exposing check, all four promotions, repetition, rule precedence, and resumed games. Include fixtures for recognized dead positions and intended-move draw claims. Compare sampled move counts against an independent perft reference and verify network seat authorization and stale request behavior.
