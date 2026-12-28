<script lang="ts">
  import { onMount } from 'svelte'
  import Board from './Board.svelte'
  import { joinGame, loadGame, matchLink, RequestError, updateGame, type Command } from './api'
  import { colors, pieceNames, promotionName, reasonLabels, statusText, type Color, type GameSnapshot, type Piece, type PieceKind } from './game'

  interface Props { id: string }

  let { id }: Props = $props()
  const inviteLink = $derived(new URL(matchLink(id), window.location.origin).href)
  const pollIntervalMs = 2000
  const materialOrder: PieceKind[] = ['q', 'r', 'b', 'n', 'p']
  const sides: Color[] = ['w', 'b']

  let snapshot = $state<GameSnapshot | null>(null)
  let selected = $state<string | null>(null)
  let promotionChoices = $state<string[]>([])
  let error = $state('')
  let busy = $state(false)

  const canMove = $derived(Boolean(snapshot?.black && snapshot.seat === snapshot.turn && snapshot.result === '*'))
  const legalDestinations = $derived(destinationsFor(snapshot?.legalMoves ?? [], selected))
  const blockedDestinations = $derived(destinationsFor(snapshot?.blockedMoves ?? [], selected))

  function destinationsFor(moves: string[], source: string | null): Set<string> {
    const destinations = new Set<string>()
    if (source !== null) {
      for (const move of moves) {
        if (move.startsWith(source)) destinations.add(move.slice(2, 4))
      }
    }
    return destinations
  }

  onMount(() => {
    void refresh()
    const timer = window.setInterval(() => {
      if (!busy && !document.hidden && snapshot?.result === '*' && (!snapshot.black || snapshot.seat !== snapshot.turn)) {
        void refresh(true)
      }
    }, pollIntervalMs)
    return () => window.clearInterval(timer)
  })

  async function refresh(background: boolean = false): Promise<void> {
    if (busy) return
    if (!background) busy = true
    error = ''
    try {
      const next = await loadGame(id)
      if (!snapshot || next.revision > snapshot.revision) {
        snapshot = next
        clearSelection()
      }
    } catch (cause) {
      error = cause instanceof Error ? cause.message : 'Could not load the game.'
    } finally {
      if (!background) busy = false
    }
  }

  function clearSelection(): void {
    selected = null
    promotionChoices = []
  }

  function selectSquare(square: string): void {
    if (!snapshot || !canMove || busy) return
    if (square === selected) {
      clearSelection()
      return
    }
    if (blockedDestinations.has(square) && !legalDestinations.has(square)) return
    if (!selected || !legalDestinations.has(square)) {
      const piece = snapshot.pieces.find((piece: Piece): boolean => piece.square === square)
      selected = piece?.color === snapshot.turn ? square : null
      return
    }

    const movePrefix = selected + square
    const candidates = snapshot.legalMoves.filter((move: string): boolean => move.startsWith(movePrefix))
    if (candidates.length > 1) {
      promotionChoices = candidates
    } else if (candidates.length === 1) {
      void submit({ action: 'moves', move: candidates[0] })
    }
  }

  async function submit(command: Command): Promise<void> {
    if (!snapshot || !canMove || busy) return
    busy = true
    error = ''
    try {
      snapshot = await updateGame(id, snapshot.revision, command)
      clearSelection()
    } catch (cause) {
      error = cause instanceof Error ? cause.message : 'Could not update the game.'
      if (cause instanceof RequestError && cause.status === 409) {
        busy = false
        await refresh()
      }
    } finally {
      busy = false
    }
  }

  async function join(): Promise<void> {
    busy = true
    error = ''
    try {
      snapshot = await joinGame(id)
    } catch (cause) {
      error = cause instanceof Error ? cause.message : 'Could not join the game.'
    } finally {
      busy = false
    }
  }
</script>

<section aria-label="Match">
  {#if error}<p role="alert">{error}</p>{/if}
  {#if snapshot}
    <h2>{snapshot.white} vs. {snapshot.black || 'open seat'}</h2>
    {#if !snapshot.seat}
      <button type="button" disabled={busy} onclick={join}>Join as Black</button>
    {:else if !snapshot.black}
      <p role="status">Waiting for an opponent.</p>
      <label>Invite link <input class="invite" readonly value={inviteLink} /></label>
    {:else}
      <p role="status">You play {colors[snapshot.seat]}. {statusText(snapshot)}.</p>
    {/if}
    <div class="game-layout">
      <div>
        <Board
          orientation={snapshot.seat || 'w'}
          pieces={snapshot.pieces}
          {selected}
          {legalDestinations}
          {blockedDestinations}
          disabled={busy || !canMove || promotionChoices.length > 0}
          select={selectSquare}
        />
        {#if blockedDestinations.size}
          <p role="status">Dashed squares are blocked by check.</p>
        {:else if selected && !legalDestinations.size}
          <p role="status">This piece has no destinations.</p>
        {/if}
        {#if promotionChoices.length}
          <fieldset>
            <legend>Promote pawn</legend>
            {#each promotionChoices as move (move)}
              <button type="button" disabled={busy} onclick={() => submit({ action: 'moves', move })}>{promotionName(move)}</button>
            {/each}
            <button type="button" disabled={busy} onclick={clearSelection}>Cancel</button>
          </fieldset>
        {/if}
        <p class="actions">
          <button type="button" disabled={busy} onclick={() => refresh()}>Refresh board</button>
          {#each snapshot.drawClaims as reason (reason)}
            <button type="button" disabled={busy} onclick={() => submit({ action: 'draw', reason })}>Claim draw by {reasonLabels[reason]}</button>
          {/each}
        </p>
      </div>
      <aside aria-label="Game record">
        <h2>Material on the board</h2>
        <table>
          <thead>
            <tr><th scope="col">Piece</th>{#each sides as color (color)}<th scope="col">{colors[color]}</th>{/each}</tr>
          </thead>
          <tbody>
            {#each materialOrder as kind (kind)}
              <tr><th scope="row">{pieceNames[kind]}</th>{#each sides as color (color)}<td>{snapshot.material[color][kind] ?? 0}</td>{/each}</tr>
            {/each}
          </tbody>
        </table>
        <h2>Moves</h2>
        {#if snapshot.moves.length}
          <ol>
            {#each snapshot.moves as move, index (index)}
              <li>{move.captured ? `${move.san} (captured ${colors[move.captured.color]} ${pieceNames[move.captured.kind]})` : move.san}</li>
            {/each}
          </ol>
        {:else}
          <p>No moves yet.</p>
        {/if}
      </aside>
    </div>
  {:else if busy}
    <p role="status">Loading game…</p>
  {:else}
    <button type="button" onclick={() => refresh()}>Load game</button>
  {/if}
</section>

<style>
  .invite { width: min(27rem, 100%); margin-bottom: 0.75rem; }
  .game-layout { display: grid; gap: 1rem 2rem; grid-template-columns: minmax(0, 32rem) minmax(15rem, 1fr); }
  .actions { display: flex; flex-wrap: wrap; gap: 0.5rem; }
  h2 { font-size: 1.125rem; }
  th, td { padding: 0.2rem 0.65rem 0.2rem 0; text-align: left; }
  tbody th { font-weight: normal; text-transform: capitalize; }
  @media (max-width: 45rem) { .game-layout { grid-template-columns: 1fr; } }
</style>
