extends SceneTree

const MainScene := preload("res://scenes/main/main.tscn")


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	call_deferred("_run")


func _run() -> void:
	var main = MainScene.instantiate()
	root.add_child(main)
	for _frame in 10:
		await process_frame
	main._hide_slot_select_overlay()
	main._begin_run_from_overlay()
	for id in ["warrior", "archer", "lancer", "monk", "shield_guard", "marksman", "heavy_cavalry", "bishop", "elite_barracks", "great_monastery"]:
		var item: Dictionary = main._run_controller().make_item(id)
		item["deployed"] = false
		item["pos"] = Vector2(-1.0, -1.0)
		main._run_controller().stash.append(item)
	main._redraw_all()
	main._show_settings()
	for _frame in 10:
		await process_frame
	var output := "res://test_output/m6_settings_1280x720.png"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.get_base_dir()))
	var image := root.get_texture().get_image()
	var error := image.save_png(ProjectSettings.globalize_path(output))
	print("M6_CAPTURE=", output, " SIZE=", image.get_size(), " ERROR=", error)
	main._hide_settings()
	for _frame in 4:
		await process_frame
	var prep_output := "res://test_output/m6_prep_1280x720.png"
	var prep_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path(prep_output))
	print("M6_CAPTURE=", prep_output, " SIZE=", root.size, " ERROR=", prep_error)
	quit(0 if error == OK and prep_error == OK else 1)
