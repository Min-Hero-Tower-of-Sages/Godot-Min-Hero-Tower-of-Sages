extends SceneTree

## godot --headless --path . --script res://tests/tournament_team_smoke.gd
## Team codes from the Min Hero Hub website decode to the same builds, stay legal under the
## game's talent rules, and turn into level-60 Arena combatants (with the health multiplier).

const FIXTURE := "res://tests/fixtures/tournament_team_fixture.json"
const CATALOG := "res://content/imported/recovered-20260911/catalog.tres"

var failures: Array[String] = []

func _initialize() -> void:
	var catalog := load(CATALOG) as ContentCatalog
	catalog.rebuild_index()
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))

	var team := TournamentTeam.decode(String(fixture.code), catalog)
	_check(team.get("ok", false), "web code decodes: %s" % team.get("message", ""))
	_check(String(team.get("name", "")) == "Web fixture", "team name")
	for index in fixture.builds.size():
		var expected: Dictionary = fixture.builds[index]
		var build: Dictionary = team.builds[index]
		_check(String(build.minion) == String(expected.minion), "minion %d" % index)
		_check(String(build.bonus) == String(fixture.bonuses[index]), "bonus %d" % index)
		var owned := TournamentTeam.owned_minion(build, catalog, &"probe")
		_check(owned != null, "build %d is legal in the game" % index)
		if owned != null:
			var got := owned.learned_move_ids.map(func(id: StringName) -> String: return String(id))
			got.sort()
			var want: Array = expected.learned.duplicate()
			want.sort()
			_check(got == want, "build %d learns the same moves as the game's golden build" % index)

	# Round trip through the game's own encoder.
	var again := TournamentTeam.decode(TournamentTeam.encode(team.builds, catalog, "1.6.1", "Again"), catalog)
	_check(again.get("ok", false) and again.builds.size() == team.builds.size(), "encode/decode round trip")

	# Combatants: level 60, fully healed, health x3.
	var normal := TournamentTeam.combatants(String(fixture.code), [0, 1, 2, 3, 4], catalog)
	var tripled := TournamentTeam.combatants(String(fixture.code), [0, 1, 2, 3, 4], catalog, {"health_multiplier": 3})
	_check(normal.get("ok", false) and normal.combatants.size() == 5, "five combatants: %s" % normal.get("message", ""))
	if normal.get("ok", false) and tripled.get("ok", false):
		for i in 5:
			_check(int(normal.combatants[i].level) == 60, "level 60")
			_check(int(tripled.combatants[i].max_health) == int(normal.combatants[i].max_health) * 3, "health x3 on %d" % i)
			_check(int(tripled.combatants[i].health) == int(tripled.combatants[i].max_health), "starts at full health")

	# Tampering: a rank the game would not allow is refused.
	var broken: Dictionary = team.builds[0].duplicate(true)
	var learnable := TournamentTeam.learnable_moves(catalog.get_definition(broken.minion) as MinionDefinition, catalog)
	var extra := learnable[learnable.size() - 1]
	if extra not in broken.learned:
		broken.learned = broken.learned.duplicate()
		broken.learned.append(extra)
		_check(TournamentTeam.owned_minion(broken, catalog, &"bad") == null, "an 18th talent point / locked rank is refused")
	_check(not TournamentTeam.decode("MHT1-not-base64!!", catalog).get("ok", true), "garbage is refused")

	if failures.is_empty():
		print("tournament_team_smoke: all checks passed")
	else:
		for failure in failures: printerr("FAIL: ", failure)
	quit(0 if failures.is_empty() else 1)

func _check(condition: bool, label: String) -> void:
	if not condition: failures.append(label)
