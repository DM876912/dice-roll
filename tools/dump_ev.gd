extends SceneTree
## Dumps the stat layer's numbers to JSON so balance analysis can be done
## without reimplementing the rules in another language.
##
##   godot --headless --script res://tools/dump_ev.gd
##
## Writes to the path in OUTPUT_PATH (absolute). The point is that the
## spreadsheet is generated from the GAME's own scoring code — if a stat
## changes, re-run this and the numbers follow. The same goes for the blind
## table: the levels and their rules are dumped straight out of levels.gd,
## so the simulator cannot drift from the game.
##
## Note: this runs in --script mode, which does NOT register autoloads.
## It only needs the plain script classes, which preload fine.

const DiceStats = preload("res://dice_stats.gd")
const DiceShop = preload("res://dice_shop.gd")
const DiceVariants = preload("res://dice_variants.gd")
const RunStateScript = preload("res://run_state.gd")
const Levels = preload("res://levels.gd")

const OUTPUT_PATH := "/home/daniel/.openclaw/workspace/dice-roll-balance/ev_data.json"


func _initialize() -> void:
	var out := {
		"variants": [],
		"prices": {},
		"levels": [],
		"economy": {
			"blind_bonus_base": Levels.BLIND_BONUS_BASE,
			"blind_bonus_step": Levels.BLIND_BONUS_STEP,
			"base_retries": RunStateScript.BASE_RETRIES,
			"loadout_size": RunStateScript.LOADOUT_SIZE,
			"max_landings": DiceStats.MAX_LANDINGS,
			"copy_step": DiceShop.COPY_STEP,
			"refined_hands_cost": RunStateScript.REFINED_HANDS_COST,
			"starting_coins": RunStateScript.STARTING_COINS,
		},
	}

	for variant_id in DiceVariants.VARIANT_IDS:
		var faces: Array = []
		for face in range(1, 7):
			faces.append(int(DiceStats.evaluate(variant_id, face)["score"]))
		var dist: Dictionary = DiceStats.landing_distribution(variant_id)
		var dist_list: Array = []
		for score in dist.keys():
			dist_list.append([float(score), float(dist[score])])
		dist_list.sort_custom(func(a, b): return a[0] < b[0])

		out["variants"].append({
			"id": variant_id,
			"name": DiceVariants.get_display_name(variant_id),
			"stat_name": DiceStats.get_stat_name(variant_id),
			"stat_text": DiceStats.get_stat_text(variant_id),
			"faces": faces,
			"ev1": DiceStats.expected_value(variant_id),
			"ev2": DiceStats.best_of_expected_value(variant_id, 2),
			"ev3": DiceStats.best_of_expected_value(variant_id, 3),
			"distribution": dist_list,
		})
		out["prices"][variant_id] = int(DiceShop.BASE_PRICES.get(variant_id, 0))

	# The blind table, straight out of the game. The simulator reads these
	# rules, so a change to levels.gd shows up in the analysis without
	# anyone editing two places.
	for level in range(Levels.level_count()):
		var blinds: Array = []
		for blind in range(Levels.blind_count(level)):
			var b := Levels.get_blind(level, blind)
			blinds.append({
				"name": str(b.get("name", "")),
				"target": int(b.get("target", 0)),
				"rules": b.get("rules", {}),
				"blurb": str(b.get("blurb", "")),
			})
		out["levels"].append({
			"name": Levels.level_name(level),
			"stock": DiceShop.LEVEL_STOCK.get(level, []),
			"blinds": blinds,
		})

	var file := FileAccess.open(OUTPUT_PATH, FileAccess.WRITE)
	if file == null:
		push_error("could not open %s for writing" % OUTPUT_PATH)
		quit(1)
		return
	file.store_string(JSON.stringify(out, "  "))
	file.close()
	print("wrote %s" % OUTPUT_PATH)
	quit(0)
