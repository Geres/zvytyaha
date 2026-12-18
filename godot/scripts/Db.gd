extends Node
## Дані гри, перенесені з браузерної версії: юніти, здібності, раси, загони ворогів, фігурки.

var U: Dictionary = {}        # юніти
var ABL: Dictionary = {}      # здібності: ключ -> [назва, опис]
var RACE: Dictionary = {}
var ALIGN: Dictionary = {}
var HATE: Dictionary = {}
var SPELLS: Array = []
var SLOT: Array = []
var FSLOT: Array = []
var ROCKS: Array = []
var REGS: Array = []
var MORN: Dictionary = {}
var START_ARMY: Dictionary = {}
var FIG: Dictionary = {}      # межі фігурок у координатах SVG
var _tex: Dictionary = {}

const FIG_SCALE := 2.0        # з якою роздільністю растеризувати фігурки

func _ready() -> void:
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/game.json"))
	U = j.units; ABL = j.abl; RACE = j.race; ALIGN = j.align; HATE = j.hate
	SPELLS = j.spells; SLOT = j.slot; FSLOT = j.fslot; ROCKS = j.rocks
	REGS = j.regs; MORN = j.morn; START_ARMY = j.army
	FIG = JSON.parse_string(FileAccess.get_file_as_string("res://data/figs.json"))

func fig_tex(t: String, side: String) -> Texture2D:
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
	var m = FIG[t + "_" + side].b if FIG.has(t + "_" + side) else [-20, -50, 40, 52]
	return Vector2(m[0], m[1])

func align_of(t: String) -> String:
	return ALIGN.get(U[t].race, "neutral")

func has_ab(t: String, a: String) -> bool:
	return U[t].ab.has(a)

func abl_list(t: String) -> Array:
	var out := []
	for a in U[t].ab:
		if ABL.has(a):
			out.append(ABL[a])
	return out

func race_name(r: String) -> String:
	var v = RACE.get(r, r)
	return v if v is String else str(v)
