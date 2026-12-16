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


## Format a number with an explicit sign ("+2" / "-3").
static func _signed(value: int) -> String:
	return ("+" if value >= 0 else "") + str(value)
