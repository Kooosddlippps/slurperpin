extends Node2D

const LEVEL_DURATION := 18.0
var elapsed := 0.0
var completed := false
var save_timer := 0.0

@onready var pause_menu: Control = $CanvasLayer/PauseMenu


func _process(delta: float) -> void:
	if completed:
		return

	elapsed = minf(elapsed + delta, LEVEL_DURATION)
	save_timer += delta
	if elapsed >= LEVEL_DURATION:
		completed = true
		SaveManager.save_level_progress(elapsed, true)
	elif save_timer >= 1.0:
		save_timer = 0.0
		SaveManager.save_level_progress(elapsed, false)
	queue_redraw()


func _ready() -> void:
	var progress := SaveManager.get_level_progress()
	elapsed = clampf(float(progress.get("elapsed", 0.0)), 0.0, LEVEL_DURATION)
	completed = bool(progress.get("completed", false)) or elapsed >= LEVEL_DURATION
	if completed:
		elapsed = LEVEL_DURATION
		SaveManager.save_level_progress(elapsed, true)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed("pause_game") or event.is_action_pressed("ui_cancel"):
		SaveManager.save_level_progress(elapsed, completed)
		pause_menu.open_pause_menu()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	var size := get_viewport_rect().size
	var center_y := size.y * 0.53
	var start := Vector2(size.x * 0.14, center_y)
	var finish := Vector2(size.x * 0.86, center_y)
	var progress := clampf(elapsed / LEVEL_DURATION, 0.0, 1.0)
	var marker := start.lerp(finish, progress)

	draw_rect(Rect2(Vector2.ZERO, size), Color("090d14"))
	_draw_grid(size)

	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(72, 82), "SLURPERPIN", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("91a2ba"))
	draw_string(font, Vector2(72, 116), "LEVEL 01", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("5c6b81"))

	var line_color := Color("283448")
	draw_line(start, finish, line_color, 4.0, true)
	draw_line(start, marker, Color("75d9c5"), 4.0, true)
	draw_circle(start, 7.0, Color("91a2ba"))
	draw_circle(finish, 9.0, Color("75d9c5"))
	draw_circle(marker, 12.0, Color("b5f5e8"))
	draw_circle(marker, 18.0, Color("75d9c5", 0.16))

	var status := "THE LEVEL IS MOVING ON ITS OWN"
	var status_color := Color("a8b6c9")
	if completed:
		status = "LEVEL COMPLETE"
		status_color = Color("75d9c5")

	draw_string(font, Vector2(72, size.y - 106), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, status_color)
	draw_string(font, Vector2(72, size.y - 76), "No input required.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("64748b"))
	var input_hint := "Esc: menu  ·  %s: pause" % SaveManager.get_pause_key_name()
	draw_string(font, Vector2(size.x - 72, size.y - 76), input_hint, HORIZONTAL_ALIGNMENT_RIGHT, 240, 13, Color("64748b"))
	draw_rect(Rect2(Vector2(72, size.y - 43), Vector2(size.x - 144, 2)), Color("202b3b"))
	draw_rect(Rect2(Vector2(72, size.y - 43), Vector2((size.x - 144) * progress, 2)), Color("75d9c5"))


func _draw_grid(size: Vector2) -> void:
	var spacing := 48.0
	var grid_color := Color("ffffff", 0.025)
	var x := 0.0
	while x <= size.x:
		draw_line(Vector2(x, 0), Vector2(x, size.y), grid_color, 1.0)
		x += spacing

	var y := 0.0
	while y <= size.y:
		draw_line(Vector2(0, y), Vector2(size.x, y), grid_color, 1.0)
		y += spacing
