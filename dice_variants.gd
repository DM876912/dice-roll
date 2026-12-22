extends RefCounted
## Registry of dice appearance variants — "Tier 1" variants.
##
## A variant changes how a die LOOKS. It never changes the mesh, the
## collision shape, the face count, or the face values. Every variant reuses
## the same DiceTest1.glb mesh and overrides the two surface materials that
## mesh already has:
##
##   surface 0 = "Dice" — the body
##   surface 1 = "Hole" — the recessed pip cavities
##
## Splitting the pips onto their own surface is the whole trick: the body
## and the pips can be dressed independently (gold body + black pips,
## black body + glowing pips, etc.) without touching Blender.
##
## Because the mesh's UVs are a clean 4x4 atlas with one cell per face, a
## single texture can also dress each face separately — the marble variant
## below uses a procedural noise texture for its body.
##
## Adding a variant = adding an entry to SPECS. No other file needs to know
## about it (the inventory slot list in world.gd references variants by id).

const VARIANT_IDS := [
	"classic",
	"bone",
	"obsidian",
	"gold",
	"crimson",
	"glass",
	"ember",
	"marble",
	"harmony",
	"twin",
	"quorum",
	"solo",
	"drift",
	"unbroken",
	"defiant",
	"threshold",
	"parity",
	"fuse",
]

# Per-variant material + accent description.
#   body_color/body_metallic/body_roughness — the "Dice" surface
#   pip_color/pip_metallic/pip_roughness     — the "Hole" surface
#   pip_emission                               — optional glow on the pips
#   accent                                     — UI color for this variant
const SPECS := {
	"classic": {
		"name": "Classic",
		"body_color": Color(0.65435397, 0.65435397, 0.65435397),
		"body_metallic": 0.19685039,
		"body_roughness": 0.5,
		"pip_color": Color(0.0, 0.0, 0.0),
		"pip_metallic": 0.0,
		"pip_roughness": 0.5,
		"accent": Color(0.65, 0.65, 0.65),
	},
	"bone": {
		"name": "Bone",
		"body_color": Color(0.88, 0.86, 0.80),
		"body_metallic": 0.0,
		"body_roughness": 0.55,
		"pip_color": Color(0.08, 0.07, 0.06),
		"pip_metallic": 0.0,
		"pip_roughness": 0.60,
		"accent": Color(0.86, 0.83, 0.74),
	},
	"obsidian": {
		"name": "Obsidian",
		"body_color": Color(0.035, 0.035, 0.045),
		"body_metallic": 0.55,
		"body_roughness": 0.12,
		"pip_color": Color(0.50, 0.50, 0.56),
		"pip_metallic": 0.90,
		"pip_roughness": 0.08,
		"accent": Color(0.42, 0.42, 0.52),
	},
	"gold": {
		"name": "Gold",
		"body_color": Color(1.00, 0.78, 0.30),
		"body_metallic": 1.0,
		"body_roughness": 0.22,
		"pip_color": Color(0.12, 0.09, 0.04),
		"pip_metallic": 0.0,
		"pip_roughness": 0.50,
		"accent": Color(1.00, 0.78, 0.30),
	},
	"crimson": {
		"name": "Crimson",
		"body_color": Color(0.42, 0.03, 0.05),
		"body_metallic": 0.10,
		"body_roughness": 0.38,
		"pip_color": Color(0.95, 0.88, 0.82),
		"pip_metallic": 0.0,
		"pip_roughness": 0.45,
		"accent": Color(0.85, 0.25, 0.30),
	},
	"glass": {
		"name": "Glass",
		"body_color": Color(0.75, 0.86, 0.96, 0.18),
		"body_metallic": 0.0,
		"body_roughness": 0.05,
		"pip_color": Color(0.95, 0.98, 1.00, 0.90),
		"pip_metallic": 0.0,
		"pip_roughness": 0.10,
		"accent": Color(0.62, 0.85, 0.98),
	},
	"ember": {
		"name": "Ember",
		"body_color": Color(0.12, 0.07, 0.06),
		"body_metallic": 0.0,
		"body_roughness": 0.70,
		"pip_color": Color(1.00, 0.45, 0.12),
		"pip_metallic": 0.0,
		"pip_roughness": 0.40,
		"pip_emission": Color(1.00, 0.35, 0.06),
		"pip_emission_energy": 3.0,
		"accent": Color(1.00, 0.48, 0.16),
	},
	"marble": {
		"name": "Marble",
		"body_color": Color(0.92, 0.90, 0.86),
		"body_metallic": 0.0,
		"body_roughness": 0.45,
		"pip_color": Color(0.10, 0.10, 0.12),
		"pip_metallic": 0.0,
		"pip_roughness": 0.50,
		"accent": Color(0.78, 0.76, 0.72),
	},
	"harmony": {
		"name": "Harmony",
		"body_color": Color(0.16, 0.52, 0.55),
		"body_metallic": 0.0,
		"body_roughness": 0.40,
		"pip_color": Color(0.85, 0.98, 1.00),
		"pip_metallic": 0.0,
		"pip_roughness": 0.25,
		"pip_emission": Color(0.30, 0.90, 0.95),
		"pip_emission_energy": 2.0,
		"accent": Color(0.30, 0.78, 0.82),
	},
	"twin": {
		"name": "Twin",
		"body_color": Color(0.42, 0.28, 0.62),
		"body_metallic": 0.0,
		"body_roughness": 0.42,
		"pip_color": Color(0.92, 0.88, 1.00),
		"pip_metallic": 0.0,
		"pip_roughness": 0.30,
		"accent": Color(0.60, 0.48, 0.88),
	},
	"quorum": {
		"name": "Quorum",
		"body_color": Color(0.20, 0.46, 0.26),
		"body_metallic": 0.0,
		"body_roughness": 0.48,
		"pip_color": Color(0.88, 0.96, 0.80),
		"pip_metallic": 0.0,
		"pip_roughness": 0.40,
		"accent": Color(0.44, 0.74, 0.46),
	},
	"solo": {
		"name": "Solo",
		"body_color": Color(0.58, 0.30, 0.14),
		"body_metallic": 0.0,
		"body_roughness": 0.44,
		"pip_color": Color(0.98, 0.88, 0.72),
		"pip_metallic": 0.0,
		"pip_roughness": 0.42,
		"accent": Color(0.80, 0.46, 0.22),
	},
	"drift": {
		"name": "Drift",
		"body_color": Color(0.36, 0.42, 0.52),
		"body_metallic": 0.15,
		"body_roughness": 0.60,
		"pip_color": Color(0.78, 0.84, 0.92),
		"pip_metallic": 0.0,
		"pip_roughness": 0.55,
		"accent": Color(0.54, 0.62, 0.74),
	},
	"unbroken": {
		"name": "Unbroken",
		"body_color": Color(0.30, 0.30, 0.34),
		"body_metallic": 0.55,
		"body_roughness": 0.28,
		"pip_color": Color(1.00, 0.72, 0.30),
		"pip_metallic": 0.30,
		"pip_roughness": 0.20,
		"accent": Color(0.86, 0.60, 0.25),
	},
	"defiant": {
		"name": "Defiant",
		"body_color": Color(0.52, 0.12, 0.10),
		"body_metallic": 0.0,
		"body_roughness": 0.36,
		"pip_color": Color(1.00, 0.86, 0.60),
		"pip_metallic": 0.0,
		"pip_roughness": 0.40,
		"accent": Color(0.92, 0.36, 0.22),
	},
	"threshold": {
		"name": "Threshold",
		"body_color": Color(0.24, 0.40, 0.22),
		"body_metallic": 0.0,
		"body_roughness": 0.50,
		"pip_color": Color(0.10, 0.12, 0.10),
		"pip_metallic": 0.0,
		"pip_roughness": 0.45,
		"accent": Color(0.50, 0.78, 0.45),
	},
	"parity": {
		"name": "Parity",
		"body_color": Color(0.12, 0.12, 0.14),
		"body_metallic": 0.20,
		"body_roughness": 0.34,
		"pip_color": Color(0.95, 0.95, 1.00),
		"pip_metallic": 0.0,
		"pip_roughness": 0.22,
		"accent": Color(0.86, 0.86, 0.95),
	},
	"fuse": {
		"name": "Fuse",
		"body_color": Color(0.22, 0.12, 0.08),
		"body_metallic": 0.0,
		"body_roughness": 0.68,
		"pip_color": Color(1.00, 0.72, 0.25),
		"pip_metallic": 0.0,
		"pip_roughness": 0.38,
		"pip_emission": Color(1.00, 0.55, 0.12),
		"pip_emission_energy": 4.0,
		"accent": Color(1.00, 0.66, 0.25),
	},
}

# Cache so the same variant id always hands back the same material
# instances — no point rebuilding noise textures every time a die spawns.
static var _cache: Dictionary = {}

# Cache for the pixel-art icons, for the same reason: the shop rebuilds its
# rows on every refresh, and reloading eighteen textures each time is waste.
static var _icon_cache: Dictionary = {}


## The pixel-art icon for a variant, from art/dice/.
##
## The icons are generated from THIS file's colour data by
## tools/make_die_art.py, so an icon can never disagree with the die it
## stands for. Returns null if the artwork is missing, so a missing file
## leaves a gap in the UI rather than crashing the game.
static func get_icon(variant_id: String) -> Texture2D:
	var id := variant_id
	if not SPECS.has(id):
		id = "bone"
	if not _icon_cache.has(id):
		var path := "res://art/dice/%s.png" % id
		if ResourceLoader.exists(path):
			_icon_cache[id] = load(path)
		else:
			_icon_cache[id] = null
	return _icon_cache[id]


## Look up a variant definition by id. Unknown ids fall back to "bone"
## rather than erroring, so a typo in the inspector can't break the game.
static func get_definition(id: String) -> Dictionary:
	if not SPECS.has(id):
		id = "bone"
	if not _cache.has(id):
		var spec: Dictionary = SPECS[id]
		_cache[id] = {
			"id": id,
			"name": spec["name"],
			"body": _make_body_material(id, spec),
			"pips": _make_pip_material(spec),
			"accent": spec["accent"],
		}
	return _cache[id]


## Convenience accessor for the UI accent color.
static func get_accent(id: String) -> Color:
	return get_definition(id)["accent"]


## Convenience accessor for the display name.
static func get_display_name(id: String) -> String:
	return get_definition(id)["name"]


# Body material for a variant.
#
# Culling is left double-sided on purpose: the source GLB declares
# doubleSided=true on both its materials, and the body mesh is carved
# through where the pip cavities are. Matching the source exactly means a
# variant looks identical to the current die apart from its colors — no
# see-through artifacts appearing at the carved openings.
static func _make_body_material(id: String, spec: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Variant_%s_Body" % id
	var body_color: Color = spec["body_color"]
	mat.albedo_color = body_color
	mat.metallic = spec["body_metallic"]
	mat.roughness = spec["body_roughness"]
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Glass is translucent — alpha transparency so you can see through the
	# die to the far wall.
	if body_color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Marble gets a procedural noise texture as its albedo. FastNoiseLite +
	# NoiseTexture2D are built into Godot, so this needs no external art
	# file at all — the mottling is generated at runtime.
	if id == "marble":
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		noise.frequency = 0.025
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 4

		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.55, 0.52, 0.48))
		ramp.set_color(1, Color(0.94, 0.93, 0.90))
		ramp.add_point(0.45, Color(0.78, 0.75, 0.70))
		ramp.add_point(0.70, Color(0.62, 0.60, 0.58))

		var tex := NoiseTexture2D.new()
		tex.width = 256
		tex.height = 256
		tex.seamless = true
		tex.noise = noise
		tex.color_ramp = ramp
		mat.albedo_texture = tex
		# The texture multiplies the albedo color, so keep the base color
		# white-ish or the texture gets muddied.
		mat.albedo_color = Color(1, 1, 1)

	return mat


# Pip material for a variant. The pip cavities are concave, so this material
# must be double-sided — with back-face culling on, you'd see straight
# through the dimples into the die.
static func _make_pip_material(spec: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Variant_Pips"
	var pip_color: Color = spec["pip_color"]
	mat.albedo_color = pip_color
	mat.metallic = spec["pip_metallic"]
	mat.roughness = spec["pip_roughness"]
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if pip_color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	if spec.has("pip_emission"):
		mat.emission_enabled = true
		mat.emission = spec["pip_emission"]
		mat.emission_energy_multiplier = spec["pip_emission_energy"]

	return mat
