extends Control
## The shop — the hub between rounds.
##
## Three things happen here:
##
##   1. The round that just ended gets reported (score vs target, payout).
##   2. Coins buy new dice.
##   3. The player picks which six dice to bring into the arena next round.
##
## (3) is the actual point of the whole economy. Owning a great die is
## worthless if you can't bring it — so the loadout is the strategic choice,
## and the shop is where you make it.

const DiceShop = preload("res://dice_shop.gd")
const DiceStats = preload("res://dice_stats.gd")
const DiceVariants = preload("res://dice_variants.gd")
const DiceHands = preload("res://dice_hands.gd")
const DieCard = preload("res://die_card.gd")
const UITheme = preload("res://ui_theme.gd")

const GAME_SCENE := "res://World.tscn"
const SHOP_TITLE := "SHOP"

# Layout constants — the shop is built in code, same as the main menu.
const PANEL_BG := Color(0.08, 0.08, 0.12, 0.85)
const PANEL_CORNER_RADIUS := 8
const PANEL_PADDING := 16
const COLUMN_WIDTH := 380
const GOLD := Color(1, 0.85, 0.2)
const DIM := Color(1, 1, 1, 0.55)

# The background. It is rebuilt with the shop, so it is kept by reference
# rather than by type — the old code skipped ColorRect children when
# clearing, and the felt is a TextureRect now.
var _background: TextureRect

var _coins_label: Label
var _round_label: Label
var _blind_label: Label
var _result_label: Label
var _catalog_box: VBoxContainer
var _collection_box: VBoxContainer
var _loadout_box: VBoxContainer
var _loadout_summary: Label
var _start_btn: Button
## The reroll button in the FOR SALE header. Kept so its price and its
## enabled state can be refreshed without rebuilding the whole shop.
var _reroll_btn: Button
## The voucher rows, rebuilt on every refresh.
var _voucher_box: VBoxContainer
## The one-line hand ladder, so the player can see what they are aiming at.
var _hands_label: Label
## The badge beside the "next blind" line. Swapped for the small/big/boss
## artwork depending on which kind of blind is coming.
var _blind_badge: TextureRect
## The one hover card, shared by every die on this screen.
var _die_card: Control
## The VBox inside the section panel that was built last. A PanelContainer is
## a Container, so it lays every child out into the SAME rect — adding a
## second child to it draws the two on top of each other. Content therefore
## goes into the panel's own VBox, not into the panel.
var _section_content: VBoxContainer


func _ready() -> void:
	# The pixel font and the gold buttons come from the shared theme, so
	# the shop reads as the same game as the arena and the menu.
	theme = UITheme.build_theme()
	_build_background()
	_build_shop()


## The shop's floor: a patterned felt, tiled across the whole screen.
func _build_background() -> void:
	_background = UITheme.make_background()
	add_child(_background)


# Rebuild the whole shop. Called on _ready and after every purchase or
# loadout change, so the displayed numbers are never stale.
func _build_shop() -> void:
	for child in get_children():
		if child == _background:
			continue
		child.queue_free()

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)

	# One hover card, shared by every die on this screen. It is populated
	# on hover, so it always describes the die as it is right now.
	_die_card = DieCard.new()
	add_child(_die_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)

	# --- Header -------------------------------------------------------------
	# The title sits on a gold plaque rather than floating as loose text,
	# which is the Balatro trick: the framing IS the decoration.
	var title_plaque := UITheme.make_title(SHOP_TITLE, 44)
	vbox.add_child(title_plaque)

	# The money gets a coin in front of it, so it reads as coins and not as
	# a number someone has to interpret.
	var coins_row := HBoxContainer.new()
	coins_row.alignment = BoxContainer.ALIGNMENT_CENTER
	coins_row.add_theme_constant_override("separation", 8)
	coins_row.add_child(UITheme.make_icon("coin", 28))
	_coins_label = UITheme.make_label("", 28, UITheme.GOLD, true)
	coins_row.add_child(_coins_label)
	vbox.add_child(coins_row)

	_round_label = UITheme.make_label("", 16, UITheme.DIM)
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_round_label)

	# The blind you are about to play, and what its rule does to a
	# landing. This is the most important line in the shop: the rule is
	# what decides which dice are worth buying, so the player has to know
	# what is coming before they spend. The badge beside it is coloured by
	# blind KIND — small, big or boss — so you can see at a glance whether
	# the next thing you're up against is the big one.
	var _blind_row := HBoxContainer.new()
	_blind_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_blind_row.add_theme_constant_override("separation", 10)
	_blind_row.add_child(UITheme.make_label("NEXT BLIND", 15, UITheme.DIM))
	_blind_badge = UITheme.make_icon("blind_small", 24)
	_blind_row.add_child(_blind_badge)
	_blind_label = UITheme.make_label("", 17, UITheme.CREAM, true)
	_blind_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blind_row.add_child(_blind_label)
	vbox.add_child(_blind_row)

	_result_label = UITheme.make_label("", 18, UITheme.CREAM, true)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_result_label)

	# A gold rule under the header, to separate the shop's title block
	# from its contents.
	vbox.add_child(UITheme.make_rule())

	# --- Two columns: what's for sale | what you own & bring ---------------
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(columns)

	# Column 1 — the catalog, with the reroll button in its header.
	var reroll_btn := Button.new()
	_reroll_btn = reroll_btn
	reroll_btn.text = "REROLL"
	reroll_btn.custom_minimum_size = Vector2(112, 30)
	UITheme.style_button(reroll_btn, "gold", 13)
	reroll_btn.tooltip_text = "Turn to a different shelf of dice"
	reroll_btn.pressed.connect(_on_reroll)
	var catalog_panel := _make_section_panel("FOR SALE", "blue", reroll_btn)
	columns.add_child(catalog_panel)
	_catalog_box = VBoxContainer.new()
	_catalog_box.add_theme_constant_override("separation", 8)
	_section_content.add_child(_catalog_box)

	# Column 2 — collection + loadout.
	var right_column := VBoxContainer.new()
	right_column.add_theme_constant_override("separation", 20)
	right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right_column)

	var collection_panel := _make_section_panel("YOUR DICE", "green")
	right_column.add_child(collection_panel)
	_collection_box = VBoxContainer.new()
	_collection_box.add_theme_constant_override("separation", 8)
	_section_content.add_child(_collection_box)

	var loadout_panel := _make_section_panel("BRING THESE SIX", "purple")
	right_column.add_child(loadout_panel)
	_loadout_box = VBoxContainer.new()
	_loadout_box.add_theme_constant_override("separation", 6)
	_section_content.add_child(_loadout_box)

	_loadout_summary = UITheme.make_label("", 14, UITheme.DIM)
	_section_content.add_child(_loadout_summary)

	# --- Footer: upgrades + start button ------------------------------------
	var upgrades := _make_section_panel("UPGRADES", "gold")
	vbox.add_child(upgrades)
	_build_upgrades(upgrades)

	var start_row := HBoxContainer.new()
	start_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(start_row)

	var start_btn := Button.new()
	_start_btn = start_btn
	start_btn.text = "START BLIND %d / %d" % [RunState.blind_number(), RunState.total_blinds()]
	start_btn.custom_minimum_size = Vector2(360, 60)
	UITheme.style_button(start_btn, "gold", 22)
	start_btn.pressed.connect(_on_start_round)
	start_row.add_child(start_btn)

	var reset_btn := Button.new()
	reset_btn.text = "RESET PROGRESS"
	reset_btn.custom_minimum_size = Vector2(180, 44)
	UITheme.style_button(reset_btn, "dark", 13, UITheme.CREAM)
	reset_btn.pressed.connect(_on_reset_progress)
	start_row.add_child(reset_btn)

	_refresh()


# --- Section panel helper -----------------------------------------------------

func _make_section_panel(title_text: String, kind: String = "blue",
		header_extra: Control = null) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(COLUMN_WIDTH, 0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UITheme.panel("dark", PANEL_PADDING))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	# The section's COLOUR goes in a header bar rather than tinting the
	# whole panel. A coloured panel behind the rows would swallow the die
	# names — those are printed in each die's own accent, and a saturated
	# accent on a saturated panel is unreadable.
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UITheme.panel(kind, 8))
	# The header can hold a control next to the title — the FOR SALE
	# section puts the reroll button there.
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	var title := UITheme.make_label(title_text, 18, UITheme.CREAM, true)
	header_row.add_child(title)
	if header_extra != null:
		header_row.add_child(header_extra)
	header.add_child(header_row)
	vbox.add_child(header)

	_section_content = vbox
	return panel


# --- Refresh: redraw every list from RunState ---------------------------------

func _refresh() -> void:
	# The coin is a separate icon next to this label, so the label itself
	# is just the number — "Coins: 420" under a coin would say it twice.
	_coins_label.text = str(RunState.coins)
	_round_label.text = "%s  ·  Blind %d / %d  ·  target %d  ·  %d re-throws" % [
		RunState.current_level_name(),
		RunState.blind_number(),
		RunState.total_blinds(),
		RunState.current_target(),
		RunState.retries_per_round(),
	]
	_refresh_blind()
	_refresh_result()
	_refresh_catalog()
	_refresh_collection()
	_refresh_loadout()
	_refresh_reroll()
	_refresh_vouchers()
	_refresh_hands()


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


func _make_voucher_row(voucher: Dictionary) -> Control:
	var voucher_id := str(voucher["id"])
	var owned := RunState.has_voucher(voucher_id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var name_label := UITheme.make_label(
		str(voucher["name"]), 16,
		UITheme.CREAM if owned else UITheme.GOLD, true
	)
	name_label.custom_minimum_size = Vector2(150, 0)
	row.add_child(name_label)

	var blurb := UITheme.make_label(str(voucher["blurb"]), 13, UITheme.DIM)
	blurb.custom_minimum_size = Vector2(320, 0)
	row.add_child(blurb)

	var buy_btn := Button.new()
	buy_btn.custom_minimum_size = Vector2(96, 32)
	if owned:
		buy_btn.text = "OWNED"
		buy_btn.disabled = true
	else:
		var cost := int(voucher["cost"])
		buy_btn.text = "%d" % cost
		buy_btn.disabled = RunState.coins < cost
		buy_btn.tooltip_text = str(voucher["blurb"])
		buy_btn.pressed.connect(_on_buy_voucher.bind(voucher_id))
	UITheme.style_button(buy_btn, "gold", 14)
	row.add_child(buy_btn)
	return row


## The hand ladder, on one line.
func _refresh_hands() -> void:
	if _hands_label == null:
		return
	var parts: Array[String] = []
	for entry in DiceHands.ladder():
		parts.append("%s x%d" % [str(entry["name"]), int(entry["mult"])])
	_hands_label.text = "THE HANDS — what your dice are worth:   " + "   ·   ".join(parts)


## The "what's next" line. Without the blind's rule in front of the player,
## buying a die is a coin-flip rather than a decision.
func _refresh_blind() -> void:
	# The badge is the blind's KIND, coloured. Every level holds three
	# blinds in the order Small, Big, Boss, so the blind's index in the
	# level IS the kind.
	_blind_badge.texture = UITheme.blind_badge_texture(RunState.blind_index)
	var blind_colour := UITheme.blind_colour(RunState.blind_index)
	if RunState.run_complete:
		_blind_label.text = "TABLE CLEARED — every blind beaten. Start a new run below."
		_blind_label.add_theme_color_override("font_color", UITheme.GOLD)
		if _start_btn:
			_start_btn.text = "START A NEW RUN"
		return
	if _start_btn:
		_start_btn.text = "START BLIND %d / %d" % [RunState.blind_number(), RunState.total_blinds()]
	_blind_label.text = "%s — %s\n%s" % [
		RunState.current_level_name(),
		RunState.current_blind_name(),
		RunState.current_blind_summary(),
	]
	_blind_label.add_theme_color_override("font_color", blind_colour.lightened(0.45))


func _refresh_result() -> void:
	# The arena writes the last round's outcome onto RunState when the
	# round ends. A brand-new run has nothing to report.
	if RunState.last_round_target <= 0:
		_result_label.text = "Your first blind. Good luck."
		_result_label.add_theme_color_override("font_color", UITheme.DIM)
		return
	var cleared := RunState.last_round_cleared
	if cleared:
		# Name the hand it was won with: "cleared with a FULL HOUSE" is a
		# better report than a number on its own.
		var hand_name := DiceHands.display_name(RunState.last_round_hand)
		_result_label.text = "Cleared %s: %d / %d   (%s)   (+%d coins)" % [
			RunState.last_blind_name,
			RunState.last_round_score,
			RunState.last_round_target,
			hand_name,
			RunState.last_round_payout,
		]
		_result_label.add_theme_color_override("font_color", UITheme.GREEN.lightened(0.25))
	else:
		_result_label.text = (
			"Short by %d on %s — no payout. Same blind: spend what you have and try again."
			% [RunState.last_round_target - RunState.last_round_score, RunState.last_blind_name]
		)
		_result_label.add_theme_color_override("font_color", UITheme.RED.lightened(0.3))


func _refresh_catalog() -> void:
	for child in _catalog_box.get_children():
		child.queue_free()

	# The shelf, not the whole pool: a reroll turns to a different slice of
	# the level's dice, so what is on sale is a decision.
	for variant_id in RunState.current_stock():
		_catalog_box.add_child(_make_catalog_row(variant_id))


## A die's pixel-art icon for a row.
##
## Returns null if the artwork is missing, so a missing file leaves a gap in
## the row rather than breaking it. The icon takes mouse events so hovering
## it opens the same card as hovering the name.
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


func _make_catalog_row(variant_id: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var icon := _die_icon(variant_id)
	if icon:
		row.add_child(icon)

	var name_label := Label.new()
	name_label.text = DiceVariants.get_display_name(variant_id)
	name_label.custom_minimum_size = Vector2(78, 0)
	name_label.add_theme_font_size_override("font_size", 16)
	name_label.add_theme_color_override("font_color", DiceVariants.get_accent(variant_id))
	row.add_child(name_label)
	DieCard.attach(name_label, _die_card, variant_id)
	# Show what the die actually does and what it's worth. The EV is the
	# number the player is really shopping on — a die that can score a 0
	# isn't worth its face-value average.
	#
	# The build dice are named after their own ability (a Quorum die is a
	# "Quorum"), so repeating the name twice is just noise — the hover card
	# has the full rule.
	var display_name := DiceVariants.get_display_name(variant_id)
	var stat_name := DiceStats.get_stat_name(variant_id)
	var detail_text := "avg %.1f" % DiceStats.expected_value(variant_id)
	if stat_name.to_lower() != display_name.to_lower():
		detail_text = "%s  ·  %s" % [stat_name, detail_text]
	var detail := Label.new()
	detail.text = detail_text
	detail.custom_minimum_size = Vector2(150, 0)
	detail.add_theme_font_size_override("font_size", 13)
	detail.add_theme_color_override("font_color", DIM)
	detail.tooltip_text = DiceStats.get_stat_text(variant_id)
	row.add_child(detail)
	DieCard.attach(detail, _die_card, variant_id)

	var cost := RunState.next_cost(variant_id)
	var buy_btn := Button.new()
	buy_btn.text = "%d" % cost
	buy_btn.custom_minimum_size = Vector2(78, 36)
	UITheme.style_button(buy_btn, "gold", 15)
	buy_btn.disabled = RunState.coins < cost
	buy_btn.tooltip_text = "Buy a %s" % DiceVariants.get_display_name(variant_id)
	buy_btn.pressed.connect(_on_buy.bind(variant_id))
	row.add_child(buy_btn)
	DieCard.attach(buy_btn, _die_card, variant_id)

	return _wrap_row(row, variant_id)


## Put a row on its own card.
##
## Each card is tinted with the die's own accent, so the shop reads as a
## rack of colourful boosters rather than a spreadsheet. The tint is dark
## on purpose — the die's name is printed in that same accent, and a
## saturated accent on a saturated card is unreadable.
func _wrap_row(row: Control, variant_id: String) -> PanelContainer:
	var accent: Color = DiceVariants.get_accent(variant_id)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.card(
		accent.darkened(0.72), accent.darkened(0.35), 6, 6))
	# ONE child only — a PanelContainer lays every child into the same
	# rect, so a second child would draw on top of the first.
	card.add_child(row)
	return card


func _refresh_collection() -> void:
	for child in _collection_box.get_children():
		child.queue_free()

	var owned_ids: Array[String] = []
	for key in RunState.owned.keys():
		owned_ids.append(str(key))
	owned_ids.sort()

	if owned_ids.is_empty():
		var empty := Label.new()
		empty.text = "You don't own any dice yet."
		empty.add_theme_font_size_override("font_size", 14)
		empty.add_theme_color_override("font_color", DIM)
		_collection_box.add_child(empty)
		return

	for variant_id in owned_ids:
		_collection_box.add_child(_make_collection_row(variant_id))


func _make_collection_row(variant_id: String) -> Control:
	var count := int(RunState.owned.get(variant_id, 0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var icon := _die_icon(variant_id)
	if icon:
		row.add_child(icon)

	var name_label := Label.new()
	name_label.text = "%s  ×%d" % [
		DiceVariants.get_display_name(variant_id), count
	]
	name_label.custom_minimum_size = Vector2(130, 0)
	name_label.add_theme_font_size_override("font_size", 16)
	name_label.add_theme_color_override("font_color", DiceVariants.get_accent(variant_id))
	row.add_child(name_label)
	DieCard.attach(name_label, _die_card, variant_id)

	var spare := RunState.spare_count(variant_id)
	var add_btn := Button.new()
	add_btn.text = "BRING"
	add_btn.custom_minimum_size = Vector2(88, 32)
	UITheme.style_button(add_btn, "green", 13)
	add_btn.disabled = spare <= 0 or RunState.loadout.size() >= RunState.LOADOUT_SIZE
	add_btn.tooltip_text = "Add a %s to your loadout" % DiceVariants.get_display_name(variant_id)
	add_btn.pressed.connect(_on_add_to_loadout.bind(variant_id))
	row.add_child(add_btn)
	DieCard.attach(add_btn, _die_card, variant_id)

	# Buying MORE of a die you already own.
	#
	# The shelf is where you find NEW dice — that is what the reroll is
	# for. Topping up a die you already have is a different act, and it
	# lives here in your collection rather than on the shop shelf, because
	# you already know what it does.
	if DiceShop.is_for_sale(variant_id) \
			and DiceShop.is_in_stock(variant_id, RunState.level_index):
		var cost := RunState.next_cost(variant_id)
		var buy_btn := Button.new()
		buy_btn.text = "BUY %d" % cost
		buy_btn.custom_minimum_size = Vector2(92, 32)
		UITheme.style_button(buy_btn, "gold", 13)
		buy_btn.disabled = RunState.coins < cost
		buy_btn.tooltip_text = "Buy another %s" % DiceVariants.get_display_name(variant_id)
		buy_btn.pressed.connect(_on_buy.bind(variant_id))
		row.add_child(buy_btn)
		DieCard.attach(buy_btn, _die_card, variant_id)

	return _wrap_row(row, variant_id)


func _refresh_loadout() -> void:
	for child in _loadout_box.get_children():
		child.queue_free()

	for i in RunState.LOADOUT_SIZE:
		_loadout_box.add_child(_make_loadout_row(i))

	var ev := RunState.loadout_expected_value()
	_loadout_summary.text = "Expected round score: %.1f  (target %d)" % [
		ev, RunState.current_target()
	]


func _make_loadout_row(index: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var slot_label := Label.new()
	slot_label.text = "Slot %d" % (index + 1)
	slot_label.custom_minimum_size = Vector2(50, 0)
	slot_label.add_theme_font_size_override("font_size", 14)
	slot_label.add_theme_color_override("font_color", UITheme.DIM)
	row.add_child(slot_label)

	var variant_id := ""
	if index < RunState.loadout.size():
		variant_id = RunState.loadout[index]

	# An empty slot shows the back of a card, the way Balatro shows an
	# empty slot in your hand. It says "something goes here" at a glance.
	if variant_id == "":
		var back := UITheme.make_icon("card_back", 34)
		row.add_child(back)

	var die_label := Label.new()
	if variant_id == "":
		die_label.text = "— empty —"
		die_label.add_theme_color_override("font_color", UITheme.DIM)
	else:
		die_label.text = "%s  (%s)" % [
			DiceVariants.get_display_name(variant_id),
			DiceStats.get_stat_name(variant_id),
		]
		die_label.add_theme_color_override("font_color", DiceVariants.get_accent(variant_id))
	die_label.custom_minimum_size = Vector2(168, 0)
	die_label.add_theme_font_size_override("font_size", 16)
	row.add_child(die_label)
	if variant_id != "":
		DieCard.attach(die_label, _die_card, variant_id)
		var icon := _die_icon(variant_id)
		if icon:
			# The icon has to be a child of the row BEFORE it can be moved
			# within it — move_child on a node that isn't a child yet is an
			# error, and the icon silently never appears.
			row.add_child(icon)
			row.move_child(icon, 1)

	var remove_btn := Button.new()
	remove_btn.text = "REMOVE"
	remove_btn.custom_minimum_size = Vector2(96, 32)
	UITheme.style_button(remove_btn, "red", 13)
	remove_btn.disabled = variant_id == ""
	remove_btn.pressed.connect(_on_remove_from_loadout.bind(index))
	row.add_child(remove_btn)

	return _wrap_row(row, variant_id)


func _build_upgrades(panel: PanelContainer) -> void:
	var vbox := panel.get_child(0) as VBoxContainer

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	var label := Label.new()
	if RunState.extra_retries > 0:
		label.text = "Refined hands: +1 re-throw per round (owned)"
	else:
		label.text = "Refined hands: +1 re-throw per round"
	label.custom_minimum_size = Vector2(260, 0)
	label.add_theme_font_size_override("font_size", 16)
	row.add_child(label)

	var buy_btn := Button.new()
	buy_btn.text = "%d" % RunState.REFINED_HANDS_COST
	buy_btn.custom_minimum_size = Vector2(96, 36)
	UITheme.style_button(buy_btn, "gold", 15)
	buy_btn.disabled = not RunState.can_buy_refined_hands()
	buy_btn.tooltip_text = "One extra re-throw each round, forever"
	buy_btn.pressed.connect(_on_buy_refined_hands)
	row.add_child(buy_btn)

	# --- Vouchers ------------------------------------------------------------
	# One-time permanent upgrades for the run. Balatro's vouchers: a short
	# list of rules that change everything, bought once and kept for the
	# rest of the run, so buying one is a decision about which run you
	# want to have.
	var voucher_header := PanelContainer.new()
	voucher_header.add_theme_stylebox_override("panel", UITheme.panel("purple", 8))
	var voucher_title := UITheme.make_label(
		"VOUCHERS — ONE-TIME, FOR THE WHOLE RUN", 16, UITheme.CREAM, true
	)
	voucher_header.add_child(voucher_title)
	vbox.add_child(voucher_header)

	_voucher_box = VBoxContainer.new()
	_voucher_box.add_theme_constant_override("separation", 6)
	vbox.add_child(_voucher_box)

	# The hand ladder, in one line. The arena shows the NEXT hand up, so
	# this is the whole list — what every pattern of dice is worth.
	_hands_label = UITheme.make_label("", 13, UITheme.DIM)
	_hands_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_hands_label)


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
