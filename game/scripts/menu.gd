extends Control

const LEVEL_SCENE := "res://game/scenes/level.tscn"
const MAIN_MENU_SCENE := "res://game/scenes/main.tscn"
const BINDING_ROWS := [
	["Pause", "pause_game"],
	["Move Up", "move_up"],
	["Move Down", "move_down"],
	["Move Left", "move_left"],
	["Move Right", "move_right"],
	["Run", "run"],
	["Interact", "interact"],
]

@export_enum("main", "pause") var context := "main"

var screen_root: Control
var current_screen := ""
var is_listening_for_key := false
var listening_action := ""
var binding_buttons: Dictionary = {}
var binding_status_label: Label
var focus_controls: Array[Control] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var background := ColorRect.new()
	background.color = Color("090d14") if context == "main" else Color(0.035, 0.047, 0.067, 0.86)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	screen_root = Control.new()
	screen_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen_root)
	if context == "main":
		_show_main_menu()
	else:
		visible = false


func _input(event: InputEvent) -> void:
	if is_listening_for_key and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_cancel_key_binding()
		else:
			var new_keycode: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			var conflicting_action: String = SaveManager.get_binding_conflict(listening_action, new_keycode)
			if conflicting_action != "":
				_set_binding_status("%s is already assigned to %s." % [OS.get_keycode_string(new_keycode), _binding_label(conflicting_action)], Color("f2b879"))
			elif SaveManager.set_binding_keycode(listening_action, new_keycode):
				_set_binding_status("%s saved." % _binding_label(listening_action), Color("75d9c5"))
			else:
				_set_binding_status("That key could not be saved.", Color("f2b879"))
			is_listening_for_key = false
			_update_binding_button(listening_action)
		get_viewport().set_input_as_handled()
		return

	if not visible or focus_controls.is_empty() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed("move_up"):
		_move_focus(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("move_down"):
		_move_focus(1)
		get_viewport().set_input_as_handled()


func _move_focus(direction: int) -> void:
	var current_focus := get_viewport().gui_get_focus_owner()
	var current_index := focus_controls.find(current_focus)
	if current_index < 0:
		current_index = 0 if direction > 0 else focus_controls.size() - 1
	else:
		current_index = posmod(current_index + direction, focus_controls.size())
	focus_controls[current_index].grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if context == "pause" and get_tree().paused and event.is_action_pressed("pause_game"):
		resume_game()
		get_viewport().set_input_as_handled()
	elif context == "pause" and event.is_action_pressed("ui_cancel"):
		if not visible:
			open_pause_menu()
		elif current_screen == "pause":
			resume_game()
		else:
			_go_back()
		get_viewport().set_input_as_handled()
	elif context == "main" and current_screen != "main" and event.is_action_pressed("ui_cancel"):
		_go_back()
		get_viewport().set_input_as_handled()


func open_pause_menu() -> void:
	if context != "pause":
		return
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("cache_results_focus"):
		scene.cache_results_focus()
	get_tree().paused = true
	visible = true
	_show_pause_menu()


func resume_game() -> void:
	is_listening_for_key = false
	get_tree().paused = false
	visible = false
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("restore_results_focus"):
		scene.call_deferred("restore_results_focus")


func _show_main_menu() -> void:
	current_screen = "main"
	_clear_screen()
	var column := _make_column()
	column.add_child(_make_label("SLURPERPIN", 34, Color("dce8f5")))
	column.add_child(_make_label("See the level. Plan the run.", 15, Color("8292a8")))
	_add_spacer(column, 18)
	_add_button(column, "Start Game", _start_game)
	if SaveManager.has_save():
		_add_button(column, "Continue", _continue_game)
	_add_button(column, "Settings", _show_settings)
	_add_button(column, "Exit to Desktop", _exit_game)


func _show_pause_menu() -> void:
	current_screen = "pause"
	is_listening_for_key = false
	_clear_screen()
	var column := _make_column()
	column.add_child(_make_label("PAUSED", 30, Color("dce8f5")))
	_add_spacer(column, 16)
	_add_button(column, "Continue", resume_game)
	_add_button(column, "Settings", _show_settings)
	_add_button(column, "Exit to Main Menu", _exit_to_main_menu)
	_add_button(column, "Exit to Desktop", _exit_game)


func _show_settings() -> void:
	current_screen = "settings"
	is_listening_for_key = false
	_clear_screen()
	var column := _make_column()
	column.add_child(_make_label("SETTINGS", 30, Color("dce8f5")))
	_add_spacer(column, 14)

	var fullscreen := CheckButton.new()
	fullscreen.text = "Fullscreen"
	fullscreen.button_pressed = SaveManager.is_fullscreen()
	fullscreen.custom_minimum_size = Vector2(360, 44)
	fullscreen.add_theme_font_size_override("font_size", 16)
	fullscreen.toggled.connect(SaveManager.set_fullscreen)
	column.add_child(fullscreen)
	_register_focus_control(fullscreen)

	_add_button(column, "Keybinds", _show_keybinds)
	_add_spacer(column, 14)
	_add_button(column, "Back", _go_back)


func _show_keybinds() -> void:
	current_screen = "keybinds"
	is_listening_for_key = false
	listening_action = ""
	_clear_screen()
	var column := _make_column()
	column.add_theme_constant_override("separation", 6)
	column.add_child(_make_label("KEYBINDS", 30, Color("dce8f5")))
	_add_spacer(column, 2)
	for row in BINDING_ROWS:
		_add_keybind_row(column, str(row[0]), str(row[1]))

	binding_status_label = _make_label("", 12, Color("8292a8"))
	binding_status_label.custom_minimum_size = Vector2(360, 18)
	column.add_child(binding_status_label)
	var reset_button := _add_button(column, "Reset Defaults", _reset_keybinds)
	reset_button.custom_minimum_size.y = 40
	_add_spacer(column, 4)
	var back_button := _add_button(column, "Back", _go_back)
	back_button.custom_minimum_size.y = 40
	_show_existing_binding_conflict()


func _add_keybind_row(column: VBoxContainer, label_text: String, action_name: String) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(360, 36)
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)

	var action_label := _make_label(label_text, 14, Color("a8b6c9"))
	action_label.custom_minimum_size = Vector2(212, 36)
	action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	action_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(action_label)

	var key_button := Button.new()
	key_button.custom_minimum_size = Vector2(138, 36)
	key_button.add_theme_font_size_override("font_size", 14)
	key_button.pressed.connect(_begin_key_binding.bind(action_name))
	row.add_child(key_button)
	binding_buttons[action_name] = key_button
	_register_focus_control(key_button)
	_update_binding_button(action_name)


func _make_column() -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_root.add_child(center)

	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(360, 0)
	column.add_theme_constant_override("separation", 12)
	center.add_child(column)
	return column


func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _add_button(column: VBoxContainer, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(360, 48)
	button.add_theme_font_size_override("font_size", 16)
	button.pressed.connect(action)
	column.add_child(button)
	_register_focus_control(button)
	return button


func _register_focus_control(control: Control) -> void:
	control.focus_mode = Control.FOCUS_ALL
	var focus_style := StyleBoxFlat.new()
	focus_style.bg_color = Color("75d9c5", 0.08)
	focus_style.border_color = Color("75d9c5", 0.8)
	focus_style.set_border_width_all(2)
	focus_style.set_corner_radius_all(8)
	control.add_theme_stylebox_override("focus", focus_style)
	if not focus_controls.is_empty():
		var previous: Control = focus_controls.back()
		previous.focus_neighbor_bottom = previous.get_path_to(control)
		control.focus_neighbor_top = control.get_path_to(previous)
	focus_controls.append(control)
	if focus_controls.size() == 1:
		control.call_deferred("grab_focus")
	elif focus_controls.size() > 1:
		var first: Control = focus_controls.front()
		var last: Control = focus_controls.back()
		first.focus_neighbor_top = first.get_path_to(last)
		last.focus_neighbor_bottom = last.get_path_to(first)


func _add_spacer(column: VBoxContainer, height: float) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	column.add_child(spacer)


func _clear_screen() -> void:
	focus_controls.clear()
	binding_buttons.clear()
	binding_status_label = null
	for child in screen_root.get_children():
		child.queue_free()


func _start_game() -> void:
	SaveManager.start_new_game()
	get_tree().change_scene_to_file(LEVEL_SCENE)


func _continue_game() -> void:
	get_tree().change_scene_to_file(LEVEL_SCENE)


func _begin_key_binding(action_name: String) -> void:
	is_listening_for_key = true
	listening_action = action_name
	_update_binding_button(action_name)
	_set_binding_status("Press a key. Escape cancels.", Color("8292a8"))


func _cancel_key_binding() -> void:
	is_listening_for_key = false
	_update_binding_button(listening_action)
	_set_binding_status("Binding unchanged.", Color("8292a8"))


func _update_binding_button(action_name: String) -> void:
	var button := binding_buttons.get(action_name) as Button
	if not is_instance_valid(button):
		return
	button.text = "Press a key" if is_listening_for_key and action_name == listening_action else SaveManager.get_binding_key_name(action_name)


func _reset_keybinds() -> void:
	is_listening_for_key = false
	listening_action = ""
	SaveManager.reset_keybinds()
	for action_variant in binding_buttons.keys():
		_update_binding_button(str(action_variant))
	_set_binding_status("Default bindings restored.", Color("75d9c5"))


func _binding_label(action_name: String) -> String:
	if action_name == "undo":
		return "Undo"
	for row in BINDING_ROWS:
		if str(row[1]) == action_name:
			return str(row[0])
	return action_name


func _set_binding_status(message: String, color: Color) -> void:
	if is_instance_valid(binding_status_label):
		binding_status_label.text = message
		binding_status_label.add_theme_color_override("font_color", color)


func _show_existing_binding_conflict() -> void:
	for row in BINDING_ROWS:
		var action_name: String = str(row[1])
		var keycode: int = SaveManager.get_binding_keycode(action_name)
		var conflicting_action: String = SaveManager.get_binding_conflict(action_name, keycode)
		if conflicting_action != "":
			_set_binding_status("%s and %s both use %s. Rebind one." % [_binding_label(action_name), _binding_label(conflicting_action), OS.get_keycode_string(keycode)], Color("f2b879"))
			return


func _go_back() -> void:
	if current_screen == "keybinds":
		_show_settings()
	elif context == "pause":
		_show_pause_menu()
	else:
		_show_main_menu()


func _exit_game() -> void:
	get_tree().quit()


func _exit_to_main_menu() -> void:
	var level := get_tree().current_scene
	if level != null and level.has_method("save_progress"):
		level.save_progress()
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
