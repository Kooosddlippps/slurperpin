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
var settings_cache := ConfigFile.new()


func _ready() -> void:
	settings_cache = _load_config(SETTINGS_PATH)
	apply_saved_settings()
	_reset_first_handmade_stats_once()


func _reset_first_handmade_stats_once() -> void:
	const stats_path := "user://level_stats.cfg"
	var stats_file := _load_config(stats_path)
	if bool(stats_file.get_value("meta", "handmade_levels_v1_reset", false)):
		return
	for level_number in range(1, 6):
		var section := "level_%02d" % level_number
		for key in ["runs", "high_scores", "thumbs_up", "thumbs_down", "rating"]:
			if stats_file.has_section_key(section, key):
				stats_file.erase_section_key(section, key)
	stats_file.set_value("meta", "handmade_levels_v1_reset", true)
	_save_config(stats_file, stats_path)


func _load_config(path: String) -> ConfigFile:
	var config := ConfigFile.new()
	var load_error := config.load(path)
	if load_error == OK or load_error == ERR_FILE_NOT_FOUND:
		return config
	var absolute_path := ProjectSettings.globalize_path(path)
	var backup_path := "%s.corrupt-%d.bak" % [absolute_path, int(Time.get_unix_time_from_system())]
	var backup_error := DirAccess.copy_absolute(absolute_path, backup_path)
	if backup_error != OK:
		push_warning("Could not back up damaged config %s (error %d)." % [path, backup_error])
	else:
		push_warning("Damaged config %s was backed up to %s." % [path, backup_path])
	return ConfigFile.new()


func _save_config(config: ConfigFile, path: String) -> bool:
	var save_error := config.save(path)
	if save_error != OK:
		push_warning("Could not save config %s (error %d)." % [path, save_error])
		return false
	return true


func has_save() -> bool:
	var save_file := _load_config(SAVE_PATH)
	return save_file.has_section_key("campaign", "current_level") and not bool(save_file.get_value("campaign", "completed", false))


func start_new_game() -> void:
	var save_file := _load_config(SAVE_PATH)
	save_file.set_value("campaign", "current_level", 1)
	save_file.set_value("campaign", "completed", false)
	save_file.set_value("level", "completed", false)
	_save_config(save_file, SAVE_PATH)


func get_current_level() -> int:
	var save_file := _load_config(SAVE_PATH)
	return maxi(1, int(save_file.get_value("campaign", "current_level", 1)))


func set_current_level(level_number: int) -> void:
	var save_file := _load_config(SAVE_PATH)
	save_file.set_value("campaign", "current_level", maxi(1, level_number))
	save_file.set_value("campaign", "completed", false)
	save_file.set_value("level", "completed", false)
	_save_config(save_file, SAVE_PATH)


func advance_campaign(level_number: int, level_count: int) -> void:
	var save_file := _load_config(SAVE_PATH)
	if level_number < level_count:
		save_file.set_value("campaign", "current_level", level_number + 1)
		save_file.set_value("campaign", "completed", false)
	else:
		save_file.set_value("campaign", "completed", true)
	_save_config(save_file, SAVE_PATH)


func save_level_progress(is_completed: bool) -> void:
	var save_file := _load_config(SAVE_PATH)
	save_file.set_value("level", "completed", is_completed)
	_save_config(save_file, SAVE_PATH)


func record_level_result(level_number: int, run_stats: Dictionary) -> void:
	var stats_file := _load_config("user://level_stats.cfg")
	var section := "level_%02d" % level_number
	var runs: Array = stats_file.get_value(section, "runs", [])
	runs.append(run_stats.duplicate(true))
	if runs.size() > 100:
		runs.pop_front()
	stats_file.set_value(section, "runs", runs)
	if bool(run_stats.get("completed", false)):
		var high_scores: Array = stats_file.get_value(section, "high_scores", [])
		high_scores.append(run_stats.duplicate(true))
		high_scores.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var score_a := int(a.get("score", 0))
			var score_b := int(b.get("score", 0))
			if score_a == score_b:
				return int(a.get("attempt", 1)) < int(b.get("attempt", 1))
			return score_a > score_b
		)
		while high_scores.size() > 5:
			high_scores.pop_back()
		stats_file.set_value(section, "high_scores", high_scores)
	_save_config(stats_file, "user://level_stats.cfg")


func rate_level(level_number: int, liked: bool) -> void:
	var stats_file := _load_config("user://level_stats.cfg")
	var section := "level_%02d" % level_number
	var old_rating := int(stats_file.get_value(section, "rating", 0))
	var new_rating := 1 if liked else -1
	if old_rating == new_rating:
		return
	if old_rating == 1:
		stats_file.set_value(section, "thumbs_up", maxi(0, int(stats_file.get_value(section, "thumbs_up", 0)) - 1))
	elif old_rating == -1:
		stats_file.set_value(section, "thumbs_down", maxi(0, int(stats_file.get_value(section, "thumbs_down", 0)) - 1))
	var key := "thumbs_up" if liked else "thumbs_down"
	stats_file.set_value(section, key, int(stats_file.get_value(section, key, 0)) + 1)
	stats_file.set_value(section, "rating", new_rating)
	_save_config(stats_file, "user://level_stats.cfg")


func get_level_stats(level_number: int) -> Dictionary:
	var stats_file := _load_config("user://level_stats.cfg")
	var section := "level_%02d" % level_number
	return {
		"runs": stats_file.get_value(section, "runs", []),
		"high_scores": stats_file.get_value(section, "high_scores", []),
		"thumbs_up": int(stats_file.get_value(section, "thumbs_up", 0)),
		"thumbs_down": int(stats_file.get_value(section, "thumbs_down", 0)),
		"rating": int(stats_file.get_value(section, "rating", 0)),
	}


func is_fullscreen() -> bool:
	return bool(settings_cache.get_value("display", "fullscreen", false))


func set_fullscreen(enabled: bool) -> void:
	settings_cache.set_value("display", "fullscreen", enabled)
	_save_config(settings_cache, SETTINGS_PATH)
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
	var config_key := "pause_keycode" if action_name == "pause_game" else "%s_keycode" % action_name
	return int(settings_cache.get_value("controls", config_key, DEFAULT_BINDINGS[action_name]))


func get_pause_key_name() -> String:
	return OS.get_keycode_string(get_pause_keycode())


func get_binding_key_name(action_name: String) -> String:
	return OS.get_keycode_string(get_binding_keycode(action_name))


func get_binding_conflict(action_name: String, keycode: int) -> String:
	if keycode == KEY_BACKSPACE:
		return "undo"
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
	var settings_file := settings_cache
	var config_key := "pause_keycode" if action_name == "pause_game" else "%s_keycode" % action_name
	settings_file.set_value("controls", config_key, keycode)
	if not _save_config(settings_file, SETTINGS_PATH):
		return false
	settings_cache = settings_file
	_apply_binding(action_name, keycode)
	return true


func reset_keybinds() -> void:
	var settings_file := settings_cache
	for action_variant in DEFAULT_BINDINGS.keys():
		var action_name: String = str(action_variant)
		var config_key := "pause_keycode" if action_name == "pause_game" else "%s_keycode" % action_name
		settings_file.set_value("controls", config_key, DEFAULT_BINDINGS[action_name])
		_apply_binding(action_name, int(DEFAULT_BINDINGS[action_name]))
	_save_config(settings_file, SETTINGS_PATH)
	settings_cache = settings_file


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
