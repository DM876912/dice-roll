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
##
## And two that work on the HAND rather than on a landing:
##
##   hand_mult_bonus  — added to the multiplier every hand is worth.
##   require_hand_tier — the blind only pays out if the dice made a hand at
##                       least this good. 0 is NOTHING, 3 is THREE OF A
##                       KIND, 5 is a FULL HOUSE. Balatro's boss blinds
##                       demand a hand; so do these.
##
## There is no payout rule. Balatro's blind reward does not depend on how
## deep you are — the Small Blind pays $3 and the Boss Blind pays $5 on
## every ante — and neither does this one. What DOES grow with depth is
## your SCORE, because the targets are higher, and a score is worth money.
## See blind_payout() at the bottom of this file.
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
				"target": 90,
				"rules": {},
				"blurb": "Nothing unusual. Get your dice down. Any hand will do.",
			},
			{
				"name": "Light Load",
				"target": 115,
				"rules": {"min_value": 3},
				"blurb": "Landings worth less than 3 count for nothing.",
			},
			{
				"name": "The Bouncer",
				"target": 130,
				"rules": {"retries_delta": -1},
				"blurb": "One fewer re-throw. Pick your dice carefully.",
			},
		],
	},
	{
		"name": "THE SHARP ROOM",
		"blinds": [
			{
				"name": "Narrow Path",
				"target": 55,
				"rules": {"min_value": 5},
				"blurb": "Only landings worth 5 or more count.",
			},
			{
				"name": "Glass Ceiling",
				"target": 145,
				"rules": {"value_cap": 9},
				"blurb": "No single landing may score above 9.",
			},
			{
				"name": "The House Edge",
				"target": 120,
				"rules": {"min_value": 4, "retries_delta": -1},
				"blurb": "Landings worth less than 4 count for nothing. One fewer re-throw.",
			},
		],
	},
	{
		"name": "IRON VAULT",
		"blinds": [
			{
				"name": "Mirror Match",
				"target": 280,
				"rules": {"value_mult": 2.0, "hand_mult_bonus": 1},
				"blurb": "Every landing counts double, and every hand is worth one more.",
			},
			{
				"name": "Dead Weight",
				"target": 140,
				"rules": {"min_value": 4},
				"blurb": "Landings worth less than 4 count for nothing.",
			},
			{
				"name": "The Vault",
				"target": 360,
				"rules": {"value_mult": 2.0, "retries_delta": -1},
				"blurb": "Every landing counts double. One fewer re-throw.",
			},
		],
	},
	{
		"name": "THE DIAMOND TABLE",
		"blinds": [
			{
				"name": "Hairline",
				"target": 115,
				"rules": {"value_flat": -1},
				"blurb": "Every landing counts one less.",
			},
			{
				"name": "Hot Streak",
				"target": 360,
				"rules": {"high_threshold": 5, "high_mult": 2.0},
				"blurb": "Landings worth 5 or more count double.",
			},
			{
				"name": "THE HOUSE",
				"target": 410,
				"rules": {
					"value_mult": 2.0,
					"min_value": 3,
					"retries_delta": -1,
					"payout_mult": 2.6,
					"require_hand_tier": 3,
				},
				"blurb": "Every landing counts double, but only a THREE OF A KIND or better pays out. One fewer re-throw.",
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


## The blind's flat reward, by KIND — Small, Big, Boss.
##
## These are Balatro's numbers: $3, $4, $5. The reward depends on how hard
## the blind is, not on how deep into the run you are, and it does not
## change as the run goes on. That is what keeps the shop a decision all
## way down instead of a formality once the numbers get big.
const BLIND_REWARD := {0: 3, 1: 4, 2: 5}

## Your score is worth money too: a fiftieth of a point is a coin.
##
## So a blind pays its flat reward plus a fiftieth of the score you hit it
## with. Beat the target and the score grows — which is how income grows
## as the run deepens, exactly the way it does in Balatro: your build gets
## stronger, so the same blind is worth more.
##
## WHY FIFTY AND NOT TEN
##
## The divisor used to be ten, when a round's score was the plain sum of
## the dice's landings — about thirty points at the first blind. Hands
## changed that: a round is now the dice's total TIMES the hand's
## multiplier, and a hand is usually worth five or six, so a first blind
## is scored in the hundreds rather than the tens. A tenth of that would
## pay fifteen to twenty coins a blind, which buys three dice at once and
## ends the shop as a decision. A fiftieth keeps a blind's income at
## roughly one die — the same shape the shop was priced for.
const SCORE_COIN_DIVISOR := 50


## Coins for clearing a blind: the blind's flat reward plus a fiftieth of
## the score. A blind you MISS pays nothing — the score money only comes
## with the clear, so a blind you can't beat can never be farmed.
##
## A blind can also carry a `payout_mult` in its rules, which scales the
## SCORE money only — the flat reward is the blind's identity and does not
## change. THE HOUSE carries one, so the last blind of a run pays like the
## end of a run rather than like a normal blind.
static func blind_payout(score: int, level_index: int, blind_index: int) -> int:
	var reward := int(BLIND_REWARD.get(blind_index, BLIND_REWARD[0]))
	var score_money := int(floor(float(score) / float(SCORE_COIN_DIVISOR)))
	var blind := get_blind(level_index, blind_index)
	var rules: Dictionary = blind.get("rules", {})
	var payout_mult := float(rules.get("payout_mult", 1.0))
	score_money = int(floor(float(score_money) * payout_mult))
	return reward + maxi(0, score_money)
