extends SceneTree

## godot --path . --script res://tests/tournament_team_panel_capture.gd -- --out=C:/tmp/team_panel.png
## Screenshot of the Arena's tournament team panel with the website fixture code (needs a window).

const PANEL := preload("res://src/presentation/tournament_team_panel.gd")

func _initialize() -> void:
	var out := "user://tournament_team_panel.png"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	var catalog := load("res://content/imported/recovered-20260911/catalog.tres") as ContentCatalog
	catalog.rebuild_index()
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/tournament_team_fixture.json"))
	var backdrop := ColorRect.new()
	backdrop.color = Color8(52, 74, 60)
	backdrop.size = Vector2(700, 525)
	root.add_child(backdrop)
	var panel: Control = PANEL.new()
	panel.size = Vector2(700, 525)
	root.add_child(panel)
	panel.configure(catalog)
	panel._code.text = String(fixture.code)
	panel._load()
	panel._toggle(0)
	for i in 8: await process_frame
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
