class_name WebSaveFlush
extends RefCounted

## A web game's files reach the browser's storage only as the engine runs its
## next frame, and a browser runs no frame in a page it hides: a save written
## as the player turned to another app or tab stayed in the page's memory, and
## was lost when a phone then closed the page in the background, as phones do
## to free memory. Each time the page hides, this calls back (`watch()`:
## `AutoSave` saves) and then writes the files to the browser's storage at
## once (`flush()`), with no frame. The browser's answer is printed as a
## diagnostic (`saves_flushed`: "flushed" or "failed"). Off the web, or in a
## browser that keeps no saves, it does nothing.

## The diagnostic's answers: the files are in the browser's storage, or the
## browser could not write them there.
const FLUSHED := "flushed"
const FAILED := "failed"
# Calls `tiamatPageHidden` each time the page hides, once a page however often
# a game watches. The engine's own file system (`GodotFS`, seen from the
# engine's scope this is evaluated in) then writes to the browser's storage
# one write after another, so a write asked while one is under way, the
# engine's at its next frame or this one, waits for it (and the first for the
# engine's last) rather than being refused ("Already syncing!") with the
# newest files left out.
const WATCH_SCRIPT := "(() => { if (typeof GodotFS === 'undefined' || !GodotFS.sync) return ''; if (!GodotFS.tiamatInTurn) { const write = GodotFS.sync; let last = Promise.resolve(typeof GodotOS === 'undefined' ? null : GodotOS._fs_sync_promise); GodotFS.sync = () => (last = last.then(() => write(), () => write())); GodotFS.tiamatInTurn = true; } if (!window.tiamatPageWatched) { window.tiamatPageWatched = true; document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden' && window.tiamatPageHidden) window.tiamatPageHidden(); }); } return 'watched'; })()"
# Writes the files to the browser's storage through the engine's file system,
# in turn, and answers through `tiamatSavesFlushed`. "flushing" when the
# engine's file system is there.
const FLUSH_SCRIPT := "(() => { if (typeof GodotFS === 'undefined' || !GodotFS.tiamatInTurn) return ''; GodotFS.sync().then((error) => { if (window.tiamatSavesFlushed) window.tiamatSavesFlushed(error ? 'failed' : 'flushed'); }); return 'flushing'; })()"

# The callbacks the page calls, kept while it may call them.
var _hidden: JavaScriptObject
var _answer: JavaScriptObject
var _on_hidden := Callable()

## Whether the files can be written this way: a web game in a browser that
## keeps its saves.
static func is_supported() -> bool:
	return OS.has_feature("web") and GameSaveManager.saves_persist

## Calls `on_hidden` each time the page hides, then writes the files to the
## browser's storage. True when it will.
func watch(on_hidden: Callable) -> bool:
	if not is_supported():
		return false
	_on_hidden = on_hidden
	_hidden = JavaScriptBridge.create_callback(_on_page_hidden)
	_answer = JavaScriptBridge.create_callback(_on_answer)
	var window := JavaScriptBridge.get_interface("window")
	window.set("tiamatPageHidden", _hidden)
	window.set("tiamatSavesFlushed", _answer)
	return str(JavaScriptBridge.eval(WATCH_SCRIPT)) == "watched"

## Writes the files to the browser's storage now, not at the next frame. True
## when it started; the answer comes later.
func flush() -> bool:
	if not is_supported():
		return false
	return str(JavaScriptBridge.eval(FLUSH_SCRIPT)) == "flushing"

func _on_page_hidden(_arguments: Array) -> void:
	if _on_hidden.is_valid():
		_on_hidden.call()
	flush()

func _on_answer(arguments: Array) -> void:
	GameDiagnostics.record("saves_flushed", str(arguments[0]) if not arguments.is_empty() else FAILED)
