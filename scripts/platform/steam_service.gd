extends RefCounted

const PROVIDER_STEAM := "steam"

var initialized := false
var available := false
var logged_on := false
var steam_id64 := ""
var display_name := ""
var last_error := ""


func init_service() -> bool:
	initialized = true
	available = false
	logged_on = false
	steam_id64 = ""
	display_name = ""
	last_error = "Steam SDK is not linked in this build."
	return false


func is_available() -> bool:
	return available and steam_id64 != ""


func is_logged_on() -> bool:
	return is_available() and logged_on


func identity() -> Dictionary:
	if not is_available():
		return {}
	return {
		"provider": PROVIDER_STEAM,
		"steam_id64": steam_id64,
		"display_name": display_name,
		"logged_on": logged_on,
	}


func request_web_api_ticket(_identity_name := "TinyWarcamp") -> Dictionary:
	return {
		"ok": false,
		"ticket": "",
		"error": "Steam SDK is not linked in this build.",
	}
