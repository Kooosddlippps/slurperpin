extends Node2D

enum Phase { PREVIEW, PLAN, PLAYBACK, RETRY, WON }

const LEVEL_DURATION := 18.0
const PREVIEW_SECONDS := 2.5
const PLAN_SECONDS := 12.0
const STEP_SECONDS := 0.42
const RETRY_SECONDS := 1.8
const MAX_ACTIONS := 16
const TILE_SIZE := 48.0
const GRID_ORIGIN := Vector2(264, 104)
const START_CELL := Vector2i(1, 3)
const SWITCH_CELL := Vector2i(2, 1)
const GATE_CELL := Vector2i(4, 3)
const GOAL_CELL := Vector2i(7, 3)
const GRID := [
	"#########",
	"##K######",
	"#..######",
	"#S..L..G#",
	"#.#######",
	"#########",
	"#########",
]

var phase: Phase = Phase.PREVIEW
var phase_timer := PREVIEW_SECONDS
var plan: Array[String] = []
var action_index := 0
var step_timer := STEP_SECONDS
var motion_elapsed := STEP_SECONDS
var player_cell := START_CELL
var motion_from := START_CELL
var motion_to := START_CELL
var gate_open := false
var attempts := 0
var last_result := ""
var has_won := false


func _ready() -> void:
	var progress := SaveManager.get_level_progress()
	has_won = bool(progress.get("completed", false))
	if has_won:
		phase = Phase.WON
		player_cell = GOAL_CELL
		gate_open = true
		last_result = "You saw it through."
	else:
		_start_preview()
	queue_redraw()


func _process(delta: float) -> void:
	match phase:
		Phase.PREVIEW:
			phase_timer -= delta
			if phase_timer <= 0.0:
				_start_planning()
		Phase.PLAN:
			phase_timer -= delta
			if phase_timer <= 0.0:
				_start_playback()
		Phase.PLAYBACK:
			motion_elapsed = minf(motion_elapsed + delta, STEP_SECONDS)
			step_timer -= delta
			if step_timer <= 0.0:
				step_timer += STEP_SECONDS
				_play_next_action()
		Phase.RETRY:
			phase_timer -= delta
			if phase_timer <= 0.0:
				_start_planning()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed("pause_game"):
		get_tree().paused = true
		save_progress()
		get_viewport().set_input_as_handled()
		return
	if phase != Phase.PLAN or not event is InputEventKey or not event.pressed or event.echo:
		return

	var action := ""
	if event.is_action_pressed("move_up"):
		action = "UP"
	elif event.is_action_pressed("move_down"):
		action = "DOWN"
	elif event.is_action_pressed("move_left"):
		action = "LEFT"
	elif event.is_action_pressed("move_right"):
		action = "RIGHT"
	elif event.is_action_pressed("interact"):
		action = "INTERACT"
	elif event.is_action_pressed("run"):
		action = "RUN"
	elif event.keycode == KEY_BACKSPACE:
		action = "UNDO"
	if action == "":
		return
	match action:
		"UNDO":
			if not plan.is_empty():
				plan.pop_back()
		"RUN":
			_start_playback()
		_:
			if plan.size() < MAX_ACTIONS:
				plan.append(action)
	get_viewport().set_input_as_handled()


func save_progress() -> void:
	SaveManager.save_level_progress(LEVEL_DURATION if has_won else 0.0, has_won)


func _start_preview() -> void:
	phase = Phase.PREVIEW
	phase_timer = PREVIEW_SECONDS
	plan.clear()
	player_cell = START_CELL
	motion_from = START_CELL
	motion_to = START_CELL
	motion_elapsed = STEP_SECONDS
	gate_open = false
	last_result = ""


func _start_planning() -> void:
	phase = Phase.PLAN
	phase_timer = PLAN_SECONDS
	plan.clear()
	player_cell = START_CELL
	motion_from = START_CELL
	motion_to = START_CELL
	motion_elapsed = STEP_SECONDS
	gate_open = false


func _start_playback() -> void:
	if phase != Phase.PLAN:
		return
	phase = Phase.PLAYBACK
	attempts += 1
	action_index = 0
	step_timer = STEP_SECONDS
	motion_elapsed = STEP_SECONDS
	player_cell = START_CELL
	motion_from = START_CELL
	motion_to = START_CELL
	gate_open = false
	last_result = ""


func _play_next_action() -> void:
	if action_index >= plan.size():
		_finish_failed_plan("The goal is still ahead. Adjust the plan and try again.")
		return

	var action := plan[action_index]
	action_index += 1
	motion_from = player_cell
	motion_to = player_cell
	motion_elapsed = 0.0
	last_result = _apply_action(action)
	if has_won:
		return
	if action_index >= plan.size():
		_finish_failed_plan("The goal is still ahead. Adjust the plan and try again.")


func _apply_action(action: String) -> String:
	if action == "INTERACT":
		if player_cell == SWITCH_CELL:
			gate_open = true
			return "The route unlocks."
		return "No switch here."

	var direction := Vector2i.ZERO
	match action:
		"UP": direction = Vector2i.UP
		"DOWN": direction = Vector2i.DOWN
		"LEFT": direction = Vector2i.LEFT
		"RIGHT": direction = Vector2i.RIGHT

	var destination := player_cell + direction
	if not _is_walkable(destination):
		return "A wall blocks that step."
	if destination == GATE_CELL and not gate_open:
		return "The gate is locked. Find the switch."

	player_cell = destination
	motion_to = destination
	if player_cell == GOAL_CELL:
		_finish_win()
		return "You made it."
	return ""


func _is_walkable(cell: Vector2i) -> bool:
	if cell.y < 0 or cell.y >= GRID.size() or cell.x < 0 or cell.x >= GRID[cell.y].length():
		return false
	return GRID[cell.y].substr(cell.x, 1) != "#"


func _finish_win() -> void:
	phase = Phase.WON
	has_won = true
	player_cell = GOAL_CELL
	motion_from = GOAL_CELL
	motion_to = GOAL_CELL
	motion_elapsed = STEP_SECONDS
	SaveManager.save_level_progress(LEVEL_DURATION, true)


func _finish_failed_plan(reason: String) -> void:
	phase = Phase.RETRY
	phase_timer = RETRY_SECONDS
	last_result = reason


func _draw() -> void:
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color("090d14"))
	_draw_background_grid(size)
	_draw_header(size)
	_draw_level()
	_draw_planned_path()
	_draw_player()
	_draw_plan(size)
	_draw_footer(size)


func _draw_background_grid(size: Vector2) -> void:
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


func _draw_header(size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(72, 42), "SLURPERPIN   /   THE ROUTE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("91a2ba"))
	var heading := ""
	var detail := ""
	match phase:
		Phase.PREVIEW:
			heading = "STUDY THE ROUTE"
			detail = "Find the switch, open the gate, and reach the exit."
		Phase.PLAN:
			heading = "BUILD YOUR PLAN"
			detail = "%d inputs queued  ·  preview trace follows your entries" % plan.size()
		Phase.PLAYBACK:
			heading = "PLAYBACK"
			detail = "Watch your plan unfold."
		Phase.RETRY:
			heading = "TRY A NEW PLAN"
			detail = last_result
		Phase.WON:
			heading = "YOU SAW IT THROUGH"
			detail = "Your plan carried you to the goal."
	draw_string(font, Vector2(72, 77), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("dce8f5"))
	draw_string(font, Vector2(72, 101), detail, HORIZONTAL_ALIGNMENT_LEFT, 560, 13, Color("8292a8"))
	if phase == Phase.PREVIEW or phase == Phase.PLAN:
		var timer_text := "LOOK  %0.1f" % phase_timer if phase == Phase.PREVIEW else "PLAN  %0.1f" % phase_timer
		draw_string(font, Vector2(size.x - 292, 58), timer_text, HORIZONTAL_ALIGNMENT_RIGHT, 220, 18, Color("75d9c5"))
	elif phase == Phase.PLAYBACK:
		draw_string(font, Vector2(size.x - 292, 58), "STEP  %02d / %02d" % [action_index, plan.size()], HORIZONTAL_ALIGNMENT_RIGHT, 220, 16, Color("75d9c5"))
	elif phase == Phase.RETRY:
		draw_string(font, Vector2(size.x - 292, 58), "ATTEMPT  %02d" % attempts, HORIZONTAL_ALIGNMENT_RIGHT, 220, 16, Color("f2b879"))
	else:
		draw_string(font, Vector2(size.x - 292, 58), "ATTEMPT  %02d" % attempts, HORIZONTAL_ALIGNMENT_RIGHT, 220, 16, Color("75d9c5"))


func _draw_level() -> void:
	for y in range(GRID.size()):
		for x in range(GRID[y].length()):
			var cell := Vector2i(x, y)
			var tile: String = GRID[y].substr(x, 1)
			var rect := _cell_rect(cell)
			if tile == "#":
				draw_rect(rect, Color("172232"))
				draw_rect(rect, Color("26364a", 0.8), false, 1.0)
				continue
			draw_rect(rect, Color("101923"))
			draw_rect(rect, Color("26364a", 0.65), false, 1.0)
			if tile == "K":
				_draw_switch(rect)
			elif tile == "L":
				_draw_gate(rect)
			elif tile == "G":
				_draw_goal(rect)
			elif tile == "S":
				draw_circle(rect.get_center(), 4.0, Color("91a2ba"))
	for cell in _walked_cells():
		draw_circle(_cell_center(cell), 3.0, Color("75d9c5", 0.42))


func _draw_switch(rect: Rect2) -> void:
	var center := rect.get_center()
	draw_rect(Rect2(rect.position + Vector2(9, 9), rect.size - Vector2(18, 18)), Color("26394a"))
	draw_colored_polygon(PackedVector2Array([center + Vector2(0, -11), center + Vector2(11, 0), center + Vector2(0, 11), center + Vector2(-11, 0)]), Color("75d9c5"))
	if gate_open:
		draw_circle(center, 16.0, Color("75d9c5", 0.16))


func _draw_gate(rect: Rect2) -> void:
	var center := rect.get_center()
	if gate_open:
		draw_line(rect.position + Vector2(9, 37), rect.position + Vector2(37, 9), Color("75d9c5"), 4.0)
		draw_circle(center, 17.0, Color("75d9c5", 0.12))
	else:
		draw_rect(Rect2(rect.position + Vector2(8, 7), Vector2(32, 34)), Color("f2b879"))
		for i in range(4):
			draw_line(rect.position + Vector2(11 + i * 8, 10), rect.position + Vector2(11 + i * 8, 38), Color("3b2a22"), 2.0)


func _draw_goal(rect: Rect2) -> void:
	var center := rect.get_center()
	draw_circle(center, 16.0, Color("75d9c5", 0.14))
	draw_arc(center, 13.0, 0.0, TAU, 32, Color("75d9c5"), 3.0, true)
	draw_circle(center, 4.0, Color("dce8f5"))


func _walked_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var cursor := START_CELL
	var unlocked := false
	for i in range(mini(action_index, plan.size())):
		var action := plan[i]
		if action == "INTERACT" and cursor == SWITCH_CELL:
			unlocked = true
		elif action in ["UP", "DOWN", "LEFT", "RIGHT"]:
			var dir := Vector2i.ZERO
			match action:
				"UP": dir = Vector2i.UP
				"DOWN": dir = Vector2i.DOWN
				"LEFT": dir = Vector2i.LEFT
				"RIGHT": dir = Vector2i.RIGHT
			var next := cursor + dir
			if _is_walkable(next) and (next != GATE_CELL or unlocked):
				cursor = next
				cells.append(cursor)
	return cells


func _draw_player() -> void:
	var center: Vector2
	if phase == Phase.PLAN:
		var path := _planned_cells()
		center = _cell_center(path[path.size() - 1])
	else:
		var progress := clampf(motion_elapsed / STEP_SECONDS, 0.0, 1.0)
		center = _cell_center(motion_from).lerp(_cell_center(motion_to), progress)
	var alpha := 0.52 if phase == Phase.PLAN else 1.0
	draw_circle(center + Vector2(0, 4), 14.0, Color("75d9c5", 0.16 * alpha))
	draw_circle(center, 10.0, Color("b5f5e8", alpha))
	draw_circle(center, 4.0, Color("1e5260", alpha))


func _draw_planned_path() -> void:
	if phase != Phase.PLAN or plan.is_empty():
		return
	var path := _planned_cells()
	for i in range(1, path.size()):
		var start := _cell_center(path[i - 1])
		var finish := _cell_center(path[i])
		draw_line(start, finish, Color("75d9c5", 0.58), 3.0, true)
		draw_circle(finish, 5.0, Color("b5f5e8", 0.52))


func _planned_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = [START_CELL]
	var cursor := START_CELL
	var unlocked := false
	for action in plan:
		if action == "INTERACT" and cursor == SWITCH_CELL:
			unlocked = true
		elif action in ["UP", "DOWN", "LEFT", "RIGHT"]:
			var direction := Vector2i.ZERO
			match action:
				"UP": direction = Vector2i.UP
				"DOWN": direction = Vector2i.DOWN
				"LEFT": direction = Vector2i.LEFT
				"RIGHT": direction = Vector2i.RIGHT
			var destination := cursor + direction
			if _is_walkable(destination) and (destination != GATE_CELL or unlocked):
				cursor = destination
				cells.append(cursor)
	return cells


func _draw_plan(size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	if phase == Phase.PLAN or phase == Phase.PREVIEW:
		var queue_label := "YOUR INPUTS" if phase == Phase.PLAN else ""
		if queue_label != "":
			draw_string(font, Vector2(72, 485), queue_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("64748b"))
		var chip_width := 38.0
		var gap := 5.0
		var count := mini(plan.size(), 16)
		var row_width := count * chip_width + maxi(count - 1, 0) * gap
		var start_x := (size.x - row_width) * 0.5
		for i in range(count):
			var rect := Rect2(Vector2(start_x + i * (chip_width + gap), 462), Vector2(chip_width, 34))
			draw_rect(rect, Color("172232"))
			draw_rect(rect, Color("75d9c5", 0.42), false, 1.0)
			draw_string(font, rect.position + Vector2(0, 23), _action_glyph(plan[i]), HORIZONTAL_ALIGNMENT_CENTER, chip_width, 16, Color("dce8f5"))
		if phase == Phase.PREVIEW:
			draw_string(font, Vector2((size.x - 480) * 0.5, 511), "Get ready to enter your route", HORIZONTAL_ALIGNMENT_CENTER, 480, 14, Color("8292a8"))
		elif plan.is_empty():
			draw_string(font, Vector2((size.x - 680) * 0.5, 511), "Arrows / WASD move  ·  E uses switch  ·  Enter starts", HORIZONTAL_ALIGNMENT_CENTER, 680, 14, Color("8292a8"))
		else:
			draw_string(font, Vector2((size.x - 700) * 0.5, 511), "Backspace removes the last input  ·  Enter starts playback", HORIZONTAL_ALIGNMENT_CENTER, 700, 14, Color("8292a8"))
	elif phase == Phase.PLAYBACK:
		draw_string(font, Vector2((size.x - 500) * 0.5, 511), "No more input. Watch the route unfold.", HORIZONTAL_ALIGNMENT_CENTER, 500, 14, Color("8292a8"))
	elif phase == Phase.RETRY:
		draw_string(font, Vector2((size.x - 500) * 0.5, 511), "The plan resets. You get another shot.", HORIZONTAL_ALIGNMENT_CENTER, 500, 14, Color("f2b879"))
	else:
		draw_string(font, Vector2((size.x - 500) * 0.5, 511), "You saw your plan succeed.", HORIZONTAL_ALIGNMENT_CENTER, 500, 14, Color("75d9c5"))


func _draw_footer(size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(72, size.y - 14), "Esc: menu    ·    %s: pause" % SaveManager.get_pause_key_name(), HORIZONTAL_ALIGNMENT_LEFT, 420, 11, Color("526176"))
	if phase == Phase.WON:
		draw_string(font, Vector2(size.x - 312, size.y - 14), "LEVEL COMPLETE", HORIZONTAL_ALIGNMENT_RIGHT, 240, 11, Color("75d9c5"))
	else:
		draw_string(font, Vector2(size.x - 312, size.y - 14), "NO LIVES LOST", HORIZONTAL_ALIGNMENT_RIGHT, 240, 11, Color("526176"))


func _action_glyph(action: String) -> String:
	match action:
		"UP": return "↑"
		"DOWN": return "↓"
		"LEFT": return "←"
		"RIGHT": return "→"
		"INTERACT": return "E"
	return "?"


func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(GRID_ORIGIN + Vector2(cell.x, cell.y) * TILE_SIZE, Vector2(TILE_SIZE, TILE_SIZE))


func _cell_center(cell: Vector2i) -> Vector2:
	return _cell_rect(cell).get_center()
