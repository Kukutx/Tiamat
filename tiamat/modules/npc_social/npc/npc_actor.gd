class_name GameNpc
extends CharacterBody2D

## The choices `offers_gifts` asks between.
const TALK := &"talk"
const GIFT := &"gift"

@export var profile: NpcProfileData
@export var location_id: StringName
@export var display_name: String = "Villager"
@export var dialogue: DialogueResource
@export var dialogue_title: String = "start"
## The titles they say instead of their daily lines while their condition
## holds (a `GameRules` query: `QUEST_ACTIVE wildflowers`), each title with its
## condition; the first listed that holds is said (`get_title_when()`), after a
## heart event that is due. A talk moves the quests on before they speak
## (`NpcSocialEvents.npc_talked`), so a quest the talk completes reads as
## completed here.
@export var titles_when: Dictionary[String, String] = {}
## Whether the line under the name, what the villager is doing and their
## hearts, shows only while the player stands at them (`Interactable.is_focused()`),
## so a square full of villagers shows their names alone; false shows it
## always.
@export var activity_shown_near := true
## Whether speaking to them first asks the player to talk or to give a gift
## (`ChoiceMenu`), while the player carries one and gave them none today
## (`can_take_gift()`), so a game's player gives gifts without a control of
## its own; a game whose player gives them by a control and a `GiftMenu`
## (Farm1's) leaves it off.
@export var offers_gifts := false

@onready var label: Label = $NameLabel
@onready var activity_label: Label = $ActivityLabel
@onready var interactable: Interactable = $Interactable
@onready var schedule: NpcSchedule = $Schedule

func _ready() -> void:
	if profile != null:
		if not profile.display_name.is_empty():
			display_name = profile.display_name
		if not profile.schedule_entries.is_empty():
			schedule.entries = profile.schedule_entries
	if location_id == &"":
		var location := WorldLocationData.find_current(get_tree())
		if location != null:
			location_id = location.id
	label.text = display_name
	schedule.set_current_location(location_id)
	interactable.interacted.connect(_on_interacted)
	interactable.focus_changed.connect(_show_activity)
	_show_activity(interactable.is_focused())
	schedule.activity_changed.connect(_on_activity_changed)
	schedule.presence_changed.connect(_on_presence_changed)
	RelationshipState.friendship_changed.connect(_on_friendship_changed)
	GameSettings.locale_changed.connect(_on_locale_changed)
	_on_presence_changed(schedule.current_present)
	_on_activity_changed(schedule.current_activity)

func get_npc_id() -> StringName:
	if profile != null and profile.id != &"":
		return profile.id
	return StringName(display_name.to_snake_case())

## The first of `titles_when` whose condition holds; "" when none does. A
## title with no name is never one (content checks report it).
func get_title_when() -> String:
	for title: String in titles_when:
		if not title.is_empty() and GameRules.check(titles_when[title]):
			return title
	return ""

func receive_gift(item_id: StringName) -> int:
	if profile == null:
		return 0
	return RelationshipState.give_gift(profile, item_id)

func get_relationship_text() -> String:
	var hearts := RelationshipState.get_hearts(get_npc_id())
	return tr_n("%d heart", "%d hearts", hearts) % hearts

## Whether the player can give them a gift now: they have a profile, took
## none from the player today, and the player carries one
## (`GiftMenu.list_gifts()`).
func can_take_gift() -> bool:
	return profile != null and not RelationshipState.has_given_gift_today(profile.id) and not GiftMenu.list_gifts(profile).is_empty()

## Asks the player which gift they give (`ChoiceMenu`), each one carried with
## how the NPC took it before, and gives it; the friendship it gave, 0 when
## the player gave none.
func choose_gift() -> int:
	var choices: Array[ChoiceMenu.Choice] = []
	for row: Dictionary in GiftMenu.list_gifts(profile):
		choices.append(ChoiceMenu.Choice.new(StringName(String(row["key"])), String(row["text"])))
	var body := String(TranslationServer.translate("Their birthday: a gift counts twice")) if profile.is_birthday() else ""
	var title := String(TranslationServer.translate("A gift for %s")) % TranslationServer.translate(profile.display_name)
	var picked: StringName = await ChoiceMenu.ask(self, choices, title, &"", body)
	if picked == &"":
		return 0
	return receive_gift(picked)

## Starts the conversation, which counts as today's talk with them.
func talk(actor: Node) -> void:
	var npc_id := get_npc_id()
	var first_today := RelationshipState.record_talk(npc_id)
	NpcSocialEvents.npc_talked.emit(npc_id, first_today)
	ConversationService.start_conversation(self, actor, dialogue, dialogue_title)

func _on_interacted(actor: Node) -> void:
	if offers_gifts and can_take_gift():
		var choices: Array[ChoiceMenu.Choice] = [
			ChoiceMenu.Choice.new(TALK, String(TranslationServer.translate("Talk"))),
			ChoiceMenu.Choice.new(GIFT, String(TranslationServer.translate("Give a Gift"))),
		]
		var picked: StringName = await ChoiceMenu.ask(self, choices, display_name)
		if picked == GIFT:
			await choose_gift()
			return
		if picked != TALK:
			return
	talk(actor)

func _show_activity(near: bool) -> void:
	activity_label.visible = near or not activity_shown_near

func _on_activity_changed(activity: String) -> void:
	activity_label.text = "%s · %s" % [tr(activity), get_relationship_text()]

func _on_locale_changed(_locale: String) -> void:
	_on_activity_changed(schedule.current_activity)

func _on_friendship_changed(npc_id: StringName, _points: int, _delta: int) -> void:
	if npc_id == get_npc_id():
		_on_activity_changed(schedule.current_activity)

func _on_presence_changed(present: bool) -> void:
	visible = present
	collision_layer = 4 if present else 0
	interactable.enabled = present
	interactable.monitorable = present
	interactable.collision_layer = 16 if present else 0

## The NPC needs a dialogue with each of its `titles_when`, and conditions the
## rules know; the registry adds the location it stands in to each problem.
func find_scene_problems(_registry: ContentRegistry, _location: WorldLocationData) -> PackedStringArray:
	var problems := PackedStringArray()
	for title: String in titles_when:
		if title.is_empty():
			problems.append("NPC '%s' names no title to say when %s" % [name, titles_when[title]])
		elif not DialogueService.has_title(dialogue, title):
			problems.append("NPC '%s' says no dialogue under '%s'" % [name, title])
		for problem: String in GameRules.validate_query(titles_when[title]):
			problems.append("NPC '%s' says '%s' when %s" % [name, title, problem])
	return problems
