class_name TournamentModeController
extends Node

## Shell glue for Tournament Mode: the title screen's "Tournaments" panel (account link,
## your current match, hidden picks) and the battle itself, relayed through Min Hero Hub
## by a TournamentRelay instead of a direct multiplayer connection.

const VIEW := preload("res://src/presentation/tournament_mode_view.gd")
const BATTLE_SCENE: PackedScene = preload("res://scenes/main.tscn")

var shell: Control
var hub: HubClient
var _view: Control
var _relay: TournamentRelay

func _ready() -> void:
	hub = HubClient.new()
	hub.name = "HubClient"
	add_child(hub)

func show_view(focus_match: int = 0) -> void:
	shell._clear_dialog()
	_view = VIEW.new()
	shell.interaction_dialog = _view
	shell._attach_interaction_dialog()
	_view.configure(self, focus_match)
	_view.closed.connect(shell._clear_dialog)
	SourceMenuTransition.enter(_view)

# --- Account link ------------------------------------------------------------------

func begin_link() -> Dictionary:
	return await hub.post_json("/device/start", {"label": "Min Hero Extended %s" % String(ProjectSettings.get_setting("application/config/version", ""))})

## "pending", "approved" (now linked) or "expired".
func poll_link(device_code: String) -> String:
	var response: Dictionary = await hub.post_json("/device/poll", {"device_code": device_code})
	if not response.ok:
		return "pending"
	var status := String(response.data.get("status", "pending"))
	if status == "approved":
		hub.token = String(response.data.token)
		hub.user = response.data.get("user", {})
		hub.save_account()
	return status

# --- Battle ------------------------------------------------------------------------

## The arena-style spec both games build from the same website data (identical engines).
static func battle_spec(hub_spec: Dictionary, catalog: ContentCatalog) -> Dictionary:
	var combatants: Array = []
	var rules := {"health_multiplier": int(hub_spec.get("health_multiplier", 1)), "mod_rules": hub_spec.get("mod_rules", [])}
	for side in [1, 2]:
		var team: Dictionary = hub_spec.teams[str(side)]
		var decoded := TournamentTeam.decode(String(team.code), catalog)
		if not decoded.ok:
			return decoded
		var built := TournamentTeam.combatants(String(team.code), range(decoded.builds.size()), catalog, rules)
		if not built.ok:
			return built
		for entry in built.combatants:
			var copy: Dictionary = (entry as Dictionary).duplicate(true)
			copy["team"] = side - 1
			copy["instance_id"] = "p%d:%s" % [side - 1, String(copy.instance_id)]
			combatants.append(copy)
	var seed := int(hub_spec.seed)
	var key := String(hub_spec.key)
	var spec := {
		"key": key,
		"kind": "pvp",
		"seed": seed,
		"setup": {"battle_id": key, "tie_first_team": seed & 1, "periodic_ignores_types": "piercing_over_time" in hub_spec.get("mod_rules", []), "combatants": combatants},
		"rules": {"id": "base:rules/multiplayer_pvp", "display_name": "Tournament battle", "party_size": 5, "configuration": {"ai_teams": [], "refill_on_activation": true}},
		"controllers": {0: 1, 1: 2},
		"names": {0: String(hub_spec.teams["1"].player), 1: String(hub_spec.teams["2"].player)},
	}
	# Same Variant types the engine and replays expect (as the arena does).
	return {"ok": true, "spec": bytes_to_var(var_to_bytes(spec))}

func start_game(match_state: Dictionary) -> Dictionary:
	if shell._room_transition_active or shell.current_battle != null:
		return {"ok": false, "message": "Another battle is open."}
	var hub_spec: Dictionary = match_state.game.spec
	var built := battle_spec(hub_spec, shell.runtime.catalog)
	if not built.ok:
		return built
	_relay = TournamentRelay.new()
	_relay.name = "TournamentRelay"
	add_child(_relay)
	_relay.configure(hub, hub_spec, int(match_state.side))
	var match_id := int(match_state.match_id)
	shell._clear_dialog(true)
	shell._room_transition_active = true
	var battle: Node = BATTLE_SCENE.instantiate()
	battle.settings_service = shell._settings
	battle.visible = false
	battle.hub_relay = _relay
	shell.current_battle = battle
	battle.audio_controller.music_owner = shell._campaign_audio
	battle.network_battle_finished.connect(_on_battle_finished.bind(battle, match_id), CONNECT_ONE_SHOT)
	shell._campaign_audio.fade_music_to(0.0, 0.5)
	await shell._fade_campaign_screen_out()
	shell._clear_game_screen()
	shell.screen_host.add_child(battle)
	battle.call("begin_network_battle", built.spec)
	battle.visible = true
	await shell._finish_campaign_screen_transition()
	return {"ok": true}

func _on_battle_finished(battle: Node, match_id: int) -> void:
	while shell._room_transition_active:
		await get_tree().process_frame
	shell._room_transition_active = true
	await shell._fade_campaign_screen_out()
	if is_instance_valid(battle):
		battle.queue_free()
	shell.current_battle = null
	if is_instance_valid(_relay):
		_relay.queue_free()
	_relay = null
	shell._campaign_audio.play_music("titleTrack", 1.0, 1.0)
	shell._build_title_screen(true)
	shell._show_save_slots()
	await shell._finish_campaign_screen_transition()
	show_view(match_id)
