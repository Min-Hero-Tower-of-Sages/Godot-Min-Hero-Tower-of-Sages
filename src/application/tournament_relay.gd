class_name TournamentRelay
extends Node

## Stands in for NetSession during a Tournament Mode battle (main.gd `hub_relay`).
## Both games run the same deterministic engine; each local command is posted to the
## Min Hero Hub with the next sequence number and the opponent's are polled. No port
## forwarding, and the website keeps the whole command log (replay, disputes).
## Peer ids are the match sides: 1 controls engine team 0, 2 controls team 1.

signal battle_command_received(battle_key: String, command: Dictionary)
signal battle_aborted(battle_key: String, reason: String)
signal battle_snapshot_received(battle_key: String, revision: int, snapshot: Dictionary)
signal game_reported(response: Dictionary)

const POLL_SECONDS := 1.0

var hub: HubClient
var game_id := 0
var battle_key := ""
var side := 1
var names: Dictionary = {}
var _last_seq := 0
var _outbox: Array[Dictionary] = []
var _sending := false
var _polling := false
var _finished := false
var _timer: Timer

func configure(client: HubClient, spec_from_hub: Dictionary, my_side: int) -> void:
	hub = client
	game_id = int(spec_from_hub.game_id)
	battle_key = String(spec_from_hub.key)
	side = my_side
	names = {1: String(spec_from_hub.teams["1"].player), 2: String(spec_from_hub.teams["2"].player)}
	_timer = Timer.new()
	_timer.wait_time = POLL_SECONDS
	_timer.timeout.connect(_poll)
	add_child(_timer)
	_timer.start()

# --- The NetSession surface main.gd uses -------------------------------------------

func is_active() -> bool:
	return true

func local_peer_id() -> int:
	return side

func player_name(peer_id: int) -> String:
	return String(names.get(peer_id, "Player %d" % peer_id))

func buffered_battle_commands(_key: String) -> Array:
	return [] # Polling starts from the first command, so nothing can be missed.

func publish_battle_spec(_spec: Dictionary) -> void:
	pass

## Lockstep never drifts with identical engines; there is no peer to ask for a snapshot.
func request_battle_snapshot(_key: String, _revision: int, _sender: int) -> void:
	pass

func send_battle_command(_key: String, command: Dictionary, pre_snapshot: Dictionary) -> void:
	var payload := command.duplicate(true)
	# Same check as NetSession, sent as text: JSON numbers above 2^53 would come back rounded
	# and make the receiver think the engines drifted. main.gd reads it with int().
	payload["check"] = str(MultiplayerWorldSync.fingerprint(pre_snapshot)) if not pre_snapshot.is_empty() else "0"
	_outbox.append(payload)
	_flush()

## Called by main.gd when the result card shows. Both games report; agreement finishes the game.
func report_battle_result(_key: String, winning_team: int, reason: String, recording: Dictionary) -> void:
	if _finished:
		return
	_finished = true
	_timer.stop()
	while not _outbox.is_empty() or _sending:
		await get_tree().create_timer(0.2).timeout
	var replay := ""
	if not recording.is_empty():
		replay = BattleReplay.encode(recording)
	var response: Dictionary = await hub.post_json("/game/games/%d/result" % game_id, {"winner_side": winning_team + 1, "reason": reason, "replay": replay})
	game_reported.emit(response)

# --- Relay -------------------------------------------------------------------------

func _flush() -> void:
	if _sending or _outbox.is_empty():
		return
	_sending = true
	while not _outbox.is_empty():
		var payload: Dictionary = _outbox[0]
		var response: Dictionary = await hub.post_json("/game/games/%d/commands" % game_id, {"seq": _last_seq + 1, "payload": payload})
		if response.ok:
			_last_seq += 1
			_outbox.pop_front()
		elif int(response.status) == 409:
			await _poll() # The opponent's command came first: catch up, then retry.
		else:
			await get_tree().create_timer(1.0).timeout # Network hiccup: retry the same command.
	_sending = false

func _poll() -> void:
	if _polling:
		return
	_polling = true
	var response: Dictionary = await hub.get_json("/game/games/%d/commands?after=%d" % [game_id, _last_seq])
	_polling = false
	if not response.ok:
		return
	for entry in response.data.get("commands", []):
		var seq := int(entry.seq)
		if seq <= _last_seq:
			continue
		_last_seq = seq
		if int(entry.side) != side:
			var command: Dictionary = entry.payload
			command["sender"] = 3 - side
			command["revision"] = int(command.get("revision", 0)) # JSON numbers arrive as floats.
			battle_command_received.emit(battle_key, command)
	var status := String(response.data.get("status", "playing"))
	if status in ["done", "disputed"] and not _finished:
		_finished = true
		_timer.stop()
		battle_aborted.emit(battle_key, "The game was settled on Min Hero Hub.")
