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
var cursor := Vector2i(4, 3)
var cursor_on := false
var hover := Vector2i(-1, -1)

var board: Node2D
var unit_layer: Node2D
var fx_layer: Node2D
var log_box: RichTextLabel
var hint_lbl: Label
var me_box: RichTextLabel
var foe_box: RichTextLabel
var order_box: HBoxContainer
var mana_lbl: Label
var spell_box: GridContainer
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
	var bg := TextureRect.new(); bg.texture = Db.tex("bg_battle")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for r in [Rect2(8, 4, 812, 98), Rect2(822, 4, 450, 792), Rect2(8, 662, 812, 134)]:
		var pc := PanelContainer.new(); pc.position = r.position; pc.size = r.size
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pc)
	board = Node2D.new(); add_child(board)
	board.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	board.draw.connect(_draw_board)
	unit_layer = Node2D.new(); add_child(unit_layer)
	unit_layer.y_sort_enabled = true
	fx_layer = Node2D.new(); add_child(fx_layer)
	_build_ui()

func _build_ui() -> void:
	var top := HBoxContainer.new()
	top.position = Vector2(30, 14); top.size = Vector2(800, 40)
	add_child(top)
	var lt := Label.new(); lt.text = "Черга ходів:"; top.add_child(lt)
	order_box = HBoxContainer.new(); top.add_child(order_box)
	hint_lbl = Label.new()
	hint_lbl.position = Vector2(30, 58); hint_lbl.size = Vector2(770, 40)
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_lbl.add_theme_font_size_override("font_size", 16)
	add_child(hint_lbl)

	var acts := HBoxContainer.new()
	acts.position = Vector2(16, 536); acts.add_theme_constant_override("separation", 8)
	add_child(acts)
	b_def = _btn("Захист (X / D)", acts, func(): _on_def())
	b_wait = _btn("Чекати (Y / W)", acts, func(): _on_wait())
	b_auto = _btn("Автобій (LT / A)", acts, func(): _set_auto(not auto_b))
	b_run = _btn("Відступ", acts, func(): _end_battle("run"))
	mana_lbl = Label.new(); mana_lbl.add_theme_font_size_override("font_size", 20)
	mana_lbl.add_theme_color_override("font_color", Color("#9cd0ff")); mana_lbl.add_theme_color_override("font_outline_color", Color("#05080f")); mana_lbl.add_theme_constant_override("outline_size", 6)
	acts.add_child(mana_lbl)
	spell_box = GridContainer.new(); spell_box.columns = 4
	spell_box.position = Vector2(16, 586); spell_box.size = Vector2(796, 70)
	spell_box.add_theme_constant_override("h_separation", 4); spell_box.add_theme_constant_override("v_separation", 4)
	add_child(spell_box)
	for sp in Db.SPELLS:
		var b := Button.new()
		b.text = "%d %s %d" % [Db.SPELLS.find(sp) + 1, sp.n, sp.cost]
		b.toggle_mode = true
		b.set_meta("id", sp.id)
		b.tooltip_text = _spell_ds(sp)
		b.pressed.connect(func(): _pick_spell(sp.id))
		b.add_theme_font_size_override("font_size", 13)
		b.custom_minimum_size = Vector2(195, 34)
		spell_box.add_child(b)

	log_box = RichTextLabel.new()
	log_box.position = Vector2(34, 678); log_box.size = Vector2(760, 104)
	log_box.bbcode_enabled = true; log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 14)
	add_child(log_box)

	var side := VBoxContainer.new()
	side.position = Vector2(848, 22); side.size = Vector2(400, 760)
	add_child(side)
	var l1 := Label.new(); l1.text = "Ваша армія"; l1.add_theme_font_size_override("font_size", 24); l1.add_theme_color_override("font_color", Color("#e8c77a")); l1.add_theme_font_override("font", Db.font(true)); side.add_child(l1)
	me_box = RichTextLabel.new(); me_box.bbcode_enabled = true; me_box.fit_content = true
	me_box.custom_minimum_size = Vector2(400, 10); me_box.add_theme_font_size_override("normal_font_size", 15)
	side.add_child(me_box)
	var l2 := Label.new(); l2.text = "Суперник"; l2.add_theme_font_size_override("font_size", 24); l2.add_theme_color_override("font_color", Color("#e8c77a")); l2.add_theme_font_override("font", Db.font(true)); side.add_child(l2)
	foe_box = RichTextLabel.new(); foe_box.bbcode_enabled = true; foe_box.fit_content = true
	foe_box.custom_minimum_size = Vector2(400, 10); foe_box.add_theme_font_size_override("normal_font_size", 15)
	side.add_child(foe_box)

	result_panel = PanelContainer.new()
	result_panel.position = Vector2(240, 220); result_panel.size = Vector2(560, 300)
	result_panel.visible = false
	add_child(result_panel)
	var rv := VBoxContainer.new(); result_panel.add_child(rv)
	result_lbl = RichTextLabel.new(); result_lbl.bbcode_enabled = true; result_lbl.fit_content = true
	result_lbl.custom_minimum_size = Vector2(540, 120); result_lbl.add_theme_font_size_override("normal_font_size", 18)
	rv.add_child(result_lbl)
	var rb := Button.new(); rb.text = "Далі (A / Enter)"; rb.custom_minimum_size = Vector2(0, 50)
	rb.pressed.connect(func(): finished.emit(over))
	rv.add_child(rb)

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
	return rocks.has("%d,%d" % [c, r])

func at(c: int, r: int) -> BUnit:
	for u in units:
		if u.count > 0 and u.c == c and u.r == r:
			return u
	return null

func pick_hex(p: Vector2) -> Vector2i:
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
	return maxi(1, int(U(u).sp) + u.b_sp)

func ini(u: BUnit) -> int:
	return int(U(u).init)

func aura_b(u: BUnit) -> int:
	for v in nb(u.c, u.r):
		var x := at(v.x, v.y)
		if x and x != u and x.side == u.side and x.has("aura"):
			return 2
	return 0

func atk_of(u: BUnit) -> int:
	return int(U(u).a) + u.rk + aura_b(u)

func def_of(u: BUnit) -> int:
	return int(U(u).d) + u.b_d + u.rk + (4 if u.def else 0) + aura_b(u)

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
	if rg and b.has("shieldwall"): mult *= 0.5
	if a.has("rage") and a.count < a.n0 / 2.0: mult *= 1.5
	mult *= 1.0 + 0.1 * a.mor + 0.05 * a.rk
	if a.has("holy") and Db.align_of(b.t) == "evil": mult *= 1.5
	return maxi(1, roundi(base * mod * mult))

func strike(a: BUnit, b: BUnit, mult: float, verb: String, rg := false) -> void:
	fx_hit(a, b, rg)
	if b.has("evade") and randf() < 0.2:
		float_txt(b, "Ухилення", Color("#e2e8ff"))
		add_log("%s ухилилися від удару (%s)" % [b.name(), a.name().to_lower()], b.side)
		return
	var cr := ""
	if a.has("crit") and randf() < 0.2:
		mult *= 2; cr = " Критичний удар!"; float_txt(a, "Крит!", Color("#ffe27a"), -14)
	var d := roll(a, b, mult, rg)
	var before := b.count
	var real := mini(d, b.total())
	a.dealt += real
	float_txt(b, "−%d" % d, Color("#ffe0dc"))
	b.set_total(b.total() - d)
	add_log("%s %s %s: %d шкоди, загинуло %d%s%s" % [a.name(), verb, b.name().to_lower(), d, before - b.count, "" if b.count else ". Загін знищено!", cr], a.side)
	if b.count > 0 and a.has("poison"):
		b.poison_d = maxi(1, roundi(real * 0.2)); b.poison_n = 3
		add_log("%s отруєні" % b.name(), a.side)
	if b.count > 0 and a.has("stun") and randf() < 0.2:
		b.stun = 1; float_txt(b, "Оглушено", Color("#ffd36b"), -14)
		add_log("%s оглушені й пропустять хід" % b.name(), a.side)
	if (a.has("drain") or a.drain_b) and a.count > 0:
		var was := a.count
		var gain := mini(a.n0 * a.hp_max() - a.total(), roundi(real * 0.5))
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
	strike(a, b, (0.5 if sh else 1.0) * (1.0 + 0.1 * moved if charge else 1.0), ("з розгону (%d) атакують" % moved) if (moved and charge) else "атакують")
	if a.has("breath") and a.count > 0:
		splash(a, b, "обпікають подихом")
	if a.has("cleave") and a.count > 0:
		for v in nb(a.c, a.r):
			var x := at(v.x, v.y)
			if x and x.side != a.side and x != b:
				strike(a, x, 0.5, "зачіпають розмахом")
	if b.count > 0 and not a.has("noret") and (not b.ret or b.has("counter")) and a.count > 0:
		b.ret = true
		strike(b, a, 0.5 if int(U(b).shots) > 0 else 1.0, "відповідають:")
	if a.has("twice") and a.count > 0 and b.count > 0:
		strike(a, b, 1.0, "б’ють удруге")

func shoot(a: BUnit, b: BUnit) -> void:
	a.shots -= 1
	var m := 0.5 if dist(pos(a), pos(b)) > 6 else 1.0
	strike(a, b, m, "обстрілюють", true)
	if a.has("double") and b.count > 0:
		strike(a, b, m, "вдруге стріляють у", true)
	if a.has("breath") and a.count > 0:
		splash(a, b, "обпікають подихом")

# ---------- хід бою ----------
func start(my_army: Array, foe_st: Array, title: String) -> void:
	units.clear()
	for ch in unit_layer.get_children():
		ch.queue_free()
	var types := []
	for st in my_army:
		if not types.has(st[0]):
			types.append(st[0])
	var i := 0
	for st in my_army:
		if i >= Db.SLOT.size():
			break
		units.append(BUnit.new(st[0], "me", Db.SLOT[i][0], Db.SLOT[i][1], st[1], morale(st[0], types)))
		i += 1
	units.append(BUnit.new("captain", "me", 1, 3, 1, 0))
	i = 0
	for st in foe_st:
		units.append(BUnit.new(st[0], "foe", Db.FSLOT[i][0], Db.FSLOT[i][1], int(st[1])))
		i += 1
	for u in units:
		var n := preload("res://scripts/UnitNode.gd").new()
		n.setup(u)
		n.position = ctr(u.c, u.r)
		u.node = n
		unit_layer.add_child(n)
	log_box.clear()
	over = ""; round_n = 1; busy = false; auto_b = false; spell_mode = ""
	mana = mana_max
	result_panel.visible = false
	add_log("[b]Бій: %s[/b]" % title, "")
	new_round()
	begin()

func new_round() -> void:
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
	var me: bool = units.any(func(u): return u.side == "me" and u.count > 0)
	var foe: bool = units.any(func(u): return u.side == "foe" and u.count > 0)
	if me and foe:
		return false
	_end_battle("win" if me else "lose")
	return true

func next_turn() -> void:
	if over != "" or check_end():
		return
	oi += 1
	while oi < order.size() and order[oi].count <= 0:
		oi += 1
	if oi >= order.size():
		round_n += 1
		new_round()
		add_log("— Раунд %d —" % round_n, "")
		var g := mini(1 + hero_int / 4, mana_max - mana)
		if g > 0:
			mana += g
			add_log("Герой відновлює %d мани" % g, "me")
	begin()

func begin() -> void:
	if over != "":
		return
	var s := cur()
	s.def = false; s.mv = 0; spell_mode = ""; hint = ""
	if s.poison_n > 0:
		var b: int = s.count
		s.set_total(s.total() - s.poison_d)
		float_txt(s, "−%d отрута" % s.poison_d, Color("#b6f27a"))
		add_log("%s страждають від отрути: −%d, загинуло %d" % [s.name(), s.poison_d, b - s.count], "foe" if s.side == "me" else "me")
		s.poison_n -= 1
		if s.count == 0:
			refresh(); await _pause(0.5); next_turn(); return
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
	if s.side == "foe" or auto_b:
		busy = true
		refresh()
		await _pause(0.6 if s.side == "foe" else 0.4)
		if over != "":
			return
		await ai(s)
		busy = false
		next_turn()

func ai(s: BUnit) -> void:
	var foes := units.filter(func(u): return u.side != s.side and u.count > 0)
	if can_shoot(s):
		foes.sort_custom(_shoot_cmp)
		await do_shoot(s, foes[0])
		return
	var m := reach(s)
	var best = null; var bsc := -1e9
	for f in foes:
		for v in nb(f.c, f.r):
			var d = 0 if (v.x == s.c and v.y == s.r) else m.get(v)
			if d == null:
				continue
			var sc: float = -d * 0.1 + (2.0 if int(Db.U[f.t].shots) > 0 else 0.0) - f.total() / 600.0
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
	if bk != null:
		await move_to(s, bk)
		add_log("%s наступають" % s.name(), s.side)
	else:
		add_log("%s чекають" % s.name(), s.side)
	await _pause(0.3)

func _shoot_cmp(a: BUnit, b: BUnit) -> bool:
	var sa := 1 if int(Db.U[a.t].shots) > 0 else 0
	var sb := 1 if int(Db.U[b.t].shots) > 0 else 0
	return sa > sb or (sa == sb and a.total() < b.total())

func move_to(s: BUnit, v: Vector2i) -> void:
	s.c = v.x; s.r = v.y
	var tw := create_tween()
	tw.tween_property(s.node, "position", ctr(v.x, v.y), 0.32).set_trans(Tween.TRANS_SINE)
	await tw.finished
	refresh()

func do_melee(s: BUnit, f: BUnit, spot: Vector2i) -> void:
	var mvd := dist(pos(s), spot) + s.mv
	if spot != pos(s):
		await move_to(s, spot)
	var dir := (ctr(f.c, f.r) - ctr(s.c, s.r)).normalized() * 18
	var tw := create_tween()
	tw.tween_property(s.node, "position", ctr(s.c, s.r) + dir, 0.12)
	tw.tween_property(s.node, "position", ctr(s.c, s.r), 0.18)
	melee(s, f, mvd)
	refresh()
	await _pause(0.45)

func do_shoot(s: BUnit, f: BUnit) -> void:
	var p := Node2D.new()
	var line := Line2D.new()
	line.points = PackedVector2Array([Vector2(-10, 0), Vector2(10, 0)])
	line.width = 4; line.default_color = Color("#5a3a1a") if not s.has("magic") else Color("#9ad8ff")
	p.add_child(line)
	var a := ctr(s.c, s.r) + Vector2(0, -50)
	var b := ctr(f.c, f.r) + Vector2(0, -40)
	p.position = a; p.rotation = (b - a).angle()
	fx_layer.add_child(p)
	var tw := create_tween()
	tw.tween_property(p, "position", b, 0.28)
	await tw.finished
	p.queue_free()
	shoot(s, f)
	refresh()
	await _pause(0.4)

func _pause(t: float) -> void:
	await get_tree().create_timer(t).timeout

# ---------- заклинання ----------
func spv(sp: Dictionary) -> int:
	return roundi(sp.v * (1.0 + 0.04 * hero_int))

func spc(sp: Dictionary) -> int:
	return maxi(1, int(sp.cost) - hero_int / 10)

func _spell_ds(sp: Dictionary) -> String:
	match sp.id:
		"bolt": return "%d шкоди одному загону" % spv(sp)
		"fire": return "%d шкоди загону і сусідам" % spv(sp)
		"armag": return "%d шкоди всім ворогам" % spv(sp)
		"heal": return "+%d HP, повертає полеглих" % spv(sp)
	return sp.ds

func _pick_spell(id: String) -> void:
	var s := cur()
	if busy or over != "" or s == null or s.side != "me":
		refresh(); return
	spell_mode = "" if spell_mode == id else id
	hint = ""
	refresh()

func cast(sp: Dictionary, u: BUnit) -> void:
	mana -= spc(sp); spell_used += 1; spell_mode = ""
	var v := spv(sp)
	match sp.id:
		"bolt":
			fx_boom(u, Color("#ffe27a")); var b: int = u.count
			float_txt(u, "−%d" % v, Color("#ffe27a")); u.set_total(u.total() - v)
			add_log("Блискавка вражає %s: загинуло %d%s" % [u.name().to_lower(), b - u.count, "" if u.count else ". Загін знищено!"], "me")
		"fire":
			var hit := [u]
			for w in nb(u.c, u.r):
				var x := at(w.x, w.y)
				if x and x.side == "foe": hit.append(x)
			var dead := 0
			for x in hit:
				fx_boom(x, Color("#ff8a2a")); var b: int = x.count
				float_txt(x, "−%d" % v, Color("#ffb36b")); x.set_total(x.total() - v); dead += b - x.count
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
		"vamp":
			u.drain_b = true; float_txt(u, "Кривава жага", Color("#ff9a9a")); add_log("%s відчули кривавий голод" % u.name(), "me")
	if not check_end():
		refresh()

# ---------- введення ----------
func click_hex(h: Vector2i) -> void:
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
	var ab := []
	for a in Db.abl_list(u.t):
		ab.append(a[0])
	hint = "%s ×%d: атака %d, захист %d, шкода %d–%d, HP %d, швидкість %d, ініціатива %d%s%s. %s" % [
		u.name(), u.count, atk_of(u), def_of(u), t.dmg[0], t.dmg[1], t.hp, spd(u), t.init,
		(", постріли %d" % u.shots) if u.shots > 0 else "", (". " + ", ".join(ab)) if ab.size() else "", extra]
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
	over = res
	busy = false
	var lost := []
	for u in units:
		if u.side == "me" and u.t != "captain" and u.count < u.n0:
			lost.append("%s −%d" % [u.name(), u.n0 - u.count])
	var head: String = {"win": "[color=#8fe08a][b]Перемога![/b][/color]", "lose": "[color=#ff8a7a][b]Поразка…[/b][/color]", "run": "[b]Ви відступили з бою.[/b]"}[res]
	result_lbl.text = "%s\nРаундів: %d.\nВтрати: %s." % [head, round_n, ", ".join(lost) if lost.size() else "немає"]
	result_panel.visible = true
	refresh()
	if "--autotest" in OS.get_cmdline_user_args():
		await _pause(0.2)
		finished.emit(over)

func _unhandled_input(e: InputEvent) -> void:
	if not visible:
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		cursor_on = false
		click_hex(pick_hex(e.position))
	elif e is InputEventScreenTouch and e.pressed:
		cursor_on = false
		click_hex(pick_hex(e.position))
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
	var dirs := {
		"u": Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_UP) or Input.get_joy_axis(0, JOY_AXIS_LEFT_Y) < -0.5,
		"d": Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_DOWN) or Input.get_joy_axis(0, JOY_AXIS_LEFT_Y) > 0.5,
		"l": Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_LEFT) or Input.get_joy_axis(0, JOY_AXIS_LEFT_X) < -0.5,
		"r": Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_RIGHT) or Input.get_joy_axis(0, JOY_AXIS_LEFT_X) > 0.5}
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
	if e is InputEventKey and e.pressed:
		_key(e)
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		spell_mode = ""; hint = ""; refresh()
		return
	if e is InputEventJoypadButton and e.pressed:
		cursor_on = true
		if over != "":
			if e.button_index == JOY_BUTTON_A: finished.emit(over)
			return
		match e.button_index:
			JOY_BUTTON_A: click_hex(cursor)
			JOY_BUTTON_B:
				spell_mode = ""; hint = ""; refresh()
			JOY_BUTTON_X: _on_def()
			JOY_BUTTON_Y: _on_wait()
			JOY_BUTTON_LEFT_SHOULDER: _cycle_spell(-1)
			JOY_BUTTON_RIGHT_SHOULDER: _cycle_spell(1)
		refresh()
	elif e is InputEventJoypadMotion and (e.axis == JOY_AXIS_TRIGGER_LEFT or e.axis == JOY_AXIS_TRIGGER_RIGHT):
		if e.axis_value > 0.6 and not _trig:
			_trig = true; _set_auto(not auto_b)
		elif e.axis_value < 0.3:
			_trig = false
var _trig := false

# клавіатура: стрілки — курсор, Enter/пробіл — дія, Esc — скасувати, D — захист, W — чекати, A — автобій, 1–8 — заклинання
func _key(e: InputEventKey) -> void:
	if over != "":
		if e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
			finished.emit(over)
		return
	match e.keycode:
		KEY_LEFT: _move_cursor("l")
		KEY_RIGHT: _move_cursor("r")
		KEY_UP: _move_cursor("u")
		KEY_DOWN: _move_cursor("d")
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not e.echo: click_hex(cursor)
		KEY_ESCAPE:
			spell_mode = ""; hint = ""; refresh()
		KEY_D: if not e.echo: _on_def()
		KEY_W: if not e.echo: _on_wait()
		KEY_A: if not e.echo: _set_auto(not auto_b)
		_:
			var n := e.keycode - KEY_1
			if n >= 0 and n < Db.SPELLS.size() and not e.echo:
				_pick_spell(Db.SPELLS[n].id)
	get_viewport().set_input_as_handled()

func _cycle_spell(d: int) -> void:
	var ids := [""]
	for sp in Db.SPELLS:
		if mana >= spc(sp) and spell_used < 1:
			ids.append(sp.id)
	if ids.size() < 2:
		return
	var j := maxi(0, ids.find(spell_mode))
	spell_mode = ids[(j + d + ids.size()) % ids.size()]

func _move_cursor(k: String) -> void:
	cursor_on = true
	var c := cursor.x; var r := cursor.y
	match k:
		"l": c -= 1
		"r": c += 1
		"u", "d":
			r += -1 if k == "u" else 1
	cursor = Vector2i(clampi(c, 0, C - 1), clampi(r, 0, RW - 1))
	refresh()

# ---------- відображення ----------
func add_log(t: String, side: String) -> void:
	var col := "#9cc8ff" if side == "me" else ("#ff9e8a" if side == "foe" else "#e8c77a")
	log_box.append_text("[color=%s]%s[/color]\n" % [col, t])

func float_txt(u: BUnit, txt: String, col: Color, dy := 0.0) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	var p := ctr(u.c, u.r) + Vector2(-30, -float(Db.U[u.t].h) * 1.55 - 70 + dy)
	l.position = p
	fx_layer.add_child(l)
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "position", p + Vector2(0, -40), 1.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.0).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)

func fx_hit(a: BUnit, b: BUnit, rg: bool) -> void:
	if b.node:
		var tw := create_tween()
		tw.tween_property(b.node, "modulate", Color(1.6, 0.7, 0.7), 0.08)
		tw.tween_property(b.node, "modulate", Color.WHITE, 0.2)

func fx_boom(u: BUnit, col: Color) -> void:
	var p := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 24:
		pts.append(Vector2(cos(TAU * i / 24.0), sin(TAU * i / 24.0) * 0.6) * 20)
	p.polygon = pts; p.color = col
	p.position = ctr(u.c, u.r) + Vector2(0, -30)
	fx_layer.add_child(p)
	var tw := create_tween().set_parallel()
	tw.tween_property(p, "scale", Vector2(3, 3), 0.45)
	tw.tween_property(p, "modulate:a", 0.0, 0.45)
	tw.chain().tween_callback(p.queue_free)

func refresh() -> void:
	var s := cur()
	var mine := over == "" and s != null and s.side == "me" and not busy and not auto_b
	for u in units:
		if u.node:
			u.node.visible = u.count > 0
			u.node.active = s == u and over == ""
			u.node.target = false
	if mine and spell_mode == "":
		for u in units:
			if u.side == "foe" and u.count > 0 and (can_shoot(s) or melee_spot(s, u) != null):
				u.node.target = true
	b_def.disabled = not mine; b_wait.disabled = not mine; b_run.disabled = not mine
	b_auto.text = "Автобій: увімк. (LT / A)" if auto_b else "Автобій (LT / A)"
	mana_lbl.text = "  Мана: %d / %d" % [mana, mana_max]
	for b in spell_box.get_children():
		var sp := _spell(b.get_meta("id"))
		b.disabled = not mine or mana < spc(sp) or spell_used >= 1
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
		tr.custom_minimum_size = Vector2(34, 34)
		var pc := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#2c4a6e") if u.side == "me" else Color("#6e2c34")
		sb.set_corner_radius_all(6)
		if i == oi:
			sb.border_color = Color("#ffd54a"); sb.set_border_width_all(3)
		pc.add_theme_stylebox_override("panel", sb)
		pc.add_child(tr)
		order_box.add_child(pc)
	me_box.text = _army_text("me")
	foe_box.text = _army_text("foe")
	board.queue_redraw()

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
	return out

func _edge_key(a: Vector2, b: Vector2) -> String:
	var p := a.round(); var q := b.round()
	return ("%d,%d,%d,%d" % [p.x, p.y, q.x, q.y]) if (p.x < q.x or (p.x == q.x and p.y < q.y)) else ("%d,%d,%d,%d" % [q.x, q.y, p.x, p.y])

func _region_outline(cells: Dictionary, col: Color, w: float) -> void:
	# обвідка межі групи клітинок: ребра, що належать лише одній клітинці групи
	var cnt := {}; var seg := {}
	for v in cells.keys():
		var pts := hex_pts(v.x, v.y)
		for i in 6:
			var a := pts[i]; var b := pts[(i + 1) % 6]
			var k := _edge_key(a, b)
			cnt[k] = cnt.get(k, 0) + 1; seg[k] = [a, b]
	for k in cnt:
		if cnt[k] == 1:
			board.draw_line(seg[k][0], seg[k][1], Color(col, 0.35), w * 2.6, true)
			board.draw_line(seg[k][0], seg[k][1], col, w, true)

func _spark(p: Vector2, r: float, col: Color) -> void:
	board.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.28, -r * 0.28), p + Vector2(r * 1.4, 0), p + Vector2(r * 0.28, r * 0.28), p + Vector2(0, r), p + Vector2(-r * 0.28, r * 0.28), p + Vector2(-r * 1.4, 0), p + Vector2(-r * 0.28, -r * 0.28)]), col)

func _draw_board() -> void:
	var s := cur()
	var mine := over == "" and s != null and s.side == "me" and not busy and not auto_b and spell_mode == ""
	var m := reach(s) if mine else {}
	var ground := Db.tex("ground"); var dirt := Db.tex("dirt"); var rock := Db.tex("rock")
	var o := ctr(0, 0) - Vector2(W, R); var sz := Vector2(W * (C + 1), (R + 1.5 * R * RW) * SQ + R)
	var uvg := func(pts: PackedVector2Array) -> PackedVector2Array:
		var a := PackedVector2Array()
		for p in pts:
			a.append((p - o) / sz)
		return a
	# урвище під полем
	for r in RW:
		for c in C:
			var sp := PackedVector2Array()
			for p in hex_pts(c, r):
				sp.append(p + Vector2(0, 14))
			var a := PackedVector2Array()
			for p in sp:
				a.append(p / 260.0)
			board.draw_polygon(sp, PackedColorArray([Color(0.55, 0.5, 0.46)]), a, dirt)
	# суцільна місцевість
	for r in RW:
		for c in C:
			var pts := hex_pts(c, r)
			board.draw_polygon(pts, PackedColorArray([Color.WHITE]), uvg.call(pts), ground)
	# зона ходу
	for v in m.keys():
		board.draw_colored_polygon(hex_pts(v.x, v.y), Color(1.0, 0.9, 0.45, 0.16))
	if hover.x >= 0 and over == "":
		board.draw_colored_polygon(hex_pts(hover.x, hover.y), Color(1, 1, 1, 0.12))
	if s and over == "" and s.side == "me":
		board.draw_colored_polygon(hex_pts(s.c, s.r), Color(0.75, 1.0, 0.25, 0.28))
	# тонкі межі клітинок і золоті іскри на кутах
	var verts := {}
	for r in RW:
		for c in C:
			var pts := hex_pts(c, r)
			var ol := pts.duplicate(); ol.append(pts[0])
			board.draw_polyline(ol, Color(0.06, 0.05, 0.02, 0.42), 1.3, true)
			for p in pts:
				verts[p.round()] = true
	for p in verts.keys():
		_spark(p, 4.2, Color(1.0, 0.86, 0.35, 0.85))
	# камені
	for r in RW:
		for c in C:
			if is_rock(c, r):
				var p := ctr(c, r)
				board.draw_texture_rect(rock, Rect2(p + Vector2(-44, -50), Vector2(88, 68)), false)
	# золота обвідка доступної зони і активного загону
	if m.size() > 0:
		var cells := m.duplicate(); cells[pos(s)] = 0
		_region_outline(cells, Color("#ffd54a"), 3.0)
	elif s and over == "":
		_region_outline({pos(s): 0}, Color("#ffd54a"), 3.0)
	if cursor_on and over == "":
		var cp := hex_pts(cursor.x, cursor.y, 0.94); cp.append(cp[0])
		board.draw_polyline(cp, Color("#9cd0ff"), 4, true)
