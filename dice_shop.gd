extends RefCounted
## What dice cost, and what they're worth.
##
## Two kinds of number live here:
##
##   BASE_PRICES — what one die costs the first time you buy it.
##   (see DiceStats.expected_value for what a die is actually worth)
##
## Prices are deliberately approximate — they track expected value, but they
## are NOT a strict ranking. Variance matters: a die that can roll a 0 is
## worth less than its EV suggests for hitting a target, and a die with an
## explosion chain can blow far past its EV in a good round. These numbers
## are the first thing to retune after a playtest — see the README's
## "Tuning" section.

const DiceStats = preload("res://dice_stats.gd")

# First-copy price per die. "classic" is the starter die — you begin with
# six of them and they're not for sale, so the shop list is everything else.
const BASE_PRICES := {
	"bone": 30,
	"obsidian": 45,
	"marble": 60,
	"gold": 65,
	"crimson": 75,
	"glass": 85,
	"ember": 95,
}

# Every copy after the first costs half the base price more than the copy
# before it — 1.0x, 1.5x, 2.0x of the base. Stacking one flavour of die is
# a luxury, not a strategy.
const COPY_STEP := 0.5

# Deltas in the shop UI.
const EV_FIELDS := 2


## Is this die sold in the shop?
static func is_for_sale(variant_id: String) -> bool:
	return BASE_PRICES.has(variant_id)


## Price of the next copy of a die. The first copy is the base price; each
## copy after that adds COPY_STEP of the base on top of the last.
static func copy_cost(variant_id: String, owned_count: int) -> int:
	var base := int(BASE_PRICES.get(variant_id, 0))
	if base <= 0:
		return 0
	return base + int(round(base * COPY_STEP * owned_count))


## The variant ids the shop offers, in a stable order.
static func for_sale_ids() -> Array[String]:
	var ids: Array[String] = []
	for id in BASE_PRICES.keys():
		ids.append(str(id))
	ids.sort()
	return ids


## Short blurb of what a die does, for the shop row. Falls back to the stat
## layer's own text so the shop and the inventory tooltip never disagree.
static func summary(variant_id: String) -> String:
	return DiceStats.get_stat_text(variant_id)
