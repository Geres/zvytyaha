extends Node3D
## 3D-сцена бою: поле з шестикутних клітинок, пейзаж, світло, загони з анімованих моделей KayKit (CC0),
## штандарти, виділення ходу, камера. Логіка бою лишається в Battle.gd.

const C := 9
const RW := 7
const HR := 1.1547          # радіус клітинки (вершина), ширина клітинки = 2
const KK := "res://assets/kaykit/"

var cam: Camera3D
var yaw := 0.0
var pitch := 54.0
var dist := 25.0
var target := Vector3.ZERO
var hl: MeshInstance3D       # виділення клітинок
var hl_mesh: ImmediateMesh
var squads := {}             # BUnit -> Dictionary
var rocks := {}
var _scenes := {}
var _pennant: Array = []
var my_col := Color("#2a4fb0")   # колір прапора героя
var my_emb := ""                 # герб героя (значок)
func set_banner(col: Color, emb: String) -> void:
	my_col = col; my_emb = emb
	if _pennant.size() > 0: _pennant[0] = _make_pennant(col.lerp(Color.WHITE, 0.55))

# ---------- побудова сцени ----------
func setup(rock_cells: Dictionary) -> void:
	rocks = rock_cells
	_env()
	_board()
	_scenery()
	cam = Camera3D.new(); cam.fov = 40; cam.h_offset = 1.9; cam.v_offset = -0.3; add_child(cam); cam.current = true
	hl_mesh = ImmediateMesh.new()
	hl = MeshInstance3D.new(); hl.mesh = hl_mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = 1
	hl.material_override = m
	hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hl)
	_pennant = [_make_pennant(Color("#8ec5f0")), _make_pennant(Color("#f0a0a8")), _make_pennant(Color("#c7a0f0"))]
	update_camera()

func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(KK + path)
	return _scenes[path]

func _crisp(n: Node) -> void:
	# палітрові текстури KayKit: без розмиття, щоб кольори не змішувались
	var ms := []; _find_all(n, "MeshInstance3D", ms)
	for mi in ms:
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m = mi.get_active_material(i)
			if m is BaseMaterial3D:
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

func _env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#5d8ac4"); sm.sky_horizon_color = Color("#f1dcb4")
	sm.ground_bottom_color = Color("#3c4a2e"); sm.ground_horizon_color = Color("#d8c8a0")
	sm.sun_angle_max = 30.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.36, 0.39, 0.46); env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR; env.tonemap_exposure = 1.0
	env.fog_enabled = true; env.fog_light_color = Color("#b8c8d8"); env.fog_density = 0.0025; env.fog_sky_affect = 0.0
	env.glow_enabled = false
	if "--plainenv" in OS.get_cmdline_user_args():
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR; env.fog_enabled = false; env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.3,0.3,0.3)
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_color = Color("#fff1d6"); sun.light_energy = 1.0
	sun.shadow_enabled = bool(Snd.cfg.shadows)
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	Snd.changed.connect(func(): if is_instance_valid(sun): sun.shadow_enabled = bool(Snd.cfg.shadows))

func hex_pos(c: int, r: int) -> Vector3:
	return Vector3((c + 0.5 * (r & 1)) * 2.0 - (C - 0.5), 0.0, r * 1.5 * HR - (RW - 1) * 0.75 * HR)

func _board() -> void:
	var tile := _scene("hex/hex_grass.gltf")
	for r in range(-4, RW + 4):
		for c in range(-5, C + 5):
			var inside := c >= 0 and r >= 0 and c < C and r < RW
			var p := hex_pos(c, r)
			var t := tile.instantiate() as Node3D
			_crisp(t)
			t.position = p + Vector3(0, 0 if inside else -0.12 + 0.0, 0)
			add_child(t)
			if inside and rocks.has("%d,%d" % [c, r]):
				var rk := _scene("nature/rock_single_%s.gltf" % ["A", "B", "C", "D"][(c * 7 + r * 3) % 4]).instantiate() as Node3D
				_crisp(rk)
				rk.position = p; rk.rotation.y = (c * 1.7 + r); rk.scale = Vector3.ONE * 2.6
				add_child(rk)

func _scenery() -> void:
	# кільце пейзажу довкола поля: ліс, пагорби, гори, табір
	var rng := RandomNumberGenerator.new(); rng.seed = 12345
	var trees := ["trees_A_medium", "trees_B_medium", "trees_A_large", "trees_B_large", "tree_single_A", "tree_single_B"]
	for r in range(-4, RW + 4):
		for c in range(-5, C + 5):
			if c >= -1 and r >= -1 and c <= C and r <= RW:
				continue
			var p := hex_pos(c, r) + Vector3(0, -0.12, 0)
			var edge := c < -3 or c > C + 2 or r < -2 or r > RW + 1
			var roll := rng.randf()
			var n := ""
			if r < -2 and roll < 0.6:
				n = ["mountain_A_grass_trees", "mountain_B_grass", "mountain_C_grass_trees", "hills_A_trees", "hills_B_trees"][rng.randi() % 5]
			elif edge and roll < 0.75:
				n = trees[rng.randi() % trees.size()]
			elif roll < 0.35:
				n = trees[rng.randi() % trees.size()]
			elif roll < 0.45:
				n = ["hill_single_A", "hill_single_B", "hills_C"][rng.randi() % 3]
			if n != "":
				var d := _scene("nature/%s.gltf" % n).instantiate() as Node3D
				_crisp(d)
				d.position = p; d.rotation.y = rng.randf() * TAU
				add_child(d)
	for pr in [["props/tent.gltf", Vector2i(-3, 2)], ["props/weaponrack.gltf", Vector2i(-2, 4)], ["props/flag_blue.gltf", Vector2i(-2, 1)],
			["props/tent.gltf", Vector2i(C + 2, 4)], ["props/flag_red.gltf", Vector2i(C + 1, 2)], ["props/barrel.gltf", Vector2i(C + 1, 5)], ["props/crate_A_big.gltf", Vector2i(-2, 6)]]:
		var o := _scene(pr[0]).instantiate() as Node3D
		_crisp(o)
		o.position = hex_pos(pr[1].x, pr[1].y) + Vector3(0, -0.12, 0)
		o.rotation.y = PI * 0.5 if pr[1].x < 0 else -PI * 0.5
		add_child(o)
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(220, 220); ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("#5f8f3a"); ground.material_override = gm
	ground.position = Vector3(0, -0.2, 0); add_child(ground)

# ---------- камера ----------
func update_camera() -> void:
	var p := deg_to_rad(pitch); var y := deg_to_rad(yaw)
	cam.position = target + Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * dist
	cam.look_at(target, Vector3.UP)

var _shake_t := 0.0
var _shake_a := 0.0
func shake(amount: float) -> void:
	_shake_a = maxf(_shake_a, amount); _shake_t = 0.3

func _process(delta: float) -> void:
	if _shake_t > 0.0 and cam:
		_shake_t -= delta
		update_camera()
		if _shake_t > 0.0:
			cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake_a * (_shake_t / 0.3)
		else: _shake_a = 0.0

func orbit(dy: float, dp := 0.0, dz := 0.0) -> void:
	yaw = fmod(yaw + dy, 360.0)
	pitch = clampf(pitch + dp, 30.0, 80.0)
	dist = clampf(dist + dz, 10.0, 36.0)
	update_camera()

func pick(screen: Vector2) -> Vector2i:
	var o := cam.project_ray_origin(screen); var d := cam.project_ray_normal(screen)
	if absf(d.y) < 1e-4:
		return Vector2i(-1, -1)
	var t := -o.y / d.y
	var w := o + d * t
	var best := Vector2i(-1, -1); var bd := 1e9
	for r in RW:
		for c in C:
			var dd := Vector2(w.x, w.z).distance_to(Vector2(hex_pos(c, r).x, hex_pos(c, r).z))
			if dd < bd:
				bd = dd; best = Vector2i(c, r)
	return best if bd < HR else Vector2i(-1, -1)

# ---------- вибір моделі для виду військ ----------
## вигляд героя залежить від спорядження: зброя, щит, шолом і плащ
func hero_spec() -> Dictionary:
	var keep := []
	var atk := "1H_Melee_Attack_Slice_Diagonal"
	var wid: String = G.eq.get("weapon", "")
	var wt := int(G.item(wid).tier) if wid != "" else 0
	if G.hclass == "mage":
		keep.append("2H_Staff" if wt >= 2 else "1H_Wand"); atk = "Spellcast_Shoot" if wt >= 2 else "1H_Melee_Attack_Stab"
		if wt < 2: keep.append("Spellbook")
	elif wt >= 3:
		keep.append("2H_Sword"); atk = "2H_Melee_Attack_Slice"
	elif wt == 2 and wid.ends_with("drake"):
		keep.append("1H_Axe")
	else:
		keep.append("1H_Sword")
	var sid: String = G.eq.get("shield", "")
	if not "2H_Sword" in keep and not "2H_Staff" in keep:
		var st := int(G.item(sid).tier) if sid != "" else 0
		keep.append(["Badge_Shield", "Round_Shield", "Rectangle_Shield", "Spike_Shield", "Spike_Shield"][clampi(st, 0, 4)])
	var show := []
	if G.eq.get("helm", "") != "": show.append("Knight_Helmet")
	if G.eq.get("cloak", "") != "": show.append("Knight_Cape")
	var tint := Color(0.8, 0.88, 1.0)
	var aid: String = G.eq.get("armor", "")
	if aid != "": tint = [Color(0.8, 0.88, 1.0), Color(0.85, 0.9, 1.0), Color(0.75, 0.85, 1.0), Color(1.0, 0.85, 0.6), Color(1.0, 0.75, 0.45)][clampi(int(G.item(aid).tier), 0, 4)]
	var file: String = G.HEROES.get(G.hero_id, G.HEROES.ratybor).file
	if file == "Rogue":
		# Богдана — жіноча модель ватажка північних дружин: бойова сокира (дворучна — на епічній зброї), теплі північні барви
		var axe := "Axe_Double" if wt >= 3 else "Axe"
		var att := [[axe, "r"]]
		if wt < 3 and G.eq.get("shield", "") != "": att.append(["Dagger", "l"])
		var sh2 := ["Rogue_Cape"] if G.eq.get("cloak", "") != "" else []
		var t2 := Color(1.0, 0.74, 0.6)
		if aid != "": t2 = t2.lerp(Color(1.0, 0.72, 0.5), 0.15 * clampi(int(G.item(aid).tier), 0, 4))
		return {"kind": "model", "file": "Rogue", "keep": [], "show": sh2, "attach": att, "idle": "Idle",
			"atk": "2H_Melee_Attack_Slice" if wt >= 3 else "1H_Melee_Attack_Chop", "n": 1, "scale": 0.72, "tint": t2}
	var tr: Dictionary = {"Barbarian": {"1H_Sword": "1H_Axe", "2H_Sword": "2H_Axe", "Badge_Shield": "Barbarian_Round_Shield", "Round_Shield": "Barbarian_Round_Shield", "Rectangle_Shield": "Barbarian_Round_Shield", "Spike_Shield": "Barbarian_Round_Shield", "Knight_Helmet": "Barbarian_Hat", "Knight_Cape": "Barbarian_Cape"},
		"Rogue_Hooded": {"1H_Sword": "Knife", "2H_Sword": "2H_Crossbow", "Badge_Shield": "Knife_Offhand", "Round_Shield": "Knife_Offhand", "Rectangle_Shield": "Knife_Offhand", "Spike_Shield": "Knife_Offhand", "Knight_Cape": "Rogue_Cape"},
		"Mage": {"1H_Sword": "1H_Wand", "2H_Sword": "2H_Staff", "Badge_Shield": "Spellbook", "Round_Shield": "Spellbook", "Rectangle_Shield": "Spellbook_open", "Spike_Shield": "Spellbook_open", "Knight_Helmet": "Mage_Hat", "Knight_Cape": "Mage_Cape"}}.get(file, {})
	for i in keep.size(): keep[i] = tr.get(keep[i], keep[i])
	for i in show.size(): show[i] = tr.get(show[i], show[i])
	if file != "Knight": tint = Color.WHITE.lerp(tint, 0.4)
	return {"kind": "model", "file": file, "keep": keep, "show": show, "idle": "Idle", "atk": atk, "n": 1, "scale": 0.72, "tint": tint}

## погода на полі бою
var _wx: Node3D
var sun: DirectionalLight3D
func set_weather(kind: String) -> void:
	if _wx: _wx.queue_free(); _wx = null
	for c in get_children():
		if c is WorldEnvironment and c.environment: c.environment.fog_enabled = false
	if sun: sun.light_energy = 1.0; sun.light_color = Color("#fff1d6")
	if kind == "": return
	if kind == "fog" or kind == "night":
		var env := get_node_or_null("WorldEnvironment") as WorldEnvironment
		if env == null:
			for c in get_children(): if c is WorldEnvironment: env = c
		if env and env.environment:
			if kind == "fog": env.environment.fog_enabled = true; env.environment.fog_density = 0.025; env.environment.fog_light_color = Color(0.7, 0.72, 0.75)
		if kind == "night" and sun: sun.light_energy = 0.4; sun.light_color = Color("#9fb4ff")
		return
	var pp := CPUParticles3D.new(); _wx = pp
	pp.amount = 300; pp.lifetime = 1.4 if kind == "rain" else 4.0
	pp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; pp.emission_box_extents = Vector3(12, 0.5, 9)
	pp.direction = Vector3(0.1, -1, 0); pp.spread = 8.0; pp.gravity = Vector3.ZERO
	pp.initial_velocity_min = 12.0 if kind == "rain" else 1.5; pp.initial_velocity_max = 15.0 if kind == "rain" else 2.2
	var qm := QuadMesh.new(); qm.size = Vector2(0.04, 0.6) if kind == "rain" else Vector2(0.1, 0.1)
	var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.albedo_color = Color(0.7, 0.8, 1.0, 0.5) if kind == "rain" else Color(1, 1, 1, 0.9)
	mt.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if kind == "rain" else BaseMaterial3D.BILLBOARD_PARTICLES
	qm.material = mt; pp.mesh = qm; pp.position = Vector3(8, 9, 6); add_child(pp)

func reset_weather() -> void:
	set_weather("")
	for c in get_children():
		if c is WorldEnvironment and c.environment: c.environment.fog_enabled = false
	if sun: sun.light_energy = 1.0; sun.light_color = Color("#fff1d6")

func _model(t: String) -> Dictionary:
	if Db.ALIAS.has(t):
		var sp0: Dictionary = _model(str(Db.ALIAS[t][0])).duplicate()
		var own: Color = sp0.get("tint", Color.WHITE)
		sp0.tint = Color(str(Db.ALIAS[t][1]))
		if bool(sp0.get("gray", false)) and int(Db.U.get(t, {}).get("stage", 0)) > 0: sp0.tint = own.lerp(sp0.tint, 0.35)   # еволюція дракона лишається свого кольору
		if t in ["bonedragon", "rgb_bonedragon"]: sp0.gray = true
		if bool(Db.U.get(t, {}).get("rgboss", false)):   # бос забігу: один, удвічі більший за звичайного, з вогняним кільцем
			sp0 = _model(t.substr(4)).duplicate()   # рідна модель і кольори загону-основи
			sp0.n = 1; sp0.evo = true; sp0.evo3 = true
			if sp0.has("len"): sp0.len = clampf(float(sp0.len) * 1.6, 2.6, 3.8)
			elif sp0.has("scale"): sp0.scale = clampf(float(sp0.scale) * 1.7, 0.9, 1.3)
			return sp0
		if t in ["porcupine", "porcupine_king"]: sp0.quills = true; sp0.tint = Color.WHITE
		if t in ["porcupine_king", "wolf_alpha", "eagle_storm", "bear_great"]:
			sp0.len = float(sp0.get("len", 1.45)) * 1.3; sp0.evo = true   # еволюціонований звір — більший і з золотим сяйвом
		if t == "porcupine_king": sp0.qgold = true
		var stg := int(Db.U.get(t, {}).get("stage", 0))
		if stg >= 2:   # елітний/легендарний загін: більший і з золотим сяйвом
			sp0.evo = true; sp0.evo3 = stg == 3
			if sp0.has("len"): sp0.len = float(sp0.len) * (1.15 if stg == 2 else 1.25)
			if sp0.has("scale"): sp0.scale = float(sp0.scale) * (1.12 if stg == 2 else 1.2)
		elif stg == 1 and sp0.has("scale"): sp0.scale = float(sp0.scale) * 1.05
		return sp0
	var u: Dictionary = Db.U[t]
	var arch: String = u.get("arch", "man")
	var opt: Dictionary = u.get("opt", {})
	var wpn: String = u.get("wpn", "")
	var ab: Array = u.ab
	var res := {"kind": "sprite"}
	if t == "captain":
		return hero_spec()
	if MONSTERS.has(t):
		var mo: Array = MONSTERS[t]
		var fl: bool = mo.size() > 4 and mo[4]
		return {"kind": "model", "beast": true, "path": MON + mo[0] + ".gltf", "tint": Color(DRAGON_C[t]) if DRAGON_C.has(t) else (Color(mo[1]) if mo[1] != "" else Color.WHITE), "mats": {}, "gray": DRAGON_C.has(t),
			"len": mo[2], "n": mo[3], "fly": fl, "idle": "Idle", "atk": "Attack", "scale": clampf(mo[2] * 0.4, 0.35, 1.0), "upright": true, "bow": t in BOW_MONSTERS}
	if EXTRA.has(t):
		var e: Dictionary = EXTRA[t]
		var c2: String = e.cls
		return {"kind": "model", "beast": true, "path": e.path, "tint": Color(e.tint) if e.has("tint") else Color.WHITE, "mats": e.get("mats", {}),
			"gray": e.get("gray", false), "len": e.get("len", {"s": 0.85, "m": 1.45, "b": 1.85, "h": 2.7, "x": 3.3}[c2]), "n": e.get("n", {"s": 3, "m": 2, "b": 2, "h": 1, "x": 1}[c2]),
			"fly": e.get("fly", false), "idle": "Flying" if e.get("fly", false) else "Idle", "atk": "Attack", "scale": {"s": 0.35, "m": 0.45, "b": 0.6, "h": 0.8, "x": 0.95}[c2]}
	if GHOSTS.has(t):
		var g: Array = GHOSTS[t]
		return {"kind": "model", "file": g[0], "weapon": g[1], "keep": [], "idle": "Idle", "atk": g[2], "n": 2, "scale": 0.5, "tint": Color.WHITE, "ghost": Color(g[3])}
	if t == "boneshot":
		return {"kind": "model", "file": "Skeleton_Rogue", "keep": [], "attach": [["Bow_Evil", "l"]], "idle": "1H_Ranged_Aiming", "atk": "1H_Ranged_Shoot",
			"n": 3, "scale": 0.5, "tint": Color("#b8ffb0")}
	if Db.LOOKS.has(t):
		var lk: Dictionary = Db.LOOKS[t]
		var o2: Dictionary = u.get("opt", {})
		var sp := {"kind": "model", "file": lk.base, "keep": lk.keep, "show": lk.show, "attach": lk.attach, "utex": lk.tex, "idle": lk.idle, "atk": lk.atk,
			"scale": lk.scale, "tint": Color.WHITE, "n": 1 if o2.get("huge", false) else (2 if o2.get("big", false) or arch == "rider" else 3)}
		if lk.has("mount"):
			sp.mount = lk.mount; sp.scale = 0.42; sp.atk = "Attack"
		return sp
	if t in ["gate", "tower"]:
		return {"kind": "model", "struct": t, "idle": "", "atk": "", "n": 1, "scale": 1.0, "tint": Color.WHITE}
	if t in ["ballista", "flamecannon"]:
		return {"kind": "model", "siege": t, "idle": "", "atk": "", "n": 1, "scale": 0.6, "tint": Color.WHITE}
	if BEASTS.has(t):
		var b: Array = BEASTS[t]
		var cls: String = b[2] if b.size() > 2 else "m"
		return {"kind": "model", "beast": true, "path": "res://assets/quaternius/%s.glb" % b[0], "tint": Color(b[1]) if b[1] != "" else Color.WHITE,
			"len": {"s": 0.85, "m": 1.45, "b": 1.85, "h": 2.7, "x": 3.3}[cls], "n": {"s": 3, "m": 2, "b": 2, "h": 1, "x": 1}[cls],
			"fly": b.size() > 3 and b[3] == "fly", "idle": "Idle", "atk": "Attack", "scale": {"s": 0.35, "m": 0.45, "b": 0.6, "h": 0.8, "x": 0.95}[cls]}
	if arch != "man" and arch != "rider":
		return res
	var tint := Color.WHITE.lerp(Color(u.get("col", "#888888")), 0.38)
	var sc := 0.52
	if opt.get("short", false) or opt.get("small", false): sc = 0.42
	if opt.get("big", false): sc = 0.6
	if opt.get("huge", false): sc = 0.8
	if arch == "rider": sc = 0.6
	var n := 1 if opt.get("huge", false) else (2 if opt.get("big", false) or arch == "rider" else 3)
	var shots := int(u.shots) > 0
	var magic := ab.has("magic") or ab.has("healer") or wpn == "staff"
	if u.race == "undead":
		if magic:
			res = {"file": "Skeleton_Mage", "weapon": "Skeleton_Staff", "atk": "Spellcast_Shoot"}
		elif shots:
			res = {"file": "Skeleton_Rogue", "weapon": "Skeleton_Crossbow", "atk": "2H_Ranged_Shoot"}
		elif int(u.hp) >= 40:
			res = {"file": "Skeleton_Warrior", "weapon": "Skeleton_Axe", "atk": "1H_Melee_Attack_Chop"}
		else:
			res = {"file": "Skeleton_Minion", "weapon": "Skeleton_Blade", "atk": "1H_Melee_Attack_Slice_Diagonal"}
		res.keep = []; res.idle = "Idle"
	elif magic:
		var staff := wpn == "staff" or ab.has("healer")
		res = {"file": "Mage", "keep": ["2H_Staff"] if staff else ["1H_Wand", "Spellbook"], "idle": "Idle", "atk": "Spellcast_Shoot"}
	elif shots:
		res = {"file": "Rogue_Hooded", "keep": ["2H_Crossbow"], "idle": "2H_Ranged_Aiming", "atk": "2H_Ranged_Shoot"}
	elif wpn in ["axe", "club", "hammer"] or ab.has("rage") or ab.has("cleave"):
		if ab.has("twice"):
			res = {"file": "Barbarian", "keep": ["1H_Axe", "1H_Axe_Offhand"], "idle": "Idle", "atk": "Dualwield_Melee_Attack_Chop"}
		elif ab.has("cleave") or opt.get("huge", false) or opt.get("big", false):
			res = {"file": "Barbarian", "keep": ["2H_Axe"], "idle": "2H_Melee_Idle", "atk": "2H_Melee_Attack_Chop"}
		else:
			res = {"file": "Barbarian", "keep": ["1H_Axe", "Barbarian_Round_Shield"], "idle": "Idle", "atk": "1H_Melee_Attack_Chop"}
	elif wpn == "dagger" or ab.has("evade"):
		res = {"file": "Rogue", "keep": ["Knife", "Knife_Offhand"], "idle": "Idle", "atk": "Dualwield_Melee_Attack_Stab"}
	else:
		var sh := "Round_Shield" if not opt.get("gold", false) else "Badge_Shield"
		if ab.has("shieldwall"): sh = "Rectangle_Shield"
		res = {"file": "Knight", "keep": ["1H_Sword", sh], "idle": "Idle", "atk": "1H_Melee_Attack_Slice_Diagonal"}
	res.kind = "model"; res.n = n; res.scale = sc; res.tint = tint
	return res

# звірі й чудовиська (Quaternius, CC0): модель, відтінок, розмір (s/m/b/h/x), «fly» — у повітрі
const BEASTS := {
	"wolf": ["Wolf", ""], "icewolf": ["Wolf", "#c8dcff"], "hound": ["Wolf", "#ff8a6a"], "cerberus": ["Wolf", "#c04a30", "b"],
	"panther": ["Fox", "#3a3440"], "bear": ["Husky", "#8a5a34", "b"], "boar": ["Bull", "#c09070", "m"],
	"unicorn": ["Horse_White", "", "b"], "pegasus": ["Horse_White", "#e8f0ff", "b"], "nightmare": ["Horse", "#4a2a30", "b"],
	"mammoth": ["Bull", "#e0b080", "h"], "rhino": ["Triceratops", "#9a9a9a", "b"], "raptor": ["Velociraptor", "", "m"],
	"snapper": ["Stegosaurus", "#7a9a5a", "b"], "hydra": ["Apatosaurus", "#4a8a5a", "h"],
	"basilisk": ["Snake_angry", "#8a9a4a", "b"], "seaserp": ["Snake", "#4a7ab0", "h"], "emeraldwyrm": ["Snake", "#3aa86a", "h"],
	"spider": ["Spider", "", "m"], "scorp": ["Spider", "#c8803a", "m"], "giantbee": ["Wasp", "", "s", "fly"], "rat": ["Rat", "", "s"],
	"drake": ["Trex", "#d0603a", "b"], "wyvern": ["Trex", "#6a9a4a", "b"], "greendragon": ["Trex", "#4aa04a", "x"],
	"reddragon": ["Trex", "#d04030", "x"], "golddragon": ["Trex", "#e0b040", "x"], "dragon": ["Trex", "#3a3a48", "x"],
	"frostdragon": ["Trex", "#a8d0ff", "x"], "bonedragon": ["Trex", "#e8e0c8", "x"],
}
# інші створіння (каталог CC0 oosawak/cc0-monsters): кольори задаємо за назвами матеріалів
const EXTRA := {
	"eagle": {"path": "res://assets/cc0/eagle.glb", "cls": "m", "fly": true, "mats": {"Wings": "#6a4a2a", "Head": "#f2efe6", "Beak": "#e8b830", "Claws": "#e8b830"}},
	"roc": {"path": "res://assets/cc0/eagle.glb", "cls": "h", "fly": true, "mats": {"Wings": "#8a5a32", "Head": "#d8a868", "Beak": "#e8b830", "Claws": "#6a5a40"}},
	"griffin": {"path": "res://assets/cc0/eagle.glb", "cls": "b", "fly": true, "mats": {"Wings": "#c8a048", "Head": "#f4ecd8", "Beak": "#e8b830", "Claws": "#8a6a3a"}},
	"bat": {"path": "res://assets/cc0/bat.glb", "cls": "s", "fly": true, "mats": {"Texture": "#4a3848"}},
	"ent": {"path": "res://assets/cc0/forest_monster.glb", "cls": "h", "mats": {"Monster": "#6a4a2c", "Tree": "#3a7a34"}},
	"treant": {"path": "res://assets/cc0/forest_monster.glb", "cls": "b", "mats": {"Monster": "#8a6a3c", "Tree": "#5a9a3a"}},
	"drake": {"path": "res://assets/cc0/lowpoly_dragon.glb", "cls": "b", "fly": true, "gray": true, "tint": "#e07040"},
	"wyvern": {"path": "res://assets/cc0/lowpoly_dragon.glb", "cls": "b", "fly": true, "gray": true, "tint": "#7aa84a"},
	"greendragon": {"path": "res://assets/cc0/lowpoly_dragon.glb", "cls": "x", "fly": true, "gray": true, "tint": "#4ab04a"},
	"reddragon": {"path": "res://assets/cc0/lowpoly_dragon.glb", "cls": "x", "fly": true},
	"golddragon": {"path": "res://assets/cc0/lowpoly_dragon.glb", "cls": "x", "fly": true, "gray": true, "tint": "#f0c040"},
	"dragon": {"path": "res://assets/cc0/lowpoly_dragon.glb", "cls": "x", "fly": true, "gray": true, "tint": "#4a4458"},
	"frostdragon": {"path": "res://assets/cc0/lowpoly_dragon.glb", "cls": "x", "fly": true, "gray": true, "tint": "#b0d8ff"},
	"bonedragon": {"path": "res://assets/cc0/lowpoly_dragon.glb", "cls": "x", "fly": true, "gray": true, "tint": "#ece4cc"},
}
# орки, демони, ящери, велетні — Quaternius Ultimate Monsters (CC0); len — зріст фігури
const MON := "res://assets/monsters/"
## монстри-стрільці: замість палиці — лук у лівій руці й сагайдак за спиною
const BOW_MONSTERS := ["goblinarch"]
## кольори драконів: модель одна (руда), тому текстура знебарвлюється й фарбується
const DRAGON_C := {"greendragon": "#4ab04a", "reddragon": "#d04030", "golddragon": "#f0b830", "dragon": "#4a4458", "frostdragon": "#8ac4ff", "bonedragon": "#ece4cc", "wyvern": "#7aa84a"}
const MONSTERS := {
	"goblin": ["Orc", "#c8ff9a", 0.8, 3], "goblinarch": ["Orc", "#d8ffb0", 0.8, 3], "grunt": ["Orc", "", 1.0, 3], "orcbow": ["Orc", "#e0f0c0", 1.0, 3],
	"orc": ["Orc", "", 1.2, 2], "orcchamp": ["Orc_Skull", "", 1.3, 2], "warlord": ["Orc_Skull", "#ffd0a0", 1.45, 2], "orcshaman": ["Tribal", "", 1.1, 2],
	"troll": ["Yeti", "#8ab070", 2.0, 1], "ogre": ["Orc_Skull", "#e0b890", 1.9, 1], "cyclops": ["Yeti", "#d8b080", 2.1, 1],
	"demon": ["Demon", "", 1.9, 1], "pitlord": ["Demon", "#a04040", 2.4, 1], "archdevil": ["BlueDemon", "#d05050", 2.5, 1], "lemure": ["Demon", "#ffb090", 0.8, 3],
	"fiend": ["Demon", "", 1.3, 2], "shadowdemon": ["BlueDemon", "#a070c0", 1.3, 2], "succubus": ["BlueDemon", "#ffb0d0", 1.2, 2], "hellcaster": ["Demon", "#ffa070", 1.25, 2],
	"lizard": ["Dino", "", 1.2, 2], "lizthrow": ["Dino", "#d0f0c0", 1.15, 2], "hatchling": ["Dino", "#d0ffd0", 0.8, 3], "naga": ["Dino", "#80d0d0", 1.5, 2],
	"lizmage": ["Frog", "", 1.15, 2], "swampwitch": ["Frog", "#c0e080", 1.15, 2],
	"yeti": ["Yeti", "", 1.8, 1], "giant": ["Yeti", "#b0d8ff", 2.3, 1], "frostgiant": ["Yeti", "#90c0ff", 2.6, 1],
	"imp": ["Fly_Demon", "", 0.9, 3, true], "dragonkin": ["Fly_Dragon_Evolved", "", 1.3, 2, true],
	"mushroom": ["MushroomKing", "#e0c8ff", 1.0, 2, false], "cavefrog": ["Frog", "#a8d8a0", 0.6, 3, false],
	# дракони з анімацією крил (Quaternius Ultimate Monsters, CC0)
	"drake": ["Fly_Dragon", "#ffb890", 1.15, 2, true], "wyvern": ["Fly_Dragon", "#c8e890", 1.45, 1, true],
	"greendragon": ["Fly_Dragon_Evolved", "#a8f0a0", 1.9, 1, true], "reddragon": ["Fly_Dragon_Evolved", "#ff9a80", 1.9, 1, true],
	"golddragon": ["Fly_Dragon_Evolved", "#ffe090", 1.9, 1, true], "dragon": ["Fly_Dragon_Evolved", "#8a8098", 1.9, 1, true],
	"frostdragon": ["Fly_Dragon_Evolved", "#c8e4ff", 1.9, 1, true], "bonedragon": ["Fly_Dragon_Evolved", "#f0e8d8", 1.9, 1, true],
}

# привиди: скелети KayKit, напівпрозорі й світні
const GHOSTS := {"ghost": ["Skeleton_Minion", "Skeleton_Blade", "1H_Melee_Attack_Slice_Diagonal", "#9ad8ff"],
	"banshee": ["Skeleton_Mage", "Skeleton_Staff", "Spellcast_Shoot", "#b8ffd0"], "wraith": ["Skeleton_Warrior", "Skeleton_Axe", "1H_Melee_Attack_Chop", "#a088d8"]}

var _gray_cache := {}
var _utex_mats := {}
func _gray_tex(t: Texture2D) -> Texture2D:
	if not _gray_cache.has(t):
		var im := t.get_image()
		if im.is_compressed(): im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		for y in im.get_height():
			for x in im.get_width():
				var c := im.get_pixel(x, y); var l := c.r * 0.35 + c.g * 0.45 + c.b * 0.2
				l = clampf(0.25 + l * 1.1, 0.0, 1.0)
				im.set_pixel(x, y, Color(l, l, l, c.a))
		_gray_cache[t] = ImageTexture.create_from_image(im)
	return _gray_cache[t]

# облогові машини з простих фігур
func _siege(kind: String) -> Node3D:
	var root := Node3D.new()
	var wood := StandardMaterial3D.new(); wood.albedo_color = Color("#8a5a32")
	var dark := StandardMaterial3D.new(); dark.albedo_color = Color("#5a3a22")
	var iron := StandardMaterial3D.new(); iron.albedo_color = Color("#4a4a52"); iron.metallic = 0.6; iron.roughness = 0.4
	var body := Node3D.new(); body.name = "Body"; root.add_child(body)
	var add := func(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, parent: Node3D = body) -> MeshInstance3D:
		var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat; mi.position = pos; mi.rotation_degrees = rot; parent.add_child(mi); return mi
	var base := BoxMesh.new(); base.size = Vector3(0.7, 0.14, 1.2)
	add.call(base, wood, Vector3(0, 0.32, 0))
	for sx in [-0.42, 0.42]:
		for sz in [-0.4, 0.4]:
			var wh := CylinderMesh.new(); wh.top_radius = 0.22; wh.bottom_radius = 0.22; wh.height = 0.08
			add.call(wh, dark, Vector3(sx, 0.22, sz), Vector3(0, 0, 90))
	if kind == "ballista":
		var stock := BoxMesh.new(); stock.size = Vector3(0.14, 0.12, 1.3)
		add.call(stock, dark, Vector3(0, 0.55, 0.05), Vector3(-12, 0, 0))
		var post := BoxMesh.new(); post.size = Vector3(0.12, 0.3, 0.12)
		add.call(post, wood, Vector3(0, 0.45, -0.1))
		for sd in [-1, 1]:
			var arm := BoxMesh.new(); arm.size = Vector3(0.62, 0.07, 0.07)
			add.call(arm, wood, Vector3(sd * 0.32, 0.66, 0.5), Vector3(0, sd * 28, 0))
		var bolt := CylinderMesh.new(); bolt.top_radius = 0.025; bolt.bottom_radius = 0.025; bolt.height = 1.0
		add.call(bolt, iron, Vector3(0, 0.66, 0.2), Vector3(90, 0, 0))
	else:
		var barrel := CylinderMesh.new(); barrel.top_radius = 0.16; barrel.bottom_radius = 0.22; barrel.height = 1.1
		add.call(barrel, iron, Vector3(0, 0.62, 0.15), Vector3(78, 0, 0))
		var ring := TorusMesh.new(); ring.inner_radius = 0.14; ring.outer_radius = 0.22
		var fire := StandardMaterial3D.new(); fire.albedo_color = Color("#ff7a20"); fire.emission_enabled = true; fire.emission = Color("#ff5a10"); fire.emission_energy_multiplier = 2.0
		add.call(ring, fire, Vector3(0, 0.74, 0.69), Vector3(78, 0, 0))
		var tank := CylinderMesh.new(); tank.top_radius = 0.18; tank.bottom_radius = 0.18; tank.height = 0.4
		add.call(tank, dark, Vector3(0, 0.55, -0.42))
	return root

# які кліпи шукати у звірів замість кліпів KayKit
const ANIM_ALT := {"Idle": ["Idle", "Flying_Idle", "Flying"], "Running_A": ["Gallop", "Run", "Fast_Flying", "Walk", "Flying"], "Walking_A": ["Walk", "Run", "Flying"],
	"Attack": ["Attack", "Attack_Headbutt", "Attack_Kick", "Bite_Front", "Weapon", "Punch", "Headbutt"], "Death_A": ["Death", "Dying", "Die"], "Hit_A": ["Idle_HitReact_Left", "HitReact", "HitReact", "HitRecieve", "Jump"],
	"Cheer": ["Jump_ToIdle", "Jump_toIdle", "Yes", "Wave", "Jump", "Attack"], "Eating": ["Eating", "Idle"], "Flying": ["Flying", "fly", "Flying_Idle", "Idle"]}

func _beast(spec: Dictionary) -> Node3D:
	var holder := Node3D.new()
	var inst := (load(spec.path) as PackedScene).instantiate() as Node3D
	holder.add_child(inst)
	var meshes := []; _find_all(inst, "MeshInstance3D", meshes)
	# розмір: беремо розмах кісток скелета (надійніше за межі сітки зі скіном)
	var box := AABB(); var first := true
	var sks := []; _find_all(inst, "Skeleton3D", sks)
	for sk in sks:
		var xf := Transform3D()
		var n: Node = sk
		while n != null and n != holder:
			if n is Node3D: xf = (n as Node3D).transform * xf
			n = n.get_parent()
		for bi in sk.get_bone_count():
			var bn: String = sk.get_bone_name(bi)
			if bn.find("Pole") >= 0 or bn.begins_with("IK") or bn.begins_with("FF") or bn.begins_with("Tail") or bn == "root" or bn.find("Wing") >= 0:
				continue
			var pt: Vector3 = xf * sk.get_bone_global_rest(bi).origin
			if first: box = AABB(pt, Vector3.ZERO); first = false
			else: box = box.expand(pt)
	if first:
		for mi in meshes:
			var xf2 := Transform3D()
			var n2: Node = mi
			while n2 != null and n2 != holder:
				if n2 is Node3D: xf2 = (n2 as Node3D).transform * xf2
				n2 = n2.get_parent()
			box = (xf2 * mi.get_aabb()) if first else box.merge(xf2 * mi.get_aabb()); first = false
	var longest := maxf(box.size.x, maxf(box.size.z, box.size.y * 0.8))
	if spec.get("upright", false): longest = box.size.y
	var k: float = spec.len * 0.8 / maxf(0.001, longest)   # кістки трохи коротші за саме тіло
	inst.scale = inst.scale * k
	inst.position.y = (0.9 if spec.fly else 0.0)
	holder.set_meta("box", box.size * k)
	if spec.fly:
		var y0 := inst.position.y
		var bt := inst.create_tween().set_loops()
		bt.tween_property(inst, "position:y", y0 + 0.18, 1.0 + randf() * 0.4).set_trans(Tween.TRANS_SINE)
		bt.tween_property(inst, "position:y", y0, 1.0 + randf() * 0.4).set_trans(Tween.TRANS_SINE)
	var mats: Dictionary = spec.get("mats", {})
	for mi in meshes:
		for si in mi.mesh.get_surface_count():
			var mat = mi.get_active_material(si)
			if mat is StandardMaterial3D and (mats.size() > 0 or spec.get("gray", false)):
				var m3: StandardMaterial3D = mat.duplicate()
				var nm3 := String(mat.resource_name)
				if mats.has(nm3): m3.albedo_color = Color(mats[nm3])
				if spec.get("gray", false) and m3.albedo_texture:
					m3.albedo_texture = _gray_tex(m3.albedo_texture); m3.albedo_color = spec.tint * 1.25
				mi.set_surface_override_material(si, m3)
				continue
			if mat is StandardMaterial3D and spec.tint != Color.WHITE:
				var nm: String = String(mat.resource_name).to_lower()
				if nm.find("eye") >= 0 or nm.find("nose") >= 0 or nm.find("hoove") >= 0 or nm.find("black") >= 0: continue
				var m2: StandardMaterial3D = mat.duplicate()
				m2.albedo_color = (m2.albedo_color * spec.tint * 1.15).lerp(spec.tint, 0.55)
				mi.set_surface_override_material(si, m2)
	if spec.get("quills", false):
		_porcupine(holder, meshes, box, k, inst.position, bool(spec.get("qgold", false)))
	if spec.get("bow", false):
		_give_bow(inst, meshes)
	if spec.get("evo", false):
		# золоте сяйво під еволюціонованим звіром
		var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.42; tm.outer_radius = 0.5; ring.mesh = tm
		var rm := StandardMaterial3D.new(); rm.albedo_color = Color("#ffd24a"); rm.emission_enabled = true; rm.emission = Color("#ffb020"); rm.emission_energy_multiplier = 1.6
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; tm.material = rm
		ring.position.y = 0.05; holder.add_child(ring)
	return holder

# ---------- лук і сагайдак для монстрів-стрільців (Quaternius, CC0) ----------
var BOW_XF := {"bone": "LowerArm.L", "pos": Vector3(0, 0.6, 0.05), "rot": Vector3(0, 90, 0), "scale": 1.1}
func _give_bow(inst: Node3D, meshes: Array) -> void:
	for mi in meshes:
		if String(mi.name).ends_with("_Weapon"): mi.visible = false
	var sks := []; _find_all(inst, "Skeleton3D", sks)
	if sks.is_empty(): return
	var sk: Skeleton3D = sks[0]
	if sk.find_bone(BOW_XF.bone) < 0: return
	var ba := BoneAttachment3D.new(); ba.bone_name = BOW_XF.bone; sk.add_child(ba)
	var bow := (load("res://assets/quaternius/weapons/Bow_Wooden.glb") as PackedScene).instantiate() as Node3D
	bow.position = BOW_XF.pos; bow.rotation_degrees = BOW_XF.rot; bow.scale = Vector3.ONE * float(BOW_XF.scale)
	ba.add_child(bow)
	# сагайдак зі стрілами за спиною
	if sk.find_bone("Torso") >= 0:
		var bt := BoneAttachment3D.new(); bt.bone_name = "Torso"; sk.add_child(bt)
		var q := Node3D.new(); q.position = Vector3(0.25, 0.35, -0.55); q.rotation_degrees = Vector3(-15, 0, -25); bt.add_child(q)
		var qm := MeshInstance3D.new(); var cyl := CylinderMesh.new(); cyl.top_radius = 0.16; cyl.bottom_radius = 0.13; cyl.height = 0.9; qm.mesh = cyl
		var lm := StandardMaterial3D.new(); lm.albedo_color = Color("#6b4423"); cyl.material = lm; q.add_child(qm)
		var fm := StandardMaterial3D.new(); fm.albedo_color = Color("#e8e0c8")
		for i in 4:
			var ar := MeshInstance3D.new(); var sh := CylinderMesh.new(); sh.top_radius = 0.015; sh.bottom_radius = 0.015; sh.height = 0.5; sh.material = lm; ar.mesh = sh
			ar.position = Vector3(cos(i * 1.6) * 0.07, 0.6, sin(i * 1.6) * 0.07); q.add_child(ar)
			var fe := MeshInstance3D.new(); var bx := BoxMesh.new(); bx.size = Vector3(0.09, 0.14, 0.01); bx.material = fm; fe.mesh = bx
			fe.position = ar.position + Vector3(0, 0.22, 0); fe.rotation_degrees.y = i * 45; q.add_child(fe)

# ---------- Дикобраз: власна текстура хутра й голки на спині ----------
var _qtex: ImageTexture
var _qtip: ImageTexture
func _quill_tex() -> ImageTexture:
	if _qtex: return _qtex
	var w := 128; var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new(); rng.seed = 7741
	var base := Color("#8a6640")
	for y in w:
		for x in w:
			var n := rng.randf() * 0.08
			img.set_pixel(x, y, base.lightened(n))
	# смужки-голки: темне стебло, світлий кінчик, лягають навскіс
	for i in 260:
		var x0 := rng.randi_range(0, w - 1); var y0 := rng.randi_range(0, w - 1)
		var ln := rng.randi_range(10, 22)
		for j in ln:
			var px := (x0 + j / 3) % w; var py := (y0 + j) % w
			var f := float(j) / ln
			var c := Color("#3a2614").lerp(Color("#4a3018"), f) if f < 0.62 else Color("#e8dcc0").lerp(Color("#fff6e0"), (f - 0.62) / 0.38)
			img.set_pixel(px, py, c)
			if f < 0.62: img.set_pixel((px + 1) % w, py, c.lightened(0.06))
	img.generate_mipmaps()
	_qtex = ImageTexture.create_from_image(img)
	return _qtex

func _tip_tex() -> ImageTexture:
	if _qtip: return _qtip
	var img := Image.create(4, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		var f := float(y) / 31.0   # 0 — кінчик (верх), 1 — основа
		var c := Color("#fff4dc") if f < 0.28 else (Color("#1a1009") if f < 0.55 else Color("#3a2616").lerp(Color("#d8c8a0"), (f - 0.55) / 0.45 * 0.5))
		for x in 4: img.set_pixel(x, y, c)
	_qtip = ImageTexture.create_from_image(img)
	return _qtip

func _porcupine(holder: Node3D, meshes: Array, box: AABB, k: float, off: Vector3, gold := false) -> void:
	var fur := StandardMaterial3D.new()
	fur.albedo_texture = _quill_tex(); fur.uv1_triplanar = true; fur.uv1_world_triplanar = false
	fur.uv1_scale = Vector3(1.2, 1.2, 1.2); fur.roughness = 0.85; fur.albedo_color = Color(1.15, 1.1, 1.05)
	for mi in meshes:
		for si in mi.mesh.get_surface_count():
			var mat = mi.get_active_material(si)
			var nm := String(mat.resource_name).to_lower() if mat else ""
			if nm.find("eye") >= 0 or nm.find("nose") >= 0 or nm.find("black") >= 0: continue
			mi.set_surface_override_material(si, fur)
	var qm := StandardMaterial3D.new(); qm.albedo_texture = _tip_tex(); qm.roughness = 0.6
	if gold:   # король голок: золоті голки, що світяться
		qm.albedo_color = Color("#ffd86a"); qm.metallic = 0.8; qm.roughness = 0.3; qm.emission_enabled = true; qm.emission = Color("#c88a10"); qm.emission_energy_multiplier = 0.6
	var cone := CylinderMesh.new(); cone.top_radius = 0.0; cone.bottom_radius = 0.022; cone.height = 0.34; cone.radial_segments = 5; cone.rings = 1
	cone.material = qm
	var sz := box.size * k
	var c0 := (box.position + box.size * 0.5) * k + off
	var top := (box.position.y + box.size.y) * k + off.y
	# довга вісь тіла — x чи z
	var along_z := sz.z >= sz.x
	var L := sz.z if along_z else sz.x
	var W := sz.x if along_z else sz.z
	var rng := RandomNumberGenerator.new(); rng.seed = 3313
	var root := Node3D.new(); root.name = "Quills"; holder.add_child(root)
	for i in 34:
		var a := rng.randf_range(-0.42, 0.22)    # уздовж тіла (мінус — до хвоста)
		var b := rng.randf_range(-0.36, 0.36)    # поперек
		var hump := 1.0 - (b * b) * 3.0 - pow((a + 0.1) * 2.0, 2) * 0.5
		var pos := Vector3(c0.x + b * W, top - sz.y * 0.22 + sz.y * 0.16 * hump, c0.z + a * L) if along_z else Vector3(c0.x + a * L, top - sz.y * 0.22 + sz.y * 0.16 * hump, c0.z + b * W)
		var q := MeshInstance3D.new(); q.mesh = cone
		var s := rng.randf_range(0.75, 1.25) * clampf(L / 1.1, 0.5, 1.6)
		q.scale = Vector3(s, s, s)
		# голка стирчить угору й назад, трохи вбік
		var back := deg_to_rad(rng.randf_range(38.0, 62.0)); var side := deg_to_rad(b * 70.0)
		q.rotation = Vector3(-back, 0, -side) if along_z else Vector3(side, 0, back)
		q.position = pos + q.transform.basis.y * cone.height * s * 0.5
		root.add_child(q)

# частини спорядження, які показуємо лише тим загонам, кому вони пасують
const ACCESSORIES := ["Knight_Helmet", "Knight_Cape", "Barbarian_Hat", "Barbarian_Cape", "Mage_Hat", "Mage_Cape", "Rogue_Cape"]

# скакун із вершником: тварина Quaternius, на ній сидить людина KayKit
func _rider(spec: Dictionary) -> Node3D:
	var holder := Node3D.new()
	var mt: Array = spec.mount
	var beast := _beast({"path": "res://assets/quaternius/%s.glb" % mt[0], "tint": Color(mt[1]) if mt[1] != "" else Color.WHITE, "len": 1.7, "fly": false})
	holder.add_child(beast)
	var sp2 := spec.duplicate(); sp2.erase("mount")
	var man := _make_model(sp2)
	var box: Vector3 = beast.get_meta("box", Vector3(1.2, 1.0, 1.7))
	man.position = Vector3(0, maxf(0.45, box.y * 0.62), -0.05)
	holder.add_child(man)
	var ap := _anim(man)
	if ap and ap.has_animation("Sit_Chair_Idle"):
		ap.get_animation("Sit_Chair_Idle").loop_mode = Animation.LOOP_LINEAR
		ap.play("Sit_Chair_Idle")
	return holder

const WEAPON_MESHES := ["1H_Sword_Offhand", "Badge_Shield", "Rectangle_Shield", "Round_Shield", "Spike_Shield", "1H_Sword", "2H_Sword",
	"1H_Axe_Offhand", "Barbarian_Round_Shield", "1H_Axe", "2H_Axe", "Mug", "Spellbook", "Spellbook_open", "1H_Wand", "2H_Staff",
	"Knife_Offhand", "1H_Crossbow", "2H_Crossbow", "Knife", "Throwable"]

func _find_all(n: Node, cls: String, out: Array) -> void:
	if n.is_class(cls):
		out.append(n)
	for ch in n.get_children():
		_find_all(ch, cls, out)

func _make_model(spec: Dictionary) -> Node3D:
	var m := _make_model_raw(spec)
	if spec.get("evo", false) and not spec.get("beast", false) and m:
		m.add_child(_evo_ring())
	if spec.get("evo3", false) and m:   # легендарні: друге, вогняне кільце
		var r2 := _evo_ring(); r2.scale = Vector3.ONE * 1.25; r2.position.y = 0.08
		var m2: StandardMaterial3D = (r2.mesh as TorusMesh).material; m2.albedo_color = Color("#ff6a2a"); m2.emission = Color("#ff4010"); m.add_child(r2)
	return m

func _evo_ring() -> MeshInstance3D:
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.42; tm.outer_radius = 0.5; ring.mesh = tm
	var rm := StandardMaterial3D.new(); rm.albedo_color = Color("#ffd24a"); rm.emission_enabled = true; rm.emission = Color("#ffb020"); rm.emission_energy_multiplier = 1.6
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; tm.material = rm
	ring.position.y = 0.05
	return ring

func _make_model_raw(spec: Dictionary) -> Node3D:
	if spec.get("beast", false):
		return _beast(spec)
	if spec.has("siege"):
		var sg := _siege(spec.siege); sg.scale = Vector3.ONE * 1.25; return sg
	if spec.has("struct"):
		var st := _scene("bld/building_%s_red.gltf" % ("tower_A" if spec.struct == "tower" else "tower_base")).instantiate() as Node3D
		_crisp(st); st.scale = Vector3.ONE * (0.55 if spec.struct == "tower" else 0.7)
		var rt := Node3D.new(); rt.add_child(st); return rt
	if spec.has("mount"):
		return _rider(spec)
	var inst := _scene("chars/%s.glb" % spec.file).instantiate() as Node3D
	_crisp(inst)
	var meshes := []; _find_all(inst, "MeshInstance3D", meshes)
	var utex: Texture2D = Db.tex("units/" + spec.utex) if spec.has("utex") else null
	for mi in meshes:
		if mi.name in WEAPON_MESHES and not (mi.name in spec.keep):
			mi.visible = false
		if spec.has("show") and mi.name in ACCESSORIES and not (mi.name in spec.show):
			mi.visible = false
		if utex and not (mi.name in WEAPON_MESHES):
			for s2 in mi.mesh.get_surface_count():
				var mat0 = mi.get_active_material(s2)
				if mat0 is StandardMaterial3D:
					var key := "%s|%s" % [spec.utex, mat0.get_instance_id()]
					if not _utex_mats.has(key):
						var m3: StandardMaterial3D = mat0.duplicate(); m3.albedo_texture = utex; m3.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
						_utex_mats[key] = m3
					mi.set_surface_override_material(s2, _utex_mats[key])
		if spec.tint != Color.WHITE:
			for s in mi.mesh.get_surface_count():
				var mat = mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var m2: StandardMaterial3D = mat.duplicate()
					m2.albedo_color = spec.tint
					mi.set_surface_override_material(s, m2)
	if spec.has("attach") and spec.attach.size() > 0:
		var sk2 := []; _find_all(inst, "Skeleton3D", sk2)
		if sk2.size() > 0:
			for at in spec.attach:
				var ba2 := BoneAttachment3D.new(); ba2.bone_name = "handslot.%s" % at[1]
				sk2[0].add_child(ba2)
				var wp := (load("res://assets/quaternius/weapons/%s.glb" % at[0]) as PackedScene).instantiate() as Node3D
				wp.scale = Vector3.ONE * 0.33   # зброя Quaternius утричі більша за KayKit, вісь та сама (+Y)
				ba2.add_child(wp)
	if spec.has("weapon"):
		var sk := []; _find_all(inst, "Skeleton3D", sk)
		if sk.size() > 0:
			var ba := BoneAttachment3D.new(); ba.bone_name = "handslot.r"
			sk[0].add_child(ba)
			ba.add_child(_scene("chars/%s.gltf" % spec.weapon).instantiate())
	inst.scale = Vector3.ONE * spec.scale
	if spec.has("ghost"):
		var gm := StandardMaterial3D.new(); gm.albedo_color = Color(spec.ghost, 0.5); gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.emission_enabled = true; gm.emission = spec.ghost; gm.emission_energy_multiplier = 0.9; gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = gm; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var holder := Node3D.new(); holder.add_child(inst); inst.position.y = 0.35
		var tw := inst.create_tween().set_loops(); tw.tween_property(inst, "position:y", 0.55, 1.2).set_trans(Tween.TRANS_SINE); tw.tween_property(inst, "position:y", 0.35, 1.2).set_trans(Tween.TRANS_SINE)
		return holder
	return inst

func _anim(m: Node3D) -> AnimationPlayer:
	var a := []; _find_all(m, "AnimationPlayer", a)
	return a[0] if a.size() > 0 else null

func play(m: Node3D, name: String, loop := false, speed := 1.0) -> bool:
	if name == "": return false
	var ap := _anim(m)
	if ap == null:
		return false
	if not ap.has_animation(name):
		var found := ""
		var alts: Array = ANIM_ALT.get(name, [])
		if alts.is_empty():
			if name.find("Attack") >= 0 or name.find("Shoot") >= 0 or name.find("Spellcast") >= 0: alts = ANIM_ALT.Attack
			elif name.find("Idle") >= 0 or name.find("Aiming") >= 0: alts = ANIM_ALT.Idle
		for a in alts:
			for an in ap.get_animation_list():
				var cand := String(an).get_slice("|", String(an).get_slice_count("|") - 1)
				if cand == a or cand.ends_with("_" + a):
					found = an; break
			if found != "": break
		if found == "":
			return false
		name = found
	var an := ap.get_animation(name)
	an.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	ap.play(name, 0.15, speed)
	return true

# ---------- загони ----------
const OFFS := [Vector3(0.36, 0, -0.42), Vector3(-0.44, 0, 0.0), Vector3(0.36, 0, 0.42)]
const OFFS2 := [Vector3(0.0, 0, -0.42), Vector3(0.0, 0, 0.42)]

func add_unit(u) -> void:
	var root := Node3D.new(); add_child(root)
	root.position = hex_pos(u.c, u.r)
	var spec := _model(u.t)
	var models := []
	var face := PI * 0.5 if u.side == "me" else -PI * 0.5
	if spec.kind == "model":
		var offs: Array = [Vector3.ZERO] if spec.n == 1 else (OFFS2 if spec.n == 2 else OFFS)
		for i in spec.n:
			var m := _make_model(spec)
			m.position = offs[i]; m.rotation.y = face
			root.add_child(m)
			models.append(m)
			play(m, spec.idle, true, randf_range(0.9, 1.1))
	else:
		var sp := Sprite3D.new()
		sp.texture = Db.fig_tex(u.t, u.side)
		sp.pixel_size = 0.022
		var o := Db.fig_origin(u.t, u.side) * Db.FIG_SCALE
		sp.centered = false
		sp.offset = Vector2(o.x, -o.y - sp.texture.get_height())
		sp.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sp.shaded = false
		sp.flip_h = false
		root.add_child(sp)
		models.append(sp)
	# підставка в кольорі сторони
	var base := MeshInstance3D.new(); var cm := CylinderMesh.new()
	cm.top_radius = 0.86; cm.bottom_radius = 0.9; cm.height = 0.05; base.mesh = cm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = my_col if u.side == "me" else Color("#a02a20")
	if u.t == "captain": bm.albedo_color = Color("#6a2ab0")
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; bm.albedo_color.a = 0.55
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	base.material_override = bm; base.position.y = 0.03; base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(base)
	# штандарт
	var top := 2.0 if spec.kind == "model" else maxf(1.6, float(Db.U[u.t].h) * 0.044 + 0.6)
	if spec.kind == "model": top = 2.4 * spec.scale + 0.8
	var ban := Node3D.new(); ban.position = Vector3(0, top, 0); root.add_child(ban)
	var flag := Sprite3D.new(); flag.texture = _pennant[2 if u.t == "captain" else (0 if u.side == "me" else 1)]
	flag.pixel_size = 0.012; flag.billboard = BaseMaterial3D.BILLBOARD_ENABLED; flag.no_depth_test = true; flag.render_priority = 5
	flag.shaded = false
	ban.add_child(flag)
	if u.t == "captain" and my_emb != "":
		# герб героя над його штандартом
		var emb := Sprite3D.new(); emb.texture = Db.skill_icon(my_emb, my_col.darkened(0.2), Color("#fff2d0")); emb.pixel_size = 0.006
		emb.billboard = BaseMaterial3D.BILLBOARD_ENABLED; emb.no_depth_test = true; emb.render_priority = 7; emb.shaded = false; emb.position = Vector3(0, 0.75, 0)
		ban.add_child(emb)
	var lbl := Label3D.new(); lbl.font = Db.font(true); lbl.font_size = 64; lbl.pixel_size = 0.0055
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lbl.no_depth_test = true; lbl.render_priority = 6
	lbl.modulate = Color("#1a2230"); lbl.outline_size = 0; lbl.position = Vector3(0, 0.08, 0)
	ban.add_child(lbl)
	var hpb := Sprite3D.new(); hpb.texture = _white(); hpb.pixel_size = 0.01; hpb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hpb.no_depth_test = true; hpb.render_priority = 6; hpb.shaded = false; hpb.position = Vector3(0, -0.36, 0); hpb.centered = true
	ban.add_child(hpb)
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.86; tm.outer_radius = 0.98; ring.mesh = tm
	var rm := StandardMaterial3D.new(); rm.albedo_color = Color("#ffd54a"); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.emission_enabled = true; rm.emission = Color("#ffb000"); ring.material_override = rm
	ring.scale = Vector3(1, 0.25, 1); ring.position.y = 0.06; ring.visible = false; ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	squads[u] = {"root": root, "models": models, "spec": spec, "lbl": lbl, "hp": hpb, "flag": flag, "ring": ring, "dead": false, "face": face}
	update_unit(u)

var _terr_root: Node3D
## місцевість бою: ліс, пагорби й каміння
func set_terrain(terr: Dictionary, xr: Dictionary) -> void:
	if _terr_root: _terr_root.queue_free()
	_terr_root = Node3D.new(); add_child(_terr_root)
	var i := 0
	for v in xr:
		var rk := _scene("nature/rock_single_%s.gltf" % ["A", "B", "C", "D"][i % 4]).instantiate() as Node3D
		_crisp(rk); rk.position = hex_pos(v.x, v.y); rk.rotation.y = i * 1.3; rk.scale = Vector3.ONE * 2.4; _terr_root.add_child(rk); i += 1
	for v in terr:
		var p := hex_pos(v.x, v.y)
		var disc := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = HR * 0.92; cm.bottom_radius = HR * 0.98; cm.height = 0.06; cm.radial_segments = 6
		disc.mesh = cm; disc.rotation.y = PI / 6; disc.position = p + Vector3(0, 0.03, 0)
		var mm := StandardMaterial3D.new(); mm.albedo_color = {"f": Color("#3f6a2a"), "h": Color("#a08a5a"), "s": Color("#3a3a22"), "w": Color("#3a78c0"), "d": Color("#6aa0d0"), "b": Color("#6a5034"), "t": Color("#3a3a22"), "u": Color("#8a8478")}.get(terr[v], Color.GRAY); mm.roughness = 1.0
		if terr[v] == "w": mm.metallic = 0.2; mm.roughness = 0.2; cm.height = 0.1
		disc.material_override = mm; disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _terr_root.add_child(disc)
		if terr[v] in ["s", "w", "d"]: continue
		if terr[v] == "b":
			for k in 4:
				var pl := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(1.6, 0.08, 0.32); pl.mesh = bm
				var pm := StandardMaterial3D.new(); pm.albedo_color = Color("#8a6a44"); pl.material_override = pm
				pl.position = p + Vector3(0, 0.12, -0.6 + k * 0.4); _terr_root.add_child(pl)
			continue
		if terr[v] == "t":
			for k in 5:
				var sp := MeshInstance3D.new(); var pr := PrismMesh.new(); pr.size = Vector3(0.12, 0.35, 0.12); sp.mesh = pr
				var sm := StandardMaterial3D.new(); sm.albedo_color = Color("#6a5a40"); sp.material_override = sm
				sp.position = p + Vector3(cos(k * 1.25) * 0.4, 0.17, sin(k * 1.25) * 0.4); _terr_root.add_child(sp)
			continue
		if terr[v] == "u":
			var ru := _scene("nature/rock_single_C.gltf").instantiate() as Node3D; _crisp(ru)
			ru.position = p + Vector3(0.3, 0, -0.2); ru.scale = Vector3.ONE * 1.1; _terr_root.add_child(ru)
			var ru2 := _scene("nature/rock_single_A.gltf").instantiate() as Node3D; _crisp(ru2)
			ru2.position = p + Vector3(-0.4, 0, 0.3); ru2.scale = Vector3.ONE * 0.8; _terr_root.add_child(ru2)
			continue
		if terr[v] == "f":
			for k in 3:
				var ang := TAU * k / 3.0 + 0.4
				var t := _scene("nature/tree_single_%s.gltf" % ["A", "B"][k % 2]).instantiate() as Node3D; _crisp(t)
				t.position = p + Vector3(cos(ang), 0, sin(ang)) * 0.78; t.scale = Vector3.ONE * 0.75; t.rotation.y = ang; _terr_root.add_child(t)
		else:
			var h := _scene("nature/hill_single_A.gltf").instantiate() as Node3D; _crisp(h)
			h.position = p + Vector3(0.55, -0.05, -0.45); h.scale = Vector3.ONE * 0.35; _terr_root.add_child(h)
			var fl := _scene("props/flag_yellow.gltf").instantiate() as Node3D; _crisp(fl)
			fl.position = p + Vector3(-0.6, 0, 0.5); fl.scale = Vector3.ONE * 0.6; _terr_root.add_child(fl)

## стіни фортеці в бою облоги
func set_walls(cells: Array) -> void:
	if _terr_root == null: _terr_root = Node3D.new(); add_child(_terr_root)
	for v in cells:
		var w := _scene("bld/building_tower_base_red.gltf").instantiate() as Node3D; _crisp(w)
		w.position = hex_pos(v.x, v.y); w.scale = Vector3(0.62, 0.45, 0.62); _terr_root.add_child(w)

## ефекти заклинань
func spell_fx(kind: String, target, from_side := "me") -> void:
	if target != null and not squads.has(target): return
	var tp: Vector3 = (squads[target].root.position if target != null else Vector3.ZERO)
	var col: Color = {"bolt": Color("#cfe8ff"), "fire": Color("#ff7a2a"), "armag": Color("#ff4a1a"), "frost": Color("#9ad8ff"), "heal": Color("#9affb0"),
		"s_strike": Color("#c070ff"), "s_storm": Color("#c070ff"), "s_rise": Color("#ffe27a"), "s_ward": Color("#ffe27a"), "mshield": Color("#7ab8ff"),
		"stone": Color("#c8b890"), "haste": Color("#fff27a"), "slow": Color("#8a8aff"), "vamp": Color("#ff3a5a"), "rally": Color("#ffd36b"),
		"thorns": Color("#6fd04a"), "swarm": Color("#e8d040"), "regrow": Color("#7aff8a"), "wild": Color("#a0e060"), "flamewall": Color("#ff6a1a"), "meteor": Color("#ff4a0a"),
		"fireshield": Color("#ff9a3a"), "inferno": Color("#ff3a0a"), "freeze": Color("#bfeaff"), "blizzard": Color("#dff4ff"), "frostarmor": Color("#9ad8ff"), "shatter": Color("#7ac8ff")}.get(kind, Color.WHITE)
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.albedo_color = col
	mat.emission_enabled = true; mat.emission = col; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	match kind:
		"bolt", "s_storm":
			# блискавка з неба
			var pts := [tp + Vector3(0, 9, 0)]
			for i in 6: pts.append(tp + Vector3(randf_range(-0.5, 0.5), 9.0 - 1.5 * (i + 1), randf_range(-0.5, 0.5)))
			pts[pts.size() - 1] = tp + Vector3(0, 0.5, 0)
			for i in pts.size() - 1:
				var a: Vector3 = pts[i]; var b: Vector3 = pts[i + 1]
				var seg := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.09, 0.09, a.distance_to(b)); seg.mesh = bm; seg.material_override = mat
				add_child(seg); seg.position = (a + b) * 0.5; seg.look_at_from_position(seg.position, b, Vector3.RIGHT if absf((b - a).normalized().y) > 0.9 else Vector3.UP)
				var tw := seg.create_tween(); tw.tween_property(mat, "albedo_color:a", 0.0, 0.45); tw.tween_callback(seg.queue_free)
			_burst(tp + Vector3(0, 0.5, 0), col, 26)
		"fire", "frost", "s_strike", "armag", "meteor", "shatter", "thorns":
			# снаряд з краю поля
			var p0 := Vector3(-14 if from_side == "me" else 14, 6, tp.z)
			if kind in ["armag", "meteor"]: p0 = tp + Vector3(randf_range(-2, 2), 12, randf_range(-2, 2))
			var ball := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.35; sm.height = 0.7; ball.mesh = sm; ball.material_override = mat
			add_child(ball); ball.position = p0
			var tw2 := ball.create_tween(); tw2.tween_property(ball, "position", tp + Vector3(0, 0.6, 0), 0.4)
			tw2.tween_callback(func(): _burst(tp + Vector3(0, 0.6, 0), col, 30); ball.queue_free())
		_:
			# сяйво: кільце, що піднімається
			var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.9; tm.outer_radius = 1.05; ring.mesh = tm; ring.material_override = mat
			add_child(ring); ring.position = tp + Vector3(0, 0.1, 0)
			var tw3 := ring.create_tween(); tw3.set_parallel(true)
			tw3.tween_property(ring, "position:y", tp.y + 1.8, 0.8); tw3.tween_property(mat, "albedo_color:a", 0.0, 0.8)
			tw3.chain().tween_callback(ring.queue_free)
			_burst(tp + Vector3(0, 0.8, 0), col, 14, true)

func _burst(p: Vector3, col: Color, n: int, up := false) -> void:
	var pp := CPUParticles3D.new(); pp.one_shot = true; pp.amount = n; pp.lifetime = 0.7; pp.explosiveness = 0.9
	pp.direction = Vector3.UP; pp.spread = 30.0 if up else 180.0; pp.initial_velocity_min = 1.5; pp.initial_velocity_max = 4.0
	pp.gravity = Vector3(0, 2.0 if up else -6.0, 0); pp.scale_amount_min = 0.06; pp.scale_amount_max = 0.14
	var bm := SphereMesh.new(); bm.radius = 0.5; bm.height = 1.0; bm.radial_segments = 6; bm.rings = 3
	var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.albedo_color = col; mt.emission_enabled = true; mt.emission = col
	bm.material = mt; pp.mesh = bm; add_child(pp); pp.position = p; pp.emitting = true
	get_tree().create_timer(1.5).timeout.connect(pp.queue_free)

## іскри від удару
func sparks(u, col := Color("#ffd27a")) -> void:
	if not squads.has(u): return
	var pp := CPUParticles3D.new(); pp.one_shot = true; pp.emitting = false; pp.amount = 18; pp.lifetime = 0.45; pp.explosiveness = 0.95
	pp.direction = Vector3.UP; pp.spread = 70.0; pp.initial_velocity_min = 2.5; pp.initial_velocity_max = 5.0; pp.gravity = Vector3(0, -9, 0)
	pp.scale_amount_min = 0.05; pp.scale_amount_max = 0.1
	var bm := BoxMesh.new(); bm.size = Vector3.ONE
	var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.albedo_color = col; mt.emission_enabled = true; mt.emission = col
	bm.material = mt; pp.mesh = bm
	add_child(pp); pp.position = squads[u].root.position + Vector3(0, 0.8, 0); pp.emitting = true
	get_tree().create_timer(1.0).timeout.connect(pp.queue_free)

func clear_units() -> void:
	for u in squads:
		squads[u].root.queue_free()
	squads.clear()

var _wt: Texture2D
func _white() -> Texture2D:
	if _wt == null:
		var im := Image.create(48, 6, false, Image.FORMAT_RGBA8); im.fill(Color.WHITE)
		_wt = ImageTexture.create_from_image(im)
	return _wt

func _make_pennant(col: Color) -> Texture2D:
	var w := 64; var h := 84
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8); im.fill(Color(0, 0, 0, 0))
	for y in h:
		for x in w:
			var inside := y < 66 or absf(x - w / 2.0) < (h - y) * 1.6
			if not inside:
				continue
			var edge := x < 3 or x >= w - 3 or y < 3 or (y >= 63 and absf(absf(x - w / 2.0) - (h - y) * 1.6) < 3.0)
			im.set_pixel(x, y, Color("#c9a040") if edge else col)
	return ImageTexture.create_from_image(im)

func update_unit(u) -> void:
	if not squads.has(u): return
	var s: Dictionary = squads[u]
	s.lbl.text = str(u.count) if not bool(Db.U[u.t].get("rgboss", false)) else str(u.total())   # у боса — залишок здоров'я
	var lost: bool = u.side == "me" and u.count < u.n0
	s.lbl.modulate = Color("#fff0e0") if lost else Color("#1a2230")
	# колір прапорця показує бойовий дух: золотий — високий, зелений — добрий, помаранчевий/червоний — низький
	var mc: Color = {2: Color("#ffe27a"), 1: Color("#c8ffb0"), 0: Color.WHITE, -1: Color("#ffb070"), -2: Color("#ff6a5a")}.get(clampi(int(u.mor), -2, 2), Color.WHITE)
	s.flag.modulate = mc.darkened(0.35) if lost else mc
	var f := clampf(float(u.total()) / float(u.n0 * u.hp_max()), 0.0, 1.0)
	s.hp.scale = Vector3(maxf(0.01, f), 1, 1)
	s.hp.modulate = Color("#e8c77a") if f > 0.5 else (Color("#e8902a") if f > 0.25 else Color("#e0402a"))
	# скільки фігур видно — за часткою живих
	if s.spec.kind == "model" and not s.dead:
		var vis := clampi(int(ceil(s.models.size() * float(u.count) / float(u.n0))), 1 if u.count > 0 else 0, s.models.size())
		for i in s.models.size():
			if i >= vis and s.models[i].visible and not s.models[i].has_meta("dying"):
				_kill_model(s.models[i])
	if u.count <= 0 and not s.dead:
		s.dead = true
		for m in s.models:
			if s.spec.kind == "model":
				if not m.has_meta("dying"):
					_kill_model(m)
			else:
				var tw: Tween = m.create_tween(); tw.tween_property(m, "modulate:a", 0.0, 0.6)
		var root: Node3D = s.root
		var tw2 := root.create_tween(); tw2.tween_interval(1.4); tw2.tween_callback(func(): root.visible = false)

func _kill_model(m: Node3D) -> void:
	m.set_meta("dying", true)
	if not play(m, "Death_A"):
		# немає кліпу смерті: падає на бік і осідає
		var td: Tween = m.create_tween().set_parallel()
		td.tween_property(m, "rotation:z", PI * 0.5, 0.6).set_trans(Tween.TRANS_QUAD)
		td.tween_property(m, "position:y", m.position.y - 0.25, 0.9)
	var tw: Tween = m.create_tween(); tw.tween_interval(1.3); tw.tween_callback(func(): m.visible = false)

func set_active(u) -> void:
	for k in squads:
		squads[k].ring.visible = k == u and not squads[k].dead

func move_unit(u, path_to: Vector2i) -> void:
	var s: Dictionary = squads[u]
	var dst := hex_pos(path_to.x, path_to.y)
	var dir: Vector3 = dst - s.root.position
	for m in s.models:
		if m is Node3D and s.spec.kind == "model" and m.visible:
			m.rotation.y = atan2(dir.x, dir.z)
			play(m, "Running_A", true)
	var tw := create_tween()
	tw.tween_property(s.root, "position", dst, clampf(dir.length() * 0.16, 0.3, 0.9)).set_trans(Tween.TRANS_SINE)
	await tw.finished
	for m in s.models:
		if s.spec.kind == "model" and m.visible:
			m.rotation.y = s.face
			play(m, s.spec.idle, true)

func face_to(u, v) -> void:
	var s: Dictionary = squads[u]
	var d: Vector3 = squads[v].root.position - s.root.position
	if s.spec.kind == "model":
		for m in s.models:
			m.rotation.y = atan2(d.x, d.z)

func attack(a, b) -> void:
	var s: Dictionary = squads[a]
	face_to(a, b)
	if s.spec.kind == "model":
		var dv: Vector3 = (squads[b].root.position - s.root.position).normalized() * 0.45
		for m in s.models:
			if m.visible and not play(m, s.spec.atk, false, 1.25):
				# немає кліпу атаки: ривок уперед і назад
				var p0: Vector3 = m.position
				var tl: Tween = m.create_tween(); tl.tween_property(m, "position", p0 + dv, 0.14).set_trans(Tween.TRANS_QUAD); tl.tween_property(m, "position", p0, 0.22)
				if s.spec.has("siege"):
					var bd: Node3D = m.get_node_or_null("Body")
					if bd: var tr: Tween = bd.create_tween(); tr.tween_property(bd, "position:z", -0.2, 0.06); tr.tween_property(bd, "position:z", 0.0, 0.3)
		await get_tree().create_timer(0.45).timeout
	else:
		var d: Vector3 = (squads[b].root.position - s.root.position).normalized() * 0.5
		var p0: Vector3 = s.root.position
		var tw := create_tween(); tw.tween_property(s.root, "position", p0 + d, 0.12); tw.tween_property(s.root, "position", p0, 0.18)
		await tw.finished

func idle(u) -> void:
	if not squads.has(u):
		return
	var s: Dictionary = squads[u]
	if s.spec.kind == "model" and not s.dead:
		for m in s.models:
			if m.visible and not m.has_meta("dying"):
				m.rotation.y = s.face
				play(m, s.spec.idle, true)

func hit(u) -> void:
	if not squads.has(u):
		return
	sparks(u)
	var s: Dictionary = squads[u]
	if s.spec.kind == "model":
		for m in s.models:
			if m.visible and not m.has_meta("dying") and not play(m, "Hit_A", false, 1.3):
				var r0: float = m.rotation.y
				var th: Tween = m.create_tween(); th.tween_property(m, "rotation:y", r0 + 0.25, 0.07); th.tween_property(m, "rotation:y", r0 - 0.2, 0.08); th.tween_property(m, "rotation:y", r0, 0.1)
		var tw: Tween = s.root.create_tween(); tw.tween_interval(0.6); tw.tween_callback(func(): idle(u))
	else:
		for m in s.models:
			var tw: Tween = m.create_tween(); tw.tween_property(m, "modulate", Color(1.8, 0.6, 0.6), 0.08); tw.tween_property(m, "modulate", Color.WHITE, 0.2)

func shoot(a, b, magic: bool) -> void:
	if not squads.has(a) or not squads.has(b): return
	var s: Dictionary = squads[a]
	face_to(a, b)
	if s.spec.kind == "model":
		for m in s.models:
			if m.visible and not play(m, s.spec.atk, false, 1.2) and s.spec.has("siege"):
				var bd2: Node3D = m.get_node_or_null("Body")
				if bd2: var tr2: Tween = bd2.create_tween(); tr2.tween_property(bd2, "position:z", -0.25, 0.06); tr2.tween_property(bd2, "position:z", 0.0, 0.35)
	await get_tree().create_timer(0.3).timeout
	var p0: Vector3 = s.root.position + Vector3(0, 0.8, 0)
	var p1: Vector3 = squads[b].root.position + Vector3(0, 0.6, 0)
	var pr := MeshInstance3D.new()
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if magic:
		var sm := SphereMesh.new(); sm.radius = 0.16; sm.height = 0.32; pr.mesh = sm
		mat.albedo_color = Color("#9ad8ff"); mat.emission_enabled = true; mat.emission = Color("#4aa8ff")
	else:
		var bx := BoxMesh.new(); bx.size = Vector3(0.05, 0.05, 0.6); pr.mesh = bx
		mat.albedo_color = Color("#5a3a1a")
	pr.material_override = mat
	add_child(pr); pr.position = p0
	pr.look_at_from_position(p0, p1, Vector3.UP)
	var tw := create_tween()
	tw.tween_method(func(t: float):
		pr.position = p0.lerp(p1, t) + Vector3(0, sin(t * PI) * 1.4, 0), 0.0, 1.0, 0.45)
	await tw.finished
	pr.queue_free()

func boom(u, col: Color) -> void:
	var s: Dictionary = squads[u]
	var sp := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.5; sm.height = 1.0; sp.mesh = sm
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(col, 0.7); m.emission_enabled = true; m.emission = col
	sp.material_override = m; add_child(sp); sp.position = s.root.position + Vector3(0, 0.6, 0)
	var light := OmniLight3D.new(); light.light_color = col; light.light_energy = 4.0; light.omni_range = 5.0
	sp.add_child(light)
	var tw := create_tween().set_parallel()
	tw.tween_property(sp, "scale", Vector3.ONE * 3.0, 0.5)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.5)
	tw.tween_property(light, "light_energy", 0.0, 0.5)
	tw.chain().tween_callback(sp.queue_free)

func float_text(u, txt: String, col: Color, dy := 0.0) -> void:
	var s: Dictionary = squads[u]
	var l := Label3D.new(); l.text = txt; l.font = Db.font(true); l.font_size = 72; l.pixel_size = 0.006
	l.modulate = col; l.outline_modulate = Color(0, 0, 0, 0.85); l.outline_size = 14
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.render_priority = 8
	add_child(l)
	var p: Vector3 = s.root.position + Vector3(0, 2.6 - dy * 0.01, 0)
	l.position = p
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "position", p + Vector3(0, 1.0, 0), 1.1)
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.35)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.8).set_delay(0.35)
	tw.chain().tween_callback(l.queue_free)

func victory(side: String) -> void:
	for u in squads:
		var s: Dictionary = squads[u]
		if u.side == side and not s.dead and s.spec.kind == "model":
			for m in s.models:
				if m.visible and not m.has_meta("dying"):
					play(m, "Cheer", true)

# ---------- виділення клітинок ----------
func _hex_pts(c: int, r: int, k := 1.0) -> Array:
	var p := hex_pos(c, r); var a := []
	for i in 6:
		var ang := deg_to_rad(60 * i + 30)
		a.append(p + Vector3(cos(ang) * HR * k, 0.04, sin(ang) * HR * k))
	return a

func _tri_fan(pts: Array, col: Color) -> void:
	var cen := Vector3.ZERO
	for p in pts: cen += p
	cen /= pts.size()
	for i in pts.size():
		hl_mesh.surface_set_color(col); hl_mesh.surface_add_vertex(cen)
		hl_mesh.surface_set_color(col); hl_mesh.surface_add_vertex(pts[i])
		hl_mesh.surface_set_color(col); hl_mesh.surface_add_vertex(pts[(i + 1) % pts.size()])

func _seg(a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := (b - a); d.y = 0; d = d.normalized()
	var n := Vector3(-d.z, 0, d.x) * w * 0.5
	var q := [a + n, b + n, b - n, a - n]
	for i in [0, 1, 2, 0, 2, 3]:
		hl_mesh.surface_set_color(col); hl_mesh.surface_add_vertex(q[i] + Vector3(0, 0.005, 0))

func draw_highlights(reach: Dictionary, active: Vector2i, cursor: Vector2i, hover: Vector2i, show_cursor: bool) -> void:
	hl_mesh.clear_surfaces()
	hl_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# тонка сітка
	for r in RW:
		for c in C:
			var pts := _hex_pts(c, r)
			for i in 6:
				_seg(pts[i], pts[(i + 1) % 6], 0.03, Color(0.08, 0.06, 0.02, 0.35))
	for v in reach.keys():
		_tri_fan(_hex_pts(v.x, v.y, 0.98), Color(1.0, 0.9, 0.4, 0.22))
	if active.x >= 0:
		_tri_fan(_hex_pts(active.x, active.y, 0.98), Color(0.75, 1.0, 0.25, 0.3))
	if hover.x >= 0:
		_tri_fan(_hex_pts(hover.x, hover.y, 0.98), Color(1, 1, 1, 0.16))
	# золота межа доступної зони
	var cells := reach.duplicate()
	if active.x >= 0:
		cells[active] = 0
	var cnt := {}; var seg := {}
	for v in cells.keys():
		var pts := _hex_pts(v.x, v.y)
		for i in 6:
			var a: Vector3 = pts[i]; var b: Vector3 = pts[(i + 1) % 6]
			var k := "%d,%d,%d,%d" % [roundi(a.x * 100), roundi(a.z * 100), roundi(b.x * 100), roundi(b.z * 100)]
			var k2 := "%d,%d,%d,%d" % [roundi(b.x * 100), roundi(b.z * 100), roundi(a.x * 100), roundi(a.z * 100)]
			if cnt.has(k2):
				cnt[k2] += 1
			else:
				cnt[k] = 1; seg[k] = [a, b]
	for k in cnt:
		if cnt[k] == 1:
			_seg(seg[k][0], seg[k][1], 0.24, Color(1.0, 0.8, 0.2, 0.35))
			_seg(seg[k][0], seg[k][1], 0.09, Color(1.0, 0.86, 0.3, 1.0))
	if show_cursor and cursor.x >= 0:
		var cp := _hex_pts(cursor.x, cursor.y, 0.92)
		for i in 6:
			_seg(cp[i], cp[(i + 1) % 6], 0.1, Color("#9cd0ff"))
	hl_mesh.surface_end()
