class_name TournamentTeam
extends RefCounted

## Tournament pools from the Min Hero Hub website (team builder / registration).
##
## Code format (same as min-hero-hub web/src/lib/talents.ts):
##   "MHT1-" + base64url(JSON {v: 1, c: catalog version, n: name, m: [[minion id, bonus, moves]]})
## `moves` lists each learned move as a 2-character base-36 index into learnable_moves(minion):
## specialization moves first, then every tree node's moves in tree/node/rank order, without repeats.
##
## Builds are level 60 with no gems, IVs or star upgrades. Legality is checked by replaying the
## purchases through CampaignProgressionService.talent_choices, so it can never disagree with the
## game's own talent screen.

const PREFIX := "MHT1-"
const LEVEL := 60
const SELECTION_PATH := "user://tournament_team.json"

## Returns {ok, name, version, builds: [{minion, bonus, learned: Array[StringName]}]} or {ok: false, message}.
static func decode(code: String, catalog: ContentCatalog) -> Dictionary:
	var raw := code.strip_edges()
	if not raw.begins_with(PREFIX):
		return _error("A team code starts with MHT1-.")
	var base64 := raw.substr(PREFIX.length()).replace("-", "+").replace("_", "/")
	while base64.length() % 4 != 0:
		base64 += "="
	var bytes := Marshalls.base64_to_raw(base64)
	var payload: Variant = JSON.parse_string(bytes.get_string_from_utf8()) if not bytes.is_empty() else null
	if not payload is Dictionary or int(payload.get("v", 0)) != 1 or not payload.get("m") is Array or (payload.m as Array).size() > 12:
		return _error("This team code is damaged or unsupported.")
	var builds: Array = []
	for entry in payload.m:
		if not entry is Array or (entry as Array).size() != 3:
			return _error("This team code is damaged or unsupported.")
		var definition := catalog.get_definition(StringName(String(entry[0]))) as MinionDefinition
		if definition == null:
			return _error("Unknown minion in the code: %s." % String(entry[0]))
		var learnable := learnable_moves(definition, catalog)
		var learned: Array[StringName] = []
		var moves := String(entry[2])
		for index in range(0, moves.length() - 1, 2):
			var position := _base36(moves.substr(index, 2))
			if position < 0 or position >= learnable.size():
				return _error("This team code is damaged.")
			if learnable[position] not in learned:
				learned.append(learnable[position])
		var bonus := String(entry[1])
		builds.append({
			"minion": definition.id,
			"bonus": StringName(bonus) if bonus in ["health", "energy", "attack", "healing", "speed"] else &"",
			"learned": learned,
		})
	return {"ok": true, "name": String(payload.get("n", "")), "version": String(payload.get("c", "")), "builds": builds}

static func encode(builds: Array, catalog: ContentCatalog, catalog_version: String, team_name: String = "") -> String:
	var entries: Array = []
	for build in builds:
		var definition := catalog.get_definition(build.minion) as MinionDefinition
		var learnable := learnable_moves(definition, catalog)
		var moves := ""
		for move_id in build.learned:
			var position := learnable.find(StringName(move_id))
			if position >= 0: moves += _to_base36(position)
		entries.append([String(build.minion), String(build.bonus), moves])
	var json := JSON.stringify({"v": 1, "c": catalog_version, "n": team_name.left(40), "m": entries})
	return PREFIX + Marshalls.utf8_to_base64(json).replace("+", "-").replace("/", "_").rstrip("=")

static func learnable_moves(definition: MinionDefinition, catalog: ContentCatalog) -> Array[StringName]:
	var list: Array[StringName] = definition.specialization_move_ids.duplicate()
	for tree_id in definition.talent_tree_ids:
		var tree := catalog.get_definition(tree_id) as TalentTreeDefinition
		if tree == null: continue
		for node in tree.nodes:
			for move_id in node.get("move_ids", []):
				if StringName(move_id) not in list: list.append(StringName(move_id))
	return list

## Level-60 owned minion whose learned moves were bought one by one through the game's own
## talent rules. Returns null when the build cannot be reached in the game.
static func owned_minion(build: Dictionary, catalog: ContentCatalog, instance_id: StringName) -> OwnedMinionState:
	var definition := catalog.get_definition(build.minion) as MinionDefinition
	if definition == null: return null
	var owned := OwnedMinionState.new()
	owned.instance_id = instance_id
	owned.definition_id = definition.id
	owned.level = LEVEL
	owned.experience = LEVEL * 1000
	owned.stat_bonus = build.get("bonus", &"")
	owned.learned_move_ids.assign(definition.initial_move_ids)
	var wanted: Array[StringName] = []
	for move_id in build.learned:
		if move_id not in definition.initial_move_ids: wanted.append(move_id)
	while true:
		var missing := wanted.filter(func(id: StringName) -> bool: return id not in owned.learned_move_ids)
		if missing.is_empty(): return owned
		var bought := false
		for choice in CampaignProgressionService.talent_choices(owned, definition, catalog, null):
			if StringName(choice.move_id) in missing:
				if CampaignProgressionService.purchase_talent_choice(owned, definition, catalog, StringName(choice.move_id), null).get("ok", false):
					bought = true
					break
		if not bought: return null
	return owned

## Arena/tournament combatants for the picked pool slots, fully healed.
## `rules` may carry health_multiplier (1, 3 or 5) and mod_rules (piercing_over_time, gem_affinity).
static func combatants(code: String, picks: Array, catalog: ContentCatalog, rules: Dictionary = {}) -> Dictionary:
	var team := decode(code, catalog)
	if not team.ok: return team
	var state := CampaignState.new()
	for mod in rules.get("mod_rules", []):
		state.active_mods[String(mod)] = true
	for pick in picks:
		var index := int(pick)
		if index < 0 or index >= team.builds.size():
			return _error("Pick minions from your pool.")
		var owned := owned_minion(team.builds[index], catalog, StringName("tt%d" % index))
		if owned == null:
			return _error("The build for %s is not legal in this version of the game." % (catalog.get_definition(team.builds[index].minion) as MinionDefinition).display_name)
		state.party.append(owned)
	var built := CampaignProgressionService.party_setup_combatants(state, catalog)
	if not built.get("ok", false): return built
	var multiplier := clampi(int(rules.get("health_multiplier", 1)), 1, 5)
	var result: Array = []
	for entry in built.combatants:
		var combatant: Dictionary = (entry as Dictionary).duplicate(true)
		combatant["max_health"] = int(combatant.max_health) * multiplier
		combatant["base_max_health"] = int(combatant.base_max_health) * multiplier
		var raw: Dictionary = combatant.get("source_raw_stats", {})
		if raw.has("health"): raw["health"] = float(raw.health) * multiplier
		combatant["source_raw_stats"] = raw
		combatant["health"] = int(combatant.max_health)
		combatant["energy"] = int(combatant.max_energy)
		result.append(combatant)
	return {"ok": true, "combatants": result, "name": team.name}

# --- The pool picked for the Arena (kept across sessions) ----------------------------

## {code, picks: [pool indices]} or {} when the Arena uses the campaign party.
static func load_selection() -> Dictionary:
	if not FileAccess.file_exists(SELECTION_PATH): return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SELECTION_PATH))
	return parsed if parsed is Dictionary and String(parsed.get("code", "")) != "" else {}

static func save_selection(code: String, picks: Array) -> void:
	var file := FileAccess.open(SELECTION_PATH, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify({"code": code, "picks": picks}))

static func clear_selection() -> void:
	if FileAccess.file_exists(SELECTION_PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(SELECTION_PATH))

static func _base36(text: String) -> int:
	var value := 0
	for character in text.to_lower():
		var digit := "0123456789abcdefghijklmnopqrstuvwxyz".find(character)
		if digit < 0: return -1
		value = value * 36 + digit
	return value

static func _to_base36(value: int) -> String:
	const DIGITS := "0123456789abcdefghijklmnopqrstuvwxyz"
	return DIGITS[int(value / 36) % 36] + DIGITS[value % 36]

static func _error(message: String) -> Dictionary:
	return {"ok": false, "message": message}
