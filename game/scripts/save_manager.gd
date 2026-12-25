extends Node

const SAVE_PATH := "user://save.cfg"
const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_PAUSE_KEY := KEY_P


func _ready() -> void:
	_apply_pause_key(get_pause_keycode())


func has_save() -> bool:
	var save_file := ConfigFile.new()
	return save_file.load(SAVE_PATH) == OK and save_file.has_section_key("level", "elapsed")


func start_new_game() -> void:
	save_level_progress(0.0, false)


func get_level_progress() -> Dictionary:
	var save_file := ConfigFile.new()
	if save_file.load(SAVE_PATH) != OK:
		return {"elapsed": 0.0, "completed": false}
	return {
		"elapsed": float(save_file.get_value("level", "elapsed", 0.0)),
		"completed": bool(save_file.get_value("level", "completed", false)),
	}


func save_level_progress(time_elapsed: float, is_completed: bool) -> void:
	var save_file := ConfigFile.new()
	save_file.set_value("level", "elapsed", time_elapsed)
	save_file.set_value("level", "completed", is_completed)
	save_file.save(SAVE_PATH)


func is_fullscreen() -> bool:
	var settings_file := ConfigFile.new()
	if settings_file.load(SETTINGS_PATH) != OK:
		return false
	return bool(settings_file.get_value("display", "fullscreen", false))


func set_fullscreen(enabled: bool) -> void:
	var settings_file := ConfigFile.new()
	settings_file.load(SETTINGS_PATH)
	settings_file.set_value("display", "fullscreen", enabled)
	settings_file.save(SETTINGS_PATH)
	_apply_fullscreen(enabled)


func apply_saved_settings() -> void:
	_apply_fullscreen(is_fullscreen())
	_apply_pause_key(get_pause_keycode())


func get_pause_keycode() -> int:
	var settings_file := ConfigFile.new()
	if settings_file.load(SETTINGS_PATH) != OK:
		return DEFAULT_PAUSE_KEY
	return int(settings_file.get_value("controls", "pause_keycode", DEFAULT_PAUSE_KEY))


func get_pause_key_name() -> String:
	return OS.get_keycode_string(get_pause_keycode())


func set_pause_keycode(keycode: int) -> void:
	if keycode == KEY_NONE:
		return
	var settings_file := ConfigFile.new()
	settings_file.load(SETTINGS_PATH)
	settings_file.set_value("controls", "pause_keycode", keycode)
	settings_file.save(SETTINGS_PATH)
	_apply_pause_key(keycode)


func reset_keybinds() -> void:
	set_pause_keycode(DEFAULT_PAUSE_KEY)


func _apply_fullscreen(enabled: bool) -> void:
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)


func _apply_pause_key(keycode: int) -> void:
	if not InputMap.has_action("pause_game"):
		InputMap.add_action("pause_game")
	InputMap.action_erase_events("pause_game")
	var pause_event := InputEventKey.new()
	pause_event.physical_keycode = keycode
	InputMap.action_add_event("pause_game", pause_event)
