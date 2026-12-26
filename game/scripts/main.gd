extends Node2D

const LEVEL_CATALOG = preload("res://game/scripts/level_catalog.gd")
enum Phase { PREVIEW, PLAN, PLAYBACK, RETRY, WON }

const PREVIEW_SECONDS := 2.5
const STEP_SECONDS := 0.42
const RETRY_SECONDS := 1.8
const DIRECTION_BY_ACTION := {"UP": Vector2i.UP, "DOWN": Vector2i.DOWN, "LEFT": Vector2i.LEFT, "RIGHT": Vector2i.RIGHT}

var phase: Phase = Phase.PREVIEW
var phase_timer := PREVIEW_SECONDS
var level_number := 1
var level_data: Dictionary = {}
var level_cells := PackedByteArray()
var level_tiles := PackedStringArray()
var grid_width := 0
var grid_height := 0
var start_cell := Vector2i.ZERO
var goal_cell := Vector2i.ZERO
var tile_size := 32.0
var grid_origin := Vector2.ZERO
var plan_seconds := 12.0
var preview_seconds := PREVIEW_SECONDS
var plan: Array[String] = []
var action_index := 0
var step_timer := STEP_SECONDS
var motion_elapsed := STEP_SECONDS
var current_plan_time := 0.0
var pending_win := false
var runtime_state: Dictionary = {}
var playback_trail: Array[Vector2i] = []
var player_cell := Vector2i.ZERO
var motion_from := Vector2i.ZERO
var motion_to := Vector2i.ZERO
var attempts := 0
var last_result := ""
var has_won := false
var results_layer: CanvasLayer
var results_stats_label: Label
var results_leaderboard_label: Label
var thumbs_up_button: Button
var thumbs_down_button: Button
var results_focus_controls: Array[Button] = []
var results_next_button: Button
var last_results_focus: Button
var feedback_recorded := false


func _ready() -> void:
	level_number = clampi(SaveManager.get_current_level(), 1, LEVEL_CATALOG.count())
	level_data = LEVEL_CATALOG.get_level(level_number)
	level_cells = level_data["cells"]
	level_tiles = level_data["tiles"]
	grid_width = int(level_data["width"])
	grid_height = int(level_data["height"])
	start_cell = level_data["start"]
	goal_cell = level_data["goal"]
	var average_steps := float(level_data["shortest_path"])
	var time_variation := float(level_data["planning_multiplier"])
	plan_seconds = maxf(12.0, (10.0 + average_steps * 0.44) * time_variation)
	preview_seconds = clampf(2.5 + sqrt(float(grid_width * grid_height)) * 0.4, 3.0, 9.0)
	_create_results_overlay()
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
				if plan.is_empty():
					_start_planning()
				else:
					_start_playback()
		Phase.PLAYBACK:
			motion_elapsed = minf(motion_elapsed + delta, STEP_SECONDS)
			step_timer -= delta
			if step_timer <= 0.0:
				step_timer += STEP_SECONDS
				_record_finished_playback_step()
				if pending_win:
					_finish_win()
				else:
					_play_next_action()
		Phase.RETRY:
			phase_timer -= delta
			if phase_timer <= 0.0:
				_start_planning()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if phase != Phase.WON or not is_instance_valid(results_layer) or not results_layer.visible:
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed("move_up"):
		_move_results_focus(Vector2i.UP)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("move_down"):
		_move_results_focus(Vector2i.DOWN)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("move_left"):
		_move_results_focus(Vector2i.LEFT)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("move_right"):
		_move_results_focus(Vector2i.RIGHT)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed("pause_game"):
		if phase == Phase.WON:
			get_viewport().set_input_as_handled()
			return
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
			if plan.size() < int(level_data["open_cells"]) * 2:
				plan.append(action)
	get_viewport().set_input_as_handled()


func save_progress() -> void:
	SaveManager.save_level_progress(has_won)


func _start_preview() -> void:
	phase = Phase.PREVIEW
	phase_timer = preview_seconds
	plan.clear()
	player_cell = start_cell
	motion_from = start_cell
	motion_to = start_cell
	motion_elapsed = STEP_SECONDS
	runtime_state = LEVEL_CATALOG.initial_state(level_data)
	playback_trail.clear()
	last_result = ""


func _start_planning() -> void:
	phase = Phase.PLAN
	phase_timer = plan_seconds
	plan.clear()
	player_cell = start_cell
	motion_from = start_cell
	motion_to = start_cell
	motion_elapsed = STEP_SECONDS
	runtime_state = LEVEL_CATALOG.initial_state(level_data)
	playback_trail.clear()


func _start_playback() -> void:
	if phase != Phase.PLAN:
		return
	if plan.is_empty():
		_start_planning()
		return
	current_plan_time = clampf(plan_seconds - phase_timer, 0.0, plan_seconds)
	phase = Phase.PLAYBACK
	attempts += 1
	action_index = 0
	step_timer = STEP_SECONDS
	motion_elapsed = STEP_SECONDS
	player_cell = start_cell
	motion_from = start_cell
	motion_to = start_cell
	runtime_state = LEVEL_CATALOG.initial_state(level_data)
	playback_trail.clear()
	playback_trail.append(start_cell)
	last_result = ""
	pending_win = false
	feedback_recorded = false
	if is_instance_valid(results_layer):
		results_layer.visible = false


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


func _record_finished_playback_step() -> void:
	if phase != Phase.PLAYBACK or motion_to == motion_from:
		return
	if playback_trail.is_empty() or playback_trail.back() != motion_to:
		playback_trail.append(motion_to)


func _apply_action(action: String) -> String:
	var transition := LEVEL_CATALOG.apply_action(level_data, runtime_state, action)
	if not bool(transition["valid"]):
		return str(transition["message"])
	runtime_state = transition["state"]
	var position := int(runtime_state["position"])
	var destination := Vector2i(position % grid_width, floori(float(position) / float(grid_width)))
	player_cell = destination
	motion_to = destination
	var message: String = str(transition["message"])
	if player_cell == goal_cell:
		pending_win = true
	return message


func _is_walkable(cell: Vector2i) -> bool:
	if cell.y < 0 or cell.y >= grid_height or cell.x < 0 or cell.x >= grid_width:
		return false
	return level_cells[cell.y * grid_width + cell.x] == 1


func _finish_win() -> void:
	phase = Phase.WON
	has_won = true
	player_cell = goal_cell
	motion_from = goal_cell
	motion_to = goal_cell
	motion_elapsed = STEP_SECONDS
	SaveManager.save_level_progress(true)
	SaveManager.advance_campaign(level_number, LEVEL_CATALOG.count())
	var run_stats := _build_run_stats(true)
	SaveManager.record_level_result(level_number, run_stats)
	_show_results(run_stats)


func _finish_failed_plan(reason: String) -> void:
	phase = Phase.RETRY
	phase_timer = RETRY_SECONDS
	if last_result.is_empty():
		last_result = reason
	else:
		last_result += " Adjust the plan and try again."
	SaveManager.record_level_result(level_number, _build_run_stats(false))
	if is_instance_valid(results_layer):
		results_layer.visible = false


func _build_run_stats(completed: bool) -> Dictionary:
	var movement_inputs := 0
	for action in plan:
		if DIRECTION_BY_ACTION.has(action):
			movement_inputs += 1
	var planning_time := current_plan_time
	var shortest_path := int(level_data["shortest_path"])
	var efficiency := 0.0
	if completed:
		efficiency = clampf(float(shortest_path) / float(maxi(plan.size(), shortest_path)), 0.0, 1.0)
	var planning_speed := clampf(1.0 - planning_time / plan_seconds, 0.0, 1.0)
	var efficiency_multiplier := 0.5 + efficiency * 0.5
	var speed_multiplier := 0.75 + planning_speed * 0.5
	var attempt_multiplier := 1.0 / sqrt(float(maxi(attempts, 1)))
	var score := int(round(1000.0 * efficiency_multiplier * speed_multiplier * attempt_multiplier)) if completed else 0
	return {
		"completed": completed,
		"attempt": attempts,
		"planning_seconds": planning_time,
		"input_count": plan.size(),
		"movement_inputs": movement_inputs,
		"shortest_path": shortest_path,
		"input_efficiency": efficiency,
		"planning_speed": planning_speed,
		"branch_points": int(level_data["branch_points"]),
		"braid_percent": float(level_data["braid_percent"]),
		"score": score,
	}


func _create_results_overlay() -> void:
	results_layer = CanvasLayer.new()
	results_layer.visible = false
	add_child(results_layer)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.035, 0.055, 0.82)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	results_layer.add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	results_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 380)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("101923")
	panel_style.border_color = Color("3a5367")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(12)
	panel_style.content_margin_left = 24.0
	panel_style.content_margin_right = 24.0
	panel_style.content_margin_top = 20.0
	panel_style.content_margin_bottom = 20.0
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	panel.add_child(column)
	var title := Label.new()
	title.text = "LEVEL %02d COMPLETE" % level_number
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("dce8f5"))
	column.add_child(title)
	results_stats_label = _make_result_label(14, Color("a8b6c9"))
	results_stats_label.custom_minimum_size.y = 76
	column.add_child(results_stats_label)
	results_leaderboard_label = _make_result_label(12, Color("8292a8"))
	results_leaderboard_label.custom_minimum_size.y = 48
	column.add_child(results_leaderboard_label)
	var feedback_title := _make_result_label(13, Color("dce8f5"))
	feedback_title.text = "Was this level satisfying to solve?"
	column.add_child(feedback_title)
	var feedback_row := HBoxContainer.new()
	feedback_row.alignment = BoxContainer.ALIGNMENT_CENTER
	feedback_row.add_theme_constant_override("separation", 12)
	column.add_child(feedback_row)
	thumbs_up_button = _make_result_button("👍  Good level")
	thumbs_up_button.pressed.connect(_rate_level.bind(true))
	feedback_row.add_child(thumbs_up_button)
	results_focus_controls.append(thumbs_up_button)
	thumbs_down_button = _make_result_button("👎  Needs work")
	thumbs_down_button.pressed.connect(_rate_level.bind(false))
	feedback_row.add_child(thumbs_down_button)
	results_focus_controls.append(thumbs_down_button)
	var action_row := HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 12)
	column.add_child(action_row)
	var redo_button := _make_result_button("Redo Level")
	redo_button.pressed.connect(_redo_level)
	action_row.add_child(redo_button)
	results_focus_controls.append(redo_button)
	results_next_button = _make_result_button("Continue")
	if level_number >= LEVEL_CATALOG.count():
		results_next_button.text = "Finish"
	else:
		results_next_button.text = "Next Level"
	results_next_button.pressed.connect(_continue_campaign)
	action_row.add_child(results_next_button)
	results_focus_controls.append(results_next_button)


func _make_result_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_result_button(button_text: String) -> Button:
	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = Vector2(205, 42)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 13)
	return button


func _show_results(run_stats: Dictionary) -> void:
	var history := SaveManager.get_level_stats(level_number)
	var runs: Array = history["runs"]
	var completed_runs := 0
	var total_attempts := 0.0
	var total_efficiency := 0.0
	var total_planning_time := 0.0
	var efficiency_samples := 0
	for run in runs:
		total_planning_time += float(run.get("planning_seconds", 0.0))
		if bool(run.get("completed", false)):
			completed_runs += 1
			total_attempts += float(run.get("attempt", 1))
			total_efficiency += float(run.get("input_efficiency", 0.0))
			efficiency_samples += 1
	var completion_rate := 0.0 if runs.is_empty() else float(completed_runs) / float(runs.size()) * 100.0
	var observed := "Observed: %d plans · %d completions (%d%%)" % [runs.size(), completed_runs, int(round(completion_rate))]
	if not runs.is_empty():
		observed += " · avg plan %.1fs" % (total_planning_time / runs.size())
	if efficiency_samples > 0:
		observed += "  ·  avg %.1f tries  ·  avg %d%% efficient" % [total_attempts / efficiency_samples, int(round(total_efficiency / efficiency_samples * 100.0))]
	results_stats_label.text = "Score  %d   ·   %s   ·   Plan  %.1fs   ·   Inputs  %d\nShortest path  %d steps   ·   Input efficiency  %d%%\nStructure  %d branch points   ·   %.1f%% loop density\n%s" % [int(run_stats["score"]), _attempt_label(int(run_stats["attempt"])), float(run_stats["planning_seconds"]), int(run_stats["input_count"]), int(run_stats["shortest_path"]), int(round(float(run_stats["input_efficiency"]) * 100.0)), int(run_stats["branch_points"]), float(run_stats["braid_percent"]) * 100.0, observed]
	var high_scores: Array = history["high_scores"]
	var score_texts: Array[String] = []
	for i in range(mini(5, high_scores.size())):
		var score_entry: Dictionary = high_scores[i]
		score_texts.append("%d. %d (%s)" % [i + 1, int(score_entry.get("score", 0)), _attempt_label(int(score_entry.get("attempt", 1)))])
	var score_line := "   ".join(PackedStringArray(score_texts)) if not score_texts.is_empty() else "no scores yet"
	var leaderboard := "Local best: " + score_line
	leaderboard += "\nFeedback: %d liked  ·  %d not yet" % [int(history["thumbs_up"]), int(history["thumbs_down"])]
	results_leaderboard_label.text = leaderboard
	feedback_recorded = false
	thumbs_up_button.disabled = false
	thumbs_down_button.disabled = false
	thumbs_up_button.visible = true
	thumbs_down_button.visible = true
	results_layer.visible = true
	last_results_focus = results_next_button
	results_next_button.call_deferred("grab_focus")


func _attempt_label(attempt_count: int) -> String:
	return "first try" if attempt_count == 1 else "%d tries" % attempt_count


func _move_results_focus(direction: Vector2i) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	var focus_index := results_focus_controls.find(focused)
	if focus_index < 0:
		return
	var row := floori(float(focus_index) / 2.0)
	var column := focus_index % 2
	var target_row := clampi(row + direction.y, 0, 1)
	var target_column := clampi(column + direction.x, 0, 1)
	var target := results_focus_controls[target_row * 2 + target_column]
	if target.visible and not target.disabled:
		target.grab_focus()


func cache_results_focus() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused is Button and results_focus_controls.has(focused) and focused.visible and not focused.disabled:
		last_results_focus = focused


func restore_results_focus() -> void:
	if phase != Phase.WON or not is_instance_valid(results_layer) or not results_layer.visible:
		return
	var target := last_results_focus
	if not is_instance_valid(target) or not target.visible or target.disabled:
		target = results_next_button
	if is_instance_valid(target):
		target.call_deferred("grab_focus")


func _rate_level(liked: bool) -> void:
	if feedback_recorded:
		return
	feedback_recorded = true
	SaveManager.rate_level(level_number, liked)
	thumbs_up_button.disabled = true
	thumbs_down_button.disabled = true
	thumbs_up_button.text = "👍  Thanks for the feedback" if liked else "Feedback saved"
	thumbs_down_button.visible = liked
	if liked:
		thumbs_down_button.text = "👎  Needs work"
	results_next_button.grab_focus()
	results_next_button.grab_focus()


func _redo_level() -> void:
	SaveManager.set_current_level(level_number)
	get_tree().change_scene_to_file("res://game/scenes/level.tscn")


func _continue_campaign() -> void:
	if level_number >= LEVEL_CATALOG.count():
		get_tree().change_scene_to_file("res://game/scenes/main.tscn")
		return
	SaveManager.set_current_level(level_number + 1)
	get_tree().change_scene_to_file("res://game/scenes/level.tscn")


func _draw() -> void:
	var size := get_viewport_rect().size
	_layout_grid(size)
	draw_rect(Rect2(Vector2.ZERO, size), Color("090d14"))
	_draw_background_grid(size)
	_draw_header(size)
	_draw_level()
	_draw_playback_trail()
	_draw_player()
	_draw_plan(size)
	_draw_footer(size)


func _draw_playback_trail() -> void:
	if phase != Phase.PLAYBACK or playback_trail.size() < 2:
		return
	for i in range(1, playback_trail.size()):
		draw_line(_cell_center(playback_trail[i - 1]), _cell_center(playback_trail[i]), Color("75d9c5", 0.72), maxf(2.0, tile_size * 0.10), true)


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
	draw_string(font, Vector2(48, 42), "SLURPERPIN   /   LEVEL %02d   /   %s" % [level_number, str(level_data["name"]).to_upper()], HORIZONTAL_ALIGNMENT_LEFT, size.x - 96, 14, Color("91a2ba"))
	var heading := ""
	var detail := ""
	match phase:
		Phase.PREVIEW:
			heading = "STUDY THE PATH"
			detail = _level_instruction("Find a route from the start to the exit.")
		Phase.PLAN:
			heading = "BUILD YOUR PLAN"
			detail = _level_instruction("%d inputs queued  ·  enter moves and press E to interact." % plan.size())
		Phase.PLAYBACK:
			heading = "PLAYBACK"
			detail = last_result if not last_result.is_empty() else "Watch your plan unfold."
		Phase.RETRY:
			heading = "TRY A NEW PLAN"
			detail = last_result
		Phase.WON:
			heading = "YOU SAW IT THROUGH"
			detail = "Your plan carried you to the goal."
	draw_string(font, Vector2(48, 77), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("dce8f5"))
	draw_string(font, Vector2(48, 101), detail, HORIZONTAL_ALIGNMENT_LEFT, size.x - 96, 13, Color("8292a8"))
	if phase == Phase.PREVIEW or phase == Phase.PLAN:
		var timer_text := "LOOK  %0.1f" % phase_timer if phase == Phase.PREVIEW else "PLAN  %0.1f" % phase_timer
		draw_string(font, Vector2(size.x - 280, 77), timer_text, HORIZONTAL_ALIGNMENT_RIGHT, 230, 18, Color("75d9c5"))
	elif phase == Phase.PLAYBACK:
		draw_string(font, Vector2(size.x - 292, 58), "STEP  %02d / %02d" % [action_index, plan.size()], HORIZONTAL_ALIGNMENT_RIGHT, 220, 16, Color("75d9c5"))
	elif phase == Phase.RETRY:
		draw_string(font, Vector2(size.x - 292, 58), "ATTEMPT  %02d" % attempts, HORIZONTAL_ALIGNMENT_RIGHT, 220, 16, Color("f2b879"))
	else:
		draw_string(font, Vector2(size.x - 292, 58), "ATTEMPT  %02d" % attempts, HORIZONTAL_ALIGNMENT_RIGHT, 220, 16, Color("75d9c5"))


func _level_instruction(default_text: String) -> String:
	if level_number == 4:
		return "E on any seesaw switch flips all X/O doors. X starts shut; O starts open."
	if level_number == 3:
		return "A/B pressure plates open matching shutters. Press E while standing on one."
	if level_number == 1 or level_number == 2 or level_number == 5:
		return "Press E while on the A pressure plate to open the A shutter permanently."
	return default_text


func _draw_level() -> void:
	for y in range(grid_height):
		for x in range(grid_width):
			var cell := Vector2i(x, y)
			var index := y * grid_width + x
			var tile: String = str(level_tiles[index])
			var rect := _cell_rect(cell)
			if tile == "#":
				draw_rect(rect, Color("172232"))
				draw_rect(rect, Color("26364a", 0.8), false, 1.0)
				continue
			draw_rect(rect, Color("101923"))
			draw_rect(rect, Color("26364a", 0.65), false, 1.0)
			if tile == "G":
				_draw_goal(rect)
			elif tile == "S":
				_draw_start(rect)
			elif tile == "a" or tile == "b":
				_draw_switch(rect, tile)
			elif tile == "t":
				_draw_seesaw_switch(rect)
			elif tile == "A" or tile == "B" or tile == "X" or tile == "O":
				_draw_gate(rect, tile)
			elif tile == "~":
				_draw_cracked_floor(rect, index)


func _draw_start(rect: Rect2) -> void:
	var center := rect.get_center()
	draw_circle(center, tile_size * 0.24, Color("75d9c5", 0.15))
	draw_circle(center, tile_size * 0.12, Color("b5f5e8"))
	draw_circle(center, tile_size * 0.05, Color("1e5260"))


func _draw_switch(rect: Rect2, tile: String) -> void:
	var center := rect.get_center()
	var tint := Color("f2b879") if tile == "a" else Color("b99cff")
	var opened_mask := int(runtime_state.get("opened_mask", 0))
	var bit := 1 << (tile.unicode_at(0) - "a".unicode_at(0))
	var is_open := (opened_mask & bit) != 0
	if is_open:
		var glow_radius := tile_size * 0.36
		draw_circle(center, glow_radius, Color("75d9c5", 0.18))
	var plate_rect := Rect2(rect.position + Vector2(tile_size * 0.12, tile_size * 0.12), rect.size * 0.76)
	draw_rect(plate_rect, Color("1b2735"))
	draw_rect(plate_rect, tint, false, maxf(2.0, tile_size * 0.055))
	var plate_center := plate_rect.get_center()
	var button_radius := tile_size * 0.23
	draw_circle(plate_center, button_radius + maxf(1.0, tile_size * 0.035), Color("0b111a"))
	draw_circle(plate_center, button_radius, Color("75d9c5") if is_open else tint)
	draw_arc(plate_center, button_radius * 0.68, 0.0, TAU, 24, Color("f7f9fc", 0.78), maxf(1.0, tile_size * 0.025), true)
	var label_font_size := maxi(9, int(tile_size * 0.30))
	var label_width := tile_size * 0.42
	var label_position := plate_center + Vector2(-label_width * 0.5, label_font_size * 0.34)
	draw_string(ThemeDB.fallback_font, label_position + Vector2(0, 1), tile.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, label_width, label_font_size, Color("101923"))
	draw_string(ThemeDB.fallback_font, label_position, tile.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, label_width, label_font_size, Color("f7f9fc"))


func _draw_seesaw_switch(rect: Rect2) -> void:
	var center := rect.get_center()
	var flipped := bool(runtime_state.get("seesaw_flipped", false))
	var tint := Color("ff718d") if not flipped else Color("75d9c5")
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, -tile_size * 0.31),
		center + Vector2(tile_size * 0.31, 0),
		center + Vector2(0, tile_size * 0.31),
		center + Vector2(-tile_size * 0.31, 0),
	]), tint)
	var beam_angle := -0.22 if not flipped else 0.22
	var beam_start := center + Vector2(-tile_size * 0.19, 0).rotated(beam_angle)
	var beam_end := center + Vector2(tile_size * 0.19, 0).rotated(beam_angle)
	draw_line(beam_start, beam_end, Color("101923"), maxf(2.0, tile_size * 0.07))
	draw_circle(beam_start, maxf(2.0, tile_size * 0.06), Color("101923"))
	draw_circle(beam_end, maxf(2.0, tile_size * 0.06), Color("101923"))
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, tile_size * 0.18),
		center + Vector2(-tile_size * 0.12, tile_size * 0.31),
		center + Vector2(tile_size * 0.12, tile_size * 0.31),
	]), Color("101923"))


func _draw_tile_mark(center: Vector2, label: String, foreground: Color, shadow: Color) -> void:
	var font_size := maxi(10, int(tile_size * 0.52))
	var width := tile_size * 0.82
	var baseline := center + Vector2(-width * 0.5, font_size * 0.36)
	var font := ThemeDB.fallback_font
	for offset in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		draw_string(font, baseline + offset, label, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, shadow)
	draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, foreground)


func _gate_is_open(tile: String) -> bool:
	if tile == "A" or tile == "B":
		var bit := 1 << (tile.unicode_at(0) - "A".unicode_at(0))
		return (int(runtime_state.get("opened_mask", 0)) & bit) != 0
	if tile == "X":
		return bool(runtime_state.get("seesaw_flipped", false))
	if tile == "O":
		return not bool(runtime_state.get("seesaw_flipped", false))
	return false


func _draw_gate(rect: Rect2, tile: String) -> void:
	var is_open := _gate_is_open(tile)
	var tint := Color("ff718d") if tile == "X" or tile == "O" else (Color("f2b879") if tile == "A" else Color("b99cff"))
	if tile == "A" or tile == "B":
		_draw_keyed_shutter(rect, tile, is_open, tint)
	else:
		_draw_hinged_door(rect, tile, is_open, tint)


func _draw_keyed_shutter(rect: Rect2, tile: String, is_open: bool, tint: Color) -> void:
	var center := rect.get_center()
	var left := rect.position.x + tile_size * 0.16
	var right := rect.position.x + tile_size * 0.84
	var top := rect.position.y + tile_size * 0.12
	var bottom := rect.position.y + tile_size * 0.88
	var rail_width := maxf(2.0, tile_size * 0.065)
	if is_open:
		# The shutter retracts into the top of its frame, leaving a clear passage.
		draw_line(Vector2(left, top), Vector2(left, bottom), tint, rail_width)
		draw_line(Vector2(right, top), Vector2(right, bottom), tint, rail_width)
		var slat_height := maxf(2.0, tile_size * 0.035)
		for slat in range(3):
			var y := top + tile_size * (0.10 + slat * 0.075)
			draw_line(Vector2(left + rail_width, y), Vector2(right - rail_width, y), tint, slat_height)
		var open_font_size := maxi(10, int(tile_size * 0.40))
		var open_label_width := tile_size * 0.72
		draw_string(ThemeDB.fallback_font, center + Vector2(-open_label_width * 0.5, open_font_size * 0.16), tile, HORIZONTAL_ALIGNMENT_CENTER, open_label_width, open_font_size, Color("f7f9fc"))
		var status_size := maxi(6, int(tile_size * 0.16))
		draw_string(ThemeDB.fallback_font, center + Vector2(-open_label_width * 0.5, tile_size * 0.40), "OPEN", HORIZONTAL_ALIGNMENT_CENTER, open_label_width, status_size, Color("b5f5e8"))
		return
	# Closed keyed gates are slatted shutters, not hinged doors.
	var panel := Rect2(Vector2(left, top), Vector2(right - left, bottom - top))
	draw_rect(panel, Color(tint, 0.94))
	draw_rect(panel, Color("101923"), false, rail_width)
	for slat in range(4):
		var y := top + panel.size.y * (0.20 + slat * 0.20)
		draw_line(Vector2(left + rail_width, y), Vector2(right - rail_width, y), Color("101923"), maxf(2.0, tile_size * 0.045))
	var badge := Rect2(center - Vector2(tile_size * 0.16, tile_size * 0.15), Vector2(tile_size * 0.32, tile_size * 0.30))
	draw_rect(badge, tint)
	var label_width := tile_size * 0.48
	draw_string(ThemeDB.fallback_font, center + Vector2(-label_width * 0.5, tile_size * 0.11), tile, HORIZONTAL_ALIGNMENT_CENTER, label_width, int(tile_size * 0.34), Color("101923"))


func _draw_hinged_door(rect: Rect2, tile: String, is_open: bool, tint: Color) -> void:
	var center := rect.get_center()
	var left := rect.position.x + tile_size * 0.16
	var right := rect.position.x + tile_size * 0.84
	var top := rect.position.y + tile_size * 0.10
	var bottom := rect.position.y + tile_size * 0.90
	var frame_width := maxf(2.0, tile_size * 0.065)
	# X/O tiles show a hinged door; the floor grid remains underneath the doorway.
	draw_line(Vector2(left, top), Vector2(left, bottom), tint, frame_width)
	draw_line(Vector2(right, top), Vector2(right, bottom), tint, frame_width)
	draw_line(Vector2(left, top), Vector2(right, top), tint, frame_width)
	if is_open:
		# Show the hinged door leaf folded against one side, leaving a clear passage.
		var door_leaf := PackedVector2Array([
			Vector2(left, top + tile_size * 0.07),
			Vector2(left + tile_size * 0.24, top + tile_size * 0.17),
			Vector2(left + tile_size * 0.24, bottom - tile_size * 0.17),
			Vector2(left, bottom - tile_size * 0.07),
		])
		draw_colored_polygon(door_leaf, Color(tint, 0.92))
		draw_polyline(PackedVector2Array([door_leaf[0], door_leaf[1], door_leaf[2], door_leaf[3]]), Color("101923"), maxf(1.0, tile_size * 0.035), true)
		draw_circle(center + Vector2(tile_size * 0.14, tile_size * 0.13), maxf(2.0, tile_size * 0.045), Color("b5f5e8"))
		var open_font_size := maxi(9, int(tile_size * 0.27))
		var open_label_width := tile_size * 0.52
		draw_string(ThemeDB.fallback_font, center + Vector2(tile_size * 0.14 - open_label_width * 0.5, tile_size * 0.05), tile, HORIZONTAL_ALIGNMENT_CENTER, open_label_width, open_font_size, Color("f7f9fc"))
		var status_size := maxi(6, int(tile_size * 0.16))
		var status_width := tile_size * 0.62
		draw_string(ThemeDB.fallback_font, center + Vector2(tile_size * 0.12 - status_width * 0.5, tile_size * 0.34), "OPEN", HORIZONTAL_ALIGNMENT_CENTER, status_width, status_size, Color("b5f5e8"))
	else:
		var door_rect := Rect2(Vector2(left + tile_size * 0.06, top + tile_size * 0.06), Vector2(right - left - tile_size * 0.12, bottom - top - tile_size * 0.06))
		draw_rect(door_rect, Color(tint, 0.96))
		draw_rect(door_rect, Color("101923"), false, maxf(1.5, tile_size * 0.04))
		var handle := Vector2(door_rect.position.x + door_rect.size.x * 0.78, center.y)
		draw_circle(handle, maxf(2.0, tile_size * 0.045), Color("101923"))
		_draw_tile_mark(center, tile, Color("101923"), Color(tint))
		return


func _draw_cracked_floor(rect: Rect2, index: int) -> void:
	var bit_index := int(level_data.get("cracked_indices", {}).get(index, 0))
	var broken := (int(runtime_state.get("broken_mask", 0)) & (1 << bit_index)) != 0
	var center := rect.get_center()
	if broken:
		draw_rect(rect.grow(-tile_size * 0.12), Color("05080d"))
		draw_arc(center, tile_size * 0.27, 0.0, TAU, 20, Color("738299", 0.6), maxf(1.0, tile_size * 0.035), true)
		return
	var crack := Color("91a2ba", 0.8)
	draw_line(center + Vector2(-tile_size * 0.25, -tile_size * 0.25), center + Vector2(-tile_size * 0.05, -tile_size * 0.02), crack, maxf(1.0, tile_size * 0.045))
	draw_line(center + Vector2(-tile_size * 0.05, -tile_size * 0.02), center + Vector2(tile_size * 0.05, -tile_size * 0.2), crack, maxf(1.0, tile_size * 0.045))
	draw_line(center + Vector2(-tile_size * 0.05, -tile_size * 0.02), center + Vector2(tile_size * 0.23, tile_size * 0.05), crack, maxf(1.0, tile_size * 0.045))
	draw_line(center + Vector2(-tile_size * 0.05, -tile_size * 0.02), center + Vector2(-tile_size * 0.2, tile_size * 0.25), crack, maxf(1.0, tile_size * 0.045))


func _draw_goal(rect: Rect2) -> void:
	var center := rect.get_center()
	var radius := tile_size * 0.28
	draw_circle(center, radius + 5.0, Color("75d9c5", 0.14))
	draw_arc(center, radius, 0.0, TAU, 32, Color("75d9c5"), maxf(1.5, tile_size * 0.06), true)
	draw_circle(center, maxf(3.0, tile_size * 0.08), Color("dce8f5"))


func _draw_player() -> void:
	if phase == Phase.PLAN:
		return
	var progress := clampf(motion_elapsed / STEP_SECONDS, 0.0, 1.0)
	var center := _cell_center(motion_from).lerp(_cell_center(motion_to), progress)
	draw_circle(center + Vector2(0, tile_size * 0.08), tile_size * 0.28, Color("75d9c5", 0.16))
	draw_circle(center, tile_size * 0.2, Color("b5f5e8"))
	draw_circle(center, tile_size * 0.08, Color("1e5260"))


func _layout_grid(size: Vector2) -> void:
	var available := Vector2(size.x - 96.0, size.y - 210.0)
	tile_size = minf(available.x / float(grid_width), available.y / float(grid_height))
	tile_size = clampf(tile_size, 10.0, 48.0)
	grid_origin = Vector2((size.x - grid_width * tile_size) * 0.5, 122.0 + maxf(0.0, (available.y - grid_height * tile_size) * 0.5))


func _draw_plan(size: Vector2) -> void:
	var font := ThemeDB.fallback_font
	if phase == Phase.PLAN or phase == Phase.PREVIEW:
		var queue_label := "YOUR INPUTS" if phase == Phase.PLAN else ""
		if queue_label != "":
			draw_string(font, Vector2(72, 485), queue_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("64748b"))
		var chip_width := 38.0
		var gap := 5.0
		var count := mini(plan.size(), 16)
		var first_visible_action := maxi(0, plan.size() - count)
		var row_width := count * chip_width + maxi(count - 1, 0) * gap
		var start_x := (size.x - row_width) * 0.5
		for i in range(count):
			var rect := Rect2(Vector2(start_x + i * (chip_width + gap), 462), Vector2(chip_width, 34))
			draw_rect(rect, Color("172232"))
			draw_rect(rect, Color("75d9c5", 0.42), false, 1.0)
			draw_string(font, rect.position + Vector2(0, 23), _action_glyph(plan[first_visible_action + i]), HORIZONTAL_ALIGNMENT_CENTER, chip_width, 16, Color("dce8f5"))
		if phase == Phase.PREVIEW:
			draw_string(font, Vector2((size.x - 480) * 0.5, 511), "Get ready to enter your route", HORIZONTAL_ALIGNMENT_CENTER, 480, 14, Color("8292a8"))
		elif plan.is_empty():
			draw_string(font, Vector2((size.x - 680) * 0.5, 511), "Arrows / WASD move  ·  E interacts  ·  Enter starts", HORIZONTAL_ALIGNMENT_CENTER, 680, 14, Color("8292a8"))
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
	return Rect2(grid_origin + Vector2(cell.x, cell.y) * tile_size, Vector2(tile_size, tile_size))


func _cell_center(cell: Vector2i) -> Vector2:
	return _cell_rect(cell).get_center()
