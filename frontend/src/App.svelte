<script lang="ts">
  import { onMount } from 'svelte'
  import Match from './Match.svelte'
  import { createMatch, listMatches, loadAccount, logout, matchLink, signInForDevelopment, type AuthProvider } from './api'
  import type { MatchSummary } from './game'

  const query = new URLSearchParams(window.location.search)
  const matchID = query.get('game')
  const providerNames: Record<AuthProvider, string> = { github: 'GitHub', google: 'Google' }
  let account = $state('')
  let providers = $state<AuthProvider[]>([])
  let development = $state(false)
  let matches = $state<MatchSummary[]>([])
  let error = $state('')
  let busy = $state(true)

  onMount(() => { void initialize() })

  async function initialize(): Promise<void> {
    busy = true
    error = ''
    try {
      const currentAccount = await loadAccount()
      account = currentAccount.username
      providers = currentAccount.providers ?? []
      development = currentAccount.development === true
      if (account && !matchID) matches = await listMatches()
      if (query.has('auth_error')) {
        error = 'Sign-in could not be completed. Try again.'
        query.delete('auth_error')
        window.history.replaceState(null, '', query.size ? `/?${query}` : '/')
      }
    } catch (cause) {
      error = cause instanceof Error ? cause.message : 'Could not load your account.'
    } finally {
      busy = false
    }
  }

  async function submitDevelopmentAccount(event: SubmitEvent): Promise<void> {
    event.preventDefault()
    if (!(event.currentTarget instanceof HTMLFormElement) || busy) return
    const fields = new FormData(event.currentTarget)
    busy = true
    error = ''
    try {
      account = (await signInForDevelopment(String(fields.get('username')))).username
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

  function providerAction(provider: AuthProvider): string {
    const path = `/api/auth/${provider}`
    return matchID ? `${path}?game=${encodeURIComponent(matchID)}` : path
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
    <h2>Sign in</h2>
    {#if matchID}<p>Use your account to open the game invitation.</p>{/if}
    {#each providers as provider (provider)}
      <form method="post" action={providerAction(provider)}>
        <button type="submit">Continue with {providerNames[provider]}</button>
      </form>
    {/each}
    {#if development}
      <form onsubmit={submitDevelopmentAccount}>
        <label>Test username <input name="username" autocomplete="username" required maxlength="24" /></label>
        <button type="submit">Continue as test player</button>
      </form>
    {:else if providers.length === 0 && !error}
      <p>Sign-in providers are unavailable.</p>
    {/if}
  {/if}
</main>

<style>
  :global(body) { margin: 0; font-family: system-ui, sans-serif; }
  main { max-width: 58rem; margin: auto; padding: 1rem; }
  form { margin-bottom: 0.6rem; }
  label { display: block; margin-bottom: 0.6rem; }
</style>
