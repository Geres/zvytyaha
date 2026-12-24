extends Control
## Бій на шестикутниках. Механіка перенесена з браузерної версії «Звитяги».

signal finished(result: String)

const C := 9
const RW := 7
const R := 46.0
const SQ := 0.72
var W := sqrt(3.0) * R
var BX := 40.0
var BY := 150.0

var units: Array[BUnit] = []
var order: Array[BUnit] = []
var oi := 0
var round_n := 1
var busy := false
var over := ""
var auto_b := false
var spell_mode := ""
var spell_used := 0
var mana := 30
var mana_max := 30
var hero_int := 5
var hint := ""
var rocks := {}
var xrocks := {}            # каміння цього бою
var terr := {}              # Vector2i -> "f" ліс (захист від стріл), "h" пагорб (сильніший удар)
var act_used := {}          # BUnit -> true: вміння вже використано
var act_on := {}            # BUnit -> діюче вміння (натиск, прицільний постріл)
var b_act: Button
var hotseat := false       # двоє гравців на одному пристрої
var fatigue := 0.0         # втома армії (з пригоди)
var foe_style := ""        # характер ворожого героя: bolt, slow, heal
var foe_name := ""
var biome := ""            # місцевість поля бою
var cmd_t := []            # загони з командирами-супутниками
var ally_t := ""           # союзний загін дружньої раси
var ally_n := 0
var palisade_n := 0
var timed := []     # тимчасові ефекти навичок героя: [загін, поле, величина, раунд закінчення]
var b_pal: Button
var flipped := false
var pet_t := ""            # тварина-компаньйон героя
var map_mode := false      # бій пригоди (ветерани, прапор героя)
var pet_n := 0
var pet_lvl := 1
var siege := false         # бій облоги фортеці
var siege_def := false     # облога вашого замку: стіна з брамою перед вашим військом
var def_towers := 2        # скільки веж у вашій обороні
var def_gate := 1          # міцність брами (кількість «секцій»)
var def_garrison := []     # залога замку: [[тип, кількість], ...]
var rec := []              # запис бою для повтору
var deploy_on := false     # розстановка загонів перед боєм
var boss_mode := ""        # "" — звичайний бій; "abyss" / "ice" / "wild" — бос із фазами
var boss_phase := 0
var force_river := false
var engines := []          # облогові машини героя: ram, catapult
var _boss_hp0 := 0
var deploying := false
var deploy_sel: BUnit = null
var b_deploy: Button
var b_speed: Button
var b_tpl: Button
var b_tpl_save: Button
var _tpl_i := 0
var _touches := {}
var _pinch0 := 0.0
var replaying := false
var _rep_units := []
var _rep_stop := false
var _rec_n := 0
var weather := ""          # rain, fog, night, snow
var foe_hero := 0          # сила ворожого героя (0 — немає)
const WEATHER_N := {"sand": "Піщана буря: стрільці −25% шкоди", "rain": "Дощ: стрільці −20% шкоди", "fog": "Туман: постріли далі 4 клітинок −30%", "night": "Ніч: нежить +20% шкоди", "snow": "Заметіль: стрільці −15% шкоди"}
var walls := []
var rage := 0
var rage_lbl: Label
var rage_bar: ProgressBar
var cursor := Vector2i(4, 3)
var cursor_on := false
var hover := Vector2i(-1, -1)

var view
var board: Node2D
var unit_layer: Node2D
var fx_layer: Node2D
var log_box: RichTextLabel
var hint_lbl: RichTextLabel
var me_box: RichTextLabel
var foe_box: RichTextLabel
var order_box: HBoxContainer
var mana_lbl: Label
var mana_bar: ProgressBar
const SPELL_IC := {"holy": "sunbeams", "resur": "ankh", "curse": "death-skull", "drainlife": "heart-drop", "roots": "vine-whip", "bark": "oak", "bolt": "heavy-lightning", "heal": "health-increase", "haste": "sprint", "stone": "stone-block", "fire": "fire", "slow": "snail", "vamp": "heart-drop", "armag": "crowned-explosion", "thorns": "thorny-vine", "swarm": "wasp-sting", "regrow": "sprout", "wild": "claw-slashes", "flamewall": "fire-wave", "meteor": "meteor-impact", "fireshield": "fire-shield", "inferno": "fire-ring", "freeze": "frozen-block", "blizzard": "snowing", "frostarmor": "ice-shield", "shatter": "ice-spell-cast"}
var spell_box: GridContainer
const SpellBook := preload("res://scripts/SpellBook.gd")
var b_book: Button
var book: Control
var quick: Array = []      # швидкі клітинки: ід. заклинань
const QUICK_N := 6
var b_def: Button
var b_wait: Button
var b_auto: Button
var b_run: Button
var result_panel: PanelContainer
var result_lbl: RichTextLabel

# ---------- побудова ----------
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s in Db.ROCKS:
		rocks[s] = true
	view = preload("res://scripts/View3D.gd").new()
	add_child(view)
	view.setup(rocks)
	for r in [Rect2(8, 4, 980, 84), Rect2(996, 4, 276, 600), Rect2(8, 600, 780, 196), Rect2(796, 612, 476, 184)]:
		var pc := PanelContainer.new(); pc.position = r.position; pc.size = r.size
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pc)
	fx_layer = Node2D.new(); add_child(fx_layer)
	_build_ui()

func _build_ui() -> void:
	var top := HBoxContainer.new()
	top.position = Vector2(26, 12); top.size = Vector2(800, 40)
	add_child(top)
	var lt := Label.new(); lt.text = "Черга ходів:"; top.add_child(lt)
	order_box = HBoxContainer.new(); top.add_child(order_box)
	hint_lbl = RichTextLabel.new(); hint_lbl.bbcode_enabled = true; hint_lbl.scroll_active = false
	hint_lbl.position = Vector2(26, 62); hint_lbl.size = Vector2(950, 26)
	hint_lbl.add_theme_font_size_override("normal_font_size", 15)
	add_child(hint_lbl)

	var acts := HBoxContainer.new()
	acts.position = Vector2(26, 618); acts.add_theme_constant_override("separation", 8)
	add_child(acts)
	b_def = _btn("Захист  X", acts, func(): _on_def()); _ico(b_def, "edged-shield", "#3a6ad0")
	b_wait = _btn("Чекати  Y", acts, func(): _on_wait()); _ico(b_wait, "sands-of-time", "#8a6a30")
	b_auto = _btn("Автобій  LT", acts, func(): _set_auto(not auto_b)); _ico(b_auto, "clockwork", "#5a7a4a")
	b_run = _btn("Відступ", acts, func(): _end_battle("run")); _ico(b_run, "run", "#8a3a30")
	b_act = _btn("Вміння  R", acts, func(): use_active()); _ico(b_act, "crossed-swords", "#8a5ac8")
	var mv := VBoxContainer.new(); mv.add_theme_constant_override("separation", 2); add_child(mv)
	mv.position = Vector2(1062, 618); mv.custom_minimum_size = Vector2(196, 0)
	mana_lbl = Label.new(); mana_lbl.add_theme_font_size_override("font_size", 15)
	mana_lbl.add_theme_color_override("font_color", Color("#bfe0ff")); mv.add_child(mana_lbl)
	mana_bar = ProgressBar.new(); mana_bar.custom_minimum_size = Vector2(150, 14); mana_bar.show_percentage = false
	var mb_bg := StyleBoxFlat.new(); mb_bg.bg_color = Color("#101828"); mb_bg.set_corner_radius_all(6); mb_bg.border_color = Color("#3a5a8a"); mb_bg.set_border_width_all(1)
	var mb_fg := StyleBoxFlat.new(); mb_fg.bg_color = Color("#4a9aff"); mb_fg.set_corner_radius_all(6)
	mana_bar.add_theme_stylebox_override("background", mb_bg); mana_bar.add_theme_stylebox_override("fill", mb_fg); mv.add_child(mana_bar)
	rage_lbl = Label.new(); rage_lbl.add_theme_font_size_override("font_size", 14); rage_lbl.add_theme_color_override("font_color", Color("#e0b0ff")); mv.add_child(rage_lbl)
	rage_bar = ProgressBar.new(); rage_bar.custom_minimum_size = Vector2(150, 10); rage_bar.show_percentage = false; rage_bar.max_value = 100
	var rb_fg := StyleBoxFlat.new(); rb_fg.bg_color = Color("#b060ff"); rb_fg.set_corner_radius_all(5)
	rage_bar.add_theme_stylebox_override("background", mb_bg); rage_bar.add_theme_stylebox_override("fill", rb_fg); mv.add_child(rage_bar)
	b_pal = Button.new(); b_pal.text = "Частокіл"; b_pal.custom_minimum_size = Vector2(150, 30); b_pal.add_theme_font_size_override("font_size", 13)
	b_pal.tooltip_text = "Навичка героя «Фортифікатор»: у першому раунді поставити частокіл перед стрільцями."
	b_pal.pressed.connect(func(): place_palisade()); mv.add_child(b_pal)
	b_speed = Button.new(); b_speed.custom_minimum_size = Vector2(90, 30); b_speed.add_theme_font_size_override("font_size", 14)
	b_speed.focus_mode = Control.FOCUS_NONE; b_speed.tooltip_text = "Швидкість бою (на Steam Deck — кнопка ⧉ View або натиск правого стіка)"; b_speed.pressed.connect(_cycle_speed); mv.add_child(b_speed); _speed_lbl()
	b_tpl = Button.new(); b_tpl.custom_minimum_size = Vector2(150, 30); b_tpl.add_theme_font_size_override("font_size", 13); b_tpl.visible = false
	b_tpl.tooltip_text = "Шаблони розстановки: клацніть, щоб застосувати наступний збережений шаблон"; b_tpl.pressed.connect(_tpl_next); mv.add_child(b_tpl)
	b_tpl_save = Button.new(); b_tpl_save.custom_minimum_size = Vector2(150, 30); b_tpl_save.add_theme_font_size_override("font_size", 13); b_tpl_save.visible = false
	b_tpl_save.text = "Зберегти шаблон"; b_tpl_save.pressed.connect(_tpl_save); mv.add_child(b_tpl_save)
	b_deploy = Button.new(); b_deploy.text = "До бою! (Start)"; b_deploy.custom_minimum_size = Vector2(170, 30); b_deploy.add_theme_font_size_override("font_size", 14)
	b_deploy.pressed.connect(func(): _end_deploy()); mv.add_child(b_deploy); b_deploy.visible = false
	# книга заклинань і 6 швидких клітинок (останні використані)
	b_book = Button.new(); b_book.text = "Книга заклинань\nL1 / R1"; b_book.position = Vector2(26, 672); b_book.size = Vector2(196, 104); b_book.focus_mode = Control.FOCUS_NONE
	b_book.icon = Db.skill_icon("spell-book", Color("#4a2a6a"), Color("#ffe9b0")); b_book.add_theme_constant_override("icon_max_width", 40); b_book.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER; b_book.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b_book.add_theme_font_size_override("font_size", 16); b_book.pressed.connect(open_book); add_child(b_book)
	spell_box = GridContainer.new(); spell_box.columns = 3
	spell_box.position = Vector2(230, 672); spell_box.size = Vector2(542, 104)
	spell_box.add_theme_constant_override("h_separation", 6); spell_box.add_theme_constant_override("v_separation", 6)
	add_child(spell_box)
	for sp in Db.SPELLS:
		var b := Button.new()
		b.text = "%s · %d" % [sp.n, sp.cost]; b.visible = false
		if sp.has("rage"): b.modulate = Color("#ead0ff")
		b.icon = Db.skill_icon(SPELL_IC.get(sp.id, "magic-swirl"), Color(SpellBook.school_of(sp.id)[3]), Color.WHITE); b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 26); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.set_meta("id", sp.id)
		b.tooltip_text = _spell_ds(sp)
		b.pressed.connect(func(): _pick_spell(sp.id))
		b.add_theme_font_size_override("font_size", 14); b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(176, 48); b.clip_text = true
		spell_box.add_child(b)

	log_box = RichTextLabel.new()
	log_box.position = Vector2(818, 628); log_box.size = Vector2(238, 154)   # не заходить під кнопку швидкості
	log_box.bbcode_enabled = true; log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 14)
	add_child(log_box)
	move_child(mv, -1)   # панель мани й швидкості — поверх журналу

	var side := VBoxContainer.new()
	side.position = Vector2(1014, 18); side.size = Vector2(244, 580)
	add_child(side)
	var l1 := Label.new(); l1.text = "Ваша армія"; l1.add_theme_font_size_override("font_size", 24); l1.add_theme_color_override("font_color", Color("#e8c77a")); l1.add_theme_font_override("font", Db.font(true)); side.add_child(l1)
	me_box = RichTextLabel.new(); me_box.bbcode_enabled = true; me_box.fit_content = true
	me_box.custom_minimum_size = Vector2(244, 10); me_box.add_theme_font_size_override("normal_font_size", 14)
	side.add_child(me_box)
	var l2 := Label.new(); l2.text = "Суперник"; l2.add_theme_font_size_override("font_size", 24); l2.add_theme_color_override("font_color", Color("#e8c77a")); l2.add_theme_font_override("font", Db.font(true)); side.add_child(l2)
	foe_box = RichTextLabel.new(); foe_box.bbcode_enabled = true; foe_box.fit_content = true
	foe_box.custom_minimum_size = Vector2(244, 10); foe_box.add_theme_font_size_override("normal_font_size", 14)
	side.add_child(foe_box)

	book = SpellBook.new(); book.battle = self
	book.picked.connect(func(id: String): if spell_mode != id: _pick_spell(id))

	result_panel = PanelContainer.new()
	result_panel.position = Vector2(220, 200); result_panel.size = Vector2(560, 300)
	result_panel.visible = false
	add_child(result_panel)
	var rv := VBoxContainer.new(); result_panel.add_child(rv)
	result_lbl = RichTextLabel.new(); result_lbl.bbcode_enabled = true; result_lbl.fit_content = true
	result_lbl.custom_minimum_size = Vector2(540, 120); result_lbl.add_theme_font_size_override("normal_font_size", 18)
	rv.add_child(result_lbl)
	var rb := Button.new(); rb.text = "Далі (A / Enter)"; rb.custom_minimum_size = Vector2(0, 50)
	rb.pressed.connect(func(): finished.emit(over))
	rv.add_child(rb)
	var rpb := Button.new(); rpb.text = "Повтор бою"; rpb.custom_minimum_size = Vector2(0, 44)
	rpb.pressed.connect(play_replay)
	rv.add_child(rpb)
	add_child(book)

func _ico(b: Button, ic: String, bg: String) -> void:
	b.icon = Db.skill_icon(ic, Color(bg), Color.WHITE); b.add_theme_constant_override("icon_max_width", 26)

func _btn(t: String, parent: Node, cb: Callable) -> Button:
	var b := Button.new(); b.text = t; b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(cb); parent.add_child(b); return b

func _panel_bg(c: Control) -> void:
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(1, 1, 1, 0.55); sb.set_corner_radius_all(10)
	sb.content_margin_left = 8; sb.content_margin_right = 8; sb.content_margin_top = 4
	c.add_theme_stylebox_override("normal", sb)

# ---------- геометрія ----------
func ctr(c: int, r: int) -> Vector2:
	return Vector2(BX + W * (c + 0.5 * (r & 1)) + W / 2, BY + (R + 1.5 * R * r) * SQ)

func hex_pts(c: int, r: int, k := 1.0) -> PackedVector2Array:
	var p := ctr(c, r); var a := PackedVector2Array()
	for i in 6:
		var ang := deg_to_rad(60 * i - 30)
		a.append(p + Vector2(cos(ang) * R * k, sin(ang) * R * SQ * k))
	return a

func nb(c: int, r: int) -> Array:
	var d := [[1, 0], [1, -1], [0, -1], [-1, 0], [0, 1], [1, 1]] if (r & 1) else [[1, 0], [0, -1], [-1, -1], [-1, 0], [-1, 1], [0, 1]]
	var out := []
	for v in d:
		var x: int = c + v[0]; var y: int = r + v[1]
		if x >= 0 and y >= 0 and x < C and y < RW:
			out.append(Vector2i(x, y))
	return out

func cube(c: int, r: int) -> Vector3i:
	var q := c - (r - (r & 1)) / 2
	return Vector3i(q, r, -q - r)

func dist(a: Vector2i, b: Vector2i) -> int:
	var p := cube(a.x, a.y); var q := cube(b.x, b.y)
	return maxi(maxi(absi(p.x - q.x), absi(p.y - q.y)), absi(p.z - q.z))

func pos(u: BUnit) -> Vector2i:
	return Vector2i(u.c, u.r)

func is_rock(c: int, r: int) -> bool:
	return rocks.has("%d,%d" % [c, r]) or xrocks.has(Vector2i(c, r)) or terr.get(Vector2i(c, r), "") == "w"

func at(c: int, r: int) -> BUnit:
	for u in units:
		if u.count > 0 and u.c == c and u.r == r:
			return u
	return null

func pick_hex(p: Vector2) -> Vector2i:
	return view.pick(p)

func _old_pick_hex(p: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1); var bd := 1e9
	for r in RW:
		for c in C:
			var d := (ctr(c, r) - p) * Vector2(1, 1.0 / SQ)
			if d.length() < bd:
				bd = d.length(); best = Vector2i(c, r)
	return best if bd < R else Vector2i(-1, -1)

# ---------- характеристики ----------
func U(u: BUnit) -> Dictionary:
	return Db.U[u.t]

func spd(u: BUnit) -> int:
	return maxi(1, int(U(u).sp) + u.b_sp + (int(hb.get("spd", 0)) if u.side == "me" else 0))

func ini(u: BUnit) -> int:
	return int(U(u).init) + u.b_i + (int(hb.get("init", 0)) if u.side == "me" else 0)

func me_b(u: BUnit, k: String, d = 0):
	return hb.get(k, d) if u.side == "me" else d

func spell_lim() -> int:
	return 2 if hb.get("two", false) else 1

func aura_b(u: BUnit) -> int:
	for v in nb(u.c, u.r):
		var x := at(v.x, v.y)
		if x and x != u and x.side == u.side and x.has("aura"):
			return 2
	return 0

func atk_of(u: BUnit) -> int:
	return int(U(u).a) + u.b_a + u.rk + aura_b(u) + (int(hb.get("atk", 0)) if u.side == "me" else 0)

func def_of(u: BUnit) -> int:
	return int(U(u).d) + u.b_d + u.rk + (4 if u.def else 0) + aura_b(u) + (int(hb.get("def", 0)) if u.side == "me" else 0)

func reach(s: BUnit) -> Dictionary:
	var sp := spd(s) - s.mv
	var fly := s.has("fly")
	var m := {}
	var seen := {Vector2i(s.c, s.r): true}
	var q := [[s.c, s.r, 0]]
	while q.size() > 0:
		var cur: Array = q.pop_front()
		if cur[2] >= sp:
			continue
		for v in nb(cur[0], cur[1]):
			if seen.has(v):
				continue
			var free := not is_rock(v.x, v.y) and at(v.x, v.y) == null
			if not free and not fly:
				continue
			seen[v] = true
			if free:
				m[v] = cur[2] + 1
			q.append([v.x, v.y, cur[2] + 1])
	return m

func adj_foe(s: BUnit) -> bool:
	for v in nb(s.c, s.r):
		var u := at(v.x, v.y)
		if u and u.side != s.side:
			return true
	return false

func can_shoot(s: BUnit) -> bool:
	return s.shots > 0 and not adj_foe(s)

func melee_spot(s: BUnit, f: BUnit, m = null):
	if dist(pos(s), pos(f)) == 1:
		return pos(s)
	if m == null:
		m = reach(s)
	var best = null; var bd := 99
	for v in nb(f.c, f.r):
		if m.has(v) and m[v] < bd:
			bd = m[v]; best = v
	return best

func can_act(s: BUnit) -> bool:
	if can_shoot(s) or adj_foe(s):
		return true
	var m := reach(s)
	if m.is_empty():
		return false
	for u in units:
		if u.side != s.side and u.count > 0 and melee_spot(s, u, m) != null:
			return true
	return false

func morale(t: String, types: Array) -> int:
	if Db.has_ab(t, "nomorale"): return 0
	var r: String = Db.U[t].race
	var a := Db.align_of(t)
	if types.size() > 1 and types.all(func(x): return Db.U[x].race == r):
		return 1
	var hate: Array = Db.HATE.get(a, [])
	if a != "neutral" and not Db.has_ab(t, "fearless") and types.any(func(x): return hate.has(Db.align_of(x))):
		return -1
	if a != "neutral" and types.size() > 1 and types.all(func(x): return Db.align_of(x) == a):
		return 1
	return 0

# ---------- бойова механіка ----------
func roll(a: BUnit, b: BUnit, mult: float, rg: bool) -> int:
	var t := U(a); var u := U(b)
	var base: float = a.count * (t.dmg[0] + randf() * (t.dmg[1] - t.dmg[0]))
	var d_eff: float = 0.0 if a.has("magic") else def_of(b) * (0.5 if a.has("pierce") else 1.0)
	var mod := clampf(1.0 + 0.06 * (atk_of(a) - d_eff), 0.3, 2.5)
	if b.has("tough"): mult *= 0.7
	if b.has("struct") and a.t in ["ram", "catapult"]: mult *= 3.0    # облогові машини руйнують мури
	if rg and b.has("shieldwall"): mult *= 0.5
	if a.has("rage") and a.count < a.n0 / 2.0: mult *= 1.5
	var mor_v: int = a.mor
	if a.side == "me" and mor_v < 0 and int(hb.get("insp", 0)) >= 1: mor_v = 0
	mult *= 1.0 + 0.1 * mor_v + 0.05 * a.rk
	if not rg and a.side == "me": mult *= 1.0 + float(hb.get("melee", 0))
	if b.side == "me": mult *= 1.0 - float(hb.get("wall", 0))
	if a.has("holy") and Db.align_of(b.t) == "evil": mult *= 1.5
	if rg and a.side == "me": mult *= 1.0 + float(hb.get("rng", 0))
	if rg and terr.get(pos(b), "") in ["f", "u"]: mult *= 0.7          # ліс і руїни прикривають від стріл
	if not rg and terr.get(pos(b), "") == "u": mult *= 0.9      # за руїнами легше боронитися
	if terr.get(pos(b), "") == "d": mult *= 1.15                # у броді важко стояти
	if a.side == "me" and fatigue >= 85: mult *= 0.9
	match weather:
		"rain": if rg: mult *= 0.8
		"sand": if rg: mult *= 0.75
		"snow": if rg: mult *= 0.85
		"fog": if rg and dist(pos(a), pos(b)) > 4: mult *= 0.7
		"night": if str(U(a).get("race", "")) == "undead": mult *= 1.2
	if terr.get(pos(a), "") == "h": mult *= 1.2                 # удар з пагорба сильніший
	if terr.get(pos(b), "") == "s": mult *= 1.15                # у трясовині важко боронитися
	return maxi(1, roundi(base * mod * mult))

func strike(a: BUnit, b: BUnit, mult: float, verb: String, rg := false) -> void:
	if not replaying and not auto_b and (a.side == "me" or b.side == "me"): Snd.rumble(0.18 if b.side == "foe" else 0.1, 0.0 if b.side == "foe" else 0.35, 0.07)
	fx_hit(a, b, rg)
	if b.has("evade") and not a.has("sniper") and act_on.get(a, "") != "aim" and randf() < 0.2:   # снайпер ніколи не промахується
		float_txt(b, "Ухилення", Color("#e2e8ff"))
		add_log("%s ухилилися від удару (%s)" % [b.name(), a.name().to_lower()], b.side)
		return
	var cr := ""
	var crc := (0.2 if a.has("crit") else 0.0) + (float(hb.get("crit", 0)) if a.side == "me" else 0.0)
	if a.t == "captain" and a.side == "me": crc += float(hb.get("hcrit", 0))
	if crc > 0.0 and randf() < crc:
		mult *= 2; cr = " Критичний удар!"; float_txt(a, "Крит!", Color("#ffe27a"), -14); _juice(true)
	var d := roll(a, b, mult, rg)
	var before := b.count
	var real := mini(d, b.total())
	a.dealt += real
	Snd.sfx("arrowhit" if rg else "hit", 0.9)
	if G.spirit > 0: rage = mini(100, rage + (4 if a.side == "me" else 3))
	float_txt(b, "−%d" % d, Color("#ffe0dc"))
	b.set_total(b.total() - d)
	if b.count == 0 and b.t == "captain" and b.side == "me" and hb.get("hlife", false) and not hlife_used:
		hlife_used = true
		b.set_total(maxi(1, roundi(b.hp_max() * 0.3)))
		float_txt(b, "Друге дихання!", Color("#ffe27a"), -14)
		add_log("Герой отримує друге дихання і встає з 30% здоров’я!", "me")
	add_log("%s %s %s: %d шкоди, загинуло %d%s%s" % [a.name(), verb, b.name().to_lower(), d, before - b.count, "" if b.count else ". Загін знищено!", cr], a.side)
	if b.count == 0: Snd.sfx("die", 0.9)
	elif before - b.count > 0: Snd.sfx("hurt", 0.5)
	if b.count > 0 and a.has("poison"):
		b.poison_d = maxi(1, roundi(real * 0.2)); b.poison_n = 3
		add_log("%s отруєні" % b.name(), a.side)
	if b.count > 0 and a.has("stun") and randf() < 0.2:
		b.stun = 1; float_txt(b, "Оглушено", Color("#ffd36b"), -14)
		add_log("%s оглушені й пропустять хід" % b.name(), a.side)
	if (a.has("drain") or a.drain_b) and a.count > 0:
		var was := a.count
		var gain := mini(a.n0 * a.hp_max() - a.total(), roundi(real * (1.0 if a.side == "me" and int(hb.get("drain", 0)) > 0 else 0.5)))
		if gain > 0:
			a.set_total(a.total() + gain)
			float_txt(a, "+%d" % gain, Color("#c9ffc0"), -14)
			add_log("%s п’ють кров: +%d HP%s" % [a.name(), gain, (", повстало %d" % (a.count - was)) if a.count > was else ""], a.side)

func splash(a: BUnit, b: BUnit, verb: String) -> void:
	for v in nb(b.c, b.r):
		var x := at(v.x, v.y)
		if x and x.side != a.side and x != b:
			strike(a, x, 0.5, verb)

func melee(a: BUnit, b: BUnit, moved := 0) -> void:
	var sh := a.shots > 0 or int(U(a).shots) > 0
	var charge := a.has("charge")
	var am := 1.5 if act_on.get(a, "") == "charge" else 1.0
	# комбо: ще один ваш загін поруч із ціллю — удар з флангу
	for x in units:
		if x != a and x.side == a.side and x.count > 0 and dist(pos(x), pos(b)) == 1:
			am *= 1.2; add_log("Комбо! %s б'ють з флангу разом із %s (+20%%)" % [a.name(), x.name().to_lower()], a.side); break
	act_on.erase(a)
	strike(a, b, am * (0.5 if sh else 1.0) * (1.0 + 0.1 * moved if charge else 1.0), ("з розгону (%d) атакують" % moved) if (moved and charge) else "атакують")
	if a.has("breath") and a.count > 0:
		splash(a, b, "обпікають подихом")
	if a.has("cleave") and a.count > 0:
		for v in nb(a.c, a.r):
			var x := at(v.x, v.y)
			if x and x.side != a.side and x != b:
				strike(a, x, 0.5, "зачіпають розмахом")
	var duel: bool = a.t == "captain" and a.side == "me" and hb.get("hduel", false)
	if b.count > 0 and not a.has("noret") and not duel and (not b.ret or b.has("counter")) and a.count > 0:
		b.ret = true
		strike(b, a, (0.5 if int(U(b).shots) > 0 else 1.0) * (1.0 + float(me_b(b, "ctr", 0.0))), "відповідають:")
	if a.has("twice") and a.count > 0 and b.count > 0:
		strike(a, b, 1.0, "б’ють удруге")

func shoot(a: BUnit, b: BUnit) -> void:
	a.shots -= 1
	var m := 0.5 if dist(pos(a), pos(b)) > 6 and not me_b(a, "nodist", false) and not a.has("sniper") else 1.0
	if act_on.get(a, "") == "aim": m = 1.6
	strike(a, b, m, "обстрілюють", true)
	act_on.erase(a)
	if a.has("double") and b.count > 0:
		strike(a, b, m, "вдруге стріляють у", true)
	if a.has("breath") and a.count > 0:
		splash(a, b, "обпікають подихом")

# ---------- хід бою ----------
func start(my_army: Array, foe_st: Array, title: String) -> void:
	units.clear(); flipped = false
	# звірі-компаньйони (дикобраз) — лише на боці героя, ніколи у ворожих військах
	foe_st = foe_st.filter(func(st): return not (Db.U.has(st[0]) and Db.player_only(st[0]) and not bool(Db.U[st[0]].get("rgboss", false))))
	if foe_st.is_empty(): foe_st = [["wolf", 10]]
	view.clear_units()
	var types := []
	for st in my_army:
		if not types.has(st[0]) and not Db.has_ab(st[0], "nomorale"):
			types.append(st[0])
	# автоматична розстановка: стрільці — у задньому ряду, решта — попереду
	var back := [Vector2i(0, 1), Vector2i(0, 5), Vector2i(0, 3), Vector2i(0, 2), Vector2i(0, 4), Vector2i(0, 0), Vector2i(0, 6)]
	var front := [Vector2i(1, 2), Vector2i(1, 4), Vector2i(1, 1), Vector2i(1, 5), Vector2i(1, 0), Vector2i(1, 6)]
	var i := 0
	for st in my_army:
		if i >= Db.SLOT.size():
			break
		var ranged: bool = int(Db.U[st[0]].get("shots", 0)) > 0
		var pref: Array = back if ranged else front
		var alt: Array = front if ranged else back
		var cell: Vector2i = pref.pop_front() if pref.size() > 0 else alt.pop_front()
		units.append(BUnit.new(st[0], "me", cell.x, cell.y, st[1], morale(st[0], types)))
		i += 1
	units.append(BUnit.new("captain", "me", 1, 3, 1, 0))
	if pet_t != "" and Db.U.has(pet_t):
		for cell in [Vector2i(0, 3), Vector2i(0, 2), Vector2i(0, 4), Vector2i(1, 2), Vector2i(1, 4), Vector2i(0, 1), Vector2i(0, 5)]:
			if at(cell.x, cell.y) == null:
				var pu := BUnit.new(pet_t, "me", cell.x, cell.y, pet_n, 1); pu.pet = true
				if pet_lvl >= 3: pu.b_a += 2
				if pet_lvl >= 5: pu.b_sp += 1
				if pet_lvl >= 7: pu.b_d += 3
				if pet_lvl >= 10: pu.b_a += 3; pu.mor = 2
				units.append(pu); break
	if ally_t != "" and Db.U.has(ally_t):
		for cell in [Vector2i(1, 0), Vector2i(1, 6), Vector2i(0, 0), Vector2i(0, 6), Vector2i(1, 1), Vector2i(1, 5)]:
			if cell.y < RW and at(cell.x, cell.y) == null:
				var au := BUnit.new(ally_t, "me", cell.x, cell.y, ally_n, 0); au.pet = true; units.append(au); break
	if siege:
		for et in engines:
			for cell in [Vector2i(0, 1), Vector2i(0, 5), Vector2i(0, 0), Vector2i(0, 6), Vector2i(1, 0), Vector2i(1, 6)]:
				if cell.y < RW and at(cell.x, cell.y) == null:
					var eu := BUnit.new(et, "me", cell.x, cell.y, 1, 1); eu.pet = true; units.append(eu); break
	for u in units:
		if u.side == "me" and ranks.has(u.t): u.rk = int(ranks[u.t])
		if u.side == "me" and not replaying and map_mode and G.vet_n.has(u.t) and not u.pet:
			u.vname = str(G.vet_n[u.t]); u.b_a += 2; u.b_d += 2
		if u.side == "me" and u.shots > 0: u.shots += int(hb.get("shots", 0))
	i = 0
	for st in foe_st:
		if i >= Db.FSLOT.size(): break   # місць для ворожих загонів — 7
		units.append(BUnit.new(st[0], "foe", Db.FSLOT[i][0], Db.FSLOT[i][1], int(st[1])))
		i += 1
	_gen_terrain()
	act_used = {}; act_on = {}; palisade_n = 0; timed = []
	if fatigue >= 60:
		for u in units: if u.side == "me" and u.t != "captain": u.mor = maxi(-2, u.mor - 1)
	if view.has_method("set_weather"): view.set_weather(weather)

	rage = 5 * G.spirit
	for u in units:
		view.add_unit(u)
	log_box.clear()
	rec = [["init", _snap_units(true)]]; _rec_n = units.size()
	if weather != "": add_log("Погода — " + WEATHER_N[weather], "")
	if foe_hero > 0: add_log("Військо веде %s: щодругий раунд чаклує%s." % [foe_name if foe_name != "" else "ворожий герой", {"bolt": " (улюблене — блискавка)", "slow": " (любить уповільнювати)", "heal": " (лікує своїх)"}.get(foe_style, "")], "foe")
	for u in units:
		if u.side == "me" and u.t in cmd_t: u.b_a += 2; u.b_d += 2
	if cmd_t.size() > 0: add_log("Командири ведуть загони: %s (+2 атаки й захисту)." % ", ".join(cmd_t.map(func(t): return Db.U[t].n)), "me")
	if fatigue >= 60: add_log("Армія втомлена: бойовий дух −1%s. Перемога або відпочинок у замку повністю відновлять дух." % (", шкода −10%" if fatigue >= 85 else ""), "me")
	if ally_t != "": add_log("На допомогу прийшли союзники: %s ×%d" % [Db.U[ally_t].n, ally_n], "me")
	over = ""; round_n = 1; busy = false; auto_b = false; spell_mode = ""; hlife_used = false
	boss_phase = 0; _boss_hp0 = 0; _wx_changed = false
	_trig = true   # курок спершу треба відпустити: на Steam Deck вісь курка може «стояти» натиснутою й вмикати автобій
	mana = mana_max + int(hb.get("start_mana", 0))
	if int(hb.get("insp", 0)) >= 2:
		for u in units:
			if u.side == "me" and u.t != "captain": u.mor = mini(2, u.mor + 1)
	result_panel.visible = false
	book.close(); _quick_fill()
	add_log("[b]Бій: %s[/b]" % title, "")
	if FORMATIONS_ON: _apply_formation()
	if deploy_on and not hotseat and not auto_b:
		_start_deploy(); return
	new_round()
	begin()

# ---------- розстановка перед боєм ----------
func _deploy_ok(v: Vector2i) -> bool:
	return v.x >= 0 and v.x <= 2 and v.y >= 0 and v.y < RW and not is_rock(v.x, v.y) and not xrocks.has(v) and not walls.has(v)

## шаблони розстановки й запам'ятована розстановка — тимчасово вимкнені (замість них — автоматична)
const FORMATIONS_ON := false

func _apply_formation() -> void:
	var fm: Dictionary = G.formation if "formation" in G else {}
	if fm.is_empty() or siege_def: return
	for u in units:
		if u.side != "me" or u.pet or not fm.has(u.t): continue
		var v := Vector2i(int(fm[u.t][0]), int(fm[u.t][1]))
		if not _deploy_ok(v): continue
		var o := at(v.x, v.y)
		if o == u: continue
		if o == null:
			u.c = v.x; u.r = v.y
		elif o.side == "me" and not o.pet:
			o.c = u.c; o.r = u.r; u.c = v.x; u.r = v.y
	for u in units: if view.squads.has(u): view.squads[u].root.position = view.hex_pos(u.c, u.r)

# ---------- швидкість бою ----------
func _speed_lbl() -> void:
	b_speed.text = "Швидкість ×%d" % int(Snd.cfg.get("speed", 1.0))

func _cycle_speed() -> void:
	var sp := int(Snd.cfg.get("speed", 1.0))
	sp = {1: 2, 2: 4, 4: 1}.get(sp, 1)
	Snd.cfg.speed = float(sp); Snd.save_cfg(); Engine.time_scale = float(sp); _speed_lbl()

# ---------- шаблони розстановки (3 слоти) ----------
func _tpl_label() -> void:
	var tp: Array = G.get("ftemplates") if G.get("ftemplates") != null else []
	b_tpl.text = "Шаблон %d з 3%s" % [_tpl_i + 1, "" if _tpl_i < tp.size() and not (tp[_tpl_i] as Dictionary).is_empty() else " (порожній)"]
	b_tpl_save.text = "Зберегти в шаблон %d" % (_tpl_i + 1)

func _tpl_next() -> void:
	_tpl_i = (_tpl_i + 1) % 3
	var tp: Array = G.ftemplates
	if _tpl_i < tp.size() and not (tp[_tpl_i] as Dictionary).is_empty():
		var keep: Dictionary = G.formation; G.formation = tp[_tpl_i]; _apply_formation(); G.formation = keep
		hint = "Застосовано шаблон %d." % (_tpl_i + 1)
	else: hint = "Шаблон %d порожній — розставте загони й натисніть «Зберегти»." % (_tpl_i + 1)
	_tpl_label(); refresh()

func _tpl_save() -> void:
	var fm := {}
	for u in units: if u.side == "me" and not u.pet and not u.has("struct"): fm[u.t] = [u.c, u.r]
	while G.ftemplates.size() < 3: G.ftemplates.append({})
	G.ftemplates[_tpl_i] = fm; G.save(); hint = "Розстановку збережено в шаблон %d." % (_tpl_i + 1); _tpl_label(); refresh()

func _start_deploy() -> void:
	deploying = true; deploy_sel = null; b_deploy.visible = true
	b_tpl.visible = FORMATIONS_ON; b_tpl_save.visible = FORMATIONS_ON
	if FORMATIONS_ON: _tpl_label()
	hint = "Розстановка: стрільці вже позаду. Щоб переставити — торкніться свого загону, потім клітинки в перших трьох стовпцях (або іншого загону — поміняються місцями). Готові — «До бою!»"
	add_log("Розставте загони перед боєм.", "")
	refresh()

func _deploy_click(h: Vector2i) -> void:
	var u := at(h.x, h.y)
	if deploy_sel == null:
		if u and u.side == "me" and not u.pet and not u.has("struct"):
			deploy_sel = u; hint = "Обрано: %s. Тепер — куди поставити." % u.name()
		refresh(); return
	if u == deploy_sel:
		deploy_sel = null; refresh(); return
	if not _deploy_ok(h) or (u != null and (u.side != "me" or u.pet or u.has("struct"))):
		hint = "Сюди не можна: лише вільні клітинки в перших трьох стовпцях або власні загони."; refresh(); return
	var from := pos(deploy_sel)
	if u: u.c = from.x; u.r = from.y; view.squads[u].root.position = view.hex_pos(u.c, u.r)
	deploy_sel.c = h.x; deploy_sel.r = h.y; view.squads[deploy_sel].root.position = view.hex_pos(h.x, h.y)
	Snd.sfx("click", 0.6)
	deploy_sel = null; hint = "Ще переставити — або «До бою!»"
	refresh()

func _end_deploy() -> void:
	if not deploying: return
	deploying = false; deploy_sel = null; b_deploy.visible = false; hint = ""
	b_tpl.visible = false; b_tpl_save.visible = false
	var fm := {}
	for u in units: if u.side == "me" and not u.pet and not u.has("struct"): fm[u.t] = [u.c, u.r]
	if FORMATIONS_ON and "formation" in G: G.formation = fm
	if not rec.is_empty(): rec[0] = ["init", _snap_units(true)]
	new_round()
	begin()

func _gen_terrain() -> void:
	xrocks = {}; terr = {}
	var rng := RandomNumberGenerator.new(); rng.randomize()
	var occ := {}
	for u in units: occ[pos(u)] = true
	var cand := []
	for r in RW:
		for c in range(2, C - 2):
			var v := Vector2i(c, r)
			if not occ.has(v) and not rocks.has("%d,%d" % [c, r]): cand.append(v)
	cand.shuffle()
	for i in rng.randi_range(1, 3):
		if cand.size() > 0: xrocks[cand.pop_back()] = true
	for i in rng.randi_range(2, 5):
		if cand.size() > 0: terr[cand.pop_back()] = "f"
	for i in rng.randi_range(1, 3) + (3 if biome in ["hills", "snow", "volcano"] else 0):
		if cand.size() > 0: terr[cand.pop_back()] = "h"
	if biome in ["swamp", "dead"]:
		for i in rng.randi_range(3, 5):
			if cand.size() > 0: terr[cand.pop_back()] = "s"
		for i in rng.randi_range(1, 3):
			if cand.size() > 0: terr[cand.pop_back()] = "t"
	if biome in ["dead", "desert", "hills", "volcano", "steppe"]:
		for i in rng.randi_range(1, 2):
			if cand.size() > 0: terr[cand.pop_back()] = "u"
	# річка посеред поля з бродами й мостом
	if not siege and not siege_def and biome in ["meadow", "forest", "swamp", "hills", "", "snow"] and (rng.randf() < 0.3 or force_river):
		var rc := C / 2
		var rows := range(RW); rows.shuffle()
		var fords: Array = rows.slice(0, 2); var bridge: int = rows[2]
		var clear := true
		for r in RW: if at(rc, r) != null: clear = false
		if clear:
			for r in RW:
				var rv := Vector2i(rc, r); xrocks.erase(rv)
				terr[rv] = "b" if r == bridge else ("d" if r in fords else "w")
	# кожна сторона може стояти на пагорбі чи в лісі біля свого краю
	for c0 in [1, C - 2]:
		if rng.randf() < 0.5:
			var v2 := Vector2i(c0, rng.randi_range(0, RW - 1))
			if not occ.has(v2) and not is_rock(v2.x, v2.y): terr[v2] = "f" if rng.randf() < 0.5 else "h"
	if siege_def:
		# облога вашого замку: стіна з брамою перед вашим військом
		var wc2 := 2; var gr2 := RW / 2
		walls = []
		for r in RW:
			var v7 := Vector2i(wc2, r)
			terr.erase(v7); xrocks.erase(v7)
			var u7 := at(wc2, r)
			if r == gr2:
				if u7: u7.c = wc2 + 1
				continue
			if u7: u7.c = 0 if at(0, r) == null else 1
			xrocks[v7] = true; walls.append(v7)
		var gate2 := BUnit.new("gate", "me", wc2, gr2, maxi(1, def_gate)); gate2.pet = true; units.append(gate2)
		var placed := 0
		for tr2 in [1, RW - 2, 0, RW - 1, gr2]:
			if placed >= def_towers: break
			for tc2 in [1, 0]:
				if at(tc2, tr2) == null:
					var tw2 := BUnit.new("tower", "me", tc2, tr2, 1); tw2.pet = true; units.append(tw2); placed += 1; break
		for g in def_garrison:
			var spot := Vector2i(-1, -1)
			for c3 in [3, 4]:
				for r3 in RW:
					if spot.x < 0 and at(c3, r3) == null and not xrocks.has(Vector2i(c3, r3)): spot = Vector2i(c3, r3)
			if spot.x < 0: break
			var gu := BUnit.new(g[0], "me", spot.x, spot.y, int(g[1]), 1); gu.pet = true; units.append(gu)
	if siege:
		# стіна з брамою й вежами перед ворожим військом
		var wc := C - 3; var gr := RW / 2
		walls = []
		for r in RW:
			var v3 := Vector2i(wc, r)
			terr.erase(v3); xrocks.erase(v3)
			var u0 := at(wc, r)
			if r == gr:
				if u0: u0.c = wc - 1
				continue
			if u0: u0.c = C - 1 if at(C - 1, r) == null else wc + 1
			xrocks[v3] = true; walls.append(v3)
		var gate := BUnit.new("gate", "foe", wc, gr, 1); units.append(gate)
		for tr in [1, RW - 2]:
			var tc := wc + 1
			if at(tc, tr) != null: tc = wc + 2
			if at(tc, tr) == null:
				var tw := BUnit.new("tower", "foe", tc, tr, 1); units.append(tw)
		for v4 in walls: xrocks.erase(v4)
		for v4 in walls: xrocks[v4] = true
	if view.has_method("set_terrain"): view.set_terrain(terr, xrocks.keys().filter(func(v5): return not walls.has(v5)).reduce(func(acc, v6): acc[v6] = true; return acc, {}))
	if siege or siege_def: view.set_walls(walls)

# ---------- активні вміння загонів (раз за бій, не забирають хід) ----------
const ACT := {"charge": ["Натиск", "Наступна атака ближнього бою ×1.5, +1 до швидкості до кінця бою.", "roar"],
	"mheal": ["Масове зцілення", "Лікує всі ваші загони (повертає полеглих).", "heal"],
	"mshield": ["Магічний щит", "+3 захисту всім вашим загонам до кінця бою.", "magic"],
	"aim": ["Прицільний постріл", "Наступний постріл ×1.6, без штрафу за відстань і без ухилення.", "draw"],
	"rally": ["Бойовий клич", "+1 до бойового духу цьому загону й сусідам.", "roar"]}

func active_of(u: BUnit) -> String:
	if u == null or u.side != "me" or u.t == "captain": return ""
	if u.has("healer"): return "mheal"
	if u.has("magic"): return "mshield"
	if u.has("charge"): return "charge"
	if int(U(u).shots) > 0: return "aim"
	return "rally"

func use_active() -> void:
	var s := cur()
	if busy or over != "" or s == null or s.side != "me" or auto_b: return
	var a := active_of(s)
	if a == "" or act_used.has(s): return
	act_used[s] = true
	Snd.sfx(ACT[a][2])
	match a:
		"charge":
			act_on[s] = "charge"; s.b_sp += 1; float_txt(s, "Натиск!", Color("#ffd36b"))
		"aim":
			act_on[s] = "aim"; float_txt(s, "Приціл!", Color("#ffe27a"))
		"mheal":
			for x in units:
				if x.side == "me" and x.count > 0:
					var w := mini(x.n0 * x.hp_max() - x.total(), s.count * 5)
					if w > 0: x.set_total(x.total() + w); float_txt(x, "+%d" % w, Color("#c9ffc0"), -14)
			fx_boom(s, Color("#9affb0"))
		"mshield":
			for x in units:
				if x.side == "me" and x.count > 0: x.b_d += 3; float_txt(x, "+3 зах.", Color("#bfe0ff"), -14)
			fx_boom(s, Color("#7ab8ff"))
		"rally":
			for x in units:
				if x.side == "me" and x.count > 0 and (x == s or dist(pos(x), pos(s)) == 1):
					x.mor = mini(2, x.mor + 1); float_txt(x, "Дух +1", Color("#ffe27a"), -14)
	add_log("%s: %s" % [s.name(), ACT[a][0]], "me")
	refresh()

func _foe_hero_cast() -> void:
	if foe_hero <= 0 or over != "" or round_n % 2 == 1: return
	var mine := units.filter(func(u): return u.side == "me" and u.count > 0)
	var theirs := units.filter(func(u): return u.side == "foe" and u.count > 0 and not u.has("struct"))
	if mine.is_empty() or theirs.is_empty(): return
	var r := randi() % 3
	match foe_style:
		"bolt": r = 0 if randf() < 0.75 else r
		"slow": r = 1 if randf() < 0.75 else r
		"heal": r = 2 if randf() < 0.75 else r
	if r == 2:
		var w: BUnit = null; var ww := 0
		for x in theirs:
			var lost: int = x.n0 * x.hp_max() - x.total()
			if lost > ww: ww = lost; w = x
		if w != null and ww > 0:
			var hv := mini(ww, 35 * foe_hero)
			w.set_total(w.total() + hv); view.spell_fx("heal", w, "foe"); float_txt(w, "+%d" % hv, Color("#c9ffc0"))
			add_log("Ворожий герой зцілює %s (+%d)" % [w.name().to_lower(), hv], "foe"); Snd.sfx("heal"); return
	mine.sort_custom(func(a, b): return a.total() > b.total())
	var t: BUnit = mine[0]
	if r == 1:
		t.b_sp -= 1; view.spell_fx("slow", t, "foe"); float_txt(t, "Уповільнення", Color("#a0a0ff"))
		add_log("Ворожий герой уповільнює %s" % t.name().to_lower(), "foe"); Snd.sfx("magic")
	else:
		var dv := 30 * foe_hero; var bc: int = t.count
		t.set_total(t.total() - dv); view.spell_fx("bolt", t, "foe"); float_txt(t, "−%d" % dv, Color("#ffb0a0"))
		add_log("Ворожий герой б'є блискавкою: %s втрачають %d" % [t.name().to_lower(), bc - t.count], "foe"); Snd.sfx("spell")

func place_palisade() -> void:
	if round_n > 1 or palisade_n >= int(hb.get("palis", 0)) or over != "": return
	var rows := []
	for u in units:
		if u.side == "me" and int(U(u).shots) > 0: rows.append(u.r)
	if rows.is_empty(): rows = [2, 3, 4]
	for r0 in rows + [1, 2, 3, 4, 5]:
		var v := Vector2i(2, r0)
		if r0 >= 0 and r0 < RW and at(v.x, v.y) == null and not is_rock(v.x, v.y):
			xrocks[v] = true; palisade_n += 1
			view.set_walls([v]); Snd.sfx("metal")
			add_log("Герой ставить частокіл", "me"); refresh(); return

# ---------- автоматичний частокіл і навички героя на початку раунду ----------
func _timed_tick() -> void:
	var keep := []
	for e in timed:
		if round_n >= int(e[3]):
			var u: BUnit = e[0]; u.set(e[1], int(u.get(e[1])) - int(e[2]))
		else: keep.append(e)
	timed = keep

func _round_start() -> void:
	if hotseat or replaying or over != "": return
	if round_n == 1 and int(hb.get("palis", 0)) > 0: _auto_palisade()
	if round_n in G.hero_skill_rounds(): _hero_skill()

func _auto_palisade() -> void:
	var rows := []
	for u in units:
		if u.side == "me" and u.count > 0 and int(U(u).shots) > 0 and not rows.has(u.r): rows.append(u.r)
	if rows.is_empty(): rows = [3]
	var put := []
	for r0 in rows.slice(0, 3):
		var v := Vector2i(2, r0)
		if r0 >= 0 and r0 < RW and at(v.x, v.y) == null and not is_rock(v.x, v.y) and not xrocks.has(v):
			xrocks[v] = true; put.append(v)
	if put.size():
		view.set_walls(put); Snd.sfx("metal")
		add_log("Перед стрільцями з'явився частокіл (%d)" % put.size(), "me")

func _strongest(pool: Array) -> BUnit:
	var best: BUnit = null; var bv := -1.0
	for x in pool:
		var v: float = float(x.total()) * (1.0 + float(U(x).a) / 10.0)
		if v > bv: bv = v; best = x
	return best

func _skill_hit(t: BUnit, dmg: int, fx: String, col: Color, what: String) -> void:
	view.spell_fx(fx, t, "me"); fx_boom(t, col); var b: int = t.count
	float_txt(t, "−%d" % dmg, col); t.set_total(t.total() - dmg)
	add_log("%s вражає %s: загинуло %d%s" % [what, t.name().to_lower(), b - t.count, "" if t.count else ". Загін знищено!"], "me")

func _hero_skill() -> void:
	var hid: String = str(G.hero_id)
	if not G.HERO_SKILL.has(hid): return
	var k: int = hero_int
	var nm: String = G.HERO_SKILL[hid].n
	var foes: Array = units.filter(func(x): return x.side == "foe" and x.count > 0 and not x.has("struct"))
	var mine: Array = units.filter(func(x): return x.side == "me" and x.count > 0 and not x.has("struct"))
	if foes.is_empty(): return
	add_log("[b]%s[/b] (раунд %d)" % [nm, round_n], "me")
	match hid:
		"ratybor":
			var s: int = mini(3 + G.skr("bs_r1"), 1 + k / 10 + G.skr("bs_r1"))
			var dur: int = 3 + G.skr("bs_r2")
			for x in foes:
				x.b_sp -= s; timed.append([x, "b_sp", -s, round_n + dur])
				view.spell_fx("slow", x, "me"); float_txt(x, "−%d шв." % s, Color("#a0a0ff"))
			add_log("Ворожі загони уповільнені на %d на %d раунди" % [s, dur], "me"); Snd.sfx("buff")
			if G.skr("bs_r3") > 0:
				for x in foes: _skill_hit(x, (30 + 5 * k) * G.skr("bs_r3"), "stone", Color("#d6b88a"), "Струс землі")
		"zoryana":
			var dmg: int = roundi((50 + 20 * k) * (1.0 + 0.15 * G.skr("bs_z1")))
			for x in foes:
				_skill_hit(x, dmg, "s_strike", Color("#ffe2a0"), "Залп стріл")
				if G.skr("bs_z3") > 0 and x.count > 0:
					x.b_d -= G.skr("bs_z3"); timed.append([x, "b_d", -G.skr("bs_z3"), round_n + 3])
			if G.skr("bs_z2") > 0:
				var alive: Array = foes.filter(func(x): return x.count > 0)
				if alive.size(): _skill_hit(_strongest(alive), roundi(dmg * [0.0, 0.3, 0.6, 1.0][G.skr("bs_z2")]), "s_strike", Color("#ffd080"), "Другий залп")
			Snd.sfx("spell")
		"bohdana":
			var s: int = 1 + k / 8 + G.skr("bs_b1")
			var at: int = G.skr("bs_b3")
			for x in mine:
				x.b_i += s; timed.append([x, "b_i", s, round_n + 3])
				if at > 0: x.b_a += at; timed.append([x, "b_a", at, round_n + 3])
				view.spell_fx("haste", x, "me"); float_txt(x, "+%d ініц." % s, Color("#ffd36b"))
			add_log("Ініціатива ваших військ +%d%s на 3 раунди" % [s, (", атака +%d" % at) if at > 0 else ""], "me")
			_skill_hit(_strongest(foes), roundi((40 + 8 * k) * (1.0 + 0.25 * G.skr("bs_b2"))), "bolt", Color("#ffe27a"), "Блискавка ватажка"); Snd.sfx("spell")
		"vseslav":
			var s: int = 2 + k / 6 + G.skr("bs_v1")
			var dur: int = 3 + G.skr("bs_v2")
			var hl: int = (20 + 4 * k) * G.skr("bs_v3")
			for x in mine:
				x.b_d += s; timed.append([x, "b_d", s, round_n + dur])
				view.spell_fx("stone", x, "me"); float_txt(x, "+%d зах." % s, Color("#e6e6e6"))
				if hl > 0:
					var mx: int = x.n0 * x.hp_max()
					if x.total() < mx: x.set_total(mini(mx, x.total() + hl)); float_txt(x, "+%d HP" % hl, Color("#8affa0"))
			add_log("Захист ваших військ +%d на %d раунди%s" % [s, dur, (", лікування +%d" % hl) if hl > 0 else ""], "me"); Snd.sfx("buff")
	check_end()

func new_round() -> void:
	_foe_hero_cast()
	_weather_shift()
	_timed_tick()
	_round_start()
	order.clear()
	for u in units:
		if u.count > 0:
			order.append(u)
	order.sort_custom(func(a, b): return ini(a) > ini(b) or (ini(a) == ini(b) and a.side == "me" and b.side != "me"))
	oi = 0
	spell_used = 0
	for u in units:
		u.ret = false; u.wait = false

func cur() -> BUnit:
	return order[oi] if oi < order.size() else null

func check_end() -> bool:
	var me: bool = units.any(func(u): return u.side == "me" and u.count > 0 and not u.has("struct"))
	var foe: bool = units.any(func(u): return u.side == "foe" and u.count > 0 and not u.has("struct"))
	if me and foe:
		return false
	_end_battle("win" if me else "lose")
	return true

func _foe_hp() -> int:
	var t := 0
	for u in units: if u.side == "foe" and not u.has("struct"): t += u.total()
	return t

## Бос із фазами: на половині сил кличе підмогу, на чверті — шаленіє.
func _boss_check() -> void:
	if boss_mode == "" or over != "": return
	if _boss_hp0 <= 0: _boss_hp0 = maxi(1, _foe_hp()); return
	var f := float(_foe_hp()) / float(_boss_hp0)
	if boss_phase == 0 and f < 0.55:
		boss_phase = 1
		var summ: Dictionary = {"abyss": ["imp", "hound"], "ice": ["icewolf", "yeti"], "wild": ["wolf", "boar"], "sand": ["mummy", "scorp"],
			"necro": ["skeleton", "ghost"], "drake": ["drake", "hatchling"], "swamp": ["lizard", "cavefrog"], "giant": ["orc", "ogre"]}
		var kinds: Array = summ.get(boss_mode, ["skeleton", "ghost"])
		var added := 0
		for k in kinds:
			if not Db.U.has(k): continue
			for cell in [Vector2i(C - 1, 0), Vector2i(C - 1, RW - 1), Vector2i(C - 2, 0), Vector2i(C - 2, RW - 1), Vector2i(C - 1, RW / 2)]:
				if at(cell.x, cell.y) == null and not is_rock(cell.x, cell.y) and not xrocks.has(cell):
					var n := maxi(2, int(_boss_hp0 * 0.12 / maxi(1, int(Db.U[k].hp))))
					var nu := BUnit.new(k, "foe", cell.x, cell.y, n); units.append(nu); view.add_unit(nu); added += 1; break
		Snd.sfx("roar"); view.boom(units[units.size() - 1], Color("#b04aff")) if added > 0 else null
		_juice(true)
		add_log("[b]Друга фаза![/b] Бос кличе підмогу з глибин: прибуло загонів — %d." % added, "foe")
		Snd.speak("Ви думали, що це кінець? Слуги мої, до мене!")
	elif boss_phase == 1 and f < 0.25:
		boss_phase = 2
		for u in units: if u.side == "foe" and u.count > 0 and not u.has("struct"): u.b_a += 4; u.b_sp += 1; float_txt(u, "ЛЮТЬ!", Color("#ff5a3a"))
		Snd.sfx("roar")
		add_log("[b]Третя фаза![/b] Бос шаленіє: усі вороги +4 атаки й +1 швидкості.", "foe")
		Snd.speak("Досить! Тепер ви побачите мою справжню силу!")

## Погода може змінитися посеред бою (з 3-го раунду, раз за бій).
var _wx_changed := false
func _weather_shift() -> void:
	if _wx_changed or round_n < 3 or siege or siege_def or hotseat or replaying: return
	if "--autotest" in OS.get_cmdline_user_args() or randf() > 0.25: return
	_wx_changed = true
	var opts := ["rain", "fog"] if weather == "" else [""]
	if biome == "snow": opts = ["snow"] if weather == "" else [""]
	elif biome == "desert": opts = ["sand"] if weather == "" else [""]
	var nw: String = opts[randi() % opts.size()]
	if nw == weather: return
	weather = nw
	if view.has_method("set_weather"): view.set_weather(weather)
	add_log("[b]Погода змінилася:[/b] %s" % (WEATHER_N[weather] if weather != "" else "небо прояснилось, усі штрафи погоди зникли."), "")
	Snd.sfx("buff")

func next_turn() -> void:
	if over != "" or check_end():
		return
	_boss_check()
	oi += 1
	while oi < order.size() and order[oi].count <= 0:
		oi += 1
	if oi >= order.size():
		round_n += 1
		add_log("— Раунд %d —" % round_n, "")
		new_round()
		var g := mini(1 + hero_int / 4 + int(hb.get("focus", 0)), maxi(0, mana_max - mana))
		if g > 0:
			mana += g
			add_log("Герой відновлює %d мани" % g, "me")
	begin()

func _flip() -> void:
	for u in units: u.side = "foe" if u.side == "me" else "me"
	flipped = not flipped

func begin() -> void:
	if over != "":
		return
	var s := cur()
	if hotseat:
		var orig_foe: bool = (s.side == "foe") != flipped
		if orig_foe != flipped:
			_flip(); refresh()
		add_log("— Хід гравця %d —" % (2 if flipped else 1), "")
	s.def = false; s.mv = 0; spell_mode = ""; hint = ""
	if s.poison_n > 0:
		var b: int = s.count
		s.set_total(s.total() - s.poison_d)
		float_txt(s, "−%d отрута" % s.poison_d, Color("#b6f27a"))
		add_log("%s страждають від отрути: −%d, загинуло %d" % [s.name(), s.poison_d, b - s.count], "foe" if s.side == "me" else "me")
		s.poison_n -= 1
		if s.count == 0:
			refresh(); await _pause(0.5); next_turn(); return
	if s.t == "captain" and s.side == "me" and float(hb.get("hregen", 0)) > 0 and s.top < s.hp_max():
		var hg := mini(s.hp_max() - s.top, roundi(s.hp_max() * float(hb.hregen)))
		s.set_total(s.total() + hg); float_txt(s, "+%d" % hg, Color("#c9ffc0"), -14)
		add_log("Герой відновлює %d здоров’я" % hg, "me")
	if s.stun:
		s.stun = 0
		add_log("%s оглушені й пропускають хід" % s.name(), s.side)
		refresh(); await _pause(0.6); next_turn(); return
	if s.has("healer"):
		var best: BUnit = null; var bw := 0
		for x in units:
			if x.side == s.side and x.count > 0:
				var w := x.n0 * x.hp_max() - x.total()
				if w > bw:
					bw = w; best = x
		if best:
			var b: int = best.count
			var v := mini(bw, s.count * 4)
			best.set_total(best.total() + v)
			float_txt(best, "+%d" % v, Color("#c9ffc0"), -14)
			add_log("%s лікують %s: +%d HP%s" % [s.name(), best.name().to_lower(), v, (", повернулося %d" % (best.count - b)) if best.count > b else ""], s.side)
	if s.has("regen") and s.top < s.hp_max():
		s.top = s.hp_max()
		float_txt(s, "+реген", Color("#c9ffc0"))
		add_log("%s: регенерація вилікувала пораненого бійця" % s.name(), s.side)
	if s.side == "me" and not auto_b:
		cursor = pos(s)
	refresh()
	if s.side == "me" and s.has("struct") and (int(U(s).shots) == 0 or hotseat):
		add_log("%s тримає оборону" % s.name(), "me"); await _pause(0.3); next_turn(); return
	if s.side == "foe" or auto_b:
		busy = true
		refresh()
		await _pause(0.6 if s.side == "foe" else 0.4)
		if over != "":
			return
		await ai(s)
		busy = false
		next_turn()

## оцінка цілі: хто небезпечніший і кого можна добити
func _threat(s: BUnit, f: BUnit) -> float:
	var u := U(f)
	var dmg := float(f.count) * (float(u.dmg[0]) + float(u.dmg[1])) * 0.5
	var sc := dmg / maxf(1.0, float(f.total())) * 2.0
	if int(u.shots) > 0: sc += 2.5
	if f.has("healer") or f.has("magic"): sc += 1.5
	if f.t == "captain": sc += 1.0
	if f.has("struct"): sc -= 6.0
	var ud := U(s)
	var est := float(s.count) * (float(ud.dmg[0]) + float(ud.dmg[1])) * 0.5
	if est >= f.total(): sc += 3.0          # можна знищити загін повністю
	return sc

func ai(s: BUnit) -> void:
	var foes := units.filter(func(u): return u.side != s.side and u.count > 0)
	if s.has("struct") and int(U(s).shots) == 0:
		add_log("%s стоїть непохитно" % s.name(), s.side); await _pause(0.2); return
	if can_shoot(s):
		foes.sort_custom(func(a, b): return _threat(s, a) > _threat(s, b))
		await do_shoot(s, foes[0])
		return
	var m := reach(s)
	# стрілець, якого затисли: відступити в ліс чи подалі від ворогів
	if int(U(s).shots) > 0 and s.shots > 0 and m.size() > 0:
		var bv = null; var bs := -1e9
		for v in m.keys():
			var near := false
			for f in foes: if dist(v, pos(f)) <= 1: near = true
			if near: continue
			var sc2 := (2.0 if terr.get(v, "") == "f" else 0.0) - 0.1 * float(m[v])
			if sc2 > bs: bs = sc2; bv = v
		if bv != null:
			await move_to(s, bv); add_log("%s відходять на зручну позицію" % s.name(), s.side); await _pause(0.2); return
	var best = null; var bsc := -1e9
	for f in foes:
		for v in nb(f.c, f.r):
			var d = 0 if (v.x == s.c and v.y == s.r) else m.get(v)
			if d == null:
				continue
			var sc: float = -d * 0.1 + _threat(s, f) + (0.8 if terr.get(v, "") == "h" else 0.0)
			if sc > bsc:
				bsc = sc; best = [f, v]
	if best != null:
		await do_melee(s, best[0], best[1])
		return
	var bk = null; var bd := 1e9
	for v in m.keys():
		var dd := 999
		for f in foes:
			dd = mini(dd, dist(v, pos(f)))
		if dd < bd:
			bd = dd; bk = v
	if bk != null and s.total() < 0.25 * s.n0 * s.hp_max() and foes.size() > 0 and randf() < 0.5:
		s.def = true; add_log("%s займають оборону" % s.name(), s.side)
	elif bk != null:
		await move_to(s, bk)
		add_log("%s наступають" % s.name(), s.side)
	else:
		add_log("%s чекають" % s.name(), s.side)
	await _pause(0.3)

var ranks := {}
var hb := {}
var hlife_used := false     # бонуси спорядження героя: atk, def, spd, shots, rng, crit, drain, spell   # тип -> ранг загону (з пригоди)

func losses() -> Dictionary:
	var d := {}
	for u in units:
		if u.side == "me" and u.t != "captain" and not u.pet and u.n0 > u.count:
			d[u.t] = int(d.get(u.t, 0)) + u.n0 - u.count
	return d

func foes_killed() -> int:
	var n := 0
	for u in units:
		if u.side == "foe": n += u.n0 - u.count
	return n

func survivors() -> Array:
	var out := []
	for u in units:
		if u.side == "me" and u.t != "captain" and u.count > 0 and not u.pet:
			var found := false
			for a in out:
				if a[0] == u.t:
					a[1] += u.count; found = true
			if not found:
				out.append([u.t, u.count])
	return out

func set_world(on: bool) -> void:
	if on and view.get_parent() == null:
		add_child(view); move_child(view, 0); view.cam.current = true
	elif not on and view.get_parent() != null:
		remove_child(view)

func _shoot_cmp(a: BUnit, b: BUnit) -> bool:
	var sa := 1 if int(Db.U[a.t].shots) > 0 else 0
	var sb := 1 if int(Db.U[b.t].shots) > 0 else 0
	return sa > sb or (sa == sb and a.total() < b.total())

# ---------- повтор бою ----------
func _snap_units(full := false) -> Array:
	var a := []
	for u in units: a.append([u.t, u.side, u.c, u.r, u.count, u.n0, u.top] if full else [u.c, u.r, u.count, u.top])
	return a

func _rec_state() -> void:
	if replaying or rec.is_empty(): return
	var st := _snap_units()
	for i in range(rec.size() - 1, -1, -1):
		if rec[i][0] == "st":
			if rec[i][1] == st: return
			break
	while _rec_n < units.size():
		var u: BUnit = units[_rec_n]; rec.append(["add", [u.t, u.side, u.c, u.r, u.count, u.n0, u.top]]); _rec_n += 1
	rec.append(["st", st])

func _ri(u: BUnit) -> int:
	return units.find(u)

func play_replay() -> void:
	if rec.size() < 2 or replaying: return
	replaying = true; _rep_stop = false
	result_panel.visible = false
	view.clear_units(); log_box.clear()
	add_log("[b]Повтор бою[/b] (Esc — завершити)", "")
	_rep_units = []
	var init: Array = rec[0][1]
	for d in init:
		var u := BUnit.new(d[0], d[1], d[2], d[3], d[5]); u.count = d[4]; u.top = d[6]
		_rep_units.append(u); view.add_unit(u)
	for e in rec.slice(1):
		if _rep_stop: break
		match e[0]:
			"add":
				var d: Array = e[1]
				var u := BUnit.new(d[0], d[1], d[2], d[3], d[5]); u.count = d[4]; u.top = d[6]
				_rep_units.append(u); view.add_unit(u)
			"mv":
				if e[1] < _rep_units.size():
					var u: BUnit = _rep_units[e[1]]; u.c = e[2]; u.r = e[3]
					await view.move_unit(u, Vector2i(e[2], e[3]))
			"at":
				if e[1] < _rep_units.size() and e[2] < _rep_units.size():
					await view.attack(_rep_units[e[1]], _rep_units[e[2]])
			"sh":
				if e[1] < _rep_units.size() and e[2] < _rep_units.size():
					await view.shoot(_rep_units[e[1]], _rep_units[e[2]], e[3])
			"log":
				add_log(e[1], e[2])
			"st":
				for i in mini(e[1].size(), _rep_units.size()):
					var u: BUnit = _rep_units[i]; var d: Array = e[1][i]
					var moved: bool = u.c != d[0] or u.r != d[1]
					u.c = d[0]; u.r = d[1]; u.count = d[2]; u.top = d[3]
					view.update_unit(u)
					if moved and view.squads.has(u): view.squads[u].root.position = view.hex_pos(u.c, u.r)
				for u in _rep_units: if u.count > 0: view.idle(u)
				await _pause(0.35)
	add_log("[b]Кінець повтору[/b]", "")
	replaying = false
	result_panel.visible = true

func move_to(s: BUnit, v: Vector2i) -> void:
	if not replaying: rec.append(["mv", _ri(s), v.x, v.y])
	s.c = v.x; s.r = v.y
	await view.move_unit(s, v)
	if terr.get(v, "") == "t":
		terr.erase(v)
		var dmg := maxi(1, int(s.total() * 0.12)); var b0: int = s.count
		s.set_total(s.total() - dmg); float_txt(s, "Пастка! −%d" % dmg, Color("#ff9a5a"))
		add_log("%s потрапили в болотяну пастку: загинуло %d" % [s.name(), b0 - s.count], "foe" if s.side == "me" else "me")
		if view.has_method("set_terrain"): view.set_terrain(terr, xrocks.keys().filter(func(v5): return not walls.has(v5)).reduce(func(acc, v6): acc[v6] = true; return acc, {}))
		check_end()
	refresh()

func do_melee(s: BUnit, f: BUnit, spot: Vector2i) -> void:
	var mvd := dist(pos(s), spot) + s.mv
	if spot != pos(s):
		await move_to(s, spot)
	rec.append(["at", _ri(s), _ri(f)])
	await view.attack(s, f)
	melee(s, f, mvd)
	refresh()
	await _pause(0.6)
	view.idle(s)

func do_shoot(s: BUnit, f: BUnit) -> void:
	Snd.sfx("magic" if s.has("magic") else "arrow", 0.7)
	rec.append(["sh", _ri(s), _ri(f), s.has("magic")])
	await view.shoot(s, f, s.has("magic"))
	shoot(s, f)
	refresh()
	await _pause(0.5)
	view.idle(s)

func _pause(t: float) -> void:
	await get_tree().create_timer(t).timeout

# ---------- заклинання ----------
func spv(sp: Dictionary) -> int:
	if sp.has("rage"): return roundi(float(sp.v) * (1.0 + 0.5 * (G.spirit - 1)) if sp.id in ["s_strike", "s_rise", "s_storm"] else float(sp.v))
	return roundi(sp.v * (1.0 + 0.04 * hero_int) * (1.0 + float(hb.get("spell", 0))))

func spc(sp: Dictionary) -> int:
	if sp.has("rage"): return int(sp.rage)
	return maxi(1, int(sp.cost) - hero_int / 10 - int(hb.get("disc", 0)))

func can_cast(sp: Dictionary) -> bool:
	if sp.has("rage"): return G.spirit >= int(sp.slvl) and rage >= int(sp.rage)
	return not spell_locked(sp) and mana >= spc(sp) and spell_used < spell_lim()

func spell_locked(sp: Dictionary) -> bool:
	return hb.get("locked", []).has(sp.id)

func _spell_ds(sp: Dictionary) -> String:
	match sp.id:
		"bolt": return "%d шкоди одному загону" % spv(sp)
		"frost": return "%d шкоди загону і −1 швидкості" % spv(sp)
		"fire": return "%d шкоди загону і сусідам" % spv(sp)
		"armag": return "%d шкоди всім ворогам" % spv(sp)
		"heal": return "+%d HP, повертає полеглих" % spv(sp)
		"meteor", "flamewall", "inferno": return "%s. Комбо: по замороженому ×1.5" % sp.ds
		"blizzard", "shatter": return "%s. Комбо: по палаючому ×1.5" % sp.ds
		"swarm": return "%s. Комбо: по отруєному Шипами ×1.5" % sp.ds
	return sp.ds

func book_open() -> bool: return book != null and book.visible

func open_book() -> void:
	var s := cur()
	if book == null or busy or over != "" or replaying or auto_b or deploying or s == null or s.side != "me": return
	spell_mode = ""; hint = ""; refresh(); book.open()

## швидкі клітинки: спершу останні використані, далі — перші вивчені
func _quick_fill() -> void:
	var out: Array = (Snd.cfg.get("quick", []) as Array).filter(func(id): return book.known(str(id)))
	for sch in SpellBook.SCHOOLS:
		for id in sch[4]: if out.size() < QUICK_N and not out.has(id) and book.known(id) and id in ["bolt", "heal", "haste", "stone"]: out.append(id)
	for sch in SpellBook.SCHOOLS:
		for id in sch[4]: if out.size() < QUICK_N and not out.has(id) and book.known(id): out.append(id)
	quick = out.slice(0, QUICK_N)
	for i in quick.size():
		for b in spell_box.get_children(): if b.get_meta("id") == quick[i]: spell_box.move_child(b, i); break

## використане заклинання потрапляє у швидкі клітинки на місце найдавнішого
func _quick_used(id: String) -> void:
	var rec: Array = (Snd.cfg.get("quick", []) as Array).duplicate()
	rec.erase(id); rec.push_front(id); Snd.cfg.quick = rec.slice(0, QUICK_N)
	if not quick.has(id):
		if quick.size() < QUICK_N: quick.append(id)
		else:
			var old := 0; var worst := -1
			for i in quick.size():
				var r: int = rec.find(quick[i]); r = 99 if r < 0 else r
				if r >= worst: worst = r; old = i
			quick[old] = id
		for i in quick.size():
			for b in spell_box.get_children(): if b.get_meta("id") == quick[i]: spell_box.move_child(b, i); break
	Snd.save_cfg()

func _pick_spell(id: String) -> void:
	var s := cur()
	if busy or over != "" or s == null or s.side != "me":
		refresh(); return
	var spd_ := _spell(id)
	if spell_mode != id and not can_cast(spd_):
		refresh(); return
	spell_mode = "" if spell_mode == id else id
	hint = ""
	refresh()

## Комбо заклинань: вогонь по замороженому, крига по палаючому, рій по отруєному, блискавка по тому, хто у воді.
## «Соковитість» бою: тремтіння камери і коротке сповільнення на критичному ударі.
var _slowmo := false
func _juice(big: bool) -> void:
	if replaying or "--autotest" in OS.get_cmdline_user_args() or "--botplay" in OS.get_cmdline_user_args(): return
	if view.has_method("shake"): view.shake(0.18 if big else 0.08)
	Snd.rumble(0.5 if big else 0.25, 0.9 if big else 0.3, 0.22 if big else 0.1)
	if big and not _slowmo:
		_slowmo = true
		var base := Engine.time_scale
		Engine.time_scale = base * 0.35
		await get_tree().create_timer(0.35, true, false, true).timeout
		Engine.time_scale = float(Snd.cfg.get("speed", base)) if not ("--autotest" in OS.get_cmdline_user_args()) else base; _slowmo = false

func _win_rumble() -> void:
	for i in 3:
		Snd.rumble(0.4, 0.7, 0.09)
		await get_tree().create_timer(0.16).timeout

func combo(x: BUnit, kind: String) -> float:
	var k := 1.0; var nm := ""
	match kind:
		"fire":
			if x.marks.has("chill"): k = 1.5; nm = "тепловий удар"; x.marks.erase("chill")
			x.marks["burn"] = true
		"ice":
			if x.marks.has("burn"): k = 1.5; nm = "паровий вибух"; x.marks.erase("burn")
			x.marks["chill"] = true
		"swarm":
			if x.marks.has("poison"): k = 1.5; nm = "отруйне жало"
		"bolt":
			if terr.get(pos(x), "") in ["d", "s"] or x.marks.has("chill"): k = 2.0; nm = "розряд у воді"
	if nm != "":
		float_txt(x, "КОМБО!", Color("#ffe27a"), -20); _juice(false); add_log("[b]Комбо: %s![/b] Шкода по %s ×%s" % [nm, x.name().to_lower(), str(k)], "me")
	return k

func cast(sp: Dictionary, u: BUnit) -> void:
	if sp.has("rage"): rage -= int(sp.rage)
	else: mana -= spc(sp); spell_used += 1
	spell_mode = ""; _quick_used(str(sp.id))
	view.spell_fx(sp.id, u, "me"); Snd.say("spell")
	Snd.sfx({"fire": "fire", "armag": "fire", "heal": "heal", "bolt": "spell", "frost": "spell"}.get(sp.id, "buff"))
	var v := spv(sp)
	match sp.id:
		"bolt":
			fx_boom(u, Color("#ffe27a")); var b: int = u.count
			v = int(v * combo(u, "bolt"))
			float_txt(u, "−%d" % v, Color("#ffe27a")); u.set_total(u.total() - v)
			add_log("Блискавка вражає %s: загинуло %d%s" % [u.name().to_lower(), b - u.count, "" if u.count else ". Загін знищено!"], "me")
		"fire":
			var hit := [u]
			for w in nb(u.c, u.r):
				var x := at(w.x, w.y)
				if x and x.side == "foe": hit.append(x)
			var dead := 0
			for x in hit:
				fx_boom(x, Color("#ff8a2a")); var b: int = x.count; var fv := int(v * combo(x, "fire"))
				float_txt(x, "−%d" % fv, Color("#ffb36b")); x.set_total(x.total() - fv); dead += b - x.count
			add_log("Вогняна куля вражає %d загін(и): загинуло %d" % [hit.size(), dead], "me")
		"armag":
			var dead := 0; var n := 0
			for x in units:
				if x.side == "foe" and x.count > 0:
					fx_boom(x, Color("#ff4a2a")); var b: int = x.count
					float_txt(x, "−%d" % v, Color("#ff7a3a")); x.set_total(x.total() - v); dead += b - x.count; n += 1
			add_log("Армагеддон обрушується на %d загін(и): загинуло %d" % [n, dead], "me")
		"heal":
			var b: int = u.count
			u.set_total(mini(u.n0 * u.hp_max(), u.total() + v)); float_txt(u, "+HP", Color("#c9ffc0"))
			add_log("Зцілення: %s відновлено%s" % [u.name().to_lower(), (", повернулося %d" % (u.count - b)) if u.count > b else ""], "me")
		"haste":
			u.b_sp += 2; float_txt(u, "+2 шв.", Color("#cfe0ff")); add_log("%s прискорені" % u.name(), "me")
		"stone":
			u.b_d += 5; float_txt(u, "+5 зах.", Color("#e6e6e6")); add_log("%s отримали кам’яну шкіру" % u.name(), "me")
		"slow":
			u.b_sp -= 2; float_txt(u, "−2 шв.", Color("#cfe0ff")); add_log("%s уповільнені" % u.name(), "me")
		"holy":
			var hv := v * (2 if str(U(u).race) in ["undead", "demon"] else 1); var bh: int = u.count
			u.set_total(u.total() - hv); float_txt(u, "−%d" % hv, Color("#fff2b0"))
			add_log("Святе світло палить %s: загинуло %d" % [u.name().to_lower(), bh - u.count], "me")
		"resur":
			var br: int = u.count
			u.set_total(mini(u.n0 * u.hp_max(), u.total() + v)); float_txt(u, "+%d" % (u.count - br), Color("#fff2b0"))
			add_log("Воскресіння: %s +%d" % [u.name().to_lower(), u.count - br], "me")
		"curse":
			u.b_a -= v; u.b_d -= v / 2; float_txt(u, "Прокляття", Color("#c080ff"))
			add_log("Прокляття ослаблює %s" % u.name().to_lower(), "me")
		"drainlife":
			var bd: int = u.count
			u.set_total(u.total() - v); float_txt(u, "−%d" % v, Color("#ff6a8a"))
			for x in units:
				if x.side == "me" and x.t == "captain" and x.count > 0:
					x.set_total(mini(x.hp_max(), x.total() + v)); float_txt(x, "+%d" % v, Color("#c9ffc0"))
			add_log("Висмоктування життя: %s втрачають %d, герой лікується" % [u.name().to_lower(), bd - u.count], "me")
		"roots":
			u.stun = 1; float_txt(u, "Оплутано", Color("#8fe08a"))
			add_log("Коріння оплутує %s — вони пропустять хід" % u.name().to_lower(), "me")
		"bark":
			u.b_d += v; u.set_total(mini(u.n0 * u.hp_max(), u.total() + u.hp_max())); float_txt(u, "+%d зах." % v, Color("#b0e090"))
			add_log("Кора дуба захищає %s" % u.name().to_lower(), "me")
		"s_strike":
			var bs: int = u.count
			float_txt(u, "−%d" % v, Color("#e0b0ff")); u.set_total(u.total() - v)
			add_log("Удар ярості: %s втрачають %d" % [u.name().to_lower(), bs - u.count], "me")
		"s_ward":
			for x in units:
				if x.side == "me" and x.count > 0: x.b_d += 4; float_txt(x, "+4 зах.", Color("#ffe9a0"), -14)
			add_log("Щит предків огортає вашу армію", "me")
		"s_rise":
			var bc: int = u.count
			u.set_total(mini(u.n0 * u.hp_max(), u.total() + v)); float_txt(u, "+%d" % (u.count - bc), Color("#ffe9a0"))
			add_log("Повернення духу: %s +%d" % [u.name().to_lower(), u.count - bc], "me")
		"s_storm":
			for x in units:
				if x.side == "foe" and x.count > 0 and not x.has("struct"):
					x.set_total(x.total() - v); float_txt(x, "−%d" % v, Color("#e0b0ff")); view.spell_fx("bolt", x)
			add_log("Буря духів вражає всіх ворогів", "me")
		"frost":
			fx_boom(u, Color("#9ad8ff")); var bf: int = u.count
			v = int(v * combo(u, "ice"))
			float_txt(u, "−%d" % v, Color("#bfe6ff")); u.set_total(u.total() - v); u.b_sp -= 1
			add_log("Крижана стріла вражає %s: загинуло %d, швидкість −1" % [u.name().to_lower(), bf - u.count], "me")
		"mshield":
			for x in units:
				if x.side == "me" and x.count > 0: x.b_d += 3; float_txt(x, "+3 зах.", Color("#bfe0ff"), -14)
			add_log("Магічний щит огортає вашу армію (+3 захисту)", "me")
		"rally":
			for x in units:
				if x.side == "me" and x.count > 0 and x.t != "captain": x.mor = mini(2, x.mor + 1)
			add_log("Бойовий клич: бойовий дух усіх загонів +1", "me")
		"vamp":
			u.drain_b = true; float_txt(u, "Кривава жага", Color("#ff9a9a")); add_log("%s відчули кривавий голод" % u.name(), "me")
		# ---- школа лісу ----
		"thorns":
			var bt: int = u.count; u.set_total(u.total() - v); u.poison_d = maxi(u.poison_d, v / 3); u.poison_n = maxi(u.poison_n, 2); u.marks["poison"] = true
			float_txt(u, "−%d" % v, Color("#8fe08a")); add_log("Шипи впиваються в %s: загинуло %d, отрута на 2 ходи" % [u.name().to_lower(), bt - u.count], "me")
		"swarm":
			var ds := 0
			for x in units:
				if x.side == "foe" and x.count > 0 and not x.has("struct"):
					var bx: int = x.count; var sv2 := int(v * combo(x, "swarm")); x.set_total(x.total() - sv2); ds += bx - x.count; float_txt(x, "−%d" % sv2, Color("#e0d050"))
			add_log("Рій ос жалить усіх ворогів: загинуло %d" % ds, "me")
		"regrow":
			for x in units:
				if x.side == "me" and x.count > 0: x.set_total(mini(x.n0 * x.hp_max(), x.total() + v)); float_txt(x, "+HP", Color("#c9ffc0"), -14)
			add_log("Відродження лісу лікує всю армію", "me")
		"wild":
			u.b_a += v; u.b_sp += 1; float_txt(u, "+%d ат., +1 шв." % v, Color("#b0e090")); add_log("%s сповнені дикої сили" % u.name(), "me")
		# ---- школа вогню ----
		"flamewall":
			var dw := 0
			for x in units:
				if x.side == "foe" and x.count > 0 and x.r == u.r and not x.has("struct"):
					var bw: int = x.count; fx_boom(x, Color("#ff7a2a")); var wv := int(v * combo(x, "fire")); x.set_total(x.total() - wv); dw += bw - x.count; float_txt(x, "−%d" % wv, Color("#ffb36b"))
			add_log("Вогняна стіна палає вздовж рядка: загинуло %d" % dw, "me")
		"meteor":
			fx_boom(u, Color("#ff5a1a")); var bm: int = u.count; v = int(v * combo(u, "fire")); u.set_total(u.total() - v); float_txt(u, "−%d" % v, Color("#ff7a3a"))
			add_log("Метеор падає на %s: загинуло %d" % [u.name().to_lower(), bm - u.count], "me")
		"fireshield":
			u.b_d += v; u.drain_b = u.drain_b; float_txt(u, "+%d зах." % v, Color("#ffb36b")); add_log("%s огорнуті вогняним щитом" % u.name(), "me")
		"inferno":
			var di := 0
			for x in units:
				if x.side == "foe" and x.count > 0 and not x.has("struct"):
					var bi: int = x.count; fx_boom(x, Color("#ff3a1a")); var iv := int(v * combo(x, "fire")); x.set_total(x.total() - iv); di += bi - x.count; float_txt(x, "−%d" % iv, Color("#ff7a3a"))
			add_log("Пекельне полум'я накриває поле: загинуло %d" % di, "me")
		# ---- школа криги ----
		"freeze":
			u.stun = 1; u.marks["chill"] = true; float_txt(u, "Скуто кригою", Color("#bfe6ff")); add_log("%s скуті кригою й пропустять хід" % u.name(), "me")
		"blizzard":
			var dz := 0
			for x in units:
				if x.side == "foe" and x.count > 0 and not x.has("struct"):
					var bz: int = x.count; var zv := int(v * combo(x, "ice")); x.set_total(x.total() - zv); x.b_sp -= 1; dz += bz - x.count; float_txt(x, "−%d" % zv, Color("#bfe6ff"))
			add_log("Хуртовина: усі вороги повільніші, загинуло %d" % dz, "me")
		"frostarmor":
			u.b_d += v; float_txt(u, "+%d зах." % v, Color("#bfe6ff")); add_log("%s вкриті крижаним обладунком" % u.name(), "me")
		"shatter":
			var sv := int(v * (2 if u.b_sp < 0 else 1) * combo(u, "ice")); var bsh: int = u.count; fx_boom(u, Color("#9ad8ff")); u.set_total(u.total() - sv); float_txt(u, "−%d" % sv, Color("#bfe6ff"))
			add_log("Розкол криги%s: %s втрачають %d" % [" (подвійна шкода!)" if sv > v else "", u.name().to_lower(), bsh - u.count], "me")
	if not check_end():
		refresh()

# ---------- введення ----------
func click_hex(h: Vector2i) -> void:
	if deploying and h.x >= 0:
		_deploy_click(h); return
	if h.x < 0 or busy or over != "":
		return
	var s := cur()
	if s == null or s.side != "me" or auto_b:
		return
	var u := at(h.x, h.y)
	if spell_mode != "":
		var sp := _spell(spell_mode)
		if u == null or (sp.tg == "foe") != (u.side == "foe"):
			hint = "Оберіть %s загін для «%s»." % ["ворожий" if sp.tg == "foe" else "свій", sp.n]
			refresh(); return
		cast(sp, u); return
	if u and u.side == "foe":
		if can_shoot(s):
			busy = true; await do_shoot(s, u); busy = false; next_turn(); return
		var spot = melee_spot(s, u)
		if spot != null:
			busy = true; hint = ""; await do_melee(s, u, spot); busy = false; next_turn()
		else:
			info(u, "Цей загін поки не дістати.")
		return
	if u:
		info(u); return
	var m := reach(s)
	if m.has(h):
		busy = true
		s.mv += m[h]
		await move_to(s, h)
		busy = false
		if can_act(s):
			refresh()
		else:
			next_turn()

func _spell(id: String) -> Dictionary:
	for sp in Db.SPELLS:
		if sp.id == id:
			return sp
	return {}

func info(u: BUnit, extra := "") -> void:
	var t := U(u)
	var ab := Db.abl_bb(u.t)
	hint = "[b]%s[/b] ×%d: атака %d, захист %d, шкода %d–%d, HP %d, швидкість %d, ініціатива %d%s%s. %s" % [
		u.name(), u.count, atk_of(u), def_of(u), t.dmg[0], t.dmg[1], t.hp, spd(u), t.init,
		(", постріли %d" % u.shots) if u.shots > 0 else "", (". Здібності (наведіть): " + ab) if ab != "" else "", extra]
	var tt: String = terr.get(pos(u), "")
	if tt == "f": hint += " [color=#8fe08a]Стоїть у лісі: −30% шкоди від стріл.[/color]"
	elif tt == "h": hint += " [color=#e8c77a]Стоїть на пагорбі: +20% шкоди.[/color]"
	elif tt == "s": hint += " [color=#c0a070]Застряг у трясовині: отримує +15% шкоди.[/color]"
	elif tt == "u": hint += " [color=#d8ccb0]За руїнами: −30% шкоди від стріл, −10% у ближньому бою.[/color]"
	elif tt == "d": hint += " [color=#9ad0ff]Стоїть у броді: отримує +15% шкоди.[/color]"
	elif tt == "b": hint += " [color=#d8b890]На мосту.[/color]"
	if u.mor != 0: hint += " [color=#bfb39a](Колір прапорця показує бойовий дух.)[/color]"
	refresh()

func _on_def() -> void:
	var s := cur()
	if busy or over != "" or s == null or s.side != "me":
		return
	s.def = true
	add_log("%s стають у захист (+4 захисту)" % s.name(), "me")
	next_turn()

func _on_wait() -> void:
	var s := cur()
	if busy or over != "" or s == null or s.side != "me":
		return
	if s.mv > 0:
		add_log("%s завершують хід" % s.name(), "me"); next_turn(); return
	if s.wait:
		return
	s.wait = true
	order.remove_at(oi); order.append(s)
	add_log("%s чекають" % s.name(), "me")
	begin()

func _set_auto(v: bool) -> void:
	if over != "":
		return
	auto_b = v
	spell_mode = ""
	var s := cur()
	refresh()
	if v and s and s.side == "me" and not busy:
		busy = true
		await _pause(0.3)
		await ai(s)
		busy = false
		next_turn()

func _end_battle(res: String) -> void:
	if over != "":
		return
	if flipped:
		_flip(); res = {"win": "lose", "lose": "win"}.get(res, res)
	over = res
	busy = false
	boss_mode = ""; deploy_on = false; engines = []; force_river = false
	var lost := []
	for u in units:
		if u.side == "me" and u.t != "captain" and u.count < u.n0:
			lost.append("%s −%d" % [u.name(), u.n0 - u.count])
	var head: String = {"win": "[color=#8fe08a][b]Перемога![/b][/color]", "lose": "[color=#ff8a7a][b]Поразка…[/b][/color]", "run": "[b]Ви відступили з бою.[/b]"}[res]
	if hotseat: head = "[color=#ffd86a][b]Переміг гравець %d![/b][/color]" % (1 if res == "win" else 2)
	result_lbl.text = "%s\nРаундів: %d.\nВтрати: %s." % [head, round_n, ", ".join(lost) if lost.size() else "немає"]
	# статистика: хто скільки завдав шкоди
	var mine := units.filter(func(u): return u.side == "me" and u.dealt > 0)
	mine.sort_custom(func(x, y): return x.dealt > y.dealt)
	var top := []
	for u in mine.slice(0, 3): top.append("%s — %d" % [u.name(), u.dealt])
	if top.size() > 0:
		result_lbl.text += "\nНайбільше шкоди: %s.\nЗнищено ворогів: %d." % [", ".join(top), foes_killed()]
	result_panel.visible = true
	refresh()
	if res == "win":
		view.victory("me"); Snd.jingle("victory"); Snd.say("victory")
		_win_rumble()
	elif res == "lose":
		view.victory("foe"); Snd.rumble(0.2, 0.6, 0.6)
	if "--autotest" in OS.get_cmdline_user_args() or "--mapshot" in OS.get_cmdline_user_args() or "--skshot" in OS.get_cmdline_user_args() or "--popshot" in OS.get_cmdline_user_args() or "--newshot" in OS.get_cmdline_user_args() or "--newshot2" in OS.get_cmdline_user_args() or "--balance" in OS.get_cmdline_user_args() or "--siegetest" in OS.get_cmdline_user_args() or "--newshot5" in OS.get_cmdline_user_args() or "--botplay" in OS.get_cmdline_user_args():
		await _pause(0.2)
		finished.emit(over)

# миша й дотик: події, що потрапили на поле (не на кнопки й панелі)
func _gui_input(e: InputEvent) -> void:
	if not visible:
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		cursor_on = false
		accept_event()
		click_hex(pick_hex(e.position))
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
		view.orbit(0, 0, -1.2)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		view.orbit(0, 0, 1.2)
	elif e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_MIDDLE):
		view.orbit(-e.relative.x * 0.3, e.relative.y * 0.2)
	elif e is InputEventMouseMotion:
		var h := pick_hex(e.position)
		if h != hover:
			hover = h
			var u := at(h.x, h.y) if h.x >= 0 else null
			if u and spell_mode == "" and not busy:
				info(u)
			else:
				hint = ""; refresh()

# геймпад: хрестовина/стік — курсор, A — дія, B — скасувати, X — захист, Y — чекати, LB/RB — чари, LT/RT — автобій
var _rep := {}
func _process(delta: float) -> void:
	if not visible:
		return
	if book_open(): _rep.clear(); return   # відкрито книгу — курсор на полі стоїть
	var dirs := {
		"u": Snd.joy_btn(JOY_BUTTON_DPAD_UP) or Snd.joy_axis(JOY_AXIS_LEFT_Y) < -0.5,
		"d": Snd.joy_btn(JOY_BUTTON_DPAD_DOWN) or Snd.joy_axis(JOY_AXIS_LEFT_Y) > 0.5,
		"l": Snd.joy_btn(JOY_BUTTON_DPAD_LEFT) or Snd.joy_axis(JOY_AXIS_LEFT_X) < -0.5,
		"r": Snd.joy_btn(JOY_BUTTON_DPAD_RIGHT) or Snd.joy_axis(JOY_AXIS_LEFT_X) > 0.5}
	var rx := Snd.joy_axis(JOY_AXIS_RIGHT_X); var ry := Snd.joy_axis(JOY_AXIS_RIGHT_Y)
	if absf(rx) > 0.25 or absf(ry) > 0.25:
		view.orbit(-rx * 110.0 * delta, 0, ry * 12.0 * delta)
	for k in dirs:
		if not dirs[k]:
			_rep.erase(k); continue
		var t := Time.get_ticks_msec()
		if not _rep.has(k) or t >= _rep[k]:
			_rep[k] = t + (260 if not _rep.has(k) else 130)
			_move_cursor(k)

func _input(e: InputEvent) -> void:
	if not visible:
		return
	if book_open():
		if e is InputEventJoypadButton and e.pressed:
			match e.button_index:
				JOY_BUTTON_B: book.close(); get_viewport().set_input_as_handled()
				JOY_BUTTON_LEFT_SHOULDER: book.switch_school(-1); get_viewport().set_input_as_handled()
				JOY_BUTTON_RIGHT_SHOULDER: book.switch_school(1); get_viewport().set_input_as_handled()
				JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_START, JOY_BUTTON_BACK: get_viewport().set_input_as_handled()
		elif e is InputEventKey and e.pressed and e.keycode in [KEY_ESCAPE, KEY_B]:
			book.close(); get_viewport().set_input_as_handled()
		elif e is InputEventKey and e.pressed and e.keycode in [KEY_Q, KEY_E]:
			book.switch_school(-1 if e.keycode == KEY_Q else 1); get_viewport().set_input_as_handled()
		return
	if e is InputEventScreenTouch:
		if e.pressed: _touches[e.index] = e.position
		else: _touches.erase(e.index)
		if _touches.size() == 2:
			var ps: Array = _touches.values(); _pinch0 = (ps[0] as Vector2).distance_to(ps[1])
	elif e is InputEventScreenDrag and _touches.size() >= 2:
		_touches[e.index] = e.position
		var ps2: Array = _touches.values()
		var d := (ps2[0] as Vector2).distance_to(ps2[1])
		if _pinch0 > 0.0: view.orbit(-e.relative.x * 0.12, 0.0, (_pinch0 - d) * 0.05)
		_pinch0 = d
		get_viewport().set_input_as_handled(); return
	if e is InputEventKey and e.pressed:
		if replaying:
			if e.keycode == KEY_ESCAPE: _rep_stop = true
			get_viewport().set_input_as_handled(); return
		_key(e)
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		spell_mode = ""; hint = ""; refresh()
		return
	if e is InputEventJoypadButton and e.pressed:
		cursor_on = true
		if over != "":
			if e.button_index == JOY_BUTTON_A: get_viewport().set_input_as_handled(); finished.emit(over)
			return
		if deploying and e.button_index in [JOY_BUTTON_START, JOY_BUTTON_X]:
			_end_deploy(); return
		match e.button_index:
			JOY_BUTTON_A: click_hex(cursor)
			JOY_BUTTON_B:
				spell_mode = ""; hint = ""; refresh()
			JOY_BUTTON_X: _on_def()
			JOY_BUTTON_Y:
				var dk := get_tree().root.find_child("DeckUI", true, false)
				if dk: dk.y_down("battle")
				else: _on_wait()
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				open_book(); get_viewport().set_input_as_handled(); return
			JOY_BUTTON_BACK, JOY_BUTTON_RIGHT_STICK:
				_cycle_speed(); Snd.rumble(0.2, 0.2, 0.06)
				add_log("Швидкість бою ×%d" % int(Snd.cfg.speed), "")
				get_viewport().set_input_as_handled()
		refresh()
	elif e is InputEventJoypadMotion and (e.axis == JOY_AXIS_TRIGGER_LEFT or e.axis == JOY_AXIS_TRIGGER_RIGHT):
		if e.axis_value > 0.6 and not _trig:
			_trig = true
			if e.axis == JOY_AXIS_TRIGGER_RIGHT and over == "" and not auto_b: use_active()
			else: _set_auto(not auto_b)
		elif e.axis_value < 0.3:
			_trig = false
var _trig := false

# клавіатура: стрілки — курсор, Enter/пробіл — дія, Esc — скасувати, D — захист, W — чекати, A — автобій, B — книга заклинань, 1–6 — швидкі клітинки
func _key(e: InputEventKey) -> void:
	if over != "":
		if e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
			finished.emit(over)
		return
	match Snd.canon(e.keycode):
		KEY_LEFT: _move_cursor("l")
		KEY_RIGHT: _move_cursor("r")
		KEY_UP: _move_cursor("u")
		KEY_DOWN: _move_cursor("d")
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not e.echo: click_hex(cursor)
		KEY_ESCAPE:
			spell_mode = ""; hint = ""; refresh()
		KEY_Q: view.orbit(-15)
		KEY_E: view.orbit(15)
		KEY_PAGEUP: view.orbit(0, 0, -1.5)
		KEY_PAGEDOWN: view.orbit(0, 0, 1.5)
		KEY_D: if not e.echo: _on_def()
		KEY_W: if not e.echo: _on_wait()
		KEY_A: if not e.echo: _set_auto(not auto_b)
		KEY_R: if not e.echo: use_active()
		KEY_B: if not e.echo: open_book()
		_:
			var n := e.keycode - KEY_1   # 1–6 — швидкі клітинки
			if n >= 0 and n < quick.size() and not e.echo:
				_pick_spell(str(quick[n]))
	get_viewport().set_input_as_handled()

func _move_cursor(k: String) -> void:
	cursor_on = true
	# напрямок відносно камери (камеру можна обертати)
	var y := deg_to_rad(view.yaw if view else 0.0)
	var fwd := Vector3(-sin(y), 0, -cos(y)); var rgt := Vector3(cos(y), 0, -sin(y))
	var want: Vector3 = {"u": fwd, "d": -fwd, "l": -rgt, "r": rgt}[k]
	var best := cursor; var bd := 0.3
	var p0: Vector3 = view.hex_pos(cursor.x, cursor.y)
	for dc in [-1, 0, 1]:
		for dr in [-1, 0, 1]:
			var n := Vector2i(cursor.x + dc, cursor.y + dr)
			if n == cursor or n.x < 0 or n.y < 0 or n.x >= C or n.y >= RW: continue
			var off: Vector3 = view.hex_pos(n.x, n.y) - p0; off.y = 0
			var dt := off.normalized().dot(want) - off.length() * 0.01 - absf(dc) * 0.04
			if dt > bd: bd = dt; best = n
	cursor = best
	refresh()

# ---------- відображення ----------
func add_log(t: String, side: String) -> void:
	var col := "#9cc8ff" if side == "me" else ("#ff9e8a" if side == "foe" else "#e8c77a")
	log_box.append_text("[color=%s]%s[/color]\n" % [col, t])
	if not replaying and rec.size() > 0: rec.append(["log", t, side])

func float_txt(u: BUnit, txt: String, col: Color, dy := 0.0) -> void:
	view.float_text(u, txt, col, dy)

func fx_hit(a: BUnit, b: BUnit, rg: bool) -> void:
	view.hit(b)

func fx_boom(u: BUnit, col: Color) -> void:
	view.boom(u, col)

func refresh() -> void:
	if replaying: return
	_rec_state()
	var s := cur()
	var mine := over == "" and s != null and s.side == "me" and not busy and not auto_b
	for u in units:
		view.update_unit(u)
	view.set_active(s if over == "" else null)
	var rm := reach(s) if (mine and spell_mode == "") else {}
	view.draw_highlights(rm, pos(s) if (s and over == "" and s.side == "me") else Vector2i(-1, -1), cursor, hover if over == "" else Vector2i(-1, -1), cursor_on and over == "")
	b_def.disabled = not mine; b_wait.disabled = not mine; b_run.disabled = not mine
	var ac := active_of(s) if s != null else ""
	b_act.disabled = not mine or ac == "" or act_used.has(s)
	b_act.text = ("%s  R" % ACT[ac][0]) if ac != "" else "Вміння  R"
	b_act.tooltip_text = ("%s: %s Раз за бій, не забирає хід." % [ACT[ac][0], ACT[ac][1]]) if ac != "" else "У цього загону немає активного вміння."
	b_auto.text = "Автобій: увімк." if auto_b else "Автобій  LT"
	mana_lbl.text = "Мана %d / %d" % [mana, mana_max]
	mana_bar.max_value = maxi(1, mana_max); mana_bar.value = mana
	rage_lbl.visible = G.spirit > 0; rage_bar.visible = G.spirit > 0
	rage_lbl.text = "Ярість %d / 100 · шкатулка %d" % [rage, G.spirit]; rage_bar.value = rage
	b_pal.visible = false   # частокіл тепер ставиться сам
	b_pal.text = "Частокіл (%d)" % (int(hb.get("palis", 0)) - palisade_n)
	b_book.disabled = not mine
	if book_open() and not mine: book.close()
	for b in spell_box.get_children():
		var sp := _spell(b.get_meta("id"))
		b.disabled = not mine or not can_cast(sp)
		b.visible = quick.has(sp.id)
		b.text = "%s · %d" % [sp.n, spc(sp)]
		if sp.has("rage"): b.tooltip_text = "%s. Коштує %d ярості.%s" % [sp.ds, int(sp.rage), (" Потрібен рівень шкатулки %d." % int(sp.slvl)) if G.spirit < int(sp.slvl) else ""]
		else: b.tooltip_text = ("Потрібна навичка в гілці «Магія» або сувій" if spell_locked(sp) else _spell_ds(sp))
		b.set_pressed_no_signal(spell_mode == sp.id)
	# підказка
	var h := hint
	if h == "":
		if over != "":
			h = ""
		elif s and s.side == "foe":
			h = "Хід суперника…"
		elif auto_b:
			h = "Автобій: ваші загони діють самі. Натисніть «Автобій», щоб керувати самому."
		elif spell_mode != "":
			var sp := _spell(spell_mode)
			h = "«%s»: оберіть %s загін. Скасувати — B або ще раз кнопку заклинання." % [sp.n, "ворожий" if sp.tg == "foe" else "свій"]
		elif s:
			h = "Хід: %s ×%d. Торкніться підсвіченої клітинки, щоб піти, або ворога, щоб атакувати%s." % [s.name(), s.count, " (є постріли)" if can_shoot(s) else ""]
	hint_lbl.text = h
	# черга ходів
	for ch in order_box.get_children():
		ch.queue_free()
	for i in range(oi, mini(order.size(), oi + 10)):
		var u := order[i]
		if u.count <= 0:
			continue
		var tr := TextureRect.new()
		tr.texture = Db.fig_tex(u.t, u.side)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var big := i == oi
		tr.custom_minimum_size = Vector2(44, 44) if big else Vector2(32, 32)
		tr.tooltip_text = "%s ×%d" % [u.name(), u.count]
		var pc := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#2c4a6e") if u.side == "me" else Color("#6e2c34")
		sb.set_corner_radius_all(8); sb.border_color = Color("#5a8ad0") if u.side == "me" else Color("#d05a5a"); sb.set_border_width_all(2)
		sb.shadow_color = Color(0, 0, 0, 0.5); sb.shadow_size = 3
		if big:
			sb.border_color = Color("#ffd54a"); sb.set_border_width_all(3); sb.shadow_color = Color(1, 0.8, 0.3, 0.5); sb.shadow_size = 6
		pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pc.add_theme_stylebox_override("panel", sb)
		pc.add_child(tr)
		order_box.add_child(pc)
	me_box.text = _army_text("me")
	foe_box.text = _army_text("foe")

func _army_text(side: String) -> String:
	var out := ""
	for u in units:
		if u.side != side:
			continue
		var f := float(u.total()) / float(u.n0 * u.hp_max())
		var col := "#8fe08a" if f > 0.66 else ("#f2c94c" if f > 0.33 else "#ff7a6a")
		if u.count <= 0:
			out += "[s][color=#8a847a]%s — знищено[/color][/s]\n" % u.name()
			continue
		var mor := ""
		if side == "me" and u.mor != 0:
			mor = " · дух %s" % Db.MORN.get(str(u.mor), "")
		out += "[b]%s[/b]  %d/%d  [color=%s]%d%%[/color]%s\n" % [u.name(), u.count, u.n0, col, roundi(f * 100), mor]
		if side == "me" and (u.count < u.n0 or u.top < u.hp_max()):
			out += "   [color=#ff8a7a][font_size=13]⚕ полягло %d, поранений %d/%d HP[/font_size][/color]\n" % [u.n0 - u.count, u.top, u.hp_max()]
		var ab := Db.abl_bb(u.t, "#b8a878")
		if ab != "": out += "   [font_size=12]%s[/font_size]\n" % ab
	return out


## Godot 4.7: від'єднаний 3D-світ треба звільнити самим, інакше під час виходу він «висить»
func _exit_tree() -> void:
	if view and is_instance_valid(view) and view.get_parent() == null: view.free()
