extends GutTest

## The player's dodge (`DodgeRoll`): a roll the way the player faces, safe
## from hits, then a moment before the next; one that slips a hit has the next
## attack land critical.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")

var _vitals_snapshot: Dictionary

func before_each() -> void:
	_vitals_snapshot = Vitals.to_save_data()
	ContentFixture.use(self, [ContentFixture.vital(&"fixture_hp"), ContentFixture.vital(&"fixture_stamina")])
	var settings := CombatSettings.new()
	settings.health_vital_id = &"fixture_hp"
	ContentFixture.use_settings(self, [settings])
	Vitals.reset_new_game()

func after_each() -> void:
	# GUT frees the fixture content only after this method: restore the
	# services with the game's content, which their snapshots name.
	ContentRegistry.active = ContentDB
	Vitals.load_save_data(_vitals_snapshot)

func test_a_roll_carries_the_player_the_way_it_faces_safe_from_hits() -> void:
	var player := _add_player()
	var dodge := player.get_node("DodgeRoll") as DodgeRoll
	var hurtbox := Hurtbox.of(player)
	player.face(Vector2.RIGHT)
	watch_signals(CombatEvents)
	assert_true(dodge.roll())
	assert_signal_emit_count(CombatEvents, "player_dodged", 1)
	assert_true(player.is_dashing())
	assert_lt(player.modulate.a, 1.0, "the player shows faded while it rolls")
	assert_false(hurtbox.receive(Damage.new(5, FactionData.MONSTERS)), "no hit hurts it on the way")
	assert_true(Vitals.is_full(&"fixture_hp"))
	assert_false(dodge.roll(), "one roll at a time")
	assert_true(await wait_until(func() -> bool: return not player.is_dashing(), 1.0))
	assert_almost_eq(player.global_position.x, -9000.0 + dodge.distance, 6.0, "its distance the way it faces")
	assert_almost_eq(player.global_position.y, 9000.0, 0.5)
	assert_true(dodge.is_cooling_down(), "the next waits a moment")
	assert_false(dodge.roll())
	assert_true(await wait_until(func() -> bool: return not dodge.is_cooling_down(), 2.0))
	assert_eq(player.modulate.a, 1.0, "and shows whole again")
	assert_true(dodge.roll(), "then rolls again")

func test_no_roll_while_the_controls_are_held_or_a_hit_staggers_the_player() -> void:
	var player := _add_player()
	var dodge := player.get_node("DodgeRoll") as DodgeRoll
	InputLock.lock(&"test_dodge_roll")
	assert_false(dodge.roll(), "the controls are held")
	InputLock.unlock(&"test_dodge_roll")
	player.stagger(0.2)
	assert_false(dodge.roll(), "the player reels from a hit")
	assert_false(player.is_dashing())

func test_a_roll_costs_its_share_of_the_attack_vital() -> void:
	var settings := CombatSettings.new()
	settings.health_vital_id = &"fixture_hp"
	settings.attack_vital_id = &"fixture_stamina"
	ContentFixture.use_settings(self, [settings])
	var player := _add_player()
	var dodge := player.get_node("DodgeRoll") as DodgeRoll
	dodge.cost = 60
	dodge.cooldown_seconds = 0.0
	assert_true(dodge.roll())
	assert_eq(Vitals.get_value(&"fixture_stamina"), 40)
	assert_true(await wait_until(func() -> bool: return not dodge.is_cooling_down(), 1.0))
	assert_false(dodge.roll(), "not without enough left")
	assert_false(player.is_dashing())

func test_the_dodge_cooldown_stat_changes_the_wait_between_rolls() -> void:
	var player := _add_player()
	var dodge := player.get_node("DodgeRoll") as DodgeRoll
	assert_eq(dodge.get_cooldown(), dodge.cooldown_seconds)
	var quick := _Quick.new()
	GameStats.register_source(quick)
	assert_almost_eq(dodge.get_cooldown(), dodge.cooldown_seconds * 0.5, 0.001, "a boon that halves it")
	assert_eq(GameStats.describe_changes({DodgeRoll.COOLDOWN_STAT: 0.5}, {}), PackedStringArray(["Dodge cooldown -50%"]), "and reads as the player knows it")
	GameStats.unregister_source(quick)

func test_a_roll_that_slips_a_hit_has_the_next_attack_land_critical() -> void:
	var player := _add_player()
	var dodge := player.get_node("DodgeRoll") as DodgeRoll
	dodge.riposte_seconds = 1.0
	var hurtbox := Hurtbox.of(player)
	watch_signals(CombatEvents)
	assert_true(dodge.roll())
	assert_false(dodge.has_riposte(), "not for the roll alone")
	assert_false(hurtbox.receive(Damage.new(5, FactionData.MONSTERS)), "the roll slips the hit")
	assert_false(hurtbox.receive(Damage.new(5, FactionData.MONSTERS)))
	assert_signal_emit_count(CombatEvents, "player_evaded", 1, "told once a roll")
	assert_true(dodge.has_riposte())
	assert_eq(GameStats.apply(WeaponUse.CRITICAL_CHANCE_STAT, 0.0), 100.0, "the next attack lands critical")
	var rings := get_children().filter(func(node: Node) -> bool: return node is BurstRing)
	assert_eq(rings.size(), 1, "a ring bursts from the player")
	assert_eq((rings[0] as BurstRing).color, dodge.riposte_color)
	CombatEvents.attack_swung.emit(&"fixture_sword")
	assert_true(dodge.has_riposte(), "through that attack's own rolls")
	await get_tree().process_frame
	assert_false(dodge.has_riposte(), "then spent")
	assert_eq(GameStats.apply(WeaponUse.CRITICAL_CHANCE_STAT, 0.0), 0.0)

func test_a_riposte_not_taken_lapses() -> void:
	var player := _add_player()
	var dodge := player.get_node("DodgeRoll") as DodgeRoll
	dodge.riposte_seconds = 0.2
	assert_true(dodge.roll())
	assert_false(Hurtbox.of(player).receive(Damage.new(5, FactionData.MONSTERS)))
	assert_true(dodge.has_riposte())
	assert_true(await wait_until(func() -> bool: return not dodge.has_riposte(), 1.0), "gone after its time")
	assert_eq(GameStats.apply(WeaponUse.CRITICAL_CHANCE_STAT, 0.0), 0.0)

func test_only_a_hostile_hit_slipped_in_a_roll_counts() -> void:
	var player := _add_player()
	var dodge := player.get_node("DodgeRoll") as DodgeRoll
	var hurtbox := Hurtbox.of(player)
	watch_signals(CombatEvents)
	watch_signals(hurtbox)
	assert_true(hurtbox.receive(Damage.new(5, FactionData.MONSTERS)))
	assert_false(hurtbox.receive(Damage.new(5, FactionData.MONSTERS)), "the moment after a hit")
	assert_signal_emit_count(hurtbox, "evaded", 1, "the hurtbox tells it evaded the hit")
	assert_signal_not_emitted(CombatEvents, "player_evaded", "but no roll slipped it")
	assert_true(await wait_until(func() -> bool: return not player.is_staggered() and not hurtbox.is_invincible(), 2.0))
	assert_true(dodge.roll())
	assert_false(hurtbox.receive(Damage.new(5, FactionData.PLAYER)), "the player's own side")
	assert_false(hurtbox.receive(Damage.new(0, FactionData.MONSTERS)), "a hit of nothing")
	assert_signal_emit_count(hurtbox, "evaded", 1, "neither would have hurt")
	assert_false(hurtbox.receive(Damage.new(5, FactionData.MONSTERS)))
	assert_signal_emit_count(CombatEvents, "player_evaded", 1, "a foe's hit slipped is told")
	assert_false(dodge.has_riposte(), "but earns nothing with no riposte time")
	assert_eq(GameStats.apply(WeaponUse.CRITICAL_CHANCE_STAT, 0.0), 0.0)

func test_a_hit_after_the_roll_is_over_is_not_slipped() -> void:
	var player := _add_player()
	var dodge := player.get_node("DodgeRoll") as DodgeRoll
	dodge.riposte_seconds = 1.0
	var hurtbox := Hurtbox.of(player)
	watch_signals(CombatEvents)
	assert_true(dodge.roll())
	assert_true(await wait_until(func() -> bool: return not hurtbox.is_invincible(), 1.0), "the roll over, having slipped nothing")
	assert_true(hurtbox.receive(Damage.new(5, FactionData.MONSTERS)))
	assert_false(hurtbox.receive(Damage.new(5, FactionData.MONSTERS)), "the moment after that hit")
	assert_signal_not_emitted(CombatEvents, "player_evaded", "no roll slipped it")
	assert_false(dodge.has_riposte())

func _add_player() -> TopDownPlayer:
	var player := TopDownPlayer.new()
	var hurtbox := PlayerHurtbox.new()
	player.add_child(hurtbox)
	var dodge := DodgeRoll.new()
	dodge.name = "DodgeRoll"
	player.add_child(dodge)
	player.global_position = Vector2(-9000, 9000)
	add_child_autofree(player)
	return player

class _Quick:
	extends RefCounted

	func get_stat_multiplier(stat: StringName) -> float:
		return 0.5 if stat == DodgeRoll.COOLDOWN_STAT else 1.0

	func get_stat_bonus(_stat: StringName) -> float:
		return 0.0
