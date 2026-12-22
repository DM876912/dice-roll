extends Node3D
## The arena — one round of Dice Roll.
##
## A round: you have six dice in your loadout (chosen in the shop). Throw
## them into the arena, each one landing on a face worth points. You can
## re-throw a die that's already sitting in the arena to try for a better
## face — a die keeps its BEST landing, so a re-throw can only help.
##
## Each die gets a limited number of landings (see DiceStats.MAX_LANDINGS
## and die.gd's max_landings), which is what keeps a round finite: you
## can't farm points by throwing the same die forever.
##
## When you've thrown what you want, end the round. Hit the target and you
## advance to the next round and get paid; miss it and you keep what you
## scored but stay put — the shop is still open, so you can buy better dice
## and try again.

const DIE_SCENE = preload("res://die.tscn")
const DiceVariants = preload("res://dice_variants.gd")
const DiceStats = preload("res://dice_stats.gd")
const DieCard = preload("res://die_card.gd")
const SHOP_SCENE := "res://shop.tscn"
const WIN_FADE_IN := 0.4
const WIN_FADE_OUT := 4.0
const INVENTORY_SIZE := 6

# Fallback lineup, used only when RunState has no loadout (e.g. running
# World.tscn on its own in the editor without the autoload). During normal
# play the loadout comes from the shop — the player's own dice.
@export var inventory_variants: Array[String] = [
	"bone",
	"obsidian",
	"gold",
	"crimson",
	"glass",
	"ember",
]

# --- Inventory configuration --------------------------------------------------

# Positions in the arena where each inventory-spawned die first appears before
# the cursor takes over. 2-unit dice on a 4-unit XZ grid, parked near the back
# of the arena so all six are visible from the camera and the player has room
# to throw them forward. Slot 0 = leftmost HUD button = -5,0; slot 5 = +5,0.
@export var inventory_drop_positions: Array[Vector3] = [
	Vector3(-5.0, 5.0, -5.0),
	Vector3(-3.0, 5.0, -5.0),
	Vector3(-1.0, 5.0, -5.0),
	Vector3(+1.0, 5.0, -5.0),
	Vector3(+3.0, 5.0, -5.0),
	Vector3(+5.0, 5.0, -5.0),
]

# slot_index → true if the slot still has a die to give. Marked false on
# use (in _spawn_die_for_inventory) and restored to true when an inventory
# drag is canceled with right-click (slot refund).
var _inventory_available: Array[bool] = []
# HUD button refs, in slot-index order. Set in _build_hud.
var _inventory_buttons: Array[Button] = []
## The one hover card, shared by every die on the HUD.
var _die_card: Control
# The stat-name label under each slot button. Kept in sync with the buttons
# so a spent slot can be dimmed along with its button.
var _inventory_stat_labels: Array[Label] = []

# --- Arena state -------------------------------------------------------------

# All dice currently in the arena. Score derives from per-die roll_finished
# signals — this list is mainly so we can cancel-drag cleanup removes the
# right node. Dice are not removed when they settle; they stay in the arena
# and can be picked up + re-tossed indefinitely.
var _arena_dice: Array[RigidBody3D] = []

# Each slot's best landing so far. A die keeps its best landing, so this is
# the per-die contribution to the round score — and the sum of it is the
# round score.
var _slot_best: Array[int] = []

# Whether a slot's die has landed at all yet. Separate from _slot_best
# because a die CAN land on a worth-zero face (glass shatters on a 1), and
# "landed a 0" reads very differently from "hasn't landed yet".
var _slot_filled: Array[bool] = []

var _total_score: int = 0
var _last_roll: int = 0
var _last_faces: Array[int] = []
var _last_notes: Array[String] = []

# How many re-throws the player has left this round. SHARED across all six
# dice — that's the point. A die keeps its best landing, so a re-throw can
# only help; if every die could re-throw freely, the round would be decided
# by patience rather than by the player's choice of dice. A small shared
# budget means the player has to pick which dice deserve a second chance.
var _retries_left: int = 0

var _target: int = 20
var _round_over: bool = false
var _total_label: Label
var _last_label: Label
var _breakdown_label: Label
var _target_label: Label
var _blind_label: Label
var _coins_label: Label
var _retries_label: Label
var _win_label: Label
## True while the player is dragging a die out of the strip. The round must
## not resolve mid-drag.
var _drag_in_progress: bool = false

# --- Audio --------------------------------------------------------------------
# Three SFX triggers, each with its own AudioStreamPlayer (so e.g. an impact
# thud doesn't restart the score chime mid-ring). All non-positional because
# the camera is fixed and the sound design doesn't need spatial cues for
# the level of feedback we want. Streams are loaded at runtime via load() so
# a missing wav file doesn't crash the game — the player just becomes a no-op.

var _audio_select: AudioStreamPlayer
var _audio_impact: AudioStreamPlayer
var _audio_score: AudioStreamPlayer

# Global throttle on impact sounds. Multiple dice can be in flight at once,
# each firing body_entered on contact — without a cap, six dice rolling
# would produce a continuous wall of thuds drowning the score chime. 70ms
# gives a sense of rhythm ("thud-thud... thud") instead of a drone. Two dice
# colliding at the same instant register as one impact, which is what you
# physically heard (one contact).
const IMPACT_COOLDOWN_MS: int = 70
var _last_impact_time_ms: int = 0


func _ready() -> void:
	for i in INVENTORY_SIZE:
		_inventory_available.append(true)
		_slot_best.append(0)
		_slot_filled.append(false)
	_target = RunState.current_target()
	_retries_left = RunState.retries_per_round()
	_build_audio()
	_build_hud()
	_update_hud()
	# Note: no auto-spawn — arena starts empty. Dice enter the arena only
	# through inventory slot clicks.


# --- Audio --------------------------------------------------------------------

func _build_audio() -> void:
	_audio_select = _make_audio_player("res://sounds/select.wav", -3.0)
	_audio_impact = _make_audio_player("res://sounds/impact.wav", -2.0)
	_audio_score = _make_audio_player("res://sounds/score.wav", -5.0)


# Build a non-positional AudioStreamPlayer and load its stream. Returns the
# player regardless of whether the load succeeded so the play_*() helpers
# can safely no-op when a stream is missing.
func _make_audio_player(path: String, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	add_child(player)
	# load() at runtime so a missing .wav or stale .import doesn't break the game.
	var resource := load(path)
	if resource is AudioStream:
		player.stream = resource
	player.volume_db = volume_db
	return player


# --- HUD ----------------------------------------------------------------------

func _build_hud() -> void:
	# CanvasLayer renders independently of the 3D camera, so the HUD
	# sits on top of everything regardless of where the die is in the scene.
	var hud_layer := CanvasLayer.new()
	add_child(hud_layer)

	# One hover card, shared by every die on the HUD. It is populated on
	# hover, so it always describes the die as it is RIGHT NOW — which
	# matters, because a Harmony die's value depends on the loadout.
	_die_card = DieCard.new()
	hud_layer.add_child(_die_card)

	# --- Score panel (top-left) ----------------------------------------------
	var score_panel := _create_panel(Control.PRESET_TOP_LEFT, Vector2(16, 16))
	hud_layer.add_child(score_panel)

	var score_vbox := VBoxContainer.new()
	score_vbox.add_theme_constant_override("separation", 4)
	score_panel.add_child(score_vbox)

	_total_label = Label.new()
	_total_label.text = "Score: 0"
	_total_label.add_theme_font_size_override("font_size", 28)
	_total_label.add_theme_color_override("font_color", Color.WHITE)
	score_vbox.add_child(_total_label)

	_last_label = Label.new()
	_last_label.text = "Last roll: —"
	_last_label.add_theme_font_size_override("font_size", 16)
	_last_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	score_vbox.add_child(_last_label)

	# Per-die breakdown — which slot contributed what. Without this the
	# player can't see why the score is what it is, and can't compare a
	# die's landing against the ones next to it.
	_breakdown_label = Label.new()
	_breakdown_label.text = "Dice: —"
	_breakdown_label.add_theme_font_size_override("font_size", 14)
	_breakdown_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	score_vbox.add_child(_breakdown_label)

	# --- Target panel (top-right) --------------------------------------------
	# For PRESET_TOP_RIGHT, both anchors are 1.0 so the panel grows leftward
	# from the right edge — `offset_right = -margin.x` is the margin.
	var target_panel := _create_panel(Control.PRESET_TOP_RIGHT, Vector2(16, 16))
	hud_layer.add_child(target_panel)

	var target_vbox := VBoxContainer.new()
	target_vbox.add_theme_constant_override("separation", 4)
	target_panel.add_child(target_vbox)

	_target_label = Label.new()
	_target_label.text = "Target: %d" % _target
	_target_label.add_theme_font_size_override("font_size", 28)
	_target_label.add_theme_color_override("font_color", Color.WHITE)
	target_vbox.add_child(_target_label)

	# Which blind you are on, and what it does to your dice. Without this
	# line the player is aiming at a number with no idea why their dice are
	# scoring strangely — and the blind's rule is the whole reason the
	# shop and the loadout matter.
	_blind_label = Label.new()
	_blind_label.text = ""
	_blind_label.add_theme_font_size_override("font_size", 16)
	_blind_label.add_theme_color_override("font_color", Color(1, 0.72, 0.35))
	_blind_label.custom_minimum_size = Vector2(300, 0)
	_blind_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	target_vbox.add_child(_blind_label)

	_coins_label = Label.new()
	_coins_label.text = "Coins: 0"
	_coins_label.add_theme_font_size_override("font_size", 20)
	_coins_label.add_theme_color_override("font_color", Color(1, 0.85, 0.2))
	target_vbox.add_child(_coins_label)

	# --- Re-throw budget ----------------------------------------------------
	_retries_label = Label.new()
	_retries_label.text = "Re-throws left: 0"
	_retries_label.add_theme_font_size_override("font_size", 16)
	_retries_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_retries_label.tooltip_text = (
		"Re-throws are SHARED across all six dice — three for the whole "
		+ "round, not three each. Every re-throw gives one die a second "
		+ "landing, and a die keeps its BEST landing, so a re-throw can "
		+ "never cost you points. Spend them on the dice that came up "
		+ "low; a die showing a 6 needs none."
	)
	target_vbox.add_child(_retries_label)

	# --- Controls panel (top-center, just above inventory) ------------------
	# Moved here from bottom-left now that the inventory strip occupies the
	# bottom of the screen. Centering keeps it readable without crowding a side.
	# It has to clear the score panel above it — the score panel's breakdown
	# line runs long, and a panel drawn over it clips the text.
	var controls_panel := _create_panel(Control.PRESET_TOP_LEFT, Vector2(16, 146))
	hud_layer.add_child(controls_panel)

	var controls_vbox := VBoxContainer.new()
	controls_vbox.add_theme_constant_override("separation", 2)
	controls_panel.add_child(controls_vbox)
	for line in [
		"Click + drag an inventory slot to throw it",
		"Left click a die in the arena to re-throw it",
		"Right click cancel a throw (refunds the slot)",
		"Re-throws are shared: 3 for the whole round",
	]:
		var lbl := Label.new()
		lbl.text = line
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
		controls_vbox.add_child(lbl)

	# --- End round button (bottom-right) ------------------------------------
	# The round doesn't end on its own — the player decides when they've
	# thrown enough. This is the main action of the round, so it gets a
	# button rather than a keybinding buried in the legend.
	var end_panel := PanelContainer.new()
	end_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	end_panel.anchor_left = 1.0
	end_panel.anchor_right = 1.0
	end_panel.offset_left = -260.0
	end_panel.offset_right = -16.0
	end_panel.offset_top = -128.0
	end_panel.offset_bottom = -16.0
	var end_style := StyleBoxFlat.new()
	end_style.bg_color = Color(0, 0, 0, 0.55)
	end_style.set_corner_radius_all(10)
	end_style.set_content_margin_all(14)
	end_panel.add_theme_stylebox_override("panel", end_style)
	hud_layer.add_child(end_panel)

	var end_vbox := VBoxContainer.new()
	end_vbox.add_theme_constant_override("separation", 6)
	end_panel.add_child(end_vbox)

	# There is no button here any more. The round ends the moment the target
	# is reached, or the moment there is nothing left that could change the
	# score — the same shape as Balatro. A button to end it early was also a
	# way to farm a payout, so its removal fixes two things at once.
	var note := Label.new()
	note.text = "THE ROUND ENDS BY ITSELF\nClear the target to win the blind.\nRun out of throws and it fails."
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(232, 0)
	end_vbox.add_child(note)

	# --- Inventory strip (bottom-center) -------------------------------------
	# Six slot buttons that spawn arena dice. Filled slots show their slot
	# number on a colored panel; empty slots (after use) switch to a faded
	# outline style via `disabled`. Click + drag on a slot starts an inventory
	# drag (see _on_inventory_slot_pressed → die.start_inventory_drag).
	var inventory_panel := PanelContainer.new()
	inventory_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	inventory_panel.anchor_left = 0.5
	inventory_panel.anchor_right = 0.5
	# Sized for 6 × 100px slots + 5 × 8px gaps + 2 × 16px content margin = 672 wide.
	# Height fits a 60px slot button + the stat label beneath it, plus the
	# panel's own 16px content margins.
	# Anchored on the horizontal center so the strip stays centered at any window size.
	inventory_panel.offset_left = -336.0
	inventory_panel.offset_right = 336.0
	inventory_panel.offset_top = -128.0
	inventory_panel.offset_bottom = -16.0
	hud_layer.add_child(inventory_panel)

	var inventory_container := HBoxContainer.new()
	inventory_container.add_theme_constant_override("separation", 8)
	inventory_panel.add_child(inventory_container)

	var inv_style := StyleBoxFlat.new()
	inv_style.bg_color = Color(0, 0, 0, 0.55)
	inv_style.set_corner_radius_all(10)
	inv_style.set_content_margin_all(16)
	inventory_panel.add_theme_stylebox_override("panel", inv_style)

	for i in INVENTORY_SIZE:
		# Each slot is a VBox: the button on top, the stat name underneath.
		# The stat name is always visible (not just in a tooltip) because the
		# whole point of a stat layer is that the player can compare their
		# options before choosing which die to throw.
		var slot_column := VBoxContainer.new()
		slot_column.add_theme_constant_override("separation", 2)
		inventory_container.add_child(slot_column)

		var slot := Button.new()
		var variant_id := _variant_id_for_slot(i)
		slot.custom_minimum_size = Vector2(100, 60)
		slot.text = _variant_name_for_slot(i)
		slot.tooltip_text = "%s — %s: %s" % [
			DiceVariants.get_display_name(variant_id),
			DiceStats.get_stat_name(variant_id),
			DiceStats.get_stat_text(variant_id),
		]
		slot.add_theme_font_size_override("font_size", 14)
		slot.add_theme_color_override("font_color", Color.WHITE)
		slot.add_theme_color_override("font_hover_color", Color.WHITE)
		slot.add_theme_color_override("font_pressed_color", Color.WHITE)
		# Filled slot style — tinted with the variant's accent color so the
		# player can tell at a glance which die is in which slot. Darkened so
		# the white label stays readable on bright accents (gold, glass).
		var accent: Color = DiceVariants.get_accent(variant_id)
		var filled := StyleBoxFlat.new()
		filled.bg_color = accent.darkened(0.45)
		filled.set_corner_radius_all(8)
		filled.set_content_margin_all(8)
		slot.add_theme_stylebox_override("normal", filled)
		var hover := filled.duplicate()
		hover.bg_color = accent.darkened(0.3)
		slot.add_theme_stylebox_override("hover", hover)
		var pressed := hover.duplicate()
		pressed.bg_color = accent.darkened(0.15)
		slot.add_theme_stylebox_override("pressed", pressed)
		# Empty slot style — outline only, transparent fill, hidden number.
		var empty := StyleBoxFlat.new()
		empty.bg_color = Color(0, 0, 0, 0)
		empty.border_color = Color(1, 1, 1, 0.3)
		empty.set_border_width_all(2)
		empty.set_corner_radius_all(8)
		empty.set_content_margin_all(8)
		slot.add_theme_stylebox_override("disabled", empty)
		# Hide the disabled state text rather than letting it draw at default alpha.
		slot.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0))
		slot_column.add_child(slot)
		_inventory_buttons.append(slot)
		DieCard.attach(slot, _die_card, variant_id)

		# Stat name under the button — the die's mechanical edge, visible
		# without hovering.
		var stat_label := Label.new()
		stat_label.text = DiceStats.get_stat_name(variant_id)
		stat_label.add_theme_font_size_override("font_size", 12)
		stat_label.add_theme_color_override("font_color", accent)
		stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# IGNORE so clicks on the label fall through to the button.
		stat_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_column.add_child(stat_label)
		_inventory_stat_labels.append(stat_label)

		# button_down fires on press (without waiting for release inside the button),
		# which is exactly the hook we want for inventory-drag start. The release
		# is captured globally by die.gd._input on the next mouse-up event.
		slot.button_down.connect(_on_inventory_slot_pressed.bind(i))

	# --- Win message (centered, starts invisible) ----------------------------
	# CenterContainer anchored to FULL_RECT keeps the label dead-centered at
	# any window size. MOUSE_FILTER_IGNORE so clicks pass through to the scene.
	var win_container := CenterContainer.new()
	win_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	win_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(win_container)

	_win_label = Label.new()
	_win_label.text = "CLEARED!"
	_win_label.add_theme_font_size_override("font_size", 56)
	_win_label.add_theme_color_override("font_color", Color(1, 0.85, 0.2))  # warm gold
	_win_label.modulate.a = 0.0  # hidden until win
	win_container.add_child(_win_label)


# Helper: create a styled PanelContainer anchored to the given preset.
# `margin` is read as (horizontal_offset, top_offset) — applied to offset_left
# for TOP_LEFT or offset_right for TOP_RIGHT.
func _create_panel(preset: int, margin: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(preset)
	if preset == Control.PRESET_TOP_LEFT:
		panel.offset_left = margin.x
		panel.offset_top = margin.y
	elif preset == Control.PRESET_TOP_RIGHT:
		# Both horizontal anchors land at 1.0 (right edge), so we have to
		# set offset_left to a negative value explicitly — otherwise the
		# panel's computed width is (offset_right - offset_left) = (-16 - 0)
		# = -16 and it collapses off-screen. PanelContainer doesn't auto-size
		# cleanly when both anchors share a value. Same for offset_bottom.
		panel.offset_left = -250.0
		panel.offset_top = margin.y
		panel.offset_right = -margin.x
		panel.offset_bottom = 90.0
	# PRESET_BOTTOM_LEFT is unused now (inventory strip took that corner),
	# but kept here as a defensive default so a stray preset doesn't 0-width.

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.55)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)

	return panel


# --- Input --------------------------------------------------------------------

# Press R to end the round and head to the shop. Arena dice + score are
# kept until the round actually ends.
func _unhandled_input(event: InputEvent) -> void:
	# There is no key that ends the round any more. The round ends by
	# itself — see _check_round_end() — so there is nothing to handle here.
	pass


# --- Inventory slot interactions ---------------------------------------------

# Called on button_down for any inventory slot. Spawns a die in the arena and
# hands it off to the inventory-drag start path. The slot is marked empty
# immediately; if the player cancels the drag with right-click, the slot is
# refunded by _on_inventory_drag_canceled.
func _on_inventory_slot_pressed(slot_index: int) -> void:
	if _round_over:
		return
	if slot_index < 0 or slot_index >= INVENTORY_SIZE:
		return
	if not _inventory_available[slot_index]:
		return  # disabled, but defensive — should be unreachable
	play_select()  # UI click feedback — fires on press, before any drag motion
	# The round must not resolve while a die is in mid-air.
	_drag_in_progress = true
	_spawn_die_for_inventory(slot_index)


# Spawn a die for the given inventory slot, wire its signals, and start the
# inventory drag. Returns the die in case future code wants to do anything
# else with it before handing control to the cursor.
func _spawn_die_for_inventory(slot_index: int) -> RigidBody3D:
	var die: RigidBody3D = DIE_SCENE.instantiate()
	# Set the variant BEFORE the die enters the tree — die._ready() applies
	# the variant's materials, and _ready() fires during add_child().
	die.set("variant_id", _variant_id_for_slot(slot_index))
	# Which loadout slot this die belongs to. Set before the die enters the
	# tree so it's there from the first landing.
	die.set("slot_index", slot_index)
	# How many landings this die gets. The refined-hands upgrade buys every
	# die one more.
	die.set("max_landings", RunState.landings_per_die())
	# Hook the die into the round's shared re-throw budget. The die asks
	# before it's picked up (can I have a retry?) and hands it back if the
	# throw is canceled with right-click.
	die.set("retry_request", Callable(self, "_request_retry"))
	die.set("retry_refund", Callable(self, "_refund_retry"))
	add_child(die)
	# Position the die at its slot's drop point initially; start_inventory_drag
	# will snap it to the cursor in the same frame.
	die.global_position = inventory_drop_positions[slot_index]
	_arena_dice.append(die)
	die.roll_finished.connect(_on_die_rolled.bind(die))
	# body_entered fires on each physical contact (die-floor, die-wall,
	# die-die). Connected here so arena dice spawned from inventory picks
	# trigger impact sounds. _on_die_impact handles the global throttle,
	# so a single simultaneous contact between two dice produces one
	# sound (not two overlapping — both dice fire body_entered but the
	# global cooldown dedupes them).
	die.body_entered.connect(_on_die_impact)
	# Connect the cancel callback. The signal `inventory_drag_canceled(slot_index)`
	# emits the slot index as its one argument, and we bind only the die ref —
	# so the actual call shape is (slot_index_emitted, die_bound) = two args
	# to the handler's two parameters. Earlier code bound both die AND
	# slot_index (3 args to a 2-param handler), which Godot 4 mostly drops
	# silently but is the wrong shape regardless.
	die.inventory_drag_canceled.connect(
		_on_inventory_drag_canceled.bind(die)
	)
	# Slot is now considered "used" — refund happens via the cancel signal.
	_inventory_available[slot_index] = false
	_update_slot_ui(slot_index)
	# Start the cursor-following drag with the current mouse position. We
	# pass the slot index so the die knows where it came from (used for the
	# cancel signal payload).
	die.start_inventory_drag(get_viewport().get_mouse_position(), slot_index)
	return die


# Right-click cancel during an inventory drag: die disappears, slot refunds.
# Connected with bind(die, slot_index) on the cancel signal so we know which
# node to free and which slot to mark available again.
func _on_inventory_drag_canceled(slot_index: int, die: RigidBody3D) -> void:
	_drag_in_progress = false
	if is_instance_valid(die):
		_arena_dice.erase(die)
		die.queue_free()
	_inventory_available[slot_index] = true
	_update_slot_ui(slot_index)


# Update a single slot's appearance to match its availability. Filled slots
# are interactive and show their number; empty slots are disabled and outline-
# only with hidden text.
func _update_slot_ui(slot_index: int) -> void:
	var slot := _inventory_buttons[slot_index]
	if _inventory_available[slot_index]:
		slot.disabled = false
		slot.text = _variant_name_for_slot(slot_index)
	else:
		slot.disabled = true
		slot.text = ""
	# Dim the stat label to match the spent slot, so the strip reads as
	# "this one is gone" at a glance.
	if slot_index < _inventory_stat_labels.size():
		var stat_label := _inventory_stat_labels[slot_index]
		stat_label.modulate.a = 1.0 if _inventory_available[slot_index] else 0.3


# Variant id for an inventory slot. The player's loadout decides what each
# slot holds; the exported lineup is only a fallback for a world scene run
# without the RunState autoload.
func _variant_id_for_slot(slot_index: int) -> String:
	var loadout: Array[String] = RunState.loadout
	if slot_index >= 0 and slot_index < loadout.size():
		return loadout[slot_index]
	if slot_index >= 0 and slot_index < inventory_variants.size():
		return inventory_variants[slot_index]
	return "classic"


# Display name for an inventory slot's variant.
func _variant_name_for_slot(slot_index: int) -> String:
	return DiceVariants.get_display_name(_variant_id_for_slot(slot_index))


# --- Re-throw budget ----------------------------------------------------------

# Called by a die when the player grabs one that's already landed, asking
# for permission to re-throw it. Returns false when the round's budget is
# spent — the die then refuses to be picked up, so the player gets clear
# feedback ("no re-throws left") rather than a die that silently does
# nothing.
func _request_retry() -> bool:
	if _retries_left <= 0:
		return false
	_retries_left -= 1
	_update_hud()
	return true


# Called by a die whose re-throw was canceled with right-click. The retry
# it was holding goes back in the pot.
func _refund_retry() -> void:
	_retries_left += 1
	_update_hud()


# --- Score / round ------------------------------------------------------------

func _on_die_rolled(score: int, faces: Array[int], notes: Array[String], die) -> void:
	# The die has settled, so nothing is in mid-drag any more.
	_drag_in_progress = false
	# The die is the authority on its own landings. If the landing didn't
	# count (the die is locked, or it was a debug roll) nothing changes.
	if not die.last_landing_counted:
		return
	# A die keeps its BEST landing, so the score for a slot only ever goes
	# up. Re-throwing a good die can't cost the player anything.
	var slot_index: int = die.slot_index
	if slot_index >= 0 and slot_index < _slot_best.size():
		_slot_filled[slot_index] = true
		if die.best_score > _slot_best[slot_index]:
			_slot_best[slot_index] = die.best_score
			_total_score = _sum_slot_best()
	_last_roll = score
	_last_faces = faces
	_last_notes = notes
	_update_hud()
	play_score_sound()  # one chime per settled die; multiple can overlap

	# The round resolves itself: it ends the moment the target is reached,
	# or the moment there is nothing left that could change the score.
	_check_round_end()


# Sum of every slot's best landing — the round score.
func _sum_slot_best() -> int:
	var total := 0
	for value in _slot_best:
		total += value
	return total


# Refresh every score-related label.
func _update_hud() -> void:
	_total_label.text = "Score: %d / %d" % [_total_score, _target]
	_last_label.text = _format_last_roll(_last_faces, _last_roll, _last_notes)
	_breakdown_label.text = _format_breakdown()
	_blind_label.text = _format_blind()
	_coins_label.text = "Coins: %d" % RunState.coins
	_retries_label.text = "Re-throws left: %d" % _retries_left


## The blind line: the level and blind you're on, and what the blind does
## to a landing. Kept to two lines so the panel doesn't grow.
func _format_blind() -> String:
	var text := "%s — %s" % [RunState.current_level_name(), RunState.current_blind_name()]
	var summary := RunState.current_blind_summary()
	if summary != "":
		text += "\n%s" % summary
	return text


# The per-slot breakdown line: each slot's best landing, in slot order.
# Slots that haven't landed yet show a dash.
func _format_breakdown() -> String:
	var parts: Array[String] = []
	for i in _slot_best.size():
		if not _slot_filled[i]:
			parts.append("—")
		else:
			parts.append(str(_slot_best[i]))
	return "Dice: " + " · ".join(parts)


# Build the "Last roll" line. Shows the face(s) that landed and what the
# stat did to them:
#   "Last roll: 4"                     — plain roll, no stat effect
#   "Last roll: 6 → 10  [+4 for a 6]"  — a stat changed the value
#   "Last roll: 6 → 6 → 6 = 18  [...]" — an explosion chain
func _format_last_roll(faces: Array[int], score: int, notes: Array[String]) -> String:
	if faces.is_empty():
		return "Last roll: —"
	var face_text := ""
	for i in faces.size():
		if i > 0:
			face_text += " → "
		face_text += str(faces[i])

	var text := ""
	if faces.size() > 1:
		text = "Last roll: %s = %d" % [face_text, score]
	elif score == faces[0]:
		text = "Last roll: %d" % faces[0]
	else:
		text = "Last roll: %s → %d" % [face_text, score]

	if not notes.is_empty():
		text += "  [%s]" % ", ".join(notes)
	return text


func _show_win_message(text: String = "CLEARED!") -> void:
	_win_label.text = text
	# Quick fade-in then slow fade-out. Two chained tweens on a single tween
	# handle both — the second tween starts automatically when the first ends.
	var tween := create_tween()
	tween.tween_property(_win_label, "modulate:a", 1.0, WIN_FADE_IN) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_win_label, "modulate:a", 0.0, WIN_FADE_OUT) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


# --- Ending the round ---------------------------------------------------------

# The round resolves itself, the way it does in Balatro.
#
# SUCCESS: the score reaches the target, and the round ends right there.
# FAILURE: there is nothing left that could change the score — every slot
# has been thrown and no die can be re-thrown — and the round ends there too.
#
# There is no button and no key to end it early, which means the player can
# never walk away from a round they were about to lose, and can never bank a
# payout for a score they did not earn.
func _check_round_end() -> void:
	if _round_over or _drag_in_progress:
		return
	if _total_score >= _target:
		_end_round(true)
	elif not _has_more_moves():
		_end_round(false)


# Is there anything left that could still change the score?
#
# Two ways to score: throw a die out of the strip, or re-throw one that is
# already in the arena. The round is over when neither is possible.
func _has_more_moves() -> bool:
	# A slot you have not thrown from yet is still a throw.
	for available in _inventory_available:
		if available:
			return true
	# A die in the arena that has not been re-thrown can still be re-thrown —
	# but only while the shared budget lasts.
	if _retries_left > 0:
		for die in _arena_dice:
			if is_instance_valid(die) and bool(die.call("can_land")):
				return true
	return false


# Resolve the round: say how it ended, give the player a beat to read it,
# then hand off to the shop.
func _end_round(cleared: bool) -> void:
	if _round_over:
		return
	_round_over = true
	if cleared:
		_show_win_message("CLEARED!")
	else:
		_show_win_message("SHORT BY %d" % (_target - _total_score))
	# A beat, so the last die settles and the player sees the final number
	# before the screen changes.
	await get_tree().create_timer(1.2).timeout
	_finish_round(cleared)


# Pay the player and send them to the shop.
#
# Clearing a blind pays the score plus a bonus that grows the deeper you
# are, times the blind's own payout multiplier, and moves you on to the next
# blind.
#
# MISSING a blind pays NOTHING. That is Balatro's rule — a blind you fail is
# just a blind you have to try again — and it closes a hole that was open
# before: with a payout for failing, you could farm a blind you could never
# clear by failing it over and over.
func _finish_round(cleared: bool) -> void:
	var payout := 0

	# Capture the blind's identity BEFORE advancing, so the shop's report
	# names the blind that was actually played.
	RunState.last_round_score = _total_score
	RunState.last_round_target = _target
	RunState.last_round_cleared = cleared
	RunState.last_blind_name = RunState.current_blind_name()
	RunState.last_level_name = RunState.current_level_name()

	if cleared:
		payout = RunState.blind_payout(_total_score)
		RunState.advance_blind()
	else:
		# Missed it. You stay on the blind and you keep the coins you
		# already had, but this attempt pays nothing.
		payout = 0

	RunState.last_round_payout = payout
	RunState.add_coins(payout)
	RunState.save_game()

	# Hand off to the shop. The shop reads the score/result back off
	# RunState for its "round complete" banner.
	get_tree().change_scene_to_file(SHOP_SCENE)


# --- Audio triggers ---------------------------------------------------------

# Sharp UI click. Called from _on_inventory_slot_pressed so the sound fires
# on press (when the slot visually lights up), not on release. AudioStreamPlayer
# handles re-trigger on rapid clicks by restarting the stream from frame 0,
# which sounds right — no cooldown, instant responsiveness.
func play_select() -> void:
	if _audio_select and _audio_select.stream:
		_audio_select.play()


# Pleasant bell-like chime. Called from _on_die_rolled so it fires once
# per settled die. With 6 dice in play, multiple chimes can layer in a
# single frame — they overlap rather than cut each other off, which sounds
# pleasing (chord-ish) rather than jarring.
func play_score_sound() -> void:
	if _audio_score and _audio_score.stream:
		_audio_score.play()


# Thud for a die hitting anything. Connected to each die's body_entered
# signal in _spawn_die_for_inventory. Global cooldown (IMPACT_COOLDOWN_MS)
# is the only dedup — multiple physical contacts within 70ms share one
# sound. Keeps chaotic rolls musical instead of turning into drum solo.
func _on_die_impact(_body: Node) -> void:
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_impact_time_ms < IMPACT_COOLDOWN_MS:
		return
	_last_impact_time_ms = now_ms
	if _audio_impact and _audio_impact.stream:
		_audio_impact.play()
