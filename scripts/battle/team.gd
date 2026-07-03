class_name Team
extends RefCounted

const BLUE := 0
const RED := 1

static func opponent(team: int) -> int:
	return RED if team == BLUE else BLUE

static func name_for(team: int) -> String:
	return "Blue" if team == BLUE else "Red"
