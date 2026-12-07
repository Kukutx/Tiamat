class_name WebScreenWake
extends RefCounted

## Keeps a phone's screen from sleeping while a web game is played, as
## `GameSession` keeps it on in a game of its own: a browser has the engine
## keep nothing on, and a phone dims and locks its screen after a while with
## no touch (a dialogue read, a game played on a pad, an idle game watched).
## It holds the browser's screen wake lock while `keep(true)`, takes it again
## when the page comes back into view (a browser lets it go when the page is
## hidden), and lets it go at `keep(false)`. The browser's first answer is
## printed as a diagnostic (`screen_kept_on`: "kept" or "refused"). Off the
## web, or in a browser without the wake lock, it does nothing.

## The diagnostic's answers: the screen stays on while the game is played, or
## the browser refused (a phone saving its battery may).
const KEPT := "kept"
const REFUSED := "refused"
# Wants the screen on, and takes the wake lock unless it is held or the page
# is hidden; again each time the page comes back into view while it is
# wanted. Each answer goes to `tiamatScreenKept`. "asked" when the browser
# has the wake lock at all.
const KEEP_SCRIPT := "(() => { if (!navigator.wakeLock) return ''; window.tiamatScreenWanted = true; if (!window.tiamatScreenAsk) { window.tiamatScreenAsk = () => { if (!window.tiamatScreenWanted || window.tiamatScreenLock || document.visibilityState !== 'visible') return; window.tiamatScreenLock = 'asking'; navigator.wakeLock.request('screen').then((lock) => { window.tiamatScreenLock = lock; lock.addEventListener('release', () => { if (window.tiamatScreenLock === lock) window.tiamatScreenLock = null; }); if (!window.tiamatScreenWanted) { lock.release(); window.tiamatScreenLock = null; } if (window.tiamatScreenKept) window.tiamatScreenKept('kept'); }).catch(() => { window.tiamatScreenLock = null; if (window.tiamatScreenKept) window.tiamatScreenKept('refused'); }); }; document.addEventListener('visibilitychange', () => window.tiamatScreenAsk()); } window.tiamatScreenAsk(); return 'asked'; })()"
# Wants the screen on no more, and lets the lock held go; one the browser
# grants after this goes at once. A lock let go is forgotten at once, not when
# the browser says it went: play resumed in the next frame asks again.
const RELEASE_SCRIPT := "window.tiamatScreenWanted = false; if (window.tiamatScreenLock && window.tiamatScreenLock !== 'asking') { window.tiamatScreenLock.release(); window.tiamatScreenLock = null; }"

# The callback the browser answers through, kept while it may answer.
var _answer: JavaScriptObject
var _answered := false

## Whether the screen can be kept on this way: the game runs in a browser.
static func is_supported() -> bool:
	return OS.has_feature("web")

## Keeps the screen on while the game is played (`on`), or lets it sleep.
## True when the browser was asked to keep it on.
func keep(on: bool) -> bool:
	if not is_supported():
		return false
	if not on:
		JavaScriptBridge.eval(RELEASE_SCRIPT)
		return false
	if _answer == null:
		_answer = JavaScriptBridge.create_callback(_on_answer)
		JavaScriptBridge.get_interface("window").set("tiamatScreenKept", _answer)
	return str(JavaScriptBridge.eval(KEEP_SCRIPT)) == "asked"

func _on_answer(arguments: Array) -> void:
	if _answered:
		return
	_answered = true
	GameDiagnostics.record("screen_kept_on", str(arguments[0]) if not arguments.is_empty() else REFUSED)
