package server

import "core:crypto"
import "core:encoding/hex"
import "core:encoding/json"
import "core:time"
import "../shared/protocol"
import "sqlite"

DEVELOPMENT_DATABASE_ID :: 0x575A4348

Repository :: struct {
	database: ^sqlite.Database,
}

open_repository :: proc(path: cstring) -> (Repository, bool) {
	repository: Repository
	if sqlite.open(path, &repository.database) != sqlite.OK ||
	   sqlite.busy_timeout(repository.database, 1000) != sqlite.OK ||
	   !is_development_database(repository.database) ||
	   sqlite.exec(repository.database, #load("schema.sql", cstring), nil, nil, nil) != sqlite.OK {
		if repository.database != nil do sqlite.close(repository.database)
		return {}, false
	}
	return repository, true
}

is_development_database :: proc(database: ^sqlite.Database) -> bool {
	marker := sqlite.prepare(database, "PRAGMA application_id")
	if marker == nil do return false
	defer sqlite.finalize(marker)
	if sqlite.step(marker) != sqlite.ROW do return false
	id := sqlite.column_int64(marker, 0)
	if id == DEVELOPMENT_DATABASE_ID do return true
	if id != 0 do return false

	// An unmarked file is eligible only when it has no schema to preserve.
	tables := sqlite.prepare(database, "SELECT 1 FROM sqlite_schema LIMIT 1")
	if tables == nil do return false
	defer sqlite.finalize(tables)
	return sqlite.step(tables) == sqlite.DONE
}

new_token :: proc() -> string {
	bytes: [32]byte
	crypto.rand_bytes(bytes[:])
	encoded := hex.encode(bytes[:], context.temp_allocator)
	return string(encoded)
}

fixture_session :: proc(repository: Repository, username: string) -> string {
	user := sqlite.prepare(repository.database, "INSERT OR IGNORE INTO users (username) VALUES (?)")
	if user == nil do return ""
	defer sqlite.finalize(user)
	if !sqlite.bind_string(user, 1, username) || sqlite.step(user) != sqlite.DONE do return ""

	insert := sqlite.prepare(repository.database, "INSERT INTO sessions (token, username, expires) VALUES (?, ?, ?)")
	if insert == nil do return ""
	defer sqlite.finalize(insert)
	token := new_token()
	expires := time.to_unix_seconds(time.now()) + 24 * 60 * 60
	if !sqlite.bind_string(insert, 1, token) || !sqlite.bind_string(insert, 2, username) ||
	   sqlite.bind_int64(insert, 3, expires) != sqlite.OK || sqlite.step(insert) != sqlite.DONE {
				return ""
			}
	return token
}

session_user :: proc(repository: Repository, token: string) -> string {
	if len(token) != 64 do return ""
	query := sqlite.prepare(repository.database, "SELECT username FROM sessions WHERE token = ? AND expires > ?")
	if query == nil do return ""
	defer sqlite.finalize(query)
	if !sqlite.bind_string(query, 1, token) ||
	   sqlite.bind_int64(query, 2, time.to_unix_seconds(time.now())) != sqlite.OK ||
	   sqlite.step(query) != sqlite.ROW {
				return ""
			}
	return sqlite.text(query, 0)
}

create_match :: proc(repository: Repository, username: string) -> (protocol.Match, bool) {
	insert := sqlite.prepare(repository.database, "INSERT INTO matches (id, white) VALUES (?, ?)")
	if insert == nil do return {}, false
	defer sqlite.finalize(insert)
	id := new_token()[:16]
	if !sqlite.bind_string(insert, 1, id) || !sqlite.bind_string(insert, 2, username) ||
	   sqlite.step(insert) != sqlite.DONE {
				return {}, false
			}
	return protocol.Match{id = id, white = username, revision = 1}, true
}

load_match :: proc(repository: Repository, id: string) -> (protocol.Match, bool) {
	query := sqlite.prepare(repository.database, "SELECT white, black, revision, moves, draw FROM matches WHERE id = ?")
	if query == nil do return {}, false
	defer sqlite.finalize(query)
	if !sqlite.bind_string(query, 1, id) || sqlite.step(query) != sqlite.ROW do return {}, false
	match := protocol.Match{
		id = id, white = sqlite.text(query, 0), black = sqlite.text(query, 1),
		revision = int(sqlite.column_int64(query, 2)), draw = sqlite.text(query, 4),
	}
	moves := sqlite.text(query, 3)
	if json.unmarshal_string(moves, &match.moves, allocator = context.temp_allocator) != nil do return {}, false
	return match, true
}

claim_seat :: proc(repository: Repository, match: protocol.Match, username: string) -> bool {
	update := sqlite.prepare(repository.database,
		"UPDATE matches SET black = ?, revision = revision + 1 WHERE id = ? AND revision = ? AND black IS NULL AND white <> ?")
	if update == nil do return false
	defer sqlite.finalize(update)
	return sqlite.bind_string(update, 1, username) && sqlite.bind_string(update, 2, match.id) &&
	       sqlite.bind_int64(update, 3, i64(match.revision)) == sqlite.OK && sqlite.bind_string(update, 4, username) &&
	       sqlite.step(update) == sqlite.DONE && sqlite.changes(repository.database) == 1
}

save_match :: proc(repository: Repository, match: protocol.Match) -> bool {
	update := sqlite.prepare(repository.database,
		"UPDATE matches SET moves = ?, draw = ?, revision = revision + 1 WHERE id = ? AND revision = ?")
	if update == nil do return false
	defer sqlite.finalize(update)
	moves, error := json.marshal(match.moves, allocator = context.temp_allocator)
	return error == nil && sqlite.bind_string(update, 1, string(moves)) && sqlite.bind_string(update, 2, match.draw) &&
	       sqlite.bind_string(update, 3, match.id) && sqlite.bind_int64(update, 4, i64(match.revision)) == sqlite.OK &&
	       sqlite.step(update) == sqlite.DONE && sqlite.changes(repository.database) == 1
}
