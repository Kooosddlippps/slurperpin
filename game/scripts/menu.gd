extends Control

const LEVEL_SCENE := "res://game/scenes/level.tscn"

@export_enum("main", "pause") var context := "main"

var screen_root: Control
var current_screen := ""
var is_listening_for_key := false
var pause_key_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SaveManager.apply_saved_settings()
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


func _unhandled_key_input(event: InputEvent) -> void:
	if is_listening_for_key and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_cancel_key_binding()
		else:
			var new_keycode: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			SaveManager.set_pause_keycode(new_keycode)
			is_listening_for_key = false
			_update_pause_key_button()
		get_viewport().set_input_as_handled()
		return

	if context == "pause" and get_tree().paused and event.is_action_pressed("pause_game"):
		resume_game()
		get_viewport().set_input_as_handled()
	elif context == "pause" and event.is_action_pressed("ui_cancel"):
		if not visible:
			open_pause_menu()
		elif current_screen != "pause":
			_go_back()
		get_viewport().set_input_as_handled()


func open_pause_menu() -> void:
	if context != "pause":
		return
	get_tree().paused = true
	visible = true
	_show_pause_menu()


func resume_game() -> void:
	is_listening_for_key = false
	get_tree().paused = false
	visible = false


func _show_main_menu() -> void:
	current_screen = "main"
	_clear_screen()
	var column := _make_column()
	column.add_child(_make_label("SLURPERPIN", 34, Color("dce8f5")))
	column.add_child(_make_label("One level. No input required.", 15, Color("8292a8")))
	_add_spacer(column, 18)
	_add_button(column, "Start Game", _start_game)
	_add_button(column, "Settings", _show_settings)
	_add_button(column, "Exit", _exit_game)


func _show_pause_menu() -> void:
	current_screen = "pause"
	is_listening_for_key = false
	_clear_screen()
	var column := _make_column()
	column.add_child(_make_label("PAUSED", 30, Color("dce8f5")))
	_add_spacer(column, 16)
	_add_button(column, "Continue", resume_game)
	_add_button(column, "Settings", _show_settings)
	_add_button(column, "Exit", _exit_game)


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

	_add_button(column, "Keybinds", _show_keybinds)
	_add_spacer(column, 14)
	_add_button(column, "Back", _go_back)


func _show_keybinds() -> void:
	current_screen = "keybinds"
	is_listening_for_key = false
	_clear_screen()
	var column := _make_column()
	column.add_child(_make_label("KEYBINDS", 30, Color("dce8f5")))
	column.add_child(_make_label("Pause / un-pause", 15, Color("8292a8")))
	_add_spacer(column, 14)
	pause_key_button = _add_button(column, "", _begin_key_binding)
	_update_pause_key_button()
	_add_button(column, "Reset Defaults", _reset_keybinds)
	_add_spacer(column, 14)
	_add_button(column, "Back", _go_back)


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
	return button


func _add_spacer(column: VBoxContainer, height: float) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	column.add_child(spacer)


func _clear_screen() -> void:
	for child in screen_root.get_children():
		child.free()


func _start_game() -> void:
	SaveManager.start_new_game()
	get_tree().change_scene_to_file(LEVEL_SCENE)


func _begin_key_binding() -> void:
	is_listening_for_key = true
	pause_key_button.text = "Press a key (Esc cancels)"


func _cancel_key_binding() -> void:
	is_listening_for_key = false
	_update_pause_key_button()


func _update_pause_key_button() -> void:
	if is_instance_valid(pause_key_button):
		pause_key_button.text = "Pause: %s" % SaveManager.get_pause_key_name()


func _reset_keybinds() -> void:
	is_listening_for_key = false
	SaveManager.reset_keybinds()
	_update_pause_key_button()


func _go_back() -> void:
	if current_screen == "keybinds":
		_show_settings()
	elif context == "pause":
		_show_pause_menu()
	else:
		_show_main_menu()


func _exit_game() -> void:
	get_tree().quit()
