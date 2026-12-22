extends Node
## Persistent player progression — coins, which dice you own, what you bring
## into the arena, and how far you've got.
##
## Registered as an autoload ("RunState") so the main menu, the arena and the
## shop all read and write the same state. Saved to user:// so a run survives
## closing the game.
##
## Progress is a run of LEVELS, each made of three BLINDS (Small, Big, Boss).
## The blind you're on decides the target, the rules that change what a die
## is worth, and how much the blind pays. See levels.gd.

const DiceShop = preload("res://dice_shop.gd")
const DiceStats = preload("res://dice_stats.gd")
const Levels = preload("res://levels.gd")

## Where the save file lives. user:// is per-user, per-platform — on Linux
## that's ~/.local/share/godot/app_userdata/DiceRoll/. Kept as a var (not a
## const) so tests can point it at a scratch file.
var save_path: String = "user://dice_roll_save.json"

## How many dice you may bring into the arena. Also how many you start with.
const LOADOUT_SIZE := 6

## Coins you start a fresh run with.
##
## Zero, like Balatro: the run starts with nothing, and the first blind's
## reward is the first money you ever see. Every price in the shop is set
## against that — a blind pays $3-$5 plus a tenth of your score, so the
## first purchase is always one blind away.
const STARTING_COINS := 0

## Price of the one-off upgrade that grants every die an extra landing.
##
## Balatro prices its permanent power-ups in the same range as a good
## joker ($8-$12), because that is what a blind or two of saving buys.
const REFINED_HANDS_COST := 12

## How many re-throws a die gets per round, on top of the throw it made
## from the inventory strip. Shared across all six dice — so the player has
## to choose WHICH dice deserve a second chance. That choice is the round's
## one real decision; everything else is luck.
##
## A blind can change this (see levels.gd — "retries_delta"), which is how a
## blind can punish a loadout that leans on luck.
const BASE_RETRIES := 3

## Fired whenever coins, the loadout or the progress change, so open
## screens can redraw without polling.
signal changed

var coins: int = STARTING_COINS
## Which level of the run you're on, 0-based.
var level_index: int = 0
## Which blind within the level, 0 = Small, 1 = Big, 2 = Boss.
var blind_index: int = 0
## variant_id -> how many of that die you own.
var owned: Dictionary = {}
## The dice you bring into the arena, in slot order.
var loadout: Array[String] = []
## Extra re-throws every die gets to share (0 = off).
var extra_retries: int = 0
## True once the last blind of the last level has been cleared.
var run_complete: bool = false

## How many landings each die gets: the throw out of the strip, plus one
## re-throw of the die once it's sitting in the arena.
func landings_per_die() -> int:
	return DiceStats.MAX_LANDINGS


## How many re-throws the player gets this round, shared across all dice.
## The blind can take re-throws away — that is one of the ways a blind
## squeezes a risky loadout.
func retries_per_round() -> int:
	var delta := int(current_blind_rules().get("retries_delta", 0))
	return maxi(0, BASE_RETRIES + extra_retries + delta)

# --- Last round's result -----------------------------------------------------
# The arena writes these when the round ends; the shop reads them back to
# show the "round complete" banner. Kept in memory only — they're a report
# on the round that just ended, not progress worth saving.

var last_round_score: int = 0
var last_round_target: int = 0
var last_round_cleared: bool = false
var last_round_payout: int = 0
var last_blind_name: String = ""
var last_level_name: String = ""


func _ready() -> void:
	if not _load_from_disk():
		_start_new_game(false)


# --- New game / reset --------------------------------------------------------

func _start_new_game(save: bool = true) -> void:
	coins = STARTING_COINS
	level_index = 0
	blind_index = 0
	extra_retries = 0
	run_complete = false
	owned = {"classic": LOADOUT_SIZE}
	loadout = []
	for i in LOADOUT_SIZE:
		loadout.append("classic")
	if save:
		save_game()
	changed.emit()


## Wipe the save and start over from scratch. Used by the shop's
## "reset progress" button and by the test suite.
func reset_progress() -> void:
	_start_new_game(true)


# --- Levels and blinds -------------------------------------------------------

## The blind you're on, as a dictionary.
func current_blind() -> Dictionary:
	return Levels.get_blind(level_index, blind_index)


## The rules that change what a die is worth this round.
func current_blind_rules() -> Dictionary:
	return Levels.get_rules(level_index, blind_index)


## The name of the level you're on.
func current_level_name() -> String:
	return Levels.level_name(level_index)


## The name of the blind you're on.
func current_blind_name() -> String:
	var blind := current_blind()
	if blind.is_empty():
		return "—"
	return str(blind.get("name", "—"))


## One line describing what the blind does to your score.
func current_blind_summary() -> String:
	return Levels.rules_summary(level_index, blind_index)


## Score needed to clear the blind you're on.
func current_target() -> int:
	var blind := current_blind()
	if blind.is_empty():
		return 0
	return int(blind.get("target", 0))


## Which blind of the run this is, counting from 1 — for the "Blind 3 / 12"
## progress line.
func blind_number() -> int:
	var n := 0
	for level in range(level_index):
		n += Levels.blind_count(level)
	return n + blind_index + 1


## How many blinds there are in the whole run.
func total_blinds() -> int:
	var n := 0
	for level in range(Levels.level_count()):
		n += Levels.blind_count(level)
	return n


## Move on to the next blind. Called when a blind is cleared. Clearing the
## last blind of a level moves you to the next level; clearing the last blind
## of the last level finishes the run.
func advance_blind() -> void:
	if blind_index + 1 < Levels.blind_count(level_index):
		blind_index += 1
	else:
		if level_index + 1 < Levels.level_count():
			level_index += 1
			blind_index = 0
		else:
			# Last blind of the last level — the run is done. Stay where we
			# are so the shop can say which blind you finished on.
			run_complete = true
	changed.emit()


## Coins awarded for clearing the blind you just cleared: the score itself
## plus a flat bonus that grows the deeper you are, multiplied by the
## blind's own payout multiplier.
func blind_payout(score: int) -> int:
	return Levels.blind_payout(score, level_index, blind_index)


# --- Money -------------------------------------------------------------------

func add_coins(amount: int) -> void:
	coins = maxi(0, coins + amount)
	changed.emit()


func can_afford(variant_id: String) -> bool:
	return coins >= next_cost(variant_id)


## Buy another copy of a die. Returns false if it's not for sale or you
## can't afford it — never silently charges the wrong amount.
func buy_die(variant_id: String) -> bool:
	# Both checks, and both matter. The die has to be in this level's stock
	# (the shop's stock changes as the run deepens), and it has to have a
	# price — a die with no price would be free.
	if not DiceShop.is_for_sale(variant_id):
		return false
	if not DiceShop.is_in_stock(variant_id, level_index):
		return false
	var cost := next_cost(variant_id)
	if coins < cost:
		return false
	coins -= cost
	owned[variant_id] = int(owned.get(variant_id, 0)) + 1
	changed.emit()
	return true


## The price of the next copy of a die, for display.
func next_cost(variant_id: String) -> int:
	return DiceShop.copy_cost(variant_id, int(owned.get(variant_id, 0)))


## Whether the one-off extra-retry upgrade is still available.
func can_buy_refined_hands() -> bool:
	return extra_retries == 0 and coins >= REFINED_HANDS_COST


## Buy the one-off extra-retry upgrade. Every round then gets one more
## re-throw to spend on whichever die needs it.
func buy_refined_hands() -> bool:
	if not can_buy_refined_hands():
		return false
	coins -= REFINED_HANDS_COST
	extra_retries = 1
	changed.emit()
	return true


# --- Loadout -----------------------------------------------------------------

## How many of a die you own but are not currently bringing.
func spare_count(variant_id: String) -> int:
	return int(owned.get(variant_id, 0)) - loadout.count(variant_id)


## The context a die needs to score itself.
##
## Some dice are worth different amounts depending on what you brought with
## them — a Harmony die pays more the more of them you bring, a Solo die
## pays more the fewer. So a die has to be able to see the loadout, the
## counts, how many dice you own in total, and what the blind's rules are.
##
## `variant_id` is the die asking: it cannot see which kind it is otherwise.
func round_context(variant_id: String) -> Dictionary:
	var counts: Dictionary = {}
	for id in loadout:
		counts[id] = int(counts.get(id, 0)) + 1
	var owned_total := 0
	for id in owned.keys():
		owned_total += int(owned[id])
	return {
		"loadout": loadout,
		"loadout_counts": counts,
		"variant_id": variant_id,
		"owned_total": owned_total,
		"blind_rules": current_blind_rules(),
	}


## Bring one more of a die into the arena. Fails if the loadout is full or
## you don't own a spare.
func add_to_loadout(variant_id: String) -> bool:
	if loadout.size() >= LOADOUT_SIZE:
		return false
	if spare_count(variant_id) <= 0:
		return false
	loadout.append(variant_id)
	changed.emit()
	return true


## Take a die back out of the arena, returning it to your collection.
func remove_from_loadout(index: int) -> bool:
	if index < 0 or index >= loadout.size():
		return false
	loadout.remove_at(index)
	changed.emit()
	return true


## Expected score of the dice you're bringing, ignoring re-throws. Uses the
## stat layer's expected value, so explosions are accounted for.
func loadout_expected_value() -> float:
	var total := 0.0
	for variant_id in loadout:
		# The context matters: a Harmony die is worth more BECAUSE of the
		# rest of the loadout, so the expected value has to see the loadout
		# or it under-reports every build die.
		total += DiceStats.expected_value(variant_id, round_context(variant_id))
	return total


# --- Save / load -------------------------------------------------------------

func save_game() -> void:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("RunState: could not open %s for writing" % save_path)
		return
	file.store_string(JSON.stringify({
		"coins": coins,
		"level_index": level_index,
		"blind_index": blind_index,
		"owned": owned,
		"loadout": loadout,
		"extra_retries": extra_retries,
		"run_complete": run_complete,
	}))
	file.close()


func _load_from_disk() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return false
	var text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("RunState: save file is corrupt — starting a new run")
		return false
	var data: Dictionary = parsed

	coins = int(data.get("coins", STARTING_COINS))
	extra_retries = int(data.get("extra_retries", 0))
	run_complete = bool(data.get("run_complete", false))

	owned = {}
	var raw_owned: Dictionary = data.get("owned", {})
	for key in raw_owned.keys():
		var count := int(raw_owned[key])
		if count > 0:
			owned[str(key)] = count

	loadout = []
	var raw_loadout: Array = data.get("loadout", [])
	for entry in raw_loadout:
		loadout.append(str(entry))

	# Old saves (before levels) stored a round number. Map it onto the blind
	# grid so a run in progress survives the upgrade: three blinds per level.
	if data.has("level_index"):
		level_index = clampi(int(data.get("level_index", 0)), 0, maxi(0, Levels.level_count() - 1))
		blind_index = int(data.get("blind_index", 0))
	else:
		var old_round := maxi(1, int(data.get("round_number", 1)))
		level_index = clampi((old_round - 1) / 3, 0, maxi(0, Levels.level_count() - 1))
		blind_index = (old_round - 1) % 3
	blind_index = clampi(blind_index, 0, maxi(0, Levels.blind_count(level_index) - 1))

	_repair_loadout()
	return true


## Make the loadout consistent with what you actually own: no more than
## LOADOUT_SIZE dice, and never more of a die than you own. A save edited by
## hand (or written by an older version) can't leave the game in a broken
## state.
func _repair_loadout() -> void:
	var repaired: Array[String] = []
	for variant_id in loadout:
		if repaired.size() >= LOADOUT_SIZE:
			break
		if repaired.count(variant_id) >= int(owned.get(variant_id, 0)):
			continue
		repaired.append(variant_id)
	# Top up with dice you own but aren't bringing, so the arena is never
	# short-handed because of a bad save.
	for variant_id in owned.keys():
		while repaired.size() < LOADOUT_SIZE and repaired.count(variant_id) < int(owned[variant_id]):
			repaired.append(variant_id)
	loadout = repaired
