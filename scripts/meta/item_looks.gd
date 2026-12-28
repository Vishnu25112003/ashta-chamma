class_name ItemLooks
## How every collection item looks on the table. The pictures on the cards are photos of the same
## models and looks (build_assets.py photos), so a card always shows what you get.
## Keys: tex = surface picture (art/items), scale = its repeats per unit, skin = own shell picture, tint, metal, rough, alpha;
## pawns also: shape (pawn_<shape>.glb), mix = how much the player's colour gives way to tint,
## trim / trim_tex = the ring and foot, gem = its stones, glow = they shine, show = the body on the card.
## In a match the body is always the player's colour, so everyone can tell the pawns apart.
## Cloths: cloth = picture, or tint over the cream cloth.

const DIR := "res://art/items/"
const GOLD := Color("#e9b13f")
const SILVER := Color("#d5dae0")

const LOOKS := {
	"pawn_classic": {"show": Color("#d3202c"), "rough": 0.25},
	"pawn_glass": {"shape": "gem", "show": Color("#8fe3f5"), "alpha": 0.72, "rough": 0.05, "trim": SILVER},
	"pawn_rosewood": {"shape": "spire", "show": Color("#b0602c"), "tex": "rosewood", "rough": 0.4, "scale": 2.2, "trim": Color("#f0c04a")},
	"pawn_brass": {"shape": "lamp", "show": Color("#e0a63c"), "tint": Color("#d9a441"), "mix": 0.2, "metal": 0.85, "rough": 0.24, "trim": GOLD, "gem": Color("#ff8a1e"), "glow": 1.0},
	"pawn_clay": {"shape": "temple", "show": Color("#d9774a"), "tex": "crackle", "rough": 0.3, "scale": 2.0, "trim": Color("#f1e6d2")},
	"pawn_marble": {"shape": "dome", "show": Color("#ffffff"), "tex": "marble", "tint": Color.WHITE, "mix": 0.25, "rough": 0.1, "scale": 1.6, "trim": GOLD},
	"pawn_silver": {"shape": "fluted", "show": Color("#e4e8ee"), "tex": "hammered", "metal": 0.85, "rough": 0.25, "scale": 2.5, "trim": SILVER},
	"pawn_pearl": {"shape": "beads", "show": Color("#f0b9cf"), "tex": "pearl", "tint": Color.WHITE, "mix": 0.3, "rough": 0.08, "scale": 1.5, "trim": Color("#fff6ee")},
	"pawn_temple": {"shape": "gopuram", "show": Color("#e8641c"), "rough": 0.3, "trim": GOLD},
	"pawn_lotus": {"shape": "lotus", "show": Color("#f0669a"), "tint": Color.WHITE, "mix": 0.12, "rough": 0.3, "trim": Color("#4f9a4a"), "gem": Color("#ffd23c")},
	"pawn_jade": {"shape": "bell", "show": Color("#2fa866"), "tex": "jade", "rough": 0.1, "scale": 1.8, "trim": GOLD},
	"pawn_royal": {"shape": "crown", "show": Color("#a3122a"), "rough": 0.12, "trim": GOLD, "gem": Color("#ff2f48")},
	"pawn_filigree": {"shape": "dome", "show": Color("#f6c95e"), "tex": "filigree", "rough": 0.2, "scale": 2.6, "trim": GOLD},
	"pawn_peacock": {"shape": "peacock", "show": Color("#0f7f9a"), "rough": 0.12, "trim_tex": "peacock", "scale": 2.6, "gem": Color("#ffcf3a")},
	"pawn_lapis": {"shape": "crown", "show": Color("#1c49c8"), "rough": 0.12, "trim_tex": "lapis", "scale": 2.4, "gem": Color("#ffd768")},
	"pawn_maharaja": {"shape": "imperial", "show": Color("#f0b433"), "tint": GOLD, "mix": 0.12, "metal": 0.9, "rough": 0.16, "trim": GOLD, "gem": Color("#e0142f")},

	"cowrie_ivory": {},
	"cowrie_tiger": {"skin": true, "rough": 0.15},
	"cowrie_zebra": {"skin": true, "rough": 0.15},
	"cowrie_golden": {"tint": Color(1.0, 0.78, 0.38), "metal": 0.85},
	"cowrie_pearl": {"skin": true, "rough": 0.08},
	"cowrie_rose": {"tint": Color(1.0, 0.7, 0.74)},
	"cowrie_marble": {"skin": true, "rough": 0.12},
	"cowrie_jade": {"skin": true, "rough": 0.1},
	"cowrie_copper": {"tint": Color(0.95, 0.52, 0.34), "metal": 0.85},
	"cowrie_silver": {"skin": true, "metal": 0.85, "rough": 0.25},
	"cowrie_onyx": {"tint": Color(0.28, 0.28, 0.31)},
	"cowrie_lapis": {"skin": true, "rough": 0.1},
	"cowrie_lotus": {"skin": true, "rough": 0.2},
	"cowrie_peacock": {"skin": true, "rough": 0.12},
	"cowrie_filigree": {"skin": true, "rough": 0.15},
	"cowrie_gold24": {"skin": true, "tint": Color(1.0, 0.72, 0.2), "metal": 0.85, "rough": 0.18},

	"cloth_cream": {},
	"cloth_indigo": {"tint": Color(0.62, 0.7, 1.0)},
	"cloth_saffron": {"tint": Color(1.0, 0.82, 0.55)},
	"cloth_emerald": {"tint": Color(0.68, 0.95, 0.74)},
}


static func look(id: String) -> Dictionary:
	return LOOKS.get(id, {})


## Puts a surface picture on a material without needing the model to be unwrapped.
static func _skin(m: StandardMaterial3D, tex: String, scale: float) -> void:
	m.albedo_texture = load(DIR + tex + ".webp")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale


static func pawn_mesh(id: String) -> Mesh:
	var model := (load("res://art/models/pawn_%s.glb" % look(id).get("shape", "classic")) as PackedScene).instantiate()
	var mesh := (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	model.free()
	return mesh


## [body, trim, gem] materials of a pawn in the player's colour.
static func pawn_materials(id: String, color: Color) -> Array[StandardMaterial3D]:
	var l := look(id)
	var body := StandardMaterial3D.new()
	body.albedo_color = color.lerp(l.get("tint", color), l.get("mix", 0.0))
	body.metallic = l.get("metal", 0.0) * 0.4  # full metal mirrors the dark room and hides whose pawn it is
	body.emission_enabled = true
	body.emission = color
	body.emission_energy_multiplier = 0.18
	body.roughness = l.get("rough", 0.35)
	if l.has("alpha"):
		body.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		body.albedo_color.a = l["alpha"]
	if l.has("tex"):
		body.albedo_color = body.albedo_color.lightened(0.15)
		_skin(body, l["tex"], l.get("scale", 2.0))
	var trim := body
	if l.has("trim") or l.has("trim_tex"):
		trim = StandardMaterial3D.new()
		trim.albedo_color = l.get("trim", Color.WHITE)
		trim.roughness = 0.22
		trim.metallic = trim_metal(l)
		if l.has("trim_tex"):
			_skin(trim, l["trim_tex"], l.get("scale", 2.0))
	var gem := StandardMaterial3D.new()
	gem.albedo_color = l.get("gem", color)
	gem.roughness = 0.05
	gem.emission_enabled = true
	gem.emission = gem.albedo_color
	gem.emission_energy_multiplier = l.get("glow", 0.25)
	return [body, trim, gem]


static func trim_metal(l: Dictionary) -> float:
	return 0.85 if l.get("trim") in [GOLD, SILVER] else 0.0


static func dress_pawn(mi: MeshInstance3D, mats: Array[StandardMaterial3D]) -> void:
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i)
		mi.set_surface_override_material(i, mats[maxi(0, ["Body", "Trim", "Gem"].find(m.resource_name if m else ""))])


## What shiny things reflect: a warm room with soft lights.
static func studio(e: Environment) -> void:
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load(DIR + "studio.webp")
	pano.energy_multiplier = 1.6
	e.sky = Sky.new()
	e.sky.sky_material = pano
	e.sky.radiance_size = Sky.RADIANCE_SIZE_128
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY


static func dress_cowrie(node: Node, id: String) -> void:
	var l := look(id)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		m.albedo_color = l.get("tint", Color.WHITE)
		m.metallic = l.get("metal", 0.0)
		if l.has("rough"):
			m.roughness = l["rough"]
		if l.has("skin"):  # its own painted shell; the slit side stays as it is, so throws read the same
			m.albedo_texture = load(DIR + id + ".webp")
		mi.set_surface_override_material(0, m)


static func dress_cloth(node: Node, id: String) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i)
			if base and base.resource_name == "BoardCloth":
				var m := base.duplicate() as StandardMaterial3D
				m.albedo_color = look(id).get("tint", Color.WHITE)
				if not LOOKS.has(id):  # its own woven picture
					m.albedo_texture = load(DIR + id + ".webp")
				mi.set_surface_override_material(i, m)


static func icon(id: String) -> Texture2D:
	return load("res://art/ui/items/%s.webp" % id)
