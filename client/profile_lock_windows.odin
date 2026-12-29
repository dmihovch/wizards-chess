package client

import "core:os"
import "core:sys/windows"

lock_profile_file :: proc(file: ^os.File) -> bool {
	operation: windows.OVERLAPPED
	flags := windows.LOCKFILE_EXCLUSIVE_LOCK | windows.LOCKFILE_FAIL_IMMEDIATELY
	return bool(windows.LockFileEx(windows.HANDLE(os.fd(file)), flags, 0, 1, 0, &operation))
}
