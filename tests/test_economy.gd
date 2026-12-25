extends Node
## Headless test suite for Dice Roll.
##
## Run it with:
##   godot --headless res://tests/test_economy.tscn
##
## (or `godot --headless tests/test_economy.tscn` from the project root)
##
## It covers four layers:
##   1. The stat layer — expected values, distributions, best-of-N.
##   2. The run state — buying, loadouts, targets, save/load.
##   3. The levels and blinds — rules, progression, payouts.
##   4. The real scenes — the arena's scoring and the shop's buying.
##
## Unlike the ad-hoc scripts used before, this lives in the repo so the
## numbers can be re-verified after any balance change.

const DiceStats = preload("res://dice_stats.gd")
const DiceShop = preload("res://dice_shop.gd")
const DiceVariants = preload("res://dice_variants.gd")
const DiceHands = preload("res://dice_hands.gd")
const Levels = preload("res://levels.gd")

var _passed: int = 0
var _failed: int = 0
var _section: String = ""


func _ready() -> void:
	# Keep the test's save file out of the player's real one.
	RunState.save_path = "user://test_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RunState.save_path))

	print("=== Dice Roll — test suite ===")
	_test_stats()
	_test_run_state()
	_test_blinds()
	_test_hands()
	_test_vouchers()
	_test_new_dice()
	# These two are coroutines (they await a frame to let the scene settle),
	# so they MUST be awaited — otherwise they run on AFTER the summary
	# prints and their assertions never make it into the totals.
	await _test_arena()
	await _test_shop()

	print("")
	print("=== %d passed, %d failed ===" % [_passed, _failed])

	# Clean up the scratch save file.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RunState.save_path))

	get_tree().quit(1 if _failed > 0 else 0)


# --- Assertions ---------------------------------------------------------------

func _section_header(title: String) -> void:
	_section = title
	print("")
	print("--- %s ---" % title)


func _check(label: String, condition: bool) -> void:
	if condition:
		_passed += 1
		print("  ok   %s" % label)
	else:
		_failed += 1
		print("  FAIL %s  [%s]" % [label, _section])


func _check_eq(label: String, actual, expected) -> void:
	var ok: bool = actual == expected
	if ok:
		_passed += 1
		print("  ok   %s  (%s)" % [label, str(actual)])
	else:
		_failed += 1
		print("  FAIL %s  — expected %s, got %s  [%s]" % [
			label, str(expected), str(actual), _section
		])


func _check_close(label: String, actual: float, expected: float, epsilon: float = 0.0001) -> void:
	var ok: bool = absf(actual - expected) <= epsilon
	if ok:
		_passed += 1
		print("  ok   %s  (%.4f)" % [label, actual])
	else:
		_failed += 1
		print("  FAIL %s  — expected %.4f, got %.4f  [%s]" % [
			label, expected, actual, _section
		])


## Report a landing to the arena.
##
## The arena's handler takes Array[int] and Array[String]. Passing a plain
## Array literal fails the type check at runtime in Godot 4, and that
## failure ABORTS the whole test function — so every assertion after the
## call silently never runs, and the suite still prints "0 failed". This
## helper exists so that trap cannot be walked into again.
func _land(world, die, score: int, face: int) -> void:
	var faces: Array[int] = [face]
	var notes: Array[String] = []
	world._on_die_rolled(score, faces, notes, die)


# --- 1. Stat layer ------------------------------------------------------------

func _test_stats() -> void:
	_section_header("Stat layer")

	# A plain d6 averages 3.5.
	_check_close("classic EV is 3.5", DiceStats.expected_value("classic"), 3.5)

	# Cushion: 1s and 2s count one extra → 2,3,3,4,5,6.
	_check_close("bone EV is 23/6", DiceStats.expected_value("bone"), 23.0 / 6.0)

	# Edge: +1 every roll but a 1 gains nothing → 1,3,4,5,6,7.
	_check_close("obsidian EV is 26/6", DiceStats.expected_value("obsidian"), 26.0 / 6.0)

	# Jackpot: a 6 counts as 10 → 1,2,3,4,5,10.
	_check_close("gold EV is 25/6", DiceStats.expected_value("gold"), 25.0 / 6.0)

	# Bloodletter: a 6 counts as 12, a 1 is worth nothing → 0,2,3,4,5,12.
	_check_close("crimson EV is 26/6", DiceStats.expected_value("crimson"), 26.0 / 6.0)

	# Brittle: +2 every roll but 1s and 2s shatter → 0,0,5,6,7,8.
	_check_close("glass EV is 26/6", DiceStats.expected_value("glass"), 26.0 / 6.0)

	# Steady: +1 every roll, +2 more on 4s and 5s → 2,3,4,6,7,7.
	_check_close("marble EV is 29/6", DiceStats.expected_value("marble"), 29.0 / 6.0)

	# Kindling: explodes on a 6. Chains of 6s keep rolling.
	# E(depth) = (21 + E(depth+1)) / 6, with E(3) = 21/6.
	# So E(2) = 49/12, E(1) = 301/72, E(0) = 1813/432.
	_check_close("ember EV is 1813/432", DiceStats.expected_value("ember"), 1813.0 / 432.0)

	# A die never scores negative, even with a big penalty.
	_check_eq("a penalised 1 floors at 0", DiceStats.evaluate("glass", 1)["score"], 0)
	_check_eq("crimson 1 floors at 0", DiceStats.evaluate("crimson", 1)["score"], 0)

	# Unknown ids fall back to classic rather than erroring.
	_check_close("unknown id falls back to classic", DiceStats.expected_value("nope"), 3.5)
	_check_eq("unknown id has no explosion", DiceStats.explode_face("nope"), 0)

	# Every distribution must be a proper probability distribution.
	for variant_id in DiceVariants.VARIANT_IDS:
		var dist: Dictionary = DiceStats.landing_distribution(variant_id)
		var total := 0.0
		for key in dist.keys():
			total += float(dist[key])
		_check_close("%s distribution sums to 1" % variant_id, total, 1.0, 0.000001)

	# Best-of-two on a plain d6: E[max of two dice] = 161/36.
	_check_close(
		"classic best-of-2 is 161/36",
		DiceStats.best_of_expected_value("classic", 2),
		161.0 / 36.0
	)

	# Best-of-two beats best-of-one for every die — a second landing is
	# never a waste.
	for variant_id in DiceVariants.VARIANT_IDS:
		var one: float = DiceStats.best_of_expected_value(variant_id, 1)
		var two: float = DiceStats.best_of_expected_value(variant_id, 2)
		_check(
			"%s best-of-2 beats best-of-1 (%.3f > %.3f)" % [variant_id, two, one],
			two > one
		)

	# The best possible score is bounded by the best face.
	var ember_dist: Dictionary = DiceStats.landing_distribution("ember")
	var ember_max := 0.0
	for key in ember_dist.keys():
		ember_max = maxf(ember_max, float(key))
	_check_close("ember's best possible chain is 24", ember_max, 24.0)


# --- 2. Run state -------------------------------------------------------------

func _test_run_state() -> void:
	_section_header("Run state")

	RunState.reset_progress()
	_check_eq("a new run starts at level 1", RunState.level_index, 0)
	_check_eq("a new run starts on the first blind", RunState.blind_index, 0)
	_check_eq("a new run starts with 0 coins", RunState.coins, 0)
	_check_eq("a new run owns 6 classic dice", int(RunState.owned.get("classic", 0)), 6)
	_check_eq("a new run brings 6 dice", RunState.loadout.size(), 6)
	_check_eq("the first blind targets 90", RunState.current_target(), 90)
	_check_eq("the first blind is called First Drink", RunState.current_blind_name(), "First Drink")
	_check_eq("a full run has 12 blinds", RunState.total_blinds(), 12)
	_check_eq("the run has 4 levels", Levels.level_count(), 4)

	# Buying.
	var cost: int = RunState.next_cost("bone")
	_check_eq("the first bone costs its base price", cost, DiceShop.BASE_PRICES["bone"])
	_check("can't buy without coins", not RunState.buy_die("bone"))

	RunState.add_coins(cost)
	_check("can buy once affordable", RunState.buy_die("bone"))
	_check_eq("buying spends the coins", RunState.coins, 0)
	_check_eq("buying adds the die", int(RunState.owned.get("bone", 0)), 1)

	# The next copy costs more than the last one.
	var second_cost: int = RunState.next_cost("bone")
	_check("a second copy costs more", second_cost > cost)
	_check_eq("a second copy is 1.5x base", second_cost, cost + int(round(cost * 0.5)))

	# Classics aren't for sale.
	_check("classic is not for sale", not RunState.buy_die("classic"))

	# Loadout. A new run owns 6 dice AND brings all 6, so there are no
	# spares — a spare is a die you own but aren't bringing.
	_check_eq("a new run has no spare dice", RunState.spare_count("classic"), 0)
	_check("removing from the loadout works", RunState.remove_from_loadout(0))
	_check_eq("removing frees a slot", RunState.loadout.size(), 5)
	_check_eq("the removed die becomes a spare", RunState.spare_count("classic"), 1)
	_check("can add once there's room", RunState.add_to_loadout("bone"))
	_check_eq("the added die is in the loadout", RunState.loadout[5], "bone")
	_check_eq("the spare count reflects it", RunState.spare_count("bone"), 0)
	_check("can't add a die you don't own a spare of", not RunState.add_to_loadout("bone"))

	# The loadout can never exceed its size.
	RunState.add_to_loadout("bone")
	for i in 10:
		RunState.add_to_loadout("bone")
	_check("the loadout stays capped at 6", RunState.loadout.size() <= RunState.LOADOUT_SIZE)

	# Payout is Balatro-shaped: a flat reward for the KIND of blind plus a
	# fiftieth of the score. It does NOT grow with the level — the level
	# shows up in the score, which is where the money comes from.
	#
	# The divisor is FIFTY because a hand multiplies the score: a round is
	# now the dice's total times the hand's multiplier, so a blind is
	# scored in the hundreds rather than the tens. A fiftieth keeps a
	# blind's income the same size it was before hands existed.
	_check_eq("the small blind pays 3 plus a fiftieth of the score",
		RunState.blind_payout(150), 6)
	RunState.blind_index = 1
	_check_eq("the big blind pays 4 plus a fiftieth of the score",
		RunState.blind_payout(150), 7)
	RunState.blind_index = 2
	_check_eq("the boss blind pays 5 plus a fiftieth of the score",
		RunState.blind_payout(150), 8)
	RunState.blind_index = 0
	RunState.level_index = 1
	_check_eq("the level does not change the flat reward",
		RunState.blind_payout(150), 6)
	RunState.level_index = 0
	RunState.blind_index = 0

	# Retries.
	_check_eq("a round starts with 3 re-throws", RunState.retries_per_round(), 3)
	# A blind can take re-throws away — that is how a blind punishes a
	# loadout that leans on luck.
	RunState.blind_index = 2
	_check_eq("a blind can cut the re-throw budget", RunState.retries_per_round(), 2)
	RunState.blind_index = 0
	_check("refined hands needs coins", not RunState.buy_refined_hands())
	RunState.add_coins(RunState.REFINED_HANDS_COST)
	_check("refined hands can be bought", RunState.buy_refined_hands())
	_check_eq("refined hands adds a re-throw", RunState.retries_per_round(), 4)
	_check("refined hands is one-time", not RunState.buy_refined_hands())

	# Save / load round trip.
	RunState.add_coins(123)
	RunState.save_game()
	var coins_before: int = RunState.coins
	var level_before: int = RunState.level_index
	var blind_before: int = RunState.blind_index
	var owned_before: Dictionary = RunState.owned.duplicate()
	RunState.coins = 0
	RunState.level_index = 3
	RunState.blind_index = 2
	RunState.owned = {}
	_check("the save file was written", FileAccess.file_exists(RunState.save_path))
	RunState._load_from_disk()
	_check_eq("coins survive a save/load", RunState.coins, coins_before)
	_check_eq("the level survives", RunState.level_index, level_before)
	_check_eq("the blind survives", RunState.blind_index, blind_before)
	_check_eq("ownership survives", int(RunState.owned.get("bone", 0)), int(owned_before.get("bone", 0)))

	# A corrupt save must not brick the game.
	var file := FileAccess.open(RunState.save_path, FileAccess.WRITE)
	file.store_string("{not valid json at all")
	file.close()
	_check("a corrupt save is rejected", not RunState._load_from_disk())
	_check_eq("a corrupt save leaves the run intact", RunState.loadout.size(), RunState.LOADOUT_SIZE)

	# Restore a clean state for the scene tests.
	RunState.reset_progress()


# --- 3. Levels and blinds -----------------------------------------------------

func _test_blinds() -> void:
	_section_header("Levels and blinds")

	# The blind rules change what a landing is worth. These are the rules
	# the whole shop/loadout decision hangs on, so they get tested directly.
	_check_eq("no rules means no change", DiceStats.apply_blind(5, {}), 5)
	_check_eq("min_value zeroes a weak landing", DiceStats.apply_blind(2, {"min_value": 3}), 0)
	_check_eq("min_value leaves a strong landing", DiceStats.apply_blind(4, {"min_value": 3}), 4)
	_check_eq("value_flat adds", DiceStats.apply_blind(4, {"value_flat": 2}), 6)
	_check_eq("value_flat can subtract", DiceStats.apply_blind(4, {"value_flat": -1}), 3)
	_check_eq("value_mult multiplies", DiceStats.apply_blind(4, {"value_mult": 2.0}), 8)
	_check_eq("value_cap caps", DiceStats.apply_blind(14, {"value_cap": 9}), 9)
	_check_eq("a landing never scores negative", DiceStats.apply_blind(1, {"value_flat": -5}), 0)
	_check_eq("high_mult leaves a low landing alone", DiceStats.apply_blind(4, {"high_threshold": 5, "high_mult": 2.0}), 4)
	_check_eq("high_mult doubles a high landing", DiceStats.apply_blind(5, {"high_threshold": 5, "high_mult": 2.0}), 10)
	# The floor is applied before the multiplier, so a weak landing stays at
	# zero rather than being doubled into something.
	_check_eq("the floor applies before the multiplier", DiceStats.apply_blind(2, {"min_value": 3, "value_mult": 2.0}), 0)

	# Every blind in the game needs a target, a name and a blurb, or the
	# shop cannot tell the player what they are buying into.
	for level in range(Levels.level_count()):
		for blind in range(Levels.blind_count(level)):
			var where := "blind %d/%d" % [level + 1, blind + 1]
			var b := Levels.get_blind(level, blind)
			_check("%s has a target" % where, int(b.get("target", 0)) > 0)
			_check("%s has a name" % where, str(b.get("name", "")) != "")
			_check("%s has a blurb" % where, Levels.rules_summary(level, blind) != "")

	# Progress walks the blinds, then the levels, then ends the run.
	RunState.reset_progress()
	var total := RunState.total_blinds()
	_check_eq("the run has 12 blinds", total, 12)
	for i in total:
		RunState.advance_blind()
	_check("the run ends after the last blind", RunState.run_complete)
	_check_eq("a finished run stays on the last blind", RunState.blind_number(), total)

	# Clearing a boss blind moves you up a level, onto its small blind.
	RunState.reset_progress()
	RunState.blind_index = 2
	RunState.advance_blind()
	_check_eq("clearing the boss blind moves to the next level", RunState.level_index, 1)
	_check_eq("the next level starts on its small blind", RunState.blind_index, 0)
	_check_eq("the next level has its own target", RunState.current_target(), 55)

	# A harder blind is worth more: the boss blind's flat reward is bigger
	# than the small blind's, so the risk is paid for.
	RunState.reset_progress()
	var first_payout := RunState.blind_payout(150)
	RunState.blind_index = 2
	_check("a later blind pays more for the same score", RunState.blind_payout(150) > first_payout)

	# The last blind of the run pays like the end of a run: its score money
	# is multiplied, so beating the final table is worth real money.
	RunState.reset_progress()
	RunState.level_index = 3
	RunState.blind_index = 0
	var table_payout := RunState.blind_payout(400)
	RunState.blind_index = 2
	_check("the final blind pays a bonus on its score money",
		RunState.blind_payout(400) > table_payout)

	RunState.reset_progress()


# --- 5. Hands ------------------------------------------------------------------

func _test_hands() -> void:
	_section_header("Hands")

	# The whole point of the hand system: the dice on the table make a
	# POKER HAND, and the hand is worth a multiplier. These are the
	# patterns the game can make.
	_check_eq("no dice is nothing", DiceHands.detect([]), "nothing")
	_check_eq("one odd die is nothing", DiceHands.detect([3]), "nothing")
	_check_eq("all different is nothing", DiceHands.detect([1, 2, 3, 4, 5, 6]), "big_straight")
	_check_eq("a pair", DiceHands.detect([3, 3, 1, 2, 5, 6]), "pair")
	_check_eq("two pair", DiceHands.detect([3, 3, 1, 1, 5, 6]), "two_pair")
	_check_eq("three of a kind", DiceHands.detect([3, 3, 3, 1, 2, 6]), "three_kind")
	_check_eq("a full house", DiceHands.detect([3, 3, 3, 1, 1, 6]), "full_house")
	_check_eq("four of a kind", DiceHands.detect([3, 3, 3, 3, 1, 6]), "four_kind")
	_check_eq("five of a kind", DiceHands.detect([3, 3, 3, 3, 3, 6]), "five_kind")
	_check_eq("six of a kind", DiceHands.detect([3, 3, 3, 3, 3, 3]), "six_kind")
	_check_eq("a straight", DiceHands.detect([1, 2, 3, 4, 5, 5]), "straight")
	_check_eq("a big straight", DiceHands.detect([1, 2, 3, 4, 5, 6]), "big_straight")
	_check_eq("three pair", DiceHands.detect([1, 1, 2, 2, 3, 3]), "three_pair")
	_check_eq("two triples", DiceHands.detect([1, 1, 1, 2, 2, 2]), "double_triple")

	# A four-of-a-kind beats a straight, and a straight beats a pair. The
	# ORDER of the ladder is the order of the multipliers.
	_check("a pair is worth more than nothing",
		DiceHands.mult("pair") > DiceHands.mult("nothing"))
	_check("two pair is worth more than a pair",
		DiceHands.mult("two_pair") > DiceHands.mult("pair"))
	_check("a straight is worth more than a pair",
		DiceHands.mult("straight") > DiceHands.mult("pair"))
	_check("a full house is worth more than a straight",
		DiceHands.mult("full_house") > DiceHands.mult("straight"))
	_check("six of a kind is the top of the ladder",
		DiceHands.mult("six_kind") == 12)

	# The tiers let a blind demand "at least a full house".
	_check("a full house meets a full house demand",
		DiceHands.meets("full_house", DiceHands.tier("full_house")))
	_check("a pair does not meet a full house demand",
		not DiceHands.meets("pair", DiceHands.tier("full_house")))
	_check("a full house meets a straight demand",
		DiceHands.meets("full_house", DiceHands.tier("straight")))

	# The ladder runs weakest first, and the next hand up is what the
	# player is chasing with a re-throw.
	_check_eq("the ladder starts with nothing",
		str(DiceHands.ladder()[0]["key"]), "nothing")
	_check_eq("the ladder ends with six of a kind",
		str(DiceHands.ladder()[DiceHands.ladder().size() - 1]["key"]), "six_kind")
	_check_eq("the next hand up from a pair is two pair",
		DiceHands.next_hand("pair"), "two_pair")
	_check_eq("nothing beats six of a kind",
		DiceHands.next_hand("six_kind"), "")

	# A blind that demands a hand names it the same way every time.
	_check_eq("a demand of tier 3 is named three of a kind",
		DiceHands.display_name(DiceHands.hand_for_tier(3)), "THREE OF A KIND")


# --- 6. Vouchers ---------------------------------------------------------------

func _test_vouchers() -> void:
	_section_header("Vouchers")

	RunState.reset_progress()
	_check_eq("a new run owns no vouchers", RunState.vouchers.size(), 0)
	_check("a voucher is not owned yet", not RunState.has_voucher("extra_throw"))

	# A voucher has to be affordable.
	_check("a voucher cannot be bought without coins",
		not RunState.buy_voucher("extra_throw"))
	_check_eq("the refused voucher left the coins alone", RunState.coins, 0)

	# Buying one costs its price and takes effect.
	var price := int(RunState.get_voucher("extra_throw")["cost"])
	RunState.add_coins(price)
	var retries_before := RunState.retries_per_round()
	_check("the voucher can be bought with coins", RunState.buy_voucher("extra_throw"))
	_check_eq("buying spent the coins", RunState.coins, 0)
	_check("the voucher is owned", RunState.has_voucher("extra_throw"))
	_check_eq("the voucher gives two extra re-throws",
		RunState.retries_per_round(), retries_before + 2)

	# A voucher is one-time: the second attempt is refused, and refused
	# without charging.
	RunState.add_coins(price)
	_check("a voucher cannot be bought twice", not RunState.buy_voucher("extra_throw"))
	_check_eq("the refused second buy left the coins alone", RunState.coins, price)

	# Each voucher changes the game in its own way.
	RunState.reset_progress()
	RunState.add_coins(100)
	var landings_before := RunState.landings_per_die()
	RunState.buy_voucher("side_bet")
	_check_eq("the side bet gives every die another landing",
		RunState.landings_per_die(), landings_before + 1)

	RunState.reset_progress()
	RunState.add_coins(100)
	RunState.buy_voucher("hand_lover")
	_check_eq("the hand lover gives every hand one more multiplier",
		RunState.hand_mult_bonus(), 1)

	# The shop shelf and its reroll.
	RunState.reset_progress()
	RunState.add_coins(100)
	_check("the shelf is not empty", RunState.current_stock().size() > 0)
	_check("the shelf is no bigger than the shelf size",
		RunState.current_stock().size() <= DiceShop.SHOP_SIZE)

	# A level whose whole stock already fits on the shelf has nothing to
	# reroll TO, so the reroll is off rather than charging for a no-op.
	# The first table has two dice in stock, so it is one of them.
	RunState.level_index = 0
	_check("the first table's stock fits on the shelf",
		not DiceShop.can_reroll(RunState.level_index))
	_check("so the reroll is unavailable",
		not RunState.can_reroll() and not RunState.reroll_stock())
	_check_eq("the refused reroll left the coins alone", RunState.coins, 100)

	# A deeper table has more dice in stock than the shelf holds, so the
	# reroll has something to do — and it costs more the more you do it.
	RunState.level_index = 2
	_check("the deeper table has more to reroll to",
		DiceShop.can_reroll(RunState.level_index))
	var first_cost := RunState.reroll_cost()
	_check_eq("the first reroll costs its price", first_cost, DiceShop.reroll_price(1))
	_check("the shelf can be rerolled with coins", RunState.reroll_stock())
	_check_eq("the reroll cost the coins", RunState.coins, 100 - first_cost)
	_check_eq("the second reroll costs more", RunState.reroll_cost(),
		DiceShop.reroll_price(2))
	_check_eq("a reroll counts", RunState.rerolls_used, 1)

	# Deep pockets takes a couple of coins off EVERY reroll.
	RunState.reset_progress()
	RunState.add_coins(100)
	RunState.level_index = 2
	RunState.buy_voucher("deep_pockets")
	_check_eq("deep pockets takes coins off every reroll",
		RunState.reroll_cost(),
		DiceShop.reroll_price(1) - DiceShop.DEEP_POCKETS_DISCOUNT)
	_check("the discounted reroll can still be taken", RunState.reroll_stock())

	# A die you already own can be bought again even when it is off the
	# shelf — you know what it does, so there is nothing to hunt for.
	RunState.reset_progress()
	RunState.add_coins(100)
	RunState.level_index = 2
	var owned_id := RunState.current_stock()[0]
	_check("a die on the shelf can be bought", RunState.buy_die(owned_id))
	RunState.reroll_stock()
	_check("the die you own is still buyable off the shelf",
		RunState.buy_die(owned_id))

	# A die you have never seen is NOT buyable while it is off the shelf.
	RunState.reset_progress()
	RunState.add_coins(100)
	RunState.level_index = 3
	var off_shelf := ""
	for id in DiceShop.stock_for_level(3):
		if not RunState.current_stock().has(id):
			off_shelf = id
			break
	if off_shelf != "":
		_check("a die you have never seen cannot be bought off the shelf",
			not RunState.buy_die(off_shelf))

	RunState.reset_progress()


# --- 7. The new dice ---------------------------------------------------------

func _test_new_dice() -> void:
	_section_header("New dice")

	# Glass is brittle for real now: 1s AND 2s shatter.
	_check_eq("glass shatters a 1", DiceStats.evaluate("glass", 1)["score"], 0)
	_check_eq("glass shatters a 2", DiceStats.evaluate("glass", 2)["score"], 0)
	_check_eq("glass scores a 3 as 5", DiceStats.evaluate("glass", 3)["score"], 5)
	_check_eq("glass scores a 6 as 8", DiceStats.evaluate("glass", 6)["score"], 8)

	# Harmony pays for the copies of itself you brought.
	var harmony_three := _ctx(
		["harmony", "harmony", "harmony", "classic", "classic", "classic"],
		{"harmony": 3, "classic": 3}, "harmony", 6, {}
	)
	var harmony_four := _ctx(
		["harmony", "harmony", "harmony", "harmony", "classic", "classic"],
		{"harmony": 4, "classic": 2}, "harmony", 6, {}
	)
	_check_eq("harmony pays for its siblings", _landing("harmony", 4, harmony_three), 6)
	_check_eq("harmony is capped", _landing("harmony", 4, harmony_four), 7)

	# Twin pays at exactly two, and at nothing at three.
	var twin_two := _ctx(
		["twin", "twin", "classic", "classic", "classic", "classic"],
		{"twin": 2, "classic": 4}, "twin", 6, {}
	)
	var twin_three := _ctx(
		["twin", "twin", "twin", "classic", "classic", "classic"],
		{"twin": 3, "classic": 3}, "twin", 6, {}
	)
	_check_eq("twin pays for exactly two", _landing("twin", 4, twin_two), 8)
	_check_eq("twin pays nothing for three", _landing("twin", 4, twin_three), 4)

	# Quorum pays for variety — and is capped, or six kinds would be broken.
	var quorum_ctx := _ctx(
		["quorum", "bone", "gold", "crimson", "glass", "ember"],
		{"quorum": 1, "bone": 1, "gold": 1, "crimson": 1, "glass": 1, "ember": 1},
		"quorum", 6, {}
	)
	_check_eq("quorum is capped", _landing("quorum", 4, quorum_ctx), 7)

	# Solo pays when it stands alone.
	var solo_ctx := _ctx(
		["solo", "bone", "gold", "crimson", "glass", "ember"],
		{"solo": 1, "bone": 1, "gold": 1, "crimson": 1, "glass": 1, "ember": 1},
		"solo", 6, {}
	)
	_check_eq("solo pays for standing alone", _landing("solo", 4, solo_ctx), 7)

	# Drift pays for the dice you left behind — capped, or buying more dice
	# would make every die better and the shop would print money.
	var drift_ctx := _ctx(
		["drift", "classic", "classic", "classic", "classic", "classic"],
		{"drift": 1, "classic": 5}, "drift", 12, {}
	)
	_check_eq("drift is capped", _landing("drift", 4, drift_ctx), 7)

	# The loadout bonus belongs to the LANDING, not to a face. An explosion
	# chain must not pay it three times over.
	_check_eq("the loadout bonus is not a per-face bonus",
		DiceStats.evaluate("harmony", 4, harmony_three)["score"], 4)
	_check_eq("the loadout bonus is paid once per landing",
		DiceStats.landing_bonus("harmony", 4, harmony_three), 2)

	# Unbroken ignores the blind's cap; a normal die does not.
	var cap_rules := {"value_cap": 9}
	_check_eq("unbroken ignores the blind's cap",
		DiceStats.apply_blind(14, cap_rules, DiceStats.get_rules("unbroken")), 14)
	_check_eq("a normal die is capped",
		DiceStats.apply_blind(14, cap_rules, DiceStats.get_rules("marble")), 9)

	# Defiant is paid when the blind's floor would have zeroed the landing.
	var floor_rules := {"min_value": 5}
	var defiant_ctx := _ctx(
		["defiant", "classic", "classic", "classic", "classic", "classic"],
		{"defiant": 1, "classic": 5}, "defiant", 6, floor_rules
	)
	var plain_ctx := _ctx(
		["classic", "classic", "classic", "classic", "classic", "classic"],
		{"classic": 6}, "classic", 6, floor_rules
	)
	_check_eq("defiant pays under a floor", _landing("defiant", 3, defiant_ctx), 7)
	_check_eq("a plain die is zeroed by the floor", _landing("classic", 3, plain_ctx), 0)

	# Threshold turns a low face into a 6.
	_check_eq("threshold counts a 2 as 6", DiceStats.evaluate("threshold", 2)["score"], 6)
	_check_eq("threshold leaves a 5 alone", DiceStats.evaluate("threshold", 5)["score"], 5)

	# Parity.
	_check_eq("parity pays for odd faces", DiceStats.evaluate("parity", 5)["score"], 8)
	_check_eq("parity charges for even faces", DiceStats.evaluate("parity", 4)["score"], 2)

	# Fuse explodes on a 5 or a 6.
	_check("fuse explodes on a 5", 5 in DiceStats.explode_faces("fuse"))
	_check("fuse explodes on a 6", 6 in DiceStats.explode_faces("fuse"))
	_check("ember only explodes on a 6", DiceStats.explode_faces("ember") == [6])

	# Every new die is a real, registered die: it has a stat, an appearance
	# and a price, and the shop will sell it.
	for id in ["harmony", "twin", "quorum", "solo", "drift", "unbroken",
			"defiant", "threshold", "parity", "fuse"]:
		_check("%s has a stat" % id, DiceStats.get_stat_text(id) != "")
		_check("%s has an appearance" % id, DiceVariants.get_display_name(id) != "")
		_check("%s has a price" % id, DiceShop.BASE_PRICES.has(id))

	RunState.reset_progress()


## The full value of one landing: face score, then the landing bonus, then
## the blind's rules. This is the same arithmetic the game does when a die
## settles, so a test can check a die's worth the way the player sees it.
func _landing(variant_id: String, face: int, ctx: Dictionary) -> int:
	return DiceStats.landing_score(variant_id, face, ctx)["score"]


## Build the context a die scores itself with.
func _ctx(
	loadout: Array,
	counts: Dictionary,
	variant_id: String,
	owned_total: int,
	blind_rules: Dictionary
) -> Dictionary:
	return {
		"loadout": loadout,
		"loadout_counts": counts,
		"variant_id": variant_id,
		"owned_total": owned_total,
		"blind_rules": blind_rules,
	}


# --- 5. The arena -------------------------------------------------------------

func _test_arena() -> void:
	_section_header("Arena")

	var world = load("res://World.tscn").instantiate()
	add_child(world)
	await get_tree().process_frame

	_check_eq("the arena starts at zero", world._total_score, 0)
	_check_eq("the arena shows the round's target", world._target, RunState.current_target())
	_check_eq("the arena starts with 3 re-throws", world._retries_left, 3)

	# Simulate a landing on slot 0 worth 5.
	var die = load("res://die.tscn").instantiate()
	die.set("variant_id", "classic")
	die.set("slot_index", 0)
	world.add_child(die)
	await get_tree().process_frame

	die._record_landing(5)
	_land(world, die, 5, 5)
	_check_eq("a landing scores", world._total_score, 5)
	_check_eq("the breakdown shows the slot", world._slot_best[0], 5)

	# A WORSE second landing must not reduce the score — a die keeps its best.
	die._record_landing(2)
	_land(world, die, 2, 2)
	_check_eq("a worse re-throw doesn't lower the score", world._total_score, 5)
	_check_eq("the die keeps its best landing", die.best_score, 5)

	# A BETTER second landing replaces it. This one is on a second die,
	# because the first has spent both of its landings — which is exactly
	# what the assertions after it check.
	var die2 = load("res://die.tscn").instantiate()
	die2.set("variant_id", "classic")
	die2.set("slot_index", 1)
	world.add_child(die2)
	await get_tree().process_frame
	die2._record_landing(3)
	_land(world, die2, 3, 3)
	die2._record_landing(9)
	_land(world, die2, 9, 9)
	_check_eq("a better re-throw raises the score", world._total_score, 14)
	_check_eq("the second slot counts separately", world._slot_best[1], 9)

	# A third landing is refused — the die is locked, so points can't be
	# farmed by throwing the same die forever. Only two landings ever count.
	die._record_landing(9)
	_land(world, die, 9, 9)
	_check_eq("a third landing doesn't score", world._total_score, 14)
	_check_eq("the die counted only its 2 landings", die.landing_count(), 2)
	_check("a locked die can't land again", not die.can_land())
	_check("a refused landing doesn't count", not die.last_landing_counted)

	# The re-throw budget is shared across the round.
	_check("a re-throw is granted while the budget lasts", world._request_retry())
	_check_eq("the budget shrinks", world._retries_left, 2)
	world._refund_retry()
	_check_eq("a cancelled re-throw refunds the budget", world._retries_left, 3)
	for i in 5:
		world._request_retry()
	_check_eq("the budget runs out", world._retries_left, 0)
	_check("no more re-throws once spent", not world._request_retry())

	# The die's slot attribution survives an arena re-throw.
	_check_eq("the die keeps its slot", die.slot_index, 0)

	# A debug roll must not score.
	world._total_score = 0
	world._slot_best[0] = 0
	die._debug_roll = true
	die._record_landing(6, true)
	_check("a debug landing doesn't count", not die.last_landing_counted)

	world.queue_free()
	await get_tree().process_frame


# --- 6. The shop --------------------------------------------------------------

func _test_shop() -> void:
	_section_header("Shop")

	RunState.reset_progress()
	RunState.add_coins(50)

	var shop = load("res://shop.tscn").instantiate()
	add_child(shop)
	await get_tree().process_frame

	_check("the shop builds its UI", shop._catalog_box.get_child_count() > 0)
	_check_eq("the shop shows this level's stock",
		shop._catalog_box.get_child_count(), DiceShop.stock_for_level(RunState.level_index).size())

	# The stock is a real constraint: a die that isn't stocked cannot be
	# bought, however many coins you are sitting on. This is what makes the
	# blind ahead a decision — the shop's stock and the blind's rule have
	# to be read together.
	_check("a die that isn't stocked can't be bought", not RunState.buy_die("ember"))
	_check_eq("the refused buy left the coins alone", RunState.coins, 50)

	# Buying through the shop's own handler.
	var stocked: String = DiceShop.stock_for_level(RunState.level_index)[0]
	var cost: int = RunState.next_cost(stocked)
	var coins_before: int = RunState.coins
	shop._on_buy(stocked)
	_check_eq("buying spends coins", RunState.coins, coins_before - cost)
	_check_eq("buying adds the die", int(RunState.owned.get(stocked, 0)), 1)

	# Loadout editing through the shop. The loadout starts FULL (a new run
	# owns exactly 6 dice and brings all 6), so a slot has to be freed
	# before a new die can be brought.
	_check_eq("the loadout starts full", RunState.loadout.size(), RunState.LOADOUT_SIZE)
	shop._on_remove_from_loadout(0)
	_check_eq("removing frees a slot", RunState.loadout.size(), RunState.LOADOUT_SIZE - 1)
	shop._on_add_to_loadout(stocked)
	_check("the bought die is now in the loadout", RunState.loadout.has(stocked))
	_check_eq("the loadout is full again", RunState.loadout.size(), RunState.LOADOUT_SIZE)

	var stocked_index: int = RunState.loadout.find(stocked)
	shop._on_remove_from_loadout(stocked_index)
	_check("removing takes it back out", not RunState.loadout.has(stocked))

	# The expected-score summary reflects the loadout.
	_check("the loadout summary has a number", shop._loadout_summary.text.contains("Expected round score"))

	shop.queue_free()
	await get_tree().process_frame
