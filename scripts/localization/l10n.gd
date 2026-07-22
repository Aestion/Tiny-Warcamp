class_name L10n
extends RefCounted

const DEFAULT_LOCALE := "zh_CN"
const TABLE_PATHS := {"zh_CN": "res://data/localization_zh_CN.json"}
const MARKER_PREFIX := "@loc:"

static var _locale := DEFAULT_LOCALE
static var _strings: Dictionary = {}
static var _loaded := false


static func set_locale(value: String) -> bool:
	var requested := value if TABLE_PATHS.has(value) else DEFAULT_LOCALE
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(str(TABLE_PATHS[requested])))
	if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("strings", {})) != TYPE_DICTIONARY:
		push_error("Invalid localization table for %s" % requested)
		return false
	_locale = requested
	_strings = parsed["strings"].duplicate(true)
	_loaded = true
	return true


static func locale() -> String:
	_ensure_loaded()
	return _locale


static func text(key: String) -> String:
	_ensure_loaded()
	return str(_strings.get(key, key))


static func format(key: String, values: Array) -> String:
	return text(key) % values


static func has_key(key: String) -> bool:
	_ensure_loaded()
	return _strings.has(key)


static func strings() -> Dictionary:
	_ensure_loaded()
	return _strings.duplicate(true)


static func resolve_tree(value):
	match typeof(value):
		TYPE_STRING:
			var string_value := str(value)
			if string_value.begins_with(MARKER_PREFIX):
				return text(string_value.trim_prefix(MARKER_PREFIX))
			return string_value
		TYPE_ARRAY:
			var result: Array = []
			for item in value:
				result.append(resolve_tree(item))
			return result
		TYPE_DICTIONARY:
			var result := {}
			for key in value:
				result[key] = resolve_tree(value[key])
			return result
		_:
			return value


static func _ensure_loaded() -> void:
	if not _loaded:
		set_locale(DEFAULT_LOCALE)
