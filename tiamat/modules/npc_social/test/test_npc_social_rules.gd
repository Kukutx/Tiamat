extends GutTest

## The condition and action keys the NPC social module registers
## (`NpcSocialRules`).

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")

func before_each() -> void:
	var profile := NpcProfileData.new()
	profile.id = &"fixture_npc"
	profile.display_name = "Fixture"
	ContentFixture.use(self, [profile])
	# The default count of hearts, whatever the game running the tests sets.
	ContentFixture.use_settings(self, [NpcSocialSettings.new()])

func test_npc_keys_are_registered_and_checked_against_content() -> void:
	assert_true(GameRules.has_condition(&"HEARTS"))
	assert_true(GameRules.has_action(&"ADD_FRIENDSHIP"))
	assert_eq(GameRules.validate_query("HEARTS fixture_npc 2"), PackedStringArray())
	assert_eq(GameRules.validate_actions(PackedStringArray(["ADD_FRIENDSHIP fixture_npc 10"])), PackedStringArray())
	var problems := "\n".join(GameRules.validate_query("HEARTS fixture_npc lots, HEARTS no_such_npc 2, HEARTS fixture_npc 11"))
	assert_string_contains(problems, "'lots' is not an integer")
	assert_string_contains(problems, "unknown npc 'no_such_npc'")
	assert_string_contains(problems, "11 is not a number of hearts (0-%d)" % NpcSocialSettings.current().max_hearts)

func test_hearts_needed_are_named_with_the_npc() -> void:
	assert_eq(GameRules.describe("HEARTS fixture_npc 4"), PackedStringArray(["Fixture: 4 hearts"]))
