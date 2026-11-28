class_name HubClient
extends Node

## HTTPS client for the Min Hero Hub website (tournaments). The account link is a
## revocable token from the website's /link page; it is sent as X-Hub-Token (shared
## hosts often strip Authorization headers). user://hub_account.json may set
## "base_url" to test against a local server (e.g. http://127.0.0.1:8081).

const DEFAULT_BASE_URL := "https://min-hero.angelfirela.dev"
const ACCOUNT_PATH := "user://hub_account.json"

var base_url := DEFAULT_BASE_URL
var token := ""
var user: Dictionary = {}
var account_path := ACCOUNT_PATH

func _ready() -> void:
	# Testing with two accounts on one PC: launch a second instance with
	#   -- --hub-profile=b
	# so it keeps its own link (user://hub_account_b.json) instead of sharing the first one's.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hub-profile="):
			var profile := arg.trim_prefix("--hub-profile=").validate_filename()
			if not profile.is_empty():
				account_path = "user://hub_account_%s.json" % profile
	load_account()

func load_account() -> void:
	if not FileAccess.file_exists(account_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(account_path))
	if parsed is Dictionary:
		base_url = String(parsed.get("base_url", DEFAULT_BASE_URL)).trim_suffix("/")
		token = String(parsed.get("token", ""))
		user = parsed.get("user", {}) if parsed.get("user") is Dictionary else {}

func save_account() -> void:
	var file := FileAccess.open(account_path, FileAccess.WRITE)
	if file == null:
		return
	var data := {"token": token, "user": user}
	if base_url != DEFAULT_BASE_URL:
		data["base_url"] = base_url
	file.store_string(JSON.stringify(data))

func is_linked() -> bool:
	return not token.is_empty()

func unlink() -> void:
	token = ""
	user = {}
	save_account()

## {ok, status, data} or {ok: false, status, message}. Never throws.
func call_api(method: int, path: String, body: Variant = null) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	var headers := PackedStringArray(["Accept: application/json", "User-Agent: MinHeroExtended/%s" % String(ProjectSettings.get_setting("application/config/version", "dev"))])
	var payload := ""
	if body != null:
		headers.append("Content-Type: application/json")
		payload = JSON.stringify(body)
	if not token.is_empty():
		headers.append("X-Hub-Token: " + token)
	var error := http.request(base_url + "/api" + path, headers, method, payload)
	if error != OK:
		http.queue_free()
		return {"ok": false, "status": 0, "message": "Could not reach Min Hero Hub."}
	var response: Array = await http.request_completed
	http.queue_free()
	var status := int(response[1])
	var text := (response[3] as PackedByteArray).get_string_from_utf8()
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else {}
	if int(response[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "status": 0, "message": "Could not reach Min Hero Hub (check your connection)."}
	if status >= 400 or not data is Dictionary:
		var message := "Min Hero Hub error %d." % status
		if data is Dictionary and data.get("error") is Dictionary:
			message = String(data.error.get("message", message))
		if status == 401 and not token.is_empty():
			unlink() # The link was revoked on the website.
		return {"ok": false, "status": status, "message": message, "data": data if data is Dictionary else {}}
	return {"ok": true, "status": status, "data": data}

func get_json(path: String) -> Dictionary:
	return await call_api(HTTPClient.METHOD_GET, path)

func post_json(path: String, body: Variant = {}) -> Dictionary:
	return await call_api(HTTPClient.METHOD_POST, path, body)
