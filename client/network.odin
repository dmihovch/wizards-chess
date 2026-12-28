package client

import "core:c"
import "core:encoding/json"
import "core:fmt"
import "core:strings"
import "core:thread"
import "vendor:curl"
import "../shared/protocol"

Request_Job :: struct {
	worker: ^thread.Thread,
	endpoint: cstring,
	request: [protocol.MAX_REQUEST_BYTES]byte,
	request_size: int,
	response: []byte,
	response_size: int,
	succeeded: bool,
}

start_request :: proc(job: ^Request_Job, command: protocol.Command) -> bool {
	if job.worker != nil do return false
	payload, error := json.marshal(command, allocator = context.temp_allocator)
	if error != nil || len(payload) > len(job.request) do return false
	job.request_size = copy(job.request[:], payload)
	job.response_size = 0
	job.succeeded = false
	job.worker = thread.create_and_start_with_data(job, perform_request)
	return job.worker != nil
}

perform_request :: proc(data: rawptr) {
	job := cast(^Request_Job)data
	handle := curl.easy_init()
	if handle == nil do return
	defer curl.easy_cleanup(handle)
	headers := curl.slist_append(nil, "Content-Type: application/json")
	if headers == nil do return
	defer curl.slist_free_all(headers)

	if curl.easy_setopt(handle, .URL, job.endpoint) != .E_OK ||
	   curl.easy_setopt(handle, .HTTPHEADER, headers) != .E_OK ||
	   curl.easy_setopt(handle, .POSTFIELDS, raw_data(job.request[:])) != .E_OK ||
	   curl.easy_setopt(handle, .POSTFIELDSIZE, c.long(job.request_size)) != .E_OK ||
	   curl.easy_setopt(handle, .WRITEFUNCTION, receive_bytes) != .E_OK ||
	   curl.easy_setopt(handle, .WRITEDATA, job) != .E_OK ||
	   curl.easy_setopt(handle, .CONNECTTIMEOUT_MS, c.long(1000)) != .E_OK ||
	   curl.easy_setopt(handle, .TIMEOUT_MS, c.long(2500)) != .E_OK ||
	   curl.easy_setopt(handle, .NOSIGNAL, c.long(1)) != .E_OK ||
	   curl.easy_setopt(handle, .NOPROXY, cstring("*")) != .E_OK {
		return
	}
	job.succeeded = curl.easy_perform(handle) == .E_OK
}

receive_bytes :: proc "c" (buffer: [^]byte, unit, count: c.size_t, data: rawptr) -> c.size_t {
	job := cast(^Request_Job)data
	if unit != 1 || count > c.size_t(len(job.response)) - c.size_t(job.response_size) do return 0
	size := int(count)
	copy(job.response[job.response_size:][:size], buffer[:size])
	job.response_size += size
	return count
}

poll_request :: proc(job: ^Request_Job) -> (protocol.Response, bool) {
	if job.worker == nil || !thread.is_done(job.worker) do return {}, false
	thread.destroy(job.worker)
	job.worker = nil
	if !job.succeeded do return {error = "Could not reach the Odin server."}, true
	response: protocol.Response
	if json.unmarshal(job.response[:job.response_size], &response, allocator = context.temp_allocator) != nil {
		return {error = "The server returned an invalid response."}, true
	}
	return response, true
}

development_endpoint :: proc(port: int) -> cstring {
	return strings.clone_to_cstring(fmt.tprintf("http://127.0.0.1:%d/v1/command", port))
}
