extends Node

signal changed(settings: Dictionary)

const DEFAULTS := {
	"music_volume": 0.75,
	"sfx_volume": 0.85,
	"battle_speed": 1,
	"fullscreen": false,
	"resolution": "1280x720",
	"ui_scale": 1.0,
	"language": "zh_CN",
	"colorblind_mode": "off",
	"reduce_flashes": false,
	"local_telemetry_enabled": true,
	"network_ghosts_enabled": true,
}

var values: Dictionary = DEFAULTS.duplicate(true)
var _initialized := false


func _ready() -> void:
	initialize()


func initialize() -> Dictionary:
	if _initialized:
		return snapshot()
	if has_node("/root/SaveService"):
		var saved: Dictionary = get_node("/root/SaveService").load_profile_settings(DEFAULTS)
		for key in DEFAULTS:
			if saved.has(key):
				values[key] = saved[key]
	_sanitize()
	_apply_all()
	_initialized = true
	return snapshot()


func snapshot() -> Dictionary:
	return values.duplicate(true)


func get_value(key: String, fallback = null):
	return values.get(key, fallback)


func set_value(key: String, value, persist := true) -> bool:
	if not DEFAULTS.has(key):
		return false
	values[key] = value
	_sanitize()
	_apply_value(key)
	if persist:
		save()
	changed.emit(snapshot())
	return true


func reset_defaults() -> void:
	values = DEFAULTS.duplicate(true)
	_apply_all()
	save()
	changed.emit(snapshot())


func save() -> bool:
	if has_node("/root/SaveService"):
		return get_node("/root/SaveService").save_profile_settings(values)
	return false


func _sanitize() -> void:
	values["music_volume"] = clampf(float(values.get("music_volume", 0.75)), 0.0, 1.0)
	values["sfx_volume"] = clampf(float(values.get("sfx_volume", 0.85)), 0.0, 1.0)
	var requested_speed := int(values.get("battle_speed", 1))
	values["battle_speed"] = requested_speed if requested_speed in [1, 2, 4] else 1
	values["ui_scale"] = clampf(float(values.get("ui_scale", 1.0)), 0.8, 1.25)
	if str(values.get("resolution", "")) not in ["1280x720", "1440x900", "1600x900", "1920x1080"]:
		values["resolution"] = "1280x720"
	if str(values.get("colorblind_mode", "off")) not in ["off", "deuteranopia", "protanopia", "tritanopia"]:
		values["colorblind_mode"] = "off"
	if str(values.get("language", DEFAULTS["language"])) != "zh_CN":
		values["language"] = "zh_CN"
	for key in ["fullscreen", "reduce_flashes", "local_telemetry_enabled", "network_ghosts_enabled"]:
		values[key] = bool(values.get(key, DEFAULTS[key]))


func semantic_color(role: String) -> Color:
	var mode := str(values.get("colorblind_mode", "off"))
	if role == "success":
		if mode in ["deuteranopia", "protanopia"]:
			return Color("4ca8ff")
		if mode == "tritanopia":
			return Color("42d889")
		return Color("59e46f")
	if role == "danger":
		if mode in ["deuteranopia", "protanopia"]:
			return Color("ffad3d")
		if mode == "tritanopia":
			return Color("ef5cc7")
		return Color("ff544d")
	if role == "information":
		return Color("65b9ff")
	return Color.WHITE


func _apply_all() -> void:
	for key in DEFAULTS:
		_apply_value(str(key))


func _apply_value(key: String) -> void:
	match key:
		"music_volume":
			_set_bus_volume("Music", float(values[key]))
		"sfx_volume":
			_set_bus_volume("SFX", float(values[key]))
		"language":
			if has_node("/root/LocalizationService"):
				get_node("/root/LocalizationService").set_locale(str(values[key]))
		"ui_scale":
			if get_tree() and get_tree().root:
				get_tree().root.content_scale_factor = float(values[key])
		"fullscreen", "resolution":
			_apply_display()


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index >= 0:
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.0001)))
		AudioServer.set_bus_mute(index, linear <= 0.0001)


func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if bool(values.get("fullscreen", false)) else DisplayServer.WINDOW_MODE_WINDOWED)
	if not bool(values.get("fullscreen", false)):
		var parts := str(values.get("resolution", "1280x720")).split("x")
		if parts.size() == 2:
			DisplayServer.window_set_size(Vector2i(int(parts[0]), int(parts[1])))
