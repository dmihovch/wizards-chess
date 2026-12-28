package identity_contract

VERSION :: 1
MAX_OPAQUE_ID_BYTES :: 255
MAX_LINKED_IDENTITIES :: 32

Player_ID :: distinct string
Attempt_ID :: distinct string

Provider :: enum u8 {
	Unspecified,
	Google,
	GitHub,
	Discord,
	Steam,
}

Identity_Key :: struct {
	provider: Provider,
	subject: string,
}

Verified_Identity :: struct {
	current: Identity_Key,
	linked: []Identity_Key,
}

Managed_Attempt :: struct {
	version: u16,
	id: Attempt_ID,
	provider: Provider,
	allowed_return_uri: string,
	expires_at_unix: i64,
	consumed: bool,
}

// The server verifier supplies this evidence after checking issuer and callback proof.
Callback_Evidence :: struct {
	attempt_id: Attempt_ID,
	return_uri: string,
	bound_to_attempt: bool,
	canceled: bool,
	identity: Verified_Identity,
}

Callback_Status :: enum u8 {
	Unsupported_Attempt,
	Accepted,
	Expired,
	Replay,
	Mismatch,
	Canceled,
	Invalid_Identity,
}

Resolution :: enum u8 {
	Invalid_Identity,
	Bound,
	Unlinked,
	Ownership_Conflict,
}

complete_managed_attempt :: proc(
	attempt: ^Managed_Attempt,
	evidence: Callback_Evidence,
	now_unix: i64,
) -> Callback_Status {
	if attempt.version != VERSION || !is_managed_provider(attempt.provider) ||
	   !is_opaque_id(string(attempt.id)) || attempt.allowed_return_uri == "" {
		return .Unsupported_Attempt
	}
	if attempt.consumed do return .Replay
	if now_unix >= attempt.expires_at_unix do return .Expired
	if !evidence.bound_to_attempt || evidence.attempt_id != attempt.id ||
	   evidence.return_uri != attempt.allowed_return_uri {
		return .Mismatch
	}
	if evidence.canceled {
		attempt.consumed = true
		return .Canceled
	}
	if evidence.identity.current.provider != attempt.provider do return .Mismatch
	if !is_valid_identity(evidence.identity) do return .Invalid_Identity
	attempt.consumed = true
	return .Accepted
}

resolve_player :: proc(
	identity: Verified_Identity,
	bindings: map[Identity_Key]Player_ID,
) -> (Player_ID, Resolution) {
	if !is_valid_identity(identity) do return "", .Invalid_Identity

	current_player := bindings[identity.current]
	linked_player := current_player
	for key in identity.linked {
		owner := bindings[key]
		if owner == "" do continue
		if linked_player != "" && owner != linked_player do return "", .Ownership_Conflict
		linked_player = owner
	}
	if current_player == "" do return "", .Unlinked
	return current_player, .Bound
}

is_valid_identity :: proc(identity: Verified_Identity) -> bool {
	if !is_valid_identity_key(identity.current) || len(identity.linked) > MAX_LINKED_IDENTITIES {
		return false
	}
	for key in identity.linked {
		if !is_valid_identity_key(key) do return false
	}
	return true
}

is_valid_identity_key :: proc(key: Identity_Key) -> bool {
	if !is_opaque_id(key.subject) do return false
	switch key.provider {
	case .Unspecified: return false
	case .Google: return true
	case .GitHub, .Discord, .Steam:
		has_nonzero_digit := false
		for character in key.subject {
			if character < '0' || character > '9' do return false
			if character != '0' do has_nonzero_digit = true
		}
		return has_nonzero_digit
	}
	return false
}

is_managed_provider :: proc(provider: Provider) -> bool {
	return provider == .Google || provider == .GitHub || provider == .Discord
}

@(private)
is_opaque_id :: proc(value: string) -> bool {
	if len(value) == 0 || len(value) > MAX_OPAQUE_ID_BYTES do return false
	for character in value {
		if character < '!' || character > '~' do return false
	}
	return true
}
