extends Control

const LEVEL_SCENE := "res://game/scenes/level.tscn"

var screen_root: Control


func _ready() -> void:
	SaveManager.apply_saved_settings()
	var background := ColorRect.new()
	background.color = Color("090d14")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	screen_root = Control.new()
	screen_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen_root)
	_show_main_menu()


func _show_main_menu() -> void:
	_clear_screen()
	var column := _make_column()
	var title := _make_label("SLURPERPIN", 34, Color("dce8f5"))
	column.add_child(title)
	var subtitle := _make_label("One level. No input required.", 15, Color("8292a8"))
	column.add_child(subtitle)
	_add_spacer(column, 18)
	_add_button(column, "Start New Game", _start_new_game)
	var continue_button := _add_button(column, "Continue Saved Game", _continue_game)
	continue_button.disabled = not SaveManager.has_save()
	_add_button(column, "Settings", _show_settings)
	_add_button(column, "Exit", _exit_game)


func _show_settings() -> void:
	_clear_screen()
	var column := _make_column()
	column.add_child(_make_label("SETTINGS", 30, Color("dce8f5")))
	column.add_child(_make_label("Display", 15, Color("8292a8")))
	_add_spacer(column, 16)

	var fullscreen := CheckButton.new()
	fullscreen.text = "Fullscreen"
	fullscreen.button_pressed = SaveManager.is_fullscreen()
	fullscreen.custom_minimum_size = Vector2(340, 44)
	fullscreen.add_theme_font_size_override("font_size", 16)
	fullscreen.toggled.connect(SaveManager.set_fullscreen)
	column.add_child(fullscreen)

	_add_spacer(column, 18)
	_add_button(column, "Back", _show_main_menu)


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


func _start_new_game() -> void:
	SaveManager.start_new_game()
	get_tree().change_scene_to_file(LEVEL_SCENE)


func _continue_game() -> void:
	if SaveManager.has_save():
		get_tree().change_scene_to_file(LEVEL_SCENE)


func _exit_game() -> void:
	get_tree().quit()
