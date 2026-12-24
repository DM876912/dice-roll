extends RefCounted
## HANDS — the poker-style combinations your dice can make.
##
## THIS IS THE BALATRO IDEA, MADE OF DICE.
##
## Balatro's whole game is that a hand of CARDS is worth something only
## because of the PATTERN they make: a pair is worth more than two
## strangers, a full house is worth more than a pair. Dice-roll scored every
## die on its own — six dice were six numbers, and which numbers you had
## did not matter. That is why it felt like a scoreboard and not a game:
## there was nothing to look at and nothing to aim for.
##
## So the dice on the table now make a HAND, the way cards do. Six dice
## showing 3, 3, 3, 5, 6, 1 is THREE OF A KIND. Six showing 1, 2, 3, 4, 5,
## 6 is a BIG STRAIGHT. The hand is a multiplier on everything the dice
## scored, so a good roll is worth several times a scattered one — and,
## crucially, a re-throw can CHANGE the hand, which is the decision the
## round is now about.
##
## ## The hand is made of the dice's CURRENT faces
##
## Not their best faces. A die keeps its best landing for scoring, but what
## it SHOWS on the table is what makes the hand — so a die that landed on a
## 4 and scored 12 still shows its 4. That is what makes re-throwing
## interesting: you can chase a straight and keep the points you already
## banked.
##
## ## The ladder
##
## Each hand has a multiplier. The values are Balatro's shape, not
## Balatro's numbers: a pair is worth more than nothing, and the gap grows
## as the hand gets rarer. Nothing is worth 1x, a pair 2x, and the top of
## the ladder (all six the same) is 12x.
##
## The multipliers are deliberately steep. A hand only counts if you
## CHOOSE to build it, and with three re-throws to spend, the gap between
## "a pair" and "a full house" is the difference between a blind you clear
## and one you don't.

## Every hand, weakest first. "tier" is the rank used for ordering (and for
## a blind that demands a certain kind of hand); "mult" is what the hand
## is worth.
const HANDS := {
	"nothing": {
		"name": "NOTHING",
		"mult": 1,
		"tier": 0,
		"blurb": "Six strangers. No pattern, no bonus.",
	},
	"pair": {
		"name": "PAIR",
		"mult": 2,
		"tier": 1,
		"blurb": "Two of a kind. The simplest thing worth something.",
	},
	"two_pair": {
		"name": "TWO PAIR",
		"mult": 3,
		"tier": 2,
		"blurb": "Two pairs. Better odds, same idea.",
	},
	"three_pair": {
		"name": "THREE PAIR",
		"mult": 4,
		"tier": 3,
		"blurb": "Three pairs — every die matched.",
	},
	"three_kind": {
		"name": "THREE OF A KIND",
		"mult": 4,
		"tier": 3,
		"blurb": "Three alike. The workhorse.",
	},
	"straight": {
		"name": "STRAIGHT",
		"mult": 5,
		"tier": 4,
		"blurb": "Five in a row. Nothing repeats.",
	},
	"full_house": {
		"name": "FULL HOUSE",
		"mult": 6,
		"tier": 5,
		"blurb": "Three of one face and two of another.",
	},
	"double_triple": {
		"name": "TWO TRIPLES",
		"mult": 6,
		"tier": 5,
		"blurb": "Two sets of three. Six dice, two patterns.",
	},
	"big_straight": {
		"name": "BIG STRAIGHT",
		"mult": 7,
		"tier": 6,
		"blurb": "One through six. Every die, in order.",
	},
	"four_kind": {
		"name": "FOUR OF A KIND",
		"mult": 8,
		"tier": 7,
		"blurb": "Four alike. Five of them can only improve on it.",
	},
	"five_kind": {
		"name": "FIVE OF A KIND",
		"mult": 10,
		"tier": 8,
		"blurb": "Five alike. Only one die left to break it.",
	},
	"six_kind": {
		"name": "SIX OF A KIND",
		"mult": 12,
		"tier": 9,
		"blurb": "All six the same. There is nothing above this.",
	},
}

## The hand every hand beats: what you have when your dice show nothing
## special at all.
const NOTHING := "nothing"


## The CANONICAL name of each tier.
##
## Two hands can share a tier (three pairs and three of a kind are both
## tier 3), and when the game has to NAME a tier — "this blind wants a full
## house" — it has to pick one name and pick the same one every time. This
## table is that choice, so the blind's demand and the HUD's hint can never
## disagree with each other.
const TIER_NAMES := {
	0: "nothing",
	1: "pair",
	2: "two_pair",
	3: "three_kind",
	4: "straight",
	5: "full_house",
	6: "big_straight",
	7: "four_kind",
	8: "five_kind",
	9: "six_kind",
}


## The hand the dice are making.
##
## `faces` is the list of face values the dice are currently showing (1 to
## 6). An empty list is NOTHING — a table with no dice on it has no hand.
static func detect(faces: Array) -> String:
	if faces.is_empty():
		return NOTHING

	var counts: Dictionary = {}
	for face in faces:
		var value := int(face)
		counts[value] = int(counts.get(value, 0)) + 1

	var biggest: int = 0
	var pairs: int = 0
	var triples: int = 0
	for key in counts.keys():
		var n := int(counts[key])
		if n > biggest:
			biggest = n
		if n == 2:
			pairs += 1
		elif n == 3:
			triples += 1

	# The patterns that repeat a face, strongest first. Six of a kind beats
	# five, five beats four, and so on — the more dice share a face, the
	# rarer the pattern.
	if biggest >= 6:
		return "six_kind"
	if biggest == 5:
		return "five_kind"
	if biggest == 4:
		return "four_kind"
	if triples == 2:
		return "double_triple"
	if triples == 1 and pairs == 1:
		return "full_house"
	if triples == 1:
		return "three_kind"

	# A straight needs five DIFFERENT faces in a row, so it can only exist
	# when nothing repeats — check it before the pair rules so a table of
	# five different numbers reads as a straight rather than a nothing.
	var run := _longest_run(counts.keys())
	if run == 6:
		return "big_straight"
	if run == 5:
		return "straight"

	if pairs >= 3:
		return "three_pair"
	if pairs == 2:
		return "two_pair"
	if pairs == 1:
		return "pair"
	return NOTHING


## The longest run of consecutive face values among the given faces.
##
## Returns 0 for an empty set, 1 for a single face, and so on. The faces
## do not have to be in order on the table — the RUN is what counts, which
## is why a straight is a pattern rather than a sequence.
static func _longest_run(faces: Array) -> int:
	if faces.is_empty():
		return 0
	var values: Array[int] = []
	for face in faces:
		values.append(int(face))
	values.sort()
	var longest := 1
	var current := 1
	for i in range(1, values.size()):
		if values[i] == values[i - 1] + 1:
			current += 1
			if current > longest:
				longest = current
		else:
			current = 1
	return longest


## The multiplier a hand is worth.
static func mult(hand: String) -> int:
	if not HANDS.has(hand):
		return 1
	return int(HANDS[hand]["mult"])


## The rank of a hand — the order the hands sit in. Used to compare two
## hands ("is this better than that?") and by blinds that demand a certain
## kind of hand.
static func tier(hand: String) -> int:
	if not HANDS.has(hand):
		return 0
	return int(HANDS[hand]["tier"])


## The hand's display name, e.g. "FULL HOUSE".
static func display_name(hand: String) -> String:
	if not HANDS.has(hand):
		return str(HANDS[NOTHING]["name"])
	return str(HANDS[hand]["name"])


## The hand's one-line description, shown on the hover card and in the HUD.
static func blurb(hand: String) -> String:
	if not HANDS.has(hand):
		return str(HANDS[NOTHING]["blurb"])
	return str(HANDS[hand]["blurb"])


## Is this hand good enough for a blind that demands a given tier?
static func meets(hand: String, required_tier: int) -> bool:
	return tier(hand) >= required_tier


## Every hand, weakest first — used by the shop's blind guide.
static func ladder() -> Array:
	var out: Array = []
	for key in HANDS.keys():
		out.append({
			"key": key,
			"name": display_name(key),
			"mult": mult(key),
			"tier": tier(key),
		})
	out.sort_custom(func(a, b):
		if int(a["tier"]) == int(b["tier"]):
			return int(a["mult"]) < int(b["mult"])
		return int(a["tier"]) < int(b["tier"])
	)
	return out


## The next hand up the ladder — what the player is aiming for.
##
## Returns "" when the hand is already the best there is, which is worth
## saying out loud: a table of six of a kind has nothing left to chase.
static func next_hand(hand: String) -> String:
	var order := ladder()
	var current_tier := tier(hand)
	for entry in order:
		if int(entry["tier"]) > current_tier:
			return str(entry["key"])
	return ""


## The first hand that reaches a given tier.
##
## Used when a blind says "this one wants a full house": the game needs to
## be able to NAME the hand it is asking for. The name comes from
## TIER_NAMES, so it is always the same one for the same tier.
static func hand_for_tier(required_tier: int) -> String:
	if TIER_NAMES.has(required_tier):
		return str(TIER_NAMES[required_tier])
	for entry in ladder():
		if int(entry["tier"]) >= required_tier:
			return str(entry["key"])
	return NOTHING
