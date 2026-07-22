extends SceneTree

const MainScene := preload("res://scenes/main/main.tscn")


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	call_deferred("_run")


func _run() -> void:
	var main = MainScene.instantiate()
	root.add_child(main)
	await _frames(8)
	var output_dir := "res://test_output/frontend"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir))
	var start_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/start_menu.png" % output_dir))
	main._on_start_game_requested()
	await _frames(8)
	var home_error := root.get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/home_hub.png" % output_dir))
	print("FRONTEND_CAPTURE start=%s home=%s" % [start_error, home_error])
	quit(0 if start_error == OK and home_error == OK else 1)


func _frames(count: int) -> void:
	for _index in count:
		await process_frame
