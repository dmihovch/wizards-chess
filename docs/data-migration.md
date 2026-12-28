# Historical account and match migration

Preserve existing player accounts, verified identities, and saved games. The source database uses the previous schema. The development server uses `var/native-dev.sqlite` and rejects a populated source file. Keep the source file and its backups intact during the transition.

## Mapping

| Source | Native destination |
| --- | --- |
| Account username | Stable opaque player ID plus original username. Maintain a deterministic mapping for retry and collision checks. |
| Provider and subject | Identity binding to the mapped player. Retain Google and GitHub subject values exactly. Validate them against the managed service's upstream provider IDs. |
| Development fixture account | Development records only. Keep the environment tag and correct database ownership. |
| Account without a federated identity | Preserve account and match ownership. Use an owner-approved recovery or linking process that verifies ownership to regain access. |
| Match ID, white and black accounts, revision, creation time | Same public match ID, mapped seats, historical metadata, and versioned match record. Preserve empty seats. |
| UCI history and claimed draw | Replayed history and normalized terminal reason, with the original source values retained for reconciliation. |
| Prior app session | Reauthenticate at cutover and issue a native game session. |

## Dry run and cutover

1. Identify the source environment and record the schema version, counts, and file checksum from a consistent SQLite backup. Take backups through SQLite's backup API or a quiesced database snapshot with its WAL accounted for.
2. Create a separate destination with the release schema. Open the historical snapshot read-only. Import in a transaction or retry-safe batches keyed by source identity. Check that each identity and match seat maps to exactly one player. Halt automatic linking when a managed identity corresponds to multiple historical players.
3. Replay every imported match from its ordered UCI list. Check final board, turn, result, revision, draw eligibility, and source order. Quarantine unreplayable rows with their source IDs and an explicit resolution. Verify closed matches, empty seats, and both participant views.
4. Compare row counts, invite identifiers, sampled users and positions, and the behavior of migrated Google and GitHub logins. Keep all historical records accessible through match history. Confirm the separate decision on Elo or piece-stat backfill before creating any derived history.
5. During production cutover, stop source writes, take a final backup, repeat the import, run the reconciliation checks, then point native clients to the release service. Retain the old snapshot and binaries until the rollback window closes. Roll back on unresolved identity or match discrepancies.

The [identity and migration fixtures](../development/gate-0-identity.md#historical-rows) validate the row projection offline. Implement the importer and automated reconciliation at Gate 2. The development SQLite schema is for new fixture games.
