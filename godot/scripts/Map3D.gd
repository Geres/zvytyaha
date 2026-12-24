extends Control
## Глобальна 3D-карта першої землі: місцевість із шестикутних клітинок KayKit (CC0), дороги, річка з бродами,
## ліси, гори, замок і село, вороги, скрині, прапорці лідерства, портали. Герой ходить по клітинках.

signal start_battle(foe_key: String, st: Array, title: String)
signal to_menu
signal travel(to_land: int)
signal want_save
signal want_settings
signal game_won
signal rogue_ui(what: String)   # кампанія-рогалик: стела, брама, ринок, результат бою забігу

const MW := 24
const MH := 18
const HR := 1.1547
const KK := "res://assets/kaykit/"
# форми доріг і річок: виходи на 6 боків (кут 0°, 60°, …, 300°)
const ROADS := {"hex_road_A": [1,0,0,1,0,0], "hex_road_B": [0,0,0,1,0,1], "hex_road_C": [0,0,0,1,1,0], "hex_road_D": [0,1,0,1,0,1],
	"hex_road_E": [1,0,0,1,0,1], "hex_road_F": [1,1,0,1,0,0], "hex_road_G": [0,0,1,1,1,0], "hex_road_H": [1,0,1,1,1,0],
	"hex_road_I": [0,1,1,0,1,1], "hex_road_J": [1,1,1,1,0,0], "hex_road_K": [0,1,1,1,1,1], "hex_road_L": [1,1,1,1,1,1], "hex_road_M": [0,0,0,1,0,0]}
const RIVERS := {"hex_river_A": [1,0,0,1,0,0], "hex_river_B": [0,0,0,1,0,1], "hex_river_C": [0,0,0,1,1,0], "hex_river_D": [0,1,0,1,0,1],
	"hex_river_E": [1,0,0,1,0,1], "hex_river_F": [1,1,0,1,0,0], "hex_river_G": [0,0,1,1,1,0], "hex_river_H": [1,0,1,1,1,0],
	"hex_river_I": [0,1,1,0,1,1], "hex_river_J": [1,1,1,1,0,0], "hex_river_K": [0,1,1,1,1,1], "hex_river_L": [1,1,1,1,1,1]}

var sea_ok := true       # корабель може плисти водою
var ter := {}          # Vector2i -> "g" трава, "f" ліс, "m" гори, "w" вода, "h" пагорби, "r" річка, "b" будівля
var road := {}         # Vector2i -> true
var cross := {}        # броди: Vector2i -> напрям дороги (0..2)
var objs := {}         # Vector2i -> {kind, key, ...}
var castle := Vector2i(3, 9)
var portals: Array = []
var portal_to := {}      # клітинка порталу -> номер землі
var biome := "meadow"
var R: Dictionary
var world: Node3D
var cam: Camera3D
var yaw := 20.0
var pitch := 56.0
var dist := 17.0
var hero: Node3D
var hero_models: Array = []
var hero_pos := Vector2i.ZERO
var busy := false
var cursor := Vector2i.ZERO
var cursor_on := false
var hover := Vector2i(-1, -1)
var hl_mesh: ImmediateMesh
var path_preview: Array = []
var _scenes := {}
var obj_nodes := {}
# інтерфейс
var top_lbl: RichTextLabel
var army_box: RichTextLabel
var hint_lbl: Label
var panel: PanelContainer
var panel_txt: RichTextLabel
var panel_btns: HFlowContainer
var bview                 # View3D для моделей загонів (спільна логіка вибору моделі)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world = Node3D.new(); add_child(world)
	R = Db.REGS[G.land]
	biome = R.get("bn", "meadow")
	if G.camp >= 3 and biome in ["meadow", "forest", "steppe", "hills", "swamp", ""]: biome = "desert"
	bview = preload("res://scripts/View3D.gd").new()   # лише як «довідник» моделей, у сцену не додаємо
	sea_ok = false
	_generate()
	sea_ok = true
	respawn_tick(false)
	_build_world()
	_build_ui()
	var start := castle + Vector2i(1, 0)
	if G.from_land >= 0:
		for p in portal_to:
			if portal_to[p] == G.from_land:
				for i in ([3, 2, 4, 1, 5, 0] if p.x > 4 else [0, 1, 5, 2, 4, 3]):
					var n := nbr(p, i)
					if passable(n) and not objs.has(n): start = n; break
		G.from_land = -1
	elif G.pos.has(G.land):
		var pp: Array = G.pos[G.land]
		if passable(Vector2i(pp[0], pp[1])): start = Vector2i(pp[0], pp[1])
	G.hero = start
	hero_pos = G.hero
	G.pos[G.land] = [hero_pos.x, hero_pos.y]
	G.visited[G.land] = true
	cursor = hero_pos
	_spawn_hero()
	_update_camera(true)
	_refresh_markers()
	refresh()
	_fog_init()
	if "watch" in G.tbuild.get(str(G.land), []): fog.fill(1); _fog_build()
	_draw_marks()
	_fx_setup()
	if G.holiday(): _holiday_deco()
	minimap = preload("res://scripts/Minimap.gd").new(); minimap.map = self; add_child(minimap)
	minimap.visible = bool(Snd.cfg.minimap)
	Snd.changed.connect(_on_cfg)
	_story.call_deferred()
	if not G.tut.has("visit%d_%d" % [G.land, G.camp]):
		G.tut["visit%d_%d" % [G.land, G.camp]] = true; G.diary_add("Прибув на землю «%s»." % G.land_name(G.land))

# ---------- туман війни ----------
var fog := PackedByteArray()
var fog_mm: MultiMeshInstance3D
func explored(v: Vector2i) -> bool:
	if fog.is_empty() or not bool(Snd.cfg.get("fog", true)): return true
	var i := v.y * MW + v.x
	return i < 0 or i >= fog.size() or fog[i] == 1

func _fog_init() -> void:
	fog.resize(MW * MH); fog.fill(0)
	var sv: String = str(G.get("fogs").get(str(G.land), "")) if G.get("fogs") != null else ""
	if sv.length() == MW * MH:
		for i in sv.length(): fog[i] = 1 if sv[i] == "1" else 0
	if not bool(Snd.cfg.get("fog", true)) or "--pathtest" in OS.get_cmdline_user_args(): fog.fill(1)
	reveal(castle, 3, false); reveal(hero_pos, 4, false)
	for v in obj_nodes: obj_nodes[v].visible = explored(v)
	_fog_build()

func reveal(c: Vector2i, r: int, rebuild := true) -> void:
	if fog.is_empty(): return
	var ch := false
	for y in range(maxi(0, c.y - r - 1), mini(MH, c.y + r + 2)):
		for x in range(maxi(0, c.x - r - 1), mini(MW, c.x + r + 2)):
			var v := Vector2i(x, y); var i := y * MW + x
			if fog[i] == 0 and cube_dist(v, c) <= r:
				fog[i] = 1; ch = true
				if obj_nodes.has(v): obj_nodes[v].visible = true
	if ch:
		var st := ""
		for b in fog: st += "1" if b == 1 else "0"
		G.fogs[str(G.land)] = st
		if rebuild: _fog_build()

func reveal_all() -> void:
	fog.fill(1); reveal(castle, 1)
	for v in obj_nodes: obj_nodes[v].visible = true
	_fog_build()

func _fog_build() -> void:
	if fog_mm == null:
		fog_mm = MultiMeshInstance3D.new(); world.add_child(fog_mm)
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
		var cm := CylinderMesh.new(); cm.top_radius = HR * 1.02; cm.bottom_radius = HR * 1.02; cm.height = 5.0; cm.radial_segments = 6; cm.rings = 1
		var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.albedo_color = Color(0.03, 0.03, 0.05)
		cm.material = mt; mm.mesh = cm; fog_mm.multimesh = mm; fog_mm.material_override = mt
		fog_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cells := []
	for i in fog.size():
		if fog[i] == 0: cells.append(Vector2i(i % MW, i / MW))
	fog_mm.multimesh.instance_count = cells.size()
	for k in cells.size():
		fog_mm.multimesh.set_instance_transform(k, Transform3D(Basis(Vector3.UP, PI / 6), hex_pos(cells[k]) + Vector3(0, 2.4, 0)))

func _path_offer() -> bool:
	if G.path != "" or int(R.get("t", 0)) < 2 or G.camp >= 2: return false
	_show_panel("[b][color=#e8c77a]Роздоріжжя[/color][/b]\nНа межі середніх земель вас зустрічають двоє посланців.\n[b]Світлий орден[/b] пропонує паладинів, тамплієрів і єдинорогів, а за ваші звитяги — більше досвіду (+10%).\n[b]Темне братство[/b] пропонує вампірів, лицарів смерті й суккуб і щедре золото (+15%).\nВибір назавжди.",
		[["Світлий шлях (A)", func(): G.path = "light"; G.karma += 2; G.save(); _hide_panel(); _hint("Ви обрали світлий шлях. Нові воїни чекають у замках."); Snd.jingle("victory")],
		 ["Темний шлях", func(): G.path = "dark"; G.karma -= 1; G.save(); _hide_panel(); _hint("Ви обрали темний шлях. Темні воїни чекають у замках."); Snd.sfx("roar")]], "crossed-swords")
	return true

func _story() -> void:
	if "--pathtest" in OS.get_cmdline_user_args() or OS.get_cmdline_user_args().size() > 0 and not "--storyshot" in OS.get_cmdline_user_args(): return
	if _path_offer(): return
	var key := "story%d" % G.land
	var txt := G.story_text(G.land)
	if txt != "" and not G.tut.has(key):
		G.tut[key] = true; G.story = maxi(G.story, G.land)
		var fpos := hex_pos(castle)
		for bv in objs: if objs[bv].get("boss", false): fpos = hex_pos(bv)
		cutscene(fpos, maxf(7.0, Snd.text_dur(txt) + 1.0))
		_show_panel("[b][color=#e8c77a]Літопис[/color][/b]\n" + txt, [["Вперед (A)", func():
			_hide_panel()
			if G.land == 0: _tip("start", "Клацніть по клітинці, щоб іти. Скрині й знаки лідерства підбираються самі. Замок (зліва) — найм війська. Esc — меню, F5 — швидке збереження.")]], "imperial-crown")
	elif G.season() != "" and not _season_shown:
		_season_shown = true
		var sn: Array = G.SEASONS[G.season()]
		var today := Time.get_date_string_from_system()
		var gift := ""
		if G.season() == "winter" and G.gift_day != today:
			G.gift_day = today; var gg := 500 * (int(R.get("t", 0)) + 1); G.gold += gg
			var rr := RandomNumberGenerator.new(); rr.randomize(); var gid := G.roll_item(int(R.get("t", 0)) + 1, rr); G.give_item(gid)
			gift = "\nСвятковий подарунок: [b]+%d[/b] золота і [b]%s[/b]!" % [gg, G.item(gid).n]; refresh()
		_show_panel("[b][color=#bfe6ff]%s[/color][/b]\n%s%s" % [sn[0], sn[1], gift], [["Чудово! (A)", _hide_panel]], "sun")
	elif G.land == 0:
		_tip("start", "Клацніть по клітинці, щоб іти. Скрині й знаки лідерства підбираються самі. Замок (зліва) — найм війська. Esc — меню, F5 — швидке збереження.")

var minimap: Control
var _season_shown := false
func _on_cfg() -> void:
	if minimap: minimap.visible = bool(Snd.cfg.minimap)
	if sun: sun.shadow_enabled = bool(Snd.cfg.shadows)
	if _weather: _weather.visible = bool(Snd.cfg.weather)

# ---------- погода, день і ніч ----------
var sun: DirectionalLight3D
var env3: Environment
var _weather: CPUParticles3D
var _sky_mat: ProceduralSkyMaterial
var _sky0 := []
# ---------- святковий режим: прикрашена ялинка біля замку ----------
func _holiday_deco() -> void:
	if castle.x < 0: return
	# сусідня клітинка ближче до камери (щоб ялинку не ховав замок)
	var spot := Vector2i(-1, -1); var bz := -99.0
	for i in 6:
		var n := nbr(castle, i)
		if not ter.has(n) or objs.has(n) or n == hero_pos: continue
		var dz: float = (hex_pos(n) - hex_pos(castle)).z + 0.3 * (hex_pos(n) - hex_pos(castle)).x
		if dz > bz: bz = dz; spot = n
	var base_p := hex_pos(spot) if spot.x >= 0 else hex_pos(castle) + Vector3(1.6, 0, 1.2)
	var tree := Node3D.new(); tree.position = base_p + Vector3(0.25, 0, 0.25); world.add_child(tree)
	var green := StandardMaterial3D.new(); green.albedo_color = Color("#1f6a3a"); green.roughness = 0.9
	var trunk := MeshInstance3D.new(); var tc := CylinderMesh.new(); tc.top_radius = 0.08; tc.bottom_radius = 0.1; tc.height = 0.35; trunk.mesh = tc
	var bark := StandardMaterial3D.new(); bark.albedo_color = Color("#5a3a20"); trunk.material_override = bark; trunk.position.y = 0.17; tree.add_child(trunk)
	var tiers := [[0.75, 0.7, 0.55], [0.58, 0.6, 1.0], [0.4, 0.5, 1.4]]
	for t in tiers:
		var c := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.0; cm.bottom_radius = t[0]; cm.height = t[1]; cm.radial_segments = 10
		c.mesh = cm; c.material_override = green; c.position.y = t[2]; tree.add_child(c)
	# кульки-іграшки, що світяться
	var cols := [Color("#ff3a3a"), Color("#ffd24a"), Color("#3a8aff"), Color("#ff7aff"), Color("#7aff7a")]
	var rr := RandomNumberGenerator.new(); rr.seed = 2027
	for i in 18:
		var tier: Array = tiers[i % 3]
		var h: float = float(tier[2]) - float(tier[1]) * 0.35 + rr.randf() * float(tier[1]) * 0.25
		var rad: float = float(tier[0]) * (0.55 + 0.25 * (float(tier[2]) + float(tier[1]) * 0.5 - h) / float(tier[1]))
		var a := rr.randf() * TAU
		var ball := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.055; sm.height = 0.11; ball.mesh = sm
		var bm := StandardMaterial3D.new(); var bc: Color = cols[i % cols.size()]; bm.albedo_color = bc; bm.emission_enabled = true; bm.emission = bc; bm.emission_energy_multiplier = 1.2
		ball.material_override = bm; ball.position = Vector3(cos(a) * rad, h, sin(a) * rad); tree.add_child(ball)
	# зірка на верхівці
	var star := MeshInstance3D.new(); var stm := PrismMesh.new(); stm.size = Vector3(0.22, 0.24, 0.06); star.mesh = stm
	var sm2 := StandardMaterial3D.new(); sm2.albedo_color = Color("#ffe07a"); sm2.emission_enabled = true; sm2.emission = Color("#ffc020"); sm2.emission_energy_multiplier = 2.0
	sm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; star.material_override = sm2; star.position.y = 1.78; tree.add_child(star)
	var st2 := star.duplicate(); st2.rotation.z = PI; st2.position.y = 1.72; tree.add_child(st2)
	var lt := OmniLight3D.new(); lt.light_color = Color("#ffd890"); lt.light_energy = 0.8; lt.omni_range = 3.0; lt.position.y = 1.2; tree.add_child(lt)
	var tw := star.create_tween().set_loops(); tw.tween_property(star, "rotation:y", TAU, 6.0).from(0.0)
	if not G.tut.has("xmas%d" % Time.get_date_dict_from_system().year):
		G.tut["xmas%d" % Time.get_date_dict_from_system().year] = true
		_hint.call_deferred("Зі святами! Біля замку засяяла ялинка, а землі вкрив сніг. Веселих свят і звитяжних походів!")

func _fx_setup() -> void:
	sun.shadow_enabled = bool(Snd.cfg.shadows)
	var kind: String = {"snow": "snow", "volcano": "ash", "swamp": "rain", "desert": "sand", "dead": "ash", "forest": "leaves"}.get(biome, "")
	if G.holiday() and kind in ["", "leaves", "rain", "sand"]: kind = "snow"
	if G.season() == "winter" and kind in ["", "leaves", "rain"]: kind = "snow"
	if G.season() == "kupala" and kind == "": kind = "fireflies"
	if kind == "": return
	var pp := CPUParticles3D.new(); _weather = pp
	pp.amount = 260 if kind in ["snow", "rain"] else 140
	pp.lifetime = 4.0 if kind != "rain" else 1.2
	pp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; pp.emission_box_extents = Vector3(18, 0.5, 14)
	pp.direction = Vector3(0, -1, 0); pp.spread = 10.0; pp.gravity = Vector3.ZERO
	var col := Color.WHITE; var sz := 0.08; var vel := 2.0
	match kind:
		"snow": col = Color(1, 1, 1, 0.9); sz = 0.09; vel = 1.6; pp.direction = Vector3(0.2, -1, 0.1)
		"rain": col = Color(0.7, 0.8, 1.0, 0.55); sz = 0.04; vel = 14.0; pp.direction = Vector3(0.1, -1, 0)
		"ash": col = Color(1.0, 0.45, 0.15, 0.9); sz = 0.06; vel = 0.8; pp.direction = Vector3(0.3, 1, 0.1); pp.spread = 40.0
		"sand": col = Color(0.93, 0.8, 0.55, 0.6); sz = 0.05; vel = 6.0; pp.direction = Vector3(1, -0.1, 0.2)
		"leaves": col = Color(0.85, 0.6, 0.2, 0.9); sz = 0.1; vel = 1.0; pp.direction = Vector3(0.4, -1, 0.2); pp.spread = 30.0; pp.amount = 60
		"fireflies": col = Color(1.0, 0.95, 0.4, 1.0); sz = 0.07; vel = 0.3; pp.direction = Vector3(0, 1, 0); pp.spread = 180.0; pp.amount = 80
	pp.initial_velocity_min = vel * 0.7; pp.initial_velocity_max = vel
	pp.scale_amount_min = sz * 0.7; pp.scale_amount_max = sz
	pp.scale_amount_min = 1.0; pp.scale_amount_max = 1.0
	var qm := QuadMesh.new(); qm.size = Vector2(sz, sz) if kind != "rain" else Vector2(0.03, 0.7)
	var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.albedo_color = col; mt.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if kind != "rain" else BaseMaterial3D.BILLBOARD_FIXED_Y
	if kind in ["ash", "fireflies"]: mt.emission_enabled = true; mt.emission = col
	qm.material = mt; pp.mesh = qm
	pp.position = Vector3(0, 9 if not kind in ["ash", "fireflies"] else 0.6, 0)
	world.add_child(pp)
	pp.visible = bool(Snd.cfg.weather)

## день і ніч: повний цикл — 12 хвилин часу гри
func _daynight() -> void:
	if sun == null: return
	var ph := fmod(G.play_t / 720.0, 1.0)
	var light := 0.5 + 0.5 * cos(ph * TAU)          # 1 — полудень, 0 — північ
	var k := smoothstep(0.0, 1.0, light)
	sun.light_energy = lerpf(0.32, 1.0, k)
	sun.light_color = Color("#9fb4ff").lerp(Color("#fff1d6"), k)
	if env3: env3.ambient_light_color = Color(0.2, 0.24, 0.38).lerp(Color(0.36, 0.39, 0.46), k)
	if _sky_mat and _sky0.size() == 2:
		_sky_mat.sky_top_color = Color("#141a33").lerp(_sky0[0], k); _sky_mat.sky_horizon_color = Color("#3a3a5a").lerp(_sky0[1], k)
	if _weather and _weather.visible:
		_weather.position.x = hero.position.x; _weather.position.z = hero.position.z

# ---------- вороги, що ходять картою, і суперник ----------
var _ai_t := 0.0
var busy_pirates := false
var cam_focus := Vector3.INF
var _boat_n: Node3D
func _boat(on: bool) -> void:
	if on and _boat_n == null:
		_boat_n = Node3D.new(); hero.add_child(_boat_n)
		var wood := StandardMaterial3D.new(); wood.albedo_color = Color("#7a4a26")
		var hull := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.9, 0.3, 1.8); hull.mesh = bm; hull.material_override = wood; hull.position.y = 0.05; _boat_n.add_child(hull)
		var mast := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.04; cm.bottom_radius = 0.05; cm.height = 2.0; mast.mesh = cm; mast.material_override = wood; mast.position = Vector3(0, 1.1, 0.2); _boat_n.add_child(mast)
		var sail := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(1.2, 1.1); sail.mesh = qm
		var sm := StandardMaterial3D.new(); sm.albedo_color = Color("#f0e6cc"); sm.cull_mode = BaseMaterial3D.CULL_DISABLED; sail.material_override = sm
		sail.position = Vector3(0, 1.3, 0.25); sail.rotation.y = PI / 2; _boat_n.add_child(sail)
	if _boat_n: _boat_n.visible = on

var _touches := {}
var _pinch0 := 0.0
func _touch(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed: _touches[e.index] = e.position
		else: _touches.erase(e.index)
		if _touches.size() == 2:
			var ps: Array = _touches.values(); _pinch0 = (ps[0] as Vector2).distance_to(ps[1])
	elif e is InputEventScreenDrag and _touches.size() >= 2:
		_touches[e.index] = e.position
		var ps2: Array = _touches.values()
		var d := (ps2[0] as Vector2).distance_to(ps2[1])
		if _pinch0 > 0.0:
			dist = clampf(dist * _pinch0 / maxf(1.0, d), 7.0, 30.0)
		_pinch0 = d
		yaw -= e.relative.x * 0.15
		get_viewport().set_input_as_handled()

## ворожі загони стоять на місці: без блукання, переслідування й засідок
const FOES_MOVE := false
func _ai_tick() -> void:
	if busy or panel.visible or castle_open() or hero_open() or overview_open() or panels_open() or popup_open() or shop_open(): return
	var rng := RandomNumberGenerator.new(); rng.randomize()
	var caught := Vector2i(-1, -1)
	for v in objs.keys():
		if not objs.has(v): continue
		var o: Dictionary = objs[v]
		if o.kind != "foe" or o.get("guard", false) or o.get("boss", false) or G.done.has(o.key) or not quest_active(o) or not obj_nodes.has(v): continue
		var rival: bool = o.get("rival", false)
		var aggro: bool = rival or o.get("aggro", false) or absi(hash(o.key)) % 3 == 0
		var dh := cube_dist(v, hero_pos)
		var home: Vector2i = o.get("home", v)
		var chase := aggro and dh <= (8 if rival else 4) and cube_dist(hero_pos, castle) > 2
		if dh <= 1: continue
		var cands := []
		for i in 6:
			var n := nbr(v, i)
			if not passable(n) or objs.has(n) or n == hero_pos or cube_dist(n, castle) <= 2 or (ter.get(n, "") in ["w", "r"] and not cross.has(n)): continue
			cands.append(n)
		if cands.is_empty(): continue
		var to := Vector2i(-1, -1)
		if chase:
			var bd := dh
			for n in cands:
				if cube_dist(n, hero_pos) < bd: bd = cube_dist(n, hero_pos); to = n
		elif rival and rng.randf() < 0.6:
			# суперник іде до поселень, щоб захопити їх
			var tgt := castle
			for bv in objs:
				if objs[bv].kind == "bld" and not G.captured.has(_bkey(bv)): tgt = bv; break
			var bd2 := cube_dist(v, tgt)
			for n in cands:
				if cube_dist(n, tgt) < bd2: bd2 = cube_dist(n, tgt); to = n
		elif rng.randf() < 0.3:
			var ok := cands.filter(func(n): return cube_dist(n, home) <= 2)
			if ok.size() > 0: to = ok[rng.randi() % ok.size()]
		if to.x < 0: continue
		objs.erase(v); objs[to] = o
		var nd: Node3D = obj_nodes[v]; obj_nodes.erase(v); obj_nodes[to] = nd
		var dir := hex_pos(to) - hex_pos(v)
		for ch in nd.get_children():
			if ch is Node3D and not (ch is Label3D) and ch.get_child_count() > 0 and bview._anim(ch) != null:
				ch.rotation.y = atan2(dir.x, dir.z); bview.play(ch, "Walking_A", true)
		var tw := nd.create_tween(); tw.tween_property(nd, "position", hex_pos(to), 0.9)
		tw.tween_callback(func():
			for ch2 in nd.get_children():
				if ch2 is Node3D and bview._anim(ch2) != null: bview.play(ch2, "Idle", true))
		if rival:
			for i in 6:
				var bn := nbr(to, i)
				if objs.has(bn) and objs[bn].kind == "bld" and not G.captured.has(_bkey(bn)):
					G.captured[_bkey(bn)] = true; _refresh_markers()
					_hint("%s захопив «%s»! Переможіть його, щоб звільнити поселення." % [o.qname, _bld_name(objs[bn])]); Snd.sfx("roar")
		if chase and cube_dist(to, hero_pos) == 1 and caught.x < 0: caught = to
	if caught.x >= 0:
		var o2: Dictionary = objs[caught]
		var g2: Dictionary = foe_group(o2)
		Snd.sfx("roar"); Snd.say("ambush")
		_show_panel("[b][color=#ff8a7a]Засідка![/color][/b]\n«%s» наздогнали вас — бою не уникнути!" % g2.n, [["До бою! (A)", func(): _hide_panel(); start_battle.emit(o2.key, g2.st, "%s — %s" % [R.name, g2.n])]])
	if minimap: minimap.queue_redraw()

# ---------- замки й села рас ----------
const QR := "res://assets/quaternius/rts/"
# kk — будівлі KayKit певного кольору; q — Quaternius RTS (дерев'яна «перша доба» або кам'яна «друга»)
const FACTION := {
	"meadow": {"kk": "blue", "castle": "castle", "flag": "blue", "v": ["tavern", "home_A", "home_B", "market", "barracks", "church", "windmill", "well", "blacksmith"]},
	"forest": {"kk": "green", "castle": "castle", "flag": "green", "v": ["tavern", "home_A", "home_B", "market", "archeryrange", "watermill", "well", "tower_B", "lumbermill"]},
	"hills": {"kk": "yellow", "castle": "castle", "flag": "yellow", "v": ["tavern", "home_B", "home_A", "market", "barracks", "mine", "blacksmith", "well", "tower_catapult"]},
	"snow": {"kk": "red", "castle": "castle", "flag": "red", "tint": "#d8e4f0", "v": ["tavern", "home_A", "home_B", "market", "barracks", "church", "lumbermill", "well", "blacksmith"]},
	"dead": {"kk": "blue", "castle": "castle", "flag": "blue", "tint": "#6a5878", "v": ["tavern", "home_B", "home_A", "market", "barracks", "church", "tower_B", "well", "mine"]},
	"volcano": {"kk": "red", "castle": "castle", "flag": "red", "tint": "#7a5048", "v": ["tavern", "home_B", "home_A", "market", "barracks", "blacksmith", "mine", "well", "tower_catapult"]},
	"steppe": {"q": true, "castle": "TownCenter_FirstAge_Level3", "flag": "red", "mat": {"Green": "#b03a28"},
		"v": ["Houses_FirstAge_1_Level1", "Houses_FirstAge_2_Level1", "Houses_FirstAge_3_Level1", "Market_FirstAge_Level2", "Barracks_FirstAge_Level2", "WatchTower_FirstAge_Level2", "Storage_FirstAge_Level1", "Archery_FirstAge_Level2", "Farm_FirstAge_Level1_Wheat"]},
	"swamp": {"q": true, "castle": "Temple_FirstAge_Level3", "flag": "green", "mat": {"Green": "#3a8a5a", "Wood": "#7a7a50", "Wood_Light": "#9a9a68"},
		"v": ["Houses_FirstAge_2_Level1", "Houses_FirstAge_3_Level1", "Houses_FirstAge_1_Level1", "Market_FirstAge_Level2", "Barracks_FirstAge_Level2", "WatchTower_FirstAge_Level2", "Storage_FirstAge_Level1", "Farm_FirstAge_Level1_Wheat", "Archery_FirstAge_Level2"]},
	"desert": {"q": true, "castle": "Wonder_SecondAge_Level3", "flag": "yellow", "mat": {"Stone": "#e6cc98", "Green": "#2a9a9a"},
		"v": ["Houses_SecondAge_1_Level1", "Houses_SecondAge_2_Level1", "Houses_SecondAge_3_Level1", "Market_SecondAge_Level2", "Barracks_SecondAge_Level2", "Temple_SecondAge_Level3", "WatchTower_SecondAge_Level2", "Windmill_FirstAge", "Storage_FirstAge_Level1"]},
}

func _fac() -> Dictionary:
	return FACTION.get(biome, FACTION.meadow)

func _bld_path(name: String) -> String:
	var f := _fac()
	if f.get("q", false):
		return QR + name + ".glb"
	return "bld/building_%s_%s.gltf" % [name, f.kk]

# будівля фракції: розмір, відтінок і кольори за назвами матеріалів
func _bld(name: String, castle_size := false) -> Node3D:
	var f := _fac()
	var n := _scene(_bld_path(name)).instantiate() as Node3D
	bview._crisp(n)
	if biome != "meadow" and not f.get("q", false): Db.apply_biome(n, biome)
	var ms: Array = n.find_children("*", "MeshInstance3D", true, false)
	if f.get("q", false):
		# моделі Quaternius мають власний масштаб: вписуємо в клітинку
		var box := AABB(); var first := true
		for mi in ms:
			var xf := Transform3D(); var p: Node = mi
			while p != null and p != n:
				if p is Node3D: xf = (p as Node3D).transform * xf
				p = p.get_parent()
			box = (xf * mi.get_aabb()) if first else box.merge(xf * mi.get_aabb()); first = false
		var want := 2.2 if castle_size else 1.45
		n.scale = Vector3.ONE * (want / maxf(0.01, maxf(box.size.x, box.size.z)))
	var mat: Dictionary = f.get("mat", {})
	var tint: Color = Color(f.tint) if f.has("tint") else Color.WHITE
	for mi in ms:
		for si in mi.mesh.get_surface_count():
			var m = mi.get_active_material(si)
			if not (m is StandardMaterial3D): continue
			var nm := String(m.resource_name)
			if mat.has(nm) or tint != Color.WHITE:
				var m2: StandardMaterial3D = m.duplicate()
				if mat.has(nm): m2.albedo_color = Color(mat[nm])
				else: m2.albedo_color = m2.albedo_color * tint
				mi.set_surface_override_material(si, m2)
	return n

func set_world(on: bool) -> void:
	if on and world.get_parent() == null:
		add_child(world); move_child(world, 0); cam.current = true
	elif not on and world.get_parent() != null:
		remove_child(world)

func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path if path.begins_with("res://") else KK + path)
	return _scenes[path]

## Статичні клітинки, дерева й гори збираються в групи (MultiMesh): тисяча окремих об'єктів
## гальмує, а в браузері (WebGL) взагалі перестає малюватися.
var _batch := {}        # шлях -> {"parts": [[mesh, local_xform], ...], "xf": [Transform3D, ...]}
func _inst(path: String, p: Vector3, rot := 0.0, sc := 1.0) -> void:
	if not _batch.has(path):
		var proto := _scene(path).instantiate() as Node3D
		bview._crisp(proto)
		if biome != "meadow": Db.apply_biome(proto, biome)
		var parts := []
		var ms: Array = proto.find_children("*", "MeshInstance3D", true, false)
		if proto is MeshInstance3D: ms.append(proto)
		for mi in ms:
			if mi.mesh == null: continue
			var mc: Mesh = mi.mesh.duplicate()
			for i in mc.get_surface_count(): mc.surface_set_material(i, mi.get_active_material(i))
			var lx := Transform3D.IDENTITY
			var nd: Node = mi
			while nd != null and nd != proto:
				if nd is Node3D: lx = (nd as Node3D).transform * lx
				nd = nd.get_parent()
			parts.append([mc, lx])
		proto.free()
		_batch[path] = {"parts": parts, "xf": []}
	var t := Transform3D(Basis(Vector3.UP, rot).scaled(Vector3.ONE * sc), p)
	_batch[path].xf.append(t)

func _flush_batches() -> void:
	for path in _batch:
		var b: Dictionary = _batch[path]
		if b.xf.is_empty(): continue
		for part in b.parts:
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = part[0]
			mm.instance_count = b.xf.size()
			for i in b.xf.size(): mm.set_instance_transform(i, b.xf[i] * part[1])
			var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm
			world.add_child(mmi)
	_batch.clear()

# ---------- геометрія ----------
func hex_pos(v: Vector2i) -> Vector3:
	return Vector3((v.x + 0.5 * (v.y & 1)) * 2.0, 0.0, v.y * 1.5 * HR)

func nbr(v: Vector2i, i: int) -> Vector2i:
	var odd := v.y & 1
	match i:
		0: return Vector2i(v.x + 1, v.y)
		1: return Vector2i(v.x + odd, v.y + 1)
		2: return Vector2i(v.x - 1 + odd, v.y + 1)
		3: return Vector2i(v.x - 1, v.y)
		4: return Vector2i(v.x - 1 + odd, v.y - 1)
		_: return Vector2i(v.x + odd, v.y - 1)

func inside(v: Vector2i) -> bool:
	return v.x >= 0 and v.y >= 0 and v.x < MW and v.y < MH

## Міст повертаємо вздовж дороги: шукаємо пару протилежних сусідів-суходолів (спершу дорогу).
func _bridge_rot(v: Vector2i) -> float:
	var best := -1; var bs := -1
	for i in 3:
		var a := nbr(v, i); var b := nbr(v, i + 3)
		var sa := (2 if road.has(a) else (1 if ter.get(a, "m") in ["g", "h", "b"] else 0)); var sb := (2 if road.has(b) else (1 if ter.get(b, "m") in ["g", "h", "b"] else 0))
		if sa > 0 and sb > 0 and sa + sb > bs: bs = sa + sb; best = i
	if best < 0: return deg_to_rad(-60 * cross[v]) - PI / 2
	var d := hex_pos(nbr(v, best)) - hex_pos(v)
	return atan2(d.x, d.z)

## Узимку (свята, снігові землі, завірюха) ріки замерзають — по кризі можна ходити.
func frozen() -> bool:
	return G.season() == "winter" or biome == "snow" or G.event_on("blizzard")

func _ice_overlay() -> void:
	if not (G.season() == "winter" or biome == "snow"): return
	var cells := ter.keys().filter(func(c): return ter[c] == "r" and not cross.has(c))
	if cells.is_empty(): return
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
	var cm := CylinderMesh.new(); cm.top_radius = HR * 0.95; cm.bottom_radius = HR * 0.95; cm.height = 0.04; cm.radial_segments = 6; cm.rings = 1
	var mt := StandardMaterial3D.new(); mt.albedo_color = Color(0.86, 0.94, 1.0, 0.78); mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mt.roughness = 0.15; mt.metallic = 0.1
	cm.material = mt; mm.mesh = cm; mm.instance_count = cells.size()
	for i in cells.size(): mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI / 6), hex_pos(cells[i]) + Vector3(0, 0.12, 0)))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; world.add_child(mi)

func passable(v: Vector2i) -> bool:
	if not inside(v):
		return false
	var t: String = ter.get(v, "m")
	if t == "r":
		# річку можна перейти вбрід будь-де (повільніше), мостом — швидко; у повінь — лише мостом або кораблем
		if not G.event_on("flood"): return true
		return cross.has(v) or (G.ship and sea_ok)
	if t == "w": return G.ship and sea_ok
	return t in ["g", "h"]

func cube_dist(a: Vector2i, b: Vector2i) -> int:
	var qa := a.x - (a.y - (a.y & 1)) / 2; var qb := b.x - (b.y - (b.y & 1)) / 2
	return maxi(maxi(absi(qa - qb), absi(a.y - b.y)), absi((-qa - a.y) - (-qb - b.y)))

# ---------- генерація землі ----------
func _generate() -> void:
	var TH := {"meadow": [0.42, -0.45, 0.28, -0.45], "forest": [0.45, -0.5, 0.02, -0.5], "hills": [0.28, -0.5, 0.35, -0.2],
		"steppe": [0.45, -0.55, 0.5, -0.3], "desert": [0.35, -0.65, 0.62, -0.15], "snow": [0.33, -0.45, 0.3, -0.35],
		"swamp": [0.5, -0.22, 0.18, -0.6], "dead": [0.38, -0.5, 0.33, -0.4], "volcano": [0.25, -0.38, 0.5, -0.3]}
	var th: Array = TH.get(biome, TH.meadow)
	var rng := RandomNumberGenerator.new(); rng.seed = 7700 + G.land
	var nz := FastNoiseLite.new(); nz.seed = 31 + G.land; nz.frequency = 0.09
	var nf := FastNoiseLite.new(); nf.seed = 77 + G.land; nf.frequency = 0.13
	for y in MH:
		for x in MW:
			var v := Vector2i(x, y)
			var e := mini(mini(x, MW - 1 - x), mini(y, MH - 1 - y))
			var h := nz.get_noise_2d(x, y)
			var t := "g"
			if e == 0 or (e == 1 and rng.randf() < 0.5):
				t = "m" if rng.randf() < 0.55 else "f"
			elif h > th[0]:
				t = "m"
			elif h < th[1]:
				t = "w"
			elif nf.get_noise_2d(x, y) > th[2]:
				t = "f"
			elif nf.get_noise_2d(x * 2, y * 2) < th[3]:
				t = "h"
			ter[v] = t
	# околиці замку — вільні
	castle = Vector2i(3, MH / 2)
	for y in range(castle.y - 3, castle.y + 4):
		for x in range(1, 8):
			if inside(Vector2i(x, y)):
				ter[Vector2i(x, y)] = "g"
	ter[castle] = "b"
	portals = []
	var rr := int(R.get("r", 0)); var cc := int(R.get("c", 0))
	for d in [[0, 1, Vector2i(MW - 3, MH / 2 - 3)], [1, 0, Vector2i(MW - 7, MH - 3)], [-1, 0, Vector2i(MW - 7, 2)], [0, -1, Vector2i(2, 3)]]:
		if G.mode == "rogue": break   # кампанія-рогалик: одна карта без порталів
		var nr: int = rr + d[0]; var nc: int = cc + d[1]
		if nr < 0 or nc < 0 or nr > 5 or nc > 5: continue
		portals.append(d[2]); portal_to[d[2]] = nr * 6 + nc
	for p in portals:
		for i in 6:
			if inside(nbr(p, i)): ter[nbr(p, i)] = "g"
		ter[p] = "g"
	# річка зверху донизу
	var rv := Vector2i(int(MW * 0.55), 0)
	var river := []
	while rv.y < MH:
		river.append(rv)
		var opts := [1, 2]
		var nxt := nbr(rv, opts[rng.randi() % 2])
		if nxt.x < 9 or nxt.x > MW - 6:
			nxt = nbr(rv, 1 if nxt.x < 9 else 2)
		rv = nxt
	for v in river:
		ter[v] = "r"
	# дороги від замку до порталів і до півночі/півдня
	for p in portals:
		ter[nbr(p, 3) if p.x > 4 else nbr(p, 0)] = "g"
	var gate := nbr(castle, 0)
	road[gate] = true
	# гарантований прохід до кожного порталу: прорубуємо ліс, обходимо гори, річку — лише бродом
	for p in portals:
		_carve(gate, nbr(p, 3) if p.x > 4 else nbr(p, 0))   # до клітинки сторожі перед порталом
	for p in portals:
		var pth := _road_path(gate, p)
		for v in pth:
			if ter.get(v, "") == "r":
				continue
			road[v] = true
	# броди, які проклали дороги: напрям уже записаний у _road_path
	# село біля замку
	var village: Array = _fac().v
	var vi := 0
	for d in [Vector2i(-1, -2), Vector2i(1, -2), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(2, 2), Vector2i(-1, 2), Vector2i(2, -2), Vector2i(-2, 1), Vector2i(-2, -1)]:
		var v: Vector2i = castle + d
		if inside(v) and ter.get(v) == "g" and not road.has(v) and vi < village.size():
			ter[v] = "b"; objs[v] = {"kind": "bld", "file": village[vi], "role": bld_role(village[vi])}; vi += 1
	if G.mode == "rogue":
		_hub_objects(); return
	# вороги, скрині, прапорці
	var free := []
	var reach := reach_from(gate)   # лише туди, куди можна дійти
	for v in ter.keys():
		if reach.has(v) and passable(v) and not road.has(v) and cube_dist(v, castle) > 4 and not objs.has(v) and not (v in portals):
			free.append(v)
	free.sort()
	var gkeys: Array = R.groups.keys()
	var plain := gkeys.filter(func(g): return g.length() == 1 and g == g.to_lower())
	if plain.is_empty(): plain = gkeys
	rng.seed = 991 + G.land
	for i in 12:
		if free.is_empty(): break
		var v: Vector2i = free.pop_at(rng.randi() % free.size())
		var g: String = plain[i % plain.size()]
		objs[v] = {"kind": "foe", "key": "%d:foe:%d,%d" % [G.land, v.x, v.y], "g": g}
	# сторожа порталів — найсильніший загін
	var strong: String = gkeys[gkeys.size() - 1]
	for p in portals:
		if int(Db.REGS[portal_to[p]].t) <= int(R.get("t", 0)): continue   # дорога назад не охороняється
		var gv := nbr(p, 3) if p.x > 4 else nbr(p, 0)
		objs[gv] = {"kind": "foe", "key": "%d:foe:%d,%d" % [G.land, gv.x, gv.y], "g": strong, "guard": true, "portal": p}
	for i in 8:
		if free.is_empty(): break
		var v: Vector2i = free.pop_at(rng.randi() % free.size())
		objs[v] = {"kind": "chest", "key": "%d:chest:%d,%d" % [G.land, v.x, v.y], "gold": 150 + 50 * (rng.randi() % 6)}
		if rng.randf() < 0.45: objs[v].item = G.roll_item(int(R.get("t", 0)), rng)
	# легендарні артефакти цієї землі — золоті кулі
	var legs := []
	for src in [Db.ITEMS.leg_at, Db.ITEMS.leg_at2, Db.ITEMS.get("leg_at3", {})]:
		var lv = src.get(str(G.land))
		if lv is String: legs.append(lv)
		elif lv is Array: legs.append_array(lv)
	for lid in legs:
		if free.is_empty(): break
		var v: Vector2i = free.pop_at(rng.randi() % free.size())
		objs[v] = {"kind": "art", "key": "%d:art:%s" % [G.land, lid], "item": lid}
	for i in 5:
		if free.is_empty(): break
		var v: Vector2i = free.pop_at(rng.randi() % free.size())
		objs[v] = {"kind": "flag", "key": "%d:flag:%d,%d" % [G.land, v.x, v.y], "lead": 10 + 5 * (rng.randi() % 3)}
	for p in portals:
		objs[p] = {"kind": "portal", "to": portal_to[p]}
	# загублені скрині активних квестів
	for qk in G.quests:
		var qq: Dictionary = G.quests[qk]
		if qq.type == "treasure" and qq.state == "active" and int(qq.land) == G.land:
			var qc2 := Vector2i(int(qq.cell[0]), int(qq.cell[1]))
			if not objs.has(qc2): objs[qc2] = {"kind": "qchest", "key": qq.target}
	# квестові загони цієї землі (реєструє система квестів через G.add_quest_spawn)
	for q in G.quest_spawns.get(G.land, []):
		var qv := Vector2i(-1, -1)
		if q.has("cell"):
			var cc2 := Vector2i(int(q.cell[0]), int(q.cell[1]))
			if passable(cc2) and not objs.has(cc2): qv = cc2
		if qv.x < 0 and not free.is_empty():
			qv = free.pop_at(absi(hash(q.key)) % free.size())
		if qv.x < 0: continue
		var qo := {"kind": "foe", "quest": true, "key": q.key, "resp": int(q.get("resp", 0)), "qname": q.get("name", "Квестовий загін"), "aggro": bool(q.get("aggro", false)), "waves": 2 if bool(q.get("aggro", false)) else 1}
		if q.has("st"): qo.st = q.st
		else: qo.g = q.get("g", R.groups.keys()[0])
		if q.has("gold"): qo.gold = q.gold
		if q.has("exp"): qo.exp = q.exp
		objs[qv] = qo
	# темний лицар-суперник (з другої землі)
	if int(R.get("t", 0)) >= 1 or G.land >= 3:
		var far := free.filter(func(v): return cube_dist(v, castle) > 9)
		if far.size() > 0:
			var rv2: Vector2i = far[absi(hash("rival%d" % G.land)) % far.size()]
			free.erase(rv2)
			var st0: Array = R.groups[strong].st
			var rst := []
			for a in st0: rst.append([a[0], int(ceil(int(a[1]) * 1.3))])
			var names := ["Чорний Вершник", "Лорд Морок", "Княгиня Тінь", "Барон Залізний", "Сіра Відьма", "Граф Попіл", "Лицар Ворон"]
			objs[rv2] = {"kind": "foe", "rival": true, "key": "%d:rival" % G.land, "qname": "Суперник: " + names[G.land % names.size()], "st": rst, "gold": 600 * (int(R.get("t", 0)) + 1), "exp": 400 * (int(R.get("t", 0)) + 1)}
	# фінальний бос на останній землі
	if G.land == G.BOSS_LAND:
		var bc := Vector2i(MW - 4, MH / 2)
		for i in 6: if inside(nbr(bc, i)): ter[nbr(bc, i)] = "g"
		ter[bc] = "g"; objs.erase(bc)
		_carve(gate, nbr(bc, 3))
		objs[bc] = {"kind": "foe", "boss": true, "key": "%d:boss" % G.land, "qname": "Повелитель безодні",
			"st": [["pitlord", 8], ["demon", 24], ["hellcaster", 18], ["cerberus", 14], ["dragon", 3]], "gold": 10000, "exp": 8000}
		if G.camp >= 2:
			objs[bc].qname = "Крижаний король"; objs[bc].st = [["frostdragon", 4], ["frostgiant", 14], ["yeti", 24], ["icewolf", 60], ["valkyrie", 30]]
		if G.camp >= 3:
			objs[bc].qname = "Султан-чорнокнижник"; objs[bc].st = [["bonedragon", 4], ["lich", 14], ["mummy", 60], ["scorp", 40], ["basilisk", 16]]
	# ворожа фортеця (облога) з третьої землі
	if int(R.get("t", 0)) >= 2 and G.land != G.BOSS_LAND:
		var farf := free.filter(func(v): return cube_dist(v, castle) > 7 and cube_dist(v, gate) > 4)
		if farf.size() > 0:
			var fv: Vector2i = farf[absi(hash("fort%d" % G.land)) % farf.size()]
			free.erase(fv)
			var sst := []
			for a in R.groups[strong].st: sst.append([a[0], int(ceil(int(a[1]) * 1.5))])
			objs[fv] = {"kind": "fort", "key": "%d:fort" % G.land, "st": sst, "gold": 1500 * (int(R.get("t", 0)) + 1), "exp": 900 * (int(R.get("t", 0)) + 1)}
	# вхід у підземелля (з другої землі)
	if int(R.get("t", 0)) >= 1 and G.land != G.BOSS_LAND:
		var fard := free.filter(func(v): return cube_dist(v, castle) > 5 and cube_dist(v, gate) > 3)
		if fard.size() > 0:
			var dv: Vector2i = fard[absi(hash("dun%d" % G.land)) % fard.size()]
			free.erase(dv)
			objs[dv] = {"kind": "dungeon", "key": "%d:dun" % G.land}
	# таємне місце: руїни, вежа мага, старе кладовище або святилище реліквії
	if G.land != G.BOSS_LAND:
		var fars := free.filter(func(v): return cube_dist(v, castle) > 4)
		if fars.size() > 0:
			var sv2: Vector2i = fars[absi(hash("sec%d" % G.land)) % fars.size()]
			free.erase(sv2)
			objs[sv2] = {"kind": "secret", "sub": ["ruins", "magetower", "grave", "shrine"][G.land % 4], "key": "%d:sec" % G.land}
	# пристань біля води і затонулі скарби
	var water := []
	for v in ter: if ter[v] == "w": water.append(v)
	if water.size() >= 6:
		var dock := Vector2i(-1, -1); var bd := 1e9
		for v in free:
			for i in 6:
				if ter.get(nbr(v, i), "") == "w" and cube_dist(v, castle) < bd: bd = cube_dist(v, castle); dock = v
		if dock.x >= 0:
			free.erase(dock); objs[dock] = {"kind": "harbor"}
			var wrng := RandomNumberGenerator.new(); wrng.seed = hash("sea%d" % G.land)
			water.shuffle()
			var nput := 0
			for wv in water:
				if nput >= 2: break
				if objs.has(wv) or cube_dist(wv, dock) < 3: continue
				objs[wv] = {"kind": "chest", "sea": true, "key": "%d:sea:%d,%d" % [G.land, wv.x, wv.y], "gold": 400 * (int(R.get("t", 0)) + 2)}
				nput += 1
	# фортеця чи пристань не мають перекривати прохід до інших об'єктів
	for kind_ in ["fort", "harbor", "dungeon", "secret", "caravan", "gnome", "wisp", "mage", "sphinx", "site"]:
		if not _all_reachable(gate):
			for v in objs.keys(): if objs[v].kind == kind_: objs.erase(v)
	# ресурси для ремесла: рудні жили й зарості трав (окремий генератор — не зсуває решту карти)
	var rrng := RandomNumberGenerator.new(); rrng.seed = hash("res%d" % G.land)
	var rch := reach_from(nbr(castle, 0))
	var rfree := free.filter(func(c): return rch.has(c) and not objs.has(c) and c != castle and cube_dist(c, castle) > 2)
	for i in 6:
		if rfree.is_empty(): break
		var resv: Vector2i = rfree.pop_at(rrng.randi() % rfree.size())
		objs[resv] = {"kind": "res", "r": "ore" if i % 2 == 0 else "herb", "key": "%d:res:%d,%d" % [G.land, resv.x, resv.y], "n": 2 + rrng.randi() % 3}
	# сфінкс із загадкою — на кожній землі, починаючи з другої (окремий генератор)
	var skey := "%d:sphinx" % G.land
	if int(R.get("t", 0)) >= 1 and not G.done.has(skey) and not rfree.is_empty():
		var srng := RandomNumberGenerator.new(); srng.seed = hash("sphinx%d" % G.land)
		var cand := rfree.filter(func(c): return cube_dist(c, castle) > 3)
		if not cand.is_empty():
			var sv: Vector2i = cand[srng.randi() % cand.size()]
			var tt := int(R.get("t", 0))
			objs[sv] = {"kind": "sphinx", "key": skey, "q": srng.randi() % SPHINX_Q.size(), "st": [["mummy", 10 + 6 * tt], ["scorp", 6 + 4 * tt]], "gold": 600 * (tt + 1), "exp": 500 * (tt + 1)}
			if not _all_reachable(gate): objs.erase(sv)
	# ділянки під промисли: копальня, травниця, мисливський стан (окремий генератор)
	var prng := RandomNumberGenerator.new(); prng.seed = hash("prod%d" % G.land)
	var pcand := rfree.filter(func(c): return not objs.has(c) and cube_dist(c, castle) > 2)
	for r in ["ore", "herb", "hide"]:
		if pcand.is_empty(): break
		var pv: Vector2i = pcand.pop_at(prng.randi() % pcand.size())
		objs[pv] = {"kind": "site", "r": r, "key": "%d:site:%s" % [G.land, r]}
		if not _all_reachable(gate): objs.erase(pv)
	for v in objs:
		objs[v].home = v
	objs[castle] = {"kind": "castle"}

## навички після перемоги (перша допомога, некромантія) — однаково для пригоди й рогалика
func _after_win_skills() -> String:
	var msg := ""
	# перша допомога: частина полеглих повертається
	if G.skr("aid") > 0:
		var back := 0
		for t in last_losses:
			var n := int(floor(int(last_losses[t]) * 0.15 * G.skr("aid")))
			if n <= 0: continue
			var ok := false
			for a in G.army:
				if a[0] == t: a[1] = maxi(int(a[1]), mini(int(a[1]) + n, max_of(t))); ok = true
			if not ok and max_of(t) > 0 and G.army.size() < G.max_stacks(): G.army.append([t, mini(n, max_of(t))])
			back += n
		if back > 0: msg += " Перша допомога повернула %d воїнів." % back
	# некромантія: убиті вороги встають скелетами; кому бракує місця чи лідерства — ідуть до гарнізону замку
	if G.skr("necro") > 0 and last_killed > 0:
		var sk_n := maxi(1, int(floor(last_killed * 0.04 * G.skr("necro"))))
		var room := maxi(0, max_of("boneshot") - have_of("boneshot"))
		if have_of("boneshot") == 0 and G.army.size() >= G.max_stacks(): room = 0
		var put := mini(sk_n, room)
		if put > 0:
			var found := false
			for a in G.army:
				if a[0] == "boneshot": a[1] = int(a[1]) + put; found = true
			if not found: G.army.append(["boneshot", put])
			msg += " Некромантія підняла %d кістяних снайперів." % put
		var rest := sk_n - put
		if rest > 0:
			var gr := garrison(); var gi := -1
			for k in gr.size(): if gr[k][0] == "boneshot": gi = k
			if gi >= 0: gr[gi][1] = int(gr[gi][1]) + rest
			elif gr.size() < GAR_SLOTS: gr.append(["boneshot", rest])
			else: rest = 0
			if rest > 0: msg += " Некромантія: %d кістяних снайперів чекають у гарнізоні замку (в армії бракує місця або лідерства)." % rest
	return msg

## бій забігу кампанії-рогалика: золото, досвід героя й загонів — як у звичайних боях
func _rogue_done(res: String, survivors: Array) -> void:
	var msg := ""
	if res == "win":
		G.army = survivors
		var pd: Dictionary = main_rogue_pending()
		var bb := G.bonus()
		var wg := int(int(pd.get("gold", 100)) * (1.0 + bb.gold + 0.15 * G.skr("loot")))
		var wx := int(int(pd.get("exp", 100)) * (1.0 + bb.xp + (0.5 if G.skr("fame") > 0 else 0.0)))
		G.gold += wg; G.fatigue = 0.0
		G.stats.wins = int(G.stats.get("wins", 0)) + 1; G.stats.kills = int(G.stats.get("kills", 0)) + last_killed
		var lvl0 := G.lvl
		msg = "Перемога! +%d золота, +%d досвіду.%s" % [wg, wx, G.add_exp(wx)]
		if G.lvl > lvl0: Snd.say("levelup")
		msg += G.pet_win(4)   # у рогалику звірі ростуть учетверо швидше, як і герой
		msg += _after_win_skills()
		var spm := G.spirit_add(wx / 4)
		if spm != "": msg += spm
		var types := []
		for a in survivors: types.append(a[0])
		var ups := G.give_ux(types, maxi(20, wx / 2))
		msg += " Загони отримали по %d досвіду." % maxi(20, wx / 2)
		if ups.size() > 0: msg += " Нові ранги: " + ", ".join(ups) + "."
		var vets := G.vet_add(types)
		if vets.size() > 0: msg += " Ветерани: " + ", ".join(vets) + "."
	else:
		G.army = []
		for t in Db.START_ARMY: G.army.append([t, int(Db.START_ARMY[t]) / 2 + 1])
		msg = "Поразка… Герой повернувся до замку з невеликим загоном."
	if G.army.is_empty():
		for t in Db.START_ARMY: G.army.append([t, int(Db.START_ARMY[t]) / 2 + 1])
	G.save(); _hint(msg); refresh()
	rogue_ui.emit.call_deferred("win" if res == "win" else "lose")

var rogue_pending := {}
func main_rogue_pending() -> Dictionary: return rogue_pending

## Карта кампанії-рогалика: замок, стела Іскор, брама забігу, ринок військ, золота шахта й промисли.
func _hub_objects() -> void:
	var gate := nbr(castle, 0)
	# два джерела завдань: таверна (завдання для забігу) й одне житло (завдання на цій карті)
	var givers := []; var homes := []
	for v in objs.keys():
		if objs[v].kind != "bld": continue
		var rl := str(objs[v].get("role", ""))
		if rl == "tavern": givers.append(v)
		elif rl == "quest": homes.append(v)
	homes.sort()
	for v in homes:
		if givers.size() < 2: givers.append(v)
		else: objs.erase(v); ter[v] = "g"
	# завдання, яких тут не виконати (каравани, портали тощо), або від мешканців, яких уже немає, — прибрати
	for id in G.quests:
		var oq: Dictionary = G.quests[id]
		if oq.state == "done": continue
		if not str(oq.type) in RG_QUESTS or not Vector2i(int(oq.giver[0]), int(oq.giver[1])) in givers:
			oq.state = "done"; G.set_quest_active(str(oq.get("target", "")), false)
	var spots := {"stele": Vector2i(6, -2), "rgate": Vector2i(9, 0), "umarket": Vector2i(5, 2), "gold": Vector2i(2, 4),
		"ore": Vector2i(7, 3), "herb": Vector2i(-1, 4), "hide": Vector2i(7, -4), "runeforge": Vector2i(3, -4), "artshop": Vector2i(9, -3)}
	for k in spots:
		var v: Vector2i = castle + spots[k]
		v = Vector2i(clampi(v.x, 2, MW - 3), clampi(v.y, 2, MH - 3))
		for i in 6:
			var n := nbr(v, i)
			if inside(n) and ter.get(n, "") in ["m", "w", "r", "b"] and not objs.has(n) and n != castle: ter[n] = "g"
		if objs.has(v): objs.erase(v)
		ter[v] = "g"
		_carve(gate, v)
		match k:
			"stele": objs[v] = {"kind": "stele"}
			"rgate": objs[v] = {"kind": "rgate"}
			"umarket", "runeforge", "artshop": objs[v] = {"kind": k}
			_: objs[v] = {"kind": "site", "r": k, "key": "rg:site:%s" % k}
	# скрині й загони прийнятих завдань
	for id in G.quests:
		var aq: Dictionary = G.quests[id]
		if aq.state != "active": continue
		var cl: Array = aq.cell if aq.type == "treasure" else (aq.spawn.cell if aq.type == "hunt" else [])
		if cl.is_empty(): continue
		var cv := Vector2i(int(cl[0]), int(cl[1]))
		if objs.has(cv) or not passable(cv): continue
		if aq.type == "treasure": objs[cv] = {"kind": "qchest", "key": aq.target}
		else: objs[cv] = {"kind": "foe", "quest": true, "key": aq.target, "resp": 0, "qname": aq.spawn.name, "st": aq.spawn.st, "waves": 1}
	for v in objs: objs[v].home = v
	objs[castle] = {"kind": "castle"}

func _road_path(a: Vector2i, b: Vector2i) -> Array:
	# A* по траві; річку можна перетнути лише прямо через пряму ділянку річки (брід)
	var open := {a: 0}; var came := {}; var gsc := {a: 0}
	while open.size() > 0:
		var cur: Vector2i = open.keys()[0]
		for k in open.keys():
			if open[k] < open[cur]: cur = k
		if cur == b:
			break
		open.erase(cur)
		for i in 6:
			var n := nbr(cur, i); var cost := 1
			if not inside(n):
				continue
			var t: String = ter.get(n, "m")
			if t == "r":
				var n2 := nbr(n, i)
				var rm := _river_mask(n)
				var dir := i % 3
				if not (inside(n2) and ter.get(n2, "m") in ["g", "h"] and rm[dir] == 0 and rm[(dir + 3) % 6] == 0 and _straight(rm)):
					continue
				if gsc.get(n2, 1e9) > gsc[cur] + 3:
					gsc[n2] = gsc[cur] + 3; came[n2] = [cur, n, dir]; open[n2] = gsc[n2] + cube_dist(n2, b)
				continue
			if not (t in ["g", "h"]) or (objs.has(n) and n != b):
				continue
			if road.has(n): cost = 0
			if gsc.get(n, 1e9) > gsc[cur] + cost + 1:
				gsc[n] = gsc[cur] + cost + 1; came[n] = [cur, null, -1]; open[n] = gsc[n] + cube_dist(n, b)
	var out := []
	var c := b
	if not came.has(b):
		return out
	while c != a:
		out.append(c)
		var info: Array = came[c]
		if info[1] != null:
			out.append(info[1]); cross[info[1]] = info[2]
		c = info[0]
	return out

# найдешевший шлях з розчищенням перешкод (ліс → луки, гори → пагорби, вода → луки)
func _carve(a: Vector2i, b: Vector2i) -> void:
	var COST := {"g": 1, "h": 1, "b": 99, "f": 4, "m": 7, "w": 9}
	var dist := {a: 0}; var came := {}; var open := {a: 0}
	while open.size() > 0:
		var cur: Vector2i = open.keys()[0]
		for k in open.keys():
			if open[k] < open[cur]: cur = k
		open.erase(cur)
		if cur == b: break
		for i in 6:
			var n := nbr(cur, i)
			if not inside(n): continue
			var e := mini(mini(n.x, MW - 1 - n.x), mini(n.y, MH - 1 - n.y))
			if e == 0 and n != b: continue
			var t: String = ter.get(n, "m")
			if t == "r":
				var n2 := nbr(n, i); var rm := _river_mask(n); var dir := i % 3
				if not (inside(n2) and ter.get(n2, "m") != "r" and ter.get(n2, "m") != "b" and rm[dir] == 0 and rm[(dir + 3) % 6] == 0 and _straight(rm)): continue
				var c2: int = dist[cur] + 5 + int(COST.get(ter.get(n2, "m"), 5))
				if c2 < int(dist.get(n2, 1 << 30)):
					dist[n2] = c2; came[n2] = [cur, n, dir]; open[n2] = c2 + cube_dist(n2, b)
				continue
			var c: int = dist[cur] + int(COST.get(t, 5))
			if c < int(dist.get(n, 1 << 30)):
				dist[n] = c; came[n] = [cur, null, -1]; open[n] = c + cube_dist(n, b)
	if not came.has(b): return
	var c3 := b
	while c3 != a:
		var info: Array = came[c3]
		var t2: String = ter.get(c3, "g")
		if t2 in ["f", "w"]: ter[c3] = "g"
		elif t2 == "m": ter[c3] = "h"
		if info[1] != null: cross[info[1]] = info[2]
		c3 = info[0]

func _river_mask(v: Vector2i) -> Array:
	var m := []
	for i in 6:
		m.append(1 if ter.get(nbr(v, i), "") == "r" else 0)
	# витік і гирло: річка виходить за край карти
	if v.y == 0:
		if m[1]: m[4] = 1
		elif m[2]: m[5] = 1
	if v.y == MH - 1:
		if m[4]: m[1] = 1
		elif m[5]: m[2] = 1
	return m

func _straight(m: Array) -> bool:
	return m.count(1) == 2 and ((m[0] and m[3]) or (m[1] and m[4]) or (m[2] and m[5]))

func _road_mask(v: Vector2i) -> Array:
	var m := []
	for i in 6:
		var n := nbr(v, i)
		var on: bool = road.has(n) or (cross.has(n) and cross[n] == i % 3) or n == castle or (n in portals)
		m.append(1 if on else 0)
	return m

func _pick_tile(lib: Dictionary, want: Array) -> Array:
	# повертає [ім'я, поворот у кроках по 60°]; поворот на k зсуває вихід i у i-k
	for n in lib:
		var m: Array = lib[n]
		for k in 6:
			var ok := true
			for i in 6:
				if want[(i - k + 6) % 6] != m[i]:
					ok = false; break
			if ok:
				return [n, k]
	return []

# ---------- побудова 3D ----------
func _build_world() -> void:
	var we := WorldEnvironment.new(); var env := Environment.new(); var sky := Sky.new(); var sm := ProceduralSkyMaterial.new()
	var SKY := {"meadow": ["#5d8ac4", "#f1dcb4", "#b8c8d8"], "forest": ["#4f7aa8", "#d9e3c4", "#a9bfa8"], "hills": ["#5d84b4", "#ead8b8", "#bcc4cc"],
		"steppe": ["#6a8fc0", "#f4ddb0", "#d8ccb0"], "desert": ["#6f9ad0", "#fbe3b4", "#efdcb8"], "snow": ["#7d9cc4", "#eef2f8", "#e4ecf4"],
		"swamp": ["#55707a", "#b8c4a0", "#8a9a80"], "dead": ["#4a4458", "#9a8f9e", "#7a7480"], "volcano": ["#3a2a2e", "#c0684a", "#6a4a40"]}
	var sk: Array = SKY.get(biome, SKY.meadow)
	sm.sky_top_color = Color(sk[0]); sm.sky_horizon_color = Color(sk[1]); sm.ground_bottom_color = Color("#3c4a2e"); sm.ground_horizon_color = Color(sk[1])
	sky.sky_material = sm; env.background_mode = Environment.BG_SKY; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.36, 0.39, 0.46)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true; env.fog_light_color = Color(sk[2]); env.fog_density = 0.006 if biome in ["meadow", "desert", "steppe", "hills"] else 0.012; env.fog_sky_affect = 0.0
	we.environment = env; world.add_child(we)
	env3 = env; _sky_mat = sm; _sky0 = [sm.sky_top_color, sm.sky_horizon_color]
	sun = DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-52, -30, 0); sun.light_energy = 1.0
	sun.light_color = Color("#fff1d6"); sun.shadow_enabled = true; sun.directional_shadow_max_distance = 45.0
	world.add_child(sun)
	cam = Camera3D.new(); cam.fov = 45; world.add_child(cam); cam.current = true
	var rng := RandomNumberGenerator.new(); rng.seed = 4242
	for v in ter.keys():
		var p := hex_pos(v); var t: String = ter[v]
		if t == "w":
			_inst("hex/hex_water.gltf", p)
		elif t == "r":
			var rm := _river_mask(v)
			if cross.has(v):
				var d: int = cross[v]
				var rd := [0, 0, 0, 0, 0, 0]; rd[d] = 1; rd[d + 3] = 1
				var ri := rm.find(1)
				var name := "hex_river_crossing_A" if (d - ri + 6) % 3 == 1 else "hex_river_crossing_B"
				var base_m: Array = [1, 0, 0, 1, 0, 0]
				var k := (0 - ri + 6) % 6 if rm[ri] == 1 else 0
				k = (6 - ri) % 6
				_inst("rivers/%s.gltf" % name, p, deg_to_rad(60 * k))
			else:
				var pk := _pick_tile(RIVERS, rm)
				if pk.is_empty(): pk = ["hex_river_A", 0]
				_inst("rivers/%s.gltf" % pk[0], p, deg_to_rad(60 * pk[1]))
		elif road.has(v):
			var pk := _pick_tile(ROADS, _road_mask(v))
			if pk.is_empty(): pk = ["hex_road_M", 0]
			_inst("roads/%s.gltf" % pk[0], p, deg_to_rad(60 * pk[1]))
		else:
			_inst("hex/hex_grass.gltf", p)
		match t:
			"f":
				_inst("nature/%s.gltf" % ["trees_A_large", "trees_B_large", "trees_A_medium", "trees_B_medium"][rng.randi() % 4], p, rng.randf() * TAU)
			"m":
				_inst("nature/%s.gltf" % ["mountain_A_grass_trees", "mountain_B_grass", "mountain_C_grass_trees"][rng.randi() % 3], p, rng.randf() * TAU)
			"h":
				_inst("nature/%s.gltf" % ["hill_single_A", "hill_single_B", "hills_C"][rng.randi() % 3], p, rng.randf() * TAU, 0.8)
			"g":
				var deco := ["tree_single_A", "tree_single_B", "rock_single_A", "rock_single_C"]
				if biome in ["desert", "volcano", "dead"]: deco = ["rock_single_A", "rock_single_B", "rock_single_C", "rock_single_D", "tree_single_B"]
				if not road.has(v) and not objs.has(v) and rng.randf() < 0.12:
					_inst("nature/%s.gltf" % deco[rng.randi() % deco.size()], p + Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)), rng.randf() * TAU)
	# околиця за межами карти
	for y in range(-3, MH + 3):
		for x in range(-3, MW + 3):
			var v := Vector2i(x, y)
			if inside(v): continue
			var p := hex_pos(v) + Vector3(0, -0.15, 0)
			_inst("hex/hex_grass.gltf", p)
			_inst("nature/%s.gltf" % ["mountain_A_grass_trees", "mountain_B_grass", "trees_A_large", "trees_B_large"][rng.randi() % 4], p, rng.randf() * TAU)
	# дикі тварини для краси: пасуться на вільних луках
	var WILD := {"meadow": ["Cow", "Horse", "Deer", "Donkey"], "forest": ["Deer", "Stag", "Fox"], "hills": ["Alpaca", "Stag", "Donkey"],
		"steppe": ["Horse", "Bull", "Fox"], "desert": ["Alpaca", "Donkey"], "snow": ["Husky", "Stag", "Wolf"], "swamp": ["Frog", "Snake"]}
	var wild: Array = WILD.get(biome, [])
	var wrng := RandomNumberGenerator.new(); wrng.seed = 515 + G.land
	var cells := ter.keys().filter(func(v): return ter[v] == "g" and not road.has(v) and not objs.has(v) and cube_dist(v, castle) > 3)
	for i in mini(9, cells.size()) if wild.size() > 0 else 0:
		var v: Vector2i = cells[wrng.randi() % cells.size()]
		var f: String = wild[wrng.randi() % wild.size()]
		var an: Node3D = bview._beast({"path": "res://assets/quaternius/%s.glb" % f, "tint": Color.WHITE, "len": 0.75 if f in ["Fox", "Frog", "Snake"] else 1.2, "fly": false})
		an.position = hex_pos(v) + Vector3(wrng.randf_range(-0.4, 0.4), 0, wrng.randf_range(-0.4, 0.4)); an.rotation.y = wrng.randf() * TAU
		world.add_child(an)
		bview.play(an, "Eating" if wrng.randf() < 0.5 else "Idle", true, wrng.randf_range(0.8, 1.1))

	# будівлі, мости, об'єкти
	var cn := _bld(_fac().castle, true); cn.position = hex_pos(castle); cn.rotation.y = -PI / 2; world.add_child(cn)
	for d in [Vector2(-0.9, 0.7), Vector2(0.9, 0.7)]:
		var fl := _scene("props/flag_%s.gltf" % _fac().flag).instantiate() as Node3D; bview._crisp(fl)
		fl.position = hex_pos(castle) + Vector3(d.x, 0, d.y); fl.scale = Vector3.ONE * 1.3; world.add_child(fl)
	for v in cross.keys():
		_inst("bld/building_bridge_A.gltf", hex_pos(v), _bridge_rot(v))
	_flush_batches()
	for v in objs.keys():
		_spawn_obj(v)
	hl_mesh = ImmediateMesh.new()
	var hl := MeshInstance3D.new(); hl.mesh = hl_mesh
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.no_depth_test = false
	hl.material_override = m; hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(hl)

# ---------- відродження в часі гри ----------
## пул військ землі: усі види з її загонів (для різноманіття ворожих армій)
func land_pool() -> Array:
	var out := []
	for gk in R.groups:
		for s2 in R.groups[gk].st:
			if Db.U.has(s2[0]) and not Db.player_only(s2[0]) and not out.has(s2[0]): out.append(s2[0])
	return out

## Ворожа армія з 3–6 різних видів військ. Сила армії (сумарне здоров'я) лишається тією самою.
## minimal — лише добрати до 3 видів (для загонів, складених деінде).
func diversify(st: Array, key: String, minimal := false) -> Array:
	var merged := {}; var order := []
	for s2 in st:
		var t: String = s2[0]
		if not Db.U.has(t): continue
		if not merged.has(t): merged[t] = 0; order.append(t)
		merged[t] += int(s2[1])
	if order.is_empty(): return st
	var rng := RandomNumberGenerator.new(); rng.seed = absi(hash(key + ":mix"))
	var want := 3 if minimal else 3 + rng.randi() % 4
	var pw := 0.0
	for t in order: pw += float(Db.U[t].hp) * merged[t]
	if order.size() >= want and order.size() <= 6:
		return order.map(func(t): return [t, merged[t]])
	if order.size() > 6:
		order.sort_custom(func(a, b): return float(Db.U[a].hp) * merged[a] > float(Db.U[b].hp) * merged[b])
		var keep6: Array = order.slice(0, 6); var kp := 0.0
		for t in keep6: kp += float(Db.U[t].hp) * merged[t]
		return keep6.map(func(t): return [t, maxi(1, roundi(merged[t] * pw / maxf(1.0, kp)))])
	var add_n: int = want - order.size()
	var share: float = pw * 0.4 / add_n   # нові види отримують 40% сили, старі — 60%
	var pool: Array = land_pool().filter(func(t): return not order.has(t) and float(Db.U[t].hp) <= share)
	if pool.size() < add_n:
		for t in Db.U:
			if pool.size() >= add_n * 3: break
			var u: Dictionary = Db.U[t]
			if t != "boneshot" and not order.has(t) and not pool.has(t) and not Db.player_only(t) and not bool(u.get("boss", false)) and float(u.hp) <= share and float(u.hp) >= share / 60.0 and int(u.get("price", 0)) > 0:
				pool.append(t)
	var picks := []
	while picks.size() < add_n and pool.size() > 0:
		var i := rng.randi() % pool.size(); picks.append(pool[i]); pool.remove_at(i)
	if picks.is_empty(): return order.map(func(t): return [t, merged[t]])
	var out := []
	var old_k := 1.0 - 0.4 * picks.size() / float(add_n)
	for t in order: out.append([t, maxi(1, roundi(merged[t] * old_k))])
	for t in picks: out.append([t, maxi(1, roundi(share / float(Db.U[t].hp)))])
	return out

func foe_group(o: Dictionary) -> Dictionary:
	if o.has("st"):
		var pw := 0
		for s2 in o.st: pw += int(Db.U[s2[0]].hp) * int(s2[1])
		var st0: Array = o.st if o.get("boss", false) else diversify(o.st, str(o.get("key", "")))
		return {"n": o.get("qname", "Квестовий загін"), "st": G.scale_st(st0), "gold": int(o.get("gold", 100 + pw / 4)), "exp": int(o.get("exp", 50 + pw / 6))}
	var gg: Dictionary = R.groups[o.g].duplicate()
	gg.st = G.scale_st(gg.st if o.get("boss", false) else diversify(gg.st, str(o.get("key", ""))))
	# перша земля: сторожа порталу м'якша, щоб новачок не застряг (знайдено ботом-тестером)
	if o.get("guard", false) and int(R.get("t", 0)) == 0:
		gg.st = gg.st.map(func(a): return [a[0], maxi(1, int(int(a[1]) * 0.65))])
	return gg

func resp_of(o: Dictionary) -> int:
	match o.kind:
		"foe":
			if o.get("quest", false): return int(o.get("resp", 0))
			if o.get("wboss", false): return 0
			if o.get("rival", false): return 45 * 60
			if o.kind == "dungeon": return 60 * 60
			if o.kind == "secret": return 0
			if o.get("boss", false): return 0
			if o.get("guard", false): return 0
			return int(G.RESPAWN.foe) / (2 if int(R.get("t", 0)) == 0 else 1)
		"chest", "flag": return int(G.RESPAWN[o.kind])
		"res": return 20 * 60
	return 0

func quest_active(o: Dictionary) -> bool:
	if not o.get("quest", false): return true
	for q in G.quest_spawns.get(G.land, []):
		if q.key == o.key: return bool(q.get("active", true))
	return false

# повертає, скільки об'єктів відродилось
func respawn_tick(animate: bool) -> int:
	var n := 0
	for v in objs:
		var o: Dictionary = objs[v]
		if not o.has("key") or not G.done.has(o.key): continue
		var r := resp_of(o)
		if r <= 0 or G.time_left(o.key, r) > 0 or v == hero_pos: continue
		G.done.erase(o.key)
		if o.kind == "chest":
			var rr := RandomNumberGenerator.new(); rr.randomize()
			o.erase("item")
			if rr.randf() < 0.25: o.item = G.roll_item(int(R.get("t", 0)), rr)
		if animate and world.get_parent() != null:
			_spawn_obj(v)
			if obj_nodes.has(v):
				var nd: Node3D = obj_nodes[v]; nd.scale = Vector3.ONE * 0.01
				var tw := nd.create_tween(); tw.tween_property(nd, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		n += 1
	return n

var _tick := 0.0
var _mk_tick := 0
var last_losses := {}
var last_killed := 0

func _spawn_obj(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	if o.has("key") and G.done.has(o.key):
		return
	if not quest_active(o):
		return
	var p := hex_pos(v)
	var root := Node3D.new(); root.position = p; world.add_child(root)
	match o.kind:
		"bld":
			var b := _bld(o.file); b.rotation.y = randf() * TAU; root.add_child(b)
		"chest":
			var c := _scene("props/crate_open.gltf").instantiate() as Node3D; bview._crisp(c); c.scale = Vector3.ONE * 2.2; root.add_child(c)
			var s := _scene("props/sack.gltf").instantiate() as Node3D; bview._crisp(s); s.position = Vector3(0.6, 0, 0.3); s.scale = Vector3.ONE * 1.6; root.add_child(s)
			_glow(root, Color("#ffd54a"))
		"art":
			var orb := MeshInstance3D.new(); var sph := SphereMesh.new(); sph.radius = 0.32; sph.height = 0.64; orb.mesh = sph
			var om := StandardMaterial3D.new(); om.albedo_color = Color("#ffd24a"); om.emission_enabled = true; om.emission = Color("#ffb020"); om.emission_energy_multiplier = 1.6
			orb.material_override = om; orb.position.y = 0.9; root.add_child(orb)
			var ped := MeshInstance3D.new(); var pcm := CylinderMesh.new(); pcm.top_radius = 0.25; pcm.bottom_radius = 0.38; pcm.height = 0.5; ped.mesh = pcm
			var pmm := StandardMaterial3D.new(); pmm.albedo_color = Color("#8a8070"); ped.material_override = pmm; ped.position.y = 0.25; root.add_child(ped)
			var ot := root.create_tween().set_loops(); ot.tween_property(orb, "position:y", 1.1, 1.0).set_trans(Tween.TRANS_SINE); ot.tween_property(orb, "position:y", 0.9, 1.0).set_trans(Tween.TRANS_SINE)
			orb.scale = Vector3.ONE * 1.4
			_glow(root, Color("#ffd24a"))
			_beacon(root, Color("#ffc830"), 8.0, "★ " + str(G.item(o.item).n))
		"fort":
			var fc := _scene("bld/building_castle_red.gltf").instantiate() as Node3D; bview._crisp(fc); fc.scale = Vector3.ONE * 0.9; root.add_child(fc)
			_beacon(root, Color("#5a8aff") if G.forts.has(str(G.land)) else Color("#ff6a3a"), 8.0, "Ваша фортеця" if G.forts.has(str(G.land)) else "Ворожа фортеця")
		"secret":
			var sm := {"ruins": "nature/rock_single_C.gltf", "magetower": "bld/building_tower_B_blue.gltf", "grave": "nature/rock_single_A.gltf", "shrine": "bld/building_well_yellow.gltf"}
			var sn := _scene(sm.get(o.sub, "nature/rock_single_C.gltf")).instantiate() as Node3D; bview._crisp(sn); sn.scale = Vector3.ONE * (2.2 if o.sub in ["ruins", "grave"] else 0.75); root.add_child(sn)
			_beacon(root, Color("#5affd0"), 6.0, {"ruins": "Стародавні руїни", "magetower": "Вежа мага", "grave": "Старе кладовище", "shrine": "Святилище"}.get(o.sub, "Таємне місце"))
		"dungeon":
			var rk := _scene("nature/rock_single_D.gltf").instantiate() as Node3D; bview._crisp(rk); rk.scale = Vector3.ONE * 3.0; root.add_child(rk)
			var hole := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.5; cm.bottom_radius = 0.5; cm.height = 0.02; hole.mesh = cm
			var hm := StandardMaterial3D.new(); hm.albedo_color = Color(0.02, 0.02, 0.03); hole.material_override = hm; hole.position = Vector3(0.6, 0.03, 0.5); root.add_child(hole)
			_beacon(root, Color("#8a5aff"), 7.0, "Підземелля")
		"harbor":
			var hb2 := _scene("bld/building_watermill_blue.gltf").instantiate() as Node3D; bview._crisp(hb2); hb2.scale = Vector3.ONE * 0.8; root.add_child(hb2)
			_beacon(root, Color("#4ac8ff"), 5.0, "Пристань")
		"stele":
			var st0 := _scene("nature/rock_single_A.gltf").instantiate() as Node3D; bview._crisp(st0); st0.scale = Vector3(1.2, 3.2, 1.2); root.add_child(st0)
			var orb2 := MeshInstance3D.new(); var sp2 := SphereMesh.new(); sp2.radius = 0.25; sp2.height = 0.5; orb2.mesh = sp2
			var om2 := StandardMaterial3D.new(); om2.albedo_color = Color("#ffd36b"); om2.emission_enabled = true; om2.emission = Color("#ffb020"); om2.emission_energy_multiplier = 2.0
			orb2.material_override = om2; orb2.position.y = 2.4; root.add_child(orb2)
			var ot2 := root.create_tween().set_loops(); ot2.tween_property(orb2, "position:y", 2.7, 1.2).set_trans(Tween.TRANS_SINE); ot2.tween_property(orb2, "position:y", 2.4, 1.2).set_trans(Tween.TRANS_SINE)
			_glow(root, Color("#ffd36b")); _beacon(root, Color("#ffd36b"), 7.0, "Стела Іскор")
		"rgate":
			for sx in [-0.55, 0.55]:
				var pil := _scene("bld/building_tower_base_blue.gltf").instantiate() as Node3D; bview._crisp(pil); pil.scale = Vector3(0.45, 0.9, 0.45); pil.position.x = sx; root.add_child(pil)
			var arch := MeshInstance3D.new(); var tm2 := TorusMesh.new(); tm2.inner_radius = 0.5; tm2.outer_radius = 0.62; arch.mesh = tm2
			var am2 := StandardMaterial3D.new(); am2.albedo_color = Color("#b070ff"); am2.emission_enabled = true; am2.emission = Color("#8a40ff"); am2.emission_energy_multiplier = 2.2
			arch.material_override = am2; arch.rotation_degrees.x = 90; arch.position.y = 1.0; root.add_child(arch)
			var at2 := root.create_tween().set_loops(); at2.tween_property(arch, "rotation_degrees:y", 360.0, 6.0).from(0.0)
			_glow(root, Color("#b070ff")); _beacon(root, Color("#b070ff"), 8.0, "Брама забігу")
		"umarket":
			var mk := _scene("bld/building_market_red.gltf").instantiate() as Node3D; bview._crisp(mk); mk.scale = Vector3.ONE * 0.85; root.add_child(mk)
			_beacon(root, Color("#ffd36b"), 6.0, "Ринок військ")
		"runeforge":
			var bs := _scene("bld/building_blacksmith_blue.gltf").instantiate() as Node3D; bview._crisp(bs); bs.scale = Vector3.ONE * 0.85; root.add_child(bs)
			_glow(root, Color("#7ac8ff")); _beacon(root, Color("#7ac8ff"), 6.0, "Кузня рун")
		"artshop":
			var ab := _scene("bld/building_market_blue.gltf").instantiate() as Node3D; bview._crisp(ab); ab.scale = Vector3.ONE * 0.85; root.add_child(ab)
			_beacon(root, Color("#c08aff"), 6.0, "Лавка артефактів")
		"qpoint":
			var tent := _scene("props/tent.gltf").instantiate() as Node3D; bview._crisp(tent); tent.scale = Vector3.ONE * 1.2; root.add_child(tent)
			_beacon(root, Color("#ffd84a"), 6.0, "Місце призначення каравану")
		"gnome":
			var gt := _scene("props/crate_A_big.gltf").instantiate() as Node3D; bview._crisp(gt); gt.scale = Vector3.ONE * 1.6; root.add_child(gt)
			var gs := _scene("props/sack.gltf").instantiate() as Node3D; bview._crisp(gs); gs.position = Vector3(0.5, 0, 0.4); gs.scale = Vector3.ONE * 1.4; root.add_child(gs)
			var gf := _scene("props/flag_blue.gltf").instantiate() as Node3D; bview._crisp(gf); gf.position = Vector3(-0.4, 0, -0.3); gf.scale = Vector3.ONE * 1.8; root.add_child(gf)
		"mage":
			var tn := _scene("props/tent.gltf").instantiate() as Node3D; bview._crisp(tn); tn.scale = Vector3.ONE * 0.9; tn.position = Vector3(0.35, 0, 0.3); root.add_child(tn)
			var msp: Dictionary = bview._model("mage")
			if msp.kind == "model":
				var mm3: Node3D = bview._make_model(msp); mm3.position = Vector3(-0.25, 0, -0.1); mm3.rotation.y = -PI / 2; root.add_child(mm3); bview.play(mm3, msp.idle, true)
			_beacon(root, Color("#9a7aff"), 5.0, "Мандрівний маг")
		"site":
			var built: bool = G.prod.has(o.key)
			if built:
				var fn: String = {"ore": "bld/building_mine_blue.gltf", "herb": "bld/building_windmill_green.gltf", "hide": "bld/building_lumbermill_red.gltf", "gold": "bld/building_mine_yellow.gltf"}[o.r]
				var bn := _scene(fn).instantiate() as Node3D; bview._crisp(bn); bn.scale = Vector3.ONE * 0.8; root.add_child(bn)
				var lv := int(G.prod[o.key].lvl)
				for li in lv:
					var fl2 := _scene("props/flag_yellow.gltf").instantiate() as Node3D; bview._crisp(fl2); fl2.scale = Vector3.ONE * 1.1; fl2.position = Vector3(-0.55 + 0.3 * li, 0, 0.55); root.add_child(fl2)
			else:
				var cr := _scene("props/crate_A_big.gltf").instantiate() as Node3D; bview._crisp(cr); cr.scale = Vector3.ONE * 1.2; cr.position = Vector3(0.2, 0, 0.1); root.add_child(cr)
				var sk := _scene("props/sack.gltf").instantiate() as Node3D; bview._crisp(sk); sk.scale = Vector3.ONE * 1.2; sk.position = Vector3(-0.3, 0, 0.3); root.add_child(sk)
				var pf := _scene("props/flag_green.gltf").instantiate() as Node3D; bview._crisp(pf); pf.scale = Vector3.ONE * 1.6; pf.position = Vector3(-0.35, 0, -0.35); root.add_child(pf)
				_beacon(root, Color("#8fe08a"), 4.0, "Ділянка: %s" % G.PROD[o.r].n)
		"sphinx":
			# кам'яний сфінкс: постамент, тіло лева й голова, у бронзових тонах
			var stone := StandardMaterial3D.new(); stone.albedo_color = Color("#c9a86a"); stone.roughness = 0.9
			var base := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(1.3, 0.25, 0.8); base.mesh = bm; base.material_override = stone; base.position.y = 0.125; root.add_child(base)
			var body := MeshInstance3D.new(); var bdm := BoxMesh.new(); bdm.size = Vector3(1.0, 0.38, 0.5); body.mesh = bdm; body.material_override = stone; body.position = Vector3(-0.1, 0.44, 0); root.add_child(body)
			var head := MeshInstance3D.new(); var hm := BoxMesh.new(); hm.size = Vector3(0.36, 0.46, 0.4); head.mesh = hm; head.material_override = stone; head.position = Vector3(0.38, 0.8, 0); root.add_child(head)
			var hood := MeshInstance3D.new(); var hdm := PrismMesh.new(); hdm.size = Vector3(0.56, 0.3, 0.5); hood.mesh = hdm
			var gold := StandardMaterial3D.new(); gold.albedo_color = Color("#3a5ab0"); hood.material_override = gold; hood.position = Vector3(0.38, 1.12, 0); root.add_child(hood)
			_beacon(root, Color("#ffd24a"), 5.5, "Сфінкс")
		"wisp":
			var orb := MeshInstance3D.new(); var sm3 := SphereMesh.new(); sm3.radius = 0.22; sm3.height = 0.44; orb.mesh = sm3
			var om := StandardMaterial3D.new(); om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; om.albedo_color = Color("#9affe0"); om.emission_enabled = true; om.emission = Color("#5affc0"); orb.material_override = om
			orb.position = Vector3(0, 1.0, 0); root.add_child(orb)
			var otw := orb.create_tween().set_loops(); otw.tween_property(orb, "position:y", 1.4, 1.2).set_trans(Tween.TRANS_SINE); otw.tween_property(orb, "position:y", 0.9, 1.2).set_trans(Tween.TRANS_SINE)
		"caravan":
			var cw := _scene("props/tent.gltf").instantiate() as Node3D; bview._crisp(cw); cw.scale = Vector3.ONE * 0.8; root.add_child(cw)
			var cb := _scene("props/barrel.gltf").instantiate() as Node3D; bview._crisp(cb); cb.position = Vector3(0.6, 0, 0.4); cb.scale = Vector3.ONE * 1.4; root.add_child(cb)
			var cs := _scene("props/sack.gltf").instantiate() as Node3D; bview._crisp(cs); cs.position = Vector3(-0.6, 0, 0.3); cs.scale = Vector3.ONE * 1.6; root.add_child(cs)
			var cf := _scene("props/flag_green.gltf").instantiate() as Node3D; bview._crisp(cf); cf.position = Vector3(0.2, 0, -0.5); cf.scale = Vector3.ONE * 1.6; root.add_child(cf)
		"res":
			if o.r == "ore":
				var ro := _scene("nature/rock_single_B.gltf").instantiate() as Node3D; bview._crisp(ro); ro.scale = Vector3.ONE * 1.1; root.add_child(ro)
				var gem := MeshInstance3D.new(); var pm := PrismMesh.new(); pm.size = Vector3(0.28, 0.45, 0.28); gem.mesh = pm
				var gm := StandardMaterial3D.new(); gm.albedo_color = Color("#7ad0ff"); gm.emission_enabled = true; gm.emission = Color("#3a90ff"); gm.emission_energy_multiplier = 0.8; gem.material_override = gm
				gem.position = Vector3(0.15, 0.55, 0.1); root.add_child(gem)
			else:
				for k in 5:
					var leaf := MeshInstance3D.new(); var sm2 := SphereMesh.new(); sm2.radius = 0.22; sm2.height = 0.36; leaf.mesh = sm2
					var lm := StandardMaterial3D.new(); lm.albedo_color = Color("#5fbf4a") if k % 2 == 0 else Color("#e0d050"); leaf.material_override = lm
					leaf.position = Vector3(cos(k * 1.3) * 0.35, 0.18, sin(k * 1.3) * 0.35); root.add_child(leaf)
		"qchest":
			var qc := _scene("props/crate_A_small.gltf").instantiate() as Node3D; bview._crisp(qc); qc.scale = Vector3.ONE * 2.4; root.add_child(qc)
			_beacon(root, Color("#7ad0ff"), 5.0, "Загублена скриня")
		"flag":
			var f := _scene("props/flag_yellow.gltf").instantiate() as Node3D; bview._crisp(f); f.scale = Vector3.ONE * 2.4; root.add_child(f)
			var ft := f.create_tween().set_loops(); ft.tween_property(f, "rotation:y", TAU, 5.0).from(0.0)
			_glow(root, Color("#fff2a0"))
			_beacon(root, Color("#ffe680"), 4.5, "+%d лідерства" % int(o.lead))
		"portal":
			var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.7; tm.outer_radius = 0.9; ring.mesh = tm
			var mm := StandardMaterial3D.new(); mm.albedo_color = Color("#8ad0ff"); mm.emission_enabled = true; mm.emission = Color("#4aa8ff"); mm.emission_energy_multiplier = 2.0
			ring.material_override = mm; ring.rotation_degrees = Vector3(90, 0, 0); ring.position.y = 1.0; root.add_child(ring)
			var disc := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.7; cm.bottom_radius = 0.7; cm.height = 0.02; disc.mesh = cm
			var dm := StandardMaterial3D.new(); dm.albedo_color = Color(0.5, 0.8, 1.0, 0.45); dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			disc.material_override = dm; disc.rotation_degrees = Vector3(90, 0, 0); disc.position.y = 1.0; root.add_child(disc)
			var l := OmniLight3D.new(); l.light_color = Color("#8ad0ff"); l.light_energy = 2.0; l.position.y = 1.0; root.add_child(l)
			var tw := root.create_tween().set_loops(); tw.tween_property(ring, "rotation_degrees:y", 360.0, 6.0).from(0.0)
			var pl := Label3D.new(); pl.text = "→ " + str(Db.REGS[o.to].name); pl.font = Db.font(true); pl.font_size = 52; pl.pixel_size = 0.008
			pl.billboard = BaseMaterial3D.BILLBOARD_ENABLED; pl.modulate = Color("#cfeaff"); pl.outline_size = 12; pl.outline_modulate = Color(0, 0, 0, 0.85)
			pl.position = Vector3(0, 2.4, 0); pl.no_depth_test = true; root.add_child(pl)
		"foe":
			var st: Array = foe_group(o).st
			var lead_t: String = st[0][0]
			var best := 0
			for s in st:
				if int(Db.U[s[0]].hp) * int(s[1]) > best:
					best = int(Db.U[s[0]].hp) * int(s[1]); lead_t = s[0]
			var spec: Dictionary = bview._model(lead_t)
			if spec.kind == "model":
				for i in mini(spec.n, 2):
					var m: Node3D = bview._make_model(spec)
					m.position = [Vector3(0.3, 0, -0.25), Vector3(-0.3, 0, 0.25)][i] if spec.n > 1 else Vector3.ZERO
					m.rotation.y = -PI / 2 + randf_range(-0.4, 0.4); root.add_child(m)
					bview.play(m, spec.idle, true, randf_range(0.9, 1.1))
			else:
				var sp := Sprite3D.new(); sp.texture = Db.fig_tex(lead_t, "foe"); sp.pixel_size = 0.02
				var og := Db.fig_origin(lead_t, "foe") * Db.FIG_SCALE
				sp.centered = false; sp.offset = Vector2(og.x, -og.y - sp.texture.get_height())
				sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y; sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD; sp.shaded = false
				root.add_child(sp)
			var fl := _scene("props/flag_red.gltf").instantiate() as Node3D; bview._crisp(fl); fl.position = Vector3(-0.6, 0, -0.5); root.add_child(fl)
			if o.get("rival", false) or o.get("boss", false):
				_beacon(root, Color("#c04aff") if o.get("rival", false) else Color("#ff3a2a"), 9.0, "")
				root.scale = Vector3.ONE * (1.25 if o.get("rival", false) else 1.5)
			var lbl := Label3D.new(); lbl.text = ("★ " if o.get("quest", false) else "") + str(foe_group(o).n); lbl.font = Db.font(true); lbl.font_size = 48; lbl.pixel_size = 0.008
			lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lbl.modulate = Color("#ffd8d0"); lbl.outline_size = 10; lbl.outline_modulate = Color(0, 0, 0, 0.8)
			lbl.position = Vector3(0, 2.3 if not o.get("guard", false) else 2.6, 0); lbl.no_depth_test = true; root.add_child(lbl)
	obj_nodes[v] = root
	if not explored(v): root.visible = false

# світловий стовп і напис над важливими знахідками, щоб їх було видно здалеку
func _beacon(root: Node3D, col: Color, h: float, text: String) -> void:
	var beam := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.12; cm.bottom_radius = 0.38; cm.height = h; cm.cap_top = false; cm.cap_bottom = false
	beam.mesh = cm; beam.position.y = h * 0.5; beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm := StandardMaterial3D.new(); bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; bm.albedo_color = Color(col, 0.35); bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = bm; root.add_child(beam)
	var bt := beam.create_tween().set_loops()
	bt.tween_property(bm, "albedo_color:a", 0.15, 1.1).set_trans(Tween.TRANS_SINE); bt.tween_property(bm, "albedo_color:a", 0.4, 1.1).set_trans(Tween.TRANS_SINE)
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.75; tm.outer_radius = 0.9; ring.mesh = tm; ring.position.y = 0.08
	var rm := StandardMaterial3D.new(); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rm.albedo_color = col; rm.emission_enabled = true; rm.emission = col
	ring.material_override = rm; ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; root.add_child(ring)
	var rt := ring.create_tween().set_loops()
	rt.tween_property(ring, "scale", Vector3(1.25, 1, 1.25), 0.9).set_trans(Tween.TRANS_SINE); rt.tween_property(ring, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_SINE)
	var lbl := Label3D.new(); lbl.text = text; lbl.font = Db.font(true); lbl.font_size = 46; lbl.pixel_size = 0.008; lbl.modulate = col.lightened(0.4)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lbl.outline_size = 12; lbl.outline_modulate = Color(0, 0, 0, 0.85); lbl.no_depth_test = true
	lbl.position.y = minf(h, 3.0) + 0.2; root.add_child(lbl)

func _glow(root: Node3D, col: Color) -> void:
	var l := OmniLight3D.new(); l.light_color = col; l.light_energy = 1.2; l.omni_range = 2.2; l.position.y = 0.8; root.add_child(l)

func _spawn_hero() -> void:
	hero = Node3D.new(); world.add_child(hero)
	hero.position = hex_pos(hero_pos)
	var spec: Dictionary = bview._model("captain")
	var m: Node3D = bview._make_model(spec); hero.add_child(m); m.rotation.y = PI / 2
	hero_models = [m]
	bview.play(m, "Idle", true)
	var fl := _scene("props/flag_blue.gltf").instantiate() as Node3D; bview._crisp(fl); fl.position = Vector3(-0.5, 0, 0.4); fl.scale = Vector3.ONE * 0.8; hero.add_child(fl)

# ---------- камера ----------
func _update_camera(snap := false) -> void:
	var target := (hero.position if cam_focus == Vector3.INF else cam_focus) + Vector3(0, 0.5, 0)
	var p := deg_to_rad(pitch); var y := deg_to_rad(yaw)
	var want := target + Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * dist
	cam.position = want if snap else cam.position.lerp(want, 0.15)
	cam.look_at(cam.position + (target - want).normalized() if not snap else target, Vector3.UP)
	if snap: cam.look_at(target, Vector3.UP)

# ---------- підказка при наведенні: хто там, сила, нагорода ----------
var _tip_lbl: PanelContainer
var _tip_txt: RichTextLabel
var _tip_pos := Vector2.ZERO
var _tip_last := Vector2i(-9, -9)
func _hover_tip(v: Vector2i) -> void:
	if _tip_lbl == null:
		_tip_lbl = PanelContainer.new(); _tip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_tip_lbl)
		var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.07, 0.05, 0.03, 0.9); sb.border_color = Color("#a8843a"); sb.set_border_width_all(1); sb.set_corner_radius_all(5); sb.content_margin_left = 8; sb.content_margin_right = 8; sb.content_margin_top = 4; sb.content_margin_bottom = 4
		_tip_lbl.add_theme_stylebox_override("panel", sb)
		_tip_txt = RichTextLabel.new(); _tip_txt.bbcode_enabled = true; _tip_txt.fit_content = true; _tip_txt.custom_minimum_size = Vector2(260, 0); _tip_txt.add_theme_font_size_override("normal_font_size", 14); _tip_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tip_lbl.add_child(_tip_txt)
	var t := _tip_text(v)
	if v != _tip_last and objs.has(v) and str(objs[v].get("kind", "")) == "foe" and not G.done.has(objs[v].get("key", "~")): Snd.rumble(0.12, 0.0, 0.04)
	_tip_last = v
	_tip_lbl.visible = t != "" and not panel.visible and not castle_open()
	if t == "": return
	_tip_txt.text = t
	_tip_lbl.reset_size()
	var vs := get_viewport_rect().size
	_tip_lbl.position = Vector2(clampf(_tip_pos.x + 18, 0, vs.x - 290), clampf(_tip_pos.y + 18, 60, vs.y - 120))

func _tip_text(v: Vector2i) -> String:
	if v.x < 0 or not objs.has(v) or not explored(v): return ""
	var o: Dictionary = objs[v]
	if o.has("key") and G.done.has(o.key) and o.kind in ["foe", "chest", "flag", "res"]: return ""
	match o.kind:
		"foe":
			var g := foe_group(o)
			var r := _power(g.st) / maxf(1.0, _power(G.army))
			var est := "[color=#8fe08a]слабкий[/color]" if r < 0.6 else ("[color=#f2c94c]рівний[/color]" if r < 1.3 else "[color=#ff8a7a]сильний[/color]")
			var lst := []
			for a in g.st: lst.append("%s ×%d" % [Db.U[a[0]].n, int(a[1])])
			return "[b]%s[/b]%s\n%s\nДля вас: %s · нагорода %d золота" % [g.get("n", o.get("qname", "Вороги")), " (сторожа порталу)" if o.get("guard", false) else "", ", ".join(lst), est, int(g.get("gold", 0))]
		"chest": return "[b]Скриня[/b]\n≈%d золота%s" % [int(o.get("gold", 0)), ", можлива річ" if o.has("item") else ""]
		"flag": return "[b]Знак лідерства[/b]\nБільше лідерства — більша армія"
		"res": return "[b]%s[/b] ×%d\nДля ремесла в кузні" % [str(G.RES_N.get(o.r, "ресурс")).capitalize(), int(o.get("n", 1))]
		"art": return "[b]Легендарний артефакт[/b]\n%s" % G.item(o.item).n
		"castle": return "[b]Замок «%s»[/b]\nНайм військ, будівництво, поселення" % R.castle
		"portal": return "[b]Портал: %s[/b]\n%s" % [Db.REGS[o.to].name, "Ви вже там бували" if G.visited.has(o.to) else "Нова земля"]
		"caravan": return "[b]Купецький караван[/b]\nОхороняти чи пограбувати?"
		"gnome": return "[b]Гном-торговець[/b]\nРідкісні речі, скоро піде"
		"mage": return "[b]Мандрівний маг[/b]\nСувої заклинань і еліксири, скоро піде"
		"stele": return "[b]Стела Іскор[/b]\nПостійні бонуси за Іскри із забігів"
		"rgate": return "[b]Брама забігу[/b]\nПочати забіг на 12 поверхів"
		"runeforge": return "[b]Кузня рун[/b]\nРуни для вдягнутих речей і переплавка"
		"artshop": return "[b]Лавка артефактів[/b]\nУсі артефакти гри за рідкістю"
		"umarket": return "[b]Ринок військ[/b]\nУсі війська гри за расами і звірі-компаньйони"
		"sphinx": return "[b]Сфінкс[/b]\nЗагадка: відповідь — артефакт, помилка — бій"
		"site":
			var pr: Dictionary = G.prod.get(o.key, {})
			if pr.is_empty(): return "[b]Ділянка: %s[/b]\nМожна збудувати — %s кожні 5 хвилин" % [G.PROD[o.r].n, G.PROD[o.r].ds]
			return "[b]%s, рівень %d[/b]\n+%d %s кожні 5 хвилин гри" % [G.PROD[o.r].n, int(pr.lvl), G.prod_amount(int(pr.lvl), o.r), G.RES_N[o.r]]
		"wisp": return "[b]Блукаючий вогник[/b]\nСкарб… або пастка"
		"dungeon": return "[b]Підземелля[/b]\nПоверхи з чудовиськами й скарбами"
		"harbor": return "[b]Пристань[/b]\nКорабель і морські походи"
		"fort": return "[b]Фортеця[/b]\nОблога дає щоденний дохід"
		"secret": return "[b]Таємне місце[/b]"
		"bld": return "[b]%s[/b]%s" % [ROLE_N.get(str(o.get("role", "")), "Будівля"), "\nЄ завдання!" if G.quest_for_giver(G.land, v).is_empty() == false else ""]
	return ""

func _process(delta: float) -> void:
	if not visible or hero == null:
		return
	if _tip_lbl and _tip_lbl.visible and (panel.visible or castle_open() or busy): _tip_lbl.visible = false
	_tick += delta
	if _tick >= 1.0:
		_tick = 0.0
		if not busy:
			var n := respawn_tick(true)
			if n > 0:
				_hint("На карті знову з'явились вороги чи скарби (%d)." % n)
				_preview(hover); _draw_hl()
		_top_text()
		_daynight()
		_world_tick()
		_night_tick()
		if _mk_tick % 10 == 0 and not "--pathtest" in OS.get_cmdline_user_args(): _wboss_check()
		if minimap:
			minimap.visible = bool(Snd.cfg.minimap) and not photo and not (hero_open() or panels_open() or castle_open() or overview_open() or shop_open())
			minimap.queue_redraw()
		_mk_tick += 1
		if _mk_tick % 10 == 0: _refresh_markers()
	_ai_t += delta
	if _ai_t >= 1.6:
		_ai_t = 0.0
		if FOES_MOVE and not "--pathtest" in OS.get_cmdline_user_args(): _ai_tick()
	var target := hero.position + Vector3(0, 0.5, 0)
	var p := deg_to_rad(pitch); var y := deg_to_rad(yaw)
	var want := target + Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * dist
	cam.position = cam.position.lerp(want, minf(1.0, delta * 6.0))
	cam.look_at(cam.position - Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)), Vector3.UP)
	# геймпад: правий стік — камера, хрестовина/лівий стік — курсор
	var rx := Snd.joy_axis(JOY_AXIS_RIGHT_X); var ry := Snd.joy_axis(JOY_AXIS_RIGHT_Y)
	if absf(rx) > 0.25 or absf(ry) > 0.25:
		yaw -= rx * 110.0 * delta; dist = clampf(dist + ry * 12.0 * delta, 9.0, 30.0)
	var dirs := {"l": [JOY_BUTTON_DPAD_LEFT, JOY_AXIS_LEFT_X, -1], "r": [JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X, 1], "u": [JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, -1], "d": [JOY_BUTTON_DPAD_DOWN, JOY_AXIS_LEFT_Y, 1]}
	for k in dirs:
		var dd: Array = dirs[k]
		var pad: bool = Snd.joy_btn(dd[0])
		var on: bool = pad or Snd.joy_axis(dd[1]) * dd[2] > 0.5
		if not on:
			_rep.erase(k); continue
		var t := Time.get_ticks_msec()
		if pad:
			# хрестовина: герой одразу йде на сусідню клітинку в цьому напрямку (без кнопки дії)
			if not busy and (not _rep.has(k) or t >= _rep[k]):
				_rep[k] = t + (60 if _dpad_step(k) else 450)
		elif not _rep.has(k) or t >= _rep[k]:
			_rep[k] = t + (260 if not _rep.has(k) else 120)
			_move_cursor(k)
var _rep := {}

func _dir_nbr(from: Vector2i, k: String) -> Vector2i:
	# напрямок — відносно камери: «вгору» на хрестовині = вглиб екрана, хоч як повернута камера
	var y := deg_to_rad(yaw)
	var fwd := Vector3(-sin(y), 0, -cos(y)); var rgt := Vector3(cos(y), 0, -sin(y))
	var want: Vector3 = {"u": fwd, "d": -fwd, "l": -rgt, "r": rgt}[k]
	var best := from; var bd := -2.0
	for i in 6:
		var n := nbr(from, i)
		if n.x < 0 or n.y < 0 or n.x >= MW or n.y >= MH: continue
		var off := hex_pos(n) - hex_pos(from); off.y = 0
		var dt := off.normalized().dot(want)
		if dt > bd: bd = dt; best = n
	return best

func _move_cursor(k: String) -> void:
	cursor_on = true
	cursor = _dir_nbr(cursor, k)
	_preview(cursor)
	refresh()

func _dpad_step(k: String) -> bool:
	if busy or panel.visible or castle_open() or hero_open() or overview_open() or panels_open() or popup_open() or shop_open() or photo: return false
	var n := _dir_nbr(hero_pos, k)
	if n == hero_pos: return false
	cursor_on = true; cursor = n
	if find_path(hero_pos, n).size() != 1:
		_preview(cursor); refresh(); _hint("Туди не пройти."); return false
	go_to(n)
	return true

# ---------- пошук шляху героя ----------
func find_path(a: Vector2i, b: Vector2i) -> Array:
	if a == b:
		return []
	var goal_obj: bool = objs.has(b) and not G.done.has(objs[b].get("key", "~")) and objs[b].kind in ["foe", "castle", "portal", "bld", "fort", "harbor", "dungeon", "secret", "caravan", "gnome", "wisp", "mage", "sphinx", "site", "stele", "rgate", "umarket", "runeforge", "artshop"]
	var open := {a: 0}; var came := {}; var gs := {a: 0}
	var found := false
	while open.size() > 0:
		var cur: Vector2i = open.keys()[0]
		for k in open.keys():
			if open[k] < open[cur]: cur = k
		if cur == b:
			found = true; break
		open.erase(cur)
		for i in 6:
			var n := nbr(cur, i)
			if n != b and not passable(n):
				continue
			if n == b and not passable(n) and not goal_obj:
				continue
			if n != b and objs.has(n) and objs[n].kind == "foe" and not G.done.has(objs[n].key):
				continue
			var cost: int = gs[cur] + (1 if road.has(n) else 2)
			if cost < gs.get(n, 1e9):
				gs[n] = cost; came[n] = cur; open[n] = cost + cube_dist(n, b) * 1.0
	if not found:
		return []
	var out := []; var c := b
	while c != a:
		out.push_front(c); c = came[c]
	return out

# усі клітинки, куди герой може дійти пішки (вороги не враховуються — їх можна перемогти)
func _all_reachable(st: Vector2i) -> bool:
	var reach := reach_from(st)
	for v in objs:
		var o: Dictionary = objs[v]
		if o.get("sea", false): continue
		var ok := reach.has(v)
		if o.kind in ["bld", "castle", "portal", "foe", "fort", "harbor", "dungeon", "secret", "caravan", "gnome", "wisp", "mage", "sphinx", "site", "stele", "rgate", "umarket", "runeforge", "artshop"]:
			for i in 6: if reach.has(nbr(v, i)): ok = true
		if not ok: return false
	return true

func reach_from(st: Vector2i) -> Dictionary:
	var seen := {st: true}; var q := [st]
	while q.size() > 0:
		var c: Vector2i = q.pop_back()
		for i in 6:
			var n := nbr(c, i)
			if seen.has(n) or not passable(n): continue
			if objs.has(n) and objs[n].kind in ["bld", "castle", "portal", "fort", "harbor", "dungeon", "secret", "caravan", "gnome", "wisp", "mage", "sphinx", "site", "stele", "rgate", "umarket", "runeforge", "artshop"]: continue
			seen[n] = true; q.append(n)
	return seen

func _preview(v: Vector2i) -> void:
	path_preview = find_path(hero_pos, v) if inside(v) and not busy else []

var _undo_pos := Vector2i(-1, -1)
var _undo_gold := -1
func undo_step() -> void:
	if busy or _undo_pos.x < 0: _hint("Скасовувати нічого: хід уже завершено боєм чи знахідкою."); return
	if G.gold != _undo_gold or G.done.size() != _undo_done:
		_undo_pos = Vector2i(-1, -1); _hint("Цей хід уже не скасувати: щось знайдено чи змінено."); return
	hero_pos = _undo_pos; G.hero = hero_pos; G.pos[G.land] = [hero_pos.x, hero_pos.y]; hero.position = hex_pos(hero_pos)
	_undo_pos = Vector2i(-1, -1); _hint("Хід скасовано: герой повернувся назад."); refresh()
var _undo_done := 0

func go_to(v: Vector2i) -> void:
	if busy or panel.visible or castle_open() or hero_open() or overview_open() or panels_open() or popup_open() or shop_open():
		return
	_undo_pos = hero_pos; _undo_gold = G.gold; _undo_done = G.done.size()
	var pth := find_path(hero_pos, v)
	if pth.is_empty():
		_hint("Туди не пройти.")
		return
	busy = true
	path_preview = []
	var m: Node3D = hero_models[0]
	bview.play(m, "Running_A", true)
	for step in pth:
		var o = objs.get(step)
		var blocking: bool = o != null and not G.done.has(o.get("key", "~")) and o.kind in ["foe", "castle", "portal", "bld", "fort", "harbor", "dungeon", "secret", "caravan", "gnome", "wisp", "mage", "sphinx", "site", "stele", "rgate", "umarket", "runeforge", "artshop"]
		var dir := hex_pos(step) - hero.position
		m.rotation.y = atan2(dir.x, dir.z)
		if blocking:
			break
		var tw := create_tween()
		var wsp := 0.5 if bool(Snd.cfg.get("fastwalk", false)) else 1.0
		if G.event_on("blizzard"): wsp *= 1.6
		wsp *= 1.0 - 0.12 * G.horse
		if ter.get(step, "") == "r" and not cross.has(step):
			if not frozen(): wsp *= 2.2
			_tip("ford", "Річку можна перейти вбрід будь-де — повільніше, ніж мостом. Узимку по кризі — швидко. У повінь броди закриті.")
		# пірати на воді
		if false and ter.get(step, "") in ["w", "r"] and not cross.has(step) and randf() < 0.015 and not busy_pirates:   # раптові напади піратів вимкнено (без засідок)
			busy_pirates = true; _pirates.call_deferred()
		G.fatigue_add(0.12); G.stats.steps = int(G.stats.get("steps", 0)) + 1
		# звір набирається досвіду й у мандрах: кожні 150 кроків
		if not G.pet.is_empty() and int(G.stats.steps) % 150 == 0:
			var pm := G.pet_win(); _hint("%s набрався досвіду в мандрах.%s" % [G.pet_name(), pm])
		if G.wagon.size() > 0 and randf() < 0.004:
			var wi := randi() % G.wagon.size(); var lost := maxi(1, int(int(G.wagon[wi][1]) * 0.15))
			G.wagon[wi][1] = int(G.wagon[wi][1]) - lost
			_hint("Розбійники напали на обоз: «%s» −%d." % [Db.U[G.wagon[wi][0]].n, lost])
			if int(G.wagon[wi][1]) <= 0: G.wagon.remove_at(wi)
		if ter.get(step, "") in ["w", "r"] and not cross.has(step): wsp *= 0.8
		tw.tween_property(hero, "position", hex_pos(step), (0.26 if road.has(step) else 0.36) * wsp)
		_boat(ter.get(step, "") in ["w", "r"] and not cross.has(step))
		Snd.sfx("step", 0.35, 0.15)
		await tw.finished
		hero_pos = step
		reveal(step, 4)
		G.hero = hero_pos; G.pos[G.land] = [step.x, step.y]
		if o != null and not G.done.has(o.get("key", "~")):
			if o.kind == "chest":
				Snd.sfx("lock"); Snd.sfx("coin"); Snd.say("chest")
				if randf() < 0.12:
					var lr := RandomNumberGenerator.new(); lr.randomize(); var ln := G.lore_find(lr)
					if ln != "":
						_hint("У скрині знайдено старий сувій: «%s» — записано до Книги легенд (Журнал)." % ln)
						for lo in G.LORE: if lo[0] == ln: Snd.speak(str(lo[1]))
				if o.get("sea", false):
					var srng := RandomNumberGenerator.new(); srng.randomize()
					var sid := G.roll_item(int(R.get("t", 0)) + 2, srng); G.give_item(sid); item_popup(sid, "Затонулий скарб")
				_tip("chest", "Скрині дають золото, а часом і речі. Через 30 хвилин часу гри на цьому місці з'явиться нова скриня.")
				var cg := int(int(o.gold) * (1.0 + G.bonus().gold))
				G.gold += cg; G.clear(o.key); _remove_obj(step)
				var msg2 := "Скриня: +%d золота." % cg
				if o.has("item"):
					G.give_item(o.item); msg2 += " Знайдено: %s!" % G.item(o.item).n
					item_popup(o.item, "Знахідка в скрині")
				_quest_note(G.quest_progress("chest", G.land))
				_hint(msg2)
			elif o.kind == "res":
				var rn := int(o.get("n", 2)); G.res_add(o.r, rn); G.clear(o.key); _remove_obj(step)
				Snd.sfx("metal" if o.r == "ore" else "gem")
				_hint("Зібрано: %s ×%d (усього %d). З ресурсів у кузні можна зробити речі й зілля." % [G.RES_N[o.r], rn, int(G.res[o.r])])
				_tip("res", "Руда, трави й шкури — це ресурси для ремесла. Шкури дають переможені звірі. Відкрийте кузню в поселенні, щоб викувати зброю чи зварити зілля.")
			elif o.kind == "art":
				Snd.sfx("gem"); Snd.say("artifact")
				G.give_item(o.item); G.clear(o.key); _remove_obj(step)
				item_popup(o.item, "Легендарний артефакт!")
				_hint("Легендарний артефакт: %s! Відкрийте вікно героя (I), щоб вдягнути." % G.item(o.item).n)
				G.diary_add("Знайшов легендарний артефакт «%s»." % G.item(o.item).n)
			elif o.kind == "flag":
				Snd.sfx("buff")
				G.lead += int(o.lead); G.clear(o.key); _remove_obj(step)
				_hint("Знак лідерства: +%d до лідерства." % int(o.lead))
				_quest_note(G.quest_progress("flag", G.land))
			elif o.kind == "qpoint":
				G.clear(o.key); _remove_obj(step); Snd.sfx("coin")
				_hint("Караван дістався місця призначення! Поверніться до того, хто дав завдання.")
				_quest_note(G.quest_progress("escort", G.land, o.key))
			elif o.kind == "qchest":
				Snd.sfx("lock")
				G.clear(o.key); _remove_obj(step)
				_hint("Ви знайшли загублену скриню! Поверніться до того, хто дав завдання.")
				_quest_note(G.quest_progress("treasure", G.land, o.key))
		refresh()
	bview.play(m, "Idle", true)
	busy = false
	G.save()
	var last: Vector2i = pth[pth.size() - 1]
	var o2 = objs.get(last)
	if o2 != null and last != hero_pos and cube_dist(last, hero_pos) == 1 and not G.done.has(o2.get("key", "~")):
		_interact(last)
	refresh()

func _remove_obj(v: Vector2i) -> void:
	if obj_nodes.has(v):
		var n: Node3D = obj_nodes[v]
		var tw := n.create_tween(); tw.tween_property(n, "scale", Vector3(0.01, 0.01, 0.01), 0.35); tw.tween_callback(n.queue_free)
		obj_nodes.erase(v)

# ---------- взаємодія ----------
func _interact(v: Vector2i) -> void:
	if objs.has(v) and objs[v].kind == "fort": fort_interact(v); return
	if objs.has(v) and objs[v].kind == "harbor": harbor_interact(); return
	if objs.has(v) and objs[v].kind == "dungeon": dungeon_interact(v); return
	if objs.has(v) and objs[v].kind == "secret": secret_interact(v); return
	if objs.has(v) and objs[v].kind == "caravan": caravan_interact(v); return
	if objs.has(v) and objs[v].kind == "gnome": gnome_interact(v); return
	if objs.has(v) and objs[v].kind == "mage": mage_interact(v); return
	if objs.has(v) and objs[v].kind == "sphinx": sphinx_interact(v); return
	if objs.has(v) and objs[v].kind == "site": site_interact(v); return
	if objs.has(v) and objs[v].kind == "wisp": wisp_interact(v); return
	if objs.has(v) and objs[v].kind == "stele": rogue_ui.emit("stele"); return
	if objs.has(v) and objs[v].kind == "rgate": rogue_ui.emit("gate"); return
	if objs.has(v) and objs[v].kind == "umarket": rogue_ui.emit("market"); return
	if objs.has(v) and objs[v].kind in ["runeforge", "artshop"]: rogue_ui.emit(objs[v].kind); return
	var o: Dictionary = objs[v]
	match o.kind:
		"foe":
			var G_: Dictionary = foe_group(o)
			var lst := []
			for s in G_.st:
				lst.append("%s ×%d" % [Db.U[s[0]].n, int(s[1])])
			_tip("foe", "Перед боєм порівняйте сили: оцінка «сильний» означає, що краще спершу найняти військо в замку чи прокачати героя. Деякі вороги ходять картою і можуть наздогнати вас.")
			Snd.sfx("draw", 0.6)
			var ratio := _power(G_.st) / maxf(1.0, _power(G.army))
			var est := "[color=#8fe08a]слабкий[/color]" if ratio < 0.6 else ("[color=#f2c94c]рівний[/color]" if ratio < 1.3 else "[color=#ff8a7a]сильний[/color]")
			_show_panel("[b][color=#e8c77a]%s[/color][/b]%s\n%s\nСуперник для вас: %s.\nНагорода: %d золота, %d досвіду." % [G_.n, " — сторожа порталу" if o.get("guard", false) else "", ", ".join(lst), est, int(G_.gold), int(G_.exp)],
				([["Атакувати (A)", func(): _hide_panel(); start_battle.emit(o.key, G_.st, "%s — %s" % [R.name, G_.n])]]
				 + ([["Швидкий бій (X)", func(): _hide_panel(); quick_battle(o, G_, ratio)]] if ratio < 0.35 and not o.get("boss", false) and not o.get("rival", false) else [])
				 + [["Відійти (B)", _hide_panel]]))
		"castle":
			open_castle()
		"portal":
			var to: int = o.to
			var T: Dictionary = Db.REGS[to]
			var guard_alive := false
			for gv in objs:
				if objs[gv].get("portal", Vector2i(-99, -99)) == v and not G.done.has(objs[gv].key): guard_alive = true
			var info := "[b][color=#e8c77a]Портал: %s[/color][/b]\n%s · %s\nСила ворогів: ×%.1f%s" % [T.name, BIOME_N.get(T.get("bn", ""), ""), T.castle, float(T.lvl),
				"\n[color=#8fe08a]Ви вже бували там.[/color]" if G.visited.has(to) else ""]
			if guard_alive:
				_show_panel(info + "\n[color=#ff8a7a]Портал охороняє загін — спершу переможіть його.[/color]", [["Гаразд (A)", _hide_panel]])
			else:
				_show_panel(info, [["Перейти (A)", func():
					_hide_panel(); G.from_land = G.land; G.land = to; Snd.sfx("magic"); Snd.say("portal")
					if G.skr("tax") > 0: G.gold += 40 * G.skr("tax") * (int(Db.REGS[to].get("t", 0)) + 1)
					G.save(); travel.emit(to)], ["Залишитись (B)", _hide_panel]])
		"bld":
			bld_interact(v)

# ---------- будівлі поселення: ролі й дії ----------
const ROLE_N := {"quest": "Житло", "tavern": "Таверна", "artshop": "Крамниця артефактів", "unitshop": "Найманці", "bless": "Храм", "income": "Господарство",
	"well": "Колодязь", "smith": "Кузня", "tower": "Вежа"}

func bld_role(f: String) -> String:
	var l := f.to_lower()
	if l.find("tavern") >= 0: return "tavern"
	if l.find("market") >= 0: return "artshop"
	if l.find("barracks") >= 0 or l.find("archery") >= 0: return "unitshop"
	if l.find("church") >= 0 or l.find("temple") >= 0: return "bless"
	if l.find("well") >= 0: return "well"
	if l.find("blacksmith") >= 0: return "smith"
	if l.find("tower") >= 0: return "tower"
	if l.find("mill") >= 0 or l.find("mine") >= 0 or l.find("farm") >= 0 or l.find("storage") >= 0: return "income"
	return "quest"

func _bkey(v: Vector2i) -> String:
	return "%d:%d,%d" % [G.land, v.x, v.y]

func _bld_name(o: Dictionary) -> String:
	var f: String = String(o.file).to_lower()
	var named := {"windmill": "Вітряк", "watermill": "Водяний млин", "lumbermill": "Лісопилка", "mine": "Шахта", "farm": "Ферма", "storage": "Комора",
		"archery": "Стрільбище", "barracks": "Казарма", "home": "Будинок", "houses": "Будинок"}
	for k in named:
		if f.find(k) >= 0 and o.role in ["income", "unitshop", "quest"]: return named[k]
	return ROLE_N.get(o.role, "Будівля")

func _tval() -> int:
	return int(R.get("t", 0)) + 1

func fort_interact(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	if G.forts.has(str(G.land)):
		_show_panel("[b][color=#e8c77a]Ваша фортеця[/color][/b]\nГарнізон тримає оборону. Фортеця щодесять хвилин приносить [b]%d[/b] золота." % fort_income(), [["Гаразд (A)", _hide_panel]], "castle")
		return
	var pw := _power(G.scale_st(o.st)) / maxf(1.0, _power(G.army))
	var est: String = "[color=#8fe08a]слабкий[/color]" if pw < 0.7 else ("[color=#ffd86a]рівний[/color]" if pw < 1.3 else "[color=#ff8a7a]сильний[/color]")
	_show_panel("[b][color=#ff8a6a]Ворожа фортеця[/color][/b]\nЗа стінами — гарнізон (%s), брама й дві вежі з лучниками. Літаючі загони перелітають стіни, решта мусить зламати браму.\nНагорода: [b]%d[/b] золота, артефакт і щодесятихвилинний прибуток." % [est, int(o.gold)],
		[["Штурмувати! (A)", func(): _hide_panel(); start_battle.emit(o.key, o.st, "%s — облога фортеці" % R.name)], ["Пізніше (B)", _hide_panel]], "siege-tower")

func _slot_n(sl: String) -> String:
	for x in Db.ITEMS.slots:
		if x[0] == sl: return x[1]
	return sl

func fort_income() -> int:
	return 250 * (int(R.get("t", 0)) + 1)

func harbor_interact() -> void:
	if G.ship:
		var vk := "%d:voyage" % G.land
		var vleft := G.time_left(vk, 40 * 60) if G.done.has(vk) else 0
		_show_panel("[b][color=#e8c77a]Пристань[/color][/b]\nВаш корабель чекає. Клацайте по воді, щоб плисти до островів і затонулих скарбів.\nАбо вирушайте в [b]морський похід[/b] до далеких островів: скарби, піратські форти й незнайомі береги." + ("\n[color=#9c917c]Новий похід — через %s часу гри.[/color]" % G.clock_str(vleft) if vleft > 0 else ""),
			([["Морський похід (A)", func(): _hide_panel(); _voy_start()]] if vleft <= 0 else []) + [["Пізніше (B)", _hide_panel]], "sailboat")
		return
	var price := 2500
	_show_panel("[b][color=#e8c77a]Пристань[/color][/b]\nКорабельник продає корабель: з ним герой плаває озерами й річками всіма землями і може дістати затонулі скарби.\nЦіна: [b]%d[/b] золота." % price,
		[["Купити корабель · %d" % price, func():
			if G.gold < price: _hint("Не вистачає золота."); _hide_panel(); return
			G.gold -= price; G.ship = true; G.save(); _hide_panel(); refresh(); Snd.sfx("coin"); _hint("Корабель ваш! Тепер можна плисти водою.")], ["Пізніше (B)", _hide_panel]], "sailboat")

func bld_interact(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	var nm := _bld_name(o)
	var head := "[b][color=#e8c77a]%s[/color][/b]\n" % nm
	# спершу — доставка листа сюди
	for q in G.active_quests():
		if q.type == "letter" and q.state == "active" and int(q.land) == G.land and Vector2i(int(q.target[0]), int(q.target[1])) == v:
			q.state = "ready"; q.prog = 1
			_claim(q, head + "Ви передали лист. Адресат щиро дякує і передає нагороду від себе.\n")
			return
	if G.captured.has(_bkey(v)):
		_show_panel(head + "[color=#ff8a7a]Будівлю захопив суперник![/color] Переможіть темного лицаря на цій землі, щоб звільнити поселення.", [["Гаразд (A)", _hide_panel]])
		return
	_tip("village", "Будівлі села мають різні дії: житла й таверни дають завдання, крамниці продають рідкісні речі й загони, храм благословляє, вежа продає сувої заклинань.")
	match o.role:
		"quest": _quest_dialog(v, head)
		"tavern":
			_show_panel(head + "У таверні гамірно: тут шукають роботу мандрівні герої, а господар знає, кому потрібна допомога.", [["Завдання (A)", func(): _hide_panel(); _quest_dialog(v, head)], ["Супутники", func(): _hide_panel(); open_comps()], ["Пізніше (B)", _hide_panel]], "beard")
		"artshop":
			_show_panel(head + "Крамар пропонує рідкісні артефакти, а також сувої заклинань.", [["Артефакти (A)", func(): _hide_panel(); open_shop("arts")], ["Торгівля", func(): _hide_panel(); open_trade()], ["Сувої заклинань", func(): _hide_panel(); open_scrolls()], ["Пізніше (B)", _hide_panel]])
		"unitshop": open_shop("units")
		"bless":
			var cost := 80 * _tval()
			if G.blessing > 0:
				_show_panel(head + "Благословення вже на вас: у наступному бою всі війська матимуть +2 до атаки й захисту.", [["Гаразд (A)", _hide_panel], ["Шлюб і родина", func(): _hide_panel(); open_family()]])
			else:
				_show_panel(head + "Жерці можуть благословити ваше військо: [b]+2 до атаки й захисту всіх загонів[/b] у наступному бою.\nПожертва: [b]%d[/b] золота." % cost,
					[["Благословити · %d" % cost, func():
						if G.gold < cost: _hint("Не вистачає золота."); _hide_panel(); return
						G.gold -= cost; G.blessing = 1; G.save(); _hide_panel(); refresh(); _hint("Військо благословенне на наступний бій.")], ["Шлюб і родина", func(): _hide_panel(); open_family()], ["Пізніше (B)", _hide_panel]])
		"income":
			var k := _bkey(v); var cd := 600.0
			var left := cd - (G.play_t - float(G.bld_t.get(k, -9999.0)))
			var gold := int(60 * _tval() * (1.0 + 0.25 * int(G.towns.get(str(G.land), 0))))
			if left <= 0:
				G.bld_t[k] = G.play_t; G.gold += gold; G.save(); refresh()
				_show_panel(head + "Господарі віддають вашу частку: [b]+%d золота[/b].\nНаступний раз — через 10 хвилин часу гри." % gold, [["Гаразд (A)", _hide_panel]])
			else:
				_show_panel(head + "Частку вже зібрано. Наступний дохід ([b]%d[/b] золота) — через %s часу гри." % [gold, G.clock_str(left)], [["Гаразд (A)", _hide_panel]])
		"well":
			var k2 := _bkey(v); var left2 := 900.0 - (G.play_t - float(G.bld_t.get(k2, -9999.0)))
			if left2 <= 0:
				G.bld_t[k2] = G.play_t; G.well_mana = 10; G.save()
				_show_panel(head + "Чиста вода сповнює героя силою: [b]+10 мани[/b] на початку наступного бою.", [["Гаразд (A)", _hide_panel]])
			else:
				_show_panel(head + "Вода ще не набралась сили. Знову можна буде напитись через %s часу гри." % G.clock_str(left2), [["Гаразд (A)", _hide_panel]])
		"smith":
			var junk := []; var sum := 0
			for id in G.bag:
				if int(G.item(id).tier) == 1: junk.append(id); sum += G.price_of(id)
			_show_panel(head + "Коваль купує непотрібні речі і може покращити ваше спорядження.\nЗвичайних речей у сумці: [b]%d[/b] — разом [b]%d[/b] золота." % [junk.size(), sum],
				[["Продати звичайні · %d" % sum, func():
					for id in junk: G.bag.erase(id)
					G.gold += sum; G.save(); _hide_panel(); refresh(); _hint("Продано речей: %d, +%d золота." % [junk.size(), sum])],
				 ["Покращити", func(): _hide_panel(); open_hero()], ["Переплавити 3→1", func(): _hide_panel(); open_forge()], ["Пізніше (B)", _hide_panel]], "anvil-impact")
		"tower":
			_show_panel(head + "З вежі видно всю землю: ворогів, скарби й портали. Маг-відлюдник продає сувої заклинань.", [["Подивитись (A)", func(): _hide_panel(); reveal_all(); open_overview()], ["Сувої заклинань", func(): _hide_panel(); open_scrolls()], ["Пізніше (B)", _hide_panel]])

# ---------- квести ----------
const QTYPES := ["hunt", "treasure", "letter", "kills", "chests", "flags", "guard"]

func _quest_dialog(v: Vector2i, head: String) -> void:
	var q := G.quest_for_giver(G.land, v)
	if not q.is_empty():
		if q.state == "ready":
			_claim(q, head + "«Ви впорались! Ось обіцяна нагорода.»\n"); return
		_show_panel(head + "[b]%s[/b]\n%s\nПрогрес: %d / %d\n%s" % [q.title, q.desc, int(q.prog), int(q.need), _reward_txt(q.reward)],
			[["Гаразд (A)", _hide_panel], ["Відмовитись", func(): _abandon(q); _hide_panel()]])
		return
	var k := "q:" + _bkey(v)
	var left := 300.0 - (G.play_t - float(G.bld_t.get(k, -9999.0)))
	if G.mode == "rogue": left = 0.0   # у рогалику нове завдання — одразу
	if left > 0:
		_show_panel(head + "«Дякуємо за допомогу! Зайдіть пізніше, можливо, знову знадобитеся.»\nНове завдання — через %s часу гри." % G.clock_str(left), [["Гаразд (A)", _hide_panel]])
		return
	var nq := _make_quest(v)
	if nq.is_empty():
		_show_panel(head + "«Поки що все спокійно, допомога не потрібна.»", [["Гаразд (A)", _hide_panel]]); return
	var greet: Array = G.QUEST_SAY.slice(0, 4).map(func(x): return "«%s»" % x)
	_show_panel(head + "%s\n[b]%s[/b]\n%s\n%s" % [greet[absi(hash(nq.id)) % greet.size()], nq.title, nq.desc, _reward_txt(nq.reward)],
		[["Допомогти (A)", func(): G.karma += 1; _accept(nq); _hide_panel(); Snd.say("quest")],
		 ["Вимагати більше (+40% золота)", func():
			nq.reward.gold = int(int(nq.reward.gold) * 1.4); G.karma -= 1; _accept(nq); _hide_panel()
			_hint("Мешканець неохоче погоджується на вашу ціну.")],
		 ["Пізніше (B)", _hide_panel]], ["beard", "hood", "queen-crown", "crowned-heart"][absi(hash(nq.id)) % 4])

func _reward_txt(r: Dictionary) -> String:
	var parts := ["[color=#ffd86a]%d золота[/color]" % int(r.gold), "[color=#c8a0ff]%d досвіду[/color]" % int(r.exp)]
	if r.has("item"): parts.append("артефакт [color=#e8c77a]«%s»[/color]" % G.item(r.item).n)
	if r.has("lead"): parts.append("[color=#8fe08a]+%d лідерства[/color]" % int(r.lead))
	return "Нагорода: " + ", ".join(parts)

## завдання кампанії-рогалика: без караванів; таверна — для забігу, житло — на карті замку
const RG_QUESTS := ["hunt", "treasure", "letter", "rg_win", "rg_elite", "rg_floor", "rg_boss"]
func _rg_quest_types(giver: Vector2i) -> Array:
	if str(objs[giver].get("role", "")) != "tavern": return ["hunt", "treasure", "letter"]
	var out := ["rg_win", "rg_elite", "rg_floor"]
	if int(G.rg.get("best", 0)) >= 8: out.append("rg_boss")
	return out

func _make_quest(giver: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = hash("%d|%d|%d" % [G.land, giver.x * 100 + giver.y, G.qn])
	var t := _tval()
	if G.mode == "rogue": t = clampi(1 + G.lvl / 3, 1, 8)   # нагорода росте з рівнем героя
	var reward := {"gold": 120 * t + 10 * rng.randi_range(0, 10), "exp": 70 * t + 5 * rng.randi_range(0, 10)}
	if rng.randf() < 0.5: reward.item = G.roll_item(t, rng)
	else: reward.lead = 10 + 5 * t
	var free_c := []
	var rch := reach_from(nbr(castle, 0))
	for v2 in ter.keys():
		if rch.has(v2) and passable(v2) and not objs.has(v2) and not road.has(v2) and cube_dist(v2, castle) > 5 and v2 != hero_pos: free_c.append(v2)
	var guards_alive := []
	for v3 in objs:
		if objs[v3].get("guard", false) and not G.done.has(objs[v3].key): guards_alive.append(v3)
	var blds := []
	for v4 in objs:
		if objs[v4].kind == "bld" and v4 != giver: blds.append(v4)
	var types := ["hunt", "treasure", "letter", "kills", "chests", "flags", "escort", "defend", "cross"]
	if guards_alive.size() > 0: types.append("guard")
	if G.mode == "rogue": types = _rg_quest_types(giver)
	var ty: String = types[rng.randi() % types.size()]
	var id := "Q%d" % G.qn
	var q := {"id": id, "land": G.land, "giver": [giver.x, giver.y], "type": ty, "need": 1, "prog": 0, "reward": reward, "state": "active"}
	var gk: Array = R.groups.keys()
	match ty:
		"rg_win":
			q.need = 3; q.title = "Випробування Брами"; q.desc = "Виграйте 3 бої в забігах через Браму."
		"rg_elite":
			q.title = "Полювання на еліту"; q.desc = "Переможіть у елітному бою в забігу через Браму."; reward.gold = int(reward.gold * 1.4)
		"rg_floor":
			q.need = clampi(int(G.rg.get("best", 0)) + 2, 4, 11); q.title = "Углиб Брами"; q.desc = "Пройдіть %d поверхів за один забіг." % q.need; reward.gold = int(reward.gold * 1.3)
		"rg_boss":
			q.title = "Голова боса"; q.desc = "Переможіть боса на останньому поверсі забігу."; reward.gold = int(reward.gold * 2.5); reward.exp = int(reward.exp * 2)
		"hunt":
			if free_c.is_empty(): return {}
			var g: Dictionary = R.groups[gk[rng.randi() % maxi(1, gk.size() - 1)]]
			var st := []
			var hk := 1.3
			if G.mode == "rogue": hk = maxf(1.0, 0.6 * _power(G.army) / maxf(1.0, _power(g.st)))   # під силу вашої армії
			for a in g.st: st.append([a[0], int(ceil(int(a[1]) * hk))])
			var cell: Vector2i = free_c[rng.randi() % free_c.size()]
			var names := ["Розбійницька зграя", "Мародери", "Нічні грабіжники", "Звірі-людожери", "Дезертири", "Банда з лісу"]
			var nm: String = names[rng.randi() % names.size()]
			q.title = "Полювання: %s" % nm; q.desc = "На землі розбійничає загін «%s». Знайдіть і розбийте його (позначено ★ на карті)." % nm
			q.target = "q:%s" % id; q.spawn = {"key": q.target, "st": st, "cell": [cell.x, cell.y], "resp": 0, "name": nm}
		"treasure":
			if free_c.is_empty(): return {}
			var cell2: Vector2i = free_c[rng.randi() % free_c.size()]
			q.title = "Загублена скриня"; q.desc = "Мешканець загубив родинну скриню десь на цій землі. Знайдіть її (світиться блакитним) і поверніться."
			q.target = "qc:%s" % id; q.cell = [cell2.x, cell2.y]
		"letter":
			if blds.is_empty(): return {}
			var tv: Vector2i = blds[rng.randi() % blds.size()]
			q.title = "Лист"; q.desc = "Віднесіть лист до будівлі «%s» (позначено ✉)." % _bld_name(objs[tv]); q.target = [tv.x, tv.y]
		"kills":
			q.need = 2 + rng.randi() % 2; q.title = "Очистити шляхи"; q.desc = "Переможіть %d ворожі загони на цій землі." % q.need
		"chests":
			q.need = 2; q.title = "Скарбошукач"; q.desc = "Відкрийте 2 скрині на цій землі (нові скрині з'являються з часом)."
		"flags":
			q.need = 1; q.title = "Знак доблесті"; q.desc = "Підберіть знак лідерства на цій землі (нові з'являються з часом)."
		"guard":
			q.title = "Відкрити шлях"; q.desc = "Переможіть сторожу порталу, щоб відкрити дорогу в інші землі."; reward.gold = int(reward.gold * 1.5)
		"escort":
			var farc := free_c.filter(func(v5): return cube_dist(v5, castle) > 9)
			if farc.is_empty(): return {}
			var ec: Vector2i = farc[rng.randi() % farc.size()]
			q.title = "Супровід каравану"; q.desc = "Проведіть торговий караван до місця призначення (позначено жовтим стовпом) і поверніться."
			q.target = "qp:%s" % id; q.cell = [ec.x, ec.y]; reward.gold = int(reward.gold * 1.2)
		"defend":
			if free_c.is_empty(): return {}
			var near := free_c.filter(func(v6): return cube_dist(v6, castle) <= 8)
			if near.is_empty(): near = free_c
			var dc: Vector2i = near[rng.randi() % near.size()]
			var gd: Dictionary = R.groups[gk[gk.size() - 1]]
			var dst := []
			for a in gd.st: dst.append([a[0], int(ceil(int(a[1]) * 1.1))])
			q.title = "Оборона села"; q.desc = "Нападники вже йдуть на село! Зупиніть їх, поки вони не дісталися будинків (вони рухаються до вас)."
			q.target = "q:%s" % id; q.spawn = {"key": q.target, "st": dst, "cell": [dc.x, dc.y], "resp": 0, "name": "Нападники", "aggro": true}
			reward.gold = int(reward.gold * 1.4); reward.exp = int(reward.exp * 1.4)
		"cross":
			var lands := portal_to.values()
			if lands.is_empty(): return {}
			var tl: int = lands[rng.randi() % lands.size()]
			var TR: Dictionary = Db.REGS[tl]
			var tg: Array = TR.groups.keys()
			var cst := []
			for a in TR.groups[tg[rng.randi() % maxi(1, tg.size() - 1)]].st: cst.append([a[0], int(ceil(int(a[1]) * 1.2))])
			q.title = "Справа в землі «%s»" % TR.name; q.desc = "Ватажок розбійників переховується на сусідній землі «%s». Знайдіть його там (★) і поверніться сюди за нагородою." % TR.name
			q.target = "q:%s" % id; q.tland = tl; q.spawn = {"key": q.target, "st": cst, "resp": 0, "name": "Ватажок розбійників"}
			reward.gold = int(reward.gold * 1.6); reward.exp = int(reward.exp * 1.6)
	# ланцюжок: наступні частини від того самого мешканця щедріші
	var ch := int(G.bld_t.get("qch:" + _bkey(giver), 0))
	if ch > 0:
		q.title = "%s (частина %d)" % [q.title, ch + 1]
		reward.gold = int(reward.gold * (1.0 + 0.5 * ch)); reward.exp = int(reward.exp * (1.0 + 0.5 * ch))
	return q

func _accept(q: Dictionary) -> void:
	G.qn += 1
	G.quests[q.id] = q
	if q.type == "cross":
		G.add_quest_spawn(int(q.tland), q.spawn)
	elif q.type == "escort":
		var ec := Vector2i(int(q.cell[0]), int(q.cell[1]))
		objs[ec] = {"kind": "qpoint", "key": q.target}
		_spawn_obj(ec)
	if q.type in ["hunt", "defend"]:
		G.add_quest_spawn(G.land, q.spawn)
		var c := Vector2i(int(q.spawn.cell[0]), int(q.spawn.cell[1]))
		if objs.has(c) or not passable(c):
			for v2 in ter.keys():
				if passable(v2) and not objs.has(v2) and cube_dist(v2, castle) > 5: c = v2; break
		objs[c] = {"kind": "foe", "quest": true, "key": q.target, "resp": 0, "qname": q.spawn.name, "st": q.spawn.st, "aggro": q.spawn.get("aggro", false), "home": c, "waves": 2 if q.type == "defend" else 1}
		_spawn_obj(c)
	elif q.type == "treasure":
		_place_qchest(q)
	G.save(); _refresh_markers(); refresh()
	_hint("Нове завдання: %s." % q.title)

func _place_qchest(q: Dictionary) -> void:
	var c := Vector2i(int(q.cell[0]), int(q.cell[1]))
	if objs.has(c) and objs[c].get("key", "") != q.target:
		for v2 in ter.keys():
			if passable(v2) and not objs.has(v2) and cube_dist(v2, castle) > 5: c = v2; q.cell = [c.x, c.y]; break
	objs[c] = {"kind": "qchest", "key": q.target}
	_spawn_obj(c)

func _abandon(q: Dictionary) -> void:
	q.state = "done"
	if q.type == "hunt":
		G.set_quest_active(q.target, false)
		for v in objs:
			if objs[v].get("key", "") == q.target: _remove_obj(v)
	if q.type in ["treasure", "escort"]:
		for v in objs:
			if objs[v].get("key", "") == q.target: _remove_obj(v)
	if q.type == "cross": G.set_quest_active(q.target, false)
	if q.type == "defend":
		G.set_quest_active(q.target, false)
		for v in objs:
			if objs[v].get("key", "") == q.target: _remove_obj(v)
	G.save(); _refresh_markers(); refresh()

func _claim(q: Dictionary, head: String) -> void:
	var r: Dictionary = q.reward
	G.gold += int(r.gold)
	var lv := G.add_exp(int(r.exp))
	if r.has("lead"): G.lead += int(r.lead)
	if r.has("item"): G.give_item(r.item)
	q.state = "done"
	var gkey := "%d:%d,%d" % [int(q.land), int(q.giver[0]), int(q.giver[1])]
	var chn := int(G.bld_t.get("qch:" + gkey, 0))
	if chn < 2:
		G.bld_t["qch:" + gkey] = chn + 1   # наступна частина ланцюжка — одразу
	else:
		G.bld_t["qch:" + gkey] = 0; G.bld_t["q:" + gkey] = G.play_t
	Snd.sfx("coin")
	var tl := int(G.towns.get(str(G.land), 0))
	if tl < 5: G.towns[str(G.land)] = tl + 1; _hint("Село росте завдяки вам: рівень %d (більший дохід господарств)." % (tl + 1))
	G.save(); _refresh_markers(); refresh()
	_show_panel(head + "[b]Завдання «%s» виконано![/b]\n%s%s" % [q.title, _reward_txt(r), ("\n" + lv.strip_edges()) if lv != "" else ""], [["Чудово (A)", _hide_panel]])
	if r.has("item"): item_popup(r.item, "Нагорода за завдання")

func _quest_note(done_now: Array) -> void:
	for q in done_now:
		_hint("Завдання «%s» виконано! Поверніться за нагородою (позначено «?»)." % q.title)
	if done_now.size() > 0:
		G.save(); _refresh_markers(); refresh()

# позначки над будівлями: ! — є завдання, ? — можна здати, ✉ — адресат листа
var _markers := {}
func _refresh_markers() -> void:
	for k in _markers: if is_instance_valid(_markers[k]): _markers[k].queue_free()
	_markers.clear()
	for v in objs:
		var o: Dictionary = objs[v]
		if o.kind != "bld": continue
		var sym := ""; var col := Color("#ffd84a")
		if o.role in ["quest", "tavern"]:
			var q := G.quest_for_giver(G.land, v)
			if not q.is_empty():
				if q.state == "ready": sym = "?"
				else: sym = "…"; col = Color("#bfb39a")
			elif G.mode == "rogue" or 300.0 - (G.play_t - float(G.bld_t.get("q:" + _bkey(v), -9999.0))) <= 0: sym = "!"
		for q2 in G.active_quests():
			if q2.type == "letter" and q2.state == "active" and int(q2.land) == G.land and Vector2i(int(q2.target[0]), int(q2.target[1])) == v: sym = "✉"; col = Color("#8ad0ff")
		if o.role in ["artshop", "unitshop"] and sym == "": sym = "$"; col = Color("#ffc860")
		if G.captured.has(_bkey(v)): sym = "⚑"; col = Color("#ff5a4a")
		if sym == "": continue
		var l := Label3D.new(); l.text = sym; l.font = Db.font(true); l.font_size = 96; l.pixel_size = 0.01; l.modulate = col
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.outline_size = 18; l.outline_modulate = Color(0, 0, 0, 0.9); l.no_depth_test = true
		l.position = hex_pos(v) + Vector3(0, 2.6, 0); world.add_child(l)
		var tw := l.create_tween().set_loops(); tw.tween_property(l, "position:y", 2.9, 0.8).set_trans(Tween.TRANS_SINE); tw.tween_property(l, "position:y", 2.6, 0.8).set_trans(Tween.TRANS_SINE)
		_markers[v] = l

# ---------- крамниці землі ----------
var shop_pc: Control
func shop_data() -> Dictionary:
	var sh: Dictionary = G.shops.get(G.land, {})
	if sh.is_empty() or G.play_t - float(sh.get("t", 0)) >= 1800.0:
		var rng := RandomNumberGenerator.new(); rng.randomize()
		var t := _tval()
		var arts := []
		for i in 5:
			var tier := 3 if rng.randf() < 0.35 + 0.05 * t else 2
			var pool: Array = Db.GEN[tier]
			arts.append(pool[rng.randi() % pool.size()])
		if rng.randf() < 0.25:   # іноді — легендарний
			var legs := []
			for id in Db.ITEMS.items:
				if int(Db.ITEMS.items[id].tier) == 4 and not G.found.has(id) and not Db.ITEMS.items[id].get("boss", false): legs.append(id)
			if legs.size() > 0: arts.append(legs[rng.randi() % legs.size()])
		var shop_units: Array = R.get("shop", [])
		var cand := []
		for tt in Db.U:
			var u: Dictionary = Db.U[tt]
			if int(u.get("price", 0)) <= 0 or tt in shop_units or tt == "boneshot": continue
			var pw := int(u.hp) * (int(u.dmg[0]) + int(u.dmg[1]))
			if pw >= 200 and pw <= 900 * t * t: cand.append(tt)
		cand.shuffle()
		var units := []
		for i in mini(4, cand.size()):
			var uu: Dictionary = Db.U[cand[i]]
			units.append([cand[i], maxi(2, int(G.lead_total() / maxi(1, int(uu.get("lead", 1)))) / 2 + rng.randi_range(0, 6))])
		sh = {"t": G.play_t, "arts": arts, "units": units}
		G.shops[G.land] = sh
	return sh

func open_shop(mode: String) -> void:
	if shop_pc: shop_pc.queue_free()
	shop_pc = preload("res://scripts/ShopPanel.gd").new(self, mode)
	shop_pc.closed.connect(func(): shop_pc.visible = false; refresh())
	add_child(shop_pc)

func shop_open() -> bool:
	return shop_pc != null and is_instance_valid(shop_pc) and shop_pc.visible

# ---------- список завдань праворуч ----------
var quest_lbl: RichTextLabel
func _quest_tracker() -> void:
	if quest_lbl == null: return
	var qs := G.active_quests().filter(func(q): return int(q.land) == G.land or int(q.get("tland", -1)) == G.land)
	if qs.is_empty():
		quest_lbl.text = "[color=#9c917c]Немає завдань. Будівлі з «!» мають роботу для героя.[/color]"; return
	var t := ""
	for q in qs:
		t += ("[color=#ffd84a]✔ %s — здати[/color]\n" % q.title) if q.state == "ready" else "• %s [color=#9c917c](%d/%d)[/color]\n" % [q.title, int(q.prog), int(q.need)]
	quest_lbl.text = t

# ---------- сповіщення про медаль (не заважає грі: з'являється знизу й зникає) ----------
var _medal_q: Array = []
var _medal_busy := false
func medal_toast(m: Array) -> void:
	_medal_q.append(m)
	if not _medal_busy: _medal_next()

func _medal_next() -> void:
	if _medal_q.is_empty(): _medal_busy = false; return
	_medal_busy = true
	var m: Array = _medal_q.pop_front()
	var tier := int(m[1]); var col := Color(G.TIER_C[tier])
	var pc := PanelContainer.new()
	var st := StyleBoxFlat.new(); st.bg_color = Color(0.08, 0.06, 0.04, 0.96); st.border_color = col; st.set_border_width_all(3); st.set_corner_radius_all(14)
	st.content_margin_left = 16; st.content_margin_right = 22; st.content_margin_top = 10; st.content_margin_bottom = 10; st.shadow_color = Color(col, 0.5); st.shadow_size = 14
	pc.add_theme_stylebox_override("panel", st); pc.mouse_filter = Control.MOUSE_FILTER_IGNORE; pc.z_index = 100
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 14); pc.add_child(hb)
	var ic := TextureRect.new(); ic.texture = Db.skill_icon(str(m[2]), col.darkened(0.35), col.lightened(0.55)); ic.custom_minimum_size = Vector2(64, 64)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; hb.add_child(ic)
	var rt := RichTextLabel.new(); rt.bbcode_enabled = true; rt.fit_content = true; rt.scroll_active = false; rt.custom_minimum_size = Vector2(380, 0); rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_size_override("normal_font_size", 17); rt.add_theme_font_size_override("bold_font_size", 22)
	rt.text = "[b][color=#%s]Медаль: %s[/color][/b]\n%s · +0,5%% золота, +%d лідерства · [color=#9fe08a]%s[/color]%s" % [col.lightened(0.2).to_html(false), m[0], G.TIER_N[tier].capitalize(), G.MEDAL_LEAD * tier, str(m[4]) if m.size() > 4 else "",
		("\n[color=#ffe08a]Новий титул: «%s» — оберіть у Журналі → Досягнення[/color]" % m[3]) if str(m[3]) != "" else ""]
	hb.add_child(rt)
	add_child(pc); pc.reset_size()
	var vs := get_viewport_rect().size
	pc.position = Vector2((vs.x - pc.size.x) / 2.0, vs.y + 10)   # виїжджає знизу, не закриває заголовки вікон
	Snd.rumble(0.3, 0.5 if tier >= 3 else 0.2, 0.25)
	if tier < 3: Snd.sfx("gem")
	else: Snd.jingle("victory")
	var tw := create_tween()
	tw.tween_property(pc, "position:y", vs.y - pc.size.y - 64.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(3.6)
	tw.tween_property(pc, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): pc.queue_free(); _medal_next())

# ---------- сповіщення про новий предмет ----------
var _pop_queue: Array = []
var _pop_sched := false
var pop_pc: PanelContainer

func item_popup(id: String, title: String) -> void:
	_pop_queue.append([id, title])
	if (pop_pc == null or not pop_pc.visible) and not _pop_sched:
		_pop_sched = true
		_next_popup.call_deferred()

func popup_open() -> bool:
	return pop_pc != null and pop_pc.visible

func _next_popup() -> void:
	_pop_sched = false
	if _pop_queue.is_empty():
		if pop_pc: pop_pc.visible = false
		return
	var it: Array = _pop_queue.pop_front()
	var id: String = it[0]; var title: String = it[1]
	if not G.bag.has(id):   # уже вдягнуто чи продано
		_next_popup(); return
	if pop_pc: pop_pc.queue_free()
	var r: Dictionary = Db.ITEMS.rar[int(G.item(id).tier)]
	var col := Color(r.c)
	pop_pc = PanelContainer.new(); pop_pc.position = Vector2(340, 170); pop_pc.size = Vector2(600, 0)
	var st := StyleBoxFlat.new(); st.bg_color = Color(0.08, 0.06, 0.04, 0.97); st.border_color = col; st.set_border_width_all(4); st.set_corner_radius_all(12)
	st.content_margin_left = 22; st.content_margin_right = 22; st.content_margin_top = 16; st.content_margin_bottom = 16; st.shadow_color = Color(col, 0.45); st.shadow_size = 18
	pop_pc.add_theme_stylebox_override("panel", st)
	add_child(pop_pc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); pop_pc.add_child(vb)
	var tl := Label.new(); tl.text = title; tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; tl.add_theme_font_override("font", Db.font(true))
	tl.add_theme_font_size_override("font_size", 30); tl.add_theme_color_override("font_color", col.lightened(0.3)); vb.add_child(tl)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 16); vb.add_child(hb)
	var ic := TextureRect.new(); ic.texture = Db.item_icon(id); ic.custom_minimum_size = Vector2(120, 120); ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; ic.pivot_offset = Vector2(60, 60); hb.add_child(ic)
	var tx := RichTextLabel.new(); tx.bbcode_enabled = true; tx.fit_content = true; tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tx.add_theme_font_size_override("normal_font_size", 17); tx.mouse_filter = Control.MOUSE_FILTER_IGNORE; hb.add_child(tx)
	var sl: String = G.item(id).slot
	var sname := sl
	for s3 in Db.ITEMS.slots: if s3[0] == sl: sname = s3[1]
	var cur: String = G.eq.get(sl, "")
	tx.text = "[font_size=22][b]%s[/b][/font_size]\n[color=%s]%s[/color] · %s\n%s%s" % [G.item(id).n, r.c, r.n, sname, G.ds_of(id),
		("\n[color=#9c917c]Зараз у слоті: %s — %s[/color]" % [G.item(cur).n, G.ds_of(cur)]) if cur != "" else "\n[color=#8fe08a]Слот порожній — варто вдягнути![/color]"]
	var bh := HBoxContainer.new(); bh.alignment = BoxContainer.ALIGNMENT_CENTER; bh.add_theme_constant_override("separation", 12); vb.add_child(bh)
	var eqb := Button.new(); eqb.text = "Вдягнути (A)"; eqb.custom_minimum_size = Vector2(170, 50)
	eqb.pressed.connect(func():
		var i := G.bag.find(id)
		if i >= 0:
			G.bag.remove_at(i)
			if G.eq.get(sl, "") != "": G.bag.append(G.eq[sl])
			G.eq[sl] = id
			_hint("Вдягнуто: %s." % G.item(id).n); G.save(); refresh()
		_next_popup())
	bh.add_child(eqb)
	var bagb := Button.new(); bagb.text = "У сумку (B)"; bagb.custom_minimum_size = Vector2(170, 50); bagb.pressed.connect(_next_popup); bh.add_child(bagb)
	var heb := Button.new(); heb.text = "Вікно героя"; heb.custom_minimum_size = Vector2(170, 50)
	heb.pressed.connect(func(): _pop_queue.clear(); pop_pc.visible = false; open_hero()); bh.add_child(heb)
	if _pop_queue.size() > 0:
		var more := Label.new(); more.text = "Ще предметів: %d" % _pop_queue.size(); more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; more.modulate = Color(1, 1, 1, 0.6); vb.add_child(more)
	# поява з ефектом
	pop_pc.pivot_offset = Vector2(300, 120); pop_pc.scale = Vector2(0.6, 0.6); pop_pc.modulate.a = 0.0
	var tw := pop_pc.create_tween().set_parallel()
	tw.tween_property(pop_pc, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(pop_pc, "modulate:a", 1.0, 0.25)
	var it2 := ic.create_tween().set_loops(); it2.tween_property(ic, "rotation", 0.08, 0.8).set_trans(Tween.TRANS_SINE); it2.tween_property(ic, "rotation", -0.08, 0.8).set_trans(Tween.TRANS_SINE)
	eqb.grab_focus.call_deferred()

# ---------- портрет героя (жива 3D-картинка для меню) ----------
var _port_vp: SubViewport
func hero_portrait() -> Texture2D:
	if _port_vp == null:
		_port_vp = SubViewport.new(); _port_vp.own_world_3d = true; _port_vp.transparent_bg = true; _port_vp.size = Vector2i(128, 128)
		_port_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(_port_vp)
		var w := Node3D.new(); _port_vp.add_child(w)
		var cam := Camera3D.new(); cam.fov = 26; cam.position = Vector3(0.25, 1.0, 1.9); w.add_child(cam); cam.look_at(Vector3(0, 0.78, 0))
		var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-30, 35, 0); l.light_energy = 1.3; w.add_child(l)
		var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_CLEAR_COLOR
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.5, 0.5, 0.55); env.environment = e; w.add_child(env)
		var hm: Node3D = bview._make_model(bview._model("captain")); hm.scale = Vector3.ONE * 0.62; hm.rotation.y = 0.35; w.add_child(hm)
		bview.play(hm, "Idle", true)
	return _port_vp.get_texture()

# ---------- армія і навички ----------
var army_pc: Control
var skills_pc: Control
var skills_btn: Button
func open_army() -> void:
	if army_pc == null:
		army_pc = preload("res://scripts/ArmyPanel.gd").new()
		army_pc.hero_tex = hero_portrait()
		army_pc.closed.connect(func(): army_pc.visible = false; refresh())
		army_pc.changed.connect(refresh)
		add_child(army_pc)
	else: army_pc.refresh()
	army_pc.visible = true

func open_skills() -> void:
	if skills_pc == null:
		skills_pc = preload("res://scripts/SkillsPanel.gd").new()
		skills_pc.closed.connect(func(): skills_pc.visible = false; refresh())
		skills_pc.changed.connect(refresh)
		add_child(skills_pc)
	else: skills_pc.refresh()
	skills_pc.visible = true

func panels_open() -> bool:
	# вікна рогалика (Ринок, Стела, Брама, лавка) належать Main: поки вони відкриті, карта не забирає кнопки джойстика
	var md: Variant = get_parent().get("dlg") if get_parent() != null else null
	if is_instance_valid(md) and not (md as Node).is_queued_for_deletion(): return true
	return (army_pc != null and army_pc.visible) or (skills_pc != null and skills_pc.visible) or (dlg != null and is_instance_valid(dlg))

# ---------- огляд карти ----------
var overview: Control
func open_overview() -> void:
	if overview == null:
		overview = preload("res://scripts/MapOverview.gd").new(self)
		overview.closed.connect(func(): overview.visible = false)
		overview.picked.connect(func(v: Vector2i): overview.visible = false; go_to(v))
		add_child(overview)
	overview.visible = true
	overview.queue_redraw()

func overview_open() -> bool:
	return overview != null and overview.visible

# ---------- вікно героя ----------
var hero_pc: Control
func open_hero() -> void:
	if hero_pc == null:
		hero_pc = preload("res://scripts/HeroPanel.gd").new(bview)
		hero_pc.closed.connect(func(): hero_pc.visible = false; refresh())
		hero_pc.changed.connect(refresh)
		add_child(hero_pc)
	else:
		hero_pc.refresh()
	hero_pc.visible = true

func hero_open() -> bool:
	return hero_pc != null and hero_pc.visible

# ---------- замок: найм військ ----------
var castle_pc: PanelContainer
var castle_list: VBoxContainer
var castle_head: RichTextLabel

func open_castle() -> void:
	if _raid_key != "" and _raid_cell.x > -999:
		_raid_fight(); return
	if castle_pc == null:
		castle_pc = PanelContainer.new(); castle_pc.position = Vector2(150, 64); castle_pc.size = Vector2(840, 680); add_child(castle_pc)
		castle_pc.clip_contents = true
		var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 8); castle_pc.add_child(vb)
		castle_head = RichTextLabel.new(); castle_head.bbcode_enabled = true; castle_head.fit_content = true
		castle_head.add_theme_font_size_override("normal_font_size", 18); vb.add_child(castle_head)
		var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; sc.follow_focus = true; vb.add_child(sc)
		castle_list = VBoxContainer.new(); castle_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; castle_list.add_theme_constant_override("separation", 6); sc.add_child(castle_list)
		# групи меню замку: перша — найм, далі гарнізон, казарма, будівництво…
		var close := Button.new(); close.text = "Вийти із замку (B)"; close.custom_minimum_size = Vector2(0, 48); close.size_flags_horizontal = Control.SIZE_EXPAND_FILL; close.pressed.connect(close_castle); vb.add_child(close)
		castle_tabs = HFlowContainer.new(); castle_tabs.add_theme_constant_override("h_separation", 6); castle_tabs.add_theme_constant_override("v_separation", 6)
		castle_tabs.add_to_group("zv_tabs")
		vb.add_child(castle_tabs); vb.move_child(castle_tabs, 1)
		for tb in CASTLE_TABS:
			var key: String = tb[0]
			var b := Button.new(); b.text = tb[1]; b.toggle_mode = true; b.custom_minimum_size = Vector2(0, 44)
			b.icon = Db.skill_icon(str(tb[2]), Color("#4a3a28"), Color("#ffe9b0")); b.add_theme_constant_override("icon_max_width", 26)
			b.pressed.connect(func(): _castle_tab(key))
			castle_tabs.add_child(b)
	castle_pc.visible = true
	var vs := get_viewport_rect().size
	castle_pc.size = Vector2(minf(900.0, vs.x - 300.0), minf(700.0, vs.y - 80.0))
	castle_pc.position = Vector2(maxf(10.0, (vs.x - 300.0 - castle_pc.size.x) / 2.0 + 10.0), 62)
	Snd.say("castle")
	if G.fatigue > 5: G.fatigue = 0.0; _hint("Військо відпочило в замку — втому знято.")
	castle_tab = "hire"
	_fill_castle()

## групи меню замку: [ключ, назва, значок]; «found» — розділи у вікні замку, решта відкривають свої вікна
const CASTLE_TABS := [["hire", "Найм", "rally-the-troops"], ["garrison", "Гарнізон", "castle"], ["train", "Казарма", "crossed-swords"],
	["build", "Будівництво", "anvil-impact"], ["town", "Поселення", "oak"], ["engines", "Облогові машини", "siege-tower"], ["presets", "Склади армії", "scroll-unfurled"], ["arena", "Арена", "laurels"]]
var castle_tabs: HFlowContainer
var castle_tab := "hire"
func _castle_tab(key: String) -> void:
	match key:
		"build": open_build()
		"town": open_town()
		"engines": open_engines()
		"presets": _dlg_call("build_presets")
		"arena": open_arena()
		_:
			castle_tab = key; _fill_castle()
	_castle_tabs_sync()
func _castle_tabs_sync() -> void:
	if castle_tabs == null: return
	for i in castle_tabs.get_child_count():
		(castle_tabs.get_child(i) as Button).button_pressed = CASTLE_TABS[i][0] == castle_tab

func close_castle() -> void:
	if castle_pc: castle_pc.visible = false
	G.save(); refresh()

func castle_open() -> bool:
	return castle_pc != null and castle_pc.visible

func max_of(t: String) -> int:
	return int(G.lead_total() / maxi(1, int(Db.U[t].get("lead", 1))))

func have_of(t: String) -> int:
	for a in G.army:
		if a[0] == t: return int(a[1])
	return 0

func can_hire(t: String) -> int:
	var have := have_of(t)
	if have == 0 and G.army.size() >= G.max_stacks():
		return 0
	return maxi(0, mini(max_of(t) - have, int(G.gold / maxi(1, unit_price(t)))))

func unit_price(t: String) -> int:
	return maxi(1, roundi(int(Db.U[t].price) * (1.0 - 0.1 * G.skr("trade")) * (1.0 - 0.08 * G.bl("barracks")) * (0.7 if G.event_on("fair") else 1.0) * (0.8 if G.season() == "fair" else 1.0)))

func hire(t: String, n: int) -> void:
	n = mini(n, can_hire(t))
	if n <= 0: return
	G.gold -= n * unit_price(t)
	var found := false
	for a in G.army:
		if a[0] == t: a[1] = int(a[1]) + n; found = true
	if not found: G.army.append([t, n])
	_hint("Найнято: %s ×%d." % [Db.U[t].n, n])
	_fill_castle(t); refresh()

## загони армії, які зараз можна докупити: у рогалику — всі, що продаються на Ринку; у пригоді — військо цього замку.
## Еволюціоновані загони поповнюються за ціною звичайних (те саме, що найняти звичайних і безкоштовно еволюціонувати).
func top_up_types() -> Array:
	var shop: Array = R.get("shop", []).duplicate()
	if G.bl("barracks") >= 2: shop.append("nomad")
	if G.bl("barracks") >= 3: shop.append("dwarfsmith")
	for pu in G.path_units(): if not pu in shop: shop.append(pu)
	var out := []
	for a in G.army:
		var t: String = a[0]
		if int(Db.U[t].get("price", 0)) <= 0: continue   # трофейні війська не продаються
		var root := str(Db.U[t].get("root", t))
		if G.mode == "rogue" or t in shop or root in shop: out.append(t)
	out.sort_custom(func(x, y): return int(Db.U[x].price) > int(Db.U[y].price))   # спершу найдорожчі
	return out

## скільки золота треба, щоб докупити армію до максимуму
func top_up_cost() -> int:
	var c := 0
	for t in top_up_types(): c += maxi(0, max_of(t) - have_of(t)) * unit_price(t)
	return c

func buy_max() -> int:
	var g0 := G.gold
	for t in top_up_types():
		var n := can_hire(t)
		if n > 0: hire(t, n)
	var spent := g0 - G.gold
	_hint("Армію докуплено на %d золота." % spent if spent > 0 else "Нічого докупити: немає золота, лідерства або загонів, які тут продають.")
	if spent > 0: G.save()
	if castle_open(): _fill_castle()
	refresh()
	return spent

## швидкий найм: біля свого замку — докупити армію одним натиском (з паузи чи кругового меню)
func near_castle() -> bool:
	return castle.x >= 0 and cube_dist(hero_pos, castle) <= 2
func quick_buy() -> void:
	if not near_castle(): _hint("Докупити армію можна біля замку цієї землі."); return
	buy_max(); Snd.sfx("coin")

func dismiss(t: String) -> void:
	if G.army.size() <= 1: return
	for i in G.army.size():
		if G.army[i][0] == t:
			G.army.remove_at(i); break
	_hint("Загін «%s» розпущено." % Db.U[t].n)
	_fill_castle(); refresh()

# ---------- елітні загони: досвідчений загін можна переозброїти в сильніший ----------
const UPG := {"militia": "sword", "sword": "knight", "knight": "paladin", "archer": "xbow", "priest": "monk", "monk": "templar", "pike": "halberd",
	"halberd": "royalguard", "scout": "elf", "dwarf": "ironguard", "ironguard": "runelord", "grunt": "orc", "orc": "orcchamp", "goblin": "grunt",
	"skeleton": "graveknight", "barbarian": "dberserk", "cav": "royalguard", "elf": "ranger", "lizard": "lizthrow"}
func upg_cost(t: String, n: int) -> int:
	return maxi(50, int((int(Db.U[UPG[t]].price) - int(Db.U[t].price)) * n * 0.8))

func _fill_elite() -> void:
	var any := false
	for a in G.army:
		var t: String = a[0]
		if not UPG.has(t) or not Db.U.has(UPG[t]): continue
		if not any:
			var h := Label.new(); h.text = "Елітні загони — досвідчений загін (ранг II і вище) можна переозброїти в сильніший"; h.add_theme_color_override("font_color", Color("#e8c77a")); castle_list.add_child(h)
			any = true
		var nt: String = UPG[t]
		var n := mini(int(a[1]), max_of(nt))
		var cost := upg_cost(t, n)
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); castle_list.add_child(row)
		var ic := TextureRect.new(); ic.texture = Db.fig_tex(nt, "me"); ic.custom_minimum_size = Vector2(48, 48); ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(ic)
		var l := RichTextLabel.new(); l.bbcode_enabled = true; l.fit_content = true; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.add_theme_font_size_override("normal_font_size", 15)
		l.text = "%s ×%d → [b]%s[/b] ×%d   [color=#bfb39a]ранг загону: %s[/color]" % [Db.U[t].n, int(a[1]), Db.U[nt].n, n, G.RANKS[G.rank_of(t)][0]]
		row.add_child(l)
		var b := Button.new(); b.text = "Покращити · %d" % cost; b.custom_minimum_size = Vector2(200, 46)
		b.disabled = G.rank_of(t) < 1 or G.gold < cost or n < 1
		b.pressed.connect(func():
			G.gold -= cost; a[0] = nt; a[1] = n; G.ux[nt] = maxi(int(G.ux.get(nt, 0)), int(G.ux.get(t, 0)) / 2)
			var merged := []
			for x in G.army:
				var hit := false
				for y in merged: if y[0] == x[0]: y[1] = int(y[1]) + int(x[1]); hit = true
				if not hit: merged.append([x[0], int(x[1])])
			G.army = merged
			Snd.sfx("metal"); _hint("Загін переозброєно: %s!" % Db.U[nt].n); _fill_castle(); refresh())
		row.add_child(b)

func _fill_castle(focus_t := "") -> void:
	# вікно замку ще не створене або закрите (купівля з Ринку, швидкий найм) — оновлювати нічого.
	# У релізній збірці звернення до неіснуючого вікна закривало гру.
	if not castle_open(): return
	_castle_tabs_sync()
	castle_head.text = "[b][color=#e8c77a]%s · %s[/color][/b]\nЗолото: [b]%d[/b]   Лідерство: [b]%d[/b]   Загонів: [b]%d/%d[/b]\n[color=#bfb39a]Кількість кожного загону обмежена лідерством героя. Ціна вказана за одного воїна. Загони в гарнізоні тренуються й набирають досвід, поки ви мандруєте.[/color]" % [R.castle, {"hire": "найм військ", "garrison": "гарнізон", "train": "казарма"}.get(castle_tab, ""), G.gold, G.lead_total(), G.army.size(), G.max_stacks()]
	for c in castle_list.get_children(): c.queue_free()
	var focus_btn: Button = null
	if castle_tab == "garrison":
		_fill_garrison(); _castle_focus(null); return
	if castle_tab == "train":
		_fill_training(); _castle_focus(null); return
	# найм: спершу «Докупити до максимуму»
	var bmx := Button.new(); bmx.text = "Докупити всю армію до максимуму"; bmx.custom_minimum_size = Vector2(0, 46)
	bmx.icon = Db.skill_icon("coins-pile", Color("#4a3a28"), Color("#ffe9b0")); bmx.add_theme_constant_override("icon_max_width", 26)
	bmx.pressed.connect(func(): buy_max()); castle_list.add_child(bmx)
	var shop: Array = R.get("shop", []).duplicate()
	if G.bl("barracks") >= 2 and not "nomad" in shop: shop.append("nomad")
	if G.bl("barracks") >= 3 and not "dwarfsmith" in shop: shop.append("dwarfsmith")
	for pu in G.path_units(): if not pu in shop: shop.append(pu)
	# відкриті еволюції військ цього замку (у рогалику — всі)
	for et in G.evo_unlocked():
		if not et in shop and (G.mode == "rogue" or str(Db.U[et].root) in shop): shop.append(et)
	for t in shop:
		var u: Dictionary = Db.U[t]
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); castle_list.add_child(row)
		var ic := TextureRect.new(); ic.texture = Db.fig_tex(t, "me"); ic.custom_minimum_size = Vector2(56, 56)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(ic)
		var info := RichTextLabel.new(); info.bbcode_enabled = true; info.fit_content = true; info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("normal_font_size", 15); info.mouse_filter = Control.MOUSE_FILTER_PASS
		var abl_s := Db.abl_bb(t, "#c8b888")
		var have := have_of(t); var mx := max_of(t)
		var full := have == 0 and G.army.size() >= G.max_stacks()
		info.text = "[b]%s[/b]  %d/%d\n[color=#bfb39a]%s · здоров’я %d, атака %d, захист %d · шкода %d–%d · %d зол.%s[/color]\n%s" % [u.n, have, mx, Db.race_name(u.race), int(u.hp), int(u.a), int(u.d), int(u.dmg[0]), int(u.dmg[1]), unit_price(t),
			" · немає вільного загону" if full else "", abl_s if abl_s != "" else "без здібностей"]
		row.add_child(info)
		var can := can_hire(t)
		for opt in [["+1", 1], ["+5", 5], ["Макс", 999999]]:
			var b := Button.new(); b.text = opt[0]; b.custom_minimum_size = Vector2(74, 46); b.disabled = can < 1
			var nn: int = opt[1]
			b.pressed.connect(func(): hire(t, nn)); row.add_child(b)
			if t == focus_t and focus_btn == null and not b.disabled: focus_btn = b
		var d := Button.new(); d.text = "Розпустити"; d.custom_minimum_size = Vector2(120, 46); d.disabled = have == 0 or G.army.size() <= 1
		d.pressed.connect(func(): dismiss(t)); row.add_child(d)
	# загони, яких немає в цьому замку, теж можна розпустити
	for a in G.army.duplicate():
		if a[0] in shop: continue
		var row := HBoxContainer.new(); castle_list.add_child(row)
		var l := Label.new(); l.text = "%s ×%d (найнято деінде)" % [Db.U[a[0]].n, int(a[1])]; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(l)
		var d := Button.new(); d.text = "Розпустити"; d.custom_minimum_size = Vector2(120, 46); d.disabled = G.army.size() <= 1
		var tt: String = a[0]; d.pressed.connect(func(): dismiss(tt)); row.add_child(d)
	_fill_elite()
	_castle_focus(focus_btn)

func _castle_focus(focus_btn: Button) -> void:
	await get_tree().process_frame
	if focus_btn and is_instance_valid(focus_btn): focus_btn.grab_focus(); return
	for row in castle_list.get_children():
		if row is Button and not row.disabled: row.grab_focus(); return
		for b in row.get_children():
			if b is Button and not b.disabled: b.grab_focus(); return
	if castle_tabs and castle_tabs.get_child_count() > 0: castle_tabs.get_child(0).grab_focus()

const BIOME_N := {"meadow": "Луки", "forest": "Ліси", "hills": "Пагорби", "steppe": "Степ", "desert": "Пустеля", "snow": "Сніги", "swamp": "Болота", "dead": "Мертві землі", "volcano": "Вулкани"}

# ---------- гарнізон і казарма ----------
func _section(title: String, note: String) -> void:
	var h := RichTextLabel.new(); h.bbcode_enabled = true; h.fit_content = true; h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_font_size_override("normal_font_size", 16)
	h.text = "\n[b][color=#e8c77a]%s[/color][/b]\n[color=#bfb39a]%s[/color]" % [title, note]
	castle_list.add_child(h)

func _row_lbl(txt: String, btns: Array) -> void:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); castle_list.add_child(row)
	var l := RichTextLabel.new(); l.bbcode_enabled = true; l.fit_content = true; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("normal_font_size", 15); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; l.text = txt; row.add_child(l)
	for b in btns:
		var bt := Button.new(); bt.text = b[0]; bt.custom_minimum_size = Vector2(b[3] if b.size() > 3 else 170, 44); bt.disabled = b[2]; bt.pressed.connect(b[1]); row.add_child(bt)

## місць у гарнізоні замку (окремо від армії героя)
const GAR_SLOTS := 15
func garrison() -> Array:
	if not G.gar.has(G.land): G.gar[G.land] = []
	return G.gar[G.land]

func to_garrison(t: String) -> void:
	var gr := garrison()
	var idx := -1
	for i in G.army.size(): if G.army[i][0] == t: idx = i
	if idx < 0 or G.army.size() <= 1: return
	var n: int = G.army[idx][1]
	var merged := false
	for a in gr:
		if a[0] == t: a[1] = int(a[1]) + n; merged = true
	if not merged:
		if gr.size() >= GAR_SLOTS: return
		gr.append([t, n])
	G.army.remove_at(idx)
	_hint("%s ×%d залишились у гарнізоні." % [Db.U[t].n, n])
	_fill_castle(); refresh()

func from_garrison(t: String) -> void:
	var gr := garrison()
	var gi := -1
	for i in gr.size(): if gr[i][0] == t: gi = i
	if gi < 0: return
	var have := have_of(t)
	if have == 0 and G.army.size() >= G.max_stacks(): return
	var take := mini(int(gr[gi][1]), max_of(t) - have)
	if take <= 0: return
	if have > 0:
		for a in G.army: if a[0] == t: a[1] = int(a[1]) + take
	else:
		G.army.append([t, take])
	gr[gi][1] = int(gr[gi][1]) - take
	if gr[gi][1] <= 0: gr.remove_at(gi)
	_hint("До армії приєднались %s ×%d." % [Db.U[t].n, take])
	_fill_castle(); refresh()

func train(t: String) -> void:
	var n := have_of(t)
	var c := G.train_cost(t, n)
	if G.gold < c or G.rank_of(t) >= G.RANKS.size() - 1: return
	G.gold -= c
	var ups := G.give_ux([t], 100)
	_hint("%s тренувались: +100 досвіду.%s" % [Db.U[t].n, (" Новий ранг: " + ups[0].get_slice(" — ", 1) + "!") if ups.size() > 0 else ""])
	_fill_castle(t); refresh()

func _fill_garrison() -> void:
	var gr := garrison()
	_section("Гарнізон замку · %d/%d" % [gr.size(), GAR_SLOTS], "Війська в гарнізоні не займають лідерства й чекають тут, поки ви їх не заберете. Забрати можна стільки, скільки дозволяє лідерство.")
	for a in G.army.duplicate():
		var t: String = a[0]
		var can := G.army.size() > 1 and (gr.size() < GAR_SLOTS or gr.any(func(g): return g[0] == t))
		_row_lbl("[b]%s[/b] ×%d  [color=#9c917c]в армії[/color]" % [Db.U[t].n, int(a[1])], [["Залишити в гарнізоні", func(): to_garrison(t), not can, 220]])
	if gr.is_empty():
		_row_lbl("[color=#9c917c]Гарнізон порожній.[/color]", [])
	for g in gr.duplicate():
		var t2: String = g[0]
		var have := have_of(t2)
		var can2 := (have > 0 or G.army.size() < G.max_stacks()) and have < max_of(t2)
		_row_lbl("[b]%s[/b] ×%d  [color=#8fb0e0]у гарнізоні[/color]" % [Db.U[t2].n, int(g[1])], [["Забрати до армії", func(): from_garrison(t2), not can2, 220]])

func _fill_training() -> void:
	_section("Казарма · тренування", "Тренування дає загону +100 досвіду. Досвід дають і перемоги. Ранг зберігається назавжди, навіть якщо загін загинув чи розпущений.")
	for a in G.army.duplicate():
		var t: String = a[0]
		var r := G.rank_of(t)
		var top := r >= G.RANKS.size() - 1
		var nx: Array = [] if top else G.RANKS[r + 1]
		var c := G.train_cost(t, int(a[1]))
		var txt := "[b]%s[/b]  [color=#e8c77a]%s «%s»[/color]\n[color=#bfb39a]%s · %s[/color]" % [Db.U[t].n, G.ROM[r], G.RANKS[r][0],
			("досвід %d / %d" % [int(G.ux.get(t, 0)), G.rank_need(r + 1)]) if not top else "найвищий ранг", G.rank_bonus(r)]
		_row_lbl(txt, [["Тренувати · %d" % c, func(): train(t), top or G.gold < c, 220]])

## швидкий бій із набагато слабшим ворогом: без входу на поле, з невеликими втратами
func quick_battle(o: Dictionary, g: Dictionary, ratio: float) -> void:
	var frac := clampf(ratio * 0.5, 0.0, 0.2)
	var surv := []
	var lost := {}
	for a in G.army:
		var n := int(a[1]); var l := int(round(n * frac * randf_range(0.5, 1.2)))
		l = mini(l, n - 1)
		if l > 0: lost[a[0]] = l
		surv.append([a[0], n - l])
	last_losses = lost
	var k := 0
	for a in g.st: k += int(a[1]); G.seen[str(a[0])] = true
	last_killed = k
	Snd.sfx("hit"); Snd.say("victory")
	battle_done(o.key, "win", surv)

func _power(st: Array) -> float:
	var hp := 0.0; var dm := 0.0
	for s in st:
		var u: Dictionary = Db.U[s[0]]
		hp += float(u.hp) * float(s[1]); dm += (float(u.dmg[0]) + float(u.dmg[1])) / 2.0 * float(s[1])
	return hp * dm

func battle_done(key: String, res: String, survivors: Array) -> void:
	if key.begins_with("rg:"):
		_rogue_done(res, survivors); return
	if key.contains(":dunr"):
		_dun_battle(res, survivors); return
	if key.contains(":voyr"):
		_voy_battle(res, survivors); return
	if key == "arena:duel":
		_hint("Дуель виграно! Слава переможцю." if res == "win" else "Дуель програно — друг цього разу сильніший."); refresh(); return
	if key.contains(":raid:"):
		_raid_after.call_deferred(res)
	if key.begins_with("tourney:"):
		var tn := int(key.split(":")[1])
		if res != "win":
			_hint("Турнір програно на %d-му колі. Спробуйте наступного разу!" % tn); G.tourney_t = G.play_t + 3600.0; refresh(); return
		if tn < 3:
			_hint("Коло %d виграно! Наступний суперник уже виходить на арену…" % tn)
			start_battle.emit.call_deferred("tourney:%d" % (tn + 1), tourney_st(tn + 1), "Турнір у столиці — коло %d з 3" % (tn + 1)); return
		var title: String = ["Чемпіон турніру", "Лицар Корони", "Звитяжець року", "Меч королівства"][G.titles.size() % 4]
		G.titles.append(title); G.tourney_t = G.play_t + 3 * 3600.0
		G.diary_add("Виграв турнір у столиці й отримав титул «%s»." % title)
		var tr := RandomNumberGenerator.new(); tr.randomize(); var tid := G.roll_item(9, tr); G.give_item(tid); item_popup(tid, "Королівський дар")
		var tgold := 10000 if G.season() == "tourney" else 5000
		G.gold += tgold; _hint("Ви виграли турнір! Титул «%s» (+5%% золота назавжди), %d золота і королівський дар." % [title, tgold]); Snd.jingle("victory"); refresh(); G.save(); return
	if key.begins_with("arank:"):
		var wn := int(key.split(":")[1])
		if res == "win" and survivors.size() > 0:
			G.army = survivors
			_hint("Хвилю %d відбито! Наступна вже на арені…" % wn)
			_arank_wave.call_deferred(wn + 1); return
		var score := wn - 1; var best := int(G.stats.get("arank", 0))
		G.army = _ar_army.duplicate(true) if _ar_army.size() > 0 else G.army
		var msg2 := "Рейтинговий виклик завершено: %d хвиль." % score
		if score > best:
			var rw := 600 * (score - best); G.gold += rw; G.stats.arank = score
			msg2 += " Новий рекорд! +%d золота." % rw; Snd.jingle("victory")
		else: msg2 += " Рекорд: %d." % best
		_hint(msg2 + " Військо відновлено."); G.save(); refresh(); return
	if key.begins_with("arena:"):
		var n := int(key.split(":")[1])
		if res == "win":
			G.arena = maxi(G.arena, n)
			var rg := 300 * n; G.gold += rg
			var am := "Арена: рівень %d пройдено! +%d золота." % [n, rg]
			if n % 5 == 0:
				var rr := RandomNumberGenerator.new(); rr.randomize(); var aid := G.roll_item(mini(10, n / 2 + 1), rr); G.give_item(aid); item_popup(aid, "Нагорода арени")
			_hint(am)
		else: _hint("На арені поразка — але бої тут навчальні, військо не гине.")
		G.save(); refresh(); return
	var o_v := Vector2i(-1, -1)
	for v in objs:
		if objs[v].get("key", "") == key: o_v = v
	var msg := ""
	if res == "win" and o_v.x >= 0 and int(objs[o_v].get("waves", 1)) > 1:
		G.army = survivors
		objs[o_v].waves = int(objs[o_v].waves) - 1
		var gw: Dictionary = foe_group(objs[o_v])
		_hint("Хвилю відбито! Наступає ще одна (%d)." % int(objs[o_v].waves))
		start_battle.emit.call_deferred(key, gw.st, "%s — наступна хвиля" % R.name)
		return
	if res == "win":
		var pre := 0; var post := 0
		for st0 in G.army: pre += int(st0[1])
		for st1 in survivors: post += int(st1[1])
		if post >= pre and pre > 0: G.stats.flawless = int(G.stats.get("flawless", 0)) + 1
		G.army = survivors
		var g: Dictionary = foe_group(objs[o_v])
		var bb := G.bonus()
		var wg := int(int(g.gold) * (1.0 + bb.gold + 0.15 * G.skr("loot")) * (1.3 if G.event_on("eclipse") else 1.0)); var wx := int(int(g.exp) * (1.0 + bb.xp + (0.5 if G.skr("fame") > 0 else 0.0)))
		G.clear(key); G.gold += wg
		G.stats.gold_total = int(G.stats.get("gold_total", 0)) + wg
		G.fatigue = 0.0   # перемога повністю відновлює бойовий дух армії
		var newc := G.card_add(g.st.map(func(x): return x[0]))
		if newc.size() > 0: msg += " Нові карти в колекції: %s (+3 лідерства кожна)." % ", ".join(newc)
		var hides := 0
		for a in g.st: if Db.U.has(a[0]) and str(Db.U[a[0]].race) in ["beast", "dragon"] and not Db.player_only(a[0]): hides += 1 + int(a[1]) / 15
		if hides > 0: G.res_add("hide", mini(hides, 6)); msg += " Зібрано шкур: %d." % mini(hides, 6)
		G.stats.wins = int(G.stats.get("wins", 0)) + 1; G.stats.kills = int(G.stats.get("kills", 0)) + last_killed
		var lvl0 := G.lvl
		msg = "Перемога! +%d золота, +%d досвіду.%s" % [wg, wx, G.add_exp(wx)]
		if G.lvl > lvl0: Snd.say("levelup")
		if G.lvl > lvl0: _tip("level", "Новий рівень! Відкрийте «Навички» (K), щоб вивчити нові вміння, і «Героя» (I), щоб подивитися на зрослі характеристики.")
		msg += G.pet_win()
		var cqk := key.split(":")
		if key.contains(":cq:") and cqk.size() >= 3 and G.cquests.has(cqk[2]):
			G.cquests[cqk[2]] = "done"
			msg += " %s присягає вам на вірність — її бонус подвоєно!" % G.COMPS[cqk[2]].n if G.COMPS.has(cqk[2]) else ""
		if G.prestige_ready() != "": _prestige_offer.call_deferred()
		if objs[o_v].get("wboss", false) and not objs[o_v].get("night", false): G.diary_add("Здолав %s." % str(objs[o_v].get("qname", "могутнього ворога")).to_lower())
		if G.lvl % 5 == 0 and not G.tut.has("dlvl%d" % G.lvl): G.tut["dlvl%d" % G.lvl] = true; G.diary_add("Досяг %d рівня." % G.lvl)
		var spm := G.spirit_add(wx / 4)
		if spm != "": msg += spm
		if objs[o_v].kind == "secret":
			var gr := RandomNumberGenerator.new(); gr.randomize(); var gid := G.roll_item(int(R.get("t", 0)) + 3, gr); G.give_item(gid); item_popup(gid, "Скарб склепу")
		if objs[o_v].kind == "fort":
			G.forts[str(G.land)] = G.play_t
			var frng := RandomNumberGenerator.new(); frng.randomize()
			var fid := G.roll_item(int(R.get("t", 0)) + 3, frng); G.give_item(fid); item_popup(fid, "Скарбниця фортеці")
			msg += " Фортецю захоплено! Вона приноситиме %d золота щодесять хвилин." % fort_income()
			G.done.erase(key)
			_remove_obj(o_v); objs[o_v] = {"kind": "fort", "key": key, "st": [], "gold": 0, "exp": 0}; _spawn_obj(o_v)
		if objs[o_v].get("rival", false):
			G.stats.rivals = int(G.stats.get("rivals", 0)) + 1
			if G.spirit == 0:
				G.spirit = 1; G.spirit_xp = 0
				msg += " Серед трофеїв — [b]Шкатулка ярості[/b]! У ній живе дух, що б'ється поруч із вами (кнопки заклинань з фіолетовим відтінком)."
			for bk in G.captured.keys():
				if str(bk).begins_with("%d:" % G.land): G.captured.erase(bk)
			var rr2 := RandomNumberGenerator.new(); rr2.randomize()
			var rid := G.roll_item(int(R.get("t", 0)) + 2, rr2); G.give_item(rid); item_popup(rid, "Трофей суперника")
			msg += " Суперника розбито, поселення звільнено! Трофей: %s." % G.item(rid).n
			G.diary_add("Розбив суперника %s і звільнив поселення." % str(objs[o_v].get("qname", "")))
			_refresh_markers()
		if str(objs[o_v].get("kind", "")) == "sphinx":
			var sr := RandomNumberGenerator.new(); sr.randomize(); var sid2 := G.roll_item(mini(10, int(R.get("t", 0)) + 2), sr); G.give_item(sid2)
			item_popup.call_deferred(sid2, "Скарб сфінкса"); msg += " Вартових розбито — скарб сфінкса ваш!"
		# трофей боса: унікальна річ, яка падає лише з нього (один раз)
		var trq := str(objs[o_v].get("qname", ""))
		var trid: String = {"Мандрівний велетень": "tr_giant", "Король гриболюдів": "tr_myco", "Крижаний дракон-вигнанець": "tr_frost", "Князь вампірів": "tr_vamp"}.get(trq, "tr_abyss" if objs[o_v].get("boss", false) else "")
		if trid != "" and Db.ITEMS.items.has(trid) and not G.found.has(trid):
			G.give_item(trid); item_popup.call_deferred(trid, "Трофей боса!")
			msg += " Трофей боса: [b]%s[/b]!" % G.item(trid).n
			G.diary_add("Здобув трофей — %s." % G.item(trid).n.to_lower())
		if objs[o_v].get("boss", false):
			G.diary_add("Переміг %s! Королівство врятоване." % str(objs[o_v].get("qname", "боса")))
			G.won = true; G.stats.boss = int(G.stats.get("boss", 0)) + 1; G.save()
			game_won.emit.call_deferred()
		var fo: Dictionary = objs[o_v]
		if fo.get("guard", false): _quest_note(G.quest_progress("guard", G.land))
		elif not fo.get("quest", false): _quest_note(G.quest_progress("kill", G.land))
		_quest_note(G.quest_progress("hunt", G.land, key))
		var drng := RandomNumberGenerator.new(); drng.randomize()
		msg += _after_win_skills()
		if objs[o_v].get("guard", false) or drng.randf() < 0.35 + 0.1 * G.skr("loot"):
			var did := G.roll_item(int(R.get("t", 0)) + (2 if objs[o_v].get("guard", false) else 0), drng)
			G.give_item(did); msg += " Трофей: %s!" % G.item(did).n
			item_popup(did, "Трофей з бою")
		var types := []
		for a in survivors: types.append(a[0])
		var ups := G.give_ux(types, maxi(20, int(g.exp) / 2))
		msg += " Загони отримали по %d досвіду." % maxi(20, int(g.exp) / 2)
		if ups.size() > 0: msg += " Нові ранги: " + ", ".join(ups) + "."
		var vets := G.vet_add(types)
		if vets.size() > 0:
			msg += " Ветерани! Загін заслужив почесне ім'я: " + ", ".join(vets) + " (+2 атаки й захисту)."
			for vn in vets: G.diary_add("Мій загін став легендою: %s." % vn)
		_remove_obj(o_v)
	elif res == "lose":
		G.army = []
		for t in Db.START_ARMY:
			G.army.append([t, int(Db.START_ARMY[t]) / 2 + 1])
		G.gold = int(G.gold * 0.7)
		hero_pos = castle + Vector2i(1, 0); G.hero = hero_pos; G.pos[G.land] = [hero_pos.x, hero_pos.y]; hero.position = hex_pos(hero_pos)
		msg = "Поразка… Герой повернувся до замку з невеликим загоном і втратив частину золота."
	else:
		G.army = survivors
		msg = "Ви відступили."
	if G.army.is_empty():
		for t in Db.START_ARMY:
			G.army.append([t, int(Db.START_ARMY[t]) / 2 + 1])
	G.save()
	_hint(msg)
	refresh()

# ---------- інтерфейс ----------
# ---------- меню на карті ----------
var dlg: Control
var menu_paused := false
func open_map_menu() -> void:
	G.save()
	menu_paused = true
	var qs := G.active_quests()
	var ql := ""
	for q in qs.slice(0, 3): ql += "\n  • %s%s" % [q.title, " [color=#8fe08a](здати)[/color]" if q.state == "ready" else " [color=#9c917c](%d/%d)[/color]" % [int(q.prog), int(q.need)]]
	var men := 0
	for st in G.army: men += int(st[1])
	_show_panel("[b][color=#e8c77a]Пауза[/color][/b] · %s · гру збережено\n[color=#bfb39a]Герой %d рівня%s · золото %d · військо %d (%d загонів) · медалей %d · у грі %s%s[/color]\n[b]Завдання:[/b]%s" % [R.name, G.lvl,
		(" «%s»" % G.title_on) if G.title_on != "" else "", G.gold, men, G.army.size(), G.medal_points(), G.clock_str(G.play_t), ("  · від батареї" if Snd.on_battery else ""), ql if ql != "" else " [color=#9c917c]немає — їх дають села й таверни[/color]"],
		[["Продовжити (B)", _hide_panel], ["Журнал (J)", func(): _hide_panel(); open_journal()], ["Порада (H)", func(): _hide_panel(); advisor()], ["Прапор героя", func(): _hide_panel(); open_banner()],] + ([["Докупити армію", func(): _hide_panel(); quick_buy()]] if near_castle() else []) + [ ["Скасувати хід (Z)", func(): _hide_panel(); undo_step()], ["Обоз", func(): _hide_panel(); _dlg_call("build_wagon")], ["Режим фото (P)", func(): _hide_panel(); photo_mode(true)], ["Зберегти…", func(): _hide_panel(); want_save.emit()], ["Налаштування", func(): _hide_panel(); want_settings.emit()],
		 ["Головне меню", func(): _hide_panel(); G.save(); to_menu.emit()]])

func open_banner() -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	dlg.build_banner(self)
	dlg.closed.connect(func(): refresh())

func open_scrolls() -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	dlg._title("Сувої заклинань")
	dlg._text("Сувій назавжди записує заклинання до книги героя — його можна буде чаклувати в бою навіть без навички.\nЗолото: [b]%d[/b]" % G.gold)
	var PR := {"frost": 400, "rally": 500, "mshield": 650, "slow": 600, "fire": 1100, "vamp": 1100, "armag": 3000,
		"holy": 900, "resur": 1800, "curse": 700, "drainlife": 1200, "roots": 800, "bark": 750,
		"thorns": 800, "swarm": 1300, "regrow": 1500, "wild": 900, "flamewall": 1200, "meteor": 1700, "fireshield": 850, "inferno": 3200,
		"freeze": 1000, "blizzard": 2000, "frostarmor": 800, "shatter": 1100}
	var any := false
	for sid in PR:
		var sp: Dictionary = {}
		for x in Db.SPELLS: if x.id == sid: sp = x
		if sp.is_empty(): continue
		var have: bool = G.book.has(sid) or (sid in ["slow", "fire", "vamp", "armag"] and not G.battle_bonus().locked.has(sid))
		if have: continue
		any = true
		var price: int = PR[sid]
		var b: Button = dlg._btn("«%s» — %s · %d золота" % [sp.n, sp.ds if sp.ds != "" else "бойове заклинання", price], func():
			if G.gold < price: _hint("Не вистачає золота."); return
			G.gold -= price; G.book[sid] = true; G.save(); refresh(); Snd.sfx("book")
			_hint("Заклинання «%s» записано до книги героя!" % sp.n); dlg.queue_free())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 16)
		if G.gold < price: b.disabled = true
	if not any: dlg._text("[color=#8fe08a]Ви вже знаєте всі заклинання, які тут продають.[/color]")
	dlg._btn("Закрити (B)", func(): dlg.queue_free())
	dlg._focus_first()

# ---------- підказки для новачка ----------
var tip_pc: PanelContainer
var tip_lbl: RichTextLabel
var _tip_tw: Tween
func _tip(key: String, txt: String) -> void:
	if not bool(Snd.cfg.tips) or G.tut.has(key) or "--pathtest" in OS.get_cmdline_user_args(): return
	G.tut[key] = true
	Snd.speak(txt)
	if tip_pc == null:
		tip_pc = PanelContainer.new(); tip_pc.position = Vector2(250, 66); tip_pc.size = Vector2(720, 10); add_child(tip_pc)
		var hb := HBoxContainer.new(); tip_pc.add_child(hb)
		var ic := TextureRect.new(); ic.texture = Db.skill_icon("crystal-ball", Color("#8a6a20"), Color.WHITE); ic.custom_minimum_size = Vector2(40, 40)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER; hb.add_child(ic)
		tip_lbl = RichTextLabel.new(); tip_lbl.bbcode_enabled = true; tip_lbl.fit_content = true; tip_lbl.custom_minimum_size = Vector2(560, 0)
		tip_lbl.add_theme_font_size_override("normal_font_size", 16); hb.add_child(tip_lbl)
		var x := Button.new(); x.text = "✕"; x.custom_minimum_size = Vector2(40, 40); x.size_flags_vertical = Control.SIZE_SHRINK_CENTER; x.pressed.connect(func(): tip_pc.visible = false); hb.add_child(x)
	tip_lbl.text = "[b][color=#ffd86a]Порада.[/color][/b] " + txt
	tip_pc.visible = true; tip_pc.modulate.a = 1.0; tip_pc.reset_size()
	if _tip_tw: _tip_tw.kill()
	_tip_tw = tip_pc.create_tween(); _tip_tw.tween_interval(14.0); _tip_tw.tween_property(tip_pc, "modulate:a", 0.0, 1.0); _tip_tw.tween_callback(func(): tip_pc.visible = false)

# ---------- події світу, родина, фортеці, досягнення ----------
var _ev_next := -1.0
func _world_tick() -> void:
	if "--pathtest" in OS.get_cmdline_user_args(): return
	var fm := G.family_tick()
	if fm != "": _hint(fm); Snd.jingle("victory")
	var paid := false
	for fl in G.forts.keys():
		if G.play_t - float(G.forts[fl]) >= 600.0:
			G.forts[fl] = G.play_t; var inc := 250 * (int(Db.REGS[int(fl)].get("t", 0)) + 1)
			G.gold += inc; paid = true; _hint("Фортеці принесли %d золота." % inc)
	if G.play_t - G.tb_t >= 600.0:
		var mk := 0
		for l in G.tbuild: if "market" in G.tbuild[l]: mk += 150 * (int(Db.REGS[int(l)].get("t", 0)) + 1)
		G.tb_t = G.play_t
		if mk > 0: G.gold += mk; paid = true; _hint("Ринки поселень принесли %d золота." % mk)
	if G.bl("treasury") > 0 and G.play_t - G.build_t >= 600.0:
		G.build_t = G.play_t; var ti := 200 * G.bl("treasury"); G.gold += ti; paid = true; _hint("Скарбниця замку принесла %d золота." % ti)
	# тренування: загони в гарнізонах замків щохвилини гри набираються досвіду (казарми — швидше)
	if G.play_t - float(G.stats.get("drill_t", 0.0)) >= 60.0:
		G.stats.drill_t = G.play_t
		var dtypes := []
		for l in G.gar:
			for st in G.gar[l]: if not st[0] in dtypes: dtypes.append(st[0])
		if dtypes.size() > 0:
			var dups := G.give_ux(dtypes, 8 + 8 * G.bl("barracks"))
			if dups.size() > 0: _hint("Тренування в гарнізоні: нові ранги — %s." % ", ".join(dups)); Snd.sfx("metal")
	for m in G.check_medals():
		medal_toast(m)
	if paid: refresh()
	_prod_tick()   # шахта й промисли — в обох кампаніях, незалежно від випадкових подій
	_raid_tick()
	_caravan_tick()
	if _ev_next < 0: _ev_next = G.play_t + 240.0
	if G.play_t >= _ev_next and not busy and not panel.visible:
		_ev_next = G.play_t + 420.0
		var rng := RandomNumberGenerator.new(); rng.randomize()
		if rng.randf() < 0.7:
			var evk: String = G.EVENTS.keys()[rng.randi() % G.EVENTS.size()]
			if G.season() == "fair" and rng.randf() < 0.4: evk = "merchant"
			_start_event(evk, rng)

func _start_event(id: String, rng: RandomNumberGenerator) -> void:
	var ev: Array = G.EVENTS[id]
	G.event = {"id": id, "until": G.play_t + 300.0}
	Snd.sfx("buff")
	var txt := "[b][color=#ffd86a]%s[/color][/b]\n%s" % [ev[0], ev[1]]
	match id:
		"merchant":
			var mid := G.roll_item(int(R.get("t", 0)) + 1, rng); var pr := int(G.price_of(mid) * 1.2)
			_show_panel(txt + "\nТовар: [b]%s[/b] — %s\nЦіна: [b]%d[/b] золота." % [G.item(mid).n, G.ds_of(mid), pr], [["Купити · %d" % pr, func():
				if G.gold < pr: _hint("Не вистачає золота."); _hide_panel(); return
				G.gold -= pr; G.give_item(mid); G.save(); _hide_panel(); refresh(); item_popup(mid, "Покупка в купця")], ["Відмовитись (B)", _hide_panel]], "two-coins")
			return
		"healer":
			if G.army.size() > 0:
				var a: Array = G.army[rng.randi() % G.army.size()]
				var add := maxi(1, int(a[1]) / 10); a[1] = int(a[1]) + add
				txt += "\nДо загону «%s» приєдналося %d новобранців." % [Db.U[a[0]].n, add]
			G.event = {}
	_show_panel(txt, [["Гаразд (A)", _hide_panel]], "crystal-ball")

# ---------- розбудова поселення цієї землі ----------
const TOWN_B := {"tavern": ["Таверна", 1500, "+25 лідерства (діє всюди)."], "market": ["Ринок", 2000, "Щодесять хвилин гри приносить 150 золота за кожен рівень землі."],
	"watch": ["Сторожова вежа", 1200, "Розвіює туман на всій цій землі й показує всіх ворогів."]}
func open_town() -> void:
	var tb: Array = G.tbuild.get(str(G.land), [])
	var txt := "[b][color=#e8c77a]Поселення «%s»[/color][/b]\nЗбудуйте тут власні споруди. Золото: [b]%d[/b]" % [R.castle, G.gold]
	var btns := []
	for id in TOWN_B:
		var d: Array = TOWN_B[id]
		txt += "\n%s [b]%s[/b] — %s" % ["[color=#8fe08a]✓[/color]" if id in tb else "·", d[0], d[2]]
		if not id in tb:
			var bid: String = id
			btns.append(["%s · %d" % [d[0], int(d[1])], func():
				if G.gold < int(TOWN_B[bid][1]): _hint("Не вистачає золота."); return
				G.gold -= int(TOWN_B[bid][1]); var l: Array = G.tbuild.get(str(G.land), []); l.append(bid); G.tbuild[str(G.land)] = l
				if bid == "watch": reveal_all()
				Snd.sfx("coin"); G.save(); refresh(); _hide_panel(); _hint("Збудовано: %s." % TOWN_B[bid][0]); open_town()])
	btns.append(["Закрити (B)", _hide_panel])
	close_castle()
	_show_panel(txt, btns, "castle")

const ENGINES := {"ram": ["Таран", 3000, "Окутий залізом таран: утричі сильніше б'є по брамі й вежах."], "catapult": ["Катапульта", 4500, "Метає каміння через мури: утричі сильніше руйнує браму й вежі здалеку."]}
func open_engines() -> void:
	var txt := "[b][color=#e8c77a]Облогові машини[/color][/b]\nМашини йдуть з вами на кожну облогу фортеці й не займають лідерства. Золото: [b]%d[/b]" % G.gold
	var btns := []
	for id in ENGINES:
		var d: Array = ENGINES[id]
		txt += "\n%s [b]%s[/b] — %s" % ["[color=#8fe08a]✓[/color]" if G.engines.has(id) else "·", d[0], d[2]]
		if not G.engines.has(id):
			var eid: String = id
			btns.append(["%s · %d" % [d[0], int(d[1])], func():
				if G.gold < int(ENGINES[eid][1]): _hint("Не вистачає золота."); return
				G.gold -= int(ENGINES[eid][1]); G.engines[eid] = true; Snd.sfx("metal"); G.save(); refresh(); _hide_panel(); _hint("Куплено: %s. Чекає на найближчу облогу." % ENGINES[eid][0])])
	btns.append(["Закрити (B)", _hide_panel])
	close_castle()
	_show_panel(txt, btns, "siege-tower")

func open_build() -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	dlg.build_build(self)

# ---------- підземелля: кілька кімнат поспіль ----------
var dun := {}
# ---------- таємні місця ----------
const RIDDLES := [["Що має ліжко, але не спить, і має гирло, але не говорить?", ["Ріка", "Ведмідь", "Вітер"], 0],
	["Без рук, без ніг, а ворота відчиняє.", ["Вітер", "Злодій", "Пес"], 0],
	["Чим більше з неї береш, тим більшою вона стає.", ["Яма", "Гора", "Скриня"], 0],
	["Сидить дід, у сто кожухів одягнений.", ["Цибуля", "Ведмідь", "Сніг"], 0]]
func secret_interact(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	if G.done.has(o.key):
		_show_panel("Тут уже нічого не лишилося.", [["Гаразд (A)", _hide_panel]]); return
	var t := int(R.get("t", 0))
	match o.sub:
		"ruins":
			var rd: Array = RIDDLES[G.land % RIDDLES.size()]
			var opts: Array = rd[1].duplicate(); var correct: String = opts[rd[2]]; opts.shuffle()
			var btns := []
			for op in opts:
				btns.append([op, func():
					_hide_panel(); G.clear(o.key); _refresh_markers()
					if op == correct:
						var rr := RandomNumberGenerator.new(); rr.randomize(); var iid := G.roll_item(t + 2, rr); G.give_item(iid); G.gold += 400 * (t + 1)
						item_popup(iid, "Скарб руїн"); _hint("Правильно! Плита відсувається, а за нею — скарб і %d золота." % (400 * (t + 1)))
					else: _hint("Неправильно… Руїни затихли назавжди."); _remove_obj(v)])
			_show_panel("[b][color=#5affd0]Стародавні руїни[/color][/b]\nНа кам'яній плиті вибито загадку:\n[i]«%s»[/i]\nВідповідь можна дати лише раз." % rd[0], btns, "crystal-ball")
		"magetower":
			var price := 800 * (t + 1); var xp := 1500 * (t + 1)
			_show_panel("[b][color=#5affd0]Вежа мага[/color][/b]\nСтарий маг пропонує урок мудрості: [b]+%d досвіду[/b] за [b]%d[/b] золота." % [xp, price],
				[["Навчатися", func():
					if G.gold < price: _hint("Не вистачає золота."); _hide_panel(); return
					G.gold -= price; G.clear(o.key); _hide_panel(); _hint("Маг ділиться знаннями." + G.add_exp(xp)); refresh(); _refresh_markers()], ["Пізніше (B)", _hide_panel]], "wizard-staff")
		"grave":
			var st := [["skeleton", 30 + 15 * t], ["ghost", 6 + 4 * t], ["graveknight", 4 + 3 * t]]
			_show_panel("[b][color=#5affd0]Старе кладовище[/color][/b]\nУ склепі світиться скарб, але мертві не сплять.", [["Розворушити склеп", func(): _hide_panel(); start_battle.emit(o.key, st, "%s — старе кладовище" % R.name)], ["Пізніше (B)", _hide_panel]], "death-skull")
		"shrine":
			var rid := G.relic_next()
			if rid == "":
				G.clear(o.key); G.gold += 1000; _show_panel("Святилище порожнє: усі реліквії вже відновлені. Жерці дарують 1000 золота.", [["Гаразд (A)", _hide_panel]]); refresh(); return
			_show_panel("[b][color=#5affd0]Святилище[/color][/b]\nНа вівтарі лежить уламок давньої реліквії «%s». Зберіть три — і реліквія відродиться." % G.RELICS[rid].n,
				[["Взяти уламок", func():
					_hide_panel(); G.clear(o.key); _refresh_markers(); Snd.sfx("gem")
					var m := G.relic_frag(rid); _hint(m)
					if G.relics.has(rid): _show_panel("[b][color=#ffd86a]Реліквію відновлено![/color][/b]\n" + m, [["Слава! (A)", _hide_panel]], "imperial-crown")], ["Пізніше (B)", _hide_panel]], "ankh")

func dungeon_interact(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	if G.done.has(o.key):
		_show_panel("[b][color=#b08aff]Підземелля[/color][/b]\nТут уже все розграбовано. Нові мешканці заведуться приблизно за годину часу гри.", [["Гаразд (A)", _hide_panel]], "stone-tower"); return
	_show_panel("[b][color=#b08aff]Вхід у підземелля[/color][/b]\nТемні печери з чудовиськами, пастками й найціннішими скарбами землі. Кожен поверх — нові кімнати, щоразу інші; після стража можна спуститися глибше, де вороги сильніші, а скарби цінніші. Вийти можна будь-коли.%s",
		[["Спуститися (A)", func(): _hide_panel(); _dun_start(o.key)], ["Пізніше (B)", _hide_panel]], "stone-tower")
	if int(G.stats.get("dun_best", 0)) > 0: panel_txt.text = panel_txt.text % ("\nВаш найглибший поверх: [b]%d[/b]." % int(G.stats.dun_best))
	else: panel_txt.text = panel_txt.text % ""

func _dun_start(key: String) -> void:
	dun = {"key": key, "i": 0, "rooms": _dun_gen(1), "gold": 0, "floor": 1}
	Snd.music("dark"); _dun_room()

## нове планування поверху: що глибше, то більше кімнат і рідкісніших подій
func _dun_gen(fl: int) -> Array:
	var rng := RandomNumberGenerator.new(); rng.randomize()
	var pool := ["fight", "fight", "trap", "shrine", "treasure", "rest"]
	if fl >= 2: pool += ["elite", "merchant", "fight"]
	if fl >= 3: pool += ["elite", "trap"]
	var n := mini(4 + fl, 9)
	var rooms := []
	for k in n - 1:
		var r: String = pool[rng.randi() % pool.size()]
		if k > 0 and r == rooms[k - 1] and r != "fight": r = "fight"
		if r in ["merchant", "rest", "treasure"] and rooms.has(r): r = "fight"
		rooms.append(r)
	if not rooms.has("treasure"): rooms[rng.randi() % rooms.size()] = "treasure"
	rooms.append("boss")
	return rooms

func _dun_k() -> float:
	return 1.0 + 0.35 * (int(dun.get("floor", 1)) - 1)

func _dun_st(mult: float) -> Array:
	var gk: Array = R.groups.keys()
	var rng := RandomNumberGenerator.new(); rng.randomize()
	var st := []
	for a in R.groups[gk[rng.randi() % gk.size()]].st: st.append([a[0], int(ceil(int(a[1]) * mult))])
	var cave: Array = ["cavefrog", "mushroom", "spider", "rat", "skeleton", "ghoul"]
	var ct: String = cave[rng.randi() % cave.size()]
	var hp_target := 0
	for a in st: hp_target += int(Db.U[a[0]].hp) * int(a[1])
	st.append([ct, maxi(2, int(hp_target * 0.25 / maxi(1, int(Db.U[ct].hp))))])
	return st

func _dun_room() -> void:
	var i: int = dun.i; var rooms: Array = dun.rooms
	var head := "[b][color=#b08aff]Підземелля · поверх %d · кімната %d з %d[/color][/b]\n" % [int(dun.get("floor", 1)), i + 1, rooms.size()]
	var leave := ["Вийти нагору", func(): _hide_panel(); _dun_exit(false)]
	match rooms[i]:
		"elite":
			var st3 := _dun_st(1.6 * _dun_k())
			_show_panel(head + "Елітна варта підземелля в обладунках із чорної сталі. Бій важкий, але нагорода подвійна.", [["До бою! (A)", func(): _hide_panel(); start_battle.emit(dun.key + ":dunr%d" % i, st3, "%s — елітна варта" % R.name)], ["Обійти (втрата часу)", func(): _hide_panel(); _hint("Ви обійшли варту темними ходами: " + _dun_hurt(0.06)); _dun_next()], leave], "black-knight-helm")
		"rest":
			_show_panel(head + "Тиха печера з підземним джерелом. Військо може перепочити.", [["Відпочити (A)", func(): _hide_panel(); G.fatigue = 0.0; Snd.sfx("heal"); _hint("Військо відпочило: втома минула."); _dun_next()], leave], "campfire")
		"merchant":
			var pr := 400 * (int(R.get("t", 0)) + 1) * int(dun.get("floor", 1))
			_show_panel(head + "Гном-пройдисвіт торгує всяким крамом із глибин. Пропонує таємничу скриню за [b]%d[/b] золота." % pr, [["Купити (A)", func():
				_hide_panel()
				if G.gold < pr: _hint("Не вистачає золота."); _dun_next(); return
				G.gold -= pr; var rg := RandomNumberGenerator.new(); rg.randomize(); var mi := G.roll_item(int(R.get("t", 0)) + 2 + int(dun.get("floor", 1)), rg); G.give_item(mi); item_popup(mi, "Крам гнома"); refresh(); _dun_next()], ["Пройти повз", func(): _hide_panel(); _dun_next()], leave], "dwarf-face")
		"fight":
			var st := _dun_st((1.1 + 0.15 * i) * _dun_k())
			_show_panel(head + "З темряви виповзають мешканці печер. Бою не уникнути, якщо йти далі.", [["До бою! (A)", func(): _hide_panel(); start_battle.emit(dun.key + ":dunr%d" % i, st, "%s — підземелля" % R.name)], leave], "dragon-head")
		"boss":
			var st2 := _dun_st(1.9 * _dun_k())
			_show_panel(head + "Глибинний страж охороняє скарбницю підземелля. Перемога над ним — і всі скарби ваші.", [["До бою! (A)", func(): _hide_panel(); start_battle.emit(dun.key + ":dunr%d" % i, st2, "%s — страж підземелля" % R.name)], leave], "dragon-head")
		"trap":
			var ch := mini(90, 30 + 4 * G.hero_int())
			_show_panel(head + "Коридор усіяний пастками: голки в підлозі, падаюче каміння.\nЗнешкодити (шанс %d%% — залежить від інтелекту героя) або проскочити, втративши частину війська." % ch,
				[["Знешкодити", func():
					_hide_panel()
					if randi() % 100 < ch: _hint("Пастки знешкоджено!"); Snd.sfx("lock")
					else: _hint("Пастка спрацювала: " + _dun_hurt(0.12)); Snd.sfx("hurt")
					_dun_next()], ["Проскочити", func(): _hide_panel(); _hint("Ви проскочили коридор: " + _dun_hurt(0.05)); _dun_next()], leave], "angry-eyes")
		"shrine":
			_show_panel(head + "Стародавній вівтар світиться в темряві. Можна взяти лише один дар.", [["Благословення (+2 атаки й захисту в наступному бою)", func(): _hide_panel(); G.blessing = 1; Snd.sfx("buff"); _dun_next()],
				["Сила мани (+50% мани в наступному бою)", func(): _hide_panel(); G.well_mana = 1; Snd.sfx("magic"); _dun_next()]], "crystal-ball")
		"treasure":
			var tg := 500 * (int(R.get("t", 0)) + 1)
			G.gold += tg; dun.gold = int(dun.gold) + tg
			var rng := RandomNumberGenerator.new(); rng.randomize()
			var iid := G.roll_item(int(R.get("t", 0)) + 2, rng); G.give_item(iid); Snd.sfx("coin")
			_show_panel(head + "Схованка! [b]+%d[/b] золота і річ: [b]%s[/b]." % [tg, G.item(iid).n], [["Далі (A)", func(): _hide_panel(); _dun_next()], leave], "chest")

func _dun_hurt(frac: float) -> String:
	var lost := []
	for a in G.army:
		var n := maxi(0, int(int(a[1]) * frac))
		if n > 0 and int(a[1]) - n >= 1: a[1] = int(a[1]) - n; lost.append("%s −%d" % [Db.U[a[0]].n, n])
	return ", ".join(lost) if lost.size() > 0 else "без втрат."

func _dun_next() -> void:
	dun.i = int(dun.i) + 1
	if int(dun.i) >= dun.rooms.size(): _dun_deeper.call_deferred()
	else: _dun_room.call_deferred()

func _dun_deeper() -> void:
	var fl := int(dun.get("floor", 1))
	if fl > int(G.stats.get("dun_best", 0)) and fl >= 2: G.diary_add("Пройшов %d-й поверх підземелля." % fl)
	G.stats.dun_best = maxi(int(G.stats.get("dun_best", 0)), fl)
	_show_panel("[b][color=#b08aff]Поверх %d пройдено![/color][/b]\nУниз веде ще темніша драбина. На поверсі %d вороги будуть сильнішими на третину, а скарби — ціннішими.\nЗдобуто за похід: [b]%d[/b] золота." % [fl, fl + 1, int(dun.gold)],
		[["Спуститися глибше (A)", func(): _hide_panel(); dun.floor = fl + 1; dun.i = 0; dun.rooms = _dun_gen(fl + 1); Snd.sfx("magic"); _dun_room()], ["Вийти нагору з усім (B)", func(): _hide_panel(); _dun_exit(true)]], "stairs")

func _dun_battle(res: String, survivors: Array) -> void:
	if res != "win":
		if res == "run" or survivors.size() > 0: G.army = survivors if survivors.size() > 0 else G.army
		_hint("Ви відступили з підземелля."); _dun_exit(false); return
	G.army = survivors; G.fatigue = 0.0
	var t := int(R.get("t", 0))
	var fk := _dun_k() * (2.0 if dun.rooms[int(dun.i)] == "elite" else 1.0)
	var wg := int(150 * (t + 1) * (int(dun.i) + 1) * fk); var wx := int(120 * (t + 1) * (int(dun.i) + 1) * fk)
	G.gold += wg; dun.gold = int(dun.gold) + wg
	G.stats.wins = int(G.stats.get("wins", 0)) + 1; G.stats.kills = int(G.stats.get("kills", 0)) + last_killed
	_hint("Перемога в підземеллі! +%d золота, +%d досвіду.%s%s" % [wg, wx, G.add_exp(wx), G.spirit_add(wx / 4)])
	if dun.rooms[int(dun.i)] == "boss":
		var rng := RandomNumberGenerator.new(); rng.randomize()
		var lid := G.roll_item(t + 4 + int(dun.get("floor", 1)), rng); G.give_item(lid); item_popup(lid, "Скарбниця підземелля, поверх %d" % int(dun.get("floor", 1)))
	refresh(); _dun_next()

func _dun_exit(full: bool) -> void:
	if full: G.clear(dun.key); _hint("Підземелля пройдено! Разом здобуто %d золота." % int(dun.gold)); _refresh_markers()
	dun = {}; Snd.map_music(biome); G.save(); refresh()
	for v in objs:
		if objs[v].kind == "dungeon" and G.done.has(objs[v].key) and obj_nodes.has(v): pass

# ---------- сюжетна сцена: камера облітає місце, кіношні смуги ----------
var _bars: Array = []
func cutscene(focus: Vector3, secs := 6.0) -> void:
	if not _bars.is_empty(): return
	for i in 2:
		var b := ColorRect.new(); b.color = Color.BLACK; b.size = Vector2(1280, 0); b.position = Vector2(0, 0 if i == 0 else 800); add_child(b); _bars.append(b)
		var tw := b.create_tween(); tw.tween_property(b, "size:y", 70.0, 0.6)
		if i == 1: tw.parallel().tween_property(b, "position:y", 730.0, 0.6)
	var y0 := yaw; var d0 := dist; var p0 := pitch
	var tw2 := create_tween(); tw2.set_parallel(true)
	tw2.tween_property(self, "yaw", y0 + 160.0, secs).set_trans(Tween.TRANS_SINE)
	tw2.tween_property(self, "dist", 15.0, secs * 0.5); tw2.tween_property(self, "pitch", 30.0, secs * 0.5)
	cam_focus = focus
	await tw2.finished
	cam_focus = Vector3.INF
	var tw3 := create_tween(); tw3.set_parallel(true); tw3.tween_property(self, "dist", d0, 0.8); tw3.tween_property(self, "pitch", p0, 0.8)
	for b2 in _bars:
		var t4: Tween = b2.create_tween(); t4.tween_property(b2, "modulate:a", 0.0, 0.6); t4.tween_callback(b2.queue_free)
	_bars = []

func open_arena() -> void:
	var n := G.arena + 1
	var st := arena_st(n)
	var lst := []
	for a in st: lst.append("%s ×%d" % [Db.U[a[0]].n, int(a[1])])
	_show_panel("[b][color=#e8c77a]Арена · рівень %d[/color][/b]\nНавчальні бої: військо після бою відновлюється повністю. Кожен рівень важчий; кожен 5-й дає артефакт.\nСуперник: %s\nНагорода: [b]%d[/b] золота. Найкращий результат: %d." % [n, ", ".join(lst), 300 * n, G.arena],
		[["До бою (A)", func(): _hide_panel(); close_castle(); start_battle.emit("arena:%d" % n, st, "Арена — рівень %d" % n)], ["Дуель з другом", func(): _hide_panel(); open_duel()], ["Турнір у столиці", func(): _hide_panel(); open_tourney()], ["Рейтинговий виклик", func(): _hide_panel(); open_arank()], ["Пізніше (B)", _hide_panel]], "crossed-swords")

# ---------- рейтингова арена: хвилі без перепочинку ----------
var _ar_army := []
func open_arank() -> void:
	var best := int(G.stats.get("arank", 0))
	_show_panel("[b][color=#e8c77a]Рейтинговий виклик[/color][/b]\nХвиля за хвилею без перепочинку: втрати переходять у наступний бій, а вороги щоразу сильнішають. Після виклику військо відновиться.\nВаш рекорд: [b]%d[/b] хвиль. За кожну хвилю понад рекорд — 600 золота." % best,
		[["Почати (A)", func(): _hide_panel(); close_castle(); _ar_army = G.army.duplicate(true); _arank_wave(1)], ["Пізніше (B)", _hide_panel]], "trophy")

func _arank_wave(n: int) -> void:
	var st := arena_st(maxi(1, G.arena / 2) + n * 2)
	start_battle.emit("arank:%d" % n, st, "Рейтинговий виклик — хвиля %d" % n)

# ---------- дуель з армією друга через код ----------
func army_code() -> String:
	var d := {"v": 1, "n": G.HEROES.get(G.hero_id, G.HEROES.ratybor).n, "lvl": G.lvl, "army": G.army}
	return "ZV1-" + Marshalls.utf8_to_base64(JSON.stringify(d))

func parse_code(c: String) -> Dictionary:
	c = c.strip_edges()
	if not c.begins_with("ZV1-"): return {}
	var j = JSON.parse_string(Marshalls.base64_to_utf8(c.substr(4)))
	if typeof(j) != TYPE_DICTIONARY or typeof(j.get("army")) != TYPE_ARRAY: return {}
	var st := []
	for a in j.army:
		if typeof(a) == TYPE_ARRAY and a.size() == 2 and Db.U.has(str(a[0])) and str(a[0]) not in ["gate", "tower"]: st.append([str(a[0]), clampi(int(a[1]), 1, 9999)])
	if st.is_empty(): return {}
	return {"n": str(j.get("n", "Друг")), "lvl": clampi(int(j.get("lvl", 1)), 1, 99), "st": st.slice(0, 7)}

func open_duel() -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	dlg._title("Дуель з другом")
	dlg._text("Надішліть другу код своєї армії (він уже скопійований), а його код вставте нижче — і бийтеся з його військом. Дуель навчальна: військо не гине.")
	var code := army_code(); DisplayServer.clipboard_set(code)
	var mine := LineEdit.new(); mine.text = code; mine.editable = false; mine.custom_minimum_size = Vector2(600, 36); dlg.box.add_child(mine)
	var other := LineEdit.new(); other.placeholder_text = "вставте код друга (ZV1-…)"; other.custom_minimum_size = Vector2(600, 40); dlg.box.add_child(other)
	dlg._btn("До бою з армією друга", func():
		var p := parse_code(other.text)
		if p.is_empty(): _hint("Код не розпізнано."); return
		dlg.queue_free(); close_castle()
		start_battle.emit("arena:duel", p.st, "Дуель: %s (рівень %d)" % [p.n, int(p.lvl)]))
	dlg._btn("Закрити (B)", func(): dlg.queue_free())

func arena_st(n: int) -> Array:
	var keys := Db.U.keys().filter(func(t): return int(Db.U[t].price) > 0 and not t in ["captain", "gate", "tower", "boneshot"])
	var rng := RandomNumberGenerator.new(); rng.seed = 7919 * n
	var budget := 900.0 * pow(1.28, n)
	var st := []
	for i in 3 + mini(2, n / 4):
		var t: String = keys[rng.randi() % keys.size()]
		st.append([t, maxi(1, int(budget / 4.0 / maxi(10, int(Db.U[t].price))))])
	return st

# ---------- торгівля: товари дешевші в одних землях і дорожчі в інших ----------
const GOODS := {"grain": ["Зерно", 20], "wine": ["Вино", 60], "furs": ["Хутра", 90], "iron": ["Залізо", 70], "spice": ["Прянощі", 140], "gems": ["Самоцвіти", 260]}
func good_price(g: String, land_i: int) -> int:
	var rng := RandomNumberGenerator.new(); rng.seed = hash("%s%d" % [g, land_i])
	return maxi(1, roundi(int(GOODS[g][1]) * rng.randf_range(0.6, 1.6)))

func open_trade() -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	dlg.build_trade(self)

# ---------- мандрівні боси: раз на годину гри на випадковій землі ----------
func _wboss_check() -> void:
	if G.mode == "rogue": return
	if G.play_t < G.wboss_t or G.land == G.BOSS_LAND: return
	if G.wboss_t <= 0.0: G.wboss_t = G.play_t + 1800.0; return
	G.wboss_t = G.play_t + 3600.0
	var free := []
	for v in ter:
		if passable(v) and not objs.has(v) and cube_dist(v, hero_pos) > 6 and cube_dist(v, castle) > 4: free.append(v)
	if free.is_empty(): return
	var v: Vector2i = free[randi() % free.size()]
	var t := int(R.get("t", 0))
	var bosses := [["Мандрівний велетень", [["giant", 4 + t], ["ogre", 10 + 3 * t]]], ["Король гриболюдів", [["mushroom", 12 + 4 * t], ["cavefrog", 30 + 8 * t]]],
		["Крижаний дракон-вигнанець", [["frostdragon", 1 + t / 3], ["icewolf", 20 + 6 * t]]], ["Князь вампірів", [["vampire", 8 + 3 * t], ["ghost", 20 + 6 * t]]]]
	var b: Array = bosses[randi() % bosses.size()]
	var key := "%d:wboss:%d" % [G.land, int(G.play_t)]
	objs[v] = {"kind": "foe", "wboss": true, "key": key, "qname": b[0], "st": b[1], "aggro": true, "home": v, "gold": 2000 * (t + 1), "exp": 1500 * (t + 1)}
	_spawn_obj(v)
	_hint("На землі з'явився мандрівний бос: «%s»! Він сильний, але скарби в нього щедрі." % b[0]); Snd.sfx("roar")
	if minimap: minimap.queue_redraw()

func _dlg_call(fn: String) -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	dlg.call(fn, self)

# ---------- режим фото ----------
var photo := false
var _photo_hidden: Array = []
var _photo_lbl: Label
func photo_mode(on: bool) -> void:
	photo = on
	if on:
		_photo_hidden = []
		for c in get_children():
			if c is Control and c != _photo_lbl and c.visible: c.visible = false; _photo_hidden.append(c)
	else:
		for c in _photo_hidden: if is_instance_valid(c) and c != panel: c.visible = true
		_photo_hidden = []
	if on:
		if _photo_lbl == null:
			_photo_lbl = Label.new(); _photo_lbl.position = Vector2(20, 760); _photo_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.8)); add_child(_photo_lbl)
		_photo_lbl.text = "Режим фото: Q/E і коліщатко — камера, F12 — знімок, P або Esc — вийти"; _photo_lbl.visible = true
	else:
		if _photo_lbl: _photo_lbl.visible = false
		if minimap: minimap.visible = bool(Snd.cfg.minimap)
		refresh()

func screenshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var fn := "user://screenshots/zvytyaha_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
	if _photo_lbl: _photo_lbl.visible = false
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(fn)
	if _photo_lbl and photo: _photo_lbl.visible = true
	_hint("Знімок збережено: " + ProjectSettings.globalize_path(fn)); Snd.sfx("click")

# ---------- каравани ----------
var _car_t := -1.0
func _caravan_tick() -> void:
	if G.mode == "rogue": return
	if "--pathtest" in OS.get_cmdline_user_args() or G.land == G.BOSS_LAND: return
	for v in objs.keys():
		var o: Dictionary = objs[v]
		if o.kind == "caravan" and G.play_t > float(o.until):
			if obj_nodes.has(v): obj_nodes[v].queue_free(); obj_nodes.erase(v)
			objs.erase(v)
	_gnome_tick()
	if _car_t < 0: _car_t = G.play_t + 300.0; return
	if G.play_t < _car_t: return
	_car_t = G.play_t + 600.0
	var cells := road.keys().filter(func(c): return not objs.has(c) and c != hero_pos and cube_dist(c, castle) > 3 and cube_dist(c, hero_pos) > 3)
	if cells.is_empty(): return
	var v: Vector2i = cells[randi() % cells.size()]
	var t := int(R.get("t", 0))
	objs[v] = {"kind": "caravan", "key": "%d:caravan:%d" % [G.land, int(G.play_t)], "until": G.play_t + 420.0, "home": v, "t": t}
	_spawn_obj(v)
	_hint("Дорогою їде купецький караван. Він пробуде на цій землі кілька хвилин.")
	if minimap: minimap.queue_redraw()

# ---------- мандрівний гном-торговець: раз на годину гри, на 10 хвилин ----------
var _gn_t := -1.0
var _mg_t := -1.0
func _mage_tick() -> void:
	if G.mode == "rogue": return
	if _mg_t < 0: _mg_t = G.play_t + 1800.0; return
	if G.play_t < _mg_t: return
	_mg_t = G.play_t + 3600.0
	var cells := ter.keys().filter(func(c): return passable(c) and not objs.has(c) and c != hero_pos and cube_dist(c, hero_pos) >= 3 and cube_dist(c, hero_pos) <= 6 and find_path(hero_pos, c).size() > 0)
	if cells.is_empty(): return
	var v: Vector2i = cells[randi() % cells.size()]
	var pool := []
	for sp in Db.SPELLS:
		if sp.has("rage"): continue
		if G.book.has(sp.id): continue
		pool.append(sp.id)
	pool.shuffle()
	objs[v] = {"kind": "mage", "key": "%d:mage:%d" % [G.land, int(G.play_t)], "until": G.play_t + 600.0, "home": v, "spells": pool.slice(0, 3)}
	_spawn_obj(v); Snd.sfx("magic")
	_hint("Неподалік з'явився мандрівний маг із рідкісними сувоями. Він піде за 10 хвилин гри!")
	if minimap: minimap.queue_redraw()

func mage_interact(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	var txt := "[b][color=#c8a8ff]Мандрівний маг[/color][/b]\n«Сувої з далеких веж і еліксири з мого казана. Беріть, поки я тут!» Золото: [b]%d[/b]" % G.gold
	var btns := []
	for sid in o.spells:
		var sp: Dictionary = {}
		for x in Db.SPELLS: if x.id == sid: sp = x
		if sp.is_empty() or G.book.has(sid): continue
		var pr := 200 + 90 * int(sp.cost)
		var id2: String = sid
		txt += "\n· Сувій «[b]%s[/b]» — %s · %d золота" % [sp.n, sp.ds if str(sp.ds) != "" else "бойове заклинання", pr]
		btns.append(["«%s» · %d" % [sp.n, pr], func():
			if G.gold < pr: _hint("Не вистачає золота."); return
			G.gold -= pr; G.book[id2] = true; o.spells.erase(id2); Snd.sfx("magic"); G.save(); refresh(); _hide_panel(); _hint("Заклинання «%s» записане до книги героя!" % sp.n)])
	txt += "\n· [b]Еліксир мани[/b] — +25 мани на початку наступного бою · 350 золота"
	btns.append(["Еліксир мани · 350", func():
		if G.gold < 350: _hint("Не вистачає золота."); return
		G.gold -= 350; G.well_mana += 25; Snd.sfx("magic"); G.save(); refresh(); _hide_panel(); _hint("Еліксир випито: наступний бій почнете з +25 мани.")])
	if G.blessing <= 0:
		txt += "\n· [b]Еліксир звитяги[/b] — +2 атаки й захисту всім військам на наступний бій · 500 золота"
		btns.append(["Еліксир звитяги · 500", func():
			if G.gold < 500: _hint("Не вистачає золота."); return
			G.gold -= 500; G.blessing = 1; Snd.sfx("buff"); G.save(); refresh(); _hide_panel(); _hint("Військо сповнене звитяги на наступний бій.")])
	btns.append(["Пізніше (B)", _hide_panel])
	_show_panel(txt, btns, "wizard-staff")

# ---------- сфінкс і загадки ----------
## [загадка, [варіанти], номер правильного]
const SPHINX_Q := [
	["Без рук, без ніг, а ворота відчиняє.", ["Вітер", "Сокира", "Ключник"], 0],
	["Що росте догори корінням?", ["Бурулька", "Дуб", "Цибуля"], 0],
	["Сам худий, а голова з пуд.", ["Молот", "Гриб", "Соняшник"], 0],
	["Біле поле, чорне насіння: хто вміє, той сіє.", ["Сніг і ворони", "Папір і літери", "Сіль і перець"], 1],
	["Хто вдень і вночі ходить, а з місця не сходить?", ["Годинник", "Річка", "Вартовий"], 0],
	["Що можна побачити із заплющеними очима?", ["Темряву", "Сон", "Обидва — і темряву, і сон"], 2],
	["Чим більше з неї береш, тим більшою вона стає.", ["Ріка", "Яма", "Гора"], 1],
	["Що належить тобі, а інші вживають частіше?", ["Твій меч", "Твоє ім'я", "Твій кінь"], 1],
	["Летить — мовчить, лежить — мовчить, а як помре — заревé.", ["Сніг", "Камінь", "Птах"], 0],
	["Хто має один ріг і біжить по небу?", ["Місяць", "Єдиноріг", "Комета"], 0],
	["Що легше за пір'їну, а не втримає й силач довго?", ["Подих", "Тінь", "Дим"], 0],
	["Стоїть без ніг, а всіх пускає й випускає.", ["Двері", "Міст", "Брама"], 0]]

func sphinx_interact(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	if G.done.has(o.key):
		_show_panel("[b]Сфінкс[/b]\nКам'яний вартовий мовчить: свою загадку він уже загадав.", [["Гаразд (B)", _hide_panel]], "philosopher-bust"); return
	var q: Array = SPHINX_Q[int(o.get("q", 0)) % SPHINX_Q.size()]
	var txt := "[b][color=#ffd24a]Сфінкс[/color][/b]\n«Мандрівнику! Відгадай — і забереш скарб, що я стережу. Помилишся — мої вартові вийдуть на бій.»\n\n[i]%s[/i]" % q[0]
	var btns := []
	for i in (q[1] as Array).size():
		var idx: int = i
		btns.append([str(q[1][i]), func():
			_hide_panel()
			if idx == int(q[2]):
				G.clear(o.key)
				var rr := RandomNumberGenerator.new(); rr.randomize()
				var aid := G.roll_item(mini(10, int(R.get("t", 0)) + 3), rr); G.give_item(aid)
				G.gold += int(o.gold) / 2; G.diary_add("Відгадав загадку сфінкса.")
				if obj_nodes.has(v): obj_nodes[v].queue_free(); obj_nodes.erase(v)
				objs.erase(v); Snd.jingle("victory"); G.save(); refresh()
				_hint("«Мудро!» Сфінкс розсипається на пісок, лишаючи скарб: +%d золота." % (int(o.gold) / 2))
				item_popup(aid, "Скарб сфінкса")
			else:
				_hint("«Хибна відповідь!» Вартові сфінкса виходять із піску…"); Snd.sfx("roar")
				start_battle.emit(o.key, o.st, "Вартові сфінкса")])
	_show_panel(txt, btns, "philosopher-bust")

# ---------- промисли ----------
func site_interact(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	var r: String = o.r; var pd: Dictionary = G.PROD[r]
	var pr: Dictionary = G.prod.get(o.key, {})
	var lvl := int(pr.get("lvl", 0))
	var txt := "[b][color=#8fe08a]%s[/color][/b]" % pd.n
	var btns := []
	if lvl == 0:
		var c := G.prod_cost(r, G.land, 0)
		txt += "\nТут можна збудувати промисел, що %s: [b]+%d %s кожні 5 хвилин гри[/b]. Приходити по ресурси не треба — вони надходять самі, навіть коли ви на іншій землі.\nЦіна: [b]%d[/b] золота (у вас %d)." % [pd.ds, G.prod_amount(1, r), G.RES_N[r], c, G.gold]
		btns.append(["Збудувати · %d (A)" % c, func():
			if G.gold < c: _hint("Не вистачає золота."); return
			G.gold -= c; G.prod[o.key] = {"r": r, "land": G.land, "lvl": 1}
			if G.prod_t <= 0.0 or G.prod.size() == 1: G.prod_t = G.play_t
			G.save(); _hide_panel(); _respawn_obj(v); refresh(); Snd.sfx("metal"); Snd.rumble(0.3, 0.4, 0.2)
			_hint("%s збудовано! Кожні 5 хвилин гри: +%d %s." % [pd.n, G.prod_amount(1, r), G.RES_N[r]])])
	else:
		var left := G.PROD_T - fmod(G.play_t - G.prod_t, G.PROD_T)
		txt += ", рівень %d\nДає [b]+%d %s[/b] кожні 5 хвилин гри. Наступна поставка — через %s.\nУсього промислів: %d." % [lvl, G.prod_amount(lvl, r), G.RES_N[r], G.clock_str(left), G.prod.size()]
		if lvl < G.prod_max(r):
			var c2 := G.prod_cost(r, G.land, lvl)
			txt += "\nПокращення до рівня %d: +%d %s за поставку, ціна [b]%d[/b] золота." % [lvl + 1, G.prod_amount(lvl + 1, r), G.RES_N[r], c2]
			btns.append(["Покращити · %d (A)" % c2, func():
				if G.gold < c2: _hint("Не вистачає золота."); return
				G.gold -= c2; G.prod[o.key].lvl = lvl + 1; G.save(); _hide_panel(); _respawn_obj(v); refresh(); Snd.sfx("metal")
				_hint("%s тепер рівня %d!" % [pd.n, lvl + 1])])
	btns.append(["Пізніше (B)", _hide_panel])
	_show_panel(txt, btns, str(pd.ic))

func _respawn_obj(v: Vector2i) -> void:
	if obj_nodes.has(v): obj_nodes[v].queue_free(); obj_nodes.erase(v)
	_spawn_obj(v)

func _prod_tick() -> void:
	var got := G.prod_tick()
	if got.is_empty(): return
	var parts := []
	for k in got: parts.append("%s +%d" % [G.RES_N[k], int(got[k])])
	_hint("Промисли привезли ресурси: %s." % ", ".join(parts)); Snd.sfx("coin")
	G.save(); refresh()

func _gnome_tick() -> void:
	if G.mode == "rogue": return
	_mage_tick()
	for v in objs.keys():
		if objs[v].kind in ["gnome", "mage"] and G.play_t > float(objs[v].until):
			if obj_nodes.has(v): obj_nodes[v].queue_free(); obj_nodes.erase(v)
			objs.erase(v)
	if _gn_t < 0: _gn_t = G.play_t + 1200.0; return
	if G.play_t < _gn_t: return
	_gn_t = G.play_t + 3600.0
	var cells := ter.keys().filter(func(c): return passable(c) and not objs.has(c) and c != hero_pos and cube_dist(c, hero_pos) >= 3 and cube_dist(c, hero_pos) <= 6 and find_path(hero_pos, c).size() > 0)
	if cells.is_empty(): return
	var v: Vector2i = cells[randi() % cells.size()]
	var t := int(R.get("t", 0)); var rg := RandomNumberGenerator.new(); rg.randomize()
	var goods := []
	for i in 3: goods.append(G.roll_item(t + 3, rg))
	objs[v] = {"kind": "gnome", "key": "%d:gnome:%d" % [G.land, int(G.play_t)], "until": G.play_t + 600.0, "home": v, "goods": goods}
	_spawn_obj(v); Snd.sfx("coin")
	_hint("Неподалік з'явився мандрівний гном-торговець з рідкісними речами. Він піде за 10 хвилин гри!")
	if minimap: minimap.queue_redraw()

func gnome_interact(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	var txt := "[b][color=#e8c77a]Гном-торговець[/color][/b]\n«Рідкісний крам із глибин гір! Лише сьогодні!» Золото: [b]%d[/b]" % G.gold
	var btns := []
	for id in o.goods:
		var pr := int(G.price_of(id) * 1.5)
		txt += "\n· [b]%s[/b] — %s · %d золота" % [G.item(id).n, G.ds_of(id), pr]
		var iid: String = id
		btns.append(["%s · %d" % [G.item(id).n, pr], func():
			if G.gold < pr: _hint("Не вистачає золота."); return
			G.gold -= pr; G.give_item(iid); o.goods.erase(iid); Snd.sfx("coin"); G.save(); refresh(); _hide_panel(); item_popup(iid, "Крам гнома")])
	btns.append(["Пізніше (B)", _hide_panel])
	_show_panel(txt, btns, "dwarf-face")

# ---------- блукаючі вогники вночі: скарб або пастка ----------
func wisp_interact(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	var t := int(R.get("t", 0))
	_show_panel("[b][color=#9affe0]Блукаючий вогник[/color][/b]\nЗеленкуватий вогник кличе вглиб ночі. Кажуть, він веде до скарбу… або до біди.",
		[["Піти за вогником (A)", func():
			_hide_panel()
			if obj_nodes.has(v): obj_nodes[v].queue_free(); obj_nodes.erase(v)
			var good := randf() < 0.6
			if good:
				objs.erase(v)
				var g := 500 * (t + 1); G.gold += g
				var rg := RandomNumberGenerator.new(); rg.randomize(); var iid := G.roll_item(t + 2, rg); G.give_item(iid)
				_hint("Вогник привів до старого скарбу: +%d золота!" % g); item_popup(iid, "Скарб блукаючого вогника"); refresh()
			else:
				o.kind = "wisp"; o.st = [["ghost", 12 + 5 * t], ["banshee", 2 + t]]; o.gold = 600 * (t + 1); o.exp = 400 * (t + 1); o.qname = "Пастка привидів"
				_hint("Це була пастка! З темряви виринають привиди."); start_battle.emit(o.key, o.st, "%s — пастка вогника" % R.name)],
		 ["Не йти (B)", _hide_panel]], "fairy")

func caravan_interact(v: Vector2i) -> void:
	var o: Dictionary = objs[v]
	var t := int(o.get("t", 0))
	var guards := [["xbow", 20 + 10 * t], ["pike", 30 + 12 * t], ["cav", 4 + 3 * t]]
	var bandits := [["bandit", 40 + 15 * t], ["wolf", 12 + 5 * t], ["xbow", 10 + 5 * t]]
	_show_panel("[b][color=#e8c77a]Купецький караван[/color][/b]\nВози з шовком, сіллю й зброєю. Купці бояться розбійників, що чатують на дорогах.\n[b]Охороняти[/b] — відбити напад розбійників: чесна плата й добра слава.\n[b]Пограбувати[/b] — бій з охороною каравану: багата здобич, але люди цього не забудуть.",
		[["Охороняти (A)", func():
			_hide_panel(); G.karma += 1
			o.st = bandits; o.gold = 900 * (t + 1); o.exp = 500 * (t + 1); o.qname = "Розбійники на дорозі"
			_hint("Із-за пагорба вискакують розбійники!"); start_battle.emit(o.key, bandits, "%s — захист каравану" % R.name)],
		 ["Пограбувати", func():
			_hide_panel(); G.karma -= 2
			o.st = guards; o.gold = 2200 * (t + 1); o.exp = 700 * (t + 1); o.qname = "Охорона каравану"
			start_battle.emit(o.key, guards, "%s — напад на караван" % R.name)],
		 ["Відпустити (B)", _hide_panel]], "two-coins")

# ---------- морський похід ----------
var voy := {}
func _voy_start() -> void:
	var rng := RandomNumberGenerator.new(); rng.randomize()
	var pool := ["treasure", "pirates", "merchant", "storm", "mermaid", "pirates", "wreck"]
	var isl := []
	for i in 3: isl.append(pool[rng.randi() % pool.size()])
	isl.append("fort")
	voy = {"i": 0, "isl": isl, "gold": 0}
	Snd.sfx("magic"); _voy_room()

func _voy_room() -> void:
	var i: int = voy.i; var isl: Array = voy.isl; var t := int(R.get("t", 0))
	var head := "[b][color=#7ac8ff]Морський похід · острів %d з %d[/color][/b]\n" % [i + 1, isl.size()]
	var home := ["Повернути додому", func(): _hide_panel(); _voy_end(false)]
	match isl[i]:
		"treasure":
			var g := 600 * (t + 1); G.gold += g; voy.gold = int(voy.gold) + g
			_show_panel(head + "Безлюдний острів із пальмами. Під старим деревом — закопана скриня: [b]+%d[/b] золота." % g, [["Пливти далі (A)", func(): _hide_panel(); _voy_next()], home], "chest")
		"wreck":
			var rg := RandomNumberGenerator.new(); rg.randomize(); var iid := G.roll_item(t + 2, rg); G.give_item(iid)
			_show_panel(head + "Біля рифів — уламки старого галеона. Водолази підняли річ: [b]%s[/b]." % G.item(iid).n, [["Пливти далі (A)", func(): _hide_panel(); _voy_next()], home], "sailboat")
		"pirates":
			var st := [["bandit", 30 + 14 * t], ["xbow", 15 + 7 * t], ["seaserp", 1 + t / 2]]
			_show_panel(head + "Піратська бухта! Корсари вже спускають шлюпки.", [["До бою! (A)", func(): _hide_panel(); start_battle.emit("%d:voyr%d" % [G.land, i], st, "%s — піратська бухта" % R.name)], home], "dragon-head")
		"merchant":
			var pr := 700 * (t + 1)
			_show_panel(head + "Острівне торгове містечко. Купець пропонує заморську річ за [b]%d[/b] золота." % pr, [["Купити (A)", func():
				_hide_panel()
				if G.gold >= pr:
					G.gold -= pr; var rg2 := RandomNumberGenerator.new(); rg2.randomize(); var mi := G.roll_item(t + 3, rg2); G.give_item(mi); item_popup(mi, "Заморський товар"); refresh()
				else: _hint("Не вистачає золота.")
				_voy_next()], ["Пливти далі", func(): _hide_panel(); _voy_next()], home], "two-coins")
		"storm":
			_show_panel(head + "Шторм! Хвилі кидають корабель, і частина вантажу та воїнів за бортом.", [["Перечекати (A)", func():
				_hide_panel(); _hint("Шторм минув: " + _dun_hurt(0.08)); _voy_next()], home], "lightning-storm")
		"mermaid":
			_show_panel(head + "Русалка на скелі співає пісню й дарує перлину мудрості.", [["Послухати (A)", func(): _hide_panel(); var xe := 400 * (t + 1); _hint("Мудрість русалки: +%d досвіду.%s" % [xe, G.add_exp(xe)]); refresh(); _voy_next()], home], "fairy")
		"fort":
			var st2 := [["bandit", 50 + 20 * t], ["xbow", 25 + 10 * t], ["seaserp", 2 + t], ["ogre", 2 + t]]
			_show_panel(head + "Піратський форт — серце морського розбою. У його підвалах скарбниця.", [["Штурм! (A)", func(): _hide_panel(); start_battle.emit("%d:voyr%d" % [G.land, i], st2, "%s — піратський форт" % R.name)], home], "castle")

func _voy_next() -> void:
	voy.i = int(voy.i) + 1
	if int(voy.i) >= voy.isl.size(): _voy_end(true)
	else: _voy_room.call_deferred()

func _voy_battle(res: String, survivors: Array) -> void:
	if res != "win":
		if survivors.size() > 0: G.army = survivors
		_hint("Корабель повертається додому."); _voy_end(false); return
	G.army = survivors; G.fatigue = 0.0
	var t := int(R.get("t", 0))
	var last: bool = voy.isl[int(voy.i)] == "fort"
	var wg := (2500 if last else 800) * (t + 1); var wx := (1200 if last else 500) * (t + 1)
	G.gold += wg; voy.gold = int(voy.gold) + wg
	_hint("Перемога на морі! +%d золота, +%d досвіду.%s" % [wg, wx, G.add_exp(wx)])
	if last:
		var rg := RandomNumberGenerator.new(); rg.randomize(); var lid := G.roll_item(t + 4, rg); G.give_item(lid); item_popup(lid, "Скарбниця піратського форту")
	refresh(); _voy_next()

func _voy_end(full: bool) -> void:
	G.clear("%d:voyage" % G.land)
	_hint(("Похід завершено! " if full else "Ви повернулися з походу. ") + "Разом здобуто %d золота." % int(voy.get("gold", 0)))
	voy = {}; G.save(); refresh()

# ---------- облога вашого замку ----------
var _raid_key := ""
var _raid_cell := Vector2i(-999, -999)
var _raid_until := 0.0
func _raid_tick() -> void:
	if G.mode == "rogue": return
	if "--pathtest" in OS.get_cmdline_user_args() or G.land == G.BOSS_LAND or G.lvl < 4: return
	if _raid_key != "":
		if G.play_t >= _raid_until: _raid_lost("Ви не встигли — вороги пограбували замок.")
		elif int(_raid_until - G.play_t) % 60 < 2 and not panel.visible: _hint("Замок в облозі! Лишилось %s, щоб прийти на захист." % G.clock_str(_raid_until - G.play_t))
		return
	if G.raid_t <= 0.0: G.raid_t = G.play_t + 1500.0; return
	if G.play_t < G.raid_t or busy or panel.visible: return
	start_raid()

func start_raid() -> void:
	var cell := Vector2i(-999, -999)
	for i in 6:
		var n := nbr(castle, i)
		if passable(n) and not objs.has(n) and n != hero_pos: cell = n; break
	if cell.x == -999: G.raid_t = G.play_t + 600.0; return
	var t := int(R.get("t", 0))
	var gk: Array = R.groups.keys()
	var st := []
	for a in R.groups[gk[gk.size() - 1]].st: st.append([a[0], int(ceil(int(a[1]) * 1.5))])
	_raid_key = "%d:raid:%d" % [G.land, int(G.play_t)]; _raid_cell = cell; _raid_until = G.play_t + 600.0
	objs[cell] = {"kind": "foe", "wboss": true, "raid": true, "key": _raid_key, "qname": "Облога замку", "st": st, "home": cell, "gold": 900 * (t + 1), "exp": 700 * (t + 1)}
	_spawn_obj(cell)
	Snd.sfx("roar")
	_show_panel("[b][color=#ff8a7a]Облога замку![/color][/b]\nВороже військо підійшло до стін замку «%s». Поверніться до замку протягом %s і захистіть його: ви битиметеся за стінами з брамою й вежами.\nНе встигнете — вороги пограбують скарбницю." % [R.castle, G.clock_str(600.0)],
		[["Іти до замку (A)", func(): _hide_panel(); go_to(castle)], ["Гаразд (B)", _hide_panel]], "castle")
	if minimap: minimap.queue_redraw()

func _raid_fight() -> void:
	var o: Dictionary = objs.get(_raid_cell, {})
	if o.is_empty(): _raid_clear(); return
	close_castle()
	start_battle.emit(_raid_key, o.st, "Облога замку «%s»" % R.castle)

func _raid_clear() -> void:
	if objs.has(_raid_cell) and objs[_raid_cell].get("raid", false):
		if obj_nodes.has(_raid_cell): obj_nodes[_raid_cell].queue_free(); obj_nodes.erase(_raid_cell)
		objs.erase(_raid_cell)
	_raid_key = ""; _raid_cell = Vector2i(-999, -999)
	G.raid_t = G.play_t + 2400.0
	if minimap: minimap.queue_redraw()

func _raid_after(res: String) -> void:
	_raid_clear()
	if res == "win": G.diary_add("Відбив облогу замку «%s»." % R.castle)
	if res == "win": _hint("Облогу відбито! Мешканці замку славлять свого захисника."); Snd.jingle("victory")
	elif res == "run": var loot := int(G.gold * 0.25); G.gold -= loot; _hint("Ви відступили, і вороги пограбували замок: −%d золота." % loot); refresh()

func _raid_lost(msg: String) -> void:
	var loot := int(G.gold * 0.25)
	G.gold -= loot
	_raid_clear()
	_hint("%s Втрачено %d золота." % [msg, loot]); Snd.sfx("roar"); refresh(); G.save()

# ---------- пірати ----------
func _pirates() -> void:
	var t := int(R.get("t", 0))
	var st := [["bandit", 30 + 12 * t], ["xbow", 15 + 6 * t], ["seaserp", 1 + t / 2]]
	Snd.sfx("roar")
	_show_panel("[b][color=#ff8a7a]Пірати![/color][/b]\nДо корабля підходить піратська галера. Абордаж неминучий!", [["До бою! (A)", func():
		_hide_panel(); busy_pirates = false
		var key := "%d:pirates:%d" % [G.land, int(G.play_t)]
		objs[hero_pos + Vector2i(99, 99)] = {"kind": "foe", "key": key, "qname": "Пірати", "st": st, "gold": 800 * (t + 1), "exp": 500 * (t + 1), "wboss": true}
		start_battle.emit(key, st, "%s — абордаж" % R.name)]], "sailboat")

# ---------- нічні вороги: з'являються вночі, зникають удень ----------
var _night_on := false
func _night_tick() -> void:
	if G.mode == "rogue": return
	var light := 0.5 + 0.5 * cos(fmod(G.play_t / 720.0, 1.0) * TAU)
	var night := light < 0.25
	if night == _night_on: return
	_night_on = night
	if night:
		var t := int(R.get("t", 0)); var n := 0
		var free := []
		for v in ter: if passable(v) and not objs.has(v) and cube_dist(v, hero_pos) > 4 and cube_dist(v, castle) > 4: free.append(v)
		free.shuffle()
		for v in free.slice(0, 4 if G.season() == "dzyady" else 2):
			var st := [["vampire", 4 + 2 * t], ["ghost", 10 + 4 * t]] if n == 0 else [["ghost", 12 + 4 * t], ["banshee", 2 + t]]
			objs[v] = {"kind": "foe", "night": true, "wboss": true, "key": "%d:night:%d:%d" % [G.land, int(G.play_t), n], "qname": "Нічні мари", "st": st, "aggro": true, "home": v, "gold": 400 * (t + 1) * (2 if G.season() == "dzyady" else 1), "exp": 350 * (t + 1)}
			_spawn_obj(v); n += 1
		var wc := ter.keys().filter(func(c): return passable(c) and not objs.has(c) and cube_dist(c, hero_pos) > 3)
		wc.shuffle()
		for wi in mini(2, wc.size()):
			var wv: Vector2i = wc[wi]
			objs[wv] = {"kind": "wisp", "night": true, "key": "%d:wisp:%d:%d" % [G.land, int(G.play_t), wi], "home": wv}
			_spawn_obj(wv)
		_hint("Настала ніч — з темряви виходять нічні мари й блукаючі вогники. Удень вони зникнуть.")
	else:
		for v in objs.keys():
			if objs[v].get("night", false):
				if obj_nodes.has(v): obj_nodes[v].queue_free(); obj_nodes.erase(v)
				objs.erase(v)
		_hint("Світає — нічні мари розвіялися.")
	if minimap: minimap.queue_redraw()

# ---------- турнір у столиці ----------
func tourney_st(n: int) -> Array:
	var b := arena_st(G.arena + 3 * n)
	return b

func open_tourney() -> void:
	if G.play_t < G.tourney_t and G.season() != "tourney":
		_show_panel("Наступний турнір у столиці — через %s часу гри. Титулів: %d." % [G.clock_str(G.tourney_t - G.play_t), G.titles.size()], [["Гаразд (A)", _hide_panel]], "trophy"); return
	_show_panel("[b][color=#ffd86a]Турнір у столиці[/color][/b]\nТри бої поспіль із найкращими воїнами королівства. Військо не гине, але програш — і турнір скінчено.\nНагорода: титул (+5%% золота назавжди), 5000 золота і королівський дар.", [["Записатися (A)", func():
		_hide_panel(); close_castle(); start_battle.emit("tourney:1", tourney_st(1), "Турнір у столиці — коло 1 з 3")], ["Пізніше (B)", _hide_panel]], "trophy")

# ---------- квести супутників ----------
func start_cquest(c: String) -> void:
	var lands := G.visited.keys().filter(func(l): return int(l) != G.land and int(l) != G.BOSS_LAND)
	if lands.is_empty(): lands = [G.land]
	var tl: int = int(lands[randi() % lands.size()])
	var TR: Dictionary = Db.REGS[tl]
	var tg: Array = TR.groups.keys()
	var st := []
	for a in TR.groups[tg[tg.size() - 1]].st: st.append([a[0], int(ceil(int(a[1]) * 1.4))])
	var story: Dictionary = G.CQ_STORY
	Snd.speak(G.CQ_SAY.get(c, ""))
	G.add_quest_spawn(tl, {"key": "%d:cq:%s" % [tl, c], "st": st, "resp": 0, "name": "Ворог супутника"})
	G.cquests[c] = "active:%d" % tl
	_hint("%s. Ціль — на землі «%s» (позначено ★)." % [story.get(c, "Супутник просить про допомогу"), TR.name])
	G.save()

# ---------- престижний клас ----------
func _prestige_offer() -> void:
	var k := G.prestige_ready()
	if k == "": return
	var d: Dictionary = G.PRESTIGE[k]
	_show_panel("[b][color=#ffd86a]Двадцятий рівень![/color][/b]\nВи можете стати [b]%s[/b]: %s" % [d.n, d.ds], [["Прийняти звання (A)", func(): G.prestige = k; G.save(); _hide_panel(); refresh(); _hint("Відтепер ви — %s!" % d.n); Snd.speak("Відтепер ви — %s!" % d.n); Snd.jingle("victory")], ["Пізніше (B)", _hide_panel]], "imperial-crown")

# ---------- маркери ----------
func toggle_mark(v: Vector2i) -> void:
	var lst: Array = G.marks.get(str(G.land), [])
	var key := [v.x, v.y]
	var found := -1
	for i in lst.size(): if int(lst[i][0]) == v.x and int(lst[i][1]) == v.y: found = i
	if found >= 0: lst.remove_at(found); _hint("Маркер прибрано.")
	else: lst.append(key); _hint("Маркер поставлено (видно на мінікарті).")
	G.marks[str(G.land)] = lst; _draw_marks()
	if minimap: minimap.queue_redraw()

var _mark_root: Node3D
func _draw_marks() -> void:
	if _mark_root: _mark_root.queue_free()
	_mark_root = Node3D.new(); world.add_child(_mark_root)
	for m in G.marks.get(str(G.land), []):
		var fl := _scene("props/flag_yellow.gltf").instantiate() as Node3D; bview._crisp(fl)
		fl.position = hex_pos(Vector2i(int(m[0]), int(m[1]))); fl.scale = Vector3.ONE * 1.2; _mark_root.add_child(fl)

# ---------- автохід до найближчої цілі ----------
func auto_go() -> void:
	var best := Vector2i(-1, -1); var bd := 1e9; var what := ""
	for v in objs:
		var o: Dictionary = objs[v]
		if o.has("key") and G.done.has(o.key): continue
		if not explored(v): continue
		var ok := false
		if o.kind in ["chest", "flag", "art"]: ok = true
		elif o.kind == "foe" and quest_active(o) and not o.get("guard", false) and not o.get("boss", false):
			ok = _power(foe_group(o).st) / maxf(1.0, _power(G.army)) < 0.8
		if not ok: continue
		var p := find_path(hero_pos, v)
		var d: float = float(p.size()) if p.size() > 0 else 1e9
		if d < bd: bd = d; best = v; what = o.kind
	if best.x < 0: _hint("Поблизу немає доступних скринь чи ворогів під силу."); return
	if what == "foe":
		for i in 6:
			var n := nbr(best, i)
			if passable(n) and not objs.has(n): go_to(n); _hint("Йду до ворога під силу."); return
	go_to(best); _hint("Йду до найближчої цілі.")

# ---------- порада радника ----------
func advisor() -> void:
	var tips := []
	if G.sp + G.hsp > 0: tips.append("У вас є невикористані очки навичок (%d) — відкрийте «Навички» (K)." % (G.sp + G.hsp))
	if G.prestige_ready() != "": tips.append("Ви досягли 20 рівня: можна прийняти престижне звання.")
	var ready := G.active_quests().filter(func(q): return q.state == "ready")
	if ready.size() > 0: tips.append("Квест «%s» виконано — поверніться по нагороду." % ready[0].title)
	if G.gold > 3000 and G.army.size() < G.max_stacks(): tips.append("Є золото й вільні місця в армії — найміть ще загін у замку.")
	if G.fatigue >= 60: tips.append("Армія втомлена — виграйте бій або відпочиньте в замку.")
	var weak := 0; var strong := 0
	for v in objs:
		var o: Dictionary = objs[v]
		if o.kind == "foe" and not G.done.has(o.get("key", "~")) and quest_active(o):
			var r := _power(foe_group(o).st) / maxf(1.0, _power(G.army))
			if r < 0.8: weak += 1
			elif r > 1.3: strong += 1
	if weak > 0: tips.append("На цій землі %d ворогів вам під силу — натисніть G, щоб піти до найближчого." % weak)
	elif strong > 0: tips.append("Вороги тут сильні. Прокачайтеся на попередніх землях або посильте армію.")
	var portal_open := false
	for v in objs: if objs[v].get("guard", false) and G.done.has(objs[v].key): portal_open = true
	if not portal_open: tips.append("Переможіть сторожу порталу, щоб відкрити шлях на нові землі.")
	if G.ship == false and objs.values().any(func(o): return o.kind == "harbor"): tips.append("На цій землі є пристань — корабель відкриє затонулі скарби.")
	if tips.is_empty(): tips.append("Усе йде добре! Досліджуйте землю, шукайте таємні місця й скрині.")
	_show_panel("[b][color=#e8c77a]Радник[/color][/b]\n• " + "\n• ".join(tips.slice(0, 4)), [["Дякую (A)", _hide_panel]], "beard")

func open_journal(tab := "q") -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	dlg.build_journal(self, tab)

func open_family() -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	dlg.build_family(self)

func open_comps() -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	dlg.build_comps(self)

func open_forge() -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	dlg.build_forge(self)

## йти до цілі квесту на цій землі
func goto_key(key: String) -> bool:
	for v in objs:
		if objs[v].get("key", "") == key and not G.done.has(key):
			var best := Vector2i(-1, -1); var bd := 1e9
			for i in 6:
				var n := nbr(v, i)
				if passable(n) and not objs.has(n) and cube_dist(n, hero_pos) < bd: bd = cube_dist(n, hero_pos); best = n
			if objs[v].kind in ["chest", "qchest", "qpoint", "art", "flag"]: best = v
			if best.x >= 0: go_to(best); return true
	return false

func _build_ui() -> void:
	for r in [Rect2(8, 4, 1264, 52), Rect2(996, 62, 276, 420)]:
		var pc := PanelContainer.new(); pc.position = r.position; pc.size = r.size; pc.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(pc)
	# верхня панель: назва землі і показники з іконками
	var tb_box := HBoxContainer.new(); tb_box.position = Vector2(20, 12); tb_box.size = Vector2(568, 36); tb_box.add_theme_constant_override("separation", 12)
	tb_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(tb_box)
	top_lbl = RichTextLabel.new(); top_lbl.bbcode_enabled = true; top_lbl.fit_content = true; top_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	top_lbl.add_theme_font_size_override("normal_font_size", 16); top_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_lbl.custom_minimum_size = Vector2(118, 0); top_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER; tb_box.add_child(top_lbl)
	for ch in [["gold", "two-coins", "#c89030", "Золото"], ["lead", "rally-the-troops", "#5a8a4a", "Лідерство"], ["lvl", "stars-stack", "#8a5ac8", "Рівень героя і досвід"], ["time", "stopwatch", "#5a6a8a", "Час гри (від нього залежить відродження ворогів і скринь)"]]:
		var cb := HBoxContainer.new(); cb.add_theme_constant_override("separation", 4); cb.tooltip_text = ch[3]; cb.mouse_filter = Control.MOUSE_FILTER_PASS; tb_box.add_child(cb)
		var ic := TextureRect.new(); ic.texture = Db.skill_icon(ch[1], Color(ch[2]), Color.WHITE); ic.custom_minimum_size = Vector2(28, 28)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE; cb.add_child(ic)
		var vb2 := VBoxContainer.new(); vb2.add_theme_constant_override("separation", 0); vb2.size_flags_vertical = Control.SIZE_SHRINK_CENTER; vb2.mouse_filter = Control.MOUSE_FILTER_IGNORE; cb.add_child(vb2)
		var lb := Label.new(); lb.add_theme_font_size_override("font_size", 16); lb.mouse_filter = Control.MOUSE_FILTER_IGNORE; vb2.add_child(lb)
		top_vals[ch[0]] = lb
		if ch[0] == "lvl":
			xp_bar = ProgressBar.new(); xp_bar.custom_minimum_size = Vector2(70, 6); xp_bar.show_percentage = false; xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var bgs := StyleBoxFlat.new(); bgs.bg_color = Color("#1a1420"); bgs.set_corner_radius_all(3)
			var fgs := StyleBoxFlat.new(); fgs.bg_color = Color("#b07aff"); fgs.set_corner_radius_all(3)
			xp_bar.add_theme_stylebox_override("background", bgs); xp_bar.add_theme_stylebox_override("fill", fgs); vb2.add_child(xp_bar)
	var top_btns := [["Армія (U)", open_army], ["Навички (K)", open_skills], ["Карта (M)", open_overview], ["Герой (I)", open_hero], ["Меню (Start)", open_map_menu]]
	var bx := 592.0
	for tb in top_btns:
		var w := 150.0 if tb[0].begins_with("Меню") else 112.0
		var b := Button.new(); b.text = tb[0]; b.position = Vector2(bx, 10); b.size = Vector2(w - 4, 40); b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(tb[1]); add_child(b); bx += w
		if tb[0].begins_with("Навички"): skills_btn = b
	var t := Label.new(); t.text = "Армія"; t.position = Vector2(1014, 74); t.add_theme_font_override("font", Db.font(true)); t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color("#e8c77a")); add_child(t)
	var qpc := PanelContainer.new(); qpc.position = Vector2(996, 488); qpc.size = Vector2(276, 150); qpc.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(qpc)
	var qvb := VBoxContainer.new(); qvb.mouse_filter = Control.MOUSE_FILTER_IGNORE; qpc.add_child(qvb)
	var qt := Label.new(); qt.text = "Завдання"; qt.add_theme_font_override("font", Db.font(true)); qt.add_theme_font_size_override("font_size", 20)
	qt.add_theme_color_override("font_color", Color("#e8c77a")); qvb.add_child(qt)
	quest_lbl = RichTextLabel.new(); quest_lbl.bbcode_enabled = true; quest_lbl.fit_content = true; quest_lbl.custom_minimum_size = Vector2(250, 0)
	quest_lbl.add_theme_font_size_override("normal_font_size", 14); quest_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE; qvb.add_child(quest_lbl)
	army_list = VBoxContainer.new(); army_list.position = Vector2(1010, 106); army_list.size = Vector2(252, 360); army_list.add_theme_constant_override("separation", 4)
	army_list.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(army_list)
	army_box = RichTextLabel.new(); army_box.visible = false; add_child(army_box)
	# підказки внизу: плашка, що згасає
	hint_pc = PanelContainer.new(); hint_pc.position = Vector2(14, 726); hint_pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hs := StyleBoxFlat.new(); hs.bg_color = Color(0.07, 0.05, 0.03, 0.82); hs.border_color = Color("#a8843a"); hs.set_border_width_all(1); hs.set_corner_radius_all(8)
	hs.content_margin_left = 14; hs.content_margin_right = 14; hs.content_margin_top = 8; hs.content_margin_bottom = 8; hint_pc.add_theme_stylebox_override("panel", hs)
	add_child(hint_pc)
	hint_lbl = Label.new(); hint_lbl.custom_minimum_size = Vector2(0, 0); hint_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint_lbl.add_theme_font_size_override("font_size", 17); hint_lbl.add_theme_color_override("font_color", Color("#fff6dc")); hint_pc.add_child(hint_lbl)
	hint_lbl.text = "Торкніться клітинки, щоб іти. Q/E або правий стік — обертати камеру, коліщатко — наближати."
	panel = PanelContainer.new(); panel.position = Vector2(300, 250); panel.size = Vector2(560, 220); panel.visible = false; add_child(panel)
	var phb := HBoxContainer.new(); phb.add_theme_constant_override("separation", 12); panel.add_child(phb)
	panel_pic = TextureRect.new(); panel_pic.custom_minimum_size = Vector2(84, 84); panel_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; panel_pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; panel_pic.visible = false; phb.add_child(panel_pic)
	var vb := VBoxContainer.new(); phb.add_child(vb)
	panel_txt = RichTextLabel.new(); panel_txt.bbcode_enabled = true; panel_txt.fit_content = true; panel_txt.custom_minimum_size = Vector2(520, 100)
	panel_txt.add_theme_font_size_override("normal_font_size", 18); vb.add_child(panel_txt)
	panel_btns = HFlowContainer.new(); panel_btns.add_theme_constant_override("h_separation", 10); panel_btns.add_theme_constant_override("v_separation", 8); panel_btns.custom_minimum_size = Vector2(520, 0); vb.add_child(panel_btns)

func _show_panel(txt: String, btns: Array, portrait := "") -> void:
	panel_txt.text = txt
	if not "--pathtest" in OS.get_cmdline_user_args(): Snd.speak_text(txt)
	if panel_pic:
		panel_pic.visible = portrait != ""
		if portrait != "": panel_pic.texture = Db.skill_icon(portrait, Color("#5a4428"), Color("#ffe9b0"))
	for c in panel_btns.get_children(): c.queue_free()
	for b in btns:
		var bt := Button.new(); bt.text = b[0]; bt.custom_minimum_size = Vector2(0, 46); bt.pressed.connect(b[1]); panel_btns.add_child(bt)
	panel.visible = true
	await get_tree().process_frame
	if panel_btns.get_child_count() > 0: panel_btns.get_child(0).grab_focus()

func _hide_panel() -> void:
	menu_paused = false
	panel.visible = false
	Snd.hush()

var hint_pc: PanelContainer
var panel_pic: TextureRect
var army_list: VBoxContainer
var top_vals := {}
var xp_bar: ProgressBar
var _hint_tw: Tween
func _hint(t: String) -> void:
	hint_lbl.text = t
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if t.length() > 110 else TextServer.AUTOWRAP_OFF
	hint_lbl.custom_minimum_size.x = 960 if t.length() > 110 else 0
	hint_pc.reset_size()
	hint_pc.position.y = 786 - hint_pc.get_combined_minimum_size().y
	if _hint_tw: _hint_tw.kill()
	hint_pc.modulate.a = 1.0
	_hint_tw = hint_pc.create_tween(); _hint_tw.tween_interval(maxf(6.0, t.length() * 0.06)); _hint_tw.tween_property(hint_pc, "modulate:a", 0.0, 1.2)

func _top_text() -> void:
	if skills_btn:
		var pts := G.sp + G.hsp
		skills_btn.text = "Навички (K)" if pts == 0 else "Навички ●%d" % pts
	top_lbl.text = "[b][color=#e8c77a]%s[/color][/b]" % G.land_name(G.land)
	if top_vals.is_empty(): return
	top_vals.gold.text = str(G.gold); top_vals.lead.text = str(G.lead_total())
	top_vals.lvl.text = "%d  %d/%d" % [G.lvl, G.exp, G.exp_next()]; top_vals.time.text = G.clock_str(G.play_t)
	xp_bar.max_value = G.exp_next(); xp_bar.value = G.exp

func refresh() -> void:
	_top_text()
	_quest_tracker()
	for c in army_list.get_children(): c.queue_free()
	var rows := [["__hero", 1]] + G.army
	for a in rows:
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); row.mouse_filter = Control.MOUSE_FILTER_IGNORE; army_list.add_child(row)
		var fr := PanelContainer.new(); fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fst := StyleBoxFlat.new(); fst.bg_color = Color("#22324a"); fst.border_color = Color("#5a7aa8"); fst.set_border_width_all(1); fst.set_corner_radius_all(6)
		fr.add_theme_stylebox_override("panel", fst); row.add_child(fr)
		var ic := TextureRect.new(); ic.custom_minimum_size = Vector2(40, 40); ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; fr.add_child(ic)
		var lb := RichTextLabel.new(); lb.bbcode_enabled = true; lb.fit_content = true; lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER; lb.mouse_filter = Control.MOUSE_FILTER_IGNORE; lb.add_theme_font_size_override("normal_font_size", 15); row.add_child(lb)
		if a[0] == "__hero":
			ic.texture = hero_portrait()
			lb.text = "[b][color=#a8c8ff]Герой[/color][/b]  [color=#9c917c]рівень %d[/color]%s" % [G.lvl, ("\n[color=#ffd24a]%s[/color]" % G.title_on) if G.title_on != "" else ""]
		else:
			ic.texture = Db.fig_tex(a[0], "me")
			var rk := G.rank_of(a[0])
			lb.text = "[b]%s[/b]\n[color=#d8ccb0]×%d[/color]%s" % [Db.U[a[0]].n, a[1], ("   [color=#e8c77a]ранг %s[/color]" % G.ROM[rk]) if rk > 0 else ""]
	if hl_mesh:
		_draw_hl()

func _draw_hl() -> void:
	hl_mesh.clear_surfaces()
	hl_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := []
	for v in path_preview: cells.append([v, Color(1.0, 0.86, 0.3, 0.35)])
	if hover.x >= 0: cells.append([hover, Color(1, 1, 1, 0.22)])
	if cursor_on: cells.append([cursor, Color(0.6, 0.8, 1.0, 0.45)])
	for cc in cells:
		var p := hex_pos(cc[0]) + Vector3(0, 0.06, 0)
		var pts := []
		for i in 6:
			var ang := deg_to_rad(60 * i + 30); pts.append(p + Vector3(cos(ang), 0, sin(ang)) * HR * 0.9)
		for i in 6:
			for q in [p, pts[i], pts[(i + 1) % 6]]:
				hl_mesh.surface_set_color(cc[1]); hl_mesh.surface_add_vertex(q)
	hl_mesh.surface_set_color(Color(0, 0, 0, 0)); hl_mesh.surface_add_vertex(Vector3.ZERO); hl_mesh.surface_add_vertex(Vector3.ZERO); hl_mesh.surface_add_vertex(Vector3.ZERO)
	hl_mesh.surface_end()

func pick(screen: Vector2) -> Vector2i:
	var o := cam.project_ray_origin(screen); var d := cam.project_ray_normal(screen)
	if absf(d.y) < 1e-4: return Vector2i(-1, -1)
	var w := o + d * (-o.y / d.y)
	var best := Vector2i(-1, -1); var bd := 1e9
	var cy := int(round(w.z / (1.5 * HR)))
	for r in range(cy - 2, cy + 3):
		for c in range(int(w.x / 2.0) - 2, int(w.x / 2.0) + 3):
			var v := Vector2i(c, r)
			if not inside(v): continue
			var dd := Vector2(w.x, w.z).distance_to(Vector2(hex_pos(v).x, hex_pos(v).z))
			if dd < bd: bd = dd; best = v
	return best if bd < HR else Vector2i(-1, -1)

func _gui_input(e: InputEvent) -> void:
	if not visible or castle_open() or hero_open() or overview_open() or panels_open() or popup_open() or shop_open(): return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		accept_event(); cursor_on = false
		var v := pick(e.position)
		if v.x >= 0: go_to(v)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
		dist = clampf(dist - 1.2, 9.0, 30.0)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		dist = clampf(dist + 1.2, 9.0, 30.0)
	elif e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_MIDDLE):
		yaw -= e.relative.x * 0.3; pitch = clampf(pitch + e.relative.y * 0.2, 30.0, 80.0)
	elif e is InputEventMouseMotion:
		var v := pick(e.position)
		_tip_pos = e.position
		if v != hover:
			hover = v; _preview(v); refresh(); _hover_tip(v)
			if objs.has(v) and objs[v].has("key") and G.done.has(objs[v].key):
				var r2 := resp_of(objs[v])
				if r2 > 0:
					var what: String = {"foe": "вороги", "chest": "скриня", "flag": "знак лідерства"}.get(objs[v].kind, "щось")
					_hint("Тут знову з'являться %s через %s часу гри." % [what, G.clock_str(G.time_left(objs[v].key, r2))])

func _input(e: InputEvent) -> void:
	if not visible or hero_open() or overview_open() or panels_open() or shop_open(): return
	if popup_open():
		if (e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B):
			_next_popup(); get_viewport().set_input_as_handled()
		return
	_touch(e)
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_F12: screenshot(); get_viewport().set_input_as_handled(); return
		if not panel.visible and not castle_open() and not panels_open() and not photo:
			if e.keycode == KEY_G: auto_go(); get_viewport().set_input_as_handled(); return
			if e.keycode == KEY_H: advisor(); get_viewport().set_input_as_handled(); return
			if e.keycode == KEY_Z or (e.keycode == KEY_BACKSPACE): undo_step(); get_viewport().set_input_as_handled(); return
			if e.keycode == KEY_N and (hover.x >= 0 or cursor_on): toggle_mark(hover if hover.x >= 0 else cursor); get_viewport().set_input_as_handled(); return
		if e.keycode == KEY_P and not panel.visible and not castle_open() and not panels_open(): photo_mode(not photo); get_viewport().set_input_as_handled(); return
		if photo and e.keycode == KEY_ESCAPE: photo_mode(false); get_viewport().set_input_as_handled(); return
	if e is InputEventKey and e.pressed and e.keycode in [Snd.key("army"), Snd.key("skills"), Snd.key("journal")] and not castle_open() and not panel.visible:
		if e.keycode == Snd.key("army"): open_army()
		elif e.keycode == Snd.key("skills"): open_skills()
		else: open_journal()
		get_viewport().set_input_as_handled(); return
	if ((e is InputEventKey and e.pressed and e.keycode == Snd.key("map")) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_BACK)) and not castle_open() and not panel.visible:
		open_overview(); get_viewport().set_input_as_handled(); return
	if e is InputEventKey and e.pressed and e.keycode == Snd.key("hero") and not castle_open() and not panel.visible:
		open_hero(); get_viewport().set_input_as_handled(); return
	if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER] and not castle_open() and not panel.visible:
		if e.button_index == JOY_BUTTON_LEFT_SHOULDER: open_army()
		else: open_skills()
		get_viewport().set_input_as_handled(); return
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_Y and not castle_open() and not panel.visible:
		# коротко — герой, затиснути — кругове меню (DeckUI)
		var dk := get_tree().root.find_child("DeckUI", true, false)
		if dk: dk.y_down("map")
		else: open_hero()
		get_viewport().set_input_as_handled(); return
	if castle_open():
		if (e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B):
			close_castle(); get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed:
		match Snd.canon(e.keycode):
			KEY_Q: yaw -= 15
			KEY_E: yaw += 15
			KEY_LEFT: _move_cursor("l")
			KEY_RIGHT: _move_cursor("r")
			KEY_UP: _move_cursor("u")
			KEY_DOWN: _move_cursor("d")
			KEY_ENTER, KEY_SPACE:
				if panel.visible: return
				go_to(cursor); get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				if panel.visible: _hide_panel()
				else: open_map_menu()
			KEY_F5:
				G.save(); _hint("Гру збережено (слот %d)." % (G.slot + 1))
	elif e is InputEventJoypadButton and e.pressed:
		cursor_on = true
		if panel.visible:
			if e.button_index == JOY_BUTTON_B: _hide_panel()
			return
		match e.button_index:
			JOY_BUTTON_A: get_viewport().set_input_as_handled(); go_to(cursor)
			JOY_BUTTON_START: open_map_menu()
			JOY_BUTTON_X: if not photo: auto_go()
			JOY_BUTTON_LEFT_STICK: open_journal()
			JOY_BUTTON_RIGHT_STICK: advisor()

## Godot 4.7: від'єднаний 3D-світ треба звільнити самим, інакше під час виходу він «висить»
func _exit_tree() -> void:
	if world and is_instance_valid(world) and world.get_parent() == null: world.free()
