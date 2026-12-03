extends GutTest

func _read_text(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	assert_not_null(file, "Expected project file: %s" % path)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text

func test_project_config_has_no_local_development_references() -> void:
	var project := _read_text("res://project.godot")
	assert_false(project.contains("res://.dev/"), "project.godot must never reference local .dev content")
	assert_true(project.contains('Transition="*res://tiamat/core/world/scene_transition.gd"'))

# The core, each module and the game translate their own text; the game
# registers all of their catalogs and the strings of every layer translate.
func test_layer_catalogs_are_registered_and_translate() -> void:
	var catalogs: PackedStringArray = ProjectSettings.get_setting("internationalization/locale/translations", PackedStringArray())
	for path: String in ["res://tiamat/core/i18n/core.zh_CN.po", "res://tiamat/modules/lifesim/i18n/lifesim.zh_CN.po", "res://game/i18n/ui.zh_CN.po"]:
		assert_true(catalogs.has(path), "%s is registered" % path)
		assert_true(ResourceLoader.exists(path), "%s exists" % path)
	var previous := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	assert_eq(tr("Unbound"), "未绑定", "core text")
	assert_eq(tr("Animal Ledger"), "动物管理", "module text")
	assert_eq(tr("Continue"), "继续游戏", "game text")
	TranslationServer.set_locale(previous)

func test_input_audio_and_autosave_services_are_registered() -> void:
	var project := _read_text("res://project.godot")
	assert_true(project.contains('InputPrompts="*res://tiamat/core/input/input_prompt_service.gd"'))
	assert_true(project.contains('GameAudio="*res://tiamat/core/audio/game_audio_service.gd"'))
	assert_true(project.contains('AutoSave="*res://tiamat/core/save/auto_save_service.gd"'))
	assert_true(project.contains('SupportBundle="*res://tiamat/core/diagnostics/support_bundle_service.gd"'))

func test_game_version_is_semver_and_reaches_diagnostics() -> void:
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	var regex := RegEx.new()
	assert_eq(regex.compile("^\\d+\\.\\d+\\.\\d+(?:-[0-9A-Za-z]+(?:\\.[0-9A-Za-z-]+)*)?$"), OK)
	assert_not_null(regex.search(version), "Game version must be semantic")
	var context := GameDiagnostics.get_runtime_context()
	assert_eq(String(context.get("game_version", "")), version)

func test_release_diagnostics_are_configured() -> void:
	var project := _read_text("res://project.godot")
	assert_true(project.contains('GameDiagnostics="*res://tiamat/core/diagnostics/game_diagnostics.gd"'))
	assert_true(bool(ProjectSettings.get_setting("debug/file_logging/enable_file_logging.pc", true)))
	assert_true(project.contains('file_logging/log_path="user://logs/farm1.log"'))
	assert_eq(int(ProjectSettings.get_setting("debug/file_logging/max_log_files", 5)), 5)
	assert_true(project.contains('settings/gdscript/always_track_call_stacks=true'))
	var context := GameDiagnostics.get_runtime_context()
	assert_eq(int(context.get("save_schema", 0)), GameSaveManager.SAVE_VERSION)
	assert_false(String(context.get("engine", "")).is_empty())
	assert_false(String(context.get("os", "")).is_empty())

func test_unit_run_does_not_inherit_the_saved_language_settings_or_profile() -> void:
	var config: Variant = JSON.parse_string(_read_text("res://.gutconfig.json"))
	assert_true(config is Dictionary)
	if config is Dictionary:
		assert_eq(String((config as Dictionary).get("pre_run_script", "")), "res://tiamat/core/test/gut_pre_run.gd")
	assert_eq(GameSettings.locale, "en")
	assert_eq(TranslationServer.get_locale(), "en")
	assert_eq(GameSettings.settings_path, "user://test_run/settings.json", "the run keeps settings of its own")
	assert_eq(GameProfile.profile_path, "user://test_run/profile.json", "the run keeps a profile of its own")
	# Each runtime smoke extends the core's, at once or through another of the
	# core's (the random-play soak), which reads English text and keeps its
	# saves and profile apart.
	for runtime_script: String in DirAccess.get_files_at("res://test/runtime"):
		if runtime_script.get_extension() == "gd":
			var base := (load("res://test/runtime".path_join(runtime_script)) as Script).get_base_script()
			while base != null and base.resource_path != "res://tiamat/core/test/runtime_smoke.gd":
				base = base.get_base_script()
			assert_not_null(base, "%s extends the core's runtime smoke" % runtime_script)

func test_project_uses_web_compatible_renderer() -> void:
	var project := _read_text("res://project.godot")
	assert_true(project.contains('config/features=PackedStringArray("4.7", "GL Compatibility")'))
	assert_true(project.contains('renderer/rendering_method="gl_compatibility"'))

func test_export_presets_cover_supported_release_targets() -> void:
	var presets := _read_text("res://export_presets.cfg")
	var targets := ["Windows Desktop", "Linux", "macOS", "Android", "Web"]
	for target: String in targets:
		assert_true(presets.contains('name="%s"' % target), target)
	var filters: Array[PackedStringArray] = []
	for line: String in presets.split("\n"):
		if line.begins_with("exclude_filter="):
			filters.append(line.trim_prefix("exclude_filter=").trim_prefix("\"").trim_suffix("\"").split(","))
	assert_eq(filters.size(), targets.size(), "each preset has an exclude filter")
	for required_exclusion: String in [
		"test/*",
		"tiamat/core/test/*",
		"tiamat/modules/*/test/*",
		"addons/gut/*",
		"game/art/licensed/*",
		".gutconfig.json",
		"game.json",
		"addons/dialogue_manager/assets/*",
		"addons/dialogue_manager/components/*",
		"addons/dialogue_manager/views/*",
		"addons/dialogue_manager/plugin.gd*",
		"addons/dialogue_manager/debugger_plugin.gd*",
		"addons/dialogue_manager/import_plugin.gd*",
		"addons/dialogue_manager/export_plugin.gd*",
		"addons/dialogue_manager/inspector_plugin.gd*",
		"addons/dialogue_manager/*.cs*",
		"addons/dialogue_manager/example_balloon/*.cs*",
		"addons/dialogue_manager/example_balloon/ExampleBalloon.tscn",
		"addons/dialogue_manager/example_balloon/SmallExampleBalloon.tscn",
		"addons/dialogue_manager/nodes/dialogue_label/DialogueLabel.tscn",
		"addons/dialogue_manager/nodes/responses_menu/*.cs*",
	]:
		for filter: PackedStringArray in filters:
			assert_true(filter.has(required_exclusion), "Missing release exclusion: %s" % required_exclusion)
