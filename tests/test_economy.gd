extends Node
## Headless test suite for Dice Roll.
##
## Run it with:
##   godot --headless res://tests/test_economy.tscn
##
## (or `godot --headless tests/test_economy.tscn` from the project root)
##
## It covers three layers:
##   1. The stat layer — expected values, distributions, best-of-N.
##   2. The run state — buying, loadouts, targets, save/load.
##   3. The real scenes — the arena's scoring and the shop's buying.
##
## Unlike the ad-hoc scripts used before, this lives in the repo so the
## numbers can be re-verified after any balance change.

const DiceStats = preload("res://dice_stats.gd")
const DiceShop = preload("res://dice_shop.gd")
const DiceVariants = preload("res://dice_variants.gd")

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

	# Brittle: +2 every roll but a 1 shatters → 0,4,5,6,7,8.
	_check_close("glass EV is 5.0", DiceStats.expected_value("glass"), 5.0)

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
	_check_eq("a new run starts on round 1", RunState.round_number, 1)
	_check_eq("a new run starts with 0 coins", RunState.coins, 0)
	_check_eq("a new run owns 6 classic dice", int(RunState.owned.get("classic", 0)), 6)
	_check_eq("a new run brings 6 dice", RunState.loadout.size(), 6)
	_check_eq("round 1 targets 20", RunState.current_target(), 20)
	_check_eq("round 2 targets 25", RunState.target_for_round(2), 25)

	# The target climbs but is capped, so late rounds stay clearable.
	_check_eq("the target is capped", RunState.target_for_round(99), RunState.TARGET_MAX)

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

	# Payout grows with the round number.
	_check_eq("round 1 pays score + 20", RunState.round_payout(20, 1), 40)
	_check_eq("round 3 pays score + 30", RunState.round_payout(20, 3), 50)

	# Retries.
	_check_eq("a round starts with 3 re-throws", RunState.retries_per_round(), 3)
	_check("refined hands needs coins", not RunState.buy_refined_hands())
	RunState.add_coins(RunState.REFINED_HANDS_COST)
	_check("refined hands can be bought", RunState.buy_refined_hands())
	_check_eq("refined hands adds a re-throw", RunState.retries_per_round(), 4)
	_check("refined hands is one-time", not RunState.buy_refined_hands())

	# Save / load round trip.
	RunState.add_coins(123)
	RunState.save_game()
	var coins_before: int = RunState.coins
	var round_before: int = RunState.round_number
	var owned_before: Dictionary = RunState.owned.duplicate()
	RunState.coins = 0
	RunState.round_number = 9
	RunState.owned = {}
	_check("the save file was written", FileAccess.file_exists(RunState.save_path))
	RunState._load_from_disk()
	_check_eq("coins survive a save/load", RunState.coins, coins_before)
	_check_eq("the round number survives", RunState.round_number, round_before)
	_check_eq("ownership survives", int(RunState.owned.get("bone", 0)), int(owned_before.get("bone", 0)))

	# A corrupt save must not brick the game.
	var file := FileAccess.open(RunState.save_path, FileAccess.WRITE)
	file.store_string("{not valid json at all")
	file.close()
	_check("a corrupt save is rejected", not RunState._load_from_disk())
	_check_eq("a corrupt save leaves the run intact", RunState.loadout.size(), RunState.LOADOUT_SIZE)

	# Restore a clean state for the scene tests.
	RunState.reset_progress()


# --- 3. The arena -------------------------------------------------------------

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
	world._on_die_rolled(5, [5], [], die)
	_check_eq("a landing scores", world._total_score, 5)
	_check_eq("the breakdown shows the slot", world._slot_best[0], 5)

	# A WORSE second landing must not reduce the score — a die keeps its best.
	die._record_landing(2)
	world._on_die_rolled(2, [2], [], die)
	_check_eq("a worse re-throw doesn't lower the score", world._total_score, 5)
	_check_eq("the die keeps its best landing", die.best_score, 5)

	# A BETTER second landing replaces it.
	die._record_landing(9)
	world._on_die_rolled(9, [9], [], die)
	_check_eq("a better re-throw raises the score", world._total_score, 9)

	# A third landing is refused — the die is locked, so points can't be
	# farmed by throwing the same die forever. Only two landings ever count.
	_check_eq("the die counted 2 of its 3 landings", die.landing_count(), 2)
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


# --- 4. The shop --------------------------------------------------------------

func _test_shop() -> void:
	_section_header("Shop")

	RunState.reset_progress()
	RunState.add_coins(500)

	var shop = load("res://shop.tscn").instantiate()
	add_child(shop)
	await get_tree().process_frame

	_check("the shop builds its UI", shop._catalog_box.get_child_count() > 0)
	_check_eq("the shop shows every die for sale",
		shop._catalog_box.get_child_count(), DiceShop.for_sale_ids().size())

	# Buying through the shop's own handler.
	var cost: int = RunState.next_cost("glass")
	var coins_before: int = RunState.coins
	shop._on_buy("glass")
	_check_eq("buying spends coins", RunState.coins, coins_before - cost)
	_check_eq("buying adds the die", int(RunState.owned.get("glass", 0)), 1)

	# Loadout editing through the shop. The loadout starts FULL (a new run
	# owns exactly 6 dice and brings all 6), so a slot has to be freed
	# before a new die can be brought.
	_check_eq("the loadout starts full", RunState.loadout.size(), RunState.LOADOUT_SIZE)
	shop._on_remove_from_loadout(0)
	_check_eq("removing frees a slot", RunState.loadout.size(), RunState.LOADOUT_SIZE - 1)
	shop._on_add_to_loadout("glass")
	_check("the glass die is now in the loadout", RunState.loadout.has("glass"))
	_check_eq("the loadout is full again", RunState.loadout.size(), RunState.LOADOUT_SIZE)

	var glass_index: int = RunState.loadout.find("glass")
	shop._on_remove_from_loadout(glass_index)
	_check("removing takes it back out", not RunState.loadout.has("glass"))

	# The expected-score summary reflects the loadout.
	_check("the loadout summary has a number", shop._loadout_summary.text.contains("Expected round score"))

	shop.queue_free()
	await get_tree().process_frame
