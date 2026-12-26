extends RefCounted

const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const DIRECTION_BY_ACTION := {"UP": Vector2i.UP, "DOWN": Vector2i.DOWN, "LEFT": Vector2i.LEFT, "RIGHT": Vector2i.RIGHT}

const LEVEL_SIZES := [
	Vector2i(9, 7), Vector2i(11, 7), Vector2i(9, 9), Vector2i(13, 7), Vector2i(11, 9),
	Vector2i(13, 9), Vector2i(9, 11), Vector2i(15, 7), Vector2i(11, 11), Vector2i(13, 11),
	Vector2i(13, 11), Vector2i(15, 9), Vector2i(13, 13), Vector2i(17, 9), Vector2i(15, 11),
	Vector2i(17, 11), Vector2i(13, 15), Vector2i(19, 9), Vector2i(15, 13), Vector2i(17, 13),
	Vector2i(17, 13), Vector2i(19, 11), Vector2i(17, 15), Vector2i(21, 11), Vector2i(19, 13),
	Vector2i(21, 13), Vector2i(17, 17), Vector2i(23, 11), Vector2i(19, 15), Vector2i(21, 15),
	Vector2i(21, 15), Vector2i(23, 13), Vector2i(21, 17), Vector2i(25, 13), Vector2i(23, 15),
	Vector2i(25, 15), Vector2i(21, 19), Vector2i(27, 13), Vector2i(23, 17), Vector2i(25, 17),
	Vector2i(25, 17), Vector2i(27, 15), Vector2i(25, 19), Vector2i(29, 15), Vector2i(27, 17),
	Vector2i(29, 17), Vector2i(25, 21), Vector2i(31, 15), Vector2i(27, 19), Vector2i(29, 19),
]

const LEVEL_NAMES := [
	"First Glance", "Soft Turn", "Side Street", "Long Look", "Quiet Fork",
	"Crosscurrent", "Open Question", "Three Rooms", "Lantern Walk", "Loose Threads",
	"The Wide Bit", "Near and Far", "Second Thought", "Switchback", "Still Water",
	"Borrowed Light", "Small Detour", "Split Decision", "The Other Door", "In Between",
	"A Longer Look", "Low Branch", "Many Ways", "False Shortcut", "Driftwood",
	"Turn Again", "The Broad Walk", "Glass House", "Almost There", "Thread the Rooms",
	"The Long Way", "Borrowed Route", "Four Corners", "Blue Hour", "The Open Maze",
	"Mirror Practice", "Sideways", "Wide Awake", "Quiet Machine", "A Different Line",
	"Farther In", "The Long Crossing", "Soft Focus", "Many Windows", "One More Turn",
	"Unhurried", "The Whole Room", "Every Which Way", "What You Remember", "Afterimage",
]

const HANDMADE_LEVELS := [
	{"name": "Behind You", "rows": [
		"###############",
		"#####.....#...#",
		"#####.###.#.#.#",
		"#..a#.###.A.#G#",
		"#.###.###.###.#",
		"#.....S...#...#",
		"###############",
	]},
	{"name": "Toll Road", "rows": [
		"#################",
		"#.....#...#.....#",
		"#.###.#.#.#.###.#",
		"#S..#...#...###.#",
		"###.###########.#",
		"#a..A..........G#",
		"#################",
	]},
	{"name": "Two Keys", "rows": [
		"###############",
		"###.#..b..#...#",
		"###.###.###.#.#",
		"###a..#.#.B.#.#",
		"#####.#A#.###.#",
		"#.....S...###G#",
		"###############",
	]},
	{"name": "Leave It Alone", "rows": [
		"###############",
		"#S.t#...#....t#",
		"###.#.#.#.###.#",
		"#...O.#.X.###.#",
		"#.###.#.#####.#",
		"#...###t#G..O.#",
		"###############",
	]},
	{"name": "No Going Back", "rows": [
		"###########",
		"#S~~~~~~###",
		"###~#~#~###",
		"##~~~~~~~a#",
		"###~#~#~#~#",
		"#GA~#~~~~~#",
		"###########",
	]},
]


static func count() -> int:
	return LEVEL_SIZES.size()


static func get_level(level_number: int) -> Dictionary:
	if level_number >= 1 and level_number <= HANDMADE_LEVELS.size():
		return _get_handmade_level(level_number)
	var index := clampi(level_number - 1, 0, LEVEL_SIZES.size() - 1)
	var size: Vector2i = LEVEL_SIZES[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = 481516 + level_number * 7919
	var loop_target := rng.randi_range(0, 4)
	var cells := _make_maze(size.x, size.y, rng, loop_target)
	var planning_multiplier := rng.randf_range(0.72, 1.32)
	var start := Vector2i(1, 1)
	var distances := _distances_from(cells, size.x, size.y, start)
	var goal := start
	var longest := -1
	for y in range(size.y):
		for x in range(size.x):
			var cell := Vector2i(x, y)
			var distance: int = distances[y * size.x + x]
			if distance > longest:
				longest = distance
				goal = cell

	return {
		"number": level_number,
		"name": LEVEL_NAMES[index],
		"width": size.x,
		"height": size.y,
		"cells": cells,
		"tiles": _tiles_from_cells(cells, size.x, size.y, start, goal),
		"start": start,
		"goal": goal,
		"shortest_path": longest,
		"open_cells": _count_open(cells),
		"branch_points": _count_branch_points(cells, size.x, size.y),
		"braid_percent": _braid_percent(cells, size.x, size.y),
		"planning_multiplier": planning_multiplier,
	}


static func _get_handmade_level(level_number: int) -> Dictionary:
	var definition: Dictionary = HANDMADE_LEVELS[level_number - 1]
	var rows: Array = definition["rows"]
	var width: int = str(rows[0]).length()
	var height := rows.size()
	var cells := PackedByteArray()
	var tiles := PackedStringArray()
	var start := Vector2i.ZERO
	var goal := Vector2i.ZERO
	var cracked_indices: Dictionary = {}
	var crack_count := 0
	cells.resize(width * height)
	tiles.resize(width * height)
	for y in range(height):
		var row: String = str(rows[y])
		if row.length() != width:
			push_error("Hand-made level %d has rows with different widths." % level_number)
		for x in range(width):
			var index := y * width + x
			var tile := row.substr(x, 1)
			tiles[index] = tile
			cells[index] = 0 if tile == "#" else 1
			if tile == "S":
				start = Vector2i(x, y)
			elif tile == "G":
				goal = Vector2i(x, y)
			elif tile == "~":
				cracked_indices[index] = crack_count
				crack_count += 1
	var level := {
		"number": level_number,
		"name": str(definition["name"]),
		"width": width,
		"height": height,
		"cells": cells,
		"tiles": tiles,
		"start": start,
		"goal": goal,
		"cracked_indices": cracked_indices,
		"open_cells": _count_open(cells),
		"branch_points": _count_branch_points(cells, width, height),
		"braid_percent": _braid_percent(cells, width, height),
		"planning_multiplier": 1.0,
	}
	var solution := _search_shortest_solution(level)
	level["shortest_path"] = int(solution["distance"])
	level["shortest_solution_count"] = int(solution["count"])
	level["shortest_solution"] = str(solution["actions"])
	return level


static func initial_state(level: Dictionary) -> Dictionary:
	return {
		"position": Vector2i(level["start"]).y * int(level["width"]) + Vector2i(level["start"]).x,
		"opened_mask": 0,
		"seesaw_flipped": false,
		"broken_mask": 0,
	}


static func apply_action(level: Dictionary, state: Dictionary, action: String) -> Dictionary:
	var width: int = int(level["width"])
	var height: int = int(level["height"])
	var position: int = int(state["position"])
	var tile: String = str(level["tiles"][position])
	var next_state: Dictionary = state.duplicate(true)
	if action == "INTERACT":
		if tile == "a" or tile == "b":
			var bit_index := tile.unicode_at(0) - "a".unicode_at(0)
			var bit := 1 << bit_index
			if int(state["opened_mask"]) & bit:
				return {"valid": true, "state": next_state, "message": "That gate is already open."}
			next_state["opened_mask"] = int(state["opened_mask"]) | bit
			return {"valid": true, "state": next_state, "message": "Gate %s opens." % tile.to_upper()}
		if tile == "t":
			next_state["seesaw_flipped"] = not bool(state["seesaw_flipped"])
			return {"valid": true, "state": next_state, "message": "The seesaw gates switch."}
		return {"valid": true, "state": next_state, "message": ""}

	var direction: Vector2i = DIRECTION_BY_ACTION.get(action, Vector2i.ZERO)
	if direction == Vector2i.ZERO:
		return {"valid": true, "state": next_state, "message": ""}
	var current := Vector2i(position % width, floori(float(position) / float(width)))
	var destination := current + direction
	if destination.x < 0 or destination.x >= width or destination.y < 0 or destination.y >= height:
		return {"valid": false, "state": next_state, "message": "A wall blocks that step."}
	var destination_index := destination.y * width + destination.x
	var destination_tile: String = str(level["tiles"][destination_index])
	if destination_tile == "#":
		return {"valid": false, "state": next_state, "message": "A wall blocks that step."}
	if destination_tile == "A" or destination_tile == "B":
		var gate_bit := 1 << (destination_tile.unicode_at(0) - "A".unicode_at(0))
		if (int(state["opened_mask"]) & gate_bit) == 0:
			return {"valid": false, "state": next_state, "message": "Gate %s is shut." % destination_tile}
	if destination_tile == "X" and not bool(state["seesaw_flipped"]):
		return {"valid": false, "state": next_state, "message": "Gate X is shut."}
	if destination_tile == "O" and bool(state["seesaw_flipped"]):
		return {"valid": false, "state": next_state, "message": "Gate O is shut."}
	var cracked_indices: Dictionary = level.get("cracked_indices", {})
	if destination_tile == "~":
		var destination_crack_bit := 1 << int(cracked_indices.get(destination_index, 0))
		if int(state["broken_mask"]) & destination_crack_bit:
			return {"valid": false, "state": next_state, "message": "A hole blocks that step."}
	if tile == "~":
		var current_crack_bit := 1 << int(cracked_indices.get(position, 0))
		next_state["broken_mask"] = int(state["broken_mask"]) | current_crack_bit
	next_state["position"] = destination_index
	var message := "You made it." if destination_tile == "G" else ""
	return {"valid": true, "state": next_state, "message": message}


static func _search_shortest_solution(level: Dictionary, allow_interact: bool = true) -> Dictionary:
	var initial := initial_state(level)
	var initial_key := _state_key(initial)
	var queue: Array[Dictionary] = [initial]
	var distances: Dictionary = {initial_key: 0}
	var ways: Dictionary = {initial_key: 1}
	var previous: Dictionary = {initial_key: ""}
	var previous_action: Dictionary = {}
	var cursor := 0
	var best_distance := -1
	var goal_keys: Array[String] = []
	var actions := ["UP", "DOWN", "LEFT", "RIGHT"]
	if allow_interact:
		actions.append("INTERACT")
	while cursor < queue.size():
		var state: Dictionary = queue[cursor]
		cursor += 1
		var key := _state_key(state)
		var distance: int = int(distances[key])
		if best_distance >= 0 and distance > best_distance:
			break
		if int(state["position"]) == Vector2i(level["goal"]).y * int(level["width"]) + Vector2i(level["goal"]).x:
			best_distance = distance
			goal_keys.append(key)
			continue
		for action_variant in actions:
			var action: String = str(action_variant)
			var transition := apply_action(level, state, action)
			if not bool(transition["valid"]):
				continue
			var next_state: Dictionary = transition["state"]
			var next_key := _state_key(next_state)
			var next_distance := distance + 1
			if not distances.has(next_key):
				distances[next_key] = next_distance
				ways[next_key] = int(ways[key])
				previous[next_key] = key
				previous_action[next_key] = action
				queue.append(next_state)
			elif int(distances[next_key]) == next_distance:
				ways[next_key] = int(ways[next_key]) + int(ways[key])
	var solution_count := 0
	for goal_key in goal_keys:
		if int(distances[goal_key]) == best_distance:
			solution_count += int(ways[goal_key])
	var path: Array[String] = []
	if not goal_keys.is_empty():
		var current_key: String = goal_keys[0]
		while current_key != initial_key:
			path.push_front(str(previous_action[current_key]))
			current_key = str(previous[current_key])
	return {"distance": best_distance, "count": solution_count, "actions": "".join(PackedStringArray(path))}


static func _state_key(state: Dictionary) -> String:
	return "%d:%d:%d:%d" % [int(state["position"]), int(state["opened_mask"]), int(bool(state["seesaw_flipped"])), int(state["broken_mask"])]


static func _tiles_from_cells(cells: PackedByteArray, width: int, height: int, start: Vector2i, goal: Vector2i) -> PackedStringArray:
	var tiles := PackedStringArray()
	tiles.resize(width * height)
	for y in range(height):
		for x in range(width):
			var cell := Vector2i(x, y)
			var tile := "#" if cells[y * width + x] == 0 else "."
			if cell == start:
				tile = "S"
			elif cell == goal:
				tile = "G"
			tiles[y * width + x] = tile
	return tiles


static func _make_maze(width: int, height: int, rng: RandomNumberGenerator, requested_loops: int) -> PackedByteArray:
	var cells := PackedByteArray()
	cells.resize(width * height)
	cells.fill(0)
	var start := Vector2i(1, 1)
	var visited := PackedByteArray()
	visited.resize(width * height)
	visited.fill(0)
	var stack: Array[Vector2i] = [start]
	visited[start.y * width + start.x] = 1
	cells[start.y * width + start.x] = 1
	while not stack.is_empty():
		var here: Vector2i = stack.back()
		var choices: Array[Vector2i] = []
		for direction in DIRECTIONS:
			var next := here + direction * 2
			if next.x > 0 and next.x < width - 1 and next.y > 0 and next.y < height - 1:
				if visited[next.y * width + next.x] == 0:
					choices.append(direction)
		if choices.is_empty():
			stack.pop_back()
			continue
		var direction: Vector2i = choices[rng.randi_range(0, choices.size() - 1)]
		var between := here + direction
		var next_cell := here + direction * 2
		cells[between.y * width + between.x] = 1
		cells[next_cell.y * width + next_cell.x] = 1
		visited[next_cell.y * width + next_cell.x] = 1
		stack.append(next_cell)

	var braid_rate := rng.randf_range(0.05, 0.46)
	for y in range(1, height - 1, 2):
		for x in range(1, width - 1, 2):
			var cell := Vector2i(x, y)
			if _open_neighbor_count(cells, width, cell) == 1 and rng.randf() < braid_rate:
				var walls: Array[Vector2i] = []
				for direction in DIRECTIONS:
					var wall := cell + direction
					var beyond := cell + direction * 2
					if beyond.x > 0 and beyond.x < width - 1 and beyond.y > 0 and beyond.y < height - 1:
						if cells[beyond.y * width + beyond.x] == 1 and cells[wall.y * width + wall.x] == 0:
							walls.append(wall)
				if not walls.is_empty():
					var opening: Vector2i = walls[rng.randi_range(0, walls.size() - 1)]
					cells[opening.y * width + opening.x] = 1
	var extra_openings: Array[Vector2i] = []
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			if cells[y * width + x] == 1:
				continue
			var wall := Vector2i(x, y)
			var horizontal_loop := x > 0 and x + 1 < width and cells[y * width + x - 1] == 1 and cells[y * width + x + 1] == 1
			var vertical_loop := y > 0 and y + 1 < height and cells[(y - 1) * width + x] == 1 and cells[(y + 1) * width + x] == 1
			if horizontal_loop or vertical_loop:
				extra_openings.append(wall)
	for i in range(extra_openings.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held := extra_openings[i]
		extra_openings[i] = extra_openings[j]
		extra_openings[j] = held
	for i in range(mini(requested_loops, extra_openings.size())):
		var opening: Vector2i = extra_openings[i]
		cells[opening.y * width + opening.x] = 1
	return cells


static func _distances_from(cells: PackedByteArray, width: int, height: int, start: Vector2i) -> PackedInt32Array:
	var distances := PackedInt32Array()
	distances.resize(width * height)
	distances.fill(-1)
	var queue: Array[Vector2i] = [start]
	distances[start.y * width + start.x] = 0
	var cursor := 0
	while cursor < queue.size():
		var cell: Vector2i = queue[cursor]
		cursor += 1
		for direction in DIRECTIONS:
			var next := cell + direction
			if next.x < 0 or next.x >= width or next.y < 0 or next.y >= height:
				continue
			var next_index := next.y * width + next.x
			if cells[next_index] == 1 and distances[next_index] < 0:
				distances[next_index] = distances[cell.y * width + cell.x] + 1
				queue.append(next)
	return distances


static func _open_neighbor_count(cells: PackedByteArray, width: int, cell: Vector2i) -> int:
	var count_open := 0
	for direction in DIRECTIONS:
		var neighbor := cell + direction
		if cells[neighbor.y * width + neighbor.x] == 1:
			count_open += 1
	return count_open


static func _count_open(cells: PackedByteArray) -> int:
	var result := 0
	for cell in cells:
		if cell == 1:
			result += 1
	return result


static func _count_branch_points(cells: PackedByteArray, width: int, height: int) -> int:
	var result := 0
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			var cell := Vector2i(x, y)
			if cells[y * width + x] == 1 and _open_neighbor_count(cells, width, cell) >= 3:
				result += 1
	return result


static func _braid_percent(cells: PackedByteArray, width: int, height: int) -> float:
	var vertices := _count_open(cells)
	var edges := 0
	for y in range(height):
		for x in range(width):
			if cells[y * width + x] != 1:
				continue
			if x + 1 < width and cells[y * width + x + 1] == 1:
				edges += 1
			if y + 1 < height and cells[(y + 1) * width + x] == 1:
				edges += 1
	return 0.0 if vertices <= 1 else maxf(0.0, float(edges - vertices + 1) / float(vertices))
