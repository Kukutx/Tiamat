extends "res://tiamat/core/test/random_play_soak.gd"

## Plays a game created by tools/new_game.js at random for twenty seconds
## (`random_play_soak.gd`), whatever it begins with: a new game keeps this
## check as it grows, and plays longer by setting `frames`.

func _init() -> void:
	smoke_name = "New game random play"
	save_directory = "user://new_game_random_play"
	frames = 1200
