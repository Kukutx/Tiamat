class_name WebScreenTurn
extends RefCounted

## Turns a phone the way the game is held (`display/window/handheld/orientation`)
## while a web game fills its screen, as a game of its own and an installed web
## app (by its manifest) are held. In a browser's tab, a game wider than tall
## on a phone held upright filled the screen as a strip between two bars. A
## browser turns a page only while the page fills the screen, and lets the
## phone turn freely again once it leaves it. The browser's first answer is
## printed as a diagnostic (`screen_turned`: the way it holds the screen, or
## "refused", as a computer's browser answers). Off the web, for a game held
## any way up, or in a browser that turns no page (an iPhone's), it does
## nothing.

## The diagnostic's answer when the browser holds the screen no way.
const REFUSED := "refused"
# The way a browser holds the screen for each way a game is held
# (`DisplayServer.ScreenOrientation`): landscape, portrait, their reverses,
# either by the sensor; a game held any way up holds it no way.
const _TURNS: Array[String] = ["landscape-primary", "portrait-primary", "landscape-secondary", "portrait-secondary", "landscape", "portrait", ""]
# Holds the screen the way `{turn}` names each time an element of the page
# fills it, and at once when one already does, and answers through
# `tiamatScreenTurned`. "follows" when the browser can turn a page at all.
const FOLLOW_SCRIPT := "(() => { if (!screen.orientation || !screen.orientation.lock) return ''; window.tiamatScreenTurn = '{turn}'; const hold = () => { if (!document.fullscreenElement) return; const turn = window.tiamatScreenTurn; screen.orientation.lock(turn).then(() => { if (window.tiamatScreenTurned) window.tiamatScreenTurned(turn); }).catch(() => { if (window.tiamatScreenTurned) window.tiamatScreenTurned('refused'); }); }; if (!window.tiamatScreenTurnFollows) { window.tiamatScreenTurnFollows = true; document.addEventListener('fullscreenchange', hold); } hold(); return 'follows'; })()"

# The callback the browser answers through, kept while it may answer.
var _answer: JavaScriptObject
var _answered := false

## The way a browser holds the screen for a game held `orientation`
## (`DisplayServer.ScreenOrientation`); empty for a game held any way up.
static func turn_for(orientation: int) -> String:
	return _TURNS[orientation] if orientation >= 0 and orientation < _TURNS.size() else ""

## Has the browser hold the screen the way a game held `orientation` is held,
## each time the page fills the screen. True when it will.
func follow(orientation: int) -> bool:
	var turn := turn_for(orientation)
	if not OS.has_feature("web") or turn.is_empty():
		return false
	if _answer == null:
		_answer = JavaScriptBridge.create_callback(_on_answer)
		JavaScriptBridge.get_interface("window").set("tiamatScreenTurned", _answer)
	return str(JavaScriptBridge.eval(FOLLOW_SCRIPT.replace("{turn}", turn))) == "follows"

func _on_answer(arguments: Array) -> void:
	if _answered:
		return
	_answered = true
	GameDiagnostics.record("screen_turned", str(arguments[0]) if not arguments.is_empty() else REFUSED)
