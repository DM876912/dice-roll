extends RefCounted
## Levels, blinds, and the rules that make the shop matter.
##
## A LEVEL is a named stage of a run. Each level holds three BLINDS — Small,
## Big and Boss — and clearing all three moves you on to the next level.
##
## A blind carries a target score and a set of RULES. The rules are the
## point. They change what a die is WORTH, so the dice you want at one blind
## are not the dice you want at the next — which is what turns the shop from
## a shopping list into a bet on what's coming.
##
## Rule vocabulary (all of them are applied to a LANDING — one die coming to
## rest, including the whole total of an explosion chain):
##
##   min_value     — landings scoring below this count for nothing at all.
##   value_flat    — added to every landing (may be negative).
##   value_mult    — multiplies every landing.
##   value_cap     — no single landing may score above this.
##   high_threshold— landings AT OR ABOVE this score get high_mult instead.
##   high_mult     — the multiplier for high landings (1.0 = no change).
##   retries_delta — changes the round's shared re-throw budget.
##   payout_mult   — multiplies this blind's payout.
##
## Rules are deliberately value-based rather than face-based. A face rule
## ("only 4s, 5s and 6s count") has to be applied inside the explosion chain,
## which makes the maths fiddly and the rules hard to explain. A value rule
## ("landings worth less than 3 count for nothing") applies to the number the
## player already sees, so it reads the same on the die and on the blind.

const LEVELS := [
	{
		"name": "ROOKIE TABLE",
		"blinds": [
			{
				"name": "First Drink",
				"target": 24,
				"rules": {"payout_mult": 1.0},
				"blurb": "Nothing unusual. Get your dice down.",
			},
			{
				"name": "Light Load",
				"target": 25,
				"rules": {"min_value": 3, "payout_mult": 1.25},
				"blurb": "Landings worth less than 3 count for nothing.",
			},
			{
				"name": "The Bouncer",
				"target": 25,
				"rules": {"retries_delta": -1, "payout_mult": 1.6},
				"blurb": "One fewer re-throw. Pick your dice carefully.",
			},
		],
	},
	{
		"name": "THE SHARP ROOM",
		"blinds": [
			{
				"name": "Narrow Path",
				"target": 18,
				"rules": {"min_value": 5, "payout_mult": 1.2},
				"blurb": "Only landings worth 5 or more count.",
			},
			{
				"name": "Glass Ceiling",
				"target": 27,
				"rules": {"value_cap": 9, "payout_mult": 1.4},
				"blurb": "No single landing may score above 9.",
			},
			{
				"name": "The House Edge",
				"target": 21,
				"rules": {"min_value": 4, "retries_delta": -1, "payout_mult": 1.9},
				"blurb": "Landings worth less than 4 count for nothing. One fewer re-throw.",
			},
		],
	},
	{
		"name": "IRON VAULT",
		"blinds": [
			{
				"name": "Mirror Match",
				"target": 56,
				"rules": {"value_mult": 2.0, "payout_mult": 1.3},
				"blurb": "Every landing counts double.",
			},
			{
				"name": "Dead Weight",
				"target": 25,
				"rules": {"min_value": 4, "payout_mult": 1.5},
				"blurb": "Landings worth less than 4 count for nothing.",
			},
			{
				"name": "The Vault",
				"target": 54,
				"rules": {"value_mult": 2.0, "retries_delta": -1, "payout_mult": 2.1},
				"blurb": "Every landing counts double. One fewer re-throw.",
			},
		],
	},
	{
		"name": "THE DIAMOND TABLE",
		"blinds": [
			{
				"name": "Hairline",
				"target": 22,
				"rules": {"value_flat": -1, "payout_mult": 1.5},
				"blurb": "Every landing counts one less.",
			},
			{
				"name": "Hot Streak",
				"target": 48,
				"rules": {"high_threshold": 5, "high_mult": 2.0, "payout_mult": 1.7},
				"blurb": "Landings worth 5 or more count double.",
			},
			{
				"name": "THE HOUSE",
				"target": 52,
				"rules": {
					"value_mult": 2.0,
					"min_value": 3,
					"retries_delta": -1,
					"payout_mult": 2.6,
				},
				"blurb": "Every landing counts double. Landings worth less than 3 count for nothing. One fewer re-throw.",
			},
		],
	},
]


## How many levels there are in a full run.
static func level_count() -> int:
	return LEVELS.size()


## How many blinds are in a level. Every level has three, but this is asked
## rather than assumed so a level can grow a fourth blind later.
static func blind_count(level_index: int) -> int:
	if level_index < 0 or level_index >= LEVELS.size():
		return 0
	return int(LEVELS[level_index]["blinds"].size())


## The name of a level.
static func level_name(level_index: int) -> String:
	if level_index < 0 or level_index >= LEVELS.size():
		return "—"
	return str(LEVELS[level_index]["name"])


## The blind at a position, as a dictionary. Returns an empty dictionary if
## the position is off the end of the run.
static func get_blind(level_index: int, blind_index: int) -> Dictionary:
	if level_index < 0 or level_index >= LEVELS.size():
		return {}
	var blinds: Array = LEVELS[level_index]["blinds"]
	if blind_index < 0 or blind_index >= blinds.size():
		return {}
	return blinds[blind_index]


## The rules of a blind, as a dictionary. Never null — an unknown position
## gets the empty rule set, which changes nothing.
static func get_rules(level_index: int, blind_index: int) -> Dictionary:
	var blind := get_blind(level_index, blind_index)
	return blind.get("rules", {})


## The one-line description of what a blind does to your score. Shown in the
## HUD and on the shop's "next up" panel, so the player always knows what
## they are buying into.
static func rules_summary(level_index: int, blind_index: int) -> String:
	var blind := get_blind(level_index, blind_index)
	if blind.is_empty():
		return ""
	return str(blind.get("blurb", ""))


## The flat payout bonus before the blind's payout multiplier. Kept here so
## the blind table and the payout maths live in one place.
const BLIND_BONUS_BASE := 20
const BLIND_BONUS_STEP := 5


## Coins for clearing a blind: the score itself plus a flat bonus that grows
## with how deep into the run you are, multiplied by the blind's payout
## multiplier.
static func blind_payout(score: int, level_index: int, blind_index: int) -> int:
	var bonus := BLIND_BONUS_BASE + BLIND_BONUS_STEP * maxi(0, level_index)
	var rules := get_rules(level_index, blind_index)
	var mult := float(rules.get("payout_mult", 1.0))
	return int(round((score + bonus) * mult))
