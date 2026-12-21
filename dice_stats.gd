extends RefCounted
## Stat layer for dice variants.
##
## A variant's stat decides what a die is WORTH when it settles. It never
## changes the die itself — the face is still read off the mesh exactly the
## same way as before (dot-product of face normals against Vector3.UP).
## The stat layer then converts that face into a score.
##
## Scoring order — fixed, so the player can learn it:
##   1. start from the face value
##   2. add the "flat" bonus (applies to every roll)
##   3. add "face_bonus" for the face that landed
##   4. add "face_penalty" for the face that landed (stored negative)
##   5. clamp at zero — a die never scores negative
##
## "explode_on" is the one rule that isn't pure arithmetic: it needs the die
## to physically roll again, so die.gd drives it. This module just reports
## which face explodes (0 = no explosion).

## Maximum extra rolls a single die may chain through in one explosion rule.
## A chain is the initial roll plus up to this many extra rolls.
const MAX_EXPLOSIONS := 3

## How many times a single die may land (come to rest and report a face)
## in one round. Two = the throw out of the inventory strip, plus one
## re-throw of the die once it's sitting in the arena.
##
## This is what keeps a round finite. Without a cap, a die in the arena
## could be picked up and thrown forever, and since a die keeps its best
## landing the player could farm points indefinitely — which would make
## the coin economy meaningless.
const MAX_LANDINGS := 2

# Per-variant stat definitions.
#   stat_name  — short label shown under the inventory slot
#   stat_text  — full sentence, shown in the slot tooltip
#   rules      — the mechanical effect (see the scoring order above)
const STATS := {
	"classic": {
		"stat_name": "Plain",
		"stat_text": "No tricks — the die scores whatever face it lands on.",
		"rules": {},
	},
	"bone": {
		"stat_name": "Cushion",
		"stat_text": "Pips of 1 and 2 count one extra.",
		"rules": {"face_bonus": {1: 1, 2: 1}},
	},
	"obsidian": {
		"stat_name": "Edge",
		"stat_text": "+1 to every roll, but a 1 gains nothing.",
		"rules": {"flat": 1, "face_penalty": {1: -1}},
	},
	"gold": {
		"stat_name": "Jackpot",
		"stat_text": "A 6 counts as 10.",
		"rules": {"face_bonus": {6: 4}},
	},
	"crimson": {
		"stat_name": "Bloodletter",
		"stat_text": "A 6 counts as 12, but a 1 is worth nothing.",
		"rules": {"face_bonus": {6: 6}, "face_penalty": {1: -4}},
	},
	"glass": {
		"stat_name": "Brittle",
		"stat_text": "+2 to every roll, but a 1 shatters to nothing.",
		"rules": {"flat": 2, "face_penalty": {1: -3}},
	},
	"ember": {
		"stat_name": "Kindling",
		"stat_text": "A 6 scores and the die rolls again (up to 3 extra rolls).",
		"rules": {"explode_on": 6},
	},
	"marble": {
		"stat_name": "Steady",
		"stat_text": "+1 to every roll, +2 more on 4s and 5s.",
		"rules": {"flat": 1, "face_bonus": {4: 1, 5: 1}},
	},
}


## Rules for a variant. Unknown ids fall back to "classic" (no modifiers)
## so a typo can never crash the game or silently buff a die.
static func get_rules(variant_id: String) -> Dictionary:
	var id := variant_id
	if not STATS.has(id):
		id = "classic"
	var entry: Dictionary = STATS[id]
	var rules: Dictionary = entry["rules"]
	return rules


## Short stat label (shown under the inventory slot).
static func get_stat_name(variant_id: String) -> String:
	var id := variant_id
	if not STATS.has(id):
		id = "classic"
	var entry: Dictionary = STATS[id]
	var stat_name: String = entry["stat_name"]
	return stat_name


## Full stat description (shown in the slot tooltip).
static func get_stat_text(variant_id: String) -> String:
	var id := variant_id
	if not STATS.has(id):
		id = "classic"
	var entry: Dictionary = STATS[id]
	var stat_text: String = entry["stat_text"]
	return stat_text


## The face that triggers an explosion, or 0 if this variant doesn't explode.
static func explode_face(variant_id: String) -> int:
	var rules := get_rules(variant_id)
	return int(rules.get("explode_on", 0))


## Convert a landed face into a score for this variant.
## Returns { "score": int, "notes": Array[String] } — the notes explain what
## the stat did, for HUD feedback.
static func evaluate(variant_id: String, face_value: int) -> Dictionary:
	var rules := get_rules(variant_id)
	var score := face_value
	var notes: Array[String] = []

	var flat := int(rules.get("flat", 0))
	if flat != 0:
		score += flat
		notes.append("%s flat" % _signed(flat))

	var bonuses: Dictionary = rules.get("face_bonus", {})
	if bonuses.has(face_value):
		var bonus := int(bonuses[face_value])
		score += bonus
		notes.append("%s for a %d" % [_signed(bonus), face_value])

	var penalties: Dictionary = rules.get("face_penalty", {})
	if penalties.has(face_value):
		var penalty := int(penalties[face_value])
		score += penalty
		notes.append("%s for a %d" % [_signed(penalty), face_value])

	# A die never scores negative — penalties can zero a face out but not
	# push the total below zero.
	score = maxi(score, 0)

	return {"score": score, "notes": notes}


## Apply a blind's rules to one landing's score.
##
## A landing is a die coming to rest — including the whole total of an
## explosion chain, which the game reports as a single landing. The blind's
## rules change what that landing is worth, and that is the whole point of a
## blind: the dice you want at one blind are not the dice you want at the
## next, so buying is a bet on what is coming.
##
## Order matters and is fixed, so the player can learn it:
##   1. min_value  — a landing below the floor counts for nothing
##   2. value_flat — a flat adjustment (may be negative)
##   3. value_mult — a multiplier
##   4. high_mult  — a different multiplier for high landings
##   5. value_cap  — a ceiling on a single landing
##
## A landing never scores negative.
static func apply_blind(score: int, rules: Dictionary) -> int:
	if rules.is_empty():
		return maxi(score, 0)

	var value := score

	var min_value := int(rules.get("min_value", 0))
	if min_value > 0 and value < min_value:
		return 0

	var flat := int(rules.get("value_flat", 0))
	if flat != 0:
		value += flat

	var mult := float(rules.get("value_mult", 1.0))
	if mult != 1.0:
		value = int(round(float(value) * mult))

	var threshold := int(rules.get("high_threshold", 0))
	if threshold > 0 and value >= threshold:
		var high_mult := float(rules.get("high_mult", 1.0))
		if high_mult != 1.0:
			value = int(round(float(value) * high_mult))

	var cap := int(rules.get("value_cap", 0))
	if cap > 0 and value > cap:
		value = cap

	return maxi(value, 0)


## Average score of one landing of this variant's die, including explosion
## chains. For a plain die it's the mean of the six face scores. For an
## exploding die, every exploding roll adds another throw's worth of
## expected score, up to the chain cap.
##
## The shop prices dice against this number — see dice_shop.gd.
static func expected_value(variant_id: String) -> float:
	var dist := landing_distribution(variant_id)
	var total := 0.0
	for score in dist.keys():
		total += float(score) * float(dist[score])
	return total


## The full set of scores a single landing of this die can produce, as
## {score: probability}. Enumerated exactly, so ember's long explosion
## chains show up as real possibilities rather than being averaged away.
##
## This is the backbone of the shop: expected value, best-of-N value and
## the odds of any given score all fall out of this one distribution.
static func landing_distribution(variant_id: String) -> Dictionary:
	var explode_face := int(get_rules(variant_id).get("explode_on", 0))
	var dist: Dictionary = {}
	_expand_distribution(variant_id, explode_face, 0.0, 1.0, 0, dist)
	return dist


## Recursive worker for landing_distribution. Walks every possible chain of
## faces, tracking the running score and the probability of reaching it.
static func _expand_distribution(
	variant_id: String,
	explode_face: int,
	acc_score: float,
	prob: float,
	depth: int,
	dist: Dictionary
) -> void:
	for face in range(1, 7):
		var score := float(evaluate(variant_id, face)["score"])
		var new_prob := prob / 6.0
		# The chain continues while the exploding face comes up, up to the
		# cap: the first face plus MAX_EXPLOSIONS extra rolls.
		if face == explode_face and depth < MAX_EXPLOSIONS:
			_expand_distribution(
				variant_id, explode_face, acc_score + score, new_prob, depth + 1, dist
			)
		else:
			var total := acc_score + score
			dist[total] = float(dist.get(total, 0.0)) + new_prob


## Expected score of the BEST of `n` landings of this die.
##
## This is the number that actually matters in a round: a die keeps its best
## landing, so its expected contribution is the expected maximum, not the
## expected average. Two landings of a plain d6 are worth 4.25 apiece, not
## 3.5 — hunting for a better face is real value.
static func best_of_expected_value(variant_id: String, n: int) -> float:
	if n <= 1:
		return expected_value(variant_id)
	var dist := landing_distribution(variant_id)
	# dp[value] = probability that the best landing so far is exactly `value`.
	# Scores are never negative, so 0 is a safe identity for "no landings yet".
	var dp := {0.0: 1.0}
	for _i in n:
		var next_dp: Dictionary = {}
		for best_so_far in dp.keys():
			for score in dist.keys():
				var best := maxf(float(best_so_far), float(score))
				var p := float(dp[best_so_far]) * float(dist[score])
				next_dp[best] = float(next_dp.get(best, 0.0)) + p
		dp = next_dp
	var total := 0.0
	for value in dp.keys():
		total += float(value) * float(dp[value])
	return total


## Format a number with an explicit sign ("+2" / "-3").
static func _signed(value: int) -> String:
	return ("+" if value >= 0 else "") + str(value)
