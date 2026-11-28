extends Control

## Title screen "Tournaments": link the game to a Min Hero Hub account, see your current
## tournament match, lock your hidden picks, then play the game relayed through the website.

signal closed

const POLL_STATE_SECONDS := 2.0

var controller: Node
var _panel: Panel
var _content: Control
var _status: Label
var _match_id := 0
var _state: Dictionary = {}
var _picks: Array = []
var _busy := false
var _poll_timer: Timer
var _link_device := ""

func configure(owner_controller: Node, focus_match: int = 0) -> void:
	controller = owner_controller
	_match_id = focus_match
	_panel = MultiplayerUi.modal(self, Vector2(600.0, 500.0))
	MultiplayerUi.title(_panel, "Tournaments", Vector2(20.0, 12.0), 560.0)
	_content = Control.new()
	_content.position = Vector2(20.0, 50.0)
	_content.size = Vector2(560.0, 380.0)
	_panel.add_child(_content)
	_status = MultiplayerUi.label(_panel, "", Vector2(20.0, 432.0), Vector2(560.0, 22.0), 14, MultiplayerUi.ERROR)
	MultiplayerUi.button(_panel, "Close", Vector2(460.0, 452.0), Vector2(120.0, 36.0), func() -> void: closed.emit(), 15)
	_poll_timer = Timer.new()
	_poll_timer.wait_time = POLL_STATE_SECONDS
	_poll_timer.timeout.connect(_on_poll)
	add_child(_poll_timer)
	_refresh()

func _clear() -> void:
	for child in _content.get_children():
		child.queue_free()
	_status.text = ""

func _say(text: String, color: Color = MultiplayerUi.MUTED) -> void:
	_status.add_theme_color_override("font_color", color)
	_status.text = text

func _refresh() -> void:
	_poll_timer.stop()
	if not controller.hub.is_linked():
		_show_unlinked()
	elif _match_id > 0:
		await _load_match()
	else:
		await _show_matches()

# --- Account link ------------------------------------------------------------------

func _show_unlinked() -> void:
	_clear()
	MultiplayerUi.label(_content, "Play your Min Hero Hub tournament matches right here: no port forwarding, picks stay hidden until both players lock them, and results go to the bracket by themselves.", Vector2(0, 0), Vector2(560, 60), 15)
	MultiplayerUi.label(_content, "First link this game to your website account (log in with Discord there).", Vector2(0, 90), Vector2(560, 24), 14, MultiplayerUi.MUTED)
	MultiplayerUi.button(_content, "Link my account", Vector2(0, 128), Vector2(220, 40), _start_link, 16)

func _start_link() -> void:
	if _busy:
		return
	_busy = true
	_say("Contacting Min Hero Hub…")
	var response: Dictionary = await controller.begin_link()
	_busy = false
	if not response.ok:
		_say(String(response.message), MultiplayerUi.ERROR)
		return
	_link_device = String(response.data.device_code)
	_clear()
	MultiplayerUi.label(_content, "On the website, open the Link page and enter:", Vector2(0, 0), Vector2(560, 24), 15)
	var code := MultiplayerUi.title(_content, String(response.data.user_code), Vector2(0, 34), 560, 46)
	code.add_theme_color_override("font_color", MultiplayerUi.GOLD)
	var url := String(response.data.verify_url)
	MultiplayerUi.label(_content, url, Vector2(0, 98), Vector2(560, 22), 15, MultiplayerUi.MUTED)
	MultiplayerUi.button(_content, "Open the Link page", Vector2(0, 130), Vector2(220, 38), func() -> void: OS.shell_open(url), 15)
	_say("Waiting for you to approve on the website… (the code works for 10 minutes)")
	_poll_link()

func _poll_link() -> void:
	while is_inside_tree() and not _link_device.is_empty():
		await get_tree().create_timer(3.0).timeout
		if not is_inside_tree():
			return
		var status: String = await controller.poll_link(_link_device)
		if status == "approved":
			_link_device = ""
			_say("Linked!", MultiplayerUi.GOLD)
			_refresh()
			return
		if status == "expired":
			_link_device = ""
			_show_unlinked()
			_say("The code expired. Try again.", MultiplayerUi.ERROR)
			return

# --- Matches -----------------------------------------------------------------------

func _header() -> void:
	MultiplayerUi.label(_content, "Linked as %s" % String(controller.hub.user.get("name", "?")), Vector2(0, 0), Vector2(300, 22), 14, MultiplayerUi.MUTED)
	MultiplayerUi.button(_content, "Refresh", Vector2(320, -4), Vector2(110, 30), _refresh, 14)
	MultiplayerUi.button(_content, "Unlink", Vector2(440, -4), Vector2(120, 30), func() -> void:
		controller.hub.unlink()
		_match_id = 0
		_refresh(), 14)

func _show_matches() -> void:
	_clear()
	_header()
	_say("Loading your matches…")
	var response: Dictionary = await controller.hub.get_json("/game/me")
	if not is_inside_tree():
		return
	if not response.ok:
		_say(String(response.message), MultiplayerUi.ERROR)
		if not controller.hub.is_linked():
			_show_unlinked()
		return
	_say("")
	var matches: Array = response.data.get("matches", [])
	if matches.is_empty():
		MultiplayerUi.label(_content, "No match is waiting for you right now. Register and check in on the website; when your match is ready it appears here.", Vector2(0, 40), Vector2(560, 60), 15)
		return
	var y := 40.0
	for entry in matches:
		var label := "%s  ·  vs %s  ·  %d–%d" % [String(entry.tournament.name), String(entry.opponent.name), int(entry.wins[int(entry.side) - 1]), int(entry.wins[2 - int(entry.side)])]
		MultiplayerUi.button(_content, label, Vector2(0, y), Vector2(560, 40), func() -> void:
			_match_id = int(entry.match_id)
			_refresh(), 15)
		y += 48.0

func _load_match() -> void:
	var response: Dictionary = await controller.hub.get_json("/game/matches/%d" % _match_id)
	if not is_inside_tree():
		return
	if not response.ok:
		_match_id = 0
		await _show_matches()
		_say(String(response.message), MultiplayerUi.ERROR)
		return
	_state = response.data
	_show_match()

func _show_match() -> void:
	_clear()
	_header()
	var side := int(_state.side)
	var mine := int(_state.wins[side - 1])
	var theirs := int(_state.wins[2 - side])
	MultiplayerUi.label(_content, "%s  ·  best of %d" % [String(_state.tournament.name), int(_state.rules.best_of)], Vector2(0, 34), Vector2(560, 22), 15, MultiplayerUi.GOLD)
	MultiplayerUi.label(_content, "You %d – %d %s" % [mine, theirs, String(_state.opponent.name)], Vector2(0, 58), Vector2(560, 26), 19)
	var species := PackedStringArray()
	for id in _state.opponent.get("species", []):
		var definition := controller.shell.runtime.catalog.get_definition(StringName(id)) as MinionDefinition
		species.append(definition.display_name if definition != null else String(id))
	MultiplayerUi.label(_content, "Their pool: " + ", ".join(species), Vector2(0, 88), Vector2(560, 40), 13, MultiplayerUi.MUTED)
	MultiplayerUi.button(_content, "◀ All matches", Vector2(0, 340), Vector2(160, 34), func() -> void:
		_match_id = 0
		_refresh(), 14)
	if String(_state.match_status) != "ready" or _state.game == null:
		MultiplayerUi.label(_content, "This match is over. Check the bracket on the website.", Vector2(0, 140), Vector2(560, 24), 16)
		return
	var game: Dictionary = _state.game
	MultiplayerUi.label(_content, "Game %d" % int(game.game_no), Vector2(0, 130), Vector2(200, 24), 17, MultiplayerUi.GOLD)
	match String(game.status):
		"picking":
			if game.my_picks == null:
				_show_picker()
			else:
				MultiplayerUi.label(_content, "Picks locked. Waiting for %s to lock theirs…" % String(_state.opponent.name), Vector2(0, 160), Vector2(560, 24), 16)
				_poll_timer.start()
		"playing":
			MultiplayerUi.label(_content, "Both teams are locked. The battle is ready!", Vector2(0, 160), Vector2(560, 24), 16)
			MultiplayerUi.button(_content, "Start battle", Vector2(0, 196), Vector2(220, 42), _start_battle, 17)
		"disputed":
			MultiplayerUi.label(_content, "Both games reported different winners. The admin will settle this game on the website.", Vector2(0, 160), Vector2(560, 44), 15, MultiplayerUi.ERROR)
		_:
			_poll_timer.start()

func _show_picker() -> void:
	var team := TournamentTeam.decode(String(_state.me.team_code), controller.shell.runtime.catalog)
	if not team.ok:
		_say(String(team.message), MultiplayerUi.ERROR)
		return
	var need := int(_state.rules.team_size)
	if _picks.is_empty():
		for i in mini(need, team.builds.size()):
			_picks.append(i)
	MultiplayerUi.label(_content, "Pick %d from your pool (hidden until both players lock):" % need, Vector2(0, 160), Vector2(560, 22), 14, MultiplayerUi.MUTED)
	for index in team.builds.size():
		var definition := controller.shell.runtime.catalog.get_definition(team.builds[index].minion) as MinionDefinition
		var picked: bool = index in _picks
		var button := MultiplayerUi.button(_content, ("✓ " if picked else "") + (definition.display_name if definition != null else "?"), Vector2(float(index % 4) * 140.0, 186.0 + float(index / 4) * 42.0), Vector2(134, 36), _toggle_pick.bind(index, need), 14)
		if picked:
			button.add_theme_color_override("font_color", MultiplayerUi.GOLD)
	var lock := MultiplayerUi.button(_content, "Lock picks (%d/%d)" % [_picks.size(), need], Vector2(0, 286), Vector2(220, 40), _lock_picks, 16)
	lock.disabled = _picks.size() != need

func _toggle_pick(index: int, need: int) -> void:
	if index in _picks:
		_picks.erase(index)
	elif _picks.size() < need:
		_picks.append(index)
	_show_match()

func _lock_picks() -> void:
	if _busy:
		return
	_busy = true
	var response: Dictionary = await controller.hub.post_json("/game/matches/%d/picks" % _match_id, {"picks": _picks})
	_busy = false
	if not response.ok:
		_say(String(response.message), MultiplayerUi.ERROR)
		return
	_picks.clear()
	_state = response.data
	_show_match()

func _on_poll() -> void:
	if _busy or _match_id <= 0:
		return
	_busy = true
	var response: Dictionary = await controller.hub.get_json("/game/matches/%d" % _match_id)
	_busy = false
	if not is_inside_tree() or not response.ok:
		return
	var before := JSON.stringify(_state.get("game", {}))
	_state = response.data
	if JSON.stringify(_state.get("game", {})) != before:
		_poll_timer.stop()
		_show_match()

func _start_battle() -> void:
	_poll_timer.stop()
	var result: Dictionary = await controller.start_game(_state)
	if not result.get("ok", false) and is_inside_tree():
		_say(String(result.get("message", "The battle could not start.")), MultiplayerUi.ERROR)

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()
