extends Node

const SAVE_PATH := "user://save.cfg"
const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_BINDINGS := {
	"pause_game": KEY_P,
	"move_up": KEY_W,
	"move_down": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"run": KEY_ENTER,
	"interact": KEY_E,
}
const MOVEMENT_ARROW_KEYS := {
	"move_up": KEY_UP,
	"move_down": KEY_DOWN,
	"move_left": KEY_LEFT,
	"move_right": KEY_RIGHT,
}


func _ready() -> void:
	apply_saved_settings()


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
	for action_variant in DEFAULT_BINDINGS.keys():
		var action_name: String = str(action_variant)
		_apply_binding(action_name, get_binding_keycode(action_name))


func get_pause_keycode() -> int:
	return get_binding_keycode("pause_game")


func get_binding_keycode(action_name: String) -> int:
	if not DEFAULT_BINDINGS.has(action_name):
		return KEY_NONE
	var settings_file := ConfigFile.new()
	if settings_file.load(SETTINGS_PATH) != OK:
		return int(DEFAULT_BINDINGS[action_name])
	var config_key := "pause_keycode" if action_name == "pause_game" else "%s_keycode" % action_name
	return int(settings_file.get_value("controls", config_key, DEFAULT_BINDINGS[action_name]))


func get_pause_key_name() -> String:
	return OS.get_keycode_string(get_pause_keycode())


func set_pause_keycode(keycode: int) -> void:
	set_binding_keycode("pause_game", keycode)


func get_binding_key_name(action_name: String) -> String:
	return OS.get_keycode_string(get_binding_keycode(action_name))


func get_binding_conflict(action_name: String, keycode: int) -> String:
	for action_variant in DEFAULT_BINDINGS.keys():
		var other_action: String = str(action_variant)
		if other_action != action_name and get_binding_keycode(other_action) == keycode:
			return other_action
	for movement_action_variant in MOVEMENT_ARROW_KEYS.keys():
		var movement_action: String = str(movement_action_variant)
		if movement_action != action_name and int(MOVEMENT_ARROW_KEYS[movement_action]) == keycode:
			return movement_action
	return ""


func set_binding_keycode(action_name: String, keycode: int) -> bool:
	if not DEFAULT_BINDINGS.has(action_name) or keycode == KEY_NONE:
		return false
	if get_binding_conflict(action_name, keycode) != "":
		return false
	var settings_file := ConfigFile.new()
	settings_file.load(SETTINGS_PATH)
	var config_key := "pause_keycode" if action_name == "pause_game" else "%s_keycode" % action_name
	settings_file.set_value("controls", config_key, keycode)
	if settings_file.save(SETTINGS_PATH) != OK:
		return false
	_apply_binding(action_name, keycode)
	return true


func reset_keybinds() -> void:
	var settings_file := ConfigFile.new()
	settings_file.load(SETTINGS_PATH)
	for action_variant in DEFAULT_BINDINGS.keys():
		var action_name: String = str(action_variant)
		var config_key := "pause_keycode" if action_name == "pause_game" else "%s_keycode" % action_name
		settings_file.set_value("controls", config_key, DEFAULT_BINDINGS[action_name])
		_apply_binding(action_name, int(DEFAULT_BINDINGS[action_name]))
	settings_file.save(SETTINGS_PATH)


func _apply_fullscreen(enabled: bool) -> void:
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)


func _apply_binding(action_name: String, keycode: int) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	InputMap.action_erase_events(action_name)
	_add_key_event(action_name, keycode)
	if MOVEMENT_ARROW_KEYS.has(action_name):
		var arrow_keycode: int = int(MOVEMENT_ARROW_KEYS[action_name])
		if arrow_keycode != keycode:
			_add_key_event(action_name, arrow_keycode)


func _add_key_event(action_name: String, keycode: int) -> void:
	var key_event := InputEventKey.new()
	key_event.physical_keycode = keycode
	InputMap.action_add_event(action_name, key_event)
