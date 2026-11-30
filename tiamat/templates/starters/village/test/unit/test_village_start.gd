extends GutTest

## What the village starter gives a new game: Wren, the herbalist by the
## start, keeps a daily round there; a new game starts the quest to meet
## Wren, which the HUD tells; the talk leads on to two wildflowers from the
## meadow, which Wren asks for, takes and pays for with money and a herbal
## tea, with thanks said once; the pause menu's Quests page tells the chain.
## Speaking to Wren while carrying a gift asks to talk or give one, a gift a
## day, and the pause menu's Townsfolk page tells how far off Wren's birthday
## is; at one heart of friendship Wren shares a scene once. Extend these with
## the game's own tests.

const WREN := &"wren"
const MEET := &"meet_wren"
const WILDFLOWERS := &"wildflowers_for_wren"
const FLOWER := &"wildflower"
const TEA := &"herb_tea"

var _quests: Dictionary
var _inventory: Dictionary
var _wallet: Dictionary
var _world: Dictionary
var _relationships: Dictionary
var _memory: Dictionary
var _clock: Dictionary

func before_each() -> void:
	_quests = QuestState.to_save_data()
	_inventory = InventoryState.to_save_data()
	_wallet = Wallet.to_save_data()
	_world = WorldState.to_save_data()
	_relationships = RelationshipState.to_save_data()
	_memory = NpcMemory.to_save_data()
	_clock = WorldClock.to_save_data()
	WorldState.clear()
	InventoryState.clear()
	RelationshipState.clear()
	NpcMemory.clear()
	Wallet.reset_new_game()
	WorldClock.set_time(1, 8 * 60)
	QuestState.reset_new_game()

func after_each() -> void:
	for balloon: Node in get_tree().root.find_children("*", "DialogueBalloon", true, false):
		balloon.free()
	InputLock.unlock(DialogueService.LOCK)
	QuestState.load_save_data(_quests)
	InventoryState.load_save_data(_inventory)
	Wallet.load_save_data(_wallet)
	RelationshipState.load_save_data(_relationships)
	NpcMemory.load_save_data(_memory)
	WorldClock.load_save_data(_clock)
	WorldState.load_save_data(_world)

func test_wren_keeps_a_daily_round_by_the_start() -> void:
	var wren := _place("start").get_node("Wren") as GameNpc
	assert_eq(wren.get_npc_id(), WREN)
	assert_true(wren.visible, "Wren is by the start")
	assert_eq(wren.schedule.current_activity, "Tending herbs", "in the morning")
	var afternoon := NpcSchedule.find_entry(wren.profile.schedule_entries, 14 * 60, 1)
	assert_eq(afternoon.activity, "Picking wildflowers", "and in the meadow after noon")

func test_meeting_wren_leads_on_to_the_wildflowers_which_the_hud_tells() -> void:
	var start := _place("start")
	await get_tree().process_frame
	var line := start.get_node("Player/HUD/Quest") as Label
	assert_true(QuestState.is_active(MEET), "a new game starts it")
	assert_eq(line.text, "%s  0/1" % tr("Meet Wren"), "which the HUD tells")
	assert_eq(await _talk(start), "Oh, a new face! I'm Wren. I brew tea for the whole valley.")
	assert_true(QuestState.is_completed(MEET), "the talk meets Wren")
	assert_true(QuestState.is_active(WILDFLOWERS), "and leads on")
	assert_eq(await _talk(start), "Any luck with the wildflowers? The blue ones grow in the meadow to the south.", "which Wren asks after")
	await get_tree().process_frame
	assert_eq(line.text, "%s  0/2" % tr("Pick two wildflowers"))

func test_two_wildflowers_from_the_meadow_brought_to_wren_pay_a_herbal_tea() -> void:
	var start := _place("start")
	await _talk(start)
	var player := start.get_node("Player") as Node2D
	for flower: String in ["WestWildflower", "EastWildflower"]:
		player.global_position = (start.get_node(flower) as Node2D).global_position
		for _frame: int in 10:
			await get_tree().physics_frame
	assert_eq(InventoryState.get_quantity(FLOWER), 2, "the player picks the wildflowers they walk into")
	assert_eq(QuestState.get_progress(WILDFLOWERS), 2)
	var money := Wallet.money
	assert_eq(await _talk(start), "Two wildflowers, and not a petal bruised! Here, a herbal tea for your trouble.")
	assert_true(QuestState.is_completed(WILDFLOWERS))
	assert_eq(InventoryState.get_quantity(FLOWER), 0, "Wren takes them")
	assert_eq(InventoryState.get_quantity(TEA), 1, "for a herbal tea")
	assert_eq(Wallet.money, money + 40)
	assert_eq(await _talk(start), "Morning! The meadow smells of rain and thyme today.", "thanks once, then the day's lines")

func test_the_pause_menu_s_quests_page_tells_the_chain() -> void:
	var start := _place("start")
	NpcSocialEvents.npc_talked.emit(WREN, true)
	assert_true(QuestState.is_active(WILDFLOWERS), "the talk with Wren leads on")
	var pause := start.get_node("Player/HUD/PauseMenu") as PauseMenu
	pause.open()
	var page := pause.get_page_button(&"quests")
	assert_not_null(page, "the pause menu offers the quests")
	if page != null:
		page.pressed.emit()
		assert_eq(ChoiceMenu.of(pause).get_body(), "\n".join([
			tr("Wildflowers for Wren"),
			"  " + tr("Pick two wildflowers in the meadow and bring them to Wren."),
			"  · %s  0/2" % tr("Pick two wildflowers"),
			"  · %s  0/1" % tr("Bring them to Wren"),
			tr("%s · Complete") % tr("Meet Wren"),
		]), "the quest under way and its objectives, then the one done")
	pause.close()

func test_wren_takes_a_gift_a_day_and_the_townsfolk_page_tells_wren_s_birthday() -> void:
	var start := _place("start")
	var wren := start.get_node("Wren") as GameNpc
	InventoryState.add_item_by_id(FLOWER, 2)
	(wren.get_node("Interactable") as Interactable).interact(start.get_node("Player"))
	var menu := ChoiceMenu.of(wren)
	assert_not_null(menu, "carrying a gift, Wren asks to talk or give one")
	if menu == null:
		return
	assert_true(menu.choose(GameNpc.GIFT))
	assert_true(menu.choose(FLOWER), "a wildflower")
	assert_eq(RelationshipState.get_points(WREN), wren.profile.friendship_for_gift(ItemData.find(FLOWER)), "which Wren loves")
	assert_eq(InventoryState.get_quantity(FLOWER), 1)
	assert_false(wren.can_take_gift(), "a gift a day")
	assert_eq(RelationshipState.describe_birthday(wren.profile), "Birthday in 4 days: Spring 5")
	WorldClock.set_time(5, 8 * 60)
	assert_eq(RelationshipState.describe_birthday(wren.profile), "Their birthday: a gift counts twice")

func test_at_one_heart_wren_shares_a_scene_once() -> void:
	var start := _place("start")
	await _talk(start)
	assert_null(HeartEvents.get_pending_event(WREN), "not before one heart")
	RelationshipState.add_friendship(WREN, RelationshipManager.POINTS_PER_HEART)
	var scene := HeartEvents.get_pending_event(WREN)
	assert_not_null(scene, "at one heart Wren has a scene")
	var first_line := "You keep coming by. Most folk only visit when they've a cough."
	assert_eq(await _talk(start), first_line, "which plays in place of the day's lines")
	# The scene counts as seen once its dialogue ends.
	HeartEvents.mark_seen(scene)
	assert_ne(await _talk(start), first_line, "once")

# The first line Wren says to the player now, who picks Talk when Wren asks
# whether they talk or give a gift; the conversation then closes.
func _talk(start: Node) -> String:
	(start.get_node("Wren/Interactable") as Interactable).interact(start.get_node("Player"))
	var asked := ChoiceMenu.of(start.get_node("Wren"))
	if asked != null and asked.is_open():
		asked.choose(GameNpc.TALK)
	var text := ""
	# The tree's frames go on while a conversation pauses the world.
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		var balloons := get_tree().root.find_children("*", "DialogueBalloon", true, false)
		if not balloons.is_empty() and (balloons[0] as DialogueBalloon).get_line() != null:
			text = (balloons[0] as DialogueBalloon).get_line().text
			balloons[0].free()
			break
		await get_tree().process_frame
	return text

func _place(place: String) -> Node:
	var root := (load("res://game/world/%s.tscn" % place) as PackedScene).instantiate()
	add_child_autofree(root)
	return root
