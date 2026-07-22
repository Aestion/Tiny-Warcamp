extends GutTest

const L10n := preload("res://scripts/localization/l10n.gd")


func test_primary_content_names_are_resolved_from_the_locale_table() -> void:
	assert_true(L10n.has_key("content.pawn.name"))
	assert_eq(L10n.text("content.pawn.name"), "步兵")
	assert_eq(GameDB.display_name("pawn"), "步兵")


func test_localized_data_is_resolved_before_gameplay_reads_it() -> void:
	var theater := GameDB.theater_for("greenfields")
	assert_eq(str(theater.get("name", "")), "开阔平原")
	assert_false(str(theater.get("name", "")).begins_with(L10n.MARKER_PREFIX))
	assert_eq(str(theater.get("lanes", {}).get("left", {}).get("name", "")), "北侧平原")


func test_source_data_keeps_explicit_localization_markers() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/long_term_content.json"))
	assert_eq(typeof(parsed), TYPE_DICTIONARY)
	var tutorial: Array = parsed.get("tutorial", [])
	assert_gt(tutorial.size(), 0)
	assert_true(str(tutorial[0].get("title", "")).begins_with(L10n.MARKER_PREFIX))


func test_meta_progression_exposes_resolved_tutorial_copy() -> void:
	MetaProgression.initialize()
	var tutorial: Array = MetaProgression.content.get("tutorial", [])
	assert_gt(tutorial.size(), 0)
	assert_eq(str(tutorial[0].get("title", "")), "前排与后排")
	assert_false(str(tutorial[0].get("objective", "")).begins_with(L10n.MARKER_PREFIX))


func test_resolve_tree_preserves_structure_and_unknown_keys_are_visible() -> void:
	var resolved = L10n.resolve_tree({
		"label": "@loc:content.pawn.name",
		"items": ["@loc:data.theaters.greenfields.name", 7],
	})
	assert_eq(resolved, {"label": "步兵", "items": ["开阔平原", 7]})
	assert_eq(L10n.text("test.missing.localization.key"), "test.missing.localization.key")
