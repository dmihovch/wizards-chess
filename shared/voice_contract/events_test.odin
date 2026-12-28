package voice_contract

import "core:testing"
import "../chess"

FIXTURE_SEATS :: Match_Seats{"match-1", "alder", "birch"}
FIXTURE_REVISION :: u64(9)
FIXTURE_NOW_MILLIS :: u64(100)
FIXTURE_LIMITS :: Stream_Limits{max_frames = 3, max_frame_bytes = 8, max_total_bytes = 12}

fixture_line :: proc(line_id: string, intent: Intent, audience: Audience) -> Line_Authorization {
	return {
		version = VERSION,
		stream = {FIXTURE_SEATS.match_id, line_id, 1},
		owner_player_id = FIXTURE_SEATS.white_player_id,
		speaker_piece_id = "alder-knight",
		intent = intent,
		audience = audience,
		revision = FIXTURE_REVISION,
		expires_at_millis = 200,
	}
}

@(test)
private_and_formal_lines_have_distinct_audiences :: proc(test: ^testing.T) {
	private := fixture_line("conversation-1", .Conversation, .Owner)
	objection := fixture_line("objection-1", .Formal_Objection, .Match)
	bargain := fixture_line("bargain-1", .Formal_Bargain, .Match)
	bargain.offer_id = "offer-1"

	testing.expect(test, private.stream.match_id == objection.stream.match_id && private.revision == objection.revision)
	testing.expect(test, can_receive_line(FIXTURE_SEATS, private, "alder", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	testing.expect(test, !can_receive_line(FIXTURE_SEATS, private, "birch", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	viewers := [?]string{"alder", "birch"}
	for viewer in viewers {
		testing.expect(test, can_receive_line(FIXTURE_SEATS, objection, viewer, FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
		testing.expect(test, can_receive_line(FIXTURE_SEATS, bargain, viewer, FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	}
	testing.expect(test, !can_receive_line(FIXTURE_SEATS, bargain, "visitor", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	testing.expect(test, !can_receive_line(FIXTURE_SEATS, objection, "birch", FIXTURE_REVISION + 1, FIXTURE_NOW_MILLIS))
	testing.expect(test, !can_receive_line(FIXTURE_SEATS, private, "alder", FIXTURE_REVISION, 200))
	private.audience = .Match
	bargain.offer_id = ""
	testing.expect(test, !can_receive_line(FIXTURE_SEATS, private, "birch", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	testing.expect(test, !can_receive_line(FIXTURE_SEATS, bargain, "birch", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
}

@(test)
owner_local_relay_requires_the_approved_shared_line :: proc(test: ^testing.T) {
	line := fixture_line("objection-1", .Formal_Objection, .Match)
	descriptor := Audio_Stream_Descriptor{
		version = VERSION,
		stream = line.stream,
		audience = .Match,
		origin = .Owner_Local,
		codec = .Opus,
		channels = 1,
	}
	testing.expect(test, !can_relay_local_audio(FIXTURE_SEATS, line, descriptor, "alder", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	line.allow_local_audio = true
	testing.expect(test, can_relay_local_audio(FIXTURE_SEATS, line, descriptor, "alder", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	testing.expect(test, !can_relay_local_audio(FIXTURE_SEATS, line, descriptor, "birch", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	audiences := [?]Audience{.Owner, .Unspecified}
	for audience in audiences {
		mismatch := descriptor
		mismatch.audience = audience
		testing.expect(test, !can_relay_local_audio(FIXTURE_SEATS, line, mismatch, "alder", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	}
	bad_codec := descriptor
	bad_codec.codec = .PCM
	testing.expect(test, !can_relay_local_audio(FIXTURE_SEATS, line, bad_codec, "alder", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	wrong_stream := descriptor
	wrong_stream.stream.generation += 1
	testing.expect(test, !can_relay_local_audio(FIXTURE_SEATS, line, wrong_stream, "alder", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))

	private := fixture_line("conversation-1", .Conversation, .Owner)
	private.allow_local_audio = true
	descriptor.stream = private.stream
	descriptor.audience = .Owner
	testing.expect(test, !can_relay_local_audio(FIXTURE_SEATS, private, descriptor, "alder", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
}

@(test)
caption_bounds_and_order_are_enforced_before_advancing :: proc(test: ^testing.T) {
	stream := fixture_line("line-1", .Conversation, .Owner).stream
	cursor := begin_stream(stream, FIXTURE_LIMITS)
	segment := Caption_Segment{
		header = {version = VERSION, stream = stream},
		approved_text = "Properly!",
	}
	testing.expect(test, !accept_caption(&cursor, segment))
	invalid_text := []u8{0xff}
	segment.approved_text = string(invalid_text)
	testing.expect(test, !accept_caption(&cursor, segment))
	segment.approved_text = "Of course"
	segment.header.sequence = 1
	testing.expect(test, !accept_caption(&cursor, segment))
	segment.header.sequence = 0
	segment.approved_text = "Careful"
	testing.expect(test, accept_caption(&cursor, segment))
	testing.expect(test, !accept_caption(&cursor, segment))
	segment.header.sequence = 1
	segment.approved_text = "Enough"
	testing.expect(test, !accept_caption(&cursor, segment))
	testing.expect_value(test, cursor.accepted_bytes, 7)
	segment.approved_text = "Right"
	segment.header.final = true
	testing.expect(test, accept_caption(&cursor, segment))
	testing.expect_value(test, cursor.status, Stream_Status.Finished)
	segment.header.sequence += 1
	testing.expect(test, !accept_caption(&cursor, segment))
}

@(test)
late_audio_is_discarded_after_cancel_and_generation_change :: proc(test: ^testing.T) {
	stream := fixture_line("line-1", .Conversation, .Owner).stream
	cursor := begin_stream(stream, FIXTURE_LIMITS)
	chunk := Audio_Chunk{
		header = {version = VERSION, stream = stream},
		encoded = {1, 2, 3},
	}
	testing.expect(test, accept_audio(&cursor, chunk))
	chunk.header.sequence = 1
	testing.expect(test, cancel_stream(&cursor, stream))
	testing.expect(test, !accept_audio(&cursor, chunk))

	stream.generation += 1
	cursor = begin_stream(stream, FIXTURE_LIMITS)
	chunk.header.sequence = 0
	testing.expect(test, !accept_audio(&cursor, chunk))
	testing.expect(test, !cancel_stream(&cursor, chunk.header.stream))
	chunk.header.stream = stream
	chunk.encoded = {0, 1, 2, 3, 4, 5, 6, 7, 8}
	testing.expect(test, !accept_audio(&cursor, chunk))
	chunk.encoded = {1}
	for sequence in 0..<FIXTURE_LIMITS.max_frames {
		chunk.header.sequence = sequence
		testing.expect(test, accept_audio(&cursor, chunk))
	}
	chunk.header.sequence += 1
	testing.expect(test, !accept_audio(&cursor, chunk))
}

@(test)
a_refused_order_has_a_separate_announcement_and_no_move_commit :: proc(test: ^testing.T) {
	game := chess.new_game()
	defer chess.destroy_game(&game)
	initial_position := game.position
	ordered_move, parsed := chess.parse_uci("g1f3")
	testing.expect(test, parsed && chess.is_legal(&game.position, ordered_move))

	lock_in := fixture_line("lock-in-17", .Order_Locked, .Match)
	lock_in.order = Order_Announcement{"order-17", "alder-knight", ordered_move.to}
	announcement, has_order := lock_in.order.(Order_Announcement)
	testing.expect(test, has_order)
	testing.expect_value(test, announcement.piece_id, "alder-knight")
	testing.expect_value(test, announcement.destination, ordered_move.to)
	testing.expect(test, can_receive_line(FIXTURE_SEATS, lock_in, "birch", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))

	objection := fixture_line("refusal-17", .Formal_Objection, .Match)
	objection.related_order_id = announcement.order_id
	testing.expect_value(test, objection.related_order_id, "order-17")
	testing.expect(test, can_receive_line(FIXTURE_SEATS, objection, "birch", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
	testing.expect(test, objection.stream != lock_in.stream && objection.revision == lock_in.revision)
	testing.expect_value(test, len(game.moves), 0)
	testing.expect(test, game.position == initial_position)

	lock_in.order = Order_Announcement{"order-17", "alder-knight", chess.NO_SQUARE}
	testing.expect(test, !can_receive_line(FIXTURE_SEATS, lock_in, "birch", FIXTURE_REVISION, FIXTURE_NOW_MILLIS))
}
