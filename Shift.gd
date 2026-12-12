extends RefCounted
## A test of linked rooms: what you send down the chute in Freight is waiting for you in Reclamation.
## Reclamation is right below Freight, so both maps have the same size and the chute in the same column.

const CHUTE := 12 # the column

const ROOMS: Array[Dictionary] = [
	{
		"name": "Freight", "hint": "The door needs the power cell, but there are blocks in the corridor.",
		"bricks": Color("#ff9a3c"), "mortar": Color("#2a1020"), "wall": Color("#1d0f2e"),
		"fewest": [38, 34, 31], # when sending no blocks, one, or two
		"map": """
####################
#.......#########..#
#.......#########..#
#.......#########..#
#.......#########..#
#..................#
#>B......b...b..S..#
##########))h####..#
#################.D#
####################
"""},
	{
		"name": "Reclamation", "hint": "",
		"bricks": Color("#2fbf9b"), "mortar": Color("#0a2030"), "wall": Color("#0c1526"),
		"fewest": [35, 21, 30], # when none, one, or two have arrived (1 and 2 in the map)
		"map": """
####################
#..G...............#
#..G...............#
#..G...............#
#..G...............#
#D.G.b.............#
###########.2......#
###########.1.ob..<#
####################
####################
"""},
]


static func map(room: int, sent: int) -> String:
	var text: String = ROOMS[room].map
	return text.replace("1", "b" if sent > 0 else ".").replace("2", "b" if sent > 1 else ".")


## The fewest moves for both rooms together.
static func fewest_together() -> int:
	var totals: Array[int] = []
	for sent in 3:
		totals.append(ROOMS[0].fewest[sent] + ROOMS[1].fewest[sent])
	return totals.min()


static func amount(sent: int) -> String:
	return ["No blocks", "One block", "Two blocks"][sent]
