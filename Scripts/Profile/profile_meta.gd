## Session bookkeeping and free-form flags (tutorial seen, rated app, ...).
## Also measures how long the game did not run, for offline earnings: between
## two launches and while a phone keeps the app suspended in the background.
##
## Dependencies: Global autoload
class_name ProfileMeta
extends ProfileModule

var first_launch_unix: int = 0
var last_seen_unix: int = 0
var session_count: int = 0
var total_play_seconds: float = 0.0
## Seconds the game did not run that nobody has paid for yet: since the
## previous session, plus every stay in the background. Idle games take them
## with [method take_offline_seconds].
var offline_seconds: int = 0
var flags: Dictionary[StringName, int] = {}

## When the app went to the background (0 = it is in front).
var _left_unix: int = 0
var _play_seconds_when_left: float = 0.0


func get_save_key() -> StringName:
	return &"meta"


func to_dict() -> Dictionary:
	last_seen_unix = Global.unix_now()
	return {
		"first_launch_unix": first_launch_unix,
		"last_seen_unix": last_seen_unix,
		"session_count": session_count,
		"total_play_seconds": total_play_seconds,
		"flags": flags,
	}


func from_dict(data: Dictionary) -> void:
	first_launch_unix = int(data.get("first_launch_unix", Global.unix_now()))
	last_seen_unix = int(data.get("last_seen_unix", 0))
	session_count = int(data.get("session_count", 0))
	total_play_seconds = float(data.get("total_play_seconds", 0.0))
	flags = to_int_dictionary(data.get("flags", {}))


func reset() -> void:
	first_launch_unix = Global.unix_now()
	last_seen_unix = 0
	session_count = 0
	total_play_seconds = 0.0
	offline_seconds = 0
	flags = {}
	_left_unix = 0


## Called once by Profile after loading.
func begin_session() -> void:
	var now_unix: int = Global.unix_now()
	offline_seconds = maxi(0, now_unix - last_seen_unix) if last_seen_unix > 0 else 0
	session_count += 1
	last_seen_unix = now_unix
	mark_dirty()


## The app went to the background. Phones report this twice (focus lost, then
## paused); only the first one counts.
func begin_absence() -> void:
	if _left_unix > 0:
		return
	_left_unix = Global.unix_now()
	_play_seconds_when_left = total_play_seconds


## The app is back: adds the time it stood still to [member offline_seconds].
## Where the game keeps running without focus (desktop), that time was played
## and is not counted.
func end_absence() -> void:
	if _left_unix == 0:
		return
	var played_seconds: int = ceili(total_play_seconds - _play_seconds_when_left)
	offline_seconds += maxi(0, Global.unix_now() - _left_unix - played_seconds)
	_left_unix = 0


## Returns the unpaid offline seconds and clears them, so each is paid once.
func take_offline_seconds() -> int:
	var taken_seconds: int = offline_seconds
	offline_seconds = 0
	return taken_seconds


func is_first_session() -> bool:
	return session_count <= 1


func has_flag(flag_id: StringName) -> bool:
	return flags.get(flag_id, 0) != 0


func set_flag(flag_id: StringName, enabled: bool = true) -> void:
	flags[flag_id] = 1 if enabled else 0
	mark_dirty()
