class_name DialogueSpot
extends Node2D

## Something in the world that talks when the player uses it: a sign, a
## camp's keeper, a scout with a report. With the `Interactable` child the spot
## needs, interact shows `dialogue` from its title on (`get_title()`,
## `Dialogue.show_dialogue()`), its lines reading the player and the spot: the
## first of `titles_when` whose condition holds, else `dialogue_title`, so a
## keeper speaks of a battle won and a sign reads anew once a bridge stands. A
## game draws the spot itself, as children of its instance of
## `dialogue_spot.tscn`.

@export var dialogue: DialogueResource
@export var dialogue_title := "start"
## The titles shown instead of `dialogue_title` while their condition holds
## (a `GameRules` query: `MINIGAME_WON ford_battle`), each title with its
## condition; the first listed that holds is shown.
@export var titles_when: Dictionary[String, String] = {}

@onready var interactable: Interactable = $Interactable

func _ready() -> void:
	interactable.interacted.connect(_on_interacted)

## The title the spot shows now: the first of `titles_when` whose condition
## holds, else `dialogue_title`.
func get_title() -> String:
	for title: String in titles_when:
		if GameRules.check(titles_when[title]):
			return title
	return dialogue_title

func _on_interacted(actor: Node) -> void:
	Dialogue.show_dialogue(dialogue, get_title(), [actor, self])

## The spot needs a dialogue with each of its titles, and conditions the rules
## know; the registry adds the location it stands in to each problem.
func find_scene_problems(_registry: ContentRegistry, _location: WorldLocationData) -> PackedStringArray:
	var problems := PackedStringArray()
	for title: String in [dialogue_title] + titles_when.keys():
		if not DialogueService.has_title(dialogue, title):
			problems.append("dialogue spot '%s' shows no dialogue under '%s'" % [name, title])
	for title: String in titles_when:
		for problem: String in GameRules.validate_query(titles_when[title]):
			problems.append("dialogue spot '%s' shows '%s' when %s" % [name, title, problem])
	return problems
