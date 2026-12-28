package protocol

MAX_REQUEST_BYTES :: 8 * 1024
MAX_RESPONSE_BYTES :: 256 * 1024

Command :: struct {
	action: string,
	session: string,
	username: string,
	match_id: string,
	revision: int,
	move: string,
	draw: string,
}

Match :: struct {
	id, white, black: string,
	revision: int,
	moves: []string,
	draw: string,
}

Response :: struct {
	error: string,
	session: string,
	match: Match,
}
