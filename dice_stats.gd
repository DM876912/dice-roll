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
##   2. a face transform, if the die has one (a low face that counts as a 6)
##   3. add the "flat" bonus (applies to every roll)
##   4. add "face_bonus" for the face that landed
##   5. add "face_penalty" for the face that landed (stored negative)
##   6. add "parity_bonus" for an odd or an even face
##   7. raise it to "face_floor" if the die has one
##   8. add the loadout bonuses — the ones that make a die part of a BUILD
##   9. add "blind_floor_bonus" if the blind's floor would have zeroed this
##   10. clamp at zero — a die never scores negative
##
## The BLIND's own rules are applied afterwards, to the whole landing, by
## apply_blind(). A landing is a die coming to rest — including the total of
## an explosion chain, which is reported as a single landing.
##
## "explode_faces" is the one rule that isn't pure arithmetic: it needs the die
## to physically roll again, so die.gd drives it. This module just reports
## which faces explode (empty = no explosion).

## Maximum extra rolls a single die may chain through in one explosion rule.
## A chain is the initial roll plus up to this many extra rolls.
const MAX_EXPLOSIONS := 3

## How many times a single die may land (come to rest and report a face)
## in one round. Two = the throw out of the inventory strip, plus one
## re-throw of the die once it's sitting in the arena.
##
## This is what keeps a round finite. Without a cap, a die in the arena
## could be picked up and thrown forever, and since a die keeps its best
## landing the player could farm points indefinitely — which would make the
## coin economy meaningless.
const MAX_LANDINGS := 2

# Per-variant stat definitions.
#   stat_name  — short label shown under the inventory slot
#   stat_text  — full sentence, shown in the slot tooltip
#   rules      — the mechanical effect (see the scoring order above)
#
# The rule vocabulary beyond the original flat/face_bonus/face_penalty:
#
#   count_bonus      — "same_variant" (per other die of this kind you
#                       brought), "distinct_variants" (per different kind in
#                       your loadout), "loadout" (per die you brought), or
#                       "spares" (per die you own but are not bringing).
#                       "cap" puts a ceiling on the whole bonus — without
#                       one, a die that pays per spare would pay more the
#                       more dice you bought, which is an infinite-money
#                       exploit rather than a build.
#   exact_pair_bonus — paid only when you bring exactly this many copies.
#   exact_pair_count — the count that triggers it (2).
#   solo_bonus       — paid only when this is the only one of its kind you
#                       brought.
#   parity_bonus     — {"odd": N, "even": M}.
#   face_floor       — the landing counts as at least this.
#   face_ceiling     — a face at or below face_ceiling_from counts as this.
#   face_ceiling_from— the cutoff for face_ceiling.
#   blind_floor_bonus— paid when the blind's floor would have zeroed this.
#   blind_immune_cap — ignores the blind's scoring cap.
#   explode_faces    — the faces that explode.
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
		"stat_text": "+2 to every roll, but 1s and 2s shatter to nothing.",
		"rules": {"flat": 2, "face_penalty": {1: -5, 2: -5}},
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

	# --- The build dice ---------------------------------------------------
	# These look at your LOADOUT rather than at the face, which is what
	# makes a loadout a build instead of a shopping list.

	"harmony": {
		"stat_name": "Harmony",
		"stat_text": "+1 for every other die of the same kind you brought (up to 3).",
		"rules": {"count_bonus": {"same_variant": 1, "cap": 3}},
	},
	"twin": {
		"stat_name": "Twin",
		"stat_text": "Bring exactly two and they score +4 each. Three or more and they score nothing extra.",
		"rules": {"exact_pair_bonus": 4, "exact_pair_count": 2},
	},
	"quorum": {
		"stat_name": "Quorum",
		"stat_text": "+1 for every different kind of die in your loadout (up to 3).",
		"rules": {"count_bonus": {"distinct_variants": 1, "cap": 3}},
	},
	"solo": {
		"stat_name": "Solo",
		"stat_text": "+3 if it is the only one of its kind you brought.",
		"rules": {"solo_bonus": 3},
	},
	"drift": {
		"stat_name": "Drift",
		"stat_text": "+1 for every die you own but are not bringing (up to 3).",
		"rules": {"count_bonus": {"spares": 1, "cap": 3}},
	},

	# --- The blind-answering dice ----------------------------------------
	# Each one exists to beat a specific kind of blind.

	"unbroken": {
		"stat_name": "Unbroken",
		"stat_text": "Ignores the blind's scoring cap, and counts as at least 4.",
		"rules": {"blind_immune_cap": true, "face_floor": 4},
	},
	"defiant": {
		"stat_name": "Defiant",
		"stat_text": "+4 when the blind's floor would have scored this landing as nothing.",
		"rules": {"blind_floor_bonus": 4},
	},
	"threshold": {
		"stat_name": "Threshold",
		"stat_text": "Any face of 3 or less counts as a 6.",
		"rules": {"face_ceiling": 6, "face_ceiling_from": 3},
	},
	"parity": {
		"stat_name": "Parity",
		"stat_text": "Odd faces count 3 more. Even faces count 2 less.",
		"rules": {"parity_bonus": {"odd": 3, "even": -2}},
	},
	"fuse": {
		"stat_name": "Fuse",
		"stat_text": "A 5 or a 6 scores and the die rolls again (up to 3 extra rolls).",
		"rules": {"explode_faces": [5, 6]},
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
	var stat_name: String = STATS[id]["stat_name"]
	return stat_name


## Full stat description (shown in the slot tooltip).
static func get_stat_text(variant_id: String) -> String:
	var id := variant_id
	if not STATS.has(id):
		id = "classic"
	var stat_text: String = STATS[id]["stat_text"]
	return stat_text


## The faces that trigger an explosion, or an empty list if this variant
## doesn't explode.
static func explode_faces(variant_id: String) -> Array[int]:
	var rules := get_rules(variant_id)
	var out: Array[int] = []
	if rules.has("explode_faces"):
		for face in rules["explode_faces"]:
			out.append(int(face))
	elif rules.has("explode_on"):
		var face := int(rules["explode_on"])
		if face > 0:
			out.append(face)
	return out


## The first exploding face, or 0. Kept for callers that only want one.
static func explode_face(variant_id: String) -> int:
	var faces := explode_faces(variant_id)
	return faces[0] if faces.size() > 0 else 0


## Convert a landed face into a score for this variant.
## Returns { "score": int, "notes": Array[String] } — the notes explain what
## the stat did, for HUD feedback.
##
## `context` carries the things a die has to look at beyond its own face:
##   loadout        — Array[String] of the six dice you brought
##   loadout_counts — variant_id -> how many of it you brought
##   variant_id     — which die is asking (it can't see its own variant
##                    otherwise)
##   owned_total    — how many dice you own in total
##   blind_rules    — the blind's rules, for the dice that answer them
static func evaluate(
	variant_id: String,
	face_value: int,
	context: Dictionary = {}
) -> Dictionary:
	var rules := get_rules(variant_id)
	var score := face_value
	var notes: Array[String] = []

	# A face transform comes first: it changes what the face IS before
	# anything is added to it.
	var ceiling_from := int(rules.get("face_ceiling_from", 0))
	if ceiling_from > 0 and face_value <= ceiling_from:
		score = int(rules.get("face_ceiling", face_value))
		notes.append("counts as %d" % score)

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

	# Parity: odd faces and even faces are worth different amounts.
	#
	# The key is worked out with a ternary on purpose. GDScript's `and`/`or`
	# are STRICT boolean operators — unlike Python, `cond and "odd" or
	# "even"` evaluates to true/false, not to a string, so the dictionary
	# lookup would silently never match.
	var parity: Dictionary = rules.get("parity_bonus", {})
	if not parity.is_empty():
		var is_odd := face_value % 2 == 1
		var parity_key := "odd" if is_odd else "even"
		if parity.has(parity_key):
			var pb := int(parity[parity_key])
			score += pb
			if is_odd:
				notes.append("%s for an odd face" % _signed(pb))
			else:
				notes.append("%s for an even face" % _signed(pb))

	# A floor on the value itself.
	var floor_value := int(rules.get("face_floor", 0))
	if floor_value > 0 and score < floor_value:
		score = floor_value
		notes.append("counts as at least %d" % floor_value)

	# NOTE: the loadout bonus and Defiant are NOT applied here. They belong to
	# the LANDING, not to a face — a Harmony die pays for its siblings once,
	# not once per face of an explosion chain. See landing_bonus().

	# A die never scores negative — penalties can zero a face out but not
	# push the total below zero.
	score = maxi(score, 0)

	return {"score": score, "notes": notes}


## The bonus a LANDING earns, on top of its face scores.
##
## These are the bonuses that belong to the landing rather than to a face:
## the loadout bonuses (a Harmony die pays for its siblings once, not once
## per face of an explosion chain) and Defiant (which asks whether the
## blind's floor would have zeroed this landing).
static func landing_bonus(
	variant_id: String,
	landing_total: int,
	context: Dictionary
) -> int:
	var rules := get_rules(variant_id)
	var bonus := _loadout_bonus(rules, context)

	var blind_rules: Dictionary = context.get("blind_rules", {})
	var blind_min := int(blind_rules.get("min_value", 0))
	var defiant := int(rules.get("blind_floor_bonus", 0))
	if blind_min > 0 and landing_total < blind_min and defiant > 0:
		bonus += defiant

	return bonus


## The full value of one landing: the face score, plus the landing bonus,
## plus the blind's rules.
##
## The game applies these in three steps because an explosion chain is
## scored face by face and then settled once. This is the same arithmetic
## for a single face, which is what the tests and the shop's EV read.
static func landing_score(
	variant_id: String,
	face_value: int,
	context: Dictionary = {}
) -> Dictionary:
	var face_result := evaluate(variant_id, face_value, context)
	var total: int = face_result["score"]
	var notes: Array = face_result["notes"]

	var bonus := landing_bonus(variant_id, total, context)
	if bonus != 0:
		total += bonus
		notes.append("%s from your loadout" % _signed(bonus))

	var blind_rules: Dictionary = context.get("blind_rules", {})
	var blind_score := apply_blind(total, blind_rules, get_rules(variant_id))
	if blind_score != total:
		notes.append("blind %d → %d" % [total, blind_score])

	return {"score": blind_score, "notes": notes}


## The bonuses a die earns from the shape of your loadout.
##
## These are the rules that make a LOADOUT a build rather than a shopping
## list: the same die is worth different amounts depending on what you
## brought with it, so "which six dice" becomes the question.
static func _loadout_bonus(rules: Dictionary, context: Dictionary) -> int:
	var total := 0
	var loadout: Array = context.get("loadout", [])
	var counts: Dictionary = context.get("loadout_counts", {})
	var variant_id: String = context.get("variant_id", "")
	var mine := int(counts.get(variant_id, 0))

	var spec: Dictionary = rules.get("count_bonus", {})
	var count_total := 0
	if spec.has("same_variant"):
		count_total += int(spec["same_variant"]) * maxi(0, mine - 1)
	if spec.has("distinct_variants"):
		count_total += int(spec["distinct_variants"]) * counts.size()
	if spec.has("loadout"):
		count_total += int(spec["loadout"]) * loadout.size()
	if spec.has("spares"):
		var owned_total := int(context.get("owned_total", loadout.size()))
		count_total += int(spec["spares"]) * maxi(0, owned_total - loadout.size())
	# The cap matters. A die that pays per spare would otherwise pay more
	# the more dice you bought — which turns the shop into an infinite-money
	# machine rather than a build.
	var cap := int(spec.get("cap", 0))
	if cap > 0:
		count_total = mini(count_total, cap)
	total += count_total

	# A bonus that only pays at exactly one count — a pair, and only a pair.
	var exact_count := int(rules.get("exact_pair_count", 0))
	if exact_count > 0 and mine == exact_count:
		total += int(rules.get("exact_pair_bonus", 0))

	# A bonus that only pays when the die stands alone.
	var solo := int(rules.get("solo_bonus", 0))
	if solo > 0 and mine == 1:
		total += solo

	return total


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
## `die_rules` is the landing die's own rules, so a die that is immune to
## the blind's cap can say so.
##
## A landing never scores negative.
static func apply_blind(
	score: int,
	rules: Dictionary,
	die_rules: Dictionary = {}
) -> int:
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
	if cap > 0 and value > cap and not bool(die_rules.get("blind_immune_cap", false)):
		value = cap

	return maxi(value, 0)


## Average score of one landing of this variant's die, including explosion
## chains. For a plain die it's the mean of the six face scores. For an
## exploding die, every exploding roll adds another throw's worth of
## expected score, up to the chain cap.
##
## The shop prices dice against this number — see dice_shop.gd.
static func expected_value(variant_id: String, context: Dictionary = {}) -> float:
	var dist := landing_distribution(variant_id, context)
	var total := 0.0
	for score in dist.keys():
		total += float(score) * float(dist[score])
	return total


## The full set of scores a single landing of this die can produce, as
## {score: probability}. Enumerated exactly, so ember's long explosion
## chains show up as real possibilities rather than being averaged away.
##
## The backbone of the shop: expected value, best-of-N value and the odds of
## any given score all fall out of this one distribution.
static func landing_distribution(variant_id: String, context: Dictionary = {}) -> Dictionary:
	var dist: Dictionary = {}
	for outcome in landing_outcomes(variant_id, context):
		var total := int(outcome["total"])
		dist[total] = float(dist.get(total, 0.0)) + float(outcome["prob"])
	return dist


## Every landing this die can produce, as a list of outcomes.
##
## Each outcome is {"total": int, "face": int, "prob": float}:
##
##   total — the landing's score BEFORE the blind's rules (the blind is
##           applied by the caller, exactly as apply_blind always has).
##   face  — the face the die is SHOWING when the landing ends, which is
##           the last face of an explosion chain.
##   prob  — how often this outcome comes up.
##
## The FACE is what the hand is made of. A landing of 22 from an exploding
## die shows a 4, and it is the 4 that sits in the pair or the straight —
## so the hand cannot be worked out from the score alone. This is the same
## enumeration as landing_distribution(), with the face kept, so the two
## can never drift apart.
static func landing_outcomes(variant_id: String, context: Dictionary = {}) -> Array:
	var explode := explode_faces(variant_id)
	var out: Array = []
	_expand_outcomes(variant_id, explode, context, 0.0, 1.0, 0, 0, out)
	return out


## Recursive worker for landing_outcomes. Walks every possible chain of
## faces, tracking the running score, the probability of reaching it, and
## the face the chain ends on.
##
## The depth cap matches the game's: the first face plus MAX_EXPLOSIONS
## extra rolls, so a chain is at most four faces long.
static func _expand_outcomes(
	variant_id: String,
	explode: Array[int],
	context: Dictionary,
	acc_score: float,
	prob: float,
	depth: int,
	last_face: int,
	out: Array
) -> void:
	for face in range(1, 7):
		var score := float(evaluate(variant_id, face, context)["score"])
		var new_prob := prob / 6.0
		# The chain continues while an exploding face comes up, up to the
		# cap: the first face plus MAX_EXPLOSIONS extra rolls.
		if explode.has(face) and depth < MAX_EXPLOSIONS:
			_expand_outcomes(
				variant_id, explode, context, acc_score + score, new_prob,
				depth + 1, face, out
			)
		else:
			var total := acc_score + score
			# The landing bonus belongs to the landing, so it is added once
			# here at the end of the chain — not once per face.
			total += float(landing_bonus(variant_id, int(total), context))
			out.append({"total": int(total), "face": face, "prob": new_prob})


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


## The loadout bonus this die is currently earning.
##
## The hover card shows this, so the player can see a Harmony die paying
## them +2 without having to work it out from the loadout.
static func current_loadout_bonus(variant_id: String, context: Dictionary) -> int:
	return _loadout_bonus(get_rules(variant_id), context)


## Format a number with an explicit sign ("+2" / "-3").
static func _signed(value: int) -> String:
	return ("+" if value >= 0 else "") + str(value)
