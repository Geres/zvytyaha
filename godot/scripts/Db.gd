extends Node
## Дані гри, перенесені з браузерної версії: юніти, здібності, раси, загони ворогів, фігурки.

var U: Dictionary = {}        # юніти
var LOOKS: Dictionary = {}
var ABL: Dictionary = {}      # здібності: ключ -> [назва, опис]
var RACE: Dictionary = {}
var ALIGN: Dictionary = {}
var HATE: Dictionary = {}
var SPELLS: Array = []
var SLOT: Array = []
var FSLOT: Array = []
var ROCKS: Array = []
var REGS: Array = []
var BOSSES: Dictionary = {}   # боси рогалика: загін-основа -> {n, item, clan}
var CLANS: Dictionary = {}    # володіння босів: {n, c, mode, kin}
var ITEMS: Dictionary = {}
var GEN := {1: [], 2: [], 3: []}
var _icon_cache := {}

func item_icon(id: String) -> Texture2D:
	if not _icon_cache.has(id):
		var im := Image.new()
		im.load_svg_from_string(String(ITEMS.items[id].svg), 1.0)
		_icon_cache[id] = ImageTexture.create_from_image(im)
	return _icon_cache[id]
var MORN: Dictionary = {}
var START_ARMY: Dictionary = {}
var FIG: Dictionary = {}      # межі фігурок у координатах SVG
var _tex: Dictionary = {}

const FIG_SCALE := 2.0        # з якою роздільністю растеризувати фігурки

func _ready() -> void:
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/game.json"))
	LOOKS = JSON.parse_string(FileAccess.get_file_as_string("res://data/looks.json"))
	U = j.units; ABL = j.abl; RACE = j.race; ALIGN = j.align; HATE = j.hate
	SPELLS = j.spells; SLOT = j.slot; FSLOT = j.fslot; ROCKS = j.rocks
	REGS = j.regs; MORN = j.morn; START_ARMY = j.army
	ITEMS = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))
	for id in ITEMS.items:
		var tr := int(ITEMS.items[id].tier)
		if tr < 4 and not ITEMS.items[id].get("boss", false): GEN[tr].append(id)
	FIG = JSON.parse_string(FileAccess.get_file_as_string("res://data/figs.json"))
	_evo_alias()
	var bj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/bosses.json"))
	BOSSES = bj.bosses; CLANS = bj.clans
	for b in BOSSES:   # бос — окрема істота rgb_<основа>: одна, велика, з власним ім'ям; здоров'я й шкоду задає забіг
		var u: Dictionary = (U[b] as Dictionary).duplicate(true)
		for k in ["evo", "stage", "root", "ult", "ult2"]: u.erase(k)
		u.n = BOSSES[b].n; u.price = 0; u.lead = 0; u.evo_only = true; u.rgboss = true; u.a = int(u.a) + 3; u.d = int(u.d) + 3
		if not (u.ab as Array).has("fearless"): u.ab.append("fearless")
		U["rgb_" + str(b)] = u
		ALIAS["rgb_" + str(b)] = [look_of(b), "#" + Color(str(ALIAS[b][1]) if ALIAS.has(b) else "#ffffff").lerp(Color(str(CLANS[BOSSES[b].clan].c)).lightened(0.4), 0.35).to_html(false)]

## нові елітні загони показуються моделлю й портретом схожого загону (з іншим відтінком)
var ALIAS := {"porcupine": ["panther", "#7a5434"], "porcupine_king": ["panther", "#7a5434"], "wolf_alpha": ["wolf", "#f0f0ff"], "eagle_storm": ["eagle", "#8ab0ff"], "bear_great": ["bear", "#5a3a20"], "lionguard": ["royalguard", "#ffe08a"], "moonarcher": ["ranger", "#b8c8ff"], "anvilguard": ["dwarf", "#c8c8d0"], "orcjugger": ["troll", "#c09070"],
	"bonedragon": ["dragon", "#f0ead8"], "archdevil": ["pitlord", "#ff9090"], "frostwitch": ["shaman", "#d0f0ff"], "kingbasilisk": ["basilisk", "#c0e090"],
	"ram": ["flamecannon", "#a07850"], "catapult": ["ballista", "#d0b080"]}
## загони лише для героя: звірі-компаньйони та еволюції (Просунуті ★, Елітні ★★)
func player_only(t: String) -> bool:
	return U.has(t) and (bool(U[t].get("pet", false)) or bool(U[t].get("evo_only", false)))

## вигляд еволюцій: модель базового загону, просунуті — сріблястий відтінок, елітні — золотий
func _evo_alias() -> void:
	for t in U:
		var st := int(U[t].get("stage", 0))
		if st == 0: continue
		var root := str(U[t].get("root", ""))
		var base := root; var tint: Color = [Color.WHITE, Color("#e4ecff"), Color("#ffd27a"), Color("#ff9a6a")][clampi(st, 0, 3)]
		if ALIAS.has(root):
			base = str(ALIAS[root][0]); tint = Color(str(ALIAS[root][1])).lerp(tint, 0.5)
		ALIAS[t] = [base, "#" + tint.to_html(false)]

func look_of(t: String) -> String:
	return str(ALIAS[t][0]) if ALIAS.has(t) else t

func fig_tex(t: String, side: String) -> Texture2D:
	t = look_of(t)
	var key := t + "_" + side
	if _tex.has(key):
		return _tex[key]
	var img := Image.new()
	var svg: String = FIG[key].svg if FIG.has(key) else ""
	if svg == "" or img.load_svg_from_string(svg, FIG_SCALE) != OK:
		img = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex[key] = tex
	return tex

func tex(n: String) -> Texture2D:
	if not _tex.has("t:" + n):
		_tex["t:" + n] = load("res://data/tex/%s.png" % n)
	return _tex["t:" + n]

func font(bold := false) -> Font:
	return load("res://data/fonts/LiberationSerif-%s.ttf" % ("Bold" if bold else "Regular"))

func fig_origin(t: String, side: String) -> Vector2:
	t = look_of(t)
	var m = FIG[t + "_" + side].b if FIG.has(t + "_" + side) else [-20, -50, 40, 52]
	return Vector2(m[0], m[1])

func align_of(t: String) -> String:
	return ALIGN.get(U[t].race, "neutral")

func has_ab(t: String, a: String) -> bool:
	return U[t].ab.has(a)

# назви здібностей із підказкою при наведенні (BBCode для RichTextLabel)
func abl_bb(t: String, col := "#d8c48a") -> String:
	var out := []
	for a in U[t].ab:
		if ABL.has(a):
			var desc := String(ABL[a][1]).replace("[", "(").replace("]", ")").replace("'", "’").replace("\"", "”")
			out.append("[hint=%s: %s][color=%s][u]%s[/u][/color][/hint]" % [ABL[a][0], desc, col, ABL[a][0]])
	return ", ".join(out)

func abl_list(t: String) -> Array:
	var out := []
	for a in U[t].ab:
		if ABL.has(a):
			out.append(ABL[a])
	return out

func race_name(r: String) -> String:
	var v = RACE.get(r, r)
	return v if v is String else str(v)

# ---------- біоми: перефарбована палітра KayKit ----------
var _biome_mats := {}

func apply_biome(n: Node, b: String) -> void:
	var ms: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D: ms.append(n)
	for mi in ms:
		if mi.mesh == null: continue
		for i in mi.mesh.get_surface_count():
			var base = mi.mesh.surface_get_material(i)
			if not (base is BaseMaterial3D) or base.albedo_texture == null: continue
			var terr: bool = str(base.albedo_texture.resource_path).get_file() == "hexagons_medieval.png" or str(base.albedo_texture.resource_name).find("hexagons") >= 0
			if not terr: continue   # лише палітра місцевості: кольори загонів (еволюції, дракони, звірі) не чіпати
			if b == "" or b == "meadow":
				mi.set_surface_override_material(i, null); continue
			var key := "%d:%s" % [base.get_instance_id(), b]
			if not _biome_mats.has(key):
				var src_path: String = base.albedo_texture.resource_path
				if src_path.get_file() != "hexagons_medieval.png" and base.albedo_texture.resource_name.find("hexagons") < 0:
					_biome_mats[key] = null
				else:
					var m: BaseMaterial3D = base.duplicate()
					m.albedo_texture = tex("pal_" + b)
					m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
					if b == "volcano" and base.resource_name.to_lower().find("water") >= 0:
						m.emission_enabled = true; m.emission_texture = m.albedo_texture; m.emission_energy_multiplier = 0.8
					_biome_mats[key] = m
			if _biome_mats[key] != null:
				mi.set_surface_override_material(i, _biome_mats[key])

# ---------- іконки навичок (гліфи game-icons.net) ----------
var _skill_glyphs := {}
var _skill_tex := {}
func skill_icon(ic: String, bg: Color, fg: Color) -> Texture2D:
	var key := "%s|%s|%s" % [ic, bg.to_html(), fg.to_html()]
	if not _skill_tex.has(key):
		if _skill_glyphs.is_empty():
			_skill_glyphs = JSON.parse_string(FileAccess.get_file_as_string("res://data/skill_icons.json"))
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="-16 -16 32 32"><circle r="15" fill="#%s" stroke="#1a1208" stroke-width="1.2"/><g fill="#%s" transform="translate(-11 -11) scale(0.043)">%s</g></svg>' % [bg.to_html(false), fg.to_html(false), _skill_glyphs.get(ic, "")]
		var im := Image.new(); im.load_svg_from_string(svg, 1.0)
		_skill_tex[key] = ImageTexture.create_from_image(im)
	return _skill_tex[key]
