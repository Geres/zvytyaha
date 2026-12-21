extends Control
## Мінікарта в кутку екрана: місцевість, об'єкти й герой. Клік — іти туди.

var map
const CS := 9.0      # ширина клітинки, px
const TC := {"g": Color("#5f8f3a"), "f": Color("#2f5a26"), "m": Color("#7a7468"), "w": Color("#3a6aa8"), "h": Color("#8a8a4a"), "r": Color("#4a86c8"), "b": Color("#8a6a4a")}

func _ready() -> void:
	position = Vector2(14, 494)
	size = Vector2(CS * (map.MW + 0.5) + 12, CS * 0.866 * map.MH + 46)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Мінікарта: клацніть, щоб піти туди. Вимкнути можна в налаштуваннях."

func _cell_pos(v: Vector2i) -> Vector2:
	return Vector2(6 + (v.x + 0.5 * (v.y & 1)) * CS + CS * 0.5, 24 + v.y * CS * 0.866 + CS * 0.5)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.05, 0.03, 0.82))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#a8843a"), false, 1.0)
	draw_string(Db.font(true), Vector2(8, 17), str(map.R.name), HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 13, Color("#e8c77a"))
	for v in map.ter:
		var t: String = map.ter[v]
		var c: Color = TC.get(t, TC.g)
		if map.road.has(v): c = Color("#b8a070")
		if not map.explored(v): c = Color(0.04, 0.04, 0.06)
		draw_rect(Rect2(_cell_pos(v) - Vector2(CS, CS * 0.9) * 0.5, Vector2(CS, CS * 0.9)), c)
	for v in map.objs:
		var o: Dictionary = map.objs[v]
		if o.has("key") and G.done.has(o.key): continue
		if o.kind == "foe" and not map.quest_active(o): continue
		if not map.explored(v): continue
		var p := _cell_pos(v)
		match o.kind:
			"foe":
				var col := Color("#c04aff") if o.get("rival", false) else (Color("#ff3a2a") if o.get("boss", false) else Color("#e04030"))
				draw_circle(p, 3.6 if (o.get("rival", false) or o.get("boss", false)) else 2.6, col)
			"chest", "qchest": draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), Color("#ffd54a"))
			"art": draw_circle(p, 3.2, Color("#ffb020"))
			"flag": draw_circle(p, 2.2, Color("#fff2a0"))
			"qpoint": draw_circle(p, 3.0, Color("#ffd84a"))
			"portal": draw_circle(p, 3.6, Color("#6ac0ff")); draw_arc(p, 4.8, 0, TAU, 12, Color("#cfeaff"), 1.0)
			"castle": draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color("#e8c77a"))
			"bld": draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color("#ff5a4a") if G.captured.has(map._bkey(v)) else Color("#d8b890"))
	for m in G.marks.get(str(G.land), []):
		var mp := _cell_pos(Vector2i(int(m[0]), int(m[1])))
		draw_rect(Rect2(mp - Vector2(3, 3), Vector2(6, 6)), Color("#ffe14a"), false, 1.5)
	var hp := _cell_pos(map.hero_pos)
	draw_circle(hp, 4.2, Color.BLACK); draw_circle(hp, 3.2, Color.WHITE)
	# легенда
	var ly := size.y - 9.0; var lx := 8.0
	for it in [["Ви", Color.WHITE, 0], ["замок", Color("#e8c77a"), 1], ["ворог", Color("#e04030"), 0], ["скриня", Color("#ffd54a"), 1], ["портал", Color("#6ac0ff"), 0]]:
		if it[2] == 0: draw_circle(Vector2(lx + 3, ly - 3), 3.0, it[1])
		else: draw_rect(Rect2(Vector2(lx, ly - 6), Vector2(6, 6)), it[1])
		draw_string(Db.font(false), Vector2(lx + 9, ly), it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#d8ccb0"))
		lx += 12.0 + Db.font(false).get_string_size(it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 6.0
	draw_string(Db.font(false), Vector2(8, size.y - 22), "Клац — іти туди · подвійний — уся карта", HORIZONTAL_ALIGNMENT_LEFT, size.x - 16, 9, Color("#9c917c"))

var _tap_t := 0
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and (e.double_click or Time.get_ticks_msec() - _tap_t < 350):
		accept_event(); _tap_t = 0
		map.open_overview(); return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		accept_event(); _tap_t = Time.get_ticks_msec()
		var best := Vector2i(-1, -1); var bd := 1e9
		for v in map.ter:
			var d: float = _cell_pos(v).distance_to(e.position)
			if d < bd: bd = d; best = v
		if best.x >= 0 and bd < CS: map.go_to(best)
