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
#
# These are Balatro's price scale: small flat numbers, $3 to $10, the same
# at every level of the run. Balatro never reprices an item as the run
# deepens, and neither does this — what changes is what you can afford,
# not what things cost. A blind pays $3-$5 plus a tenth of your score, so
# one blind's income buys roughly one die: a cheap one twice over, a
# top-priced one if you saved for it.
const BASE_PRICES := {
	"bone": 3,
	"obsidian": 5,
	"marble": 6,
	"gold": 7,
	"crimson": 8,
	"glass": 7,
	"ember": 10,
	"harmony": 7,
	"twin": 9,
	"quorum": 8,
	"solo": 8,
	"drift": 6,
	"unbroken": 9,
	"defiant": 10,
	"threshold": 9,
	"parity": 7,
	"fuse": 10,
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



## Which dice the shop stocks, by level.
##
## The stock changes as the run deepens, so the blind you are about to play
## decides which of the available dice is worth having — instead of the shop
## always offering every die and the answer always being the same one.
##
## Level 1 sells the cheap, reliable dice. Each level opens up a couple more,
## and the later levels drop the ones that have stopped earning their price.
const LEVEL_STOCK := {
	0: ["bone", "obsidian"],
	1: ["bone", "obsidian", "marble", "gold", "harmony"],
	2: ["obsidian", "marble", "gold", "crimson", "glass", "quorum", "twin"],
	3: [
		"marble", "gold", "crimson", "glass", "ember", "solo", "drift",
		"unbroken", "defiant", "threshold", "parity", "fuse",
	],
}


## The dice the shop stocks at a given level, in a stable order.
##
## A level past the end of the table stocks everything, so a run that has
## been extended (or a save from a bigger table) still has a shop.
static func stock_for_level(level_index: int) -> Array[String]:
	var ids: Array[String] = []
	if LEVEL_STOCK.has(level_index):
		for id in LEVEL_STOCK[level_index]:
			ids.append(str(id))
	else:
		for id in BASE_PRICES.keys():
			ids.append(str(id))
	ids.sort()
	return ids


## Is this die in the shop's stock at this level?
static func is_in_stock(variant_id: String, level_index: int) -> bool:
	return stock_for_level(level_index).has(variant_id)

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
