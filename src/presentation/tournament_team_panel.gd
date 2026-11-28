extends Control

## Arena: use a tournament pool from the Min Hero Hub website instead of the campaign party.
## Paste the team code (MHT1-…), pick the minions to bring, and every arena fight uses them
## (level 60, no gems or star upgrades) until "Use my party" is chosen.

signal closed

const MAX_PICKS := 5

var catalog: ContentCatalog
var _code: LineEdit
var _status: Label
var _list: Control
var _count: Label
var _use: Button
var _team: Dictionary = {}
var _picks: Array = []

func configure(content: ContentCatalog) -> void:
	catalog = content
	var panel := MultiplayerUi.modal(self, Vector2(520.0, 470.0))
	MultiplayerUi.title(panel, "Tournament team", Vector2(20.0, 12.0), 480.0)
	MultiplayerUi.label(panel, "Paste the team code from the Min Hero Hub team builder or your registration, then pick the minions to bring.", Vector2(20.0, 44.0), Vector2(480.0, 40.0), 13, MultiplayerUi.MUTED)
	_code = MultiplayerUi.field(panel, "Team code", "", Vector2(20.0, 86.0), 360.0)
	MultiplayerUi.button(panel, "Paste", Vector2(390.0, 106.0), Vector2(110.0, 30.0), func() -> void:
		_code.text = DisplayServer.clipboard_get().strip_edges()
		_load(), 15)
	_code.text_submitted.connect(func(_text: String) -> void: _load())
	_list = Control.new()
	_list.position = Vector2(20.0, 150.0)
	_list.size = Vector2(480.0, 220.0)
	panel.add_child(_list)
	_count = MultiplayerUi.label(panel, "", Vector2(20.0, 372.0), Vector2(480.0, 22.0), 14, MultiplayerUi.MUTED)
	_status = MultiplayerUi.label(panel, "", Vector2(20.0, 392.0), Vector2(480.0, 22.0), 14, MultiplayerUi.ERROR)
	_use = MultiplayerUi.button(panel, "Use these minions", Vector2(20.0, 420.0), Vector2(180.0, 36.0), _save, 15)
	MultiplayerUi.button(panel, "Use my party", Vector2(210.0, 420.0), Vector2(150.0, 36.0), func() -> void:
		TournamentTeam.clear_selection()
		closed.emit(), 15)
	MultiplayerUi.button(panel, "Back", Vector2(370.0, 420.0), Vector2(130.0, 36.0), func() -> void: closed.emit(), 15)
	var current := TournamentTeam.load_selection()
	if not current.is_empty():
		_code.text = String(current.code)
		_load()
		_picks = current.get("picks", []).duplicate()
		_refresh()
	else:
		_refresh()

func _load() -> void:
	_team = TournamentTeam.decode(_code.text, catalog)
	_picks.clear()
	if not _team.get("ok", false):
		_status.text = String(_team.get("message", "Invalid code."))
		_team = {}
	else:
		_status.text = ""
		for index in mini(MAX_PICKS, _team.builds.size()):
			_picks.append(index)
	_refresh()

func _refresh() -> void:
	for child in _list.get_children():
		child.queue_free()
	var builds: Array = _team.get("builds", [])
	for index in builds.size():
		var definition := catalog.get_definition(builds[index].minion) as MinionDefinition
		var picked := index in _picks
		var text := "%s%s" % ["✓ " if picked else "", definition.display_name if definition != null else String(builds[index].minion)]
		var at := Vector2(float(index % 3) * 162.0, float(index / 3) * 44.0)
		var button := MultiplayerUi.button(_list, text, at, Vector2(154.0, 38.0), _toggle.bind(index), 15)
		if picked:
			button.add_theme_color_override("font_color", MultiplayerUi.GOLD)
	var name := String(_team.get("name", ""))
	_count.text = "" if builds.is_empty() else "%s%d of %d picked (pick up to %d)" % [(name + ": ") if name != "" else "", _picks.size(), builds.size(), MAX_PICKS]
	_use.disabled = _picks.is_empty()

func _toggle(index: int) -> void:
	if index in _picks:
		_picks.erase(index)
	elif _picks.size() < MAX_PICKS:
		_picks.append(index)
	_refresh()

func _save() -> void:
	var built := TournamentTeam.combatants(_code.text, _picks, catalog)
	if not built.get("ok", false):
		_status.text = String(built.get("message", "This team cannot be used."))
		return
	TournamentTeam.save_selection(_code.text.strip_edges(), _picks)
	closed.emit()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()
