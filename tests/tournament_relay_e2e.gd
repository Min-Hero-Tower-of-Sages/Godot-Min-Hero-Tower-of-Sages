extends SceneTree

## End-to-end Tournament Mode check against a running Min Hero Hub API (local dev server):
##   godot --headless --path . --script res://tests/tournament_relay_e2e.gd -- --setup=C:/tmp/e2e.json
## The setup file holds {base_url, token_a, token_b, match_id} for two linked players.
## Two independent engines play a full battle; every command travels through the website
## relay (TournamentRelay), the state check is verified on every turn, and both games
## report the winner so the website settles the match.

var _queues := {1: [], 2: []}
var failures: Array[String] = []

func _initialize() -> void:
	var setup_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--setup="): setup_path = arg.trim_prefix("--setup=")
	var setup: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(setup_path))
	var catalog := load("res://content/imported/recovered-20260911/catalog.tres") as ContentCatalog
	catalog.rebuild_index()
	BattleReplay.ensure_packs(catalog)

	var hubs := {}
	for side in [1, 2]:
		var hub := HubClient.new()
		root.add_child(hub)
		hub.base_url = String(setup.base_url)
		hub.token = String(setup["token_a" if side == 1 else "token_b"])
		hubs[side] = hub
	await process_frame # Nodes enter the tree on the first frame; HTTPRequest needs that.
	var match_id := int(setup.match_id)

	# Hidden picks, then the spec each game receives.
	var states := {}
	for side in [1, 2]:
		var first: Dictionary = await hubs[side].get_json("/game/matches/%d" % match_id)
		_check(first.ok, "state for side %d: %s" % [side, first.get("message", "")])
		var locked: Dictionary = await hubs[side].post_json("/game/matches/%d/picks" % match_id, {"picks": [0, 1, 2, 3, 4]})
		_check(locked.ok, "lock picks side %d: %s" % [side, locked.get("message", "")])
	for side in [1, 2]:
		states[side] = (await hubs[side].get_json("/game/matches/%d" % match_id)).data
	_check(states[1].game.spec != null and states[2].game.spec != null, "both games got the spec")

	var specs := {}
	var engines := {}
	var relays := {}
	for side in [1, 2]:
		var built: Dictionary = TournamentModeController.battle_spec(states[side].game.spec, catalog)
		_check(built.ok, "spec builds on side %d: %s" % [side, built.get("message", "")])
		specs[side] = built.spec
		var controller := BattleController.new()
		var response := controller.start((built.spec.setup as Dictionary).duplicate(true), catalog, BattleReplay.make_rules(built.spec.rules), BattleRng.new(int(built.spec.seed)))
		_check(response.accepted, "engine %d starts: %s" % [side, response.message])
		engines[side] = controller
		var relay := TournamentRelay.new()
		root.add_child(relay)
		relay.configure(hubs[side], states[side].game.spec, side)
		relay._timer.wait_time = 0.2
		relay.battle_command_received.connect(func(_key: String, command: Dictionary) -> void: _queues[side].append(command))
		relays[side] = relay
	_check(var_to_bytes(specs[1]) == var_to_bytes(specs[2]), "both games build the identical battle")
	_check(MultiplayerWorldSync.fingerprint(engines[1].engine.snapshot()) == MultiplayerWorldSync.fingerprint(engines[2].engine.snapshot()), "identical start state")

	var commands := 0
	var checks := 0
	var deadline := Time.get_ticks_msec() + 240000
	while (engines[1].engine.get_result().is_empty() or engines[2].engine.get_result().is_empty()) and Time.get_ticks_msec() < deadline and failures.is_empty():
		var progressed := false
		for side in [1, 2]:
			var controller: BattleController = engines[side]
			var decision := controller.engine.get_decision()
			if decision.is_empty():
				continue
			if int(decision.team) == side - 1:
				var pre := controller.engine.snapshot()
				var command := _choose(controller, decision)
				var response := controller.submit(command)
				if not response.accepted:
					failures.append("local command refused at revision %d: %s" % [int(decision.revision), response.message])
					break
				relays[side].send_battle_command(relays[side].battle_key, {"revision": command.expected_revision, "actor": String(command.actor_id), "kind": "move", "move": String(command.move_id), "targets": command.target_ids.map(func(id: StringName) -> String: return String(id))}, pre)
				commands += 1
				progressed = true
			else:
				for index in _queues[side].size():
					var queued: Dictionary = _queues[side][index]
					if int(queued.revision) != int(decision.revision):
						continue
					_queues[side].remove_at(index)
					var expected := int(queued.get("check", 0))
					if expected != 0:
						checks += 1
						if MultiplayerWorldSync.fingerprint(controller.engine.snapshot()) != expected:
							failures.append("state drift on side %d at revision %d" % [side, int(decision.revision)])
					var targets: Array[StringName] = []
					for target in queued.get("targets", []): targets.append(StringName(target))
					var applied := controller.submit(BattleCommand.new(StringName(queued.actor), BattleCommand.Kind.USE_MOVE, StringName(queued.move), targets, int(queued.revision)))
					if not applied.accepted:
						failures.append("relayed command refused on side %d: %s" % [side, applied.message])
					progressed = true
					break
		if not progressed:
			await create_timer(0.05).timeout
	var result_a = engines[1].engine.get_result()
	var result_b = engines[2].engine.get_result()
	_check(not result_a.is_empty() and not result_b.is_empty(), "both battles finished (commands relayed: %d)" % commands)
	if not result_a.is_empty() and not result_b.is_empty():
		_check(int(result_a.winning_team) == int(result_b.winning_team), "both games agree on the winner")
		_check(MultiplayerWorldSync.fingerprint(engines[1].engine.snapshot()) == MultiplayerWorldSync.fingerprint(engines[2].engine.snapshot()), "identical final state")
		for side in [1, 2]:
			relays[side].report_battle_result(relays[side].battle_key, int(result_a.winning_team), String(result_a.reason), {})
		var reported: Dictionary = await relays[2].game_reported
		_check(reported.get("ok", false), "result reported: %s" % reported.get("message", ""))
		await create_timer(1.0).timeout
		var final: Dictionary = await hubs[1].get_json("/game/matches/%d" % match_id)
		_check(final.ok and String(final.data.match_status) == "done", "website settled the match (status %s)" % String(final.data.get("match_status", "?")))
		print("winner: side %d · %d commands relayed · %d state checks verified" % [int(result_a.winning_team) + 1, commands, checks])
	if failures.is_empty():
		print("tournament_relay_e2e: all checks passed")
	else:
		for failure in failures: printerr("FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)

## A simple deterministic player: the first legal move, aimed at its first legal targets.
func _choose(controller: BattleController, decision: Dictionary) -> BattleCommand:
	for legal in decision.legal_moves:
		var move := controller.engine._content.get_definition(StringName(legal.move_id)) as MoveDefinition
		var count := maxi(1, move.target_count if move != null else 1)
		var targets: Array[StringName] = []
		for target in (legal.target_ids as Array).slice(0, count): targets.append(StringName(target))
		return BattleCommand.new(StringName(decision.actor_id), BattleCommand.Kind.USE_MOVE, StringName(legal.move_id), targets, int(decision.revision))
	return BattleCommand.new(StringName(decision.actor_id), BattleCommand.Kind.FORFEIT, &"", [], int(decision.revision))

func _check(condition: bool, label: String) -> void:
	if not condition: failures.append(label)
