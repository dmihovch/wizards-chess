package voice_contract

import "core:unicode/utf8"
import "../chess"

VERSION :: 1

Audience :: enum u8 { Unspecified, Owner, Match }
Intent :: enum u8 { Unspecified, Conversation, Formal_Objection, Formal_Bargain, Order_Locked }

Match_Seats :: struct {
	match_id, white_player_id, black_player_id: string,
}

Stream_Key :: struct {
	match_id, line_id: string,
	generation: u32,
}

Order_Announcement :: struct {
	order_id, piece_id: string,
	destination: chess.Square,
}

// The match service issues this record after checking the piece's current binding.
Line_Authorization :: struct {
	version: u16,
	stream: Stream_Key,
	owner_player_id, speaker_piece_id: string,
	intent: Intent,
	audience: Audience,
	revision: Maybe(u64),
	offer_id, related_order_id: string,
	allow_local_audio: bool,
	order: Maybe(Order_Announcement),
	expires_at_millis: u64,
}

Frame_Header :: struct {
	version: u16,
	stream: Stream_Key,
	sequence: u32,
	final: bool,
}

Caption_Segment :: struct {
	header: Frame_Header,
	approved_text: string,
}

Renderer_Origin :: enum u8 { Unspecified, Owner_Local, Managed, Owner_Recording }
Audio_Codec :: enum u8 { Unspecified, Opus, PCM }

Audio_Stream_Descriptor :: struct {
	version: u16,
	stream: Stream_Key,
	audience: Audience,
	origin: Renderer_Origin,
	codec: Audio_Codec,
	channels: u8,
	recording_version: Maybe(u32),
}

Audio_Chunk :: struct {
	header: Frame_Header,
	presentation_millis: u64,
	encoded: []u8,
}

Stream_Limits :: struct {
	max_frames: u32,
	max_frame_bytes, max_total_bytes: int,
}

Stream_Cursor :: struct {
	stream: Stream_Key,
	limits: Stream_Limits,
	next_sequence: u32,
	accepted_bytes: int,
	status: Stream_Status,
}

Stream_Status :: enum u8 { Inactive, Open, Finished, Cancelled }

player_side :: proc(seats: Match_Seats, player_id: string) -> (chess.Side, bool) {
	if player_id == "" || (seats.white_player_id != "" && seats.white_player_id == seats.black_player_id) {
		return {}, false
	}
	if player_id == seats.white_player_id do return .White, true
	if player_id == seats.black_player_id do return .Black, true
	return {}, false
}

can_receive_line :: proc(
	seats: Match_Seats,
	line: Line_Authorization,
	viewer_player_id: string,
	live_revision: u64,
	now_millis: u64,
) -> bool {
	_, owner_seated := player_side(seats, line.owner_player_id)
	_, viewer_seated := player_side(seats, viewer_player_id)
	if line.version != VERSION || !owner_seated || !viewer_seated ||
	   !valid_stream_key(line.stream) || line.stream.match_id != seats.match_id ||
	   line.speaker_piece_id == "" || now_millis >= line.expires_at_millis {
		return false
	}

	switch line.intent {
	case .Conversation:
		return line.audience == .Owner && viewer_player_id == line.owner_player_id &&
		       line.order == nil && line.offer_id == "" && line.related_order_id == ""
	case .Formal_Objection, .Formal_Bargain:
		revision, has_revision := line.revision.(u64)
		return line.audience == .Match && has_revision && revision == live_revision && line.order == nil &&
		       (line.intent != .Formal_Bargain || line.offer_id != "")
	case .Order_Locked:
		order, has_order := line.order.(Order_Announcement)
		revision, has_revision := line.revision.(u64)
		return line.audience == .Match && has_revision && revision <= live_revision && has_order &&
		       order.order_id != "" && order.piece_id != "" && chess.is_valid_square(order.destination)
	case .Unspecified:
		return false
	}
	return false
}

can_relay_local_audio :: proc(
	seats: Match_Seats,
	line: Line_Authorization,
	descriptor: Audio_Stream_Descriptor,
	sender_player_id: string,
	live_revision: u64,
	now_millis: u64,
) -> bool {
	return line.audience == .Match && line.allow_local_audio && sender_player_id == line.owner_player_id &&
	       descriptor.version == VERSION && descriptor.stream == line.stream && descriptor.audience == line.audience &&
	       descriptor.origin == .Owner_Local && descriptor.codec == .Opus &&
	       (descriptor.channels == 1 || descriptor.channels == 2) && descriptor.recording_version == nil &&
	       can_receive_line(seats, line, sender_player_id, live_revision, now_millis)
}

begin_stream :: proc(stream: Stream_Key, limits: Stream_Limits) -> Stream_Cursor {
	if !valid_stream_key(stream) || limits.max_frames == 0 ||
	   limits.max_frame_bytes <= 0 || limits.max_total_bytes <= 0 {
		return {}
	}
	return {stream = stream, limits = limits, status = .Open}
}

cancel_stream :: proc(cursor: ^Stream_Cursor, stream: Stream_Key) -> bool {
	if cursor.status != .Open || cursor.stream != stream do return false
	cursor.status = .Cancelled
	return true
}

accept_caption :: proc(cursor: ^Stream_Cursor, segment: Caption_Segment) -> bool {
	if !valid_text(segment.approved_text, cursor.limits.max_frame_bytes) do return false
	return advance_stream(cursor, segment.header, len(segment.approved_text))
}

accept_audio :: proc(cursor: ^Stream_Cursor, chunk: Audio_Chunk) -> bool {
	return advance_stream(cursor, chunk.header, len(chunk.encoded))
}

@(private)
advance_stream :: proc(cursor: ^Stream_Cursor, header: Frame_Header, payload_bytes: int) -> bool {
	if cursor.status != .Open || header.version != VERSION || cursor.stream != header.stream ||
	   header.sequence != cursor.next_sequence || cursor.next_sequence >= cursor.limits.max_frames ||
	   payload_bytes <= 0 || payload_bytes > cursor.limits.max_frame_bytes ||
	   payload_bytes > cursor.limits.max_total_bytes - cursor.accepted_bytes {
		return false
	}

	cursor.accepted_bytes += payload_bytes
	cursor.next_sequence += 1
	if header.final do cursor.status = .Finished
	return true
}

@(private)
valid_stream_key :: proc(stream: Stream_Key) -> bool {
	return stream.match_id != "" && stream.line_id != "" && stream.generation > 0
}

@(private)
valid_text :: proc(value: string, max_bytes: int) -> bool {
	return len(value) > 0 && len(value) <= max_bytes && utf8.valid_string(value)
}
