# Chess rules and analysis

## Rules baseline

The shared Odin rules package validates legal moves, check, castling, en passant, promotion, and supported game outcomes. The client receives the committed UCI log, such as `e2e4` or `a7a8n`, and replays it with the same rules. SAN display is part of the match review plan. Authoritative material is counted from the resulting board. The capture record identifies the removed piece and square, including the square behind an en passant destination. A promotion changes on-board material even if it takes no piece. [FIDE Laws of Chess](https://handbook.fide.com/chapter/e012023)

On a player's turn, every friendly piece can be selected. Solid green markers indicate playable destinations. Dashed orange markers indicate moves blocked by king safety, including moves from pinned pieces and castling blocked by check. Previews respect occupied squares, castling rights, and en passant availability. The match authority accepts moves from the legal list. Engine orders use the same validation.

The first pass covers checkmate, stalemate, common insufficient-material cases, automatic fivefold and seventy-five-move draws, and claims based on the current position at three repetitions or fifty moves by each side. An intended move that would establish a draw claim, a draw by agreement, resignation, and clocks are future work. Full adjudication also needs dead positions beyond material-only detection. Repetition equivalence includes an en passant target only when the capture is legal. [FIDE rules articles 5 and 9](https://handbook.fide.com/chapter/e012023)

## Stockfish proposal

Use Stockfish via UCI for internal risk and post-game evaluation and as an engine opponent. Validate a proposed move against the current authoritative position, then send the initial position with the committed move sequence to a bounded UCI worker. Evaluate the best available root move and the candidate from the same root using `searchmoves` for the candidate. Use a comparable depth or budget and retain depth, score bounds, mate distance, and a short principal variation. The engine returns a candidate for the current revision and selected difficulty. A piece's audible refusal may lead the commander to repeat the order or choose a different legal move before the authority commits it. [Stockfish UCI protocol](https://github.com/official-stockfish/Stockfish/wiki/UCI-Protocol-and-Stockfish-Commands)

Normalize scores to the moving side. Keep mate scores distinct from centipawns. Treat missing and low-confidence results as unknown. A sacrifice requires verified material at risk and compensation evidence such as a forced mate or a favorable resulting evaluation. The local review worker derives these facts from validated moves, engine output, and board state. Reduce live evaluations to approved self-preservation facts before generating a piece reaction.

Start evaluation with a short time budget and measure p50 and p95 on the target desktop. Coalesce duplicate candidate requests, cancel obsolete searches, and cache by engine version, position and history, candidate, and search settings. Separate intro-level play budgets from the short analysis pass. Move validation succeeds while the worker is down.

## Fair play

Live pieces speak about survival, trust, and allegiance. Keep engine move recommendations, rankings, and scores out of live player output. Use engine evidence for post-game assessment and progression. [AI and voice integrations](../development/ai-and-voice.md)

Before opening rated play, test king safety, castling through check, en passant exposing check, all four promotions, repetition, rule precedence, and resumed games. Include fixtures for recognized dead positions and intended-move draw claims. Compare sampled move counts against an independent perft reference and verify seat ownership, stale engine responses, and resume.
