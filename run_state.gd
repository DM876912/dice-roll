extends Node
## Persistent player progression — coins, which dice you own, what you bring
## into the arena, and how far you've got.
##
## Registered as an autoload ("RunState") so the main menu, the arena and the
## shop all read and write the same state. Saved to user:// so a run survives
## closing the game.

const DiceShop = preload("res://dice_shop.gd")
const DiceStats = preload("res://dice_stats.gd")

## Where the save file lives. user:// is per-user, per-platform — on Linux
## that's ~/.local/share/godot/app_userdata/DiceRoll/. Kept as a var (not a
## const) so tests can point it at a scratch file.
var save_path: String = "user://dice_roll_save.json"

## How many dice you may bring into the arena. Also how many you start with.
const LOADOUT_SIZE := 6

## Score you need to clear a round. Grows every round, so the shop has to
## keep pace or you'll stall out.
const TARGET_BASE := 20
const TARGET_STEP := 5
const TARGET_MAX := 45

## Coins for clearing a round: the score itself plus a flat bonus that grows
## with the round number, so late rounds stay worth playing.
const ROUND_BONUS_BASE := 20
const ROUND_BONUS_STEP := 5

## Coins you start a fresh run with.
const STARTING_COINS := 0

## Price of the one-off upgrade that grants every die an extra landing.
const REFINED_HANDS_COST := 180

## How many re-throws a die gets per round, on top of the throw it made
## from the inventory strip. Shared across all six dice — so the player has
## to choose WHICH dice deserve a second chance. That choice is the round's
## one real decision; everything else is luck.
const BASE_RETRIES := 3

## Fired whenever coins, the loadout or the round number change, so open
## screens can redraw without polling.
signal changed

var coins: int = STARTING_COINS
var round_number: int = 1
## variant_id -> how many of that die you own.
var owned: Dictionary = {}
## The dice you bring into the arena, in slot order.
var loadout: Array[String] = []
## Extra re-throws every die gets to share (0 = off).
var extra_retries: int = 0

## How many landings each die gets: the throw out of the strip, plus one
## re-throw of the die once it's sitting in the arena.
func landings_per_die() -> int:
	return DiceStats.MAX_LANDINGS


## How many re-throws the player gets this round, shared across all dice.
func retries_per_round() -> int:
	return BASE_RETRIES + extra_retries

# --- Last round's result -----------------------------------------------------
# The arena writes these when the round ends; the shop reads them back to
# show the "round complete" banner. Kept in memory only — they're a report
# on the round that just ended, not progress worth saving.

var last_round_score: int = 0
var last_round_target: int = 0
var last_round_cleared: bool = false
var last_round_payout: int = 0


func _ready() -> void:
	if not _load_from_disk():
		_start_new_game(false)


# --- New game / reset --------------------------------------------------------

func _start_new_game(save: bool = true) -> void:
	coins = STARTING_COINS
	round_number = 1
	extra_retries = 0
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


# --- Round / target ----------------------------------------------------------

## Score needed to clear the given round. Caps out at TARGET_MAX so late
## rounds stay clearable with a good loadout instead of demanding the
## impossible.
func target_for_round(r: int) -> int:
	return mini(TARGET_BASE + TARGET_STEP * (r - 1), TARGET_MAX)


## Score needed to clear the round you're on right now.
func current_target() -> int:
	return target_for_round(round_number)


## Move on to the next round. Called when a round is cleared.
func advance_round() -> void:
	round_number += 1
	changed.emit()


## Coins awarded for clearing a round: the score itself plus a flat bonus
## that grows with the round number.
func round_payout(score: int, round: int) -> int:
	return score + ROUND_BONUS_BASE + ROUND_BONUS_STEP * maxi(0, round - 1)


# --- Money -------------------------------------------------------------------

func add_coins(amount: int) -> void:
	coins = maxi(0, coins + amount)
	changed.emit()


func can_afford(variant_id: String) -> bool:
	return coins >= next_cost(variant_id)


## Buy another copy of a die. Returns false if it's not for sale or you
## can't afford it — never silently charges the wrong amount.
func buy_die(variant_id: String) -> bool:
	if not DiceShop.is_for_sale(variant_id):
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
		total += DiceStats.expected_value(variant_id)
	return total


# --- Save / load -------------------------------------------------------------

func save_game() -> void:
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("RunState: could not open %s for writing" % save_path)
		return
	file.store_string(JSON.stringify({
		"coins": coins,
		"round_number": round_number,
		"owned": owned,
		"loadout": loadout,
		"extra_retries": extra_retries,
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
	round_number = maxi(1, int(data.get("round_number", 1)))
	extra_retries = int(data.get("extra_retries", 0))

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
