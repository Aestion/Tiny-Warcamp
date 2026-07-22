extends SceneTree

const MainScene := preload("res://scenes/main/main.tscn")
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(1440, 900)]


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	print("FORMAL_CAPTURE_STAGE=setup")
	var settings = root.get_node_or_null("SettingsService")
	if settings:
		settings.set_value("fullscreen", false, false)
		settings.set_value("ui_scale", 1.0, false)
	var main = MainScene.instantiate()
	root.add_child(main)
	await _frames(6)
	main._hide_slot_select_overlay()
	main._begin_run_from_overlay()
	for id in ["warrior", "archer", "lancer", "monk", "shield_guard", "marksman", "heavy_cavalry", "bishop", "elite_barracks", "great_monastery"]:
		var item: Dictionary = main._run_controller().make_item(id)
		item["deployed"] = false
		item["pos"] = Vector2(-1.0, -1.0)
		main._run_controller().stash.append(item)
	main._redraw_all()
	print("FORMAL_CAPTURE_STAGE=ready")
	var resolutions := RESOLUTIONS
	var requested := OS.get_environment("TINY_CAPTURE_RESOLUTION")
	if not requested.is_empty():
		var parts := requested.split("x")
		if parts.size() != 2:
			push_error("Invalid TINY_CAPTURE_RESOLUTION=%s" % requested)
			quit(2)
			return
		resolutions = [Vector2i(int(parts[0]), int(parts[1]))]
	elif DisplayServer.get_name() == "headless":
		push_error("Headless capture requires one startup --resolution and matching TINY_CAPTURE_RESOLUTION")
		quit(2)
		return
	for resolution in resolutions:
		# Godot 4.6's headless backend cannot resize a live root viewport. Headless
		# automation starts one process per resolution via --resolution; a real
		# window can still iterate all sizes in one process.
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_size(resolution)
		await _frames(8)
		var image := root.get_texture().get_image()
		var label := "%dx%d" % [resolution.x, resolution.y]
		var output := "res://test_output/formal_prep_%s.png" % label
		var error := image.save_png(ProjectSettings.globalize_path(output))
		print("FORMAL_CAPTURE=", output, " ACTUAL=", image.get_size(), " ERROR=", error)
	quit(0)


func _frames(count: int) -> void:
	for _frame in count:
		await process_frame
