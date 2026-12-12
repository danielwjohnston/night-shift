extends RefCounted
## One level: its map, the rules for moving, and a solver.
##
## A position in the game is a single whole number, which keeps undo and the solver simple and fast:
## bits 0-7 the player's cell, bit 8 facing right, bit 9 carrying, then 8 bits for each of six blocks,
## bit 58 belts stopped, bits 59-60 the beat. Cells are numbered row by row; cell 0 is always a wall,
## so 0 means "no block". Ordinary blocks are kept lowest first. If the level has a power cell it has
## the first place to itself, which is empty while it is being carried. A prism works the same way.
## With a coating tube, that place is for the one coated block, and bits 61-62 say how much coat is left.
## Levels with cracked floors have at most five blocks; the sixth place says which pieces are gone.
##
## The world only changes when the player makes a move, so every level can be solved and checked.

enum { LEFT, RIGHT, UP, USE, WAIT }

const FACING_RIGHT := 256
const CARRYING := 512
const BLOCK_SHIFT := 10
const MAX_BLOCKS := 6
const BROKEN_SHIFT := 50
const STOPPED := 1 << 58
const BEAT_SHIFT := 59
const CORE := (1 << 58) - 1
const COAT_SHIFT := 61
const COAT := 3 # how many moves in a laser a new coat lasts
const JUMP := 4 # how high a spring throws you, or half of that with something in your hands

var width := 0
var height := 0
var walls := PackedByteArray() # belts count as walls too
var door := 0
var start := 0
var plates: Array[int] = [] # o: every plate must be pressed...
var gates: Array[int] = [] # G: ...to open the gates
var socket := 0 # S: the door only works with the power cell (B) here
var has_cell := false
var switches: Array[int] = [] # t: stepping on one stops or starts the belts
var belts := {} # ( and ): cell -> -1 or 1
var bridges: Array[int] = [] # P: solid on beats 0 and 1
var late_bridges: Array[int] = [] # Q: solid on beats 2 and 3
var cracked: Array[int] = [] # c: a floor that breaks when the player steps off it
var portals: Array[int] = [] # T: none or two; whatever enters one comes out of the other
var springs: Array[int] = [] # j: throws the player up and one step ahead
var emitters := {} # { and }: cell -> -1 or 1, where the light beam goes
var receivers: Array[int] = [] # R: light on all of them...
var light_bridges: Array[int] = [] # L: ...makes these solid
var is_prism := false # M: the special block is a prism, which turns the beam upwards
var tubes: Array[int] = [] # U: coats a block that is put or carried here
var chutes: Array[int] = [] # h: a hatch in the floor; people walk over it, ordinary blocks drop through it
var supply := 0 # how many ordinary blocks there are at the start
var touchy := PackedByteArray() # 1 where the player being there can change something else
var all_blocks := (1 << 48) - 1
var special := false # has any of the above
var exhausted := false # the last solve() looked at every position there is
var can_wait := false
var cancelled := false # set from outside to make solve() give up early


## Reads a map: # wall, b block, D door, < or > the player, and the marks above.
## Returns false if it is not a usable level.
func parse(text: String) -> bool:
	var rows := PackedStringArray()
	for row in text.strip_edges().split("\n"):
		rows.append(row.strip_edges())
	height = rows.size()
	width = rows[0].length()
	if width < 3 or height < 3 or width * height > 255:
		return false
	walls.resize(width * height)
	walls.fill(0)
	var blocks: Array[int] = []
	var cell_at := 0
	var player := 0
	for y in height:
		if rows[y].length() != width:
			return false
		for x in width:
			var cell := y * width + x
			var mark := rows[y][x]
			if mark == "#":
				walls[cell] = 1
				continue
			if x == 0 or y == 0 or x == width - 1 or y == height - 1:
				return false # the rules rely on a closed border
			match mark:
				".": pass
				"b": blocks.append(cell)
				"B": cell_at = cell
				"M":
					cell_at = cell
					is_prism = true
				"T": portals.append(cell)
				"U": tubes.append(cell)
				"j": springs.append(cell)
				"L": light_bridges.append(cell)
				"h":
					walls[cell] = 1
					chutes.append(cell)
				"c", "R", "{", "}":
					walls[cell] = 1
					if mark == "c":
						cracked.append(cell)
					elif mark == "R":
						receivers.append(cell)
					else:
						emitters[cell] = 1 if mark == "}" else -1
				"D": door = cell
				"<": player = cell
				">": player = cell | FACING_RIGHT
				"o": plates.append(cell)
				"G": gates.append(cell)
				"S": socket = cell
				"t": switches.append(cell)
				"P": bridges.append(cell)
				"Q": late_bridges.append(cell)
				"(", ")":
					walls[cell] = 1
					belts[cell] = 1 if mark == ")" else -1
				_: return false
	has_cell = cell_at != 0 or not tubes.is_empty()
	if door == 0 or player == 0 or blocks.size() + int(has_cell) + int(not cracked.is_empty()) > MAX_BLOCKS or (cell_at != 0 and not is_prism) != (socket != 0) or (cell_at != 0 and not tubes.is_empty()) or cracked.size() > 8 or portals.size() not in [0, 2] or (gates.is_empty() and not plates.is_empty()):
		return false
	if not chutes.is_empty() and not gates.is_empty():
		return false # sent() would count burned blocks too
	supply = blocks.size()
	can_wait = not (belts.is_empty() and bridges.is_empty() and late_bridges.is_empty())
	touchy.resize(width * height)
	touchy.fill(0)
	for cells: Array in [plates, gates, portals, springs, tubes, switches, light_bridges]:
		for cell: int in cells:
			touchy[cell] = 1
	for cells: Array in [cracked, belts.keys()]:
		for cell: int in cells:
			touchy[cell - width] = 1
	special = can_wait or has_cell or not (gates.is_empty() and cracked.is_empty() and portals.is_empty() and springs.is_empty() and emitters.is_empty() and chutes.is_empty())
	if not cracked.is_empty():
		all_blocks = (1 << 40) - 1
	start = player | _pack(blocks, cell_at)
	return true


## Every block that is not being carried, the power cell or prism included.
func blocks_of(state: int) -> Array[int]:
	var blocks: Array[int] = []
	var rest := (state >> BLOCK_SHIFT) & all_blocks
	while rest:
		if rest & 255:
			blocks.append(rest & 255)
		rest >>= 8
	return blocks


## Where the power cell or prism lies, or 0.
func power_cell(state: int) -> int:
	return (state >> BLOCK_SHIFT) & 255 if has_cell else 0


func carries_power_cell(state: int) -> bool:
	return has_cell and state & CARRYING != 0 and power_cell(state) == 0 and (tubes.is_empty() or coat(state) > 0)


## How much longer the coated block can stand a laser; 0 if there is no coated block.
func coat(state: int) -> int:
	return (state >> COAT_SHIFT) & 3


func powered(state: int) -> bool:
	return socket == 0 or power_cell(state) == socket


func belts_run(state: int) -> bool:
	return state & STOPPED == 0


func beat(state: int) -> int:
	return (state >> BEAT_SHIFT) & 3


## Which pieces of cracked floor are gone, one bit each.
func broken(state: int) -> int:
	return (state >> BROKEN_SHIFT) & 255 if not cracked.is_empty() else 0


## How many blocks have gone down the chute.
func sent(state: int) -> int:
	if chutes.is_empty():
		return 0
	var here := blocks_of(state).size() - int(power_cell(state) != 0)
	return supply - here - int(state & CARRYING != 0 and not carries_power_cell(state))


## The cells that an emitter's beam passes, up to and including the one that stops it.
func beam(emitter: int, state: int) -> Array[int]:
	return _beam(emitter, blocks_of(state), power_cell(state), broken(state))


func lit(state: int) -> bool:
	return _lit(blocks_of(state), power_cell(state), broken(state))


func _beam(emitter: int, blocks: Array[int], prism: int, gone: int) -> Array[int]:
	var path: Array[int] = [emitter]
	var step: int = emitters[emitter]
	var cell := emitter
	while true:
		cell += step
		path.append(cell)
		if is_prism and cell == prism and step != -width:
			step = -width
		elif cell in blocks or (walls[cell] and not (cell in cracked and gone & 1 << cracked.find(cell))):
			break
	return path


func _lit(blocks: Array[int], prism: int, gone: int) -> bool:
	if receivers.is_empty():
		return false
	var reached: Array[int] = []
	for emitter: int in emitters:
		reached.append(_beam(emitter, blocks, prism, gone)[-1])
	for receiver in receivers:
		if receiver not in reached:
			return false
	return true


func plates_down(state: int) -> bool:
	return _plates_down(state & 255, blocks_of(state))


func gates_open(state: int) -> bool:
	return _pressed(state & 255, blocks_of(state))


## The gates are lasers. For safety they also stay off while the player is in one.
func _pressed(player: int, blocks: Array[int]) -> bool:
	return player in gates or _plates_down(player, blocks)


## Lasers without any plates are always on.
func _plates_down(player: int, blocks: Array[int]) -> bool:
	if plates.is_empty():
		return gates.is_empty()
	for plate in plates:
		if plate != player and plate not in blocks:
			return false
	return true


func _pack(blocks: Array[int], cell_at := 0) -> int:
	blocks.sort()
	var packed := 0
	var shift := BLOCK_SHIFT
	if has_cell:
		packed = cell_at << shift
		shift += 8
	for block in blocks:
		packed |= block << shift
		shift += 8
	return packed


func won(state: int) -> bool:
	return state & 255 == door and powered(state)


## Returns the new position, or -1 if nothing would change.
func move(state: int, action: int) -> int:
	if special:
		return _move_special(state, action)
	var solid := walls.duplicate()
	for block in blocks_of(state):
		solid[block] = 1
	return _move(state, action, solid)


## What the player does. `solid` says which cells are in the way.
func _move(state: int, action: int, solid: PackedByteArray) -> int:
	var cell := state & 255
	var carrying := state & CARRYING != 0

	if action == LEFT or action == RIGHT:
		var turned := (state & ~FACING_RIGHT) | (FACING_RIGHT if action == RIGHT else 0)
		var target := cell + (1 if action == RIGHT else -1)
		# A carried block is held overhead and needs room too
		if solid[target] or (carrying and solid[target - width]):
			return -1 if turned == state else turned
		# In special levels the beat changes first; _move_special() then lets the player fall
		while not special and target != door and not solid[target + width]:
			target += width
		return (turned & ~255) | target

	if action == WAIT:
		return -1

	var ahead := cell + (1 if state & FACING_RIGHT else -1)
	var above := ahead - width

	if action == UP:
		if not solid[ahead] or solid[above] or solid[cell - width]:
			return -1
		if carrying and (above < width or solid[above - width] or solid[cell - 2 * width]):
			return -1
		return (state & ~255) | above

	if solid[above]:
		return -1
	var cell_at := power_cell(state)
	var blocks := blocks_of(state)
	blocks.erase(cell_at)
	if not carrying:
		if solid[cell - width]:
			return -1
		if ahead == cell_at and cell_at:
			return (state & 511) | CARRYING | _pack(blocks)
		if ahead not in blocks:
			return -1
		blocks.erase(ahead)
		return (state & 511) | CARRYING | _pack(blocks, cell_at)

	# Put the block down: it goes on top of whatever is ahead, or falls to the ground
	var spot := above
	while spot != door and not solid[spot + width]:
		spot += width
	if spot == door:
		return -1
	if carries_power_cell(state):
		return (state & 511) | _pack(blocks, spot)
	blocks.append(spot)
	return (state & 511) | _pack(blocks, cell_at)


## The player's move, then the world's: the beat goes on, belts carry things, whatever has lost its
## footing falls, and then springs and teleporters do their work.
func _move_special(state: int, action: int) -> int:
	var blocks := blocks_of(state)
	var solid := _solid(state & 255, state & CARRYING != 0, blocks, beat(state), power_cell(state), broken(state), coat(state))
	return _step(state, action, blocks, solid, _is_calm(state, blocks))


## True if just walking away from here cannot change anything but the player's place.
func _is_calm(state: int, blocks: Array[int]) -> bool:
	var player := state & 255
	if touchy[player] or touchy[player - width] or not (bridges.is_empty() and late_bridges.is_empty()):
		return false
	if (player - width) in blocks or (state & CARRYING and (player - 2 * width) in blocks):
		return false # it would come down
	if not belts.is_empty() and not state & STOPPED:
		for block in blocks:
			if belts.has(block + width):
				return false
	return not (coat(state) and power_cell(state) in gates)


func _step(state: int, action: int, old_blocks: Array[int], start_solid: PackedByteArray, calm: bool) -> int:
	if calm and action < USE:
		var walked := _move(state, action, start_solid)
		if walked < 0:
			return -1
		var at := walked & 255
		while at != door and not start_solid[at + width]:
			at += width
		if not touchy[at]:
			return (walked & ~255) | at

	var beat_now := beat(state)
	var gone := broken(state)
	var layers := coat(state)
	var core := state & (CORE | 3 << COAT_SHIFT) & ~(gone << BROKEN_SHIFT)
	var old_player := state & 255
	var next := core
	if action == WAIT:
		if not can_wait:
			return -1
	else:
		next = _move(core, action, start_solid)
		if next < 0:
			return -1

	var player := next & 255
	var carrying := next & CARRYING != 0
	var blocks := blocks_of(next)
	var cell_at := power_cell(next)
	if not (bridges.is_empty() and late_bridges.is_empty()):
		beat_now = (beat_now + 1) & 3
	var stopped := state & STOPPED
	if player != old_player and old_player + width in cracked:
		gone |= 1 << cracked.find(old_player + width)

	if not belts.is_empty() and not stopped:
		var solid := _solid(player, carrying, blocks, beat_now, cell_at, gone, layers)
		for direction: int in [1, -1]:
			blocks.sort()
			if direction == 1:
				blocks.reverse() # the one in front goes first
			for i in blocks.size():
				var block := blocks[i]
				var to := block + direction
				if belts.get(block + width, 0) != direction or solid[to] or to == door or to == player or (carrying and to == player - width):
					continue
				solid[block] = 0
				solid[to] = 1
				blocks[i] = to
				if block == cell_at:
					cell_at = to
		var push: int = belts.get(player + width, 0)
		if push and player != door and not solid[player + push] and not (carrying and solid[player + push - width]):
			player += push

	for stage in (1 if portals.is_empty() and springs.is_empty() else 4):
		var falling := true
		var solid: PackedByteArray
		while falling:
			falling = false
			if not gates.is_empty() and not _pressed(player, blocks): # a laser burns ordinary blocks
				for gate in gates:
					if gate != cell_at:
						blocks.erase(gate)
			for chute in chutes:
				if chute - width != cell_at:
					blocks.erase(chute - width)
			solid = _solid(player, carrying, blocks, beat_now, cell_at, gone, layers)
			blocks.sort()
			for i in range(blocks.size() - 1, -1, -1):
				var below := blocks[i] + width
				if solid[below] or below == player or below == door or (carrying and below == player - width):
					continue
				solid[blocks[i]] = 0
				solid[below] = 1
				if blocks[i] == cell_at:
					cell_at = below
				blocks[i] = below
				falling = true
			if player != door and not solid[player + width]:
				player += width
				falling = true

		if stage == 0: # blocks that have just entered a teleporter
			for i in portals.size():
				var from := portals[i]
				var to := portals[1 - i]
				if from in blocks and from not in old_blocks and not solid[to] and to != player and not (carrying and to == player - width):
					blocks[blocks.find(from)] = to
					if from == cell_at:
						cell_at = to
					break
		elif stage == 1:
			if player in springs and (player != old_player or (next ^ state) & FACING_RIGHT):
				player = _jump(player, carrying, 1 if next & FACING_RIGHT else -1, solid)
		elif stage == 2 and player in portals and player != old_player:
			var to := portals[1 - portals.find(player)]
			if not solid[to] and not (carrying and solid[to - width]):
				player = to

	if not tubes.is_empty():
		if layers and not _plates_down(player, blocks) and (cell_at in gates or (carrying and not cell_at and player in gates)):
			layers -= 1
			if not layers:
				cell_at = 0 # an ordinary block again
		if carrying and player in tubes: # the newest coat is the only one that holds
			cell_at = 0
			layers = COAT
		else:
			for tube in tubes:
				if tube in blocks and tube not in old_blocks:
					cell_at = tube
					layers = COAT

	if player in switches and player != old_player:
		stopped ^= STOPPED
	if cell_at:
		blocks.erase(cell_at)
	return player | (next & (FACING_RIGHT | CARRYING)) | _pack(blocks, cell_at) | (gone << BROKEN_SHIFT) | stopped | (beat_now << BEAT_SHIFT) | (layers << COAT_SHIFT)


## Where a spring at this cell throws the player, before falling.
func jump_from(spring: int, state: int) -> int:
	var carrying := state & CARRYING != 0
	var solid := _solid(state & 255, carrying, blocks_of(state), beat(state), power_cell(state), broken(state), coat(state))
	return _jump(spring, carrying, 1 if state & FACING_RIGHT else -1, solid)


## Straight up, then one step ahead from the highest place where there is room. Stays put if there is none.
func _jump(player: int, carrying: bool, ahead: int, solid: PackedByteArray) -> int:
	@warning_ignore("integer_division")
	var most := JUMP / 2 if carrying else JUMP
	var best := player
	var cell := player
	for i in most:
		cell -= width
		if solid[cell] or (carrying and solid[cell - width]):
			break
		if not solid[cell + ahead] and not (carrying and solid[cell + ahead - width]):
			best = cell + ahead
	return best


## Bridges never appear inside the player.
func _solid(player: int, carrying: bool, blocks: Array[int], beat_now: int, cell_at: int, gone: int, layers: int) -> PackedByteArray:
	var solid := walls.duplicate()
	for i in cracked.size():
		if gone & 1 << i:
			solid[cracked[i]] = 0
	# A coated block overhead keeps the laser off you
	if not gates.is_empty() and not (layers and carrying and not cell_at) and not _pressed(player, blocks):
		for gate in gates:
			solid[gate] = 1
	for bridge in (bridges if beat_now < 2 else late_bridges):
		solid[bridge] = 1
	if not light_bridges.is_empty() and _lit(blocks, cell_at, gone):
		for bridge in light_bridges:
			solid[bridge] = 1
	solid[player] = 0
	if carrying:
		solid[player - width] = 0
	for block in blocks:
		solid[block] = 1
	return solid


## A solution as text, one digit for each move, and back.
static func path_text(path: PackedByteArray) -> String:
	var text := ""
	for action in path:
		text += str(action)
	return text


static func path_from(text: String) -> PackedByteArray:
	var path := PackedByteArray()
	for digit in text:
		path.append(clampi(digit.to_int(), LEFT, WAIT))
	return path


## Finds a way to the door with the fewest moves and, among those, the fewest lifts.
## Positions are explored in layers, one move at a time, so the first layer with the door is the minimum.
## Returns {"path": actions, "lifts": number}, or an empty dictionary if there is no way
## (or more than `limit` positions, or `deepest` moves, would be needed).
## With `sending`, exactly that many blocks must have gone down the chute.
func solve(from: int, limit: int, deepest := 100000, sending := -1) -> Dictionary:
	exhausted = false
	if won(from) and (sending < 0 or sent(from) == sending):
		return {"path": PackedByteArray(), "lifts": 0}
	var states := PackedInt64Array([from])
	var parents := PackedInt32Array([-1])
	var actions := PackedByteArray([0])
	var lifts := PackedInt32Array([0])
	var seen := {from: 0}
	var solid := walls.duplicate()
	var first := 0
	var choices := 5 if can_wait else 4
	var depth := 0
	while first < states.size() and states.size() <= limit and depth < deepest and not cancelled:
		depth += 1
		var end := states.size()
		var best := -1
		for index in range(first, end):
			var state := states[index]
			if sending >= 0 and won(state):
				continue # the door ends the level, so there is nothing after it
			var blocks := blocks_of(state)
			var calm := false
			if special:
				solid = _solid(state & 255, state & CARRYING != 0, blocks, beat(state), power_cell(state), broken(state), coat(state))
				calm = _is_calm(state, blocks)
			else:
				for block in blocks:
					solid[block] = 1
			for action in choices:
				var next := _step(state, action, blocks, solid, calm) if special else _move(state, action, solid)
				if next < 0:
					continue
				var count := lifts[index] + (1 if next & CARRYING and not state & CARRYING else 0)
				var known: int = seen.get(next, -1)
				if known < 0:
					known = states.size()
					seen[next] = known
					states.append(next)
					parents.append(index)
					actions.append(action)
					lifts.append(count)
				elif known >= end and lifts[known] > count:
					parents[known] = index
					actions[known] = action
					lifts[known] = count
				else:
					continue
				if next & 255 == door and won(next) and (sending < 0 or sent(next) == sending) and (best < 0 or lifts[known] < lifts[best]):
					best = known
			if not special:
				for block in blocks:
					solid[block] = 0
		if best >= 0:
			var path := PackedByteArray()
			var index := best
			while parents[index] >= 0:
				path.append(actions[index])
				index = parents[index]
			path.reverse()
			return {"path": path, "lifts": lifts[best]}
		first = end
	exhausted = first >= states.size() and not cancelled
	return {}