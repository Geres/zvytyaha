extends Control
## Огляд землі: уся карта зверху з позначками; натисніть клітинку — герой піде туди. Праворуч — сітка земель світу.

signal closed
signal picked(v: Vector2i)

var m          # Map3D
var origin := Vector2.ZERO
var r := 18.0  # радіус клітинки на екрані
var hover := Vector2i(-1, -1)
var cursor := Vector2i(-1, -1)
var area := Rect2(30, 70, 900, 690)
const TER := {"g": Color("#6fae4e"), "f": Color("#2f6e36"), "h": Color("#9aa55a"), "m": Color("#8a8478"), "w": Color("#3d7fc4"), "r": Color("#4a90d0"), "b": Color("#b09060")}
const BIOME_T := {"desert": {"g": Color("#d8c08a"), "f": Color("#9a9a5a")}, "snow": {"g": Color("#e8eef4"), "f": Color("#3a6a5a")}, "steppe": {"g": Color("#c8b870")},
	"swamp": {"g": Color("#6a7a4a"), "w": Color("#4a6a5a")}, "dead": {"g": Color("#7a7068"), "f": Color("#5a5450")}, "volcano": {"g": Color("#5a4a46"), "w": Color("#e0602a"), "r": Color("#e0702a")}}

func _init(map) -> void:
	m = map

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var close := Button.new(); close.text = "Закрити (M / B)"; close.position = Vector2(1080, 14); close.size = Vector2(180, 42); close.pressed.connect(func(): closed.emit()); add_child(close)
	# вписуємо карту в область
	var w: float = (m.MW + 0.5) * sqrt(3.0); var h: float = (m.MH - 1) * 1.5 + 2.0
	r = minf(area.size.x / w, area.size.y / h)
	origin = area.position + Vector2(r * sqrt(3.0) * 0.5, r) + (area.size - Vector2(w, h) * r) * 0.5

func cell_pos(v: Vector2i) -> Vector2:
	return origin + Vector2((v.x + 0.5 * (v.y & 1)) * sqrt(3.0) * r, v.y * 1.5 * r)

func pick(p: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1); var bd := 1e9
	for y in m.MH:
		for x in m.MW:
			var d := p.distance_to(cell_pos(Vector2i(x, y)))
			if d < bd: bd = d; best = Vector2i(x, y)
	return best if bd < r else Vector2i(-1, -1)

func _hex(c: Vector2, rr: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		var a := deg_to_rad(60 * i - 30); pts.append(c + Vector2(cos(a), sin(a)) * rr)
	return pts

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.03, 0.985))
	var f := Db.font(true); var fr := Db.font(false)
	draw_string(f, Vector2(30, 48), "%s — огляд землі" % m.R.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("#e8c77a"))
	var pal: Dictionary = TER.duplicate(); pal.merge(BIOME_T.get(m.biome, {}), true)
	for y in m.MH:
		for x in m.MW:
			var v := Vector2i(x, y); var c := cell_pos(v)
			var col: Color = pal.get(m.ter.get(v, "m"), Color.GRAY)
			if m.road.has(v): col = col.lerp(Color("#c8a878"), 0.55)
			if not m.explored(v): col = Color(0.06, 0.06, 0.08)
			draw_colored_polygon(_hex(c, r * 0.98), col)
			draw_polyline(_hex(c, r * 0.98) + PackedVector2Array([_hex(c, r * 0.98)[0]]), Color(0, 0, 0, 0.25), 1.0)
	# шлях до наведеної клітинки
	if hover.x >= 0 or cursor.x >= 0:
		var tgt := cursor if cursor.x >= 0 else hover
		for v in m.find_path(m.hero_pos, tgt):
			draw_circle(cell_pos(v), r * 0.18, Color("#ffe08a"))
		draw_polyline(_hex(cell_pos(tgt), r * 0.95) + PackedVector2Array([_hex(cell_pos(tgt), r * 0.95)[0]]), Color.WHITE, 2.5)
	# об'єкти
	for v in m.objs:
		var o: Dictionary = m.objs[v]
		if o.has("key") and G.done.has(o.key): continue
		if o.kind == "foe" and not m.quest_active(o): continue
		if not m.explored(v): continue
		var c := cell_pos(v)
		match o.kind:
			"castle": _mark(c, Color("#4a7ae0"), "♜", 1.25)
			"portal": _mark(c, Color("#7ad0ff"), "◎", 1.15)
			"foe": _mark(c, Color("#d04a3a") if not o.get("guard", false) else Color("#8a1a1a"), "★" if o.get("quest", false) else "⚔", 1.0)
			"chest": _mark(c, Color("#c89030"), "$", 0.9)
			"flag": _mark(c, Color("#f0e060"), "⚑", 0.95)
			"art": _mark(c, Color("#ffc830"), "✦", 1.2)
			"bld": draw_circle(c, r * 0.3, Color("#a08060"))
	# герой
	var hc := cell_pos(m.hero_pos)
	draw_circle(hc, r * 0.62, Color.WHITE); draw_circle(hc, r * 0.5, Color("#3a6ad0"))
	draw_string(f, hc + Vector2(-r * 0.32, r * 0.32), "Г", HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 0.9), Color.WHITE)
	# легенда
	var lx := 960.0; var ly := 90.0
	draw_string(f, Vector2(lx, ly), "Позначки", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#e8c77a")); ly += 14
	for it in [[Color("#3a6ad0"), "Г", "Герой"], [Color("#4a7ae0"), "♜", "Замок"], [Color("#7ad0ff"), "◎", "Портал"], [Color("#d04a3a"), "⚔", "Вороги"],
			[Color("#8a1a1a"), "⚔", "Сторожа порталу"], [Color("#d04a3a"), "★", "Квестовий загін"], [Color("#c89030"), "$", "Скриня"], [Color("#f0e060"), "⚑", "Знак лідерства"], [Color("#ffc830"), "✦", "Легендарний артефакт"]]:
		ly += 30
		draw_circle(Vector2(lx + 12, ly - 6), 11, it[0]); draw_string(f, Vector2(lx + 5, ly), it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
		draw_string(fr, Vector2(lx + 32, ly), it[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#eadfc6"))
	# світ: сітка земель 6×6
	ly += 44
	draw_string(f, Vector2(lx, ly), "Світ", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#e8c77a"))
	var cs := 40.0
	for reg in Db.REGS:
		var rr := int(reg.get("r", 0)); var cc := int(reg.get("c", 0))
		var p := Vector2(lx + cc * (cs + 4), ly + 14 + rr * (cs + 4))
		var col := Color("#3a3226")
		if G.visited.has(int(reg.i)): col = Color("#7a6a46")
		if int(reg.i) == G.land: col = Color("#e8c77a")
		draw_rect(Rect2(p, Vector2(cs, cs)), col)
		draw_string(fr, p + Vector2(4, 24), str(int(reg.get("t", 0)) + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0, 0, 0, 0.7) if int(reg.i) == G.land else Color("#eadfc6"))
	draw_string(fr, Vector2(lx, ly + 14 + 6 * (cs + 4) + 20), "золота — ви тут, бурі — відвідані", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#bfb39a"))
	draw_string(fr, Vector2(30, 790), "Натисніть клітинку, щоб герой пішов туди. Геймпад: хрестовина — курсор, A — іти, B — закрити.", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#bfb39a"))

func _mark(c: Vector2, col: Color, sym: String, k: float) -> void:
	draw_circle(c, r * 0.62 * k, Color(0, 0, 0, 0.6)); draw_circle(c, r * 0.52 * k, col)
	draw_string(Db.font(true), c + Vector2(-r * 0.3 * k, r * 0.3 * k), sym, HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 0.8 * k), Color.WHITE)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var v := pick(e.position)
		if v != hover: hover = v; cursor = Vector2i(-1, -1); queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var v2 := pick(e.position)
		if v2.x >= 0: picked.emit(v2)
		accept_event()

func _input(e: InputEvent) -> void:
	if not visible: return
	if (e is InputEventKey and e.pressed and (e.keycode == KEY_M or e.keycode == KEY_ESCAPE)) or (e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_B, JOY_BUTTON_BACK]):
		closed.emit(); get_viewport().set_input_as_handled(); return
	var d := Vector2i.ZERO
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_DPAD_LEFT: d = Vector2i(-1, 0)
			JOY_BUTTON_DPAD_RIGHT: d = Vector2i(1, 0)
			JOY_BUTTON_DPAD_UP: d = Vector2i(0, -1)
			JOY_BUTTON_DPAD_DOWN: d = Vector2i(0, 1)
			JOY_BUTTON_A:
				if cursor.x >= 0: picked.emit(cursor)
				get_viewport().set_input_as_handled(); return
	elif e is InputEventKey and e.pressed:
		match e.keycode:
			KEY_LEFT: d = Vector2i(-1, 0)
			KEY_RIGHT: d = Vector2i(1, 0)
			KEY_UP: d = Vector2i(0, -1)
			KEY_DOWN: d = Vector2i(0, 1)
			KEY_ENTER, KEY_SPACE:
				if cursor.x >= 0: picked.emit(cursor)
				get_viewport().set_input_as_handled(); return
	if d != Vector2i.ZERO:
		if cursor.x < 0: cursor = m.hero_pos
		cursor = Vector2i(clampi(cursor.x + d.x, 0, m.MW - 1), clampi(cursor.y + d.y, 0, m.MH - 1))
		queue_redraw(); get_viewport().set_input_as_handled()
