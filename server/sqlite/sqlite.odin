package sqlite

import "core:strings"
import "core:c"

when ODIN_OS == .Linux {
	foreign import library "system:libsqlite3.so.0"
} else {
	foreign import library "system:sqlite3"
}

Database :: struct {}
Statement :: struct {}
OK :: 0
ROW :: 100
DONE :: 101

@(default_calling_convention="c", link_prefix="sqlite3_")
foreign library {
	open :: proc(path: cstring, database: ^^Database) -> c.int ---
	close :: proc(database: ^Database) -> c.int ---
	busy_timeout :: proc(database: ^Database, milliseconds: c.int) -> c.int ---
	changes :: proc(database: ^Database) -> c.int ---
	exec :: proc(database: ^Database, sql: cstring, callback: rawptr, argument: rawptr, error: ^cstring) -> c.int ---
	prepare_v2 :: proc(database: ^Database, sql: cstring, length: c.int, stmt: ^^Statement, tail: ^cstring) -> c.int ---
	finalize :: proc(stmt: ^Statement) -> c.int ---
	step :: proc(stmt: ^Statement) -> c.int ---
	bind_text :: proc(stmt: ^Statement, index: c.int, value: cstring, length: c.int, lifetime: rawptr) -> c.int ---
	bind_int64 :: proc(stmt: ^Statement, index: c.int, value: i64) -> c.int ---
	column_text :: proc(stmt: ^Statement, column: c.int) -> cstring ---
	column_int64 :: proc(stmt: ^Statement, column: c.int) -> i64 ---
}

prepare :: proc(database: ^Database, sql: cstring) -> ^Statement {
	stmt: ^Statement
	if prepare_v2(database, sql, -1, &stmt, nil) != OK do return nil
	return stmt
}

bind_string :: proc(stmt: ^Statement, index: c.int, value: string) -> bool {
	// SQLite copies the text before the caller's temporary allocator is reset.
	text := strings.clone_to_cstring(value, context.temp_allocator)
	return bind_text(stmt, index, text, c.int(len(value)), rawptr(max(uintptr))) == OK
}

text :: proc(stmt: ^Statement, column: c.int) -> string {
	return strings.clone(string(column_text(stmt, column)), context.temp_allocator)
}
