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
const DiceHands = preload("res://dice_hands.gd")
const Levels = preload("res://levels.gd")
const RunStateScript = preload("res://run_state.gd")

## Rounds simulated when judging whether a purchase is worth it. Small,
## because this runs a lot of times.
const SIMS_BUY := 220
## Rounds simulated when measuring a blind for the report.
const SIMS_FINAL := 12000
## The clear rate we aim a target at.
const GOAL_CLEAR := 0.65
## Fixed seed, so every comparison is PAIRED (same dice thrown on both
## sides of a comparison) and two runs of this tool agree.
const PAIR_SEED := 20261221
## How many dice the player may bring.
const SLOTS := 6
## Rounds simulated when measuring a blind WITH HANDS. Lower than
## SIMS_FINAL because the hand-aware round does far more work per round:
## every re-throw is a lookahead over every die and every face.
const SIMS_HAND := 3000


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


# --- Hands -------------------------------------------------------------------
#
# The score is no longer a sum of landings: it is the sum of the dice's BEST
# landings TIMES the multiplier of the best hand the table ever made. So the
# simulator has to model hands, or the blind targets it suggests would be
# meaningless.
#
# The hand is made of the dice's CURRENT faces. A die keeps its best landing
# for scoring, but a re-throw changes the face it SHOWS — so a re-throw can
# break a hand. The multiplier does NOT drop when it does: the round keeps
# the best hand it ever made (the same ratchet the game has), so a re-throw
# can never cost points.

## The landing outcomes of every die in a loadout, with the blind applied.
##
## Each outcome keeps the FACE the die shows when the landing ends, because
## the face is what the hand is made of. A landing of 22 from an exploding
## die shows a 4, and it is the 4 that sits in the straight.
func _hand_distributions(
	loadout: Array, owned_total: int, blind_rules: Dictionary
) -> Array:
	var out: Array = []
	for variant_id in loadout:
		var ctx := _context(loadout, variant_id, owned_total, blind_rules)
		var rows: Array = []
		for outcome in DiceStats.landing_outcomes(variant_id, ctx):
			var total := int(outcome["total"])
			var score := DiceStats.apply_blind(
				total, blind_rules, DiceStats.get_rules(variant_id)
			)
			rows.append({
				"score": score,
				"face": int(outcome["face"]),
				"prob": float(outcome["prob"]),
			})
		rows.sort_custom(func(a, b): return float(a["prob"]) > float(b["prob"]))
		var cumulative := 0.0
		var items: Array = []
		for row in rows:
			cumulative += float(row["prob"])
			items.append({
				"c": cumulative,
				"score": int(row["score"]),
				"face": int(row["face"]),
				"prob": float(row["prob"]),
			})
		out.append({"items": items})
	return out


## Draw one landing outcome.
func _sample_outcome(rng: RandomNumberGenerator, items: Array) -> Dictionary:
	var r := rng.randf()
	for item in items:
		if r <= float(item["c"]):
			return item
	return items[items.size() - 1]


## A cache of hand multipliers, keyed by the sorted faces.
##
## The simulator asks the same question thousands of times ("what is this
## table of faces worth?") and the answer only depends on the faces, so it
## is worth remembering.
var _hand_cache: Dictionary = {}


## The multiplier and tier of a table of faces.
func _hand_info(faces: Array) -> Dictionary:
	if faces.is_empty():
		return {"mult": 1, "tier": 0}
	var sorted: Array = faces.duplicate()
	sorted.sort()
	var key := ""
	for face in sorted:
		key += str(int(face)) + ","
	if _hand_cache.has(key):
		return _hand_cache[key]
	var hand := DiceHands.detect(sorted)
	var info := {"mult": DiceHands.mult(hand), "tier": DiceHands.tier(hand)}
	_hand_cache[key] = info
	return info


## Play one round with hands, and report the score and the best hand made.
##
## The re-throw policy is the same shape as the game's: the budget is SHARED
## and each re-throw goes to one die, which keeps its best landing. The
## difference is the CHOICE of which die — with hands in play, the best
## re-throw is the one that most improves the score, so the policy looks
## ahead over every candidate die and every face that die can show.
##
## One-step lookahead is enough here: a re-throw can only raise a die's best
## landing and can only raise the round's best hand (the multiplier ratchets
## and never falls), so the score never goes down and there is no need to
## look further than one re-throw.
func _play_round_hand(
	dists: Array,
	blind_rules: Dictionary,
	retries: int,
	rng: RandomNumberGenerator,
	hand_bonus: int
) -> Dictionary:
	var n := dists.size()
	var best: Array[int] = []
	var faces: Array[int] = []
	for i in n:
		var outcome := _sample_outcome(rng, dists[i]["items"])
		best.append(int(outcome["score"]))
		faces.append(int(outcome["face"]))

	var sum_best := 0
	for value in best:
		sum_best += value

	var info := _hand_info(faces)
	var best_tier := int(info["tier"])
	var best_mult := int(info["mult"])

	var retried: Array[bool] = []
	for _i in n:
		retried.append(false)

	for _r in retries:
		var chosen := -1
		var chosen_ev := -1.0
		for i in n:
			if retried[i]:
				continue
			var ev := 0.0
			for outcome in dists[i]["items"]:
				var new_best: int = maxi(best[i], int(outcome["score"]))
				var new_sum := sum_best - best[i] + new_best
				var new_faces := faces.duplicate()
				new_faces[i] = int(outcome["face"])
				var new_info := _hand_info(new_faces)
				var use_mult := best_mult
				if int(new_info["tier"]) > best_tier:
					use_mult = int(new_info["mult"])
				ev += float(outcome["prob"]) * float(new_sum * (use_mult + hand_bonus))
			if ev > chosen_ev:
				chosen_ev = ev
				chosen = i
		if chosen < 0:
			break

		# Actually re-throw the die the policy chose.
		retried[chosen] = true
		var rolled := _sample_outcome(rng, dists[chosen]["items"])
		best[chosen] = maxi(best[chosen], int(rolled["score"]))
		faces[chosen] = int(rolled["face"])
		sum_best = 0
		for value in best:
			sum_best += value
		var after := _hand_info(faces)
		if int(after["tier"]) > best_tier:
			best_tier = int(after["tier"])
			best_mult = int(after["mult"])

	var final := _hand_info(faces)
	if int(final["tier"]) > best_tier:
		best_tier = int(final["tier"])
		best_mult = int(final["mult"])

	return {
		"score": sum_best * (best_mult + hand_bonus),
		"tier": best_tier,
		"hand": DiceHands.hand_for_tier(best_tier),
	}


## Play a loadout out many times WITH HANDS, and return the scores.
func _hand_scores(
	loadout: Array,
	owned_total: int,
	blind_rules: Dictionary,
	retries: int,
	sims: int,
	seed_value: int = PAIR_SEED
) -> Array:
	var dists := _hand_distributions(loadout, owned_total, blind_rules)
	var hand_bonus := int(blind_rules.get("hand_mult_bonus", 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array = []
	for _i in sims:
		out.append(_play_round_hand(dists, blind_rules, retries, rng, hand_bonus))
	return out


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
		for blind_index in range(Levels.blind_count(level_index)):
			var blind := Levels.get_blind(level_index, blind_index)
			var rules: Dictionary = blind.get("rules", {})
			var retries := maxi(
				0, RunStateScript.BASE_RETRIES + int(rules.get("retries_delta", 0))
			)
			var target := int(blind.get("target", 0))

			# --- the shop: buy what helps under THIS blind ---
			#
			# The shop is a WINDOW onto the level's stock: a shelf of a few
			# dice, and a reroll turns to a different window. So the dice
			# the reference player can buy are the ones on the shelf, and
			# hunting for a particular die means paying for rerolls.
			#
			# The windows it considers, and what each one costs to reach.
			var windows: Array = []
			var window_spend := 0
			for roll in range(0, 4):
				if roll > 0:
					window_spend += DiceShop.reroll_price(roll)
				windows.append({
					"roll": roll,
					"spend": window_spend,
					"dice": DiceShop.offered_stock(level_index, blind_index, roll),
				})

			var bought: Array = []
			var shelf_roll := 0
			var shelf_spent := 0
			for _buy_step in range(4):
				var owned_total := 0
				for id in owned.keys():
					owned_total += int(owned[id])
				var before := _expected(
					_best_loadout(owned, loadout, owned_total, rules, retries, SIMS_BUY),
					owned_total, rules, retries, SIMS_BUY
				)

				# Which window does each die cost least to reach? A die on
				# several shelves is bought from the first one that shows
				# it — and once the player has rerolled forward they cannot
				# go back, so only windows at or past the current one count.
				var cheapest: Dictionary = {}
				for window in windows:
					var roll := int(window["roll"])
					if roll < shelf_roll:
						continue
					for variant_id in window["dice"]:
						var spend := int(window["spend"])
						if not cheapest.has(variant_id) or spend < int(cheapest[variant_id][1]):
							cheapest[variant_id] = [roll, spend]

				var choice: Array = []
				for variant_id in cheapest.keys():
					var roll := int(cheapest[variant_id][0])
					var spend := int(cheapest[variant_id][1])
					var die_cost := DiceShop.copy_cost(
						variant_id, int(owned.get(variant_id, 0))
					)
					var cost := die_cost + (spend - shelf_spent)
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
						choice = [ratio, variant_id, cost, trial_loadout, roll, spend]
				if choice.is_empty():
					break
				coins -= int(choice[2])
				owned[choice[1]] = int(owned.get(choice[1], 0)) + 1
				loadout = choice[3]
				shelf_roll = int(choice[4])
				shelf_spent = int(choice[5])
				bought.append("%s(%d)" % [choice[1], choice[2]])

			var owned_total := 0
			for id in owned.keys():
				owned_total += int(owned[id])

			# --- play ---
			var rounds := _hand_scores(loadout, owned_total, rules, retries, SIMS_HAND)
			var scores: Array = []
			var tier_counts: Dictionary = {}
			var required_tier := int(rules.get("require_hand_tier", -1))
			for round_result in rounds:
				scores.append(int(round_result["score"]))
				var tier := int(round_result["tier"])
				tier_counts[tier] = int(tier_counts.get(tier, 0)) + 1
			scores.sort()
			var total := 0.0
			for s in scores:
				total += float(s)
			var mean := total / float(scores.size())
			var cleared := 0
			var both := 0
			for i in rounds.size():
				var score := int(rounds[i]["score"])
				var tier := int(rounds[i]["tier"])
				if score >= target:
					cleared += 1
				if score >= target and (required_tier < 0 or tier >= required_tier):
					both += 1
			var clear_rate := float(cleared) / float(scores.size())
			# A blind that demands a hand only pays out when the hand was
			# made, so the rate that matters is the rate of clearing the
			# blind, not the rate of beating the number.
			var blind_clear_rate := clear_rate
			if required_tier >= 0:
				blind_clear_rate = float(both) / float(rounds.size())
			var suggested := int(round(_percentile(scores, 1.0 - GOAL_CLEAR)))
			# The ramp: a level's three blinds should get steadily harder.
			# The Small Blind is the warm-up (a 85% clear rate), the Big
			# Blind takes some of that away (70%), and the Boss Blind is
			# where the run can end (55%).
			#
			# A HIGHER percentile is a HARDER target: the p15 of the score
			# distribution is beaten 85% of the time, the p45 only 55% of
			# the time. So the ramp climbs with the blind's index.
			var ramp_p := 0.15 + 0.15 * float(blind_index)
			var ramp_target := int(round(_percentile(scores, ramp_p)))
			# How often the ramp target would actually be cleared. This is
			# the number the ramp is aiming at: about 85% for the Small
			# Blind, 70% for the Big Blind, 55% for the Boss Blind.
			var ramp_clear := 0
			for i in rounds.size():
				if int(rounds[i]["score"]) >= ramp_target \
						and (required_tier < 0 or int(rounds[i]["tier"]) >= required_tier):
					ramp_clear += 1
			var ramp_rate := 100.0 * float(ramp_clear) / float(rounds.size())

			print("%-16s %-30s %5d %8.1f %6.0f%% %8d %8d %5.0f%%  %s" % [
				str(blind.get("name", "")),
				(",".join(bought) if not bought.is_empty() else "-"),
				target, mean, 100.0 * blind_clear_rate, suggested, ramp_target,
				ramp_rate, "+".join(loadout),
			])

			# The hands the table actually made, so a blind whose target is
			# hard can be judged against the hands that are reachable.
			var hand_parts: Array = []
			for tier in tier_counts.keys():
				hand_parts.append("%s %.0f%%" % [
					DiceHands.display_name(DiceHands.hand_for_tier(int(tier))),
					100.0 * float(tier_counts[tier]) / float(rounds.size()),
				])
			print("%-16s   hands: %s" % ["", ", ".join(hand_parts)])

			if blind_clear_rate < 0.33:
				problems.append("%s / %s clears only %.0f%% at target %d" % [
					Levels.level_name(level_index),
					str(blind.get("name", "")),
					100.0 * blind_clear_rate, target,
				])

			# Pay out and move on. The blind's flat reward plus a tenth of the
			# score — the same formula the game pays out with.
			coins += Levels.blind_payout(int(round(mean)), level_index, blind_index)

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
