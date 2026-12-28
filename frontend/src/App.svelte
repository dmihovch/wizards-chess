<script lang="ts">
  import { onMount } from 'svelte'
  import Match from './Match.svelte'
  import { authenticate, createMatch, listMatches, loadAccount, logout, matchLink } from './api'
  import type { MatchSummary } from './game'

  const matchID = new URLSearchParams(window.location.search).get('game')
  let account = $state('')
  let matches = $state<MatchSummary[]>([])
  let error = $state('')
  let busy = $state(true)
  let formMode = $state<'register' | 'login'>('login')

  onMount(() => { void initialize() })

  async function initialize(): Promise<void> {
    busy = true
    error = ''
    try {
      account = (await loadAccount()).username
      if (account && !matchID) matches = await listMatches()
    } catch (cause) {
      error = cause instanceof Error ? cause.message : 'Could not load your account.'
    } finally {
      busy = false
    }
  }

  async function submitCredentials(event: SubmitEvent): Promise<void> {
    event.preventDefault()
    if (!(event.currentTarget instanceof HTMLFormElement) || busy) return
    const fields = new FormData(event.currentTarget)
    busy = true
    error = ''
    try {
      account = (await authenticate(formMode, String(fields.get('username')), String(fields.get('password')))).username
      if (!matchID) matches = await listMatches()
    } catch (cause) {
      error = cause instanceof Error ? cause.message : 'Could not sign in.'
    } finally {
      busy = false
    }
  }

  async function startMatch(): Promise<void> {
    busy = true
    error = ''
    try {
      const match = await createMatch()
      window.location.assign(matchLink(match.id))
    } catch (cause) {
      error = cause instanceof Error ? cause.message : 'Could not create a game.'
    } finally {
      busy = false
    }
  }

  async function signOut(): Promise<void> {
    busy = true
    error = ''
    try {
      await logout()
      account = ''
      matches = []
    } catch (cause) {
      error = cause instanceof Error ? cause.message : 'Could not sign out.'
    } finally {
      busy = false
    }
  }

  function toggleForm(): void {
    error = ''
    formMode = formMode === 'login' ? 'register' : 'login'
  }
</script>

<main>
  <h1>Wizards Chess</h1>
  {#if error}<p role="alert">{error}</p>{/if}
  {#if account}
    <p>{account} <button type="button" disabled={busy} onclick={signOut}>Sign out</button></p>
    {#if matchID}
      <p><a href="/">My games</a></p>
      <Match id={matchID} />
    {:else}
      <h2>My games</h2>
      <button type="button" disabled={busy} onclick={startMatch}>Create game</button>
      {#if matches.length}
        <ul>
          {#each matches as match (match.id)}
            <li><a href={matchLink(match.id)}>{match.white} vs. {match.black || 'open seat'}</a></li>
          {/each}
        </ul>
      {:else}
        <p>No games yet.</p>
      {/if}
    {/if}
  {:else if busy}
    <p role="status">Loading…</p>
  {:else}
    <h2>{formMode === 'login' ? 'Sign in' : 'Create an account'}</h2>
    {#if matchID}<p>Use your account to open the game invitation.</p>{/if}
    <form onsubmit={submitCredentials}>
      <label>Username <input name="username" autocomplete="username" required maxlength="24" /></label>
      <label>
        Password
        <input name="password" type="password" autocomplete={formMode === 'login' ? 'current-password' : 'new-password'} required minlength={formMode === 'register' ? 15 : undefined} />
      </label>
      {#if formMode === 'register'}<p>Use a password of at least 15 characters.</p>{/if}
      <button type="submit">{formMode === 'login' ? 'Sign in' : 'Create account'}</button>
      <button type="button" onclick={toggleForm}>{formMode === 'login' ? 'Create an account' : 'Use an existing account'}</button>
    </form>
  {/if}
</main>

<style>
  :global(body) { margin: 0; font-family: system-ui, sans-serif; }
  main { max-width: 58rem; margin: auto; padding: 1rem; }
  label { display: block; margin-bottom: 0.6rem; }
</style>
