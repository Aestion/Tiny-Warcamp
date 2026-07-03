extends Node

signal identity_changed(identity: Dictionary)

const SteamServiceScript := preload("res://scripts/platform/steam_service.gd")

var _initialized := false
var _steam_service = SteamServiceScript.new()
var _identity := {}


func _ready() -> void:
	initialize()


func initialize() -> void:
	if _initialized:
		return
	_steam_service.init_service()
	_identity = _steam_service.identity()
	_initialized = true
	identity_changed.emit(get_identity())


func get_identity() -> Dictionary:
	if not _initialized:
		initialize()
	return _identity.duplicate(true)


func has_steam_identity() -> bool:
	return str(get_identity().get("provider", "")) == "steam"


func get_steam_service():
	if not _initialized:
		initialize()
	return _steam_service


func provider_label() -> String:
	if has_steam_identity():
		return "Steam"
	return "Local"
