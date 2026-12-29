package local_data

import win32 "core:sys/windows"

@(private)
publish_new_archive :: proc(stage, path: string) -> Error {
	source := win32.utf8_to_wstring(stage)
	destination := win32.utf8_to_wstring(path)
	if source == nil || destination == nil do return .IO
	if win32.MoveFileExW(source, destination, win32.MOVEFILE_WRITE_THROUGH) do return .None
	error := win32.GetLastError()
	if error == win32.ERROR_FILE_EXISTS || error == win32.ERROR_ALREADY_EXISTS do return .Already_Exists
	return .IO
}
