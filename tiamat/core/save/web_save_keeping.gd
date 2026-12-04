class_name WebSaveKeeping
extends RefCounted

## A browser keeps a web game's saves only as long as it has room to spare:
## once a phone runs short of space it may delete them with the rest of the
## site's data, unless the site asked it to keep them and it agreed. A web
## game installed as an app (a progressive web app opened from the home
## screen) asks it to as it starts (`ask()`, which `SaveManager` does), and
## a browser usually agrees for an app installed. A game played in a browser
## tab asks nothing: some browsers would put the question to the player in a
## prompt before they have played at all. The browser's answer is printed as a
## diagnostic (`saves_kept`: "kept" or "best_effort").

## The diagnostic's answers: the browser keeps the saves until the player
## deletes them, or keeps them while it has room.
const KEPT := "kept"
const BEST_EFFORT := "best_effort"
# Asks, when the game runs as an installed app and the browser can keep a
# site's data, and hands the answer to `tiamatSavesKept`; "asked" when it
# asks. Text, since the engine brings a JavaScript boolean back as a number.
const ASK_SCRIPT := "(() => { const installed = ['standalone', 'fullscreen', 'minimal-ui'].some((mode) => window.matchMedia('(display-mode: ' + mode + ')').matches) || navigator.standalone === true; if (!installed || !navigator.storage || !navigator.storage.persist) return ''; navigator.storage.persisted().then((kept) => kept || navigator.storage.persist()).then((kept) => window.tiamatSavesKept(kept ? 'kept' : 'best_effort')).catch(() => window.tiamatSavesKept('best_effort')); return 'asked'; })()"

# The callback the browser answers through, kept while it may answer.
var _answer: JavaScriptObject

## Asks the browser to keep the game's saves when the game runs as an
## installed web app in a browser that keeps files at all. True when it
## asked; the answer comes later.
func ask() -> bool:
	if not OS.has_feature("web") or not GameSaveManager.saves_persist:
		return false
	_answer = JavaScriptBridge.create_callback(_on_answer)
	JavaScriptBridge.get_interface("window").set("tiamatSavesKept", _answer)
	return str(JavaScriptBridge.eval(ASK_SCRIPT)) == "asked"

func _on_answer(arguments: Array) -> void:
	GameDiagnostics.record("saves_kept", str(arguments[0]) if not arguments.is_empty() else BEST_EFFORT)
