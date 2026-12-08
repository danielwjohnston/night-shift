extends RefCounted
## Makes random levels of a chosen difficulty and keeps only those it has solved.
## Meant to run on its own thread.

const BlockLevel := preload("res://BlockLevel.gd")
const ROWS := 10
const FEATURES: Array[String] = ["gate", "power", "belt", "bridge", "crack", "teleport", "spring", "light", "coat"]

var cancelled := false
var hurry := false # someone is waiting: the best level so far will do
var first_look := 5000 # most new maps are hopeless, so they get less time
var search_limit := 60000 # positions to look at before giving up on a map
var improving := 0.7 # how often to change the best map so far instead of making a new one
var random := RandomNumberGenerator.new()
var seconds := 6.0 # how long to look for a level of just the right difficulty
var ground: Array[int] = []
var taken: Array[bool] = [] # columns that already have something special


## The higher the number, the longer the solution and the more kinds of machinery together.
func make(number: int) -> Dictionary:
	var features: Array[String] = []
	if number % 5 != 0: # now and then a level with blocks only
		var pool := FEATURES.duplicate()
		@warning_ignore("integer_division")
		for i in clampi(1 + (number - 1) / 8, 1, 2):
			features.append(pool.pop_at(random.randi_range(0, pool.size() - 1)))
			for group: Array in [["power", "light", "coat"], ["gate", "coat"]]: # one special block, one kind of laser
				if features[-1] in group:
					for feature: String in group:
						pool.erase(feature)
	seconds = 6.0 + minf(number, 50) * 0.5 # long solutions are harder to find
	return find(features, mini(22 + number, 60) + random.randi_range(-3, 5))


## Looks for a level with these features that takes about `target` moves.
## Returns {"map": text, "fewest": moves, "path": the moves as digits}, or an empty dictionary if cancelled.
func find(features: Array[String], target: int) -> Dictionary:
	var best := {}
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	var give_up := Time.get_ticks_msec() + 4000
	while not cancelled and (best.is_empty() or (not hurry and Time.get_ticks_msec() < until)):
		if best.is_empty() and Time.get_ticks_msec() > give_up: # they do not go together well
			features = features.slice(0, -1)
			give_up = Time.get_ticks_msec() + 4000
		# Most of the time, try to improve on the best one so far
		var fresh := best.is_empty() or random.randf() >= improving
		var map := _random_map(features) if fresh else _move_blocks(best.map)
		var level := BlockLevel.new()
		if not map or not level.parse(map):
			continue
		var deepest := 1000 if best.is_empty() else target + absi(best.fewest - target) - 1 # anything longer is no better
		var solution := level.solve(level.start, first_look if fresh else search_limit, deepest)
		if solution.is_empty() or solution.lifts < (2 if features.is_empty() else 1) or solution.path.size() < 18:
			continue
		var moves: int = solution.path.size()
		if not best.is_empty() and absi(moves - target) >= absi(best.fewest - target):
			continue
		if not _machinery_matters(map, features, moves):
			continue
		best = {"map": map, "fewest": moves, "path": BlockLevel.path_text(solution.path)}
		if absi(moves - target) <= 3:
			break
	if cancelled:
		return {}
	if random.randf() < 0.5:
		best.map = _mirror(best.map)
		best.path = best.path.replace("0", "x").replace("1", "0").replace("x", "1") # left and right
	return best


## The machinery must change the solution, not just be there. (Gates, sockets and tubes are always needed.)
func _machinery_matters(map: String, features: Array[String], moves: int) -> bool:
	for feature in features:
		if feature in ["gate", "power", "coat"]:
			continue
		var helps := feature in ["teleport", "spring"] # the others are in the way
		var plain := map
		for mark: String in {"belt": ["(", ")"], "bridge": ["P", "Q"], "crack": ["c"], "light": ["L"], "teleport": ["T"], "spring": ["j"]}[feature]:
			plain = plain.replace(mark, "." if helps else "#")
		var level := BlockLevel.new()
		level.parse(plain)
		# With it gone, the level must take at least three moves more, or three fewer
		if level.solve(level.start, search_limit, moves + 2 if helps else moves - 3).is_empty() != helps:
			return false
	return true


func _random_map(features: Array[String]) -> String:
	var width := random.randi_range(16, 20 + maxi(1, features.size()))
	ground.clear()
	taken.clear()
	var level := random.randi_range(2, 4)
	for x in width:
		if random.randf() < 0.35:
			level = clampi(level + random.randi_range(-3, 3), 1, 6)
		ground.append(level)
		taken.append(x < 3 or x > width - 4)
	ground[1] = ground[2]
	ground[width - 2] = ground[width - 3]

	# Machinery that shapes the ground comes first
	var cliff := 0 # the last column of the high part
	if "teleport" in features or "spring" in features:
		cliff = random.randi_range(4, 8)
		var low := mini(ground[cliff + 1], 4)
		ground[cliff + 1] = low
		var high := mini(low + random.randi_range(3, 4), 7)
		for x in cliff + 1:
			ground[x] = maxi(ground[x], high) if x == cliff else high
		if "spring" in features:
			taken[cliff + 1] = true
	var crack := Vector2i.ZERO
	var light := Vector2i.ZERO
	var flat := Vector2i.ZERO # where the beam runs
	if "crack" in features:
		crack = _strip(random.randi_range(2, 3), 4, width - 4)
		if crack.y == 0:
			return ""
		_dig(crack, random.randi_range(4, 5))
	if "light" in features:
		flat = _strip(6, 6, width - 4)
		if flat.y == 0 or taken[flat.x + 6]:
			return ""
		taken[flat.x + 6] = true
		light = _strip(random.randi_range(2, 3), 3, flat.x - 1)
		if light.y == 0:
			return ""
		_dig(light, random.randi_range(4, 5))
		var floor_height := random.randi_range(3, 5)
		for x in range(flat.x, flat.x + 6):
			ground[x] = floor_height
		ground[flat.x + 6] = floor_height + 1
	var belt := Vector2i.ZERO # first column, length
	var bridge := Vector2i.ZERO
	if "belt" in features:
		belt = _strip(random.randi_range(3, 5), 3, width - 7)
		if belt.y == 0:
			return ""
		var top := random.randi_range(2, 4)
		for x in range(belt.x, belt.x + belt.y):
			ground[x] = top
		ground[belt.x - 1] = clampi(ground[belt.x - 1], top, top + 1)
	var deck := 0
	if "bridge" in features:
		bridge = _strip([1, 2, 2, 4][random.randi_range(0, 3)], 4, width - 4)
		if bridge.y == 0:
			return ""
		deck = random.randi_range(4, 5)
		_dig(bridge, deck)

	var rows: Array[String] = []
	for y in ROWS:
		var row := ""
		for x in width:
			row += "#" if x == 0 or x == width - 1 or y == 0 or ROWS - y <= ground[x] else "."
		rows.append(row)
	for x in range(belt.x, belt.x + belt.y):
		rows[ROWS - ground[x]][x] = ")" # against the way to the door
	for i in bridge.y:
		# A long bridge has two halves that take turns, the nearer one first
		rows[ROWS - deck][bridge.x + i] = "Q" if bridge.y == 4 and i < 2 else "P"
	for x in range(crack.x, crack.x + crack.y):
		rows[ROWS - ground[crack.x - 1]][x] = "c"
	for x in range(light.x, light.x + light.y):
		rows[ROWS - ground[light.x - 1]][x] = "L"
	if flat.y:
		rows[ROWS - ground[flat.x + 6]][flat.x + 6] = "{"
		rows[maxi(2, ROWS - ground[flat.x] - 1 - random.randi_range(3, 4))][flat.x + random.randi_range(0, 3)] = "R"
		var prism := _column(3, width - 4)
		if prism == 0:
			return ""
		_put(rows, prism, "M")
	if "spring" in features:
		_put(rows, cliff + 1, "j")
	if "teleport" in features:
		var high := _column(3, cliff)
		var low := _column(cliff + 1, width - 4)
		if high == 0 or low == 0:
			return ""
		_put(rows, high, "T")
		_put(rows, low, "T")
	_put(rows, 1, "D")
	_put(rows, width - 2, "<")

	if "gate" in features or "coat" in features:
		var gate := _column(4, width - 8)
		if gate == 0:
			return ""
		for y in range(1, ROWS - ground[gate]):
			rows[y][gate] = "G"
		if "coat" in features:
			var tube := _column(gate + 2, width - 4)
			if tube == 0:
				return ""
			_put(rows, tube, "U")
		for i in (random.randi_range(1, 2) if "gate" in features else 0):
			var plate := _column(gate + 2, width - 4)
			if plate == 0:
				return ""
			_put(rows, plate, "o")
	if "belt" in features:
		var switch := _column(belt.x + belt.y, width - 3)
		if switch == 0:
			return ""
		_put(rows, switch, "t")
	var blocks := random.randi_range(2, BlockLevel.MAX_BLOCKS)
	blocks = mini(blocks, _most_blocks("\n".join(rows)) - int("power" in features))
	if "power" in features:
		var socket := _column(3, width - 4)
		var cell := _column(3, width - 4)
		if socket == 0 or cell == 0:
			return ""
		_put(rows, socket, "S")
		_put(rows, cell, "B")
	for i in blocks:
		_drop_block(rows, random.randi_range(3, width - 4))
	return "\n".join(rows)


## The same level with one or two blocks in other places, or one more or fewer.
func _move_blocks(map: String) -> String:
	var rows: Array[String] = []
	var columns: Array[int] = []
	for row in map.split("\n"):
		for x in row.length():
			if row[x] == "b":
				columns.append(x)
		rows.append(row.replace("b", "."))
	var most := _most_blocks(map)
	for i in random.randi_range(1, 2):
		if columns.size() > 2 and random.randf() < 0.8:
			columns.remove_at(random.randi_range(0, columns.size() - 1))
		if columns.size() < most:
			columns.append(random.randi_range(3, rows[0].length() - 4))
	for x in columns:
		_drop_block(rows, x)
	return "\n".join(rows)


## How many ordinary blocks there is room for.
func _most_blocks(map: String) -> int:
	return BlockLevel.MAX_BLOCKS - int("B" in map or "M" in map or "U" in map) - int("c" in map)


## A pit with level ground on both sides.
func _dig(strip: Vector2i, deck: int) -> void:
	for x in range(strip.x, strip.x + strip.y):
		ground[x] = 1
	for x: int in [strip.x - 1, strip.x + strip.y]:
		ground[x] = deck
		taken[x] = true


func _drop_block(rows: Array[String], x: int) -> void:
	var y := 1
	while rows[y + 1][x] == ".":
		y += 1
	if y > 2 and rows[y][x] == "." and rows[y + 1][x] in ["#", "b"]:
		rows[y][x] = "b"


## Puts a mark on the ground in column x.
func _put(rows: Array[String], x: int, mark: String) -> void:
	rows[ROWS - ground[x] - 1][x] = mark


## A free column between from and to, or 0.
func _column(from: int, to: int) -> int:
	var free: Array[int] = []
	for x in range(from, to + 1):
		if not taken[x]:
			free.append(x)
	if free.is_empty():
		return 0
	var x := free[random.randi_range(0, free.size() - 1)]
	taken[x] = true
	return x


## A free stretch of columns as (first, length), or a length of 0.
func _strip(length: int, from: int, to: int) -> Vector2i:
	for attempt in 12:
		var first := random.randi_range(from, maxi(from, to - length))
		if true in taken.slice(first, first + length):
			continue
		for x in range(first, first + length):
			taken[x] = true
		return Vector2i(first, length)
	return Vector2i.ZERO


## Half of the levels run from left to right instead.
func _mirror(map: String) -> String:
	var rows := PackedStringArray()
	for row in map.split("\n"):
		rows.append(row.reverse().replace("<", ">").replace(")", "(").replace("{", "}"))
	return "\n".join(rows)