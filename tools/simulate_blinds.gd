extends SceneTree
## Simulates a run through the levels and blinds, using the GAME's own
## scoring code.
##
##   godot --headless --script res://tools/simulate_blinds.gd
##
## WHY THIS IS IN GDSCRIPT
##
## The old balance tool (dice-roll-balance/analyze_blinds.py) worked from a
## per-face table dumped out of the stat layer. That is fine for dice whose
## worth depends only on their own face — but a Harmony die is worth more
## the more of them you bring, and a Solo die is worth more the fewer, so
## the same die is worth different amounts in different loadouts. A table
## cannot express that, and re-implementing the rules in another language
## would guarantee the analysis drifts from the game.
##
## So the simulation runs the real rules, against a real loadout, in the
## real engine. If a rule changes, this changes with it.
##
## It reports, for every blind: the loadout a reference player settles on,
## the expected score, the chance of clearing the blind's current target,
## and the target that would put that chance near GOAL_CLEAR.

const DiceStats = preload("res://dice_stats.gd")
const DiceShop = preload("res://dice_shop.gd")
const DiceVariants = preload("res://dice_variants.gd")
const Levels = preload("res://levels.gd")
const RunStateScript = preload("res://run_state.gd")

## Rounds simulated when judging whether a purchase is worth it. Small,
## because this runs a lot of times.
const SIMS_BUY := 500
## Rounds simulated when measuring a blind for the report.
const SIMS_FINAL := 12000
## The clear rate we aim a target at.
const GOAL_CLEAR := 0.65
## Fixed seed, so every comparison is PAIRED (same dice thrown on both
## sides of a comparison) and two runs of this tool agree.
const PAIR_SEED := 20261221
## How many dice the player may bring.
const SLOTS := 6


## The context a die scores itself with, for a given loadout.
func _context(
	loadout: Array, variant_id: String, owned_total: int, blind_rules: Dictionary
) -> Dictionary:
	var counts: Dictionary = {}
	for id in loadout:
		counts[id] = int(counts.get(id, 0)) + 1
	return {
		"loadout": loadout,
		"loadout_counts": counts,
		"variant_id": variant_id,
		"owned_total": owned_total,
		"blind_rules": blind_rules,
	}


## The landing distribution of every die in a loadout, computed under the
## context that loadout creates. Two dice of the same kind in the same
## loadout get the same distribution, so it is worth caching per kind.
func _distributions(loadout: Array, owned_total: int, blind_rules: Dictionary) -> Array:
	var cache: Dictionary = {}
	var out: Array = []
	for variant_id in loadout:
		if not cache.has(variant_id):
			var ctx := _context(loadout, variant_id, owned_total, blind_rules)
			var dist := DiceStats.landing_distribution(variant_id, ctx)
			var items: Array = []
			var total := 0.0
			for score in dist.keys():
				total += float(dist[score])
				items.append([total, float(score)])
			items.sort_custom(func(a, b): return a[0] < b[0])
			cache[variant_id] = items
		out.append({
			"items": cache[variant_id],
			"rules": DiceStats.get_rules(variant_id),
		})
	return out


## Draw one landing (a whole explosion chain resolves to its final score).
func _sample(rng: RandomNumberGenerator, items: Array) -> float:
	var r := rng.randf()
	for item in items:
		if r <= item[0]:
			return item[1]
	return items[items.size() - 1][1]


## Play one round.
##
## The retry policy matches the game: the round has a SHARED budget of
## re-throws, and each goes to the die with the lowest CURRENT landing that
## has not been re-thrown yet. A die keeps its best landing, so the value
## of a retry strictly decreases as the landing improves.
##
## The blind is applied before the policy looks at anything — the player
## compares what they can see, which is the blinded value.
func _play_round(dists: Array, blind_rules: Dictionary, retries: int, rng: RandomNumberGenerator) -> float:
	var raw: Array = []
	var values: Array = []
	for d in dists:
		var s := _sample(rng, d["items"])
		raw.append(s)
		values.append(DiceStats.apply_blind(s, blind_rules, d["rules"]))

	var retried: Array = []
	for _i in values.size():
		retried.append(false)

	for _r in retries:
		var best := -1
		var best_value := INF
		for i in values.size():
			if retried[i]:
				continue
			if values[i] < best_value:
				best_value = values[i]
				best = i
		if best < 0:
			break
		retried[best] = true
		var candidate := DiceStats.apply_blind(
			_sample(rng, dists[best]["items"]), blind_rules, dists[best]["rules"]
		)
		if candidate > values[best]:
			values[best] = candidate

	var total := 0.0
	for v in values:
		total += float(v)
	return total


## Expected score of a loadout under a blind.
func _expected(
	loadout: Array,
	owned_total: int,
	blind_rules: Dictionary,
	retries: int,
	sims: int,
	seed_value: int = PAIR_SEED
) -> float:
	if loadout.is_empty():
		return 0.0
	var dists := _distributions(loadout, owned_total, blind_rules)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var total := 0.0
	for _i in sims:
		total += _play_round(dists, blind_rules, retries, rng)
	return total / float(sims)


## Play a loadout out many times and return the scores.
func _scores(
	loadout: Array,
	owned_total: int,
	blind_rules: Dictionary,
	retries: int,
	sims: int,
	seed_value: int = PAIR_SEED
) -> Array:
	var dists := _distributions(loadout, owned_total, blind_rules)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array = []
	for _i in sims:
		out.append(_play_round(dists, blind_rules, retries, rng))
	return out


## The best loadout you can build from what you own.
##
## A greedy hill-climb: start from a loadout, try swapping each die for
## another you own, keep the swap if it helps, repeat. Good enough for a
## reference player, and cheap.
func _best_loadout(
	owned: Dictionary,
	seed_loadout: Array,
	owned_total: int,
	blind_rules: Dictionary,
	retries: int,
	sims: int
) -> Array:
	var current: Array = seed_loadout.duplicate()
	var best := _expected(current, owned_total, blind_rules, retries, sims)
	for _pass in range(3):
		var improved := false
		for slot in current.size():
			for variant_id in owned.keys():
				if int(owned[variant_id]) <= 0:
					continue
				var used := 0
				for id in current:
					if id == variant_id:
						used += 1
				if used >= int(owned[variant_id]):
					continue
				var trial: Array = current.duplicate()
				trial[slot] = variant_id
				var value := _expected(trial, owned_total, blind_rules, retries, sims)
				if value > best + 0.01:
					best = value
					current = trial
					improved = true
		if not improved:
			break
	return current


## Run the whole simulation and print the report.
func _initialize() -> void:
	var coins := 0
	var owned: Dictionary = {"classic": SLOTS}
	var loadout: Array = []
	for _i in SLOTS:
		loadout.append("classic")

	print("=== Blind path (simulated in the game's own scoring code) ===")
	print("%-16s %-30s %5s %8s %7s %8s  %s" % [
		"BLIND", "BOUGHT", "TGT", "EXPECT", "P(CLR)", "SUGGEST", "LOADOUT"
	])

	var problems: Array = []

	for level_index in range(Levels.level_count()):
		var stock := DiceShop.stock_for_level(level_index)
		for blind_index in range(Levels.blind_count(level_index)):
			var blind := Levels.get_blind(level_index, blind_index)
			var rules: Dictionary = blind.get("rules", {})
			var retries := maxi(
				0, RunStateScript.BASE_RETRIES + int(rules.get("retries_delta", 0))
			)
			var target := int(blind.get("target", 0))

			# --- the shop: buy what helps under THIS blind ---
			var bought: Array = []
			for _buy_step in range(4):
				var owned_total := 0
				for id in owned.keys():
					owned_total += int(owned[id])
				var before := _expected(
					_best_loadout(owned, loadout, owned_total, rules, retries, SIMS_BUY),
					owned_total, rules, retries, SIMS_BUY
				)
				var choice: Array = []
				for variant_id in stock:
					var cost := DiceShop.copy_cost(variant_id, int(owned.get(variant_id, 0)))
					if cost > coins:
						continue
					var trial_owned: Dictionary = owned.duplicate()
					trial_owned[variant_id] = int(trial_owned.get(variant_id, 0)) + 1
					var trial_total := owned_total + 1
					var trial_loadout := _best_loadout(
						trial_owned, loadout, trial_total, rules, retries, SIMS_BUY
					)
					var after := _expected(
						trial_loadout, trial_total, rules, retries, SIMS_BUY
					)
					var gain := after - before
					if gain <= 0.01:
						continue
					var ratio := gain / float(cost)
					if choice.is_empty() or ratio > choice[0]:
						choice = [ratio, variant_id, cost, trial_loadout]
				if choice.is_empty():
					break
				coins -= int(choice[2])
				owned[choice[1]] = int(owned.get(choice[1], 0)) + 1
				loadout = choice[3]
				bought.append("%s(%d)" % [choice[1], choice[2]])

			var owned_total := 0
			for id in owned.keys():
				owned_total += int(owned[id])

			# --- play ---
			var scores := _scores(loadout, owned_total, rules, retries, SIMS_FINAL)
			scores.sort()
			var total := 0.0
			for s in scores:
				total += float(s)
			var mean := total / float(scores.size())
			var cleared := 0
			for s in scores:
				if s >= target:
					cleared += 1
			var clear_rate := float(cleared) / float(scores.size())
			var suggested := int(round(_percentile(scores, 1.0 - GOAL_CLEAR)))

			print("%-16s %-30s %5d %8.1f %6.0f%% %8d  %s" % [
				str(blind.get("name", "")),
				(",".join(bought) if not bought.is_empty() else "-"),
				target, mean, 100.0 * clear_rate, suggested,
				"+".join(loadout),
			])

			if clear_rate < 0.33:
				problems.append("%s / %s clears only %.0f%% at target %d" % [
					Levels.level_name(level_index),
					str(blind.get("name", "")),
					100.0 * clear_rate, target,
				])

			# Pay out and move on.
			var bonus := Levels.BLIND_BONUS_BASE + Levels.BLIND_BONUS_STEP * maxi(0, level_index)
			var mult := float(rules.get("payout_mult", 1.0))
			coins += int(round((mean + bonus) * mult))

	print("")
	print("=== Reachability ===")
	if problems.is_empty():
		print("  every blind clears at least a third of the time")
	else:
		for p in problems:
			print("  UNREACHABLE  %s" % p)

	print("")
	print("=== Targets ===")
	print("  (re-run with the suggested values to fit the curve)")
	quit(0)


func _percentile(sorted_values: Array, p: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	var idx := clampi(
		int(round(p * float(sorted_values.size() - 1))), 0, sorted_values.size() - 1
	)
	return float(sorted_values[idx])
