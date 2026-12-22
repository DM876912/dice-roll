extends RefCounted
## The shared look for every screen in dice-roll.
##
## One place decides how the game looks: the font, the colours, and
## the nine-slice style boxes that turn flat rectangles into chunky bevelled
## panels. The shop, the arena HUD and the main menu all pull from here, so
## they read as one game instead of three.
##
## ## The nine-slice trick
##
## Godot's StyleBoxTexture can stretch a texture's middle while keeping its
## edges fixed — a nine-slice. That only works if the texture is built for
## it, so the art in art/ui/ is laid out as:
##
##     4px  dark outline
##     4px  bevel (light top/left, dark bottom/right)
##    ...   flat fill, which is the part that stretches
##
## and the margins below are the outline plus the bevel. Get the margins
## wrong and the corners smear into ovals — which is what the first version
## of the kit did.
##
## ## Why the colours are byte values
##
## The palette is written as plain byte triples because these are PIXEL
## colours. Godot's Color() is linear, so a 0.8 there is much brighter than
## it looks on screen; converting once, here, keeps the art and the game
## in agreement.

const ART_DIR := "res://art/ui/"

## The font. Lato — a clean sans, not a pixel face.
##
## The pixel font was unreadable at the sizes this UI runs at (13-16px), and
## the shop is full of small numbers: prices, EVs, counts. Balatro's own UI
## text is a smooth sans over chunky art, so a smooth sans here matches the
## reference better than a pixel face does.
const FONT_REGULAR := "res://fonts/lato-regular.ttf"
const FONT_BOLD := "res://fonts/lato-bold.ttf"

# The palette. Balatro-ish: a dark blue room, cream cards, saturated
# accents, and gold for anything to do with money.
const INK := Color(0.086, 0.078, 0.133)
const CREAM := Color(0.933, 0.894, 0.804)
const GOLD := Color(0.941, 0.745, 0.275)
const BLUE := Color(0.212, 0.463, 0.839)
const GREEN := Color(0.235, 0.659, 0.416)
const RED := Color(0.808, 0.227, 0.290)
const PURPLE := Color(0.525, 0.361, 0.784)
const DIM := Color(0.933, 0.894, 0.804, 0.62)
const TEXT_DARK := Color(0.086, 0.078, 0.133)

# The blind colours. Small is blue, Big is red, Boss is purple — the same
# three Balatro uses, so the colour alone tells you what you're up against.
const BLIND_SMALL := Color(0.212, 0.463, 0.839)
const BLIND_BIG := Color(0.808, 0.227, 0.290)
const BLIND_BOSS := Color(0.525, 0.361, 0.784)

# The texture margin for every nine-slice in the kit: 4px outline + 4px
# bevel. See the note at the top of the file.
const MARGIN := 8

static var _textures: Dictionary = {}
static var _fonts: Dictionary = {}


# --------------------------------------------------------------------------
# Textures and fonts
# --------------------------------------------------------------------------

## A texture from the UI kit, cached.
##
## The shop rebuilds every row on every refresh, so the textures must not
## be re-read from disk each time.
static func tex(name: String) -> Texture2D:
	if _textures.has(name):
		return _textures[name]
	var path := ART_DIR + name + ".png"
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = load(path)
	_textures[name] = texture
	return texture


## The font, cached. Returns null if the font is missing, so a
## missing file leaves the default font rather than crashing the screen.
static func font(bold: bool = false) -> Font:
	var key := "bold" if bold else "regular"
	if _fonts.has(key):
		return _fonts[key]
	var path := FONT_BOLD if bold else FONT_REGULAR
	var loaded: Font = null
	if ResourceLoader.exists(path):
		loaded = load(path)
	_fonts[key] = loaded
	return loaded


# --------------------------------------------------------------------------
# Style boxes
# --------------------------------------------------------------------------

## A nine-slice panel from the kit.
##
## `kind` is a kit name: cream, blue, green, purple, red, gold, dark.
##
## The return type is the base StyleBox, not StyleBoxTexture, because the
## fallback for a missing texture is a flat box — and a function that
## promises StyleBoxTexture and returns a StyleBoxFlat is a type error
## waiting to happen.
static func panel(kind: String, content_margin: int = 10) -> StyleBox:
	var texture := tex("panel_" + kind)
	if texture == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = CREAM if kind == "cream" else INK
		flat.set_content_margin_all(content_margin)
		return flat
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.texture_margin_left = MARGIN
	style.texture_margin_top = MARGIN
	style.texture_margin_right = MARGIN
	style.texture_margin_bottom = MARGIN
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	style.set_content_margin_all(content_margin)
	return style


## The same panel, faded. The arena's HUD sits over a 3D scene, so its
## panels have to let some of the table show through.
static func panel_faded(kind: String, alpha: float = 0.88, content_margin: int = 10) -> StyleBox:
	var style := panel(kind, content_margin)
	# Only a StyleBoxTexture carries modulate_color. The flat fallback (used
	# when a texture is missing) has no such property, and assigning one is
	# a runtime error rather than a no-op.
	if style is StyleBoxTexture:
		(style as StyleBoxTexture).modulate_color = Color(1, 1, 1, alpha)
	return style


## A nine-slice button face from the kit.
static func button(kind: String, content_margin: int = 8) -> StyleBox:
	var texture := tex("button_" + kind)
	if texture == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = GOLD
		flat.set_content_margin_all(content_margin)
		return flat
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.texture_margin_left = MARGIN
	style.texture_margin_top = MARGIN
	style.texture_margin_right = MARGIN
	style.texture_margin_bottom = MARGIN
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	style.set_content_margin_all(content_margin)
	return style


## Style a button the Balatro way: gold face, brighter on hover, pressed
## in on press, greyed out when disabled.
##
## The hover and pressed states are the SAME artwork with a different
## modulate — that is what a pixel artist's bevel does with light.
static func style_button(btn: Button, kind: String = "gold", font_size: int = 0,
		text_colour: Color = TEXT_DARK) -> void:
	var normal := button(kind)
	var hover := _tinted(normal, 0.15)
	var pressed := _tinted(normal, -0.15)
	# A disabled button is GREY, not a dimmed version of its own colour. A
	# dimmed accent with dark text on it is unreadable, which is exactly
	# what the shop's BRING buttons looked like.
	var disabled := _tinted(button("dark"), 0.05)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", text_colour)
	btn.add_theme_color_override("font_hover_color", text_colour)
	btn.add_theme_color_override("font_pressed_color", text_colour)
	# Disabled text is light on the grey face, so it stays legible.
	btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.45))
	if font_size > 0:
		btn.add_theme_font_size_override("font_size", font_size)


## A copy of a style box, lightened or darkened.
##
## StyleBoxTexture carries a modulate_color; StyleBoxFlat (the fallback
## for a missing texture) does not, so it is tinted by editing its fill.
static func _tinted(style: StyleBox, amount: float) -> StyleBox:
	var copy := style.duplicate()
	if copy is StyleBoxTexture:
		(copy as StyleBoxTexture).modulate_color = Color(1, 1, 1, 1) if amount >= 0.0 \
			else Color(1 - amount, 1 - amount, 1 - amount, 1)
	elif copy is StyleBoxFlat:
		var flat := copy as StyleBoxFlat
		flat.bg_color = flat.bg_color.lightened(amount) if amount >= 0.0 \
			else flat.bg_color.darkened(-amount)
	return copy


## Style a panel the Balatro way.
static func style_panel(panel_node: PanelContainer, kind: String = "dark",
		content_margin: int = 10) -> void:
	panel_node.add_theme_stylebox_override("panel", panel(kind, content_margin))


# --------------------------------------------------------------------------
# Theme
# --------------------------------------------------------------------------

## A Theme carrying the font and the button/panel styles.
##
## Applied to the root Control of the shop and the menu. The arena's HUD
## lives on a CanvasLayer, which is not a Control, so the theme does NOT
## propagate into it — the HUD styles its own panels instead.
static func build_theme() -> Theme:
	var theme := Theme.new()
	var regular := font(false)
	if regular:
		theme.default_font = regular
	theme.default_font_size = 16

	theme.set_stylebox("normal", "Button", button("gold"))
	var hover := button("gold") as StyleBoxTexture
	hover.modulate_color = Color(1.20, 1.20, 1.20)
	theme.set_stylebox("hover", "Button", hover)
	var pressed := button("gold") as StyleBoxTexture
	pressed.modulate_color = Color(0.84, 0.84, 0.84)
	theme.set_stylebox("pressed", "Button", pressed)
	var disabled := button("gold") as StyleBoxTexture
	disabled.modulate_color = Color(0.42, 0.42, 0.50)
	theme.set_stylebox("disabled", "Button", disabled)
	theme.set_stylebox("focus", "Button", hover)
	theme.set_color("font_color", "Button", TEXT_DARK)
	theme.set_color("font_hover_color", "Button", TEXT_DARK)
	theme.set_color("font_pressed_color", "Button", TEXT_DARK)
	theme.set_color("font_disabled_color", "Button", Color(0.086, 0.078, 0.133, 0.45))

	theme.set_color("font_color", "Label", CREAM)
	return theme


# --------------------------------------------------------------------------
# Small building blocks
# --------------------------------------------------------------------------

## A label with the shop's colours already applied.
static func make_label(text: String, size: int = 16, colour: Color = CREAM,
		bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	var loaded := font(bold)
	if loaded:
		label.add_theme_font_override("font", loaded)
	return label


## A small pixel-art icon as a TextureRect.
##
## Pixel art must not be blurred, so the filter is NEAREST — the same rule
## the die icons follow.
static func make_icon(name: String, size_px: int = 24) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = tex(name)
	rect.custom_minimum_size = Vector2(size_px, size_px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## The patterned felt as a background that fills the whole screen.
##
## A TextureRect in TILE mode, with repeat switched on — without
## TEXTURE_REPEAT_ENABLED the tile only draws once and the rest is black.
static func make_background() -> TextureRect:
	var bg := TextureRect.new()
	bg.texture = tex("pattern")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_TILE
	bg.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bg


## A rounded card in a colour of your choosing.
##
## The nine-slice panels are for the big frames — the shop's sections, the
## HUD's panels. The rows inside them are better as flat cards: a nine-slice
## at 40px tall would spend a third of its height on the border.
static func card(colour: Color, border: Color = INK, radius: int = 6,
		margin: int = 6) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(margin)
	return style


## A gold rule with a diamond in it, for under a section header.
static func make_rule() -> TextureRect:
	var rule := TextureRect.new()
	rule.texture = tex("divider")
	rule.custom_minimum_size = Vector2(128, 12)
	rule.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rule.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rule.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


## A gold plaque with a title on it — the shop's and the menu's headers.
static func make_title(text: String, size: int = 48) -> PanelContainer:
	var plaque := PanelContainer.new()
	plaque.add_theme_stylebox_override("panel", panel("gold", 16))
	plaque.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var label := make_label(text, size, TEXT_DARK, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plaque.add_child(label)
	return plaque


## The colour of a blind, by its position in the level.
##
## Every level holds three blinds in order — Small, Big, Boss — so the
## INDEX is the kind. Working it out from the blind's NAME was a bad idea:
## "THE HOUSE" is the boss blind and "The Bouncer" is the big one, and
## neither name says which it is.
static func blind_colour(index_in_level: int) -> Color:
	match index_in_level:
		1:
			return BLIND_BIG
		2:
			return BLIND_BOSS
		_:
			return BLIND_SMALL


## The badge texture for a blind kind: small, big or boss.
##
## The kind comes from the blind's POSITION in the level — every level
## holds three blinds in the order Small, Big, Boss.
static func blind_badge_texture(index_in_level: int) -> Texture2D:
	var kind := "small"
	if index_in_level == 1:
		kind = "big"
	elif index_in_level >= 2:
		kind = "boss"
	return tex("blind_" + kind)
