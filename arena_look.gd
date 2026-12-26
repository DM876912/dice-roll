extends Node3D
## The arena's LOOK — a felt poker table sitting in a dark room.
##
## Balatro's table is three things: a deep saturated felt, a bright rail
## framing it, and darkness everywhere else so the cards (here: the dice)
## read clearly against it. This script builds exactly that.
##
##   * a procedurally generated felt texture (no external art, no binary
##     files): woven fibre over a slow blotchy mottle, a baked radial
##     vignette so the cloth is brightest in the middle, a painted double
##     gold border and a scatter of very faint suit motifs;
##   * a raised gold rail around the cloth;
##   * a light grey room — the walls were near-black, which made the far
##     end of the table disappear into a void;
##   * a cloth whose COLOUR says where you are in the run: every level
##     (ante) has its own table colour and every blind in it a darker
##     shade of that colour (see arena_palette.gd);
##   * three walls of ONE height, so the room is a box and not a step.
##   * a warm key light from above/front that casts the dice's shadows,
##     a cool fill from the other side and a soft overhead lamp that gives
##     the table its pool of light.
##
## EVERYTHING HERE IS VISUAL ONLY. The scene's CSGBox3D "Floor" still owns
## the collision, so the dice land exactly where they always did. Nothing
## here adds a body, moves the camera, resizes a wall or touches the dice.

# --------------------------------------------------------------------------
# Palette
# --------------------------------------------------------------------------
# The cloth's COLOUR comes from the run, not from here: each level (ante)
# has its own table colour and each blind in that level a darker shade of
# it, so the room tells the player where they are before they read a word
# of HUD. See arena_palette.gd for the colours and the reasoning.
#
# What is fixed here is the cloth's VALUE. The near-black dice (obsidian,
# parity) only read against the cloth because the cloth is lighter than
# they are, so every table is pitched at the same depth and only the hue
# moves.
const ArenaPalette = preload("res://arena_palette.gd")

# The gold painted on the cloth and the rail around it. Gold on every
# table, so the border is a constant the player can rely on.
const FELT_GOLD := Color("e6bd63")     # the painted border line
const RAIL_GOLD := Color("8a6522")
const RAIL_BASE := Color("5f4214")

## The room. The walls are LIGHT GREY, not black.
##
## They were near-black, and the result was a room you could not see: the
## The backdrop quads sit just inside the walls, so they ARE the walls as
## far as the player is concerned. They are unlit — an unlit quad cannot
## be brightened by a lamp, so the room's light is BAKED INTO THE WALL
## TEXTURE instead (see tools/make_wall_art.py and ROOM_WALL). This is
## only the flat colour used if that texture is missing from disk.
const BACKDROP_LOW := Color("0b0c14")   # the ceiling end of the wall
const KEY_LIGHT := Color(1.0, 0.86, 0.66)
const FILL_LIGHT := Color(0.42, 0.52, 0.85)

# --------------------------------------------------------------------------
# Geometry — the room's inner faces are LeftWall x=-7.1, RightWall x=8.5
# and FrontWall z=-9.6, so the cloth runs wall to wall and the rail sits
# on top of it.
# --------------------------------------------------------------------------
const FELT_X0 := -7.06
const FELT_X1 := 8.46
const FELT_Z0 := -9.56
const FELT_Z1 := 10.50
const FELT_Y := 0.52          # a hair above the floor's collision top (0.5)
const RAIL_W := 0.70         # rail width, in world units
const RAIL_H := 0.20         # rail height above the cloth
const RAIL_BASE_H := 0.09    # the wider, darker foot of the rail
const RAIL_CAP_W := 0.42     # the narrower, brighter cap on top of it

# --- The room's shell -------------------------------------------------------
# The floor slab is one unit tall and centred on the origin, so its top
# face is at y = 0.5. Every wall stands on that face.
const FLOOR_TOP := 0.5

## The room's floor, laid over the scene's CSG slab. Slightly larger than
## the slab (which is 20 x 21.5) so no edge of the slab shows.
const FLOOR_SIZE_X := 30.0
const FLOOR_SIZE_Z := 32.0
## ALL THREE WALLS ARE THIS TALL.
##
## They used to be three different heights (the front wall was 11.4 units
## and the side walls 13.9 and 13.2), which made the room read as a set of
## slabs at different heights rather than a box. One height makes it a
## room.
const WALL_HEIGHT := 14.0
const WALL_TOP := FLOOR_TOP + WALL_HEIGHT  # 14.5
## The dark lid that caps each wall's top edge.
const WALL_CAP_Y := WALL_TOP + 0.04
const WALL_CAP_THICK := 0.12

# The key light's direction: steeply down, tilted in from the front right so
# the dice throw their shadows back and to the left where they can be seen.
# It has to be steep: the side walls are fourteen units tall, and a shallow
# light would have the right wall throw its shadow across half the cloth.
const KEY_PITCH_DEG := -68.0
const KEY_YAW_DEG := 45.0

# The soft lamp hanging over the middle of the table. This is what gives
# the cloth its round pool of light.
const LAMP_POS := Vector3(0.7, 5.5, -1.0)
const LAMP_ENERGY := 1.9
const LAMP_RANGE := 18.0

## The arena's wall texture: the room's felt weave with the room's light
## baked in. Made by tools/make_wall_art.py.
const ROOM_WALL := "res://art/ui/room_wall.png"

## How many times the wall texture repeats across a wall. Horizontal only
## — the light is baked in vertically and must not repeat.
const WALL_TILES := 5.0

## The sign on the back wall: the name of the room the player is in.
const SIGN_POS := Vector3(0.7, 9.6, -9.35)
const SIGN_PIXEL_SIZE := 0.0105
const SIGN_HEIGHT := 2.1
## How wide the sign's text may be. The wall is 17.1 units across, so
## anything wider runs off it.
const SIGN_MAX_WIDTH := 14.6
## The gap between the text and the edge of its plate.
const SIGN_PADDING := 1.1

# How many suit motifs across the cloth.
const MOTIF_COLS := 5
const MOTIF_ROWS := 6

## The cloth texture is expensive to build, so keep it around: leaving the
## arena and coming back should not pay for it twice. One texture per
## TABLE COLOUR, keyed by the colour it was built for.
static var _felt_cache: Dictionary = {}

## The room's colours for this round, straight from the run state: the
## cloth's three tones, the slab under the table and the motif ink.
var _palette: Dictionary = {}


func _ready() -> void:
	_palette = ArenaPalette.palette(
		RunState.level_index, RunState.blind_index
	)
	_build_cloth()
	_build_rail()
	_build_backdrop()
	_build_sign()
	_build_floor()
	_build_lights()
	_style_shell()


# --------------------------------------------------------------------------
# The cloth
# --------------------------------------------------------------------------
## The ground under the table is the scene's own floor slab, which is
## dressed dark in _style_shell(). There is no separate ground plane: a
## big one would catch the key light outside the walls and read as a lit
## patch beyond the room.
func _build_cloth() -> void:
	var felt := MeshInstance3D.new()
	felt.name = "Felt"
	var plane := PlaneMesh.new()
	plane.size = Vector2(FELT_X1 - FELT_X0, FELT_Z1 - FELT_Z0)
	felt.mesh = plane
	felt.position = Vector3(
		(FELT_X0 + FELT_X1) * 0.5, FELT_Y, (FELT_Z0 + FELT_Z1) * 0.5
	)
	felt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _felt_texture()
	mat.roughness = 0.97
	mat.metallic = 0.0
	# Cloth has almost no specular. Left at the default the key light
	# rakes a pale sheen across the far half of the table and washes the
	# green out.
	mat.metallic_specular = 0.12
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	felt.material_override = mat
	add_child(felt)


## The cloth texture for THIS table's colour, built once and kept.
##
## The texture bakes the colour in, so every table colour needs its own
## texture — hence the cache is keyed by colour rather than holding a
## single image.
func _felt_texture() -> ImageTexture:
	var key := str(_palette.get("lit", Color.WHITE)).to_lower()
	if not _felt_cache.has(key):
		_felt_cache[key] = _make_felt_texture()
	return _felt_cache[key]


# --------------------------------------------------------------------------
# The rail: a moulded gold frame around the cloth
# --------------------------------------------------------------------------
func _build_rail() -> void:
	var felt_w := FELT_X1 - FELT_X0
	var felt_d := FELT_Z1 - FELT_Z0
	var cx := (FELT_X0 + FELT_X1) * 0.5
	var cz := (FELT_Z0 + FELT_Z1) * 0.5

	var foot := StandardMaterial3D.new()
	foot.albedo_color = RAIL_BASE
	foot.roughness = 0.42
	foot.metallic = 0.12

	var cap := StandardMaterial3D.new()
	cap.albedo_color = RAIL_GOLD
	cap.roughness = 0.40
	cap.metallic = 0.10

	# side, back, front — the open side is the camera's, but the rail is
	# drawn there too so the table reads as a table from any angle.
	_add_rail_box(
		Vector3(cx - felt_w * 0.5 + RAIL_W * 0.5, FELT_Y, cz),
		Vector3(RAIL_W, RAIL_BASE_H, felt_d), foot, cap
	)
	_add_rail_box(
		Vector3(cx + felt_w * 0.5 - RAIL_W * 0.5, FELT_Y, cz),
		Vector3(RAIL_W, RAIL_BASE_H, felt_d), foot, cap
	)
	_add_rail_box(
		Vector3(cx, FELT_Y, cz - felt_d * 0.5 + RAIL_W * 0.5),
		Vector3(felt_w, RAIL_BASE_H, RAIL_W), foot, cap
	)
	_add_rail_box(
		Vector3(cx, FELT_Y, cz + felt_d * 0.5 - RAIL_W * 0.5),
		Vector3(felt_w, RAIL_BASE_H, RAIL_W), foot, cap
	)


## A rail section: a wide dark foot with a narrower bright cap on top.
func _add_rail_box(
	centre: Vector3, size: Vector3, foot_mat: Material, cap_mat: Material
) -> void:
	var base := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	base.mesh = box
	base.position = Vector3(centre.x, centre.y + RAIL_BASE_H * 0.5, centre.z)
	base.material_override = foot_mat
	add_child(base)

	var top := MeshInstance3D.new()
	var cap := BoxMesh.new()
	# The cap runs the length of its section and is narrower across it.
	var along_x: bool = size.x >= size.z
	cap.size = Vector3(
		size.x if along_x else RAIL_CAP_W,
		RAIL_H,
		RAIL_CAP_W if along_x else size.z
	)
	top.mesh = cap
	top.position = Vector3(
		centre.x,
		centre.y + RAIL_BASE_H + (RAIL_H - RAIL_BASE_H) * 0.5,
		centre.z
	)
	top.material_override = cap_mat
	add_child(top)


# --------------------------------------------------------------------------
# The room behind the table
# --------------------------------------------------------------------------
## Three unlit quads just inside the walls, carrying a soft indigo glow
## that fades out towards the ceiling. Without them the table hangs in a
## pure black void; with them it sits in a room.
func _build_backdrop() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _make_backdrop_texture()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	# The wall texture tiles HORIZONTALLY only. The light is baked into the
	# texture vertically (dark at the ceiling, warm behind the table), and
	# a vertical repeat would put a second ceiling halfway up the wall.
	mat.uv1_scale = Vector3(WALL_TILES, 1.0, 1.0)
	# texture_repeat is an ENUM in Godot 4: 0 is ENABLED, 1 is DISABLED.
	mat.texture_repeat = 0

	# The back wall, and then the two side walls. All three are the same
	# height, so the backdrop quads are too — they ARE the walls as far as
	# the player is concerned.
	var wall_centre_y := FLOOR_TOP + WALL_HEIGHT * 0.5
	_add_backdrop(
		mat, Vector3(0.0, wall_centre_y, -9.57), Vector2(17.1, WALL_HEIGHT), 0.0
	)
	_add_backdrop(
		mat, Vector3(-7.07, wall_centre_y, 0.2), Vector2(19.2, WALL_HEIGHT), 90.0
	)
	_add_backdrop(
		mat, Vector3(8.47, wall_centre_y, 0.0), Vector2(21.1, WALL_HEIGHT), -90.0
	)

	# The tops of the walls catch the key light and read as two stray
	# lines across the room. Cap them with unlit grey, a shade darker
	# than the wall so the edge still reads as an edge.
	var cap := StandardMaterial3D.new()
	cap.albedo_color = Color("1b1e29")
	cap.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_wall_cap(
		cap, Vector3(0.0, WALL_CAP_Y, -10.1),
		Vector3(17.3, WALL_CAP_THICK, 1.3)
	)
	_add_wall_cap(
		cap, Vector3(-7.6, WALL_CAP_Y, 0.2),
		Vector3(1.3, WALL_CAP_THICK, 19.4)
	)
	_add_wall_cap(
		cap, Vector3(9.0, WALL_CAP_Y, 0.0),
		Vector3(1.3, WALL_CAP_THICK, 21.3)
	)


## A dark lid over the top edge of a wall.
func _add_wall_cap(mat: Material, centre: Vector3, size: Vector3) -> void:
	var cap := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	cap.mesh = box
	cap.material_override = mat
	cap.position = centre
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cap)


## A backdrop quad, facing into the room.
func _add_backdrop(
	mat: Material, centre: Vector3, size: Vector2, yaw_deg: float
) -> void:
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	quad.mesh = mesh
	quad.material_override = mat
	quad.position = centre
	quad.rotation = Vector3(0.0, deg_to_rad(yaw_deg), 0.0)
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(quad)


## The wall texture: the room's felt weave with the room's light baked in.
##
## It used to be generated here, as a plain indigo gradient. That was the
## reason the arena looked washed out: the gradient ran BRIGHT at the top
## of the wall, so the whole upper half of the screen was pale grey. The
## light is now in the pixels instead — near-black at the ceiling, a warm
## dim wash behind the table — and the weave gives the wall something to
## be instead of a flat wash.
func _make_backdrop_texture() -> Texture2D:
	var texture: Texture2D = null
	if ResourceLoader.exists(ROOM_WALL):
		texture = load(ROOM_WALL)
	if texture == null:
		# No art on disk: fall back to a flat dark wall rather than a
		# broken one.
		return _flat_wall_texture()
	return texture


## A flat dark wall, for when the wall texture is missing from disk.
##
## It is a one-pixel image scaled up, so it costs nothing and needs no
## gradient maths at runtime.
func _flat_wall_texture() -> ImageTexture:
	var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	image.set_pixel(0, 0, BACKDROP_LOW)
	return ImageTexture.create_from_image(image)


# --------------------------------------------------------------------------
# The sign on the back wall
# --------------------------------------------------------------------------
## The name of the room, hung on the wall behind the table.
##
## The back wall used to be a big empty grey field taking up the whole
## top of the screen. A sign gives it a job: it tells the player where
## they are, which is the one thing a Balatro-level does with its name.
##
## It is a Label3D, so it is real 3D text in the room rather than a
## sticker pasted over the scene — it foreshortens with the wall and the
## lamp catches it like anything else in the room.
func _build_sign() -> void:
	var level_name := str(RunState.current_level_name())

	# The text is MEASURED, not guessed. A name's width depends on its
	# letters, and a long one ("THE DIAMOND TABLE") overflowed its plaque
	# when the width was estimated from the character count. The font can
	# say exactly how wide it will be, so the sign is scaled to fit and
	# the plate is cut to match.
	var font: Font = load("res://fonts/lato-bold.ttf")
	var pixel_size := SIGN_PIXEL_SIZE
	var text_width := 0.0
	if font != null:
		var measured := font.get_string_size(
			level_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 132
		).x
		text_width = measured * pixel_size
		if text_width > SIGN_MAX_WIDTH:
			pixel_size *= SIGN_MAX_WIDTH / text_width
			text_width = SIGN_MAX_WIDTH
	var sign_width := text_width + SIGN_PADDING

	# The plaque: a gold frame with a dark plate inside it, so the sign
	# is a sign and not floating letters.
	var frame := QuadMesh.new()
	frame.size = Vector2(sign_width + 0.7, SIGN_HEIGHT + 0.55)
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color("7a5a1e")
	frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var frame_quad := MeshInstance3D.new()
	frame_quad.mesh = frame
	frame_quad.material_override = frame_mat
	frame_quad.position = SIGN_POS + Vector3(0.0, 0.0, -0.12)
	frame_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(frame_quad)

	var plate := QuadMesh.new()
	plate.size = Vector2(sign_width, SIGN_HEIGHT)
	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Color("0d0e16")
	plate_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var plate_quad := MeshInstance3D.new()
	plate_quad.mesh = plate
	plate_quad.material_override = plate_mat
	plate_quad.position = SIGN_POS + Vector3(0.0, 0.0, -0.06)
	plate_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plate_quad)

	var label := Label3D.new()
	label.text = level_name
	label.font = load("res://fonts/lato-bold.ttf")
	label.font_size = 132
	label.pixel_size = pixel_size
	label.modulate = Color("f0c65a")
	# The heavy ink outline is the Balatro look: chunky letters with a
	# dark edge, so they read against the plate.
	label.outline_size = 16
	label.outline_modulate = Color("120e08")
	label.position = SIGN_POS
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)

	# The sign breathes, very slightly, so it is not quite the same thing
	# twice — the same trick the menu's title uses.
	var tween := label.create_tween()
	tween.set_loops()
	tween.tween_property(label, "modulate", Color("fff0b8"), 2.4).set_trans(Tween.TRANS_SINE)
	tween.tween_property(label, "modulate", Color("e0b040"), 2.4).set_trans(Tween.TRANS_SINE)


# --------------------------------------------------------------------------
# The floor
# --------------------------------------------------------------------------
## The floor the table stands on.
##
## The scene's own floor slab is a CSG box, and a CSG box does NOT take a
## `material_override` from the shape -- it draws its generated mesh with
## the default material. The result was two bright tan wedges of floor
## either side of the table, catching the key light at a grazing angle,
## which read as light leaking in from nowhere.
##
## So the floor is a real plane laid over the slab, in the darkest tone
## of the cloth. It sits a hair above the slab, so the slab is never
## seen.
func _build_floor() -> void:
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "RoomFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(FLOOR_SIZE_X, FLOOR_SIZE_Z)
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(0.0, FLOOR_TOP + 0.01, 0.0)
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := StandardMaterial3D.new()
	# Near-black, and deliberately NOT the cloth's tone. A floor in the
	# cloth's colour catches the key light and reads as a bright wedge
	# either side of the table; the floor of a dark room should be the
	# darkest thing in it.
	mat.albedo_color = Color("07080d")
	mat.roughness = 0.95
	mat.metallic = 0.0
	floor_mesh.material_override = mat
	add_child(floor_mesh)


# --------------------------------------------------------------------------
# Lights
# --------------------------------------------------------------------------
func _build_lights() -> void:
	# The scene's own DirectionalLight3D becomes the warm key light.
	var key := _find_key_light()
	if key != null:
		key.rotation = Vector3(
			deg_to_rad(KEY_PITCH_DEG), deg_to_rad(KEY_YAW_DEG), 0.0
		)
		key.light_color = KEY_LIGHT
		key.light_energy = 1.25
		key.shadow_enabled = true
		key.shadow_bias = 0.02
		key.shadow_normal_bias = 0.8
		key.shadow_blur = 1.4
		key.directional_shadow_max_distance = 48.0
		key.light_angular_distance = 1.2

	# A cool fill from the opposite corner so the shadow sides are not dead.
	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.light_color = FILL_LIGHT
	fill.light_energy = 0.30
	fill.shadow_enabled = false
	fill.rotation = Vector3(deg_to_rad(-60.0), deg_to_rad(-144.0), 0.0)
	add_child(fill)

	# The lamp over the table — this is what makes the middle of the cloth
	# brighter than the edges.
	#
	# It is deliberately TIGHT. A wide lamp lights the whole room and the
	# room stops reading as a room; a narrow one throws a pool of light
	# onto the cloth and lets everything past the rail fall into the dark.
	var lamp := OmniLight3D.new()
	lamp.name = "TableLamp"
	lamp.position = LAMP_POS
	lamp.light_color = Color(1.0, 0.88, 0.70)
	lamp.light_energy = LAMP_ENERGY
	lamp.omni_range = LAMP_RANGE
	lamp.omni_attenuation = 1.6
	lamp.shadow_enabled = false
	add_child(lamp)


func _find_key_light() -> DirectionalLight3D:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is DirectionalLight3D:
			return child
	return null


## Flash the cloth.
##
## The table reacts to the news along with everything else: when the dice
## make a better hand, the cloth pulses in the hand's colour. The felt's
## material has no emission of its own, so this switches it on for a moment
## and fades it back out.
##
## Called by arena_fx.gd, which owns the timing of the game's flourishes.
func flash_cloth(colour: Color, energy: float = 0.45) -> void:
	var felt := get_node_or_null("Felt") as MeshInstance3D
	if felt == null:
		return
	var mat := felt.material_override as StandardMaterial3D
	if mat == null:
		return
	mat.emission_enabled = true
	mat.emission = colour
	mat.emission_energy_multiplier = 0.0
	var tween := create_tween()
	tween.tween_property(mat, "emission_energy_multiplier", energy, 0.10) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "emission_energy_multiplier", 0.0, 0.55) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


# --------------------------------------------------------------------------
# The walls go invisible, the floor slab takes the table's darkest tone
# --------------------------------------------------------------------------
## The scene's own shells are COLLISION and nothing else.
##
## A CSG shape does not take a `material_override` from the shape — it
## draws its generated mesh with the default material — so the walls and
## the floor slab were lighting up as pale tan wedges either side of the
## table, which read as light leaking in from nowhere.
##
## The visible room is built instead from the backdrop quads (unlit, with
## the light baked into their texture), the wall caps, and the floor plane
## in _build_floor(). The CSG shapes stay in the scene so the dice still
## bounce off them; they are simply not drawn.
func _style_shell() -> void:
	var parent := get_parent()
	if parent == null:
		return
	for node_name in ["Floor", "FrontWall", "LeftWall", "RightWall"]:
		var node := parent.get_node_or_null(NodePath(node_name))
		if node == null:
			continue
		# The walls are fourteen units tall. If they cast shadows they
		# throw one right across the cloth, so the scenery is lit but does
		# not block the light.
		if node is GeometryInstance3D:
			var geo := node as GeometryInstance3D
			geo.visible = false
			geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for child in node.get_children(true):
			if child is MeshInstance3D:
				var mesh := child as MeshInstance3D
				mesh.visible = false
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --------------------------------------------------------------------------
# The cloth texture
# --------------------------------------------------------------------------
## Builds the felt texture from scratch: fibre noise over a slow mottle, a
## cross-hatched weave, a radial vignette baked in, a painted double gold
## border and a scatter of faint suit motifs.
##
## The colour is this table's colour, so each table gets its own texture.
func _make_felt_texture() -> ImageTexture:
	var felt_lit: Color = _palette.get("lit", Color("1c6f5c"))
	var felt_mid: Color = _palette.get("mid", Color("12483c"))
	var felt_shadow: Color = _palette.get("shadow", Color("0d2f28"))
	var motif_ink: Color = _palette.get("motif", Color("a8dcc4"))
	var w := 256
	# Match the cloth's proportions so the weave is not stretched.
	var h := int(round(float(w) * (FELT_Z1 - FELT_Z0) / (FELT_X1 - FELT_X0)))
	var felt_w := FELT_X1 - FELT_X0
	var felt_d := FELT_Z1 - FELT_Z0

	var fibre := FastNoiseLite.new()
	fibre.noise_type = FastNoiseLite.TYPE_SIMPLEX
	fibre.seed = 1337
	fibre.frequency = 0.5
	fibre.fractal_type = FastNoiseLite.FRACTAL_FBM
	fibre.fractal_octaves = 2

	var blotch := FastNoiseLite.new()
	blotch.noise_type = FastNoiseLite.TYPE_SIMPLEX
	blotch.seed = 977
	blotch.frequency = 0.035
	blotch.fractal_type = FastNoiseLite.FRACTAL_FBM
	blotch.fractal_octaves = 2

	# The weave: a three-texel cross-hatch, precomputed.
	var weave := PackedFloat32Array()
	weave.resize(maxi(w, h))
	for x in maxi(w, h):
		weave[x] = 0.5 + 0.5 * cos(TAU * float(x) / 3.0)

	var data := PackedByteArray()
	data.resize(w * h * 4)

	for y in h:
		for x in w:
			var u := (float(x) + 0.5) / float(w)
			var v := (float(y) + 0.5) / float(h)

			# The vignette, baked into the cloth so the middle is the
			# brightest thing on screen even before the lamp is added.
			# u runs along +x and v along +z on a PlaneMesh, so the
			# centre of the pool sits a little forward of the middle.
			var dx := (u - 0.5) * felt_w - 0.7
			var dz := (v - 0.5) * felt_d + 1.47
			var r := sqrt(dx * dx + dz * dz) / 9.5
			var vig := 1.0 - 0.38 * smoothstep(0.25, 1.35, r)

			# The cloth itself: fine fibre over a slow mottle, plus the
			# cross-hatch of the weave.
			var grain := fibre.get_noise_2d(float(x), float(y))
			var mottle := blotch.get_noise_2d(float(x), float(y))
			var cross := (weave[x] - 0.5) * 0.5 + (weave[y] - 0.5) * 0.5
			var bright := 1.0 + 0.075 * grain + 0.045 * mottle + 0.07 * cross

			var col := felt_mid.lerp(
				felt_lit, clampf((vig - 0.5) / 0.5, 0.0, 1.0)
			)
			col = col.lerp(felt_shadow, 1.0 - vig)
			col *= bright

			# The painted border: two thin gold lines just inside the rail,
			# with a groove between them.
			var edge: int = mini(mini(x, w - 1 - x), mini(y, h - 1 - y))
			if edge >= 16 and edge <= 19:
				col = col.lerp(FELT_GOLD, 0.80)
			elif edge >= 24 and edge <= 25:
				col = col.lerp(FELT_GOLD, 0.55)
			elif edge >= 20 and edge <= 23:
				col *= 0.66
			elif edge == 15:
				col *= 0.80

			# Faint suit motifs, like the pattern printed on a real cloth.
			var cell_x := int(floor(u * MOTIF_COLS))
			var cell_y := int(floor(v * MOTIF_ROWS))
			var gx := (u * MOTIF_COLS - float(cell_x)) * 4.0
			var gy := -(v * MOTIF_ROWS - float(cell_y)) * 4.0
			if absf(gx) < 1.15 and absf(gy) < 1.15:
				var index := cell_x + cell_y * MOTIF_COLS
				if _suit_hit(index, gx, gy):
					col = col.lerp(motif_ink, 0.075)

			var i := (y * w + x) * 4
			data[i] = col.r8
			data[i + 1] = col.g8
			data[i + 2] = col.b8
			data[i + 3] = 255

	var image := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	return ImageTexture.create_from_image(image)


## Is the point (x, y) inside the suit for this cell? y points up.
func _suit_hit(index: int, x: float, y: float) -> bool:
	match index % 4:
		0:
			return _hit_heart(x, y)
		1:
			return _hit_spade(x, y)
		2:
			return _hit_club(x, y)
		_:
			return _hit_diamond(x, y)


## The heart: (x²+y²-1)³ - x²y³ = 0, point down.
func _hit_heart(x: float, y: float) -> bool:
	var a := x * x + y * y - 1.0
	return a * a * a - x * x * y * y * y <= 0.0


## The spade: a heart flipped over, with a stem.
func _hit_spade(x: float, y: float) -> bool:
	if _hit_heart(x, -y):
		return true
	if y <= -0.55 and y >= -1.15:
		var t := (-0.55 - y) / 0.6
		if absf(x) <= 0.20 + 0.14 * t:
			return true
	return false


## The club: three lobes and a stem.
func _hit_club(x: float, y: float) -> bool:
	var r := 0.42
	if x * x + (y - 0.38) * (y - 0.38) <= r * r:
		return true
	if (x + 0.42) * (x + 0.42) + (y + 0.16) * (y + 0.16) <= r * r:
		return true
	if (x - 0.42) * (x - 0.42) + (y + 0.16) * (y + 0.16) <= r * r:
		return true
	if y <= -0.20 and y >= -1.00:
		var t := (-0.20 - y) / 0.80
		if absf(x) <= 0.26 - 0.16 * t:
			return true
	return false


## The diamond.
func _hit_diamond(x: float, y: float) -> bool:
	return absf(x) * 1.15 + absf(y) <= 1.0
