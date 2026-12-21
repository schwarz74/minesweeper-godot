class_name BoardModel
extends RefCounted

## Pure data and rules engine for Minesweeper.
## Handles board initialization, first-click-safe mine generation,
## iterative flood-fill revealing, flagging, chording, and win/loss detection.

enum Difficulty {
	BEGINNER,
	INTERMEDIATE,
	EXPERT,
}

enum GameState {
	READY,
	PLAYING,
	WON,
	LOST,
}

const DIFFICULTY_CONFIGS := {
	Difficulty.BEGINNER: {
		"name": "Beginner",
		"width": 9,
		"height": 9,
		"mines": 10,
	},
	Difficulty.INTERMEDIATE: {
		"name": "Intermediate",
		"width": 16,
		"height": 16,
		"mines": 40,
	},
	Difficulty.EXPERT: {
		"name": "Expert",
		"width": 30,
		"height": 16,
		"mines": 99,
	},
}

const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0),                   Vector2i(1, 0),
	Vector2i(-1, 1),  Vector2i(0, 1),  Vector2i(1, 1),
]

var width: int = 9
var height: int = 9
var mine_count: int = 10
var difficulty: Difficulty = Difficulty.BEGINNER
var state: GameState = GameState.READY

var revealed_count: int = 0
var flag_count: int = 0
var mines_generated: bool = false

## Flat arrays indexed by y * width + x for fast access and clean resets.
var _mines: PackedByteArray = PackedByteArray()
var _revealed: PackedByteArray = PackedByteArray()
var _flagged: PackedByteArray = PackedByteArray()
var _triggered: PackedByteArray = PackedByteArray()
var _adjacent: PackedByteArray = PackedByteArray()

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	setup_difficulty(Difficulty.BEGINNER)


func setup_difficulty(new_difficulty: Difficulty) -> void:
	difficulty = new_difficulty
	var cfg: Dictionary = DIFFICULTY_CONFIGS[new_difficulty]
	setup(cfg["width"], cfg["height"], cfg["mines"])


## Initializes a deterministic board for fair 1v1 matches using a shared seed
## and automatically reveals the shared safe starting cell.
func setup_seeded_match(new_difficulty: Difficulty, seed_value: int, start_x: int, start_y: int) -> void:
	setup_difficulty(new_difficulty)
	var sx := clampi(start_x, 0, width - 1)
	var sy := clampi(start_y, 0, height - 1)
	var seeded_rng := RandomNumberGenerator.new()
	seeded_rng.seed = seed_value
	_generate_mines(sx, sy, seeded_rng)
	state = GameState.PLAYING
	_flood_reveal(sx, sy)
	_check_win()


func setup(new_width: int, new_height: int, new_mine_count: int) -> void:
	width = maxi(new_width, 2)
	height = maxi(new_height, 2)
	var total_cells := width * height
	mine_count = clampi(new_mine_count, 1, total_cells - 1)

	state = GameState.READY
	revealed_count = 0
	flag_count = 0
	mines_generated = false

	_mines.resize(total_cells)
	_mines.fill(0)
	_revealed.resize(total_cells)
	_revealed.fill(0)
	_flagged.resize(total_cells)
	_flagged.fill(0)
	_triggered.resize(total_cells)
	_triggered.fill(0)
	_adjacent.resize(total_cells)
	_adjacent.fill(0)


func reset() -> void:
	setup(width, height, mine_count)


func is_in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < width and y >= 0 and y < height


func _idx(x: int, y: int) -> int:
	return y * width + x


func has_mine(x: int, y: int) -> bool:
	if not is_in_bounds(x, y):
		return false
	return _mines[_idx(x, y)] == 1


func is_revealed(x: int, y: int) -> bool:
	if not is_in_bounds(x, y):
		return false
	return _revealed[_idx(x, y)] == 1


func is_flagged(x: int, y: int) -> bool:
	if not is_in_bounds(x, y):
		return false
	return _flagged[_idx(x, y)] == 1


func is_triggered_mine(x: int, y: int) -> bool:
	if not is_in_bounds(x, y):
		return false
	return _triggered[_idx(x, y)] == 1


func get_adjacent_mines(x: int, y: int) -> int:
	if not is_in_bounds(x, y):
		return 0
	return _adjacent[_idx(x, y)]


func get_remaining_mines() -> int:
	return mine_count - flag_count


func get_total_safe_cells() -> int:
	return (width * height) - mine_count


func get_progress_ratio() -> float:
	var total_safe := get_total_safe_cells()
	if total_safe <= 0:
		return 1.0
	return clampf(float(revealed_count) / float(total_safe), 0.0, 1.0)


func is_game_over() -> bool:
	return state == GameState.WON or state == GameState.LOST


func count_adjacent_flags(x: int, y: int) -> int:
	var count := 0
	for offset in NEIGHBOR_OFFSETS:
		var nx := x + offset.x
		var ny := y + offset.y
		if is_in_bounds(nx, ny) and is_flagged(nx, ny):
			count += 1
	return count


## Toggles a flag on an unrevealed cell. Returns true if the board changed.
func toggle_flag(x: int, y: int) -> bool:
	if is_game_over() or not is_in_bounds(x, y):
		return false
	var index := _idx(x, y)
	if _revealed[index] == 1:
		return false

	if _flagged[index] == 1:
		_flagged[index] = 0
		flag_count -= 1
	else:
		_flagged[index] = 1
		flag_count += 1
	return true


## Reveals a single cell (and flood-fills if it has 0 adjacent mines).
## Returns true if the board changed.
func reveal(x: int, y: int) -> bool:
	if is_game_over() or not is_in_bounds(x, y):
		return false

	var index := _idx(x, y)
	if _revealed[index] == 1 or _flagged[index] == 1:
		return false

	if not mines_generated:
		_generate_mines(x, y)
		state = GameState.PLAYING

	if _mines[index] == 1:
		_revealed[index] = 1
		_triggered[index] = 1
		_handle_loss()
		return true

	_flood_reveal(x, y)
	_check_win()
	return true


## Chords an already-revealed numbered cell: if adjacent flags equal its number,
## reveals all unflagged, unrevealed neighbors. Returns true if the board changed.
func chord(x: int, y: int) -> bool:
	if state != GameState.PLAYING or not is_in_bounds(x, y):
		return false
	if not is_revealed(x, y):
		return false

	var needed := get_adjacent_mines(x, y)
	if needed <= 0 or count_adjacent_flags(x, y) != needed:
		return false

	var changed := false
	var hit_mine := false

	for offset in NEIGHBOR_OFFSETS:
		var nx := x + offset.x
		var ny := y + offset.y
		if not is_in_bounds(nx, ny):
			continue
		var n_idx := _idx(nx, ny)
		if _revealed[n_idx] == 1 or _flagged[n_idx] == 1:
			continue

		changed = true
		if _mines[n_idx] == 1:
			_revealed[n_idx] = 1
			_triggered[n_idx] = 1
			hit_mine = true
		else:
			_flood_reveal(nx, ny)

	if hit_mine:
		_handle_loss()
	elif changed:
		_check_win()

	return changed


func _generate_mines(safe_x: int, safe_y: int, rng: RandomNumberGenerator = null) -> void:
	var active_rng: RandomNumberGenerator = rng if rng != null else _rng
	var total_cells := width * height
	var safe_indices: Dictionary = {}

	# Prefer keeping the entire 3x3 area around the first click mine-free
	# so the player gets an opening when the board has enough room.
	var protect_neighbors := (total_cells - 9) >= mine_count
	safe_indices[_idx(safe_x, safe_y)] = true
	if protect_neighbors:
		for offset in NEIGHBOR_OFFSETS:
			var nx := safe_x + offset.x
			var ny := safe_y + offset.y
			if is_in_bounds(nx, ny):
				safe_indices[_idx(nx, ny)] = true

	var candidates: Array[int] = []
	for i in range(total_cells):
		if not safe_indices.has(i):
			candidates.append(i)

	# Fisher-Yates partial shuffle for uniform mine placement.
	var to_place := mini(mine_count, candidates.size())
	for i in range(to_place):
		var j := active_rng.randi_range(i, candidates.size() - 1)
		var tmp := candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
		_mines[candidates[i]] = 1

	# Precompute adjacent mine counts for all cells.
	for y in range(height):
		for x in range(width):
			var idx := _idx(x, y)
			if _mines[idx] == 1:
				_adjacent[idx] = 0
				continue
			var count := 0
			for offset in NEIGHBOR_OFFSETS:
				var nx := x + offset.x
				var ny := y + offset.y
				if is_in_bounds(nx, ny) and _mines[_idx(nx, ny)] == 1:
					count += 1
			_adjacent[idx] = count

	mines_generated = true


func _flood_reveal(start_x: int, start_y: int) -> void:
	var stack: Array[Vector2i] = [Vector2i(start_x, start_y)]

	while not stack.is_empty():
		var cell: Vector2i = stack.pop_back()
		var idx := _idx(cell.x, cell.y)
		if _revealed[idx] == 1 or _flagged[idx] == 1 or _mines[idx] == 1:
			continue

		_revealed[idx] = 1
		revealed_count += 1

		if _adjacent[idx] == 0:
			for offset in NEIGHBOR_OFFSETS:
				var nx := cell.x + offset.x
				var ny := cell.y + offset.y
				if is_in_bounds(nx, ny):
					var n_idx := _idx(nx, ny)
					if _revealed[n_idx] == 0 and _flagged[n_idx] == 0 and _mines[n_idx] == 0:
						stack.append(Vector2i(nx, ny))


func _handle_loss() -> void:
	state = GameState.LOST


func _check_win() -> void:
	var safe_cells := (width * height) - mine_count
	if revealed_count >= safe_cells:
		state = GameState.WON
		# Auto-flag all remaining mines on victory.
		var total_cells := width * height
		for i in range(total_cells):
			if _mines[i] == 1 and _flagged[i] == 0:
				_flagged[i] = 1
				flag_count += 1
