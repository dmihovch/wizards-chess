package identity_contract

import "core:testing"

@(test)
managed_providers_use_single_bound_attempts :: proc(test: ^testing.T) {
	identities := [?]Identity_Key{{.Google, "GoogleFixture42"}, {.GitHub, "42"}, {.Discord, "42"}}
	for key in identities {
		attempt := Managed_Attempt{VERSION, "attempt_a", key.provider, "https://example.test/return", 110, false}
		evidence := Callback_Evidence{
			attempt_id = attempt.id,
			return_uri = attempt.allowed_return_uri,
			bound_to_attempt = true,
			identity = {current = key},
		}
		testing.expect_value(test, complete_managed_attempt(&attempt, evidence, 100), Callback_Status.Accepted)
		testing.expect_value(test, complete_managed_attempt(&attempt, evidence, 100), Callback_Status.Replay)
	}
}

@(test)
callback_rejects_expired_or_mismatched_evidence :: proc(test: ^testing.T) {
	attempt := Managed_Attempt{VERSION, "attempt_a", .Google, "https://example.test/return", 110, false}
	evidence := Callback_Evidence{
		attempt_id = attempt.id,
		return_uri = attempt.allowed_return_uri,
		bound_to_attempt = true,
		identity = {current = {.Google, "GoogleFixture42"}},
	}
	testing.expect_value(test, complete_managed_attempt(&attempt, evidence, 110), Callback_Status.Expired)
	wrong_attempt := evidence
	wrong_attempt.attempt_id = "attempt_b"
	testing.expect_value(test, complete_managed_attempt(&attempt, wrong_attempt, 100), Callback_Status.Mismatch)
	wrong_redirect := evidence
	wrong_redirect.return_uri = "https://example.test/return/extra"
	testing.expect_value(test, complete_managed_attempt(&attempt, wrong_redirect, 100), Callback_Status.Mismatch)
	wrong_provider := evidence
	wrong_provider.identity.current = {.GitHub, "42"}
	testing.expect_value(test, complete_managed_attempt(&attempt, wrong_provider, 100), Callback_Status.Mismatch)
	unverified := evidence
	unverified.bound_to_attempt = false
	testing.expect_value(test, complete_managed_attempt(&attempt, unverified, 100), Callback_Status.Mismatch)
	malformed := evidence
	malformed.identity.current.subject = "bad subject"
	testing.expect_value(test, complete_managed_attempt(&attempt, malformed, 100), Callback_Status.Invalid_Identity)
	testing.expect(test, !attempt.consumed)

	evidence.canceled = true
	testing.expect_value(test, complete_managed_attempt(&attempt, evidence, 100), Callback_Status.Canceled)
	testing.expect_value(test, complete_managed_attempt(&attempt, evidence, 100), Callback_Status.Replay)

	steam_attempt := attempt
	steam_attempt.provider = .Steam
	testing.expect_value(test, complete_managed_attempt(&steam_attempt, evidence, 100), Callback_Status.Unsupported_Attempt)
}

@(test)
linked_identity_conflicts_do_not_transfer_ownership :: proc(test: ^testing.T) {
	google := Identity_Key{.Google, "42"}
	github := Identity_Key{.GitHub, "42"}
	discord := Identity_Key{.Discord, "234"}
	steam := Identity_Key{.Steam, "76561198000000042"}
	bindings := make(map[Identity_Key]Player_ID)
	defer delete(bindings)
	bindings[google] = "player_a"
	bindings[github] = "player_b"
	bindings[steam] = "player_a"
	player, status := resolve_player({current = google}, bindings)
	testing.expect_value(test, player, Player_ID("player_a"))
	testing.expect_value(test, status, Resolution.Bound)
	player, status = resolve_player({current = github}, bindings)
	testing.expect_value(test, player, Player_ID("player_b"))
	testing.expect_value(test, status, Resolution.Bound)
	player, status = resolve_player({current = google, linked = []Identity_Key{github}}, bindings)
	testing.expect_value(test, player, Player_ID(""))
	testing.expect_value(test, status, Resolution.Ownership_Conflict)
	player, status = resolve_player({current = discord, linked = []Identity_Key{google}}, bindings)
	testing.expect_value(test, player, Player_ID(""))
	testing.expect_value(test, status, Resolution.Unlinked)
	player, status = resolve_player({current = discord, linked = []Identity_Key{google, github}}, bindings)
	testing.expect_value(test, player, Player_ID(""))
	testing.expect_value(test, status, Resolution.Ownership_Conflict)
	player, status = resolve_player({current = steam}, bindings)
	testing.expect_value(test, player, Player_ID("player_a"))
	testing.expect_value(test, status, Resolution.Bound)
	_, status = resolve_player({current = {.Discord, "invalid"}}, bindings)
	testing.expect_value(test, status, Resolution.Invalid_Identity)
}

@(test)
operations_require_matching_storage_and_trusted_route :: proc(test: ^testing.T) {
	fixture := Boundary{
		environment = .Development,
		database_environment = .Development,
		database_role = .Native_Fixture,
		listener_is_loopback = true,
		peer_is_loopback = true,
	}
	testing.expect(test, operation_allowed(.Fixture_Sign_In, fixture))
	testing.expect(test, !operation_allowed(.Managed_Sign_In, fixture))
	remote_fixture := fixture
	remote_fixture.peer_is_loopback = false
	testing.expect(test, !operation_allowed(.Fixture_Sign_In, remote_fixture))
	proxied_fixture := fixture
	proxied_fixture.through_proxy = true
	testing.expect(test, !operation_allowed(.Fixture_Sign_In, proxied_fixture))

	release := Boundary{environment = .Release, database_environment = .Release, database_role = .Native_Release}
	testing.expect(test, !operation_allowed(.Fixture_Sign_In, release))
	testing.expect(test, !operation_allowed(.Managed_Sign_In, release))
	release.verified_https = true
	testing.expect(test, operation_allowed(.Managed_Sign_In, release))
	testing.expect(test, !operation_allowed(.Steam_Verification, release))
	release.database_environment = .Development
	testing.expect(test, !operation_allowed(.Managed_Sign_In, release))

	migration := Boundary{
		environment = .Release,
		database_environment = .Release,
		database_role = .Historical,
		offline_migration = true,
		read_only = true,
	}
	testing.expect(test, operation_allowed(.Read_Historical, migration))
	migration.read_only = false
	testing.expect(test, !operation_allowed(.Read_Historical, migration))
	testing.expect(test, !operation_allowed(.Write_Migration_Staging, migration))
	migration.database_role = .Migration_Staging
	migration.separate_staging_file = true
	testing.expect(test, operation_allowed(.Write_Migration_Staging, migration))
}
