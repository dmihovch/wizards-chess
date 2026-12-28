<script lang="ts">
  import { colors, pieceNames, type Color, type Piece, type PieceKind } from './game'

  interface Props {
    pieces: Piece[]
    orientation: Color
    selected: string | null
    legalDestinations: ReadonlySet<string>
    blockedDestinations: ReadonlySet<string>
    disabled: boolean
    select: (square: string) => void
  }

  const files = 'abcdefgh'.split('')
  const ranks = [8, 7, 6, 5, 4, 3, 2, 1]
  const symbols: Record<Color, Record<PieceKind, string>> = {
    w: { k: '♔', q: '♕', r: '♖', b: '♗', n: '♘', p: '♙' },
    b: { k: '♚', q: '♛', r: '♜', b: '♝', n: '♞', p: '♟' },
  }

  let { pieces, orientation, selected, legalDestinations, blockedDestinations, disabled, select }: Props = $props()
  const displayedFiles = $derived(orientation === 'w' ? files : [...files].reverse())
  const displayedRanks = $derived(orientation === 'w' ? ranks : [...ranks].reverse())
  const board = $derived(new Map(pieces.map((piece: Piece): [string, Piece] => [piece.square, piece])))

  function squareLabel(square: string, piece: Piece | undefined, destination: string): string {
    const occupant = piece ? `${colors[piece.color]} ${pieceNames[piece.kind]}` : 'empty'
    return destination ? `${square}, ${occupant}, ${destination}` : `${square}, ${occupant}`
  }
</script>

<div class="board" role="group" aria-label="Chessboard">
  {#each displayedRanks as rank, row (rank)}
    {#each displayedFiles as file, column (file)}
      {@const square = file + rank}
      {@const piece = board.get(square)}
      {@const isLegal = legalDestinations.has(square)}
      {@const isBlocked = !isLegal && blockedDestinations.has(square)}
      <button
        type="button"
        class:dark={(row + column) % 2 === 1}
        class:destination={isLegal}
        class:blocked={isBlocked}
        aria-label={squareLabel(square, piece, isLegal ? 'legal destination' : isBlocked ? 'blocked by check' : '')}
        aria-pressed={square === selected}
        disabled={disabled || isBlocked}
        onclick={() => select(square)}
      >
        <span class="coordinate" aria-hidden="true">{square}</span>
        <span class="piece" aria-hidden="true">{piece ? symbols[piece.color][piece.kind] : ''}</span>
      </button>
    {/each}
  {/each}
</div>

<style>
  .board {
    display: grid;
    grid-template-columns: repeat(8, minmax(0, 1fr));
    max-width: 32rem;
    border: 1px solid #777;
  }

  button {
    aspect-ratio: 1;
    position: relative;
    display: grid;
    place-items: center;
    padding: 0;
    border: 1px solid #777;
    border-radius: 0;
    background: #fff;
    color: #171717;
  }

  button.dark { background: #c9c9c9; }
  button.destination { box-shadow: inset 0 0 0 2px #175c38; }
  button.blocked::after {
    content: '';
    position: absolute;
    inset: 3px;
    border: 2px dashed #8b3b00;
    pointer-events: none;
  }
  button[aria-pressed="true"] { box-shadow: inset 0 0 0 3px #164488; }
  button:focus-visible { z-index: 1; outline: 3px solid #164488; }
  button:disabled { opacity: 1; }

  .coordinate {
    position: absolute;
    top: 0;
    left: 0.2rem;
    font-size: clamp(0.6rem, 2vw, 0.75rem);
  }

  .piece { font: clamp(1.25rem, 6vw, 2.6rem) / 1 serif; }
</style>
