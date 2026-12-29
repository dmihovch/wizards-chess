package local_data

import "core:os"

@(private)
publish_by_link :: proc(stage, path: string) -> Error {
	error := os.link(stage, path)
	if error == .Exist do return .Already_Exists
	return .None if error == nil else .IO
}

when ODIN_OS != .Linux && ODIN_OS != .Windows {
	@(private)
	publish_new_archive :: proc(stage, path: string) -> Error {
		return publish_by_link(stage, path)
	}
}
