class_name SettingsFile
extends RefCounted

## The layout of the player's settings file (`GameSettingsService`): JSON, a
## section for each part of the settings ("audio", "display", "gameplay",
## "accessibility", "privacy", "touch", "localization", "controls", "gamepad",
## "options"), written by `to_data()` and read back by `read()`. A setting the
## core adds takes its key in both, in the section it belongs to, and its
## default in `GameSettingsService`.
##
## A file of another `VERSION` is not read. In one that is, a value of the
## wrong type keeps the setting as it is, and so does a name the setting does
## not know ("huge" for the touch size); a locale the game does not support
## reads as the source language, and the controls and the options read as
## `ControlBindings.read_data()` and `GameOptions.read_data()` tell.

## The layout of the file; a file of another version is not read.
const VERSION := 2

## `settings` as the file holds them.
static func to_data(settings: GameSettingsService) -> Dictionary:
	var controls := settings.bindings.to_data()
	return {
		"settings_version": VERSION,
		"audio": {"master": settings.master_volume, "music": settings.music_volume, "sounds": settings.sounds_volume},
		"display": {"fullscreen": settings.fullscreen, "vsync": settings.vsync, "integer_scaling": settings.integer_scaling,
			"battery_saver": settings.battery_saver},
		"gameplay": {"autosave": settings.autosave, "pause_on_focus_loss": settings.pause_on_focus_loss,
			"text_speed": _name(GameSettingsService.TEXT_SPEED_NAMES, settings.text_speed), "hints": settings.hints,
			"vibration": settings.vibration},
		"accessibility": {"weather_effects": settings.weather_effects, "reduced_motion": settings.reduced_motion},
		"privacy": {"online_services": settings.online_services},
		"touch": {"size": _name(GameSettingsService.TOUCH_SIZE_NAMES, settings.touch_size), "stick_right": settings.touch_stick_right,
			"opacity": settings.touch_opacity},
		"localization": {"locale": settings.locale},
		"controls": controls["controls"],
		"gamepad": controls["gamepad"],
		"options": settings.options.to_data(),
	}

## Reads the file's `data` into `settings`, held to what each setting takes;
## false, changing nothing, for data that is no settings file of `VERSION`.
## It sets the values only: the caller applies them.
static func read(settings: GameSettingsService, data: Variant) -> bool:
	if not (data is Dictionary) or _number(data, "settings_version", "", 0.0) != VERSION:
		return false
	settings.master_volume = clampf(_number(data, "audio", "master", settings.master_volume), 0.0, 1.0)
	settings.music_volume = clampf(_number(data, "audio", "music", settings.music_volume), 0.0, 1.0)
	settings.sounds_volume = clampf(_number(data, "audio", "sounds", settings.sounds_volume), 0.0, 1.0)
	settings.fullscreen = _bool(data, "display", "fullscreen", settings.fullscreen)
	settings.vsync = _bool(data, "display", "vsync", settings.vsync)
	settings.integer_scaling = _bool(data, "display", "integer_scaling", settings.integer_scaling)
	settings.battery_saver = _bool(data, "display", "battery_saver", settings.battery_saver)
	settings.autosave = _bool(data, "gameplay", "autosave", settings.autosave)
	settings.pause_on_focus_loss = _bool(data, "gameplay", "pause_on_focus_loss", settings.pause_on_focus_loss)
	settings.text_speed = _choice(data, "gameplay", "text_speed", GameSettingsService.TEXT_SPEED_NAMES,
		settings.text_speed) as GameSettingsService.TextSpeed
	settings.hints = _bool(data, "gameplay", "hints", settings.hints)
	settings.vibration = _bool(data, "gameplay", "vibration", settings.vibration)
	settings.weather_effects = _bool(data, "accessibility", "weather_effects", settings.weather_effects)
	settings.reduced_motion = _bool(data, "accessibility", "reduced_motion", settings.reduced_motion)
	settings.online_services = _bool(data, "privacy", "online_services", settings.online_services)
	settings.touch_size = _choice(data, "touch", "size", GameSettingsService.TOUCH_SIZE_NAMES,
		settings.touch_size) as GameSettingsService.TouchSize
	settings.touch_stick_right = _bool(data, "touch", "stick_right", settings.touch_stick_right)
	settings.touch_opacity = clampf(_number(data, "touch", "opacity", settings.touch_opacity),
		GameSettingsService.TOUCH_OPACITY_MIN, 1.0)
	var locale: Variant = _value(data, "localization", "locale")
	settings.locale = locale if GameLocales.is_supported(locale) else GameLocales.SOURCE
	settings.bindings.read_data(data.get("controls"), data.get("gamepad"))
	settings.options.read_data(data.get("options"))
	return true

# The value under `section` and `key` of the file's `data`, or null (`key` ""
# reads `section` itself).
static func _value(data: Dictionary, section: String, key: String) -> Variant:
	if key.is_empty():
		return data.get(section)
	var values: Variant = data.get(section)
	return (values as Dictionary).get(key) if values is Dictionary else null

static func _number(data: Dictionary, section: String, key: String, fallback: float) -> float:
	var value: Variant = _value(data, section, key)
	return float(value) if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT else fallback

static func _bool(data: Dictionary, section: String, key: String, fallback: bool) -> bool:
	var value: Variant = _value(data, section, key)
	return value if typeof(value) == TYPE_BOOL else fallback

# The index among `names` of the name the file holds under `section` and
# `key` (in lower case), or `fallback` when it holds none of them.
static func _choice(data: Dictionary, section: String, key: String, names: Array[String], fallback: int) -> int:
	var value: Variant = _value(data, section, key)
	for index: int in names.size():
		if value is String and value == _name(names, index):
			return index
	return fallback

# Choice `index`'s name among `names` as the file holds it.
static func _name(names: Array[String], index: int) -> String:
	return names[index].to_lower()
