import type { DrawClaim, GameSnapshot, MatchSummary } from './game'

export interface Account {
  username: string
  providers: AuthProvider[]
  development: boolean
}

export type AuthProvider = 'github' | 'google'

export type Command =
  | { action: 'moves'; move: string }
  | { action: 'draw'; reason: DrawClaim }

export class RequestError extends Error {
  constructor(public readonly status: number, message: string) {
    super(message)
  }
}

async function requestJSON<Result>(path: string, options?: RequestInit): Promise<Result> {
  const response = await fetch(path, options)
  if (!response.ok) {
    let errorBody: unknown
    try {
      errorBody = await response.json()
    } catch {
      throw new RequestError(response.status, 'The server could not complete the request.')
    }
    const message = typeof errorBody === 'object' && errorBody !== null
      && 'error' in errorBody && typeof errorBody.error === 'string'
      ? errorBody.error
      : 'The server could not complete the request.'
    throw new RequestError(response.status, message)
  }
  return response.json()
}

function post(body: object = {}): RequestInit {
  return {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  }
}

export function loadAccount(): Promise<Account> {
  return requestJSON('/api/account')
}

export function signInForDevelopment(username: string): Promise<Account> {
  return requestJSON('/api/auth/development', post({ username }))
}

export function logout(): Promise<Account> {
  return requestJSON('/api/logout', post())
}

export function listMatches(): Promise<MatchSummary[]> {
  return requestJSON('/api/matches')
}

export function createMatch(): Promise<MatchSummary> {
  return requestJSON('/api/matches', post())
}

export function loadGame(id: string): Promise<GameSnapshot> {
  return requestJSON(`/api/matches/${encodeURIComponent(id)}`)
}

export function joinGame(id: string): Promise<GameSnapshot> {
  return requestJSON(`/api/matches/${encodeURIComponent(id)}/join`, post())
}

export function updateGame(id: string, revision: number, command: Command): Promise<GameSnapshot> {
  const { action, ...fields } = command
  return requestJSON(`/api/matches/${encodeURIComponent(id)}/${action}`, post({ revision, ...fields }))
}

export function matchLink(id: string): string {
  return `/?game=${encodeURIComponent(id)}`
}
