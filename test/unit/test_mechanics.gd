extends GutTest
const Mechanics = preload("res://scripts/battle/mechanics.gd")
const FakeActor = preload("res://test/helpers/fake_actor.gd")

func _make(pos: Vector2, team := 1, hp := 100) -> FakeActor:
	var a := FakeActor.new()
	a.global_position = pos
	a.team = team
	a.hp = hp
	a.max_hp = hp
	return a

func test_splash_damages_targets_in_radius() -> void:
	var center := Vector2(100, 100)
	var in1 := _make(Vector2(130, 100))
	var in2 := _make(Vector2(100, 140))
	var out := _make(Vector2(200, 100))
	var exclude := _make(Vector2(100, 100), 0)
	Mechanics.apply_splash([in1, in2, out, exclude], center, 50, 12, exclude)
	assert_eq(in1.damage_taken, 12)
	assert_eq(in2.damage_taken, 12)
	assert_eq(out.damage_taken, 0)
	assert_eq(exclude.damage_taken, 0)

func test_splash_ignores_dead_targets() -> void:
	var center := Vector2(0, 0)
	var dead := _make(Vector2(10, 0))
	dead.is_dead = true
	Mechanics.apply_splash([dead], center, 50, 10, null)
	assert_eq(dead.damage_taken, 0)

func test_pawn_ii_has_splash_mechanic() -> void:
	var def := GameDB.def_for("pawn_ii")
	assert_true(def.has("mechanics"))
	var m: Dictionary = def["mechanics"]
	assert_true(m.has("on_death"))
	assert_eq(str(m["on_death"]["type"]), "splash")

func test_apply_shield_capped() -> void:
	var a := _make(Vector2.ZERO, 0, 100)
	Mechanics.apply_shield(a, 50)
	assert_eq(a.shield, 30)

func test_monk_ii_has_heal_shield_mechanic() -> void:
	var m: Dictionary = GameDB.def_for("monk_ii")["mechanics"]
	assert_true(m.has("heal_shield"))
	assert_eq(int(m["heal_shield"]["amount"]), 8)

func test_archer_ii_has_attack_boost() -> void:
	var m: Dictionary = GameDB.def_for("archer_ii")["mechanics"]
	assert_eq(int(m["attack_boost"]["period"]), 4)
	assert_eq(float(m["attack_boost"]["mult"]), 2.0)

func test_attack_boost_logic() -> void:
	var count := 0
	var period := 4
	var mult := 2.0
	var base := 10
	var results := []
	for i in range(6):
		count += 1
		var boosted := (count % period == 0)
		results.append(int(round(base * (mult if boosted else 1.0))))
	assert_eq(results, [10, 10, 10, 20, 10, 10])

func test_low_hp_reduction_below_threshold() -> void:
	assert_eq(Mechanics.compute_low_hp_reduction(0.3, 0.4, 0.4), 0.4)

func test_low_hp_reduction_at_threshold() -> void:
	assert_eq(Mechanics.compute_low_hp_reduction(0.4, 0.4, 0.4), 0.0)

func test_low_hp_reduction_above_threshold() -> void:
	assert_eq(Mechanics.compute_low_hp_reduction(0.8, 0.4, 0.4), 0.0)

func test_warrior_ii_has_low_hp_defense() -> void:
	var m: Dictionary = GameDB.def_for("warrior_ii")["mechanics"]
	assert_eq(float(m["low_hp_defense"]["threshold"]), 0.3)
	assert_eq(float(m["low_hp_defense"]["reduction"]), 0.1)

func test_lancer_ii_has_charge_mechanic() -> void:
	var m: Dictionary = GameDB.def_for("lancer_ii")["mechanics"]
	assert_eq(float(m["charge"]["dash"]), 60.0)
	assert_eq(float(m["charge"]["stun"]), 0.5)

func test_dash_self_sets_velocity() -> void:
	var a := _make(Vector2.ZERO, 0, 100)
	a._charged = false
	Mechanics.dash_self(a, Vector2(1, 0), 60.0, 0.12)
	assert_gt(a._knockback_vel.length(), 0.0)
	assert_eq(a._knockback_time, 0.12)

func test_find_taunt_target_returns_nearest_taunter() -> void:
	var actor_pos := Vector2(100, 100)
	var near := _make(Vector2(140, 100), 0, 100)
	near.mechanics = {"taunt": {"radius": 120.0}}
	var far := _make(Vector2(300, 100), 0, 100)
	far.mechanics = {"taunt": {"radius": 120.0}}
	var non_taunt := _make(Vector2(120, 100), 0, 100)
	var t = Mechanics.find_taunt_target([near, far, non_taunt], actor_pos)
	assert_not_null(t)
	assert_eq(t, near)

func test_find_taunt_target_none_in_range() -> void:
	var far := _make(Vector2(500, 0), 0, 100)
	far.mechanics = {"taunt": {"radius": 120.0}}
	var t = Mechanics.find_taunt_target([far], Vector2.ZERO)
	assert_null(t)

func test_shield_guard_has_taunt_mechanic() -> void:
	var m: Dictionary = GameDB.def_for("shield_guard")["mechanics"]
	assert_true(m.has("taunt"))
	assert_eq(int(GameDB.def_for("shield_guard")["armor"]), 18)

func test_sword_guard_no_longer_uses_on_kill_reset() -> void:
	var m: Dictionary = GameDB.def_for("sword_guard")["mechanics"]
	assert_false(m.has("on_kill_reset_cooldown"))
	assert_true(m.has("wound"))

func test_pierce_targets_on_line() -> void:
	var from := Vector2(0, 0)
	var to := Vector2(200, 0)
	var on1 := _make(Vector2(50, 0), 1, 100)
	var on2 := _make(Vector2(150, 5), 1, 100)
	var off := _make(Vector2(100, 30), 1, 100)
	var dead := _make(Vector2(80, 0), 1, 100)
	dead.is_dead = true
	var hits = Mechanics.pierce_targets([on1, on2, off, dead], from, to, 24.0)
	assert_eq(hits.size(), 2)
	assert_eq(hits[0], on1)
	assert_eq(hits[1], on2)

func test_marksman_has_pierce_mechanic() -> void:
	var m: Dictionary = GameDB.def_for("marksman")["mechanics"]
	assert_eq(float(m["pierce"]["width"]), 24.0)

func test_heavy_cavalry_has_knockback_mechanic() -> void:
	var m: Dictionary = GameDB.def_for("heavy_cavalry")["mechanics"]
	assert_eq(float(m["knockback"]["dist"]), 50.0)
	assert_eq(float(m["knockback"]["stun"]), 0.4)

func test_heal_allies_in_range_heals_all_below_max() -> void:
	var center := Vector2(0, 0)
	var a1 := _make(Vector2(30, 0), 0, 100)
	a1.hp = 50
	var a2 := _make(Vector2(40, 0), 0, 100)
	a2.hp = 80
	var a3 := _make(Vector2(200, 0), 0, 100)
	a3.hp = 50
	var full := _make(Vector2(20, 0), 0, 100)
	full.hp = 100
	Mechanics.heal_allies_in_range([a1, a2, a3, full], center, 50.0, 10)
	assert_eq(a1.hp, 60)
	assert_eq(a2.hp, 90)
	assert_eq(a3.hp, 50)
	assert_eq(full.hp, 100)

func test_bishop_has_group_heal_mechanic() -> void:
	var m: Dictionary = GameDB.def_for("bishop")["mechanics"]
	assert_true(m.has("group_heal"))
	assert_true(m.has("heal_shield"))

func test_select_multishot_targets_picks_nearest_n() -> void:
	var from := Vector2(0, 0)
	var near := _make(Vector2(50, 0), 1, 100)
	var mid := _make(Vector2(100, 0), 1, 100)
	var far := _make(Vector2(150, 0), 1, 100)
	var out := _make(Vector2(300, 0), 1, 100)
	var dead := _make(Vector2(60, 0), 1, 100)
	dead.is_dead = true
	var picks = Mechanics.select_multishot_targets([near, mid, far, out, dead], from, 200.0, 2)
	assert_eq(picks.size(), 2)
	assert_eq(picks[0], near)
	assert_eq(picks[1], mid)

func test_arrow_tower_has_multishot_mechanic() -> void:
	var m: Dictionary = GameDB.def_for("arrow_tower")["mechanics"]
	assert_eq(int(m["multishot"]["targets"]), 2)

func test_great_monastery_has_group_heal_mechanic() -> void:
	var m: Dictionary = GameDB.def_for("great_monastery")["mechanics"]
	assert_true(m.has("group_heal"))


func test_apply_slow_sets_factor() -> void:
	var a := _make(Vector2.ZERO)
	Mechanics.apply_slow(a, 1.5, 0.5)
	assert_eq(a.slow_factor(), 0.5)


func test_apply_slow_strongest_factor_wins() -> void:
	var a := _make(Vector2.ZERO)
	Mechanics.apply_slow(a, 1.5, 0.5)
	Mechanics.apply_slow(a, 1.0, 0.3)  # stronger (lower) factor
	assert_eq(a.slow_factor(), 0.3)
	Mechanics.apply_slow(a, 1.0, 0.7)  # weaker factor -- must not override
	assert_eq(a.slow_factor(), 0.3)


func test_apply_slow_refreshes_duration() -> void:
	var a := _make(Vector2.ZERO)
	Mechanics.apply_slow(a, 1.0, 0.5)
	Mechanics.apply_slow(a, 2.0, 0.5)
	assert_eq(a._slow_timer, 2.0)  # max duration wins


func test_slow_expires_after_duration() -> void:
	var a := CombatActor.new()
	add_child_autoqfree(a)
	Mechanics.apply_slow(a, 1.5, 0.5)
	assert_eq(a.slow_factor(), 0.5)
	a._tick_status(1.0)
	assert_eq(a.slow_factor(), 0.5)  # still slowed (1.0 < 1.5)
	a._tick_status(0.6)  # total 1.6 > 1.5 -> expired
	assert_eq(a.slow_factor(), 1.0)
