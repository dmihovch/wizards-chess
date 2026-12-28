package server

import "core:encoding/json"
import "core:fmt"
import "core:net"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:time"
import "../shared/protocol"
import "sqlite"

DEFAULT_PORT :: 8080
HEADER_LIMIT :: 4096
REQUEST_TIMEOUT :: 2 * time.Second

main :: proc() {
	if len(os.args) < 3 || len(os.args) > 4 || os.args[1] != "--dev" {
		fmt.eprintln("Usage: wizards-server --dev <sqlite-file> [port]")
		os.exit(2)
	}
	port := DEFAULT_PORT
	if len(os.args) == 4 {
		parsed, ok := strconv.parse_int(os.args[3])
		if !ok || parsed < 1 || parsed > 65535 {
			fmt.eprintln("Invalid server port.")
			os.exit(2)
		}
		port = parsed
	}
	path := strings.clone_to_cstring(os.args[2], context.temp_allocator)
	repository, opened := open_repository(path)
	if !opened {
		fmt.eprintln("Could not open the native development database.")
		os.exit(1)
	}
	defer sqlite.close(repository.database)
	listener, error := net.listen_tcp({net.IP4_Loopback, port}, 16)
	if error != nil {
		fmt.eprintln("Could not listen on the development port.", error)
		os.exit(1)
	}
	defer net.close(listener)
	fmt.printf("Odin development server listening on http://127.0.0.1:%d\n", port)
	for {
		connection, _, accept_error := net.accept_tcp(listener)
		if accept_error != nil {
			fmt.eprintln("Could not accept a connection.", accept_error)
			break
		}
		serve_connection(connection, repository)
		free_all(context.temp_allocator)
	}
}

serve_connection :: proc(connection: net.TCP_Socket, repository: Repository) {
	defer net.close(connection)
	if net.set_option(connection, .Receive_Timeout, REQUEST_TIMEOUT) != nil ||
	   net.set_option(connection, .Send_Timeout, REQUEST_TIMEOUT) != nil {
				return
			}
	started := time.tick_now()
	buffer: [HEADER_LIMIT + protocol.MAX_REQUEST_BYTES]byte
	used, header_end := 0, -1
	for used < HEADER_LIMIT && header_end < 0 {
		count, error := net.recv_tcp(connection, buffer[used:])
		if error != nil || count == 0 || time.tick_since(started) > REQUEST_TIMEOUT do return
		used += count
		header_end = strings.index(string(buffer[:used]), "\r\n\r\n")
	}
	if header_end < 0 || header_end >= HEADER_LIMIT do return
	headers := string(buffer[:header_end])
	line, fields := strings.split_iterator(&headers, "\r\n")
	if !fields {
		line = string(buffer[:header_end])
		headers = ""
	}
	if line == "GET /healthz HTTP/1.1" {
		send_response(connection, "200 OK", {})
		return
	}
	if line != "POST /v1/command HTTP/1.1" {
		send_response(connection, "404 Not Found", {error = "Unknown endpoint."})
		return
	}
	length := -1
	for field in strings.split_iterator(&headers, "\r\n") {
		key, separator, value := strings.partition(field, ":")
		if separator == "" && len(field) > 0 do return
		if strings.equal_fold(key, "Transfer-Encoding") do return
		if !strings.equal_fold(key, "Content-Length") do continue
		if length >= 0 do return
		parsed, valid := strconv.parse_int(strings.trim_space(value))
		if !valid || parsed <= 0 || parsed > protocol.MAX_REQUEST_BYTES do return
		length = parsed
	}
	if length < 0 do return
	body_start := header_end + 4
	expected := body_start + length
	if used > expected do return
	for used < expected {
		count, error := net.recv_tcp(connection, buffer[used:expected])
		if error != nil || count == 0 || time.tick_since(started) > REQUEST_TIMEOUT do return
		used += count
	}
	command: protocol.Command
	if json.unmarshal(buffer[body_start:expected], &command, allocator = context.temp_allocator) != nil {
		send_response(connection, "400 Bad Request", {error = "Invalid command."})
		return
	}
	send_response(connection, "200 OK", handle_command(repository, command))
}

send_response :: proc(connection: net.TCP_Socket, status: string, response: protocol.Response) {
	body, error := json.marshal(response, allocator = context.temp_allocator)
	if error != nil || len(body) > protocol.MAX_RESPONSE_BYTES do return
	header := fmt.tprintf("HTTP/1.1 %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\nCache-Control: no-store\r\n\r\n", status, len(body))
	_, send_error := net.send_tcp(connection, transmute([]byte)header)
	if send_error == nil do net.send_tcp(connection, body)
}
