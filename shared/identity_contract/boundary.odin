package identity_contract

Environment :: enum u8 {
	Unspecified,
	Development,
	Release,
}

Database_Role :: enum u8 {
	Unspecified,
	Native_Fixture,
	Native_Release,
	Historical,
	Migration_Staging,
}

Operation :: enum u8 {
	Unspecified,
	Fixture_Sign_In,
	Managed_Sign_In,
	Steam_Verification,
	Read_Historical,
	Write_Migration_Staging,
}

Boundary :: struct {
	environment: Environment,
	database_environment: Environment,
	database_role: Database_Role,
	listener_is_loopback: bool,
	peer_is_loopback: bool,
	through_proxy: bool,
	verified_https: bool,
	offline_migration: bool,
	read_only: bool,
	separate_staging_file: bool,
}

operation_allowed :: proc(operation: Operation, boundary: Boundary) -> bool {
	if !is_known_environment(boundary.environment) ||
	   boundary.environment != boundary.database_environment {
		return false
	}
	switch operation {
	case .Unspecified: return false
	case .Fixture_Sign_In:
		return boundary.environment == .Development && boundary.database_role == .Native_Fixture &&
		       boundary.listener_is_loopback && boundary.peer_is_loopback && !boundary.through_proxy &&
		       !boundary.offline_migration && !boundary.read_only
	case .Managed_Sign_In:
		return boundary.environment == .Release && boundary.database_role == .Native_Release &&
		       boundary.verified_https && !boundary.offline_migration && !boundary.read_only
	case .Steam_Verification:
		// The Steamworks packaging gate owns opening this route.
		return false
	case .Read_Historical:
		return boundary.offline_migration && boundary.database_role == .Historical && boundary.read_only
	case .Write_Migration_Staging:
		return boundary.offline_migration && boundary.database_role == .Migration_Staging &&
		       boundary.separate_staging_file && !boundary.read_only
	}
	return false
}

@(private)
is_known_environment :: proc(environment: Environment) -> bool {
	return environment == .Development || environment == .Release
}
