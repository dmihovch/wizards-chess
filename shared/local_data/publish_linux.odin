package local_data

import "core:strings"
import "core:sys/linux"

@(private)
publish_new_archive :: proc(stage, path: string) -> Error {
	source, source_error := strings.clone_to_cstring(stage, context.temp_allocator)
	destination, destination_error := strings.clone_to_cstring(path, context.temp_allocator)
	if source_error != nil || destination_error != nil do return .IO
	error := linux.renameat2(linux.AT_FDCWD, source, linux.AT_FDCWD, destination, {.NOREPLACE})
	#partial switch error {
	case .NONE: return .None
	case .EEXIST: return .Already_Exists
	case .ENOSYS, .EINVAL, .EOPNOTSUPP: return publish_by_link(stage, path)
	case: return .IO
	}
	return .IO
}
