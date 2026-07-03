extends GutTest
const CombatActor = preload("res://scripts/battle/combat_actor.gd")

func _make_actor() -> CombatActor:
	var actor := CombatActor.new()
	add_child_autoqfree(actor)
	actor.max_hp = 100
	actor.hp = 100
	actor.shield = 0
	actor.damage_reduction = 0.0
	return actor

func test_take_damage_basic() -> void:
	var a := _make_actor()
	a.take_damage(30)
	assert_eq(a.hp, 70)

func test_take_damage_with_shield_absorbs_first() -> void:
	var a := _make_actor()
	a.shield = 20
	a.take_damage(30)
	assert_eq(a.shield, 0)
	assert_eq(a.hp, 90)

func test_take_damage_shield_depleted_then_hp() -> void:
	var a := _make_actor()
	a.shield = 10
	a.take_damage(40)
	assert_eq(a.shield, 0)
	assert_eq(a.hp, 70)

func test_take_damage_with_damage_reduction() -> void:
	var a := _make_actor()
	a.damage_reduction = 0.4
	a.take_damage(100)
	assert_eq(a.hp, 40)

func test_take_damage_reduction_then_shield() -> void:
	var a := _make_actor()
	a.damage_reduction = 0.5
	a.shield = 20
	a.take_damage(60)
	assert_eq(a.shield, 0)
	assert_eq(a.hp, 90)

func test_apply_stun_sets_timer() -> void:
	var a := _make_actor()
	a.apply_stun(0.6)
	assert_eq(a.stun_timer, 0.6)
	assert_true(a.is_stunned())

func test_stun_ticks_down() -> void:
	var a := _make_actor()
	a.apply_stun(0.5)
	a._tick_status(0.2)
	assert_almost_eq(a.stun_timer, 0.3, 0.001)
	a._tick_status(0.4)
	assert_eq(a.stun_timer, 0.0)
	assert_false(a.is_stunned())

func test_apply_knockback_sets_velocity() -> void:
	var a := _make_actor()
	a.global_position = Vector2(100, 100)
	a.apply_knockback(Vector2(0, 50), 0.15)
	assert_eq(a._knockback_time, 0.15)
	assert_gt(a._knockback_vel.length(), 0.0)

func test_knockback_integration_moves_and_clamps() -> void:
	var a := _make_actor()
	a.global_position = Vector2(100, 100)
	a.apply_knockback(Vector2(0, 50), 0.15)
	var before := a.global_position.distance_to(Vector2(100, 100))
	a._tick_status(0.15)
	var after := a.global_position.distance_to(Vector2(100, 100))
	assert_gt(after, before)
	assert_eq(a._knockback_time, 0.0)
