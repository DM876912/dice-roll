extends Control
## The main menu — a dark room with real dice falling behind the UI.
##
## The menu used to be a flat 2D screen: a repeating felt pattern with a
## column of buttons floating on it. It read as a form, not a place.
##
## Now the background is a real 3D room (see main_menu.tscn): a felt wall
## with the game's own dice tumbling down in front of it, lit from one
## side. The interface floats over the top of that in a CanvasLayer.
##
## The layout is built in code — the same pattern as the shop and the
## arena HUD — so it is easy to iterate on while the design is in flux.
##
## The one thing that is NOT here any more is the placeholder art slot.
## The old menu had an empty gold frame waiting for art to arrive, and an
## empty frame in the middle of a screen reads as a bug. It is now the
## player's own dice: the six they are taking into the next round, which
## is worth looking at and fills the space with something real. The frame
## and its place in the column are kept, so art can still drop in there.

const GAME_SCENE := "res://shop.tscn"
const UITheme = preload("res://ui_theme.gd")
const DiceVariants = preload("res://dice_variants.gd")
const MenuBtn = preload("res://menu_button.gd")

## The wordmark, drawn as art rather than typed (tools/make_title_art.py).
const TITLE_LOGO := "res://art/ui/title_logo.png"
const OPTIONS_LOGO := "res://art/ui/options_logo.png"
## The soft halo that sits behind the wordmark.
const LOGO_GLOW := "res://art/ui/logo_glow.png"

## How wide the wordmark is on screen. The PNG is 1275x214, so this is
## roughly a 2x downscale — crisp on a big screen, and it is the widest
## thing in the column, which is what stops the layout feeling narrow.
const TITLE_WIDTH := 620.0
const OPTIONS_TITLE_WIDTH := 340.0

## How tall the halo is compared with the logo. A wide, short ellipse of
## light behind the letters reads as a lamp; a circle reads as a sticker.
##
## It is also the title's HEIGHT in the column, so it is not free: the
## logo sits centred in a box this many times its own height, and every
## extra bit of that is empty space in the middle of the screen.
const GLOW_WIDTH := 1.0
const GLOW_HEIGHT := 1.55

## The buttons. PLAY is the big one and the only gold one; the others are
## smaller and dark so they never compete with it.
const PLAY_SIZE := Vector2(300, 64)
const SECONDARY_SIZE := Vector2(258, 54)
const TERTIARY_SIZE := Vector2(226, 48)

## How many dice to show in the "your dice" strip. It is the size of a
## loadout, so it is always full.
const LOADOUT_SLOTS := 6

## The size of one die in the strip. The icons are 32x32 pixel art, so
## this is exactly 2x — the pixels stay square and crisp.
const DIE_ICON_SIZE := 64

# --- Options panel constants -------------------------------------------------
# Section panels share a fixed width so all rows align; the panel
# background matches the secondary-button color for visual consistency
# with the rest of the menu.
const SECTION_PANEL_WIDTH := 460
const PANEL_PADDING := 16

# --- State ------------------------------------------------------------------
# Each panel (main menu + options) has its own ScrollContainer that fills
# the viewport, so content taller than the screen scrolls instead of being
# clipped. Without this, the QUIT button gets cut off on shorter windows
# and the BACK button inside the options panel becomes unreachable. Both
# scroll containers stay alive in the background; the active panel is
# whichever vbox is set to visible.
var _main_scroll: ScrollContainer
var _options_scroll: ScrollContainer
var _main_vbox: VBoxContainer
var _options_vbox: VBoxContainer


func _ready() -> void:
	# The pixel font and the gold buttons come from the shared theme.
	theme = UITheme.build_theme()
	_build_menu()


# Build the menu — main menu and options panel, each wrapped in its own
# ScrollContainer so content taller than the viewport scrolls instead of
# clipping (QUIT cutoff on shorter windows, BACK unreachable in options).
# Each panel manages its own scroll state; switching is a visible-toggled
# reveal with scroll_vertical reset so the user always lands at the top.
func _build_menu() -> void:
	_main_scroll = _make_scroll_container()
	_options_scroll = _make_scroll_container()
	# Hide the inactive scroll container so its default mouse_filter = STOP
	# can't intercept clicks meant for the visible panel — that's what was
	# making the main menu's buttons unclickable. Both scroll containers
	# fill the viewport, so whichever one is on top wins the input race;
	# hiding the inactive one eliminates the overlap entirely.
	_options_scroll.visible = false

	# --- Main menu content --------------------------------------------------
	# SIZE_EXPAND_FILL makes the vbox match the scroll viewport's width.
	# Combined with alignment = CENTER, children that are smaller than the
	# vbox (buttons, title, labels) center horizontally. When content
	# height exceeds the viewport, the scroll engages naturally.
	# (Earlier I tried SIZE_SHRINK_CENTER expecting shrink-to-fit + center
	# inside a scroll viewport — it doesn't reliably center inside a
	# ScrollContainer, the vbox pinned to top-left, and the inactive
	# options scroll on top blocked all input. This combo fixes both.)
	_main_vbox = VBoxContainer.new()
	_main_vbox.add_theme_constant_override("separation", 12)
	_main_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_scroll.add_child(_main_vbox)

	# --- Title ---------------------------------------------------------------
	# The wordmark is a drawn logo, not a typed label: gold letters with a
	# heavy ink outline, a dark extrusion and a bevel, so it reads as a
	# title rather than as a heading.
	_main_vbox.add_child(_make_logo(TITLE_LOGO, TITLE_WIDTH))

	# --- Subtitle ------------------------------------------------------------
	# Bright enough to read against the falling dice behind it -- the
	# old DIM grey disappeared into the background.
	var subtitle := UITheme.make_label("A 3D dice-tossing game", 16, UITheme.CREAM)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main_vbox.add_child(subtitle)

	# --- Progress ------------------------------------------------------------
	# Coins and round number, so the menu shows how far the run has got.
	# The shop is where you spend them. It sits in a dark pill so it reads
	# as a status bar rather than as another line of body text.
	_main_vbox.add_child(_make_progress_pill())

	# --- Your dice -----------------------------------------------------------
	# The six dice in the current loadout. This is the old art slot: the
	# same framed strip in the same place in the column, but showing
	# something the player actually wants to look at.
	_main_vbox.add_child(_make_loadout_strip())

	# --- Buttons -------------------------------------------------------------
	# Primary (PLAY) is bigger + uses the same gold as the shop's START.
	# OPTIONS (secondary) sits between, sub-leading to the options panel.
	# QUIT is smaller and muted so it doesn't compete.
	var play_btn := _make_button("PLAY", PLAY_SIZE, true)
	play_btn.pressed.connect(_on_play_pressed)
	_main_vbox.add_child(play_btn)

	var options_btn := _make_button("OPTIONS", SECONDARY_SIZE, false)
	options_btn.pressed.connect(_show_options)
	_main_vbox.add_child(options_btn)

	var quit_btn := _make_button("QUIT", TERTIARY_SIZE, false)
	quit_btn.pressed.connect(_on_quit_pressed)
	_main_vbox.add_child(quit_btn)

	# --- Footer note ---------------------------------------------------------
	# A hint rather than a disclaimer — the old one said "placeholder
	# menu, art TBD", which is a note to the developer, not to the player.
	var footer := UITheme.make_label("press SPACE or ENTER to play", 13, Color(1, 1, 1, 0.62))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main_vbox.add_child(footer)

	# --- Options panel content ---------------------------------------------
	# Built once, hidden until OPTIONS is clicked. Sized & centered the same
	# way as _main_vbox so the visual language matches when swapping panels.
	# Visibility is toggled via the scroll container (in _show_options /
	# _show_main_menu), not just the vbox — so the inactive scroll doesn't
	# intercept mouse events.
	_options_vbox = _build_options_panel()
	_options_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_options_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_options_scroll.add_child(_options_vbox)


# --- The title --------------------------------------------------------------

# The wordmark, with a soft halo of light behind it.
#
# The halo is a wide ellipse of gold, and it breathes slowly, so the
# title is the one thing on screen that is never quite still. The logo
# itself is drawn art (tools/make_title_art.py): gold letters with a
# heavy ink outline, a dark extrusion and a bevel.
func _make_logo(texture_path: String, width: float) -> Control:
	var texture := load(texture_path)
	if texture == null:
		# Missing art should not take the menu down; fall back to a label.
		var fallback := UITheme.make_label("DICE ROLL", 48, UITheme.GOLD, true)
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return fallback

	var ratio := float(texture.get_height()) / float(texture.get_width())
	var height := width * ratio

	var holder := Control.new()
	holder.custom_minimum_size = Vector2(width, height * GLOW_HEIGHT)
	# SHRINK_CENTER so the holder keeps the width it was given instead of
	# stretching across the column, and SHRINK_CENTER vertically so the
	# vbox cannot hand it extra height and push the logo off centre.
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var glow := TextureRect.new()
	glow.texture = load(LOGO_GLOW)
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# STRETCH_SCALE, not KEEP_ASPECT: the radial glow is stretched into a
	# wide ellipse, which is what a lamp behind the logo looks like.
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.position = Vector2.ZERO
	glow.size = Vector2(width, height * GLOW_HEIGHT)
	glow.modulate = Color(1.0, 0.82, 0.36, 0.30)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(glow)

	var logo := TextureRect.new()
	logo.texture = texture
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.position = Vector2(0, (height * GLOW_HEIGHT - height) * 0.5)
	logo.size = Vector2(width, height)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(logo)

	# The glow breathes. A short tween on a loop is cheaper than animating
	# it by hand every frame, and it stops by itself when the node dies.
	var tween := glow.create_tween()
	tween.set_loops()
	tween.tween_property(glow, "modulate:a", 0.52, 1.9).set_trans(Tween.TRANS_SINE)
	tween.tween_property(glow, "modulate:a", 0.24, 1.9).set_trans(Tween.TRANS_SINE)

	return holder


# --- The status pill ---------------------------------------------------------

# A dark pill holding the coin icon and the run's progress. The pill keeps
# the line from floating loose in the column and gives the eye a resting
# point between the title and the buttons.
func _make_progress_pill() -> Control:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", UITheme.panel("dark", 10))
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.add_child(UITheme.make_icon("coin", 24))
	row.add_child(UITheme.make_label(
		"%s  ·  Blind %d / %d  ·  %d coins" % [
			RunState.current_level_name(),
			RunState.blind_number(),
			RunState.total_blinds(),
			RunState.coins,
		], 15, UITheme.GOLD, true))
	pill.add_child(row)
	return pill


# --- Your dice ---------------------------------------------------------------

# The six dice in the current loadout, in a gold frame.
#
# This replaces the old empty art slot. An empty frame in the middle of a
# menu reads as something broken; six dice the player chose reads as
# something deliberate, and it is the one piece of the menu that changes
# as the run goes on.
func _make_loadout_strip() -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UITheme.panel("gold", 8))
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	frame.add_child(vbox)

	var caption := UITheme.make_label("YOUR DICE", 12, UITheme.TEXT_DARK, true)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(caption)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	for i in LOADOUT_SLOTS:
		row.add_child(_make_die_slot(i))

	return frame


# One die in the strip: the variant's own icon, on a dark tile. A slot
# with no die in it (an empty loadout) shows the card back, which is the
# same "nothing here yet" picture the shop uses.
func _make_die_slot(index: int) -> Control:
	var slot := PanelContainer.new()
	slot.add_theme_stylebox_override("panel", UITheme.card(Color(0.09, 0.09, 0.13), UITheme.INK, 6, 3))

	var texture: Texture2D = null
	if index < RunState.loadout.size():
		texture = DiceVariants.get_icon(RunState.loadout[index])
	if texture == null:
		texture = UITheme.tex("card_back")

	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2(DIE_ICON_SIZE, DIE_ICON_SIZE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(icon)
	return slot


# --- Buttons -----------------------------------------------------------------

# A menu button with the hover treatment: a springy scale pop, a gold
# outline glowing out from behind it, and a shine that sweeps across the
# face once. See menu_button.gd.
#
# The button is a child of the vbox, so it centres itself — that is what
# SIZE_SHRINK_CENTER does, and without it the button stretches to the
# full width of the column.
func _make_button(text: String, size: Vector2, primary: bool) -> Button:
	var btn := MenuBtn.new()
	btn.custom_minimum_size = size
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# Primary is gold — the same button the shop's START uses. Secondary is
	# the dark one, so it doesn't compete with the main action.
	UITheme.style_button(btn, "gold" if primary else "dark", 26 if primary else 18,
		UITheme.TEXT_DARK if primary else UITheme.CREAM)
	return btn


# --- Handlers ---------------------------------------------------------------

func _on_play_pressed() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit()


# --- Input ------------------------------------------------------------------

# Space or Enter on the menu starts the game. Mirrors the in-game
# "press space to roll" feel — same keyboard, different action. No
# Escape handler: the QUIT button is the explicit quit path, avoids
# accidental exits mid-development.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_on_play_pressed()
		get_viewport().set_input_as_handled()


# --- Options panel ---------------------------------------------------------

# Builds the placeholder options sub-menu. Layout mirrors _build_menu —
# title, four section panels (Audio / Graphics / Controls / Gameplay),
# BACK button at the bottom. Controls are visually present (sliders,
# checkboxes, dropdowns) but their value_changed signals don't do anything
# yet — the whole panel is a "see what we'd put here" stub until real
# settings exist. A footer note flags this for anyone testing.
func _build_options_panel() -> VBoxContainer:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER

	# Title — the same drawn treatment as the main menu, so the two screens
	# belong together.
	vbox.add_child(_make_logo(OPTIONS_LOGO, OPTIONS_TITLE_WIDTH))

	# Section panels.
	vbox.add_child(_build_audio_panel())
	vbox.add_child(_build_graphics_panel())
	vbox.add_child(_build_controls_panel())
	vbox.add_child(_build_gameplay_panel())

	# BACK button — primary styling (gold) so it's the prominent action on
	# this screen. It's the only navigation action the player can take
	# here, so making it muted would be misleading.
	var back := _make_button("BACK", PLAY_SIZE, true)
	back.pressed.connect(_show_main_menu)
	vbox.add_child(back)

	# Footer note — same placeholder-flagging pattern as the main menu.
	# Removes ambiguity about whether these sliders actually do anything.
	var footer := UITheme.make_label("placeholder — settings not yet wired", 12, Color(1, 1, 1, 0.4))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(footer)

	return vbox


# Toggle helpers — each panel lives in its own ScrollContainer; flipping
# BOTH the scroll and its vbox swaps the panel. Hiding the inactive scroll
# is the critical part: a scroll container that's "alive" but with no
# visible content still has mouse_filter = STOP and intercepts clicks
# before they reach the visible panel below it. Scroll position is reset
# on each swap so the user always lands at the top of the newly visible
# panel (otherwise the previous panel's offset would carry over visually).
func _show_main_menu() -> void:
	if _main_scroll:
		_main_scroll.visible = true
	if _main_vbox:
		_main_vbox.visible = true
	if _options_scroll:
		_options_scroll.visible = false
	if _options_vbox:
		_options_vbox.visible = false
	if _main_scroll:
		_main_scroll.scroll_vertical = 0


func _show_options() -> void:
	if _main_scroll:
		_main_scroll.visible = false
	if _main_vbox:
		_main_vbox.visible = false
	if _options_scroll:
		_options_scroll.visible = true
	if _options_vbox:
		_options_vbox.visible = true
	if _options_scroll:
		_options_scroll.scroll_vertical = 0


# --- Layout helpers --------------------------------------------------------

# Build a ScrollContainer that fills the viewport with vertical scroll only.
# Used to wrap both the main menu vbox and the options panel vbox so each
# can independently scroll if its content overflows the screen.
func _make_scroll_container() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Only vertical scroll — horizontal would feel wrong for menu content.
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# AUTO shows the scrollbar only when needed; SHOWN_ALWAYS would also work.
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)
	return scroll


# --- Option section panels (visual scaffolding only) -----------------------

func _build_audio_panel() -> PanelContainer:
	var panel := _make_section_panel("Audio", "blue")
	var vbox := panel.get_child(0) as VBoxContainer
	vbox.add_child(_make_slider_row("Master", 0.0, 1.0, 0.8))
	vbox.add_child(_make_slider_row("SFX", 0.0, 1.0, 0.8))
	vbox.add_child(_make_slider_row("Music", 0.0, 1.0, 0.8))
	vbox.add_child(_make_toggle_row("Mute All", false))
	return panel


func _build_graphics_panel() -> PanelContainer:
	var panel := _make_section_panel("Graphics", "green")
	var vbox := panel.get_child(0) as VBoxContainer
	var resolutions: Array[String] = [
		"1280x720",
		"1366x768",
		"1600x900",
		"1920x1080",
		"2560x1440",
		"3840x2160",
	]
	vbox.add_child(_make_dropdown_row("Resolution", resolutions, 3))  # default 1920x1080
	vbox.add_child(_make_toggle_row("Fullscreen", false))
	vbox.add_child(_make_toggle_row("VSync", true))
	var quality: Array[String] = ["Low", "Medium", "High", "Ultra"]
	vbox.add_child(_make_dropdown_row("Quality", quality, 2))  # default High
	return panel


func _build_controls_panel() -> PanelContainer:
	var panel := _make_section_panel("Controls", "purple")
	var vbox := panel.get_child(0) as VBoxContainer
	vbox.add_child(_make_slider_row("Mouse Sensitivity", 0.1, 5.0, 1.0))
	vbox.add_child(_make_toggle_row("Invert Y", false))
	# Key-rebinding UI is non-trivial — placeholder label until it exists.
	var hint := Label.new()
	hint.text = "Key bindings — coming soon"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	vbox.add_child(hint)
	return panel


func _build_gameplay_panel() -> PanelContainer:
	var panel := _make_section_panel("Gameplay", "gold")
	var vbox := panel.get_child(0) as VBoxContainer
	var difficulties: Array[String] = ["Easy", "Normal", "Hard"]
	vbox.add_child(_make_dropdown_row("Difficulty", difficulties, 1))  # default Normal
	vbox.add_child(_make_toggle_row("Show FPS", false))
	return panel


# --- Option panel / row helpers --------------------------------------------

# Build a styled PanelContainer with a VBoxContainer child ready for rows.
# Returns the panel — get_child(0) is the vbox for adding rows.
func _make_section_panel(title_text: String, kind: String = "blue") -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(SECTION_PANEL_WIDTH, 0)
	panel.add_theme_stylebox_override("panel", UITheme.panel("dark", PANEL_PADDING))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	# The section's colour goes in a header bar, the same way the shop's
	# sections do it — a saturated panel behind the rows would swallow the
	# labels.
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", UITheme.panel(kind, 8))
	var title_label := UITheme.make_label(title_text, 18, UITheme.CREAM, true)
	header.add_child(title_label)
	vbox.add_child(header)

	return panel


# Label + HSlider row. Label is fixed-width so sliders align across rows.
# value_changed on the slider isn't connected — placeholder until real
# settings persistence is wired.
func _make_slider_row(label_text: String, min_val: float, max_val: float, default_val: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := UITheme.make_label(label_text, 14, UITheme.CREAM)
	label.custom_minimum_size = Vector2(140, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = min_val
	slider.max_value = max_val
	slider.value = default_val
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	return row


# CheckBox with a label, sized to match the slider-row labels.
func _make_toggle_row(label_text: String, default_val: bool) -> CheckBox:
	var box := CheckBox.new()
	box.text = label_text
	box.button_pressed = default_val
	box.add_theme_font_size_override("font_size", 14)
	box.add_theme_color_override("font_color", UITheme.CREAM)
	box.add_theme_color_override("font_hover_color", UITheme.CREAM)
	box.add_theme_color_override("font_pressed_color", UITheme.CREAM)
	return box


# Label + OptionButton row. Label is fixed-width so dropdowns align.
func _make_dropdown_row(label_text: String, options: Array[String], default_index: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := UITheme.make_label(label_text, 14, UITheme.CREAM)
	label.custom_minimum_size = Vector2(140, 0)
	row.add_child(label)
	var dropdown := OptionButton.new()
	for opt in options:
		dropdown.add_item(opt)
	dropdown.selected = default_index
	dropdown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(dropdown)
	return row
