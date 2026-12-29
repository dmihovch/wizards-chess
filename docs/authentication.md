# Native authentication

[Historical online identity plan.](../development/implementation-plan.md) The single-player release uses local profiles and saves. Optional cloud sync is a separate later decision.

## Development sessions

Run the server with `--dev` and a dedicated native SQLite path. Choose any fixture username of 3 to 24 lowercase letters, digits, or underscores. The server issues a session with a 24-hour expiry and associates repeat fixture sign-ins with the same account. Saved games use a match code. The development listener only binds to loopback. Native fixture storage rejects unmarked populated files.

## Release identity

Offer **Sign in with Google**, **Sign in with GitHub**, and **Sign in with Discord** from the native client. Use the operating system's default browser for consent. Use provider-specific registrations and an allowlisted return to the running app. Launching the identity page is the only part of desktop sign-in that requires browser UI. The app and server own gameplay and account records. [OAuth 2.0 for Native Apps](https://www.rfc-editor.org/rfc/rfc8252), [OAuth security best practices](https://www.rfc-editor.org/rfc/rfc9700)

| Provider | Release verification |
| --- | --- |
| Google | Verify a trusted issuer, audience, signature, expiry and nonce through an established OIDC implementation. Bind the stable subject to the player ID. [Google OpenID Connect](https://developers.google.com/identity/openid-connect/openid-connect) |
| GitHub | Exchange the authorization code and obtain the authenticated user's numeric ID. Request only fields needed for identity. [GitHub OAuth authorization](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps) |
| Discord | Exchange the authorization code and fetch the authenticated user with the identify scope. Persist their stable user ID. [Discord OAuth2](https://docs.discord.com/developers/topics/oauth2) |
| Steam | Leave room for a Steamworks adapter. Verify a Steam session ticket on the Odin server and associate the returned SteamID with the same player record. Validate release-specific ownership and linking in the Steam packaging gate. [Steamworks user authentication](https://partner.steamgames.com/doc/features/auth) |

## Planned session exchange

1. Bind a short-lived sign-in attempt to one provider, an allowlisted redirect, and app-held proof. Open the provider's authorization URL with state and PKCE where supported. Bind the OIDC nonce where applicable.
2. Exchange the provider code through the registered redirect. Use a one-time app claim or verified loopback callback tied to the initiating instance. Provider client secrets and publisher keys stay in the server or managed identity service.
3. Map the verified provider and stable subject to the existing player or create a new player. Attach another provider only from an authenticated account with fresh proof and a uniqueness check. A matching email or display name has no linking authority.
4. Issue a revocable game session over TLS. Store durable client credentials using the OS credential vault where supported. Keep provider tokens, game tokens, and callback codes out of URLs after completion, telemetry, and request logs.

Use managed sign-in for Google, GitHub, and Discord. Supabase Auth is the first candidate because it supports all three providers and a PKCE code exchange. Keep the game database in the Odin server's repository. Confirm the managed service exposes the upstream provider identity for the migration case and that its behavior passes the linking fixtures before selecting a release vendor. [Supabase Google setup](https://supabase.com/docs/guides/auth/social-sign-in/auth-google), [GitHub setup](https://supabase.com/docs/guides/auth/social-sign-in/auth-github), [Discord setup](https://supabase.com/docs/guides/auth/social-sign-in/auth-discord), [PKCE flow](https://supabase.com/docs/guides/auth/sessions/pkce-flow)

Supabase distinguishes its authenticated user ID from the upstream provider ID and can link identities at the broker by verified email. Match game records by verified identity bindings. If one broker user resolves to multiple historical player IDs, keep the records separate and send the sign-in to an ownership resolution flow before granting access. Do not infer historical account ownership from broker email. Record issuer, redirect registrations, expiry, linking recovery, and provider outage behavior in the release runbook. [Supabase identities](https://supabase.com/docs/guides/auth/identities), [Supabase identity linking](https://supabase.com/docs/guides/auth/auth-identity-linking)

The offline [identity contract](../development/gate-0-identity.md) defines provider evidence, ownership resolution, and the fixture and release operation matrix. Release callback handlers and the native session store remain implementation tasks.

## Release acceptance

Exercise all three providers with valid, canceled, expired, mismatched, and replayed attempts. Test simultaneous sign-ins in two app windows, account linking collisions, migrated identity ownership, fixture isolation, revoked sessions, and app restart. Repeat Windows and Linux browser handoff tests with separate accounts. Keep the Steam adapter independent of the other login paths.
