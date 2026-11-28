extends SceneTree

## Exports the recovered content catalog as a versioned bundle for the
## min-hero-hub website (pedia, team builder, rules voting, tournaments).
##
##   Godot --headless --path . --script res://tools/export_web_catalog.gd -- --out=C:/tmp/web_catalog
##
## Output (default `build/web_catalog/`, ignored by Git):
##   <out>/<game version>/catalog.json   minions, moves, talent trees, types, type chart, rules
##   <out>/<game version>/golden.json    stats and talent-build validity computed by the game itself
##   <out>/<game version>/img/...        portraits, type badges and move icons (lossless WebP)
##   <out>/manifest.json                 latest bundle + content fingerprint
##
## The website ports the stat formula and talent rules to TypeScript/PHP; its
## tests must reproduce golden.json, so the ports cannot silently drift.

const RECOVERED_CATALOG_PATH := "res://content/imported/recovered-20260911/catalog.tres"
const SYMBOLS_PATH := "res://content/base/art/source_symbols/symbols.json"
const SCHEMA_VERSION := 1
const MAX_LEVEL := 60
const STAT_IDS := ["health", "energy", "attack", "healing", "speed"]
const GOLDEN_LEVELS := [1, 14, 15, 30, 45, 59, 60]
const GOLDEN_BUILDS_PER_MINION := 4

var _catalog: ContentCatalog
var _out_root := ""
var _bundle_dir := ""
var _symbols: Dictionary = {}
var _images_written := 0
var _image_failures: Array[String] = []

var _tooltip: BattleMoveTooltip
var _color_tag := RegEx.create_from_string("\\[color=(#[0-9a-fA-F]{6,8})\\](.*?)\\[/color\\]")

## _initialize (not _init) so the root window exists and the game's own
## BattleMoveTooltip can be added to the tree and asked for its text.
func _initialize() -> void:
	_tooltip = BattleMoveTooltip.new()
	root.add_child(_tooltip)
	if _tooltip.details == null:
		_tooltip._ready() # The tree is not processing yet during _initialize.
	var exit_code := _run()
	quit(exit_code)

## The in-game move card, row by row: [[text, "#rrggbb"], ...] segments per line.
func _tooltip_rows(move: MoveDefinition) -> Array:
	_tooltip.show_move(move)
	var rows: Array = []
	for line in _tooltip.details.text.split("\n"):
		var segments: Array = []
		for found in _color_tag.search_all(line):
			segments.append([found.get_string(2), found.get_string(1)])
		if segments.is_empty() and not line.strip_edges().is_empty():
			segments.append([line, "#e5e6e8"])
		if not segments.is_empty(): rows.append(segments)
	return rows

func _run() -> int:
	_out_root = ProjectSettings.globalize_path("res://build/web_catalog")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_root = arg.trim_prefix("--out=")
	_catalog = load(RECOVERED_CATALOG_PATH) as ContentCatalog
	if _catalog == null:
		push_error("Cannot load %s" % RECOVERED_CATALOG_PATH)
		return 1
	var errors := _catalog.rebuild_index()
	if not errors.is_empty():
		push_error("Catalog failed validation: %s" % ", ".join(errors))
		return 1
	var parsed_symbols: Variant = JSON.parse_string(FileAccess.get_file_as_string(SYMBOLS_PATH))
	if parsed_symbols is Dictionary:
		_symbols = parsed_symbols
	var game_version := String(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_bundle_dir = _out_root.path_join(game_version)
	DirAccess.make_dir_recursive_absolute(_bundle_dir.path_join("img/minions"))
	DirAccess.make_dir_recursive_absolute(_bundle_dir.path_join("img/types"))
	DirAccess.make_dir_recursive_absolute(_bundle_dir.path_join("img/moves"))

	var minions := _all_minions()
	var pedia_numbers := _pedia_numbers(minions)
	var catalog_data := {
		"schema": SCHEMA_VERSION,
		"game_version": game_version,
		"content_version": _catalog.content_version,
		"exported_at": Time.get_datetime_string_from_system(true) + "Z",
		"rules": _rules(),
		"types": _types(),
		"type_chart": _type_chart(),
		"minions": [],
		"talent_trees": [],
		"moves": [],
		"move_families": [],
		"stat_stage_rates": {
			"increase": LegacyCombatModifiers.INCREASE_STAGES,
			"decrease": LegacyCombatModifiers.DECREASE_STAGES,
		},
		"ui": _ui_assets(),
	}
	var tree_ids: Dictionary = {}
	var move_ids: Dictionary = {}
	var family_learners: Dictionary = {}
	var evolves_from: Dictionary = {}
	for minion: MinionDefinition in minions:
		if not minion.evolution_id.is_empty():
			evolves_from[String(minion.evolution_id)] = String(minion.id)
	for minion: MinionDefinition in minions:
		catalog_data.minions.append(_minion(minion, int(pedia_numbers.get(minion.id, 0)), String(evolves_from.get(String(minion.id), ""))))
		for move_id in _learnable_move_ids(minion):
			move_ids[move_id] = true
			var move := _catalog.get_definition(move_id) as MoveDefinition
			if move != null:
				var learners: Array = family_learners.get(String(move.family_id), [])
				if String(minion.id) not in learners: learners.append(String(minion.id))
				family_learners[String(move.family_id)] = learners
		for tree_id in minion.talent_tree_ids:
			tree_ids[tree_id] = true
	for tree_id in tree_ids:
		var tree := _catalog.get_definition(tree_id) as TalentTreeDefinition
		if tree != null: catalog_data.talent_trees.append(_talent_tree(tree))
	# Export every tier of every learnable family, so tier tables are complete.
	var families: Dictionary = {}
	for move_id in move_ids:
		var move := _catalog.get_definition(move_id) as MoveDefinition
		if move != null: families[move.family_id] = []
	for definition in _definitions_of(MoveDefinition):
		var move := definition as MoveDefinition
		if families.has(move.family_id): families[move.family_id].append(move)
	var family_ids := families.keys()
	family_ids.sort_custom(func(a, b) -> bool: return String(a) < String(b))
	for family_id in family_ids:
		var tiers: Array = families[family_id]
		tiers.sort_custom(func(a: MoveDefinition, b: MoveDefinition) -> bool: return a.tier < b.tier if a.tier != b.tier else String(a.id) < String(b.id))
		for move: MoveDefinition in tiers:
			catalog_data.moves.append(_move(move))
		var first: MoveDefinition = tiers[0]
		catalog_data.move_families.append({
			"id": String(family_id),
			"name": first.display_name,
			"type_id": String(first.type_id),
			"icon": _move_icon(first),
			"tiers": tiers.map(func(move: MoveDefinition) -> String: return String(move.id)),
			"learned_by": family_learners.get(String(family_id), []),
		})

	var catalog_json := JSON.stringify(catalog_data, "\t", false)
	var fingerprint := catalog_json.sha256_text().substr(0, 16)
	if not _write_text(_bundle_dir.path_join("catalog.json"), catalog_json): return 1
	var golden := _golden(minions)
	golden["catalog_fingerprint"] = fingerprint
	if not _write_text(_bundle_dir.path_join("golden.json"), JSON.stringify(golden, "\t", false)): return 1
	var manifest := {
		"schema": SCHEMA_VERSION,
		"latest": game_version,
		"bundles": {game_version: {"content_version": _catalog.content_version, "fingerprint": fingerprint, "path": game_version}},
	}
	if not _write_text(_out_root.path_join("manifest.json"), JSON.stringify(manifest, "\t", false)): return 1
	print("Exported %d minions, %d moves (%d families), %d talent trees, %d images to %s (fingerprint %s)" % [
		catalog_data.minions.size(), catalog_data.moves.size(), catalog_data.move_families.size(),
		catalog_data.talent_trees.size(), _images_written, _bundle_dir, fingerprint])
	if not _image_failures.is_empty():
		print("Missing art (%d): %s" % [_image_failures.size(), ", ".join(_image_failures.slice(0, 20))])
	return 0

# --- Content ------------------------------------------------------------------------

func _definitions_of(script_type: Variant) -> Array:
	var result: Array = []
	for pack in _catalog.packs:
		if pack == null: continue
		for definition in pack.definitions:
			if is_instance_of(definition, script_type): result.append(definition)
	return result

func _all_minions() -> Array:
	var minions := _definitions_of(MinionDefinition)
	minions.sort_custom(func(a: MinionDefinition, b: MinionDefinition) -> bool:
		return String(a.id) < String(b.id))
	return minions

## Mirrors CampaignMinionPediaView.configure for a vanilla save: Flash Dex IDs
## first, mod minions after #102 in MINION_FLAGS order. Numbers are only
## authoritative for base minions; mod numbers depend on which mods a save enables.
func _pedia_numbers(minions: Array) -> Dictionary:
	var ordered := minions.duplicate()
	var dex := func(definition: MinionDefinition) -> int:
		if definition.legacy_numeric_id >= 0: return definition.legacy_numeric_id
		var virtual_id := 102
		for flag in CampaignModService.MINION_FLAGS:
			if definition.id == StringName(CampaignModService.MINION_FLAGS[flag]): return virtual_id
			virtual_id += 1
		return 10000
	ordered.sort_custom(func(a: MinionDefinition, b: MinionDefinition) -> bool:
		var left: int = dex.call(a)
		var right: int = dex.call(b)
		return String(a.id) < String(b.id) if left == right else left < right)
	var numbers: Dictionary = {}
	var previous := 0
	for minion: MinionDefinition in ordered:
		previous = maxi(previous + 1, int(dex.call(minion)) + 1)
		numbers[minion.id] = previous
	return numbers

func _rules() -> Dictionary:
	return {
		"max_level": MAX_LEVEL,
		"talent_points_at_max_level": CampaignProgressionService.maximum_talent_points(MAX_LEVEL),
		"talent_points_by_level": range(1, MAX_LEVEL + 1).map(func(level: int) -> int: return maxi(0, CampaignProgressionService.maximum_talent_points(level))),
		"other_trees_unlock_after_points": 11,
		"points_per_tree_row": 3,
		"stat_ids": STAT_IDS,
		"stat_bonus_multiplier": 1.05,
		"stat_formula": {
			"base_other_stat": LegacyMinionStats.BASE_OTHER_STAT,
			"stat_divisor": LegacyMinionStats.STAT_DIVISOR,
			"base_health_divisor": LegacyMinionStats.BASE_HEALTH_DIVISOR,
			"min_health_divisor": LegacyMinionStats.MIN_HEALTH_DIVISOR,
			"energy_multiplier": LegacyMinionStats.ENERGY_MULTIPLIER,
			"notes": "stat = (base + iv) * level / divisor + 5; health divisor = 20 until level 14, then max(10, 20 - (level - 15) / 45 * 12); energy *= 1.5; the +5% bonus multiplies the chosen stat before the final integer cast.",
		},
	}

func _types() -> Array:
	var result: Array = []
	for definition in _definitions_of(TypeDefinition):
		var type := definition as TypeDefinition
		var key := String(type.id).get_file()
		var badge_path := String(_symbols.get("menus_minionType_%s" % key, _symbols.get("moveDescription_type_%s" % key, "")))
		result.append({
			"id": String(type.id),
			# The recovered data calls this type "energy"; its badge art and the game's menus say Electric.
			"name": "Electric" if type.id == &"base:type/energy" else type.display_name,
			"source_mod": String(type.source_mod),
			"legacy_numeric_id": type.legacy_numeric_id,
			"badge": _export_image(badge_path, "types/%s.webp" % key),
			"move_badge": _export_image(String(_symbols.get("moveDescription_type_%s" % key, "")), "types/move_%s.webp" % key),
		})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.legacy_numeric_id) < int(b.legacy_numeric_id) if int(a.legacy_numeric_id) != int(b.legacy_numeric_id) else String(a.id) < String(b.id))
	return result

func _type_chart() -> Dictionary:
	var chart := _catalog.get_type_chart()
	if chart == null: return {}
	var result: Dictionary = {}
	for key in chart.multipliers:
		result[String(key)] = snappedf(float(chart.multipliers[key]), 0.00000000001)
	return result

func _minion(minion: MinionDefinition, pedia_number: int, evolves_from: String) -> Dictionary:
	var presentation := _catalog.get_definition(minion.presentation_id) as MinionPresentationDefinition
	var portrait := ""
	if presentation != null:
		var sprite := String(presentation.legacy_sprite_name)
		var source := "res://content/base/art/battle/minions/%s.png" % sprite
		if not FileAccess.file_exists(source): source = "res://content/base/art/battle/%s.png" % sprite
		portrait = _export_image(source, "minions/%s.webp" % String(minion.id).replace(":", "__").replace("/", "_"))
	return {
		"id": String(minion.id),
		"name": minion.display_name,
		"description": minion.description,
		"source_mod": String(minion.source_mod),
		"pedia_number": pedia_number,
		"legacy_numeric_id": minion.legacy_numeric_id,
		"type_ids": minion.type_ids.map(func(id: StringName) -> String: return String(id)),
		"base_stats": {"health": minion.base_health, "energy": minion.base_energy, "attack": minion.base_attack, "healing": minion.base_healing, "speed": minion.base_speed},
		"growth": minion.growth,
		"experience_gain_rate": minion.experience_gain_rate,
		"gem_slots": minion.gem_slots,
		"locked_gem_slots": minion.locked_gem_slots,
		"initial_move_ids": minion.initial_move_ids.map(func(id: StringName) -> String: return String(id)),
		"specialization_move_ids": minion.specialization_move_ids.map(func(id: StringName) -> String: return String(id)),
		"talent_tree_ids": minion.talent_tree_ids.map(func(id: StringName) -> String: return String(id)),
		"evolution_id": String(minion.evolution_id),
		"evolution_level": minion.evolution_level if not minion.evolution_id.is_empty() else 0,
		"evolves_from": evolves_from,
		"portrait": portrait,
	}

func _learnable_move_ids(minion: MinionDefinition) -> Array[StringName]:
	var result: Array[StringName] = []
	result.append_array(minion.initial_move_ids)
	result.append_array(minion.specialization_move_ids)
	for tree_id in minion.talent_tree_ids:
		var tree := _catalog.get_definition(tree_id) as TalentTreeDefinition
		if tree == null: continue
		for node in tree.nodes:
			for move_id in node.get("move_ids", []): result.append(StringName(move_id))
	return result

func _talent_tree(tree: TalentTreeDefinition) -> Dictionary:
	var nodes: Array = []
	for node in tree.nodes:
		nodes.append({
			"id": String(node.get("id", "")),
			"row": int(node.get("row", 0)),
			"column": int(node.get("column", 0)),
			"move_ids": (node.get("move_ids", []) as Array).map(func(id) -> String: return String(id)),
			"prerequisite_node_ids": (node.get("prerequisite_node_ids", []) as Array).map(func(id) -> String: return String(id)),
		})
	return {"id": String(tree.id), "name": tree.display_name, "nodes": nodes}

func _move(move: MoveDefinition) -> Dictionary:
	var effects: Array = []
	for effect in move.effects:
		if effect == null: continue
		var record := {
			"kind": _enum_key(EffectDefinition.Kind, effect.kind),
			"target": _enum_key(EffectDefinition.TargetScope, effect.target_scope),
			"phase": _enum_key(EffectDefinition.Phase, effect.phase),
			"scaling": _enum_key(EffectDefinition.Scaling, effect.scaling),
			"roll": _enum_key(EffectDefinition.RollScope, effect.roll_scope),
			"removal": _enum_key(EffectDefinition.RemovalPolicy, effect.removal_policy),
			"amount": effect.amount,
			"random_bonus": effect.random_bonus,
			"chance": effect.chance_percent,
			"stat": String(effect.stat_type_id),
			"status": String(effect.status_id),
			"duration": effect.duration,
			"type_effectiveness": effect.uses_type_effectiveness,
			"can_critical": effect.can_critical,
		}
		record["text"] = _effect_text(record)
		effects.append(record)
	return {
		"id": String(move.id),
		"family_id": String(move.family_id),
		"tier": move.tier,
		"name": move.display_name,
		"description": move.description,
		"type_id": String(move.type_id),
		"available": move.available,
		"passive": move.is_passive,
		"global_passive": move.is_global_passive,
		"energy_cost": move.energy_cost,
		"cooldown": move.cooldown_turns,
		"charge": move.charge_turns,
		"exhaust": move.exhaust_turns,
		"accuracy": move.accuracy_percent,
		"target_side": _enum_key(MoveDefinition.TargetSide, move.target_side),
		"target_mode": _enum_key(MoveDefinition.TargetMode, move.target_mode),
		"target_count": move.target_count,
		"enemy_target_count": move.enemy_target_count,
		"ally_target_count": move.ally_target_count,
		"random_targets": move.random_targets,
		"only_self": move.only_self,
		"icon": _move_icon(move),
		"effects": effects,
		"tooltip": _tooltip_rows(move),
	}

func _move_icon(move: MoveDefinition) -> String:
	if move.buff_icon_name.is_empty(): return ""
	return _export_image("res://content/base/art/battle/%s.png" % String(move.buff_icon_name), "moves/%s.webp" % String(move.buff_icon_name))

func _enum_key(enum_dict: Dictionary, value: int) -> String:
	for key in enum_dict:
		if int(enum_dict[key]) == value: return String(key).to_lower()
	return str(value)

## Same wording as the Mod Workshop move card, extended to every kind.
func _effect_text(effect: Dictionary) -> String:
	var kind := String(effect.kind)
	var amount := int(effect.amount)
	var bonus := int(effect.random_bonus)
	var power := str(amount) if bonus <= 0 else "%d-%d" % [amount, amount + bonus]
	var scale_text: String = {"attack": " + Attack", "healing": " + Healing", "energy_stat_percent": " (% of Energy)", "health_stat_percent": " (% of Health)"}.get(String(effect.scaling), "")
	var who: String = {"actor": "itself", "enemy_targets": "the enemy", "ally_targets": "an ally", "both_target_groups": "everyone targeted", "allied_team": "the whole team"}.get(String(effect.target), "the target")
	var turns := int(effect.duration)
	var for_turns := " for %d turn%s" % [turns, "" if turns == 1 else "s"] if turns > 0 else ""
	var stat := String(effect.stat).get_file()
	var status := String(effect.status).get_file().replace("_", " ")
	var text := ""
	match kind:
		"damage": text = "Deals %s%s damage to %s" % [power, scale_text, who]
		"heal": text = "Heals %s for %s%s" % [who, power, scale_text]
		"energy": text = ("Gives %s %s energy" % [who, power]) if amount >= 0 else "Drains %d energy from %s" % [-amount, who]
		"stat_stage":
			# Stages are steps on LegacyCombatModifiers' fixed tables (+4 = x2.0, -4 = x0.33).
			# Max Energy applies the stage multiplier twice.
			var rate := LegacyCombatModifiers.stat_stage_rate(amount)
			if stat == "energy": rate *= rate
			var change := roundi((rate - 1.0) * 100.0)
			text = "%s %s of %s by %d stage%s (x%s, %s%d%%)%s" % [
				"Raises" if amount >= 0 else "Lowers", stat.capitalize() if not stat.is_empty() else "a stat", who,
				absi(amount), "" if absi(amount) == 1 else "s", str(snappedf(rate, 0.01)), "+" if change >= 0 else "", change, for_turns]
		"apply_status": text = "Applies %s to %s%s" % [status if not status.is_empty() else "a status", who, for_turns]
		"remove_status": text = "Removes %s from %s" % [status if not status.is_empty() else "statuses", who]
		"shield": text = "Shields %s with %s%s%s" % [who, power, scale_text, for_turns]
		"reflect": text = "%s reflects damage%s" % [who.capitalize(), for_turns]
		"revive": text = "Revives %s with %s%s" % [who, power, scale_text]
		"cooldown": text = "Changes %s's cooldowns by %d" % [who, amount]
		"periodic_damage": text = "Deals %s%s damage to %s every turn%s" % [power, scale_text, who, for_turns]
		"periodic_heal": text = "Heals %s for %s%s every turn%s" % [who, power, scale_text, for_turns]
		"armor": text = "Gives %s armor %s%s" % [who, power, for_turns]
		"self_damage": text = "Hurts itself for %s%s" % [power, scale_text]
		"health_percent_damage": text = "Removes %s%% of %s's health" % [power, who]
		"stun": text = "Stuns %s%s" % [who, for_turns]
		"freeze": text = "Freezes %s%s" % [who, for_turns]
		"clear_buffs_debuffs": text = "Clears %s's %s" % [who, {"buffs_only": "buffs", "debuffs_only": "debuffs"}.get(String(effect.removal), "buffs and debuffs")]
		"stat_percent": text = "%s %s by %d%%" % ["Boosts" if amount >= 0 else "Cuts", stat if not stat.is_empty() else "a stat", absi(amount)]
		"redirect_damage": text = "Redirects damage aimed at %s%s" % [who, for_turns]
		"critical_chance": text = "Critical chance %s%d%%%s" % ["+" if amount >= 0 else "-", absi(amount), for_turns]
		_: text = kind.capitalize()
	var chance := int(effect.chance)
	if chance < 100: text += " (%d%% chance)" % chance
	return text

# --- Images -------------------------------------------------------------------------

## Menu art and the game font, so the website can look like the game.
## Stat bars follow CampaignPartyMenuView.STAT_ART (energy = armor, healing = armorPenetration).
const UI_SYMBOLS := {
	"title_logo": "mainMenu_titleLogo",
	"sky": "battleScreenBackground_sky",
	"clouds": "battleScreenBackground_clouds",
	"island": "battleScreenBackground_island",
	"mountain": "battleScreenBackground_mountain",
	"unknown_minion": "unknownMinion",
	"minion_icon_background": "menus_minionIcon_background",
	"bar_health": "menus_statsBars_full_health",
	"bar_energy": "menus_statsBars_full_armor",
	"bar_attack": "menus_statsBars_full_attack",
	"bar_healing": "menus_statsBars_full_armorPenetration",
	"bar_speed": "menus_statsBars_full_speed",
	"medallion_fire": "menus_fireMedallion",
	"medallion_plant": "menus_plantMedallion",
	"medallion_electric": "menus_electricMedallion",
	"medallion_undead": "menus_undeadMedallion",
	"medallion_plant_wizard": "menus_plantWizardMedallion",
	"medallion_undead_wizard": "menus_undeadWizardMedallion",
	# Skill tree screen (BattleProgressionPresenter).
	"tree_background": "menus_skillTree_background",
	"tree_specialization": "menus_skillTree_specializationBackground",
	"tree_points_bubble": "menus_skillTree_pointsBubble",
	"tree_other_tree": "menus_skillTree_otherTreeIndicator",
	"panel_medium": "menus_backgroundMedium",
	"stats_background": "menus_statsBackground",
	"moves_background": "menus_movesBackground",
	"gem_slot_empty": "menus_minionInfo_emptyGemSlot",
}

func _ui_assets() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(_bundle_dir.path_join("img/ui"))
	var result: Dictionary = {}
	for key in UI_SYMBOLS:
		var path := _export_image(String(_symbols.get(UI_SYMBOLS[key], "")), "ui/%s.webp" % key)
		if not path.is_empty(): result[key] = path
	var font_source := ProjectSettings.globalize_path("res://content/base/fonts/BurbinCasual.ttf")
	if DirAccess.copy_absolute(font_source, _bundle_dir.path_join("img/ui/BurbinCasual.ttf")) == OK:
		result["font"] = "img/ui/BurbinCasual.ttf"
	return result

## Headless runs use a dummy renderer, so Texture2D.get_image() is empty.
## Read the source PNG straight from the project instead.
func _export_image(source_path: String, relative_target: String) -> String:
	if source_path.is_empty(): return ""
	var absolute := ProjectSettings.globalize_path(source_path)
	if not FileAccess.file_exists(source_path) and not FileAccess.file_exists(absolute):
		_image_failures.append(source_path.get_file())
		return ""
	var target := _bundle_dir.path_join("img").path_join(relative_target)
	if FileAccess.file_exists(target): return "img/" + relative_target
	var image := Image.load_from_file(absolute)
	if image == null or image.is_empty():
		_image_failures.append(source_path.get_file())
		return ""
	if image.save_webp(target, false) != OK:
		_image_failures.append(source_path.get_file())
		return ""
	_images_written += 1
	return "img/" + relative_target

# --- Golden vectors -----------------------------------------------------------------

func _golden(minions: Array) -> Dictionary:
	var stats: Array = []
	var builds: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261125
	for minion: MinionDefinition in minions:
		for level in GOLDEN_LEVELS:
			for bonus in [""] + STAT_IDS:
				var owned := _owned(minion, level, bonus)
				var values := CampaignProgressionService.owned_stats(owned, minion, -1, [], {}, true, {})
				var record := {"minion_id": String(minion.id), "level": level, "stat_bonus": bonus}
				for stat in STAT_IDS: record[stat] = int(values.get(stat, 0))
				stats.append(record)
		if minion.specialization_move_ids.is_empty() or minion.talent_tree_ids.is_empty():
			continue
		for build_index in GOLDEN_BUILDS_PER_MINION:
			var target_points := CampaignProgressionService.maximum_talent_points(MAX_LEVEL) if build_index % 2 == 0 else rng.randi_range(1, CampaignProgressionService.maximum_talent_points(MAX_LEVEL) - 1)
			var owned := _owned(minion, MAX_LEVEL, "")
			owned.learned_move_ids.assign(minion.initial_move_ids)
			var bought := 0
			while bought < target_points:
				var choices := CampaignProgressionService.talent_choices(owned, minion, _catalog, null)
				if choices.is_empty(): break
				var choice: Dictionary = choices[rng.randi_range(0, choices.size() - 1)]
				var result := CampaignProgressionService.purchase_talent_choice(owned, minion, _catalog, StringName(choice.move_id), null)
				if not result.get("ok", false): break
				bought += 1
			var learned: Array = owned.learned_move_ids.map(func(id: StringName) -> String: return String(id))
			builds.append({"minion_id": String(minion.id), "learned_move_ids": learned, "points": bought, "valid": true, "reason": "purchased in game order"})
			# Every invalid case below is invalid whatever the purchase order,
			# because talent availability only grows as more moves are owned.
			var still_legal := CampaignProgressionService.talent_choices(owned, minion, _catalog, null).map(func(choice: Dictionary) -> String: return String(choice.move_id))
			var unreachable := _unreachable_talent_move(minion, owned, still_legal, rng)
			if not unreachable.is_empty() and bought < CampaignProgressionService.maximum_talent_points(MAX_LEVEL):
				builds.append({"minion_id": String(minion.id), "learned_move_ids": learned + [unreachable], "points": bought + 1, "valid": false, "reason": "talent locked by row, tree or prerequisite"})
			if bought == CampaignProgressionService.maximum_talent_points(MAX_LEVEL) and not unreachable.is_empty():
				builds.append({"minion_id": String(minion.id), "learned_move_ids": learned + [unreachable], "points": bought + 1, "valid": false, "reason": "more than the level-60 talent points"})
		# Two specializations are never legal.
		var double_spec: Array = minion.initial_move_ids.map(func(id: StringName) -> String: return String(id))
		double_spec.append_array([String(minion.specialization_move_ids[0]), String(minion.specialization_move_ids[minion.specialization_move_ids.size() - 1])])
		if minion.specialization_move_ids.size() > 1:
			builds.append({"minion_id": String(minion.id), "learned_move_ids": double_spec, "points": 2, "valid": false, "reason": "two specialization moves"})
	return {"schema": SCHEMA_VERSION, "stats": stats, "talent_builds": builds}

func _owned(minion: MinionDefinition, level: int, bonus: String) -> OwnedMinionState:
	var owned := OwnedMinionState.new()
	owned.instance_id = &"golden"
	owned.definition_id = minion.id
	owned.level = level
	owned.experience = level * 1000
	owned.stat_bonus = StringName(bonus)
	return owned

func _unreachable_talent_move(minion: MinionDefinition, owned: OwnedMinionState, still_legal: Array, rng: RandomNumberGenerator) -> String:
	var candidates: Array[String] = []
	for tree_id in minion.talent_tree_ids:
		var tree := _catalog.get_definition(tree_id) as TalentTreeDefinition
		if tree == null: continue
		for node in tree.nodes:
			for move_id in node.get("move_ids", []):
				var id := String(move_id)
				if StringName(id) in owned.learned_move_ids or id in still_legal: continue
				var move := _catalog.get_definition(StringName(id)) as MoveDefinition
				if move != null and move.available: candidates.append(id)
	return candidates[rng.randi_range(0, candidates.size() - 1)] if not candidates.is_empty() else ""

func _write_text(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(text)
	file.close()
	return true
