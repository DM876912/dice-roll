extends Control
## The shop — the hub between rounds, and it lives on ONE screen.
##
## The old shop was one tall column inside a ScrollContainer: 1527 pixels
## of content in a 648 pixel window, so half the shop was below the
## fold. Buying a die meant scrolling down to its price; changing your
## mind about the loadout meant scrolling back up. That is the opposite
## of a shop, which is a place you COMPARE things.
##
## The shop is now laid out the way Balatro lays out its own:
##
##   HEADER     the wordmark, the coins, the blind you are up against and
##              its rule, and what happened last round
##   TOP BAND   three columns — what is FOR SALE, what you OWN, and the
##              UPGRADES and VOUCHERS you can buy
##   HAND BAND  the six dice you are bringing, as big cards
##   LADDER     what every hand of dice is worth, on one line
##   ACTIONS    your expected score against the target, and PLAY
##
## Nothing scrolls. The only list that can overflow is YOUR DICE, and it
## scrolls inside its own panel instead of moving the rest of the shop.
##
## Everything on this screen reacts: buttons pop and glow, cards lift and
## rim themselves in their die's colour, the coin counter springs when
## the money changes, and the score bar animates to its new value.

const DiceShop = preload("res://dice_shop.gd")
const DiceStats = preload("res://dice_stats.gd")
const DiceVariants = preload("res://dice_variants.gd")
const DiceHands = preload("res://dice_hands.gd")
const DieCard = preload("res://die_card.gd")
const UITheme = preload("res://ui_theme.gd")
const ReactiveBtn = preload("res://reactive_button.gd")
const ReactiveCard = preload("res://reactive_card.gd")

const GAME_SCENE := "res://World.tscn"

## The shop's wordmark, drawn as art (tools/make_title_art.py).
const SHOP_LOGO := "res://art/ui/shop_logo.png"
## The soft halo that sits behind the wordmark.
const LOGO_GLOW := "res://art/ui/logo_glow.png"
## The dark edge that focuses the eye on the middle of the screen.
const VIGNETTE := "res://art/ui/vignette.png"

# --- Layout ------------------------------------------------------------------
#
# The numbers below are the vertical budget for a 1152x648 window, which
# is the project's base resolution. They are all MINIMUM heights: the
# top band stretches to take up whatever is left over, so the three
# columns always reach the bottom of the screen and the shop reads as a
# full room rather than a page with a gap under it.

## The margin between the shop and the edge of the window.
const EDGE := 6

## The gap between the horizontal bands.
const BAND_GAP := 6

## The header's height: the wordmark, the coins, the blind's rule.
const HEADER_HEIGHT := 72

## The three columns' height.
const TOP_BAND_HEIGHT := 270

## The hand band: a label row and the six loadout cards.
const HAND_BAND_HEIGHT := 112

## The hand ladder strip.
const LADDER_HEIGHT := 24

## The bottom row: the score bar, PLAY and RESET.
const ACTION_HEIGHT := 44

## The wordmark's width on screen. The PNG is 653x197, so this is a
## downscale -- wide enough to read as a title, small enough to leave
## room for the blind's rule beside it.
const LOGO_WIDTH := 186.0

## How big the loadout cards are.
const SLOT_HEIGHT := 86

## The colours the shop uses.
const GOLD := Color(1, 0.85, 0.2)
const DIM := Color(1, 1, 1, 0.55)

# --- State -------------------------------------------------------------------

var _background: TextureRect
var _vignette: TextureRect
var _lamp: TextureRect

var _coins_label: Label
var _coin_icon: TextureRect
var _blind_label: Label
var _blind_badge: TextureRect
var _blind_rule: Label
var _run_info: Label
var _result_panel: PanelContainer
var _result_label: Label

var _sale_box: VBoxContainer
var _owned_box: GridContainer
var _slot_box: HBoxContainer
var _voucher_box: VBoxContainer
var _hands_box: HBoxContainer

var _reroll_btn: Button
var _start_btn: Button
var _score_bar: ProgressBar
var _score_label: Label
var _target_label: Label

## The one hover card, shared by every die on this screen.
var _die_card: Control

## The coin count as of the last refresh, so a change can be spotted.
var _last_coins: int = -1


func _ready() -> void:
	# The pixel font and the gold buttons come from the shared theme, so
	# the shop reads as the same game as the arena and the menu.
	theme = UITheme.build_theme()
	_build_background()
	_build_shop()


# --- The room behind the shop ------------------------------------------------

## The shop's floor: a patterned felt, tiled across the whole screen, with
## a warm lamp over the header and the room's edges falling into shadow.
func _build_background() -> void:
	_background = UITheme.make_background()
	add_child(_background)

	# The lamp: the same gold halo the menu's title sits in, stretched
	# wide and hung over the header. It gives the top of the screen a
	# light source, which is what stops the layout reading as a flat form.
	_lamp = TextureRect.new()
	_lamp.texture = UITheme.tex("logo_glow")
	_lamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_lamp.stretch_mode = TextureRect.STRETCH_SCALE
	_lamp.modulate = Color(1.0, 0.82, 0.36, 0.16)
	_lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lamp.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_lamp.offset_bottom = 260
	add_child(_lamp)

	# The vignette: dark at the edges, clear in the middle. It pulls the
	# eye onto the shop's columns and away from the window frame.
	_vignette = TextureRect.new()
	_vignette.texture = UITheme.tex("vignette")
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_vignette)


# --- The layout --------------------------------------------------------------

func _build_shop() -> void:
	# One hover card, shared by every die on this screen. It is populated
	# on hover, so it always describes the die as it is right now.
	_die_card = DieCard.new()
	add_child(_die_card)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, EDGE)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", BAND_GAP)
	margin.add_child(root)

	root.add_child(_build_header())

	# The three columns. This band takes up whatever height is left over.
	var top_band := HBoxContainer.new()
	top_band.add_theme_constant_override("separation", 10)
	top_band.custom_minimum_size = Vector2(0, TOP_BAND_HEIGHT)
	top_band.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_band.size_flags_stretch_ratio = 0.55
	root.add_child(top_band)

	# Each column builder adds its own panel to the band and hands back
	# the panel, so they are NOT added here as well.
	# Each column builder adds its own panel to the band and hands back
	# the panel, so they are NOT added here as well.
	_build_sale_column(top_band)
	_build_owned_column(top_band)
	_build_shop_column(top_band)

	root.add_child(_build_hand_band())
	root.add_child(_build_ladder_strip())
	root.add_child(_build_action_row())

	_refresh()


# --- The header --------------------------------------------------------------

## The header: the wordmark and the coins on the left, the blind you are
## up against in the middle, and the last round's result on the right.
##
## The blind's RULE is the most important line in the shop. It decides
## which dice are worth buying, so the player has to know what is coming
## before they spend.
func _build_header() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, HEADER_HEIGHT)
	panel.add_theme_stylebox_override("panel", UITheme.panel("dark", 10))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)

	# --- the wordmark and the money ---
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 2)
	left.custom_minimum_size = Vector2(190, 0)
	row.add_child(left)
	left.add_child(_make_wordmark())

	var coins_row := HBoxContainer.new()
	coins_row.add_theme_constant_override("separation", 6)
	_coin_icon = UITheme.make_icon("coin", 26)
	coins_row.add_child(_coin_icon)
	_coins_label = UITheme.make_label("0", 26, GOLD, true)
	coins_row.add_child(_coins_label)
	coins_row.add_child(UITheme.make_label("coins", 14, DIM))
	left.add_child(coins_row)

	row.add_child(_make_separator())

	# --- the blind ---
	var middle := VBoxContainer.new()
	middle.add_theme_constant_override("separation", 1)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(middle)

	var blind_row := HBoxContainer.new()
	blind_row.add_theme_constant_override("separation", 8)
	_blind_badge = UITheme.make_icon("blind_small", 26)
	blind_row.add_child(_blind_badge)
	_blind_label = UITheme.make_label("", 17, UITheme.CREAM, true)
	blind_row.add_child(_blind_label)
	middle.add_child(blind_row)

	_blind_rule = UITheme.make_label("", 14, UITheme.CREAM)
	_blind_rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blind_rule.custom_minimum_size = Vector2(300, 0)
	middle.add_child(_blind_rule)

	_run_info = UITheme.make_label("", 11, DIM)
	middle.add_child(_run_info)

	row.add_child(_make_separator())

	# --- what happened last round ---
	_result_panel = PanelContainer.new()
	_result_panel.add_theme_stylebox_override("panel", UITheme.card(
		Color(0.11, 0.11, 0.16), GOLD.darkened(0.45), 8, 8))
	_result_panel.custom_minimum_size = Vector2(280, 0)
	_result_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_result_panel)

	var result_box := VBoxContainer.new()
	result_box.add_theme_constant_override("separation", 1)
	_result_panel.add_child(result_box)
	result_box.add_child(UITheme.make_label("LAST ROUND", 11, GOLD.darkened(0.1), true))
	_result_label = UITheme.make_label("", 14, UITheme.CREAM, true)
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_label.custom_minimum_size = Vector2(230, 0)
	result_box.add_child(_result_label)

	return panel


## The wordmark, with the same breathing halo the main menu's title has.
func _make_wordmark() -> Control:
	var texture := UITheme.tex("shop_logo")
	if texture == null:
		var fallback := UITheme.make_label("SHOP", 40, GOLD, true)
		return fallback

	var ratio := float(texture.get_height()) / float(texture.get_width())
	var height := LOGO_WIDTH * ratio

	var holder := Control.new()
	holder.custom_minimum_size = Vector2(LOGO_WIDTH, height)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var glow := TextureRect.new()
	glow.texture = UITheme.tex("logo_glow")
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.size = Vector2(LOGO_WIDTH, height * 2.2)
	glow.position = Vector2(0, -height * 0.6)
	glow.modulate = Color(1.0, 0.82, 0.36, 0.30)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(glow)

	var logo := TextureRect.new()
	logo.texture = texture
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.size = Vector2(LOGO_WIDTH, height)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(logo)

	# The glow breathes, so the title is the one thing on screen that is
	# never quite still.
	var tween := glow.create_tween()
	tween.set_loops()
	tween.tween_property(glow, "modulate:a", 0.52, 1.9).set_trans(Tween.TRANS_SINE)
	tween.tween_property(glow, "modulate:a", 0.22, 1.9).set_trans(Tween.TRANS_SINE)

	return holder


func _make_separator() -> Control:
	var sep := VSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sep


# --- Column 1: FOR SALE ------------------------------------------------------

## The shelf. Four dice, each on its own card, with the price on the
## card so nothing has to be scrolled to or hovered to be read.
func _build_sale_column(parent: Control) -> Control:
	var column := _add_column(parent, 1.05)
	var container := column.get_parent() as PanelContainer

	var reroll := ReactiveBtn.new()
	reroll.custom_minimum_size = Vector2(92, 26)
	reroll.text = "REROLL"
	reroll.add_theme_font_size_override("font_size", 12)
	reroll.tooltip_text = "Turn to a different shelf of dice."
	reroll.pressed.connect(_on_reroll)
	_reroll_btn = reroll

	_section_bar(column, "FOR SALE", "blue", reroll)

	_sale_box = VBoxContainer.new()
	_sale_box.add_theme_constant_override("separation", 6)
	column.add_child(_sale_box)

	# The hint at the foot of the column, so the panel is never just empty
	# space below the last card.
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var hint := UITheme.make_label(
		"Prices climb every time you own another copy.", 12, DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(150, 0)
	column.add_child(hint)
	return container


## One die on the shelf: its icon, its name, what it is worth, and the
## price — all on one card, so the decision never needs a second look.
func _make_sale_card(variant_id: String) -> Control:
	var accent: Color = DiceVariants.get_accent(variant_id)
	var card := ReactiveCard.new()
	card.accent = accent
	card.base_colour = accent.darkened(0.72)
	card.custom_minimum_size = Vector2(0, 46)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# The card's face and its halo are drawn by ReactiveCard; the row
	# below is the content, which fills the middle of it.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.set_content(row)

	var icon := _die_icon(variant_id, 30)
	if icon:
		row.add_child(icon)

	var text_box := VBoxContainer.new()
	text_box.add_theme_constant_override("separation", 0)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text_box)

	var name_label := UITheme.make_label(
		DiceVariants.get_display_name(variant_id), 14, accent, true)
	text_box.add_child(name_label)
	DieCard.attach(name_label, _die_card, variant_id)

	# What the die does and what it is worth. The EV is the number the
	# player is really shopping on — a die that can score a zero is not
	# worth its face-value average.
	var display_name := DiceVariants.get_display_name(variant_id)
	var stat_name := DiceStats.get_stat_name(variant_id)
	var detail_text := "%.1f avg" % DiceStats.expected_value(variant_id)
	if stat_name.to_lower() != display_name.to_lower():
		detail_text = "%s · %s" % [stat_name, detail_text]
	var detail := UITheme.make_label(detail_text, 10, DIM)
	detail.custom_minimum_size = Vector2(90, 0)
	text_box.add_child(detail)
	detail.tooltip_text = DiceStats.get_stat_text(variant_id)
	DieCard.attach(detail, _die_card, variant_id)

	var cost := RunState.next_cost(variant_id)
	var buy_btn := ReactiveBtn.new()
	buy_btn.text = str(cost)
	buy_btn.custom_minimum_size = Vector2(52, 34)
	buy_btn.add_theme_font_size_override("font_size", 15)
	UITheme.style_button(buy_btn, "gold", 15)
	buy_btn.disabled = RunState.coins < cost
	buy_btn.tooltip_text = "Buy a %s for %d coins" % [
		DiceVariants.get_display_name(variant_id), cost]
	buy_btn.pressed.connect(_on_buy.bind(variant_id))
	row.add_child(buy_btn)
	DieCard.attach(buy_btn, _die_card, variant_id)

	return card


# --- Column 2: YOUR DICE -----------------------------------------------------

## What you own. Two columns of chips, because the collection is the
## longest list in the shop and it has to stay out of the way.
##
## Clicking a chip brings that die into the loadout; the gold button on
## its right buys another copy.
func _build_owned_column(parent: Control) -> Control:
	var column := _add_column(parent, 1.05)
	var container := column.get_parent() as PanelContainer

	_section_bar(column, "YOUR DICE", "green")

	_owned_box = GridContainer.new()
	_owned_box.columns = 2
	_owned_box.add_theme_constant_override("h_separation", 6)
	_owned_box.add_theme_constant_override("v_separation", 6)
	_owned_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_owned_box)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var hint := UITheme.make_label(
		"Click a die to bring it into the next round.", 12, DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(150, 0)
	column.add_child(hint)
	return container


## One owned die: its icon, its name and how many you have, and the
## price of another copy when the shop is still selling it.
func _make_owned_chip(variant_id: String) -> Control:
	var accent: Color = DiceVariants.get_accent(variant_id)
	var count := int(RunState.owned.get(variant_id, 0))

	var chip := ReactiveCard.new()
	chip.accent = accent
	chip.base_colour = accent.darkened(0.70)
	chip.custom_minimum_size = Vector2(0, 48)
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	chip.set_content(row)

	var icon := _die_icon(variant_id, 30)
	if icon:
		row.add_child(icon)

	# The name IS the bring button. It is the biggest target on the chip
	# and it reads as a thing you pick up.
	var text_box := VBoxContainer.new()
	text_box.add_theme_constant_override("separation", 0)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text_box)

	var bring := ReactiveBtn.new()
	bring.text = "%s ×%d" % [DiceVariants.get_display_name(variant_id), count]
	bring.add_theme_font_size_override("font_size", 13)
	bring.add_theme_color_override("font_color", accent)
	bring.add_theme_color_override("font_hover_color", UITheme.CREAM)
	bring.add_theme_color_override("font_pressed_color", UITheme.CREAM)
	# A disabled bring button still has to be READABLE. The theme's
	# disabled colour is a dark grey, which on a dark chip is a smudge.
	bring.add_theme_color_override("font_disabled_color", accent.darkened(0.18))
	_style_flat(bring)
	bring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bring.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bring.disabled = RunState.spare_count(variant_id) <= 0 \
		or RunState.loadout.size() >= RunState.LOADOUT_SIZE
	bring.tooltip_text = "Bring a %s into your loadout" % DiceVariants.get_display_name(variant_id)
	bring.pressed.connect(_on_add_to_loadout.bind(variant_id))
	text_box.add_child(bring)
	DieCard.attach(bring, _die_card, variant_id)

	# What the die actually does, under its name. It is one short word,
	# and it is the word that tells you whether the die is worth buying.
	var stat := UITheme.make_label(DiceStats.get_stat_name(variant_id), 10, DIM)
	text_box.add_child(stat)

	# Buying MORE of a die you already own. The shelf is where you find
	# NEW dice — that is what the reroll is for. Topping up a die you
	# already have is a different act, and it lives here.
	if DiceShop.is_for_sale(variant_id) \
			and DiceShop.is_in_stock(variant_id, RunState.level_index):
		var cost := RunState.next_cost(variant_id)
		var buy_btn := ReactiveBtn.new()
		buy_btn.text = str(cost)
		buy_btn.custom_minimum_size = Vector2(34, 28)
		buy_btn.add_theme_font_size_override("font_size", 12)
		UITheme.style_button(buy_btn, "gold", 12)
		buy_btn.disabled = RunState.coins < cost
		buy_btn.tooltip_text = "Buy another %s for %d coins" % [
			DiceVariants.get_display_name(variant_id), cost]
		buy_btn.pressed.connect(_on_buy.bind(variant_id))
		row.add_child(buy_btn)
		DieCard.attach(buy_btn, _die_card, variant_id)

	return chip


# --- Column 3: UPGRADES and VOUCHERS ----------------------------------------

## The things you buy once. Refined hands is a flat upgrade; the
## vouchers are the run-long rules.
func _build_shop_column(parent: Control) -> Control:
	var column := _add_column(parent, 1.0)
	var container := column.get_parent() as PanelContainer

	_section_bar(column, "UPGRADES", "gold")
	_build_refined_hands(column)

	_section_bar(column, "VOUCHERS", "purple")

	_voucher_box = VBoxContainer.new()
	_voucher_box.add_theme_constant_override("separation", 4)
	column.add_child(_voucher_box)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var hint := UITheme.make_label(
		"One-time purchases. They last the whole run.", 12, DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(150, 0)
	column.add_child(hint)
	return container


## Refined hands: one more re-throw every round, forever.
func _build_refined_hands(column: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)

	var text_box := VBoxContainer.new()
	text_box.add_theme_constant_override("separation", 0)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text_box)

	if RunState.extra_retries > 0:
		text_box.add_child(UITheme.make_label("Refined hands", 14, UITheme.GREEN, true))
		text_box.add_child(UITheme.make_label("+1 re-throw each round — owned", 11, DIM))
	else:
		text_box.add_child(UITheme.make_label("Refined hands", 14, UITheme.CREAM, true))
		text_box.add_child(UITheme.make_label("+1 re-throw each round, forever", 11, DIM))

	var buy_btn := ReactiveBtn.new()
	buy_btn.custom_minimum_size = Vector2(46, 32)
	buy_btn.add_theme_font_size_override("font_size", 14)
	UITheme.style_button(buy_btn, "gold", 14)
	if RunState.extra_retries > 0:
		buy_btn.text = "OWNED"
		buy_btn.disabled = true
	else:
		buy_btn.text = str(RunState.REFINED_HANDS_COST)
		buy_btn.disabled = not RunState.can_buy_refined_hands()
		buy_btn.tooltip_text = "One extra re-throw each round, forever"
		buy_btn.pressed.connect(_on_buy_refined_hands)
	row.add_child(buy_btn)


## A voucher row: its name, what it does, and what it costs.
func _make_voucher_row(voucher: Dictionary) -> Control:
	var voucher_id := str(voucher["id"])
	var owned := RunState.has_voucher(voucher_id)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var text_box := VBoxContainer.new()
	text_box.add_theme_constant_override("separation", 0)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text_box)

	text_box.add_child(UITheme.make_label(
		str(voucher["name"]), 13,
		UITheme.GREEN if owned else GOLD, true))
	var blurb := UITheme.make_label(str(voucher["blurb"]), 11, DIM)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(150, 0)
	text_box.add_child(blurb)

	var buy_btn := ReactiveBtn.new()
	buy_btn.custom_minimum_size = Vector2(44, 30)
	buy_btn.add_theme_font_size_override("font_size", 13)
	UITheme.style_button(buy_btn, "gold", 13)
	if owned:
		buy_btn.text = "✓"
		buy_btn.disabled = true
		buy_btn.tooltip_text = "Already owned."
	else:
		var cost := int(voucher["cost"])
		buy_btn.text = str(cost)
		buy_btn.disabled = RunState.coins < cost
		buy_btn.tooltip_text = "%s — %s" % [str(voucher["name"]), str(voucher["blurb"])]
		buy_btn.pressed.connect(_on_buy_voucher.bind(voucher_id))
	row.add_child(buy_btn)
	return row


# --- The hand band ------------------------------------------------------------

## The six dice you are bringing into the next round, as big cards.
##
## This is the shop's real decision, so it gets the biggest cards on the
## screen. Clicking a card sends that die back to your collection.
func _build_hand_band() -> Control:
	var band := VBoxContainer.new()
	band.add_theme_constant_override("separation", 4)
	band.custom_minimum_size = Vector2(0, HAND_BAND_HEIGHT)
	band.size_flags_vertical = Control.SIZE_EXPAND_FILL
	band.size_flags_stretch_ratio = 1.0

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	band.add_child(head)
	head.add_child(UITheme.make_label("BRING THESE SIX", 15, UITheme.CREAM, true))
	head.add_child(UITheme.make_label(
		"click a die to send it back", 12, DIM))

	_slot_box = HBoxContainer.new()
	_slot_box.add_theme_constant_override("separation", 8)
	_slot_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	band.add_child(_slot_box)

	return band


## One loadout slot.
##
## The card is a Button, so the whole thing is a target, and it carries
## the menu's hover treatment: it pops, it glows, and a red × appears
## over it to say what clicking will do.
func _make_slot_card(index: int) -> Control:
	var variant_id := ""
	if index < RunState.loadout.size():
		variant_id = RunState.loadout[index]
	var filled := variant_id != ""
	var accent: Color = DiceVariants.get_accent(variant_id) if filled \
		else Color(0.45, 0.45, 0.55)

	var card := ReactiveBtn.new()
	card.custom_minimum_size = Vector2(0, SLOT_HEIGHT)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.pop_scale = 1.05
	card.glow_colour = accent.lightened(0.2)
	card.glow_strength = 0.8
	# A wide, short card makes the shine band look like a bar rather
	# than a sweep, so the big cards get the glow and the pop only.
	card.shine_enabled = false
	# The slot's own face: a dark card with the die's colour as its rim,
	# so the six cards read as six DIFFERENT dice at a glance.
	_style_slot(card, accent, filled)

	if filled:
		card.tooltip_text = "%s (%s) — click to send it back" % [
			DiceVariants.get_display_name(variant_id),
			DiceStats.get_stat_name(variant_id)]
		card.pressed.connect(_on_remove_from_loadout.bind(index))
	else:
		card.tooltip_text = "Slot %d — empty" % (index + 1)

	# The card's contents. A Button is not a Container, so this child is
	# anchored to the button's rect rather than laid out by it.
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	var icon := TextureRect.new()
	if filled:
		icon.texture = DiceVariants.get_icon(variant_id)
	else:
		icon.texture = UITheme.tex("card_back")
	icon.custom_minimum_size = Vector2(76, 76)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)

	var name_label := UITheme.make_label(
		DiceVariants.get_display_name(variant_id) if filled else "empty",
		12, accent if filled else DIM, true)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name_label)

	# The × that appears on hover: it says what the click does, so the
	# card is never a trap.
	var cross := UITheme.make_label("×", 22, UITheme.RED.lightened(0.25), true)
	cross.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cross.offset_left = -26
	cross.offset_top = 2
	cross.offset_right = -6
	cross.offset_bottom = 28
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.modulate = Color(1, 1, 1, 0)
	cross.visible = filled
	card.add_child(cross)

	card.mouse_entered.connect(func() -> void:
		cross.modulate = Color(1, 1, 1, 1))
	card.mouse_exited.connect(func() -> void:
		cross.modulate = Color(1, 1, 1, 0))

	return card


# --- The ladder ---------------------------------------------------------------

## The hand ladder, on one line.
##
## The arena shows the NEXT hand up, so this is the whole list — what
## every pattern of dice is worth, and therefore what you are aiming at.
func _build_ladder_strip() -> Control:
	var strip := PanelContainer.new()
	strip.custom_minimum_size = Vector2(0, LADDER_HEIGHT)
	strip.add_theme_stylebox_override("panel", UITheme.panel("dark", 5))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	strip.add_child(row)

	var tag := UITheme.make_label("THE HANDS", 11, GOLD, true)
	row.add_child(tag)
	row.add_child(_make_separator())

	# One chip per hand rather than a wall of text: the ladder is a
	# REFERENCE the player glances at, and chips read faster than a
	# sentence.
	_hands_box = HBoxContainer.new()
	_hands_box.add_theme_constant_override("separation", 4)
	row.add_child(_hands_box)

	return strip


# --- The action row -----------------------------------------------------------

## The bottom row: how your loadout is expected to score against the
## target, then PLAY.
func _build_action_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size = Vector2(0, ACTION_HEIGHT)

	var score_box := VBoxContainer.new()
	score_box.add_theme_constant_override("separation", 2)
	score_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(score_box)

	var score_head := HBoxContainer.new()
	score_head.add_theme_constant_override("separation", 8)
	score_box.add_child(score_head)
	_score_label = UITheme.make_label("EXPECTED 0", 12, UITheme.CREAM, true)
	score_head.add_child(_score_label)
	_target_label = UITheme.make_label("TARGET 0", 12, DIM)
	score_head.add_child(_target_label)

	# The bar: your loadout's expected score against the target. It is
	# the one number that says whether the dice you are bringing are
	# worth their price, and a bar says it faster than two numbers do.
	_score_bar = ProgressBar.new()
	_score_bar.custom_minimum_size = Vector2(0, 12)
	_score_bar.show_percentage = false
	_score_bar.min_value = 0
	_score_bar.max_value = 100
	_score_bar.value = 0
	_style_bar(_score_bar, UITheme.GOLD)
	score_box.add_child(_score_bar)

	_start_btn = ReactiveBtn.new()
	_start_btn.custom_minimum_size = Vector2(270, ACTION_HEIGHT)
	_start_btn.add_theme_font_size_override("font_size", 20)
	UITheme.style_button(_start_btn, "gold", 20)
	_start_btn.pressed.connect(_on_start_round)
	row.add_child(_start_btn)

	var reset_btn := ReactiveBtn.new()
	reset_btn.text = "RESET"
	reset_btn.custom_minimum_size = Vector2(104, 40)
	reset_btn.add_theme_font_size_override("font_size", 13)
	UITheme.style_button(reset_btn, "dark", 13, UITheme.CREAM)
	reset_btn.tooltip_text = "Throw the whole run away and start again."
	reset_btn.pressed.connect(_on_reset_progress)
	row.add_child(reset_btn)

	return row


# --- Shared builders ----------------------------------------------------------

## A dark column with an inner vbox. The returned vbox is where the
## column's content goes; the panel around it fills the column's height.
func _add_column(parent: Control, ratio: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.panel("dark", 10))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = ratio
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)
	return vbox


## A coloured header bar with a title, and optionally a control on the
## right.
##
## The section's COLOUR goes in a header bar rather than tinting the
## whole panel. A coloured panel behind the rows would swallow the die
## names — those are printed in each die's own accent, and a saturated
## accent on a saturated panel is unreadable.
func _section_bar(parent: Control, title_text: String, kind: String,
		extra: Control = null) -> Control:
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UITheme.panel(kind, 6))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	header.add_child(row)

	row.add_child(UITheme.make_label(title_text, 15, UITheme.CREAM, true))
	if extra != null:
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
		row.add_child(extra)
	parent.add_child(header)
	return header


## One chip on the hand ladder: the hand's name and what it is worth.
func _make_hand_chip(entry: Dictionary) -> Control:
	var chip := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.15, 0.21)
	style.border_color = UITheme.GOLD.darkened(0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(3)
	chip.add_theme_stylebox_override("panel", style)

	var label := UITheme.make_label(
		"%s ×%d" % [str(entry["name"]), int(entry["mult"])], 10, UITheme.CREAM)
	chip.add_child(label)
	return chip


## A button with no face of its own — just the text, which lights up when
## the mouse lands on it. Used for the die names in YOUR DICE.
func _style_flat(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.set_content_margin_all(3)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(1, 1, 1, 0.10)
	hover.set_content_margin_all(3)
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(1, 1, 1, 0.18)
	pressed.set_content_margin_all(3)
	# A disabled flat button stays flat: the theme's grey box would put
	# a slab of dead grey over every chip in YOUR DICE.
	var disabled := StyleBoxFlat.new()
	disabled.bg_color = Color(0, 0, 0, 0)
	disabled.set_content_margin_all(3)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_stylebox_override("disabled", disabled)


## A loadout card's face: a dark card with the die's colour as its rim.
func _style_slot(card: Button, accent: Color, filled: bool) -> void:
	var bg := accent.darkened(0.82) if filled else Color(0.07, 0.07, 0.10)
	var border := accent.darkened(0.45) if filled else Color(0.22, 0.22, 0.28)
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(8)
	normal.set_content_margin_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.10)
	hover.border_color = accent
	card.add_theme_stylebox_override("normal", normal)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", hover)
	card.add_theme_stylebox_override("focus", hover)
	card.add_theme_stylebox_override("disabled", normal)


## The score bar's faces.
func _style_bar(bar: ProgressBar, colour: Color) -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.05, 0.05, 0.08)
	background.border_color = Color(0.22, 0.22, 0.28)
	background.set_border_width_all(1)
	background.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = colour
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)


## A die's pixel-art icon for a row.
##
## Returns null if the artwork is missing, so a missing file leaves a gap
## in the row rather than breaking it. The icon takes mouse events so
## hovering it opens the same card as hovering the name.
func _die_icon(variant_id: String, size_px: int = 32) -> TextureRect:
	var texture := DiceVariants.get_icon(variant_id)
	if texture == null:
		return null
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = Vector2(size_px, size_px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# Pixel art must not be blurred.
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	DieCard.attach(rect, _die_card, variant_id)
	return rect


# --- Refresh: redraw every list from RunState ---------------------------------

func _refresh() -> void:
	# The coin is a separate icon next to this label, so the label itself
	# is just the number — "Coins: 420" under a coin would say it twice.
	_coins_label.text = str(RunState.coins)
	_refresh_coins()
	_refresh_blind()
	_refresh_result()
	_refresh_catalog()
	_refresh_collection()
	_refresh_loadout()
	_refresh_reroll()
	_refresh_vouchers()
	_refresh_hands()
	_refresh_score()


## The money changed: spring the counter and float the difference away
## from it.
func _refresh_coins() -> void:
	if _last_coins < 0:
		_last_coins = RunState.coins
		return
	var delta := RunState.coins - _last_coins
	_last_coins = RunState.coins
	if delta == 0:
		return

	# The counter pops, so the eye catches that something happened.
	var tween := _coins_label.create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_coins_label, "scale", Vector2(1.25, 1.25), 0.12)
	tween.tween_property(_coins_label, "scale", Vector2(1, 1), 0.22)

	_spawn_coin_popup(delta)


## A number that rises off the coin counter and fades — the cheapest
## possible "you spent 8" and "you earned 32".
func _spawn_coin_popup(delta: int) -> void:
	var label := UITheme.make_label(
		("%+d" % delta), 20, UITheme.RED.lightened(0.25) if delta < 0 else UITheme.GREEN,
		true)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 200
	add_child(label)

	var origin := _coin_icon.get_global_rect().get_center()
	label.position = origin - Vector2(20, 12)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 34.0, 0.9) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.9).set_delay(0.25)
	tween.chain().tween_callback(label.queue_free)


## The reroll button: what it costs and whether it is affordable.
func _refresh_reroll() -> void:
	if _reroll_btn == null:
		return
	var cost := RunState.reroll_cost()
	_reroll_btn.text = "REROLL %d" % cost
	_reroll_btn.disabled = not RunState.can_reroll()
	_reroll_btn.tooltip_text = "Turn to a different shelf of dice."
	if RunState.has_voucher("deep_pockets"):
		_reroll_btn.tooltip_text = "Turn to a different shelf of dice. DEEP POCKETS takes %d coins off every reroll." % DiceShop.DEEP_POCKETS_DISCOUNT


## The voucher rows, rebuilt every refresh.
func _refresh_vouchers() -> void:
	if _voucher_box == null:
		return
	for child in _voucher_box.get_children():
		child.queue_free()
	for voucher in RunState.VOUCHERS:
		_voucher_box.add_child(_make_voucher_row(voucher))


## The hand ladder, on one line.
func _refresh_hands() -> void:
	if _hands_box == null:
		return
	for child in _hands_box.get_children():
		child.queue_free()
	for entry in DiceHands.ladder():
		_hands_box.add_child(_make_hand_chip(entry))


## The "what's next" line. Without the blind's rule in front of the player,
## buying a die is a coin-flip rather than a decision.
func _refresh_blind() -> void:
	# The badge is the blind's KIND, coloured. Every level holds three
	# blinds in the order Small, Big, Boss, so the blind's index in the
	# level IS the kind.
	_blind_badge.texture = UITheme.blind_badge_texture(RunState.blind_index)
	var blind_colour := UITheme.blind_colour(RunState.blind_index)
	if RunState.run_complete:
		_blind_label.text = "TABLE CLEARED"
		_blind_label.add_theme_color_override("font_color", UITheme.GOLD)
		_blind_rule.text = "Every blind beaten. Start a new run below."
		_run_info.text = ""
		if _start_btn:
			_start_btn.text = "START A NEW RUN"
		return
	if _start_btn:
		_start_btn.text = "START BLIND %d / %d" % [RunState.blind_number(), RunState.total_blinds()]
	_blind_label.text = RunState.current_blind_name()
	_blind_label.add_theme_color_override("font_color", blind_colour.lightened(0.45))
	_blind_rule.text = RunState.current_blind_summary()
	_run_info.text = "BLIND %d / %d   ·   TARGET %d   ·   %d RE-THROWS   ·   %s" % [
		RunState.blind_number(),
		RunState.total_blinds(),
		RunState.current_target(),
		RunState.retries_per_round(),
		RunState.current_level_name().to_upper(),
	]


func _refresh_result() -> void:
	# The arena writes the last round's outcome onto RunState when the
	# round ends. A brand-new run has nothing to report.
	if RunState.last_round_target <= 0:
		_result_label.text = "Your first blind. Good luck."
		_result_label.add_theme_color_override("font_color", UITheme.DIM)
		_result_panel.add_theme_stylebox_override("panel", UITheme.card(
			Color(0.11, 0.11, 0.16), GOLD.darkened(0.45), 8, 8))
		return
	var cleared := RunState.last_round_cleared
	if cleared:
		# Name the hand it was won with: "cleared with a FULL HOUSE" is a
		# better report than a number on its own.
		var hand_name := DiceHands.display_name(RunState.last_round_hand)
		_result_label.text = "Cleared %s\n%d / %d   (%s)   +%d coins" % [
			RunState.last_blind_name,
			RunState.last_round_score,
			RunState.last_round_target,
			hand_name,
			RunState.last_round_payout,
		]
		_result_label.add_theme_color_override("font_color", UITheme.GREEN.lightened(0.25))
		_result_panel.add_theme_stylebox_override("panel", UITheme.card(
			Color(0.10, 0.16, 0.12), UITheme.GREEN.darkened(0.3), 8, 8))
	else:
		_result_label.text = "Short by %d on %s\nNo payout — spend and try again." % [
			RunState.last_round_target - RunState.last_round_score,
			RunState.last_blind_name,
		]
		_result_label.add_theme_color_override("font_color", UITheme.RED.lightened(0.3))
		_result_panel.add_theme_stylebox_override("panel", UITheme.card(
			Color(0.17, 0.10, 0.12), UITheme.RED.darkened(0.35), 8, 8))


func _refresh_catalog() -> void:
	for child in _sale_box.get_children():
		child.queue_free()

	# The shelf, not the whole pool: a reroll turns to a different slice of
	# the level's dice, so what is on sale is a decision.
	for variant_id in RunState.current_stock():
		_sale_box.add_child(_make_sale_card(variant_id))


func _refresh_collection() -> void:
	for child in _owned_box.get_children():
		child.queue_free()

	var owned_ids: Array[String] = []
	for key in RunState.owned.keys():
		owned_ids.append(str(key))
	owned_ids.sort()

	if owned_ids.is_empty():
		var empty := UITheme.make_label("You don't own any dice yet.", 13, DIM)
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_owned_box.add_child(empty)
		return

	for variant_id in owned_ids:
		_owned_box.add_child(_make_owned_chip(variant_id))


func _refresh_loadout() -> void:
	for child in _slot_box.get_children():
		child.queue_free()

	for i in RunState.LOADOUT_SIZE:
		_slot_box.add_child(_make_slot_card(i))


## The expected score against the target, as a bar.
##
## The bar's fill is gold while you are short of the target and green
## when you are past it, so the state of the build is readable at a
## glance rather than by doing arithmetic.
func _refresh_score() -> void:
	var ev := RunState.loadout_expected_value()
	var target := maxi(1, RunState.current_target())
	_score_label.text = "EXPECTED %d" % int(round(ev))
	_target_label.text = "TARGET %d" % target

	var ratio := clampf(ev / float(target), 0.0, 1.0)
	_score_bar.max_value = 100.0
	_score_bar.value = 0.0

	var colour := UITheme.GOLD
	if ev >= float(target):
		colour = UITheme.GREEN
	_style_bar(_score_bar, colour)

	# The bar slides to its new value rather than jumping, so a change in
	# the loadout is something you SEE happen.
	var tween := _score_bar.create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_score_bar, "value", ratio * 100.0, 0.5)


# --- Handlers ------------------------------------------------------------------

func _on_buy(variant_id: String) -> void:
	if RunState.buy_die(variant_id):
		RunState.save_game()
	_refresh()


func _on_buy_refined_hands() -> void:
	if RunState.buy_refined_hands():
		RunState.save_game()
	_refresh()


## Turn to a different shelf of dice.
func _on_reroll() -> void:
	if RunState.reroll_stock():
		RunState.save_game()
	_refresh()


## Buy a voucher — a one-time permanent upgrade for the run.
func _on_buy_voucher(voucher_id: String) -> void:
	if RunState.buy_voucher(voucher_id):
		RunState.save_game()
	_refresh()


func _on_add_to_loadout(variant_id: String) -> void:
	if RunState.add_to_loadout(variant_id):
		RunState.save_game()
	_refresh()


func _on_remove_from_loadout(index: int) -> void:
	if RunState.remove_from_loadout(index):
		RunState.save_game()
	_refresh()


func _on_start_round() -> void:
	# A finished run starts over rather than replaying the last blind.
	if RunState.run_complete:
		RunState.reset_progress()
	else:
		RunState.save_game()
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_reset_progress() -> void:
	RunState.reset_progress()
	_refresh()
