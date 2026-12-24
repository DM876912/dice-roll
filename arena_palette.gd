extends RefCounted
## The colour of the room, per level and per blind.
##
## The arena is the one place the player looks for most of a round, so it
## carries the "where am I" signal: every LEVEL (ante) gets its own hue —
## the way Balatro gives each ante its own table — and every blind inside
## a level gets a DARKER shade of that hue. A new blind is a darker table,
## a new level is a different colour entirely, and the player never has to
## read the HUD to know they have moved on.
##
## The felt has to stay DEEP. The near-black dice (obsidian, parity) only
## read against the cloth because the cloth is lighter than they are, so
## every colour here is pitched at roughly the value of the teal the arena
## started with, and no further. Saturation can move; value must not.
##
## The hues were chosen to stay clear of the dice: warm (gold, ember,
## crimson) and cold (glass, drift, harmony) dice have to separate from the
## cloth, so the tables are green, blue, red and purple — the four that
## have no die sitting on them.

## One entry per level, in level order. "lit" is the brightest part of the
## cloth (the pool of light in the middle), "mid" the average cloth and
## "shadow" the cloth in the corners.
const LEVEL_FELT := [
	{
		"name": "green",
		"lit": Color("1c6f5c"),
		"mid": Color("12483c"),
		"shadow": Color("0d2f28"),
	},
	{
		"name": "blue",
		"lit": Color("1d4f8c"),
		"mid": Color("133a68"),
		"shadow": Color("0d2849"),
	},
	{
		"name": "red",
		"lit": Color("8c2233"),
		"mid": Color("6b1725"),
		"shadow": Color("4a0f19"),
	},
	{
		"name": "purple",
		"lit": Color("5a2b7a"),
		"mid": Color("45205d"),
		"shadow": Color("311745"),
	},
]

## How much darker each blind's cloth is than the level's Small blind.
## Small is the level's true colour, Big is a shade down, Boss is deeper
## still — the boss blind's table looks meaner than the small blind's.
const BLIND_SHADE := [0.0, 0.18, 0.32]


## The palette for a level and a blind.
##
## Returns a dictionary with the three cloth tones, the colour of the slab
## under the table, and the pale ink used for the suit motifs printed on
## the cloth. An out-of-range position falls back to the first level rather
## than erroring, so a run that has run off the end of the level list still
## gets a room.
static func palette(level_index: int, blind_index: int) -> Dictionary:
	var level: Dictionary = LEVEL_FELT[clampi(level_index, 0, LEVEL_FELT.size() - 1)]
	var shade: float = BLIND_SHADE[clampi(blind_index, 0, BLIND_SHADE.size() - 1)]
	var lit: Color = level["lit"].darkened(shade)
	var mid: Color = level["mid"].darkened(shade)
	var shadow: Color = level["shadow"].darkened(shade)
	return {
		"name": str(level["name"]),
		"lit": lit,
		"mid": mid,
		"shadow": shadow,
		# The slab under the table is barely seen, so it takes the darkest
		# tone of the cloth and goes further down — it must never compete
		# with the table itself.
		"floor": shadow.darkened(0.35),
		# The faint suit motifs are a pale version of the cloth, so they
		# read as a sheen in the weave on any hue.
		"motif": lit.lightened(0.45),
	}
