# Identity and historical migration contract v1

This contract records the two-client identity and migration fixtures. The [single-player plan](implementation-plan.md) starts with a local profile.

The identity contract in Git revision `a082e4f` defined relationships between a verified account assertion, the game account, and historical SQLite data. Its fixtures remain in that revision. The app now uses a [local profile and archives](../docs/data-migration.md).

## Identity ownership

- The native client selects Google, GitHub, or Discord. The managed adapter verifies the callback and hands server-owned evidence to the contract. The provider namespace and exact upstream subject identify the authenticated account. The managed broker's account ID and the in-game username are distinct values.
- The server binds each attempt to one provider, its registered return URI, the initiating app instance, and an expiry. Use the selected adapter's verified state, PKCE where supported, and OIDC nonce where applicable before setting callback proof. Complete or cancel each attempt once. State and code verification, durable consumption, and revocation belong to the runtime adapter and session store.
- A verified current subject can resolve an existing `Player_ID`. If the broker reports identities bound to different player IDs, return an ownership conflict and issue no session. If the current subject has no binding, return unlinked even when another broker-linked identity owns a player. Linking requires a fresh verified subject and the established game account's authorization.
- The Steamworks adapter can use the same provider and subject shape after server-side ticket verification. The Steam route remains closed until the packaging gate.
- `Player_ID` is a case-sensitive opaque string shared at storage and serialization boundaries. Match seats, friend relationships, ratings, and roster bindings use it. Identity, match, and voice use the same opaque string serialization for their IDs. Convert between the lanes' distinct Odin types at the integration boundary.

## Operation matrix

| Operation | Environment | Storage | Route |
| --- | --- | --- | --- |
| Fixture sign-in | Development | Native fixture DB | Direct loopback listener and peer. |
| Managed sign-in | Release | Native release DB | Verified HTTPS. Use configured trusted ingress and a verified session exchange. |
| Steam ticket verification | Release candidate | Native release DB | Reserve the provider shape. Keep the route closed. |
| Read historical source | Source environment | Historical snapshot | Offline import and read-only file. |
| Stage historical import | Same environment as source | Dedicated staging DB | Offline import to a file distinct from the source. |

Determine listener and peer address from the socket and verified HTTPS from the configured edge. Deployment, database classification, and proxy evidence come from server-owned configuration and connection facts. Keep sessions, provider secrets, local player data, and callback proof out of fixture output and command logs.

## Historical rows

| Legacy field | Projection |
| --- | --- |
| Source and exact username | Consume a persisted opaque player allocation keyed by source and username. Repeated rows may reuse the same binding. Reject one username mapping to multiple IDs or two source usernames mapping to one ID. |
| Google or GitHub provider and subject | Retain `google` with its exact OIDC subject and `github` with its exact decimal account ID. Require the username to map to one source player. Quarantine unsupported provider keys, malformed subjects, and conflicting bindings. |
| Account without a verified identity | Keep the allocated ID and match ownership. Sign-in requires the approved ownership-recovery flow. |
| Match ID, seats, revision, creation timestamp, UCI history | Keep the ID, map the seats, preserve the revision, timestamp and ordered UCI values, and replay with shared chess rules. An empty black seat stays empty. |
| Draw claim | Keep the original string. Normalize only replayable `ThreefoldRepetition` or `FiftyMoveRule`. Empty claims use the replay outcome. Quarantine unknown claims and claims the replay cannot validate. |
| Prior sessions and password material | Keep these out of the import projection. Require a native sign-in at cutover. |

The legacy schema marker in the contract names the Go SQLite shape verified by the future source adapter. Apply the mapping to decoded rows from one identified source and environment. The account index rejects use with a different source marker or environment. Successful account and identity indexes own their maps. Match projections borrow the source move list. The importer must keep the source row alive through validation and staging.

Fixtures exercise verified and failed callbacks, replay, broker collisions, environment isolation, repeated allocations, missing seats, invalid moves, and draw normalization. Implement and test live provider proof checks and durable claim consumption in Gate 1 or later. The Gate 2 importer needs snapshot schema detection, unique destination constraints, quarantine records, reconciliation against the original results, and retry-safe transactions. Vendor selection, real response verification, and account ownership recovery remain open under [D17](decisions.md#open-choices).
