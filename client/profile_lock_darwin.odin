package client

import "core:os"
import "core:c"
import "core:sys/darwin"

lock_profile_file :: proc(file: ^os.File) -> bool {
	return darwin.syscall_flock(c.int(os.fd(file)), darwin.LOCK_EX | darwin.LOCK_NB) == 0
}
