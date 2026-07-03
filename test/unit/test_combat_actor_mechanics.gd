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
