package client

import "core:testing"
import "core:thread"
import "vendor:curl"
import "../shared/protocol"

FIXTURE_SERVER_PORT :: #config(WIZARDS_FIXTURE_SERVER_PORT, 0)

when FIXTURE_SERVER_PORT > 0 {
	@(test)
	native_transport_respects_seats :: proc(test: ^testing.T) {
		if !testing.expect(test, curl.global_init(curl.GLOBAL_DEFAULT) == .E_OK) do return
		defer curl.global_cleanup()

		endpoint := development_endpoint(FIXTURE_SERVER_PORT)
		defer delete(endpoint)
		white := Request_Job{endpoint = endpoint, response = make([]byte, protocol.MAX_RESPONSE_BYTES)}
		black := Request_Job{endpoint = endpoint, response = make([]byte, protocol.MAX_RESPONSE_BYTES)}
		defer delete(white.response)
		defer delete(black.response)

		white_session := fixture_request(test, &white, {action = "fixture_sign_in", username = "transport_white"}).session
		black_session := fixture_request(test, &black, {action = "fixture_sign_in", username = "transport_black"}).session
		if !testing.expect(test, white_session != "" && black_session != "" && white_session != black_session) do return

		match := fixture_request(test, &white, {action = "create", session = white_session}).match
		if !testing.expect(test, match.id != "") do return
		joined := fixture_request(test, &black, {action = "join", session = black_session, match_id = match.id}).match
		testing.expect_value(test, joined.black, "transport_black")
		testing.expect_value(test, joined.revision, 2)

		move := protocol.Command{action = "move", session = black_session, match_id = match.id, revision = joined.revision, move = "e2e4"}
		denied := fixture_request(test, &black, move)
		testing.expect_value(test, denied.error, "It is the other player's turn.")
		testing.expect_value(test, denied.match.revision, joined.revision)
		move.session = white_session
		committed := fixture_request(test, &white, move)
		testing.expect_value(test, committed.error, "")
		observed := fixture_request(test, &black, {action = "get", session = black_session, match_id = match.id})
		testing.expect_value(test, observed.match.revision, joined.revision + 1)
		if testing.expect_value(test, len(observed.match.moves), 1) {
			testing.expect_value(test, observed.match.moves[0], "e2e4")
		}
	}

	fixture_request :: proc(test: ^testing.T, job: ^Request_Job, command: protocol.Command) -> protocol.Response {
		if !testing.expect(test, start_request(job, command)) do return {}
		thread.join(job.worker)
		reply, received := poll_request(job)
		if !testing.expect(test, received) {
			thread.destroy(job.worker)
			job.worker = nil
			return {}
		}
		return reply
	}
}
