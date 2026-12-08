extends GutTest

## The cards module wires itself into the core in every game that links it.

func test_the_module_installs_itself() -> void:
	assert_has(GameModules.get_installed(), "CardsModule")
