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
const DiceHands = preload("res://dice_hands.gd")
const DieCard = preload("res://die_card.gd")
const UITheme = preload("res://ui_theme.gd")
const ReactiveBtn = preload("res://reactive_button.gd")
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
## The die's icon and name inside each inventory card. The card is a
## Button with a child box (a Button is not a Container), so the card's
## contents have to be kept by hand.
var _inventory_icons: Array[TextureRect] = []
var _inventory_name_labels: Array[Label] = []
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

## What each die on the table is SHOWING, by die instance id.
##
## The face comes from the die's roll signal rather than from reading its
## mesh transform, because the signal IS the authoritative answer: it is the
## same value the score was computed from, so the hand and the score can
## never disagree about what a die is showing.
var _die_faces: Dictionary = {}

# --- The hand -----------------------------------------------------------------
#
# THE BIG RULE: the dice on the table make a HAND, and the hand multiplies
# everything they scored. A pair is worth twice; a full house six times;
# six of a kind twelve times. The hand is made of the faces the dice are
# SHOWING, so a re-throw can change the hand — which is the decision the
# round is now about, instead of "which die do I feed to the re-throw".
var _hand: String = DiceHands.NOTHING
## The best hand this round. It sticks: the score is the dice's total times
## the BEST hand you made, so breaking your hand with a re-throw never
## takes your points away. You can only ever go up.
var _best_hand: String = DiceHands.NOTHING
## The round score — the dice's total multiplied by the best hand.
var _score: int = 0
## What the score counter is showing. It animates up to _score, because a
## number that jumps is a number you don't feel.
var _displayed_score: int = 0
var _score_tween: Tween
## The arena's juice node — popups, sparks, shakes. Optional: the game
## plays perfectly well without it.
var _fx: Node3D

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
## The bar between the score and the target. It is the one thing on the
## HUD that changes every time a die settles.
var _score_bar: ProgressBar
var _blind_label: Label
var _coins_label: Label
var _retries_label: Label
## The hand the dice are making, and what it is worth.
var _hand_label: Label
## What the hand would have to BE to be worth more — the thing to aim for.
var _hand_hint_label: Label
## The multiplier the hand is worth, sat beside the score.
var _mult_label: Label
## The blind's badge — blue for Small, red for Big, purple for Boss.
var _blind_badge: TextureRect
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
var _audio_hand: AudioStreamPlayer
var _audio_fanfare: AudioStreamPlayer
var _audio_fail: AudioStreamPlayer
var _audio_coin: AudioStreamPlayer
var _audio_ante: AudioStreamPlayer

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
	_fx = get_node_or_null("ArenaFX")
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
	_audio_hand = _make_audio_player("res://sounds/hand_up.wav", -4.0)
	_audio_fanfare = _make_audio_player("res://sounds/fanfare.wav", -3.0)
	_audio_fail = _make_audio_player("res://sounds/fail.wav", -4.0)
	_audio_coin = _make_audio_player("res://sounds/coin.wav", -6.0)
	_audio_ante = _make_audio_player("res://sounds/ante.wav", -6.0)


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

	# The vignette: the edges of the screen fall into shadow, so the eye
	# goes to the table in the middle. It is the same PNG the shop uses.
	#
	# It is added FIRST, so it draws over the 3D room but UNDER the HUD
	# panels — the panels stay crisp while the room around them dims.
	var vignette := TextureRect.new()
	vignette.texture = UITheme.tex("vignette")
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.modulate = Color(1, 1, 1, 0.55)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(vignette)

	# One hover card, shared by every die on the HUD. It is populated on
	# hover, so it always describes the die as it is RIGHT NOW — which
	# matters, because a Harmony die's value depends on the loadout.
	_die_card = DieCard.new()
	hud_layer.add_child(_die_card)

	# --- The hand plate (top-left) -------------------------------------------
	#
	# The HAND is the headline, not the score. The score is just dice; the
	# hand is what those dice are WORTH, and it is the thing the player is
	# chasing. Balatro leads with its hand level for the same reason.
	var score_panel := _create_panel(Control.PRESET_TOP_LEFT, Vector2(16, 16))
	hud_layer.add_child(score_panel)

	var score_vbox := VBoxContainer.new()
	score_vbox.add_theme_constant_override("separation", 3)
	score_panel.add_child(score_vbox)

	# The hand, with the multiplier sat beside it. The multiplier is a
	# separate, gold, big number because it is the thing being chased.
	var score_row := HBoxContainer.new()
	score_row.add_theme_constant_override("separation", 12)
	score_vbox.add_child(score_row)

	_hand_label = UITheme.make_label("HAND: NOTHING", 19, UITheme.CREAM, true)
	score_row.add_child(_hand_label)

	var mult_spacer := Control.new()
	mult_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_row.add_child(mult_spacer)

	_mult_label = UITheme.make_label("x1", 28, UITheme.GOLD, true)
	score_row.add_child(_mult_label)

	# The next hand up the ladder — what would be worth more. It is the
	# only instruction the game gives, and it is the whole strategy of a
	# re-throw: is this die worth spending one of three throws on?
	_hand_hint_label = UITheme.make_label("", 12, UITheme.DIM)
	score_vbox.add_child(_hand_hint_label)

	# The score against the target, with a bar between them.
	#
	# The bar is the point. "120 / 280" is two numbers and a mental sum; a
	# bar that fills is the answer at a glance, and it is the one thing on
	# the HUD that moves every time a die settles.
	var score_line := HBoxContainer.new()
	score_line.add_theme_constant_override("separation", 8)
	score_vbox.add_child(score_line)

	_total_label = UITheme.make_label("0", 22, UITheme.CREAM, true)
	score_line.add_child(_total_label)

	_score_bar = ProgressBar.new()
	_score_bar.custom_minimum_size = Vector2(0, 11)
	_score_bar.show_percentage = false
	_score_bar.min_value = 0
	_score_bar.max_value = 100
	_score_bar.value = 0
	_score_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_score_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_score_bar(_score_bar)
	score_line.add_child(_score_bar)

	_target_label = UITheme.make_label("/ 0", 15, UITheme.DIM)
	score_line.add_child(_target_label)

	# The last roll — which face landed and what the stat did to it.
	_last_label = UITheme.make_label("Last roll: —", 13, UITheme.DIM)
	score_vbox.add_child(_last_label)

	# Per-die breakdown — which slot contributed what. Without this the
	# player can't see why the score is what it is, and can't compare a
	# die's landing against the ones next to it.
	_breakdown_label = UITheme.make_label("Dice: —", 12, UITheme.DIM)
	score_vbox.add_child(_breakdown_label)

	# --- Target panel (top-right) --------------------------------------------
	# For PRESET_TOP_RIGHT, both anchors are 1.0 so the panel grows leftward
	# from the right edge — `offset_right = -margin.x` is the margin.
	var target_panel := _create_panel(Control.PRESET_TOP_RIGHT, Vector2(16, 16))
	hud_layer.add_child(target_panel)

	var target_vbox := VBoxContainer.new()
	target_vbox.add_theme_constant_override("separation", 4)
	target_panel.add_child(target_vbox)

	# Which blind you are on, and what it does to your dice. Without this
	# line the player is aiming at a number with no idea why their dice are
	# scoring strangely — and the blind's rule is the whole reason the
	# shop and the loadout matter.
	#
	# The badge is the blind's KIND, coloured: blue for Small, red for Big,
	# purple for Boss. It is set from the blind's index in the level, which
	# is the kind — every level holds three blinds in that order.
	var _blind_row := HBoxContainer.new()
	_blind_row.add_theme_constant_override("separation", 8)
	_blind_badge = UITheme.make_icon("blind_small", 26)
	_blind_row.add_child(_blind_badge)
	_blind_label = UITheme.make_label("", 15, UITheme.CREAM, true)
	_blind_label.custom_minimum_size = Vector2(280, 0)
	_blind_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blind_row.add_child(_blind_label)
	target_vbox.add_child(_blind_row)

	# The money gets a coin in front of it, so it reads as coins and not as
	# a number someone has to interpret.
	var coins_row := HBoxContainer.new()
	coins_row.add_theme_constant_override("separation", 8)
	coins_row.add_child(UITheme.make_icon("coin", 24))
	_coins_label = UITheme.make_label("0", 20, UITheme.GOLD, true)
	coins_row.add_child(_coins_label)

	var coins_spacer := Control.new()
	coins_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coins_row.add_child(coins_spacer)

	# --- Re-throw budget ----------------------------------------------------
	_retries_label = UITheme.make_label("Re-throws left: 0", 15, UITheme.CREAM, true)
	_retries_label.tooltip_text = (
		"Re-throws are SHARED across all six dice — three for the whole "
		+ "round, not three each. Every re-throw gives one die a second "
		+ "landing, and a die keeps its BEST landing, so a re-throw can "
		+ "never cost you points. Spend them on the dice that came up "
		+ "low; a die showing a 6 needs none."
	)
	coins_row.add_child(_retries_label)
	target_vbox.add_child(coins_row)

	# --- The controls hint (below the score panel) ---------------------------
	#
	# It used to be a seven-line panel taking a quarter of the screen to
	# explain four things. A player reads the controls once and then never
	# again, so they belong in the smallest corner of the screen, in the
	# smallest type that is still readable.
	var controls_panel := _create_panel(Control.PRESET_TOP_LEFT, Vector2(16, 168))
	hud_layer.add_child(controls_panel)

	var controls_vbox := VBoxContainer.new()
	controls_vbox.add_theme_constant_override("separation", 1)
	controls_panel.add_child(controls_vbox)
	for line in [
		"drag a die to throw it · click a die to re-throw",
		"right-click cancels · re-throws are shared",
		"the round ends by itself: hit the target to win",
	]:
		var hint_line := UITheme.make_label(line, 11, Color(1, 1, 1, 0.45))
		hint_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint_line.custom_minimum_size = Vector2(268, 0)
		controls_vbox.add_child(hint_line)

	# --- Inventory strip (bottom-center) -------------------------------------
	# Six slot buttons that spawn arena dice. Filled slots show their slot
	# number on a colored panel; empty slots (after use) switch to a faded
	# outline style via `disabled`. Click + drag on a slot starts an inventory
	# drag (see _on_inventory_slot_pressed → die.start_inventory_drag).
	var inventory_panel := PanelContainer.new()
	inventory_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	inventory_panel.anchor_left = 0.5
	inventory_panel.anchor_right = 0.5
	# Sized for 6 × 124px cards + 5 × 8px gaps + 2 × 16px content margin = 816 wide.
	# Height fits a 76px card + the stat label beneath it, plus the panel's
	# own 16px content margins.
	# Anchored on the horizontal center so the strip stays centered at any window size.
	inventory_panel.offset_left = -408.0
	inventory_panel.offset_right = 408.0
	inventory_panel.offset_top = -144.0
	inventory_panel.offset_bottom = -16.0
	hud_layer.add_child(inventory_panel)

	var inventory_container := HBoxContainer.new()
	inventory_container.add_theme_constant_override("separation", 8)
	inventory_panel.add_child(inventory_container)

	var inv_style := UITheme.panel_faded("dark", 0.88, 16)
	inventory_panel.add_theme_stylebox_override("panel", inv_style)

	for i in INVENTORY_SIZE:
		# Each slot is a VBox: the card on top, the stat name underneath.
		# The stat name is always visible (not just in a tooltip) because the
		# whole point of a stat layer is that the player can compare their
		# options before choosing which die to throw.
		var slot_column := VBoxContainer.new()
		slot_column.add_theme_constant_override("separation", 3)
		inventory_container.add_child(slot_column)

		var variant_id := _variant_id_for_slot(i)
		var accent: Color = DiceVariants.get_accent(variant_id)

		# The card is a reactive button: hovering springs it up, lights a
		# halo in the die's OWN colour and sweeps a shine across the face.
		# These six are the dice the player is about to throw, so they are
		# the most-touched things on the screen and worth the treatment.
		var slot := ReactiveBtn.new()
		slot.custom_minimum_size = Vector2(124, 76)
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.pop_scale = 1.04
		slot.glow_colour = accent.lightened(0.15)
		slot.glow_strength = 0.7
		slot.tooltip_text = "%s — %s: %s" % [
			DiceVariants.get_display_name(variant_id),
			DiceStats.get_stat_name(variant_id),
			DiceStats.get_stat_text(variant_id),
		]
		slot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

		# The card's contents. A Button is not a Container, so this child is
		# anchored to the button's rect rather than laid out by it.
		var slot_box := VBoxContainer.new()
		slot_box.set_anchors_preset(Control.PRESET_FULL_RECT)
		slot_box.alignment = BoxContainer.ALIGNMENT_CENTER
		slot_box.add_theme_constant_override("separation", 0)
		# IGNORE, so a click lands on the card and starts the drag rather
		# than being swallowed by the icon.
		slot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(slot_box)

		# The die's own icon, big, over its name.
		var icon := TextureRect.new()
		icon.texture = DiceVariants.get_icon(variant_id)
		icon.custom_minimum_size = Vector2(44, 44)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		# Pixel art must not be blurred.
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_box.add_child(icon)

		var name_label := UITheme.make_label(
			_variant_name_for_slot(i), 12, accent.lightened(0.25), true)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_box.add_child(name_label)

		# Filled slot style — a card tinted with the variant's accent color,
		# so the player can tell at a glance which die is in which slot. The
		# tint is dark on purpose: the name is printed on it in a light
		# colour, and a saturated accent under light text is unreadable.
		var filled := UITheme.card(accent.darkened(0.68), accent.darkened(0.3), 6, 6)
		slot.add_theme_stylebox_override("normal", filled)
		var hover := filled.duplicate() as StyleBoxFlat
		hover.bg_color = accent.darkened(0.55)
		slot.add_theme_stylebox_override("hover", hover)
		var pressed := hover.duplicate() as StyleBoxFlat
		pressed.bg_color = accent.darkened(0.4)
		slot.add_theme_stylebox_override("pressed", pressed)
		# Empty slot style — outline only, transparent fill, hidden number.
		var empty := UITheme.card(Color(0, 0, 0, 0.25), Color(1, 1, 1, 0.3), 6, 6)
		slot.add_theme_stylebox_override("disabled", empty)
		slot.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0))
		slot_column.add_child(slot)
		_inventory_buttons.append(slot)
		_inventory_icons.append(icon)
		_inventory_name_labels.append(name_label)
		DieCard.attach(slot, _die_card, variant_id)

		# Stat name under the button — the die's mechanical edge, visible
		# without hovering.
		var stat_label := UITheme.make_label(DiceStats.get_stat_name(variant_id), 12,
			accent.lightened(0.2))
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

	_win_label = UITheme.make_label("CLEARED!", 52, UITheme.GOLD, true)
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
		#
		# The width has to fit the blind's rule line, which wraps inside a
		# 280px label next to a 24px badge — so the panel is 340 wide, not
		# 250. At 250 the rule text was clipped by the screen edge.
		panel.offset_left = -356.0
		panel.offset_top = margin.y
		panel.offset_right = -margin.x
		panel.offset_bottom = 90.0
	elif preset == Control.PRESET_BOTTOM_LEFT:
		# Both vertical anchors land at 1.0 (the bottom edge), so the
		# panel has to be given a NEGATIVE height to sit above it.
		panel.offset_left = margin.x
		panel.offset_right = margin.x + 300.0
		panel.offset_top = -margin.y - 92.0
		panel.offset_bottom = -margin.y
	# PRESET_BOTTOM_LEFT is unused now (inventory strip took that corner),
	# but kept here as a defensive default so a stray preset doesn't 0-width.

	# The panels are the pixel-art nine-slices, faded a little so the table
	# still shows through behind them.
	var style := UITheme.panel_faded("dark", 0.92, 14)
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
	die.body_entered.connect(_on_die_impact.bind(die))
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
		if slot_index < _inventory_name_labels.size():
			_inventory_name_labels[slot_index].text = _variant_name_for_slot(slot_index)
			_inventory_name_labels[slot_index].modulate.a = 1.0
		if slot_index < _inventory_icons.size():
			_inventory_icons[slot_index].texture = \
				DiceVariants.get_icon(_variant_id_for_slot(slot_index))
			_inventory_icons[slot_index].modulate.a = 1.0
	else:
		slot.disabled = true
		# A spent slot shows nothing at all — not a ghost of the die.
		if slot_index < _inventory_name_labels.size():
			_inventory_name_labels[slot_index].text = ""
		if slot_index < _inventory_icons.size():
			_inventory_icons[slot_index].texture = null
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

	# Remember what this die is SHOWING.
	#
	# The face comes from the roll signal rather than from the die's mesh
	# transform, because the signal IS the authoritative answer: it is the
	# same value the score was computed from, so the hand and the score can
	# never disagree about what a die is showing. For an explosion chain
	# the LAST face in the array is the one the die came to rest on.
	if faces.size() > 0 and die != null:
		_die_faces[die.get_instance_id()] = {
			"die": die,
			"face": int(faces[faces.size() - 1]),
		}

	# The dice just settled, so the table might be making a different hand
	# than it was. Recompute it — this is where a hand going UP is caught,
	# and where the flourish fires.
	_update_hand()

	# The score popup: the number rises off the die that earned it, in the
	# die's own colour. It is the difference between "your score is 42" and
	# "THAT die just gave you 12".
	_popup_score(die, score)

	_update_hud()
	play_score_sound()  # one chime per settled die; multiple can overlap

	# The round resolves itself: it ends the moment the target is reached,
	# or the moment there is nothing left that could change the score.
	_check_round_end()


## The faces the dice are SHOWING right now — the hand is made of these.
##
## Only dice that are actually resting on the table count: a die in mid-air
## is tumbling and its face is a lie, and a die under the cursor has been
## picked up.
func _table_faces() -> Array[int]:
	var faces: Array[int] = []
	for entry in _die_faces.values():
		var die = entry["die"]
		if not is_instance_valid(die):
			continue
		if not bool(die.call("is_resting")):
			continue
		faces.append(int(entry["face"]))
	return faces


## Recompute the hand and the score.
##
## The score is the dice's total times the BEST hand this round, and it
## only ever goes up: a re-throw that breaks your hand does not take your
## points away. That is what makes chasing a hand safe — you can only ever
## gain by going for it.
func _update_hand() -> void:
	_hand = DiceHands.detect(_table_faces())
	if DiceHands.tier(_hand) > DiceHands.tier(_best_hand):
		_best_hand = _hand
		_celebrate_hand(_hand)
	var candidate := _sum_slot_best() * _hand_multiplier(_best_hand)
	if candidate > _score:
		_score = candidate
		_animate_score_to(_score)


## What a hand is worth, with the blind's bonus applied.
##
## A blind can add to every hand's multiplier ("your hands are worth one
## more"), which is how a blind makes a specific hand the thing to build.
func _hand_multiplier(hand: String) -> int:
	var bonus := int(RunState.current_blind_rules().get("hand_mult_bonus", 0))
	return DiceHands.mult(hand) + bonus + RunState.hand_mult_bonus()


## The tier a blind demands, or -1 if it does not demand one.
func _required_hand_tier() -> int:
	return int(RunState.current_blind_rules().get("require_hand_tier", -1))


## Has the table made the hand the blind demands?
func _hand_requirement_met() -> bool:
	var required := _required_hand_tier()
	if required < 0:
		return true
	return DiceHands.tier(_best_hand) >= required


## The hand went up: shout it, shower the table in gold, shake the room.
func _celebrate_hand(hand: String) -> void:
	var mult := _hand_multiplier(hand)
	play_hand_sound()
	# The HUD's hand line flashes, so the eye catches it even if the player
	# is looking at the table.
	if _hand_label:
		_hand_label.modulate = Color(1.6, 1.5, 1.0)
		var flash := create_tween()
		flash.tween_property(_hand_label, "modulate", Color(1, 1, 1, 1), 0.5)
	if _fx == null:
		return
	_fx.call("hand_up_fx", Vector3(0.7, 1.4, 0.0))
	_fx.call("flash_cloth", _hand_colour(hand), 0.55)
	_fx.call("shake", 0.22, 0.4)
	var shout = _fx.call(
		"shout", Vector3(0.7, 3.4, 0.0),
		"%s  x%d" % [DiceHands.display_name(hand), mult],
		_hand_colour(hand)
	)
	_fx.call("fade_out", shout, 0.8)


## The colour a hand is shown in — the rarer the hand, the grander the
## colour. The top of the ladder is gold, because gold is what Balatro
## uses for the thing you are pleased about.
func _hand_colour(hand: String) -> Color:
	var tier := DiceHands.tier(hand)
	if tier >= 6:
		return UITheme.GOLD
	if tier >= 4:
		return UITheme.PURPLE
	if tier >= 2:
		return UITheme.BLUE
	return UITheme.CREAM


## The score rising off the die that scored it.
func _popup_score(die, score: int) -> void:
	if _fx == null or score <= 0:
		return
	var node := die as Node3D
	if node == null:
		return
	var variant_id := str(die.get("variant_id"))
	var accent: Color = DiceVariants.get_accent(variant_id)
	_fx.call("popup", node.global_position, score, accent.lightened(0.15))


## Animate the score counter up to its real value.
##
## A score that jumps from 30 to 90 tells you nothing about how good the
## throw was. One that counts up does.
func _animate_score_to(value: int) -> void:
	if _score_tween != null and _score_tween.is_valid():
		_score_tween.kill()
	_score_tween = create_tween()
	_score_tween.tween_method(
		_set_displayed_score, float(_displayed_score), float(value), 0.45
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_displayed_score(value: float) -> void:
	_displayed_score = int(round(value))
	if _total_label:
		_total_label.text = "Score: %d / %d" % [_displayed_score, _target]


# Sum of every slot's best landing — the round score.
func _sum_slot_best() -> int:
	var total := 0
	for value in _slot_best:
		total += value
	return total


# Refresh every score-related label.
func _update_hud() -> void:
	_total_label.text = str(_displayed_score)
	_target_label.text = "/ %d" % _target
	_update_score_bar()
	_last_label.text = _format_last_roll(_last_faces, _last_roll, _last_notes)
	_breakdown_label.text = _format_breakdown()
	_update_hand_labels()
	_blind_label.text = _format_blind()
	# The badge is the blind's KIND, and the kind is the blind's index in
	# the level: every level holds three blinds in the order Small, Big,
	# Boss. The colour then names the kind at a glance.
	if _blind_badge:
		_blind_badge.texture = UITheme.blind_badge_texture(RunState.blind_index)
		_blind_label.add_theme_color_override(
			"font_color", UITheme.blind_colour(RunState.blind_index).lightened(0.45)
		)
	_coins_label.text = str(RunState.coins)
	_retries_label.text = "Re-throws: %d" % _retries_left
	# The re-throw budget is the resource you spend, and running out of it
	# is the thing that ends a round badly — so the line goes red when it
	# hits zero, and the player does not have to read it to notice.
	_retries_label.add_theme_color_override(
		"font_color",
		UITheme.RED.lightened(0.2) if _retries_left <= 0 else UITheme.CREAM
	)


## The score bar: the score against the target.
##
## It is the fastest read on the HUD — "how close am I" without doing the
## sum — and it slides to its new value rather than jumping, so a die
## settling is something you SEE.
func _update_score_bar() -> void:
	if _score_bar == null:
		return
	var ratio := clampf(float(_displayed_score) / float(maxi(1, _target)), 0.0, 1.0)
	# Gold while you are short of the target, green once you are past it.
	_style_score_bar(_score_bar,
		UITheme.GREEN if _displayed_score >= _target else UITheme.GOLD)
	var tween := _score_bar.create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_score_bar, "value", ratio * 100.0, 0.45)


## The score bar's faces.
func _style_score_bar(bar: ProgressBar, colour: Color = UITheme.GOLD) -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.05, 0.05, 0.08)
	background.border_color = Color(0.26, 0.23, 0.31)
	background.set_border_width_all(1)
	background.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = colour
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)


## The hand line and the multiplier badge.
##
## Three pieces of information, all of it the player's next decision:
## what the dice are making, what that is worth, and what would be worth
## more. A blind that demands a certain hand also gets a warning here, so
## the player is never left wondering why the round will not end.
func _update_hand_labels() -> void:
	if _hand_label == null:
		return
	_hand_label.text = "HAND: %s" % DiceHands.display_name(_hand)
	_hand_label.add_theme_color_override("font_color", _hand_colour(_hand))
	# The multiplier is STICKY — the best hand this round keeps paying
	# even if a re-throw breaks the hand the dice are making now. That is
	# what makes chasing a hand safe, but it means the badge and the hand
	# line can disagree. Say so, rather than leaving the player to wonder
	# why a pair is still being paid like a full house.
	if DiceHands.tier(_hand) < DiceHands.tier(_best_hand):
		_hand_label.text += "  (kept %s)" % DiceHands.display_name(_best_hand)
	if _mult_label:
		_mult_label.text = "x%d" % _hand_multiplier(_best_hand)

	var required := _required_hand_tier()
	if required >= 0 and not _hand_requirement_met():
		# This blind wants a specific hand. Say so, loudly, in the colour of
		# something going wrong.
		_hand_hint_label.text = "%s NEEDS %s" % [
			RunState.current_blind_name(),
			DiceHands.display_name(DiceHands.hand_for_tier(required)),
		]
		_hand_hint_label.add_theme_color_override("font_color", UITheme.RED.lightened(0.25))
		return

	var next_hand := DiceHands.next_hand(_best_hand)
	if next_hand == "":
		_hand_hint_label.text = "nothing beats this"
		_hand_hint_label.add_theme_color_override("font_color", UITheme.GOLD.lightened(0.1))
		return
	_hand_hint_label.text = "next: %s x%d" % [
		DiceHands.display_name(next_hand),
		_hand_multiplier(next_hand),
	]
	_hand_hint_label.add_theme_color_override("font_color", UITheme.DIM)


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
	# The score has to be there AND, if the blind demands a hand, the hand
	# has to be the right one. A blind that wants a full house does not
	# care how many points you have.
	if _score >= _target and _hand_requirement_met():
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
		_celebrate_clear()
	else:
		_show_win_message("SHORT BY %d" % maxi(0, _target - _score))
		_celebrate_fail()
	# A beat, so the last die settles and the player sees the final number
	# before the screen changes.
	await get_tree().create_timer(1.2).timeout
	_finish_round(cleared)


## The blind is cleared: confetti, a fanfare, the room shakes, the table
## flashes gold. This is the moment the player was playing for, so it gets
## the loudest thing the game has.
func _celebrate_clear() -> void:
	play_fanfare()
	if _fx == null:
		return
	_fx.call("confetti")
	_fx.call("flash_cloth", UITheme.GOLD, 0.7)
	_fx.call("shake", 0.35, 0.5)


## The round fell short: a red flash over the table and a falling note.
## No shake — the table is not excited.
func _celebrate_fail() -> void:
	play_fail_sound()
	if _fx == null:
		return
	_fx.call("flash_cloth", UITheme.RED, 0.5)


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
	RunState.last_round_score = _score
	RunState.last_round_target = _target
	RunState.last_round_cleared = cleared
	RunState.last_blind_name = RunState.current_blind_name()
	RunState.last_level_name = RunState.current_level_name()
	# The hand that won it, so the shop can name it: "cleared with a FULL
	# HOUSE" is a better report than a number.
	RunState.last_round_hand = _best_hand

	if cleared:
		payout = RunState.blind_payout(_score)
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
#
# The sparks ride the same cooldown: a burst of pixels where the die hit,
# in the die's own colour.
func _on_die_impact(_body: Node, die: RigidBody3D = null) -> void:
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_impact_time_ms < IMPACT_COOLDOWN_MS:
		return
	_last_impact_time_ms = now_ms
	if _audio_impact and _audio_impact.stream:
		_audio_impact.play()
	if _fx != null and die != null and is_instance_valid(die):
		var variant_id := str(die.get("variant_id"))
		var accent: Color = DiceVariants.get_accent(variant_id)
		_fx.call("burst", die.global_position, accent, 8, 3.0, 0.5)


# The dice just made a better hand. A rising arpeggio — the sound of
# something going RIGHT.
func play_hand_sound() -> void:
	if _audio_hand and _audio_hand.stream:
		_audio_hand.play()


# The blind is cleared.
func play_fanfare() -> void:
	if _audio_fanfare and _audio_fanfare.stream:
		_audio_fanfare.play()


# The round fell short.
func play_fail_sound() -> void:
	if _audio_fail and _audio_fail.stream:
		_audio_fail.play()


# Money changing hands.
func play_coin() -> void:
	if _audio_coin and _audio_coin.stream:
		_audio_coin.play()


# A new level: the room gets bigger.
func play_ante_sound() -> void:
	if _audio_ante and _audio_ante.stream:
		_audio_ante.play()
