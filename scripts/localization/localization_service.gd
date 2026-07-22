extends Node
const L10n := preload("res://scripts/localization/l10n.gd")

const DEFAULT_LOCALE := "zh_CN"
const TABLE_PATHS := {"zh_CN": "res://data/localization_zh_CN.json"}

var locale := DEFAULT_LOCALE
var strings: Dictionary = {}


func _ready() -> void:
	set_locale(DEFAULT_LOCALE)


func set_locale(value: String) -> bool:
	var requested := value if TABLE_PATHS.has(value) else DEFAULT_LOCALE
	if not L10n.set_locale(requested):
		return false
	locale = requested
	strings = L10n.strings()
	TranslationServer.set_locale("zh_CN" if requested == "zh_CN" else requested)
	return true


func text(key: String, fallback := "") -> String:
	return str(strings.get(key, fallback if fallback != "" else L10n.text(key)))


func format(key: String, values: Array, fallback := "") -> String:
	return text(key, fallback) % values


func has_key(key: String) -> bool:
	return strings.has(key)
