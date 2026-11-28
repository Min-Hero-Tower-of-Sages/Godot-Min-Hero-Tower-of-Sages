extends SceneTree

## godot --path . --script res://tests/tournament_mode_ui_capture.gd -- --out=C:/tmp/tournament_ui
## Screenshots of the title screen (Tournaments button) and the Tournaments panel (needs a window).

func _initialize() -> void:
	var out := "user://tournament_ui"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://scenes/application_shell.tscn")
	await create_timer(9.0).timeout
	var shell := current_scene
	shell._build_title_screen(true)
	shell._show_save_slots()
	await create_timer(1.5).timeout
	root.get_texture().get_image().save_png(out.path_join("title.png"))
	shell._tournaments.show_view(0)
	await create_timer(2.0).timeout
	root.get_texture().get_image().save_png(out.path_join("tournaments_panel.png"))
	print("saved to ", out)
	quit()
