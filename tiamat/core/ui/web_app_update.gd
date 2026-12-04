class_name WebAppUpdate
extends Timer

## The newer version of a web game installed as an app (a progressive web
## app). Its service worker keeps the version the player opened until every
## page of the game has closed, and a phone may keep the page open for weeks:
## a newer version the browser has found waits beside it all that while. The
## title screen holds one of these. On the web it asks the browser, as it
## starts, to look for a newer version (a browser looks on its own only now
## and then), then every `POLL_SECONDS` whether one waits, and says so with
## `update_waiting` (at each ask, until it is stopped). `start_update()` lets
## the waiting version take over and opens this page of the game again in it;
## another page of the game, mid-play, plays on in the version it opened.
## It asks the browser itself rather than trusting
## `JavaScriptBridge.pwa_update_available`, which misses a version the
## browser found while the page was still loading. Off the web, or in a
## browser without service workers, it does nothing.

## A newer version waits; the game opens in it after `start_update()`.
signal update_waiting

const POLL_SECONDS := 3.0
# Looks for a newer version once: a page left open for days looks for none.
# A browser with no network, or a host without the worker, finds none.
const LOOK_SCRIPT := "if (navigator.serviceWorker) navigator.serviceWorker.getRegistration().then((r) => r && r.update()).catch(() => {});"
# "waiting" when a newer version waits beside the running one, as the last
# ask found (an ask resolves after the call returns, so its answer reaches
# the next). Text, since the engine brings a JavaScript boolean back as a
# whole number, which never equals `true`.
const ASK_SCRIPT := "(() => { if (!navigator.serviceWorker) return ''; navigator.serviceWorker.getRegistration().then((r) => { window.tiamatUpdateWaiting = Boolean(r && r.active && r.waiting); }).catch(() => {}); return window.tiamatUpdateWaiting === true ? 'waiting' : ''; })()"
# The waiting worker takes the pages of the game over (`claim`, a message
# Godot's worker takes), and this page opens again in it once it has. Not
# `update`, which `JavaScriptBridge.pwa_update()` sends: the worker then
# opens every page of the game again, another one mid-play among them. The
# worker waits only with the whole newer version kept (tools/export.js), so
# it takes over with no network too.
const UPDATE_SCRIPT := "if (navigator.serviceWorker) navigator.serviceWorker.getRegistration().then((r) => { if (!r || !r.waiting) return; navigator.serviceWorker.addEventListener('controllerchange', () => location.reload(), { once: true }); r.waiting.postMessage('claim'); }).catch(() => {});"

## Whether the game can update this way: it runs in a browser.
static func is_supported() -> bool:
	return OS.has_feature("web")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not is_supported():
		return
	wait_time = POLL_SECONDS
	timeout.connect(_ask)
	JavaScriptBridge.eval(LOOK_SCRIPT)
	_ask()
	start()

## Lets the waiting version take over, and opens this page of the game again
## in it. Nothing happens when none waits.
func start_update() -> void:
	stop()
	if is_supported():
		JavaScriptBridge.eval(UPDATE_SCRIPT)

func _ask() -> void:
	if str(JavaScriptBridge.eval(ASK_SCRIPT)) == "waiting":
		update_waiting.emit()
