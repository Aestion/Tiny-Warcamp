class_name GhostApiClient
extends Node

const API_VERSION := "v1"

var base_url := ""
var request_timeout := 5.0
var access_token := ""


func configure(url: String, timeout_seconds := 5.0, token := "") -> void:
	base_url = url.trim_suffix("/")
	request_timeout = clampf(timeout_seconds, 1.0, 15.0)
	access_token = str(token).strip_edges()


func is_configured() -> bool:
	return base_url.begins_with("https://") or base_url.begins_with("http://127.0.0.1") or base_url.begins_with("http://localhost")


func post_snapshot(snapshot: Dictionary, callback: Callable) -> void:
	_request_json(HTTPClient.METHOD_POST, "/v1/snapshots", snapshot, callback)


func request_match(criteria: Dictionary, callback: Callable) -> void:
	_request_json(HTTPClient.METHOD_POST, "/v1/ghost-match", criteria, callback)


func get_ruleset(ruleset_id: String, callback: Callable) -> void:
	_request_json(HTTPClient.METHOD_GET, "/v1/rulesets/%s" % ruleset_id.uri_encode(), {}, callback)


func post_battle_result(result: Dictionary, callback: Callable) -> void:
	_request_json(HTTPClient.METHOD_POST, "/v1/battle-results", result, callback)


func _request_json(method: HTTPClient.Method, path: String, payload: Dictionary, callback: Callable) -> void:
	if not is_configured():
		callback.call({"ok": false, "error": "offline", "status": 0})
		return
	var request := HTTPRequest.new()
	request.timeout = request_timeout
	add_child(request)
	request.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray):
		var response := decode_response(result, response_code, body)
		request.queue_free()
		callback.call(response)
	)
	var body := "" if method == HTTPClient.METHOD_GET else JSON.stringify(payload)
	var headers := ["Content-Type: application/json", "Accept: application/json", "X-Tiny-API: %s" % API_VERSION]
	if access_token != "":
		headers.append("Authorization: Bearer %s" % access_token)
	var error := request.request(base_url + path, headers, method, body)
	if error != OK:
		request.queue_free()
		callback.call({"ok": false, "error": "request_start_failed", "status": 0})


static func decode_response(result: int, response_code: int, body: PackedByteArray) -> Dictionary:
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "transport_%d" % result, "status": response_code}
	var parser := JSON.new()
	if parser.parse(body.get_string_from_utf8()) != OK:
		return {"ok": false, "error": "invalid_json", "status": response_code}
	var parsed = parser.data
	if response_code < 200 or response_code >= 300:
		return {"ok": false, "error": str(parsed.get("error", "http_%d" % response_code)) if typeof(parsed) == TYPE_DICTIONARY else "http_%d" % response_code, "status": response_code}
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "invalid_json", "status": response_code}
	return {"ok": true, "status": response_code, "data": parsed}
