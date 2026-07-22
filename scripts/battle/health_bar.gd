class_name HealthBar
extends Node2D

@export var size := Vector2(34, 5)
@export var y_offset := -28.0
@export var fill_color := Color(0.2, 0.9, 0.35, 1.0)

var ratio := 1.0

func set_ratio(value: float) -> void:
	ratio = clampf(value, 0.0, 1.0)
	queue_redraw()

func set_team(team: int) -> void:
	if has_node("/root/SettingsService"):
		fill_color = get_node("/root/SettingsService").semantic_color("information" if team == 0 else "danger")
	else:
		fill_color = Color(0.25, 0.78, 0.82, 1.0) if team == 0 else Color(0.92, 0.32, 0.3, 1.0)
	queue_redraw()

func _draw() -> void:
	var origin := Vector2(-size.x * 0.5, y_offset)
	draw_rect(Rect2(origin, size), Color(0.08, 0.08, 0.08, 0.95))
	draw_rect(Rect2(origin + Vector2.ONE, Vector2((size.x - 2.0) * ratio, size.y - 2.0)), fill_color)
