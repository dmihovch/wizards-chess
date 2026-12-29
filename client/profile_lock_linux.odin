package client

import "core:os"
import "core:sys/linux"

lock_profile_file :: proc(file: ^os.File) -> bool {
	return linux.flock(linux.Fd(os.fd(file)), {.EX, .NB}) == nil
}
