export type Color = 'w' | 'b'
export type PieceKind = 'k' | 'q' | 'r' | 'b' | 'n' | 'p'
export type Result = '*' | '1-0' | '0-1' | '1/2-1/2'
export type DrawClaim = 'ThreefoldRepetition' | 'FiftyMoveRule'

export interface Piece {
  square: string
  color: Color
  kind: PieceKind
}

export interface Move {
  uci: string
  san: string
  captured?: Piece
}

export interface MatchSummary {
  id: string
  white: string
  black: string
}

export interface GameSnapshot extends MatchSummary {
  revision: number
  seat: Color | ''
  fen: string
  turn: Color
  result: Result
  reason: string
  inCheck: boolean
  pieces: Piece[]
  material: Record<Color, Partial<Record<PieceKind, number>>>
  legalMoves: string[]
  blockedMoves: string[]
  drawClaims: DrawClaim[]
  moves: Move[]
}

export const colors: Record<Color, string> = { w: 'White', b: 'Black' }
export const pieceNames: Record<PieceKind, string> = {
  k: 'king', q: 'queen', r: 'rook', b: 'bishop', n: 'knight', p: 'pawn',
}

export const reasonLabels: Record<string, string> = {
  Checkmate: 'checkmate',
  Stalemate: 'stalemate',
  InsufficientMaterial: 'insufficient material',
  ThreefoldRepetition: 'threefold repetition',
  FivefoldRepetition: 'fivefold repetition',
  FiftyMoveRule: 'the fifty-move rule',
  SeventyFiveMoveRule: 'the seventy-five-move rule',
}

export function statusText(snapshot: GameSnapshot): string {
  if (snapshot.result === '*') {
    return snapshot.inCheck ? `${colors[snapshot.turn]} is in check` : `${colors[snapshot.turn]} to move`
  }
  const result = snapshot.result === '1/2-1/2'
    ? 'Draw'
    : `${colors[snapshot.result === '1-0' ? 'w' : 'b']} wins`
  const reason = reasonLabels[snapshot.reason]
  return reason ? `${result} by ${reason}` : result
}

export function promotionName(move: string): string {
  switch (move.at(-1)) {
    case 'q': return 'Queen'
    case 'r': return 'Rook'
    case 'b': return 'Bishop'
    case 'n': return 'Knight'
    default: return move
  }
}
