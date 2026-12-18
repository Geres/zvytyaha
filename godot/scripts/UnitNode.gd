extends Node2D
## Фігурка загону на полі бою: підставка, фігурка, значок кількості, смужка здоров'я.

var u
var spr: Sprite2D
var active := false
var target := false
var cursor := false
var bob := 0.0
const FS := 1.55 / 2.0   # масштаб фігурки на полі

func setup(unit) -> void:
	u = unit
	spr = Sprite2D.new()
	spr.texture = Db.fig_tex(u.t, u.side)
	spr.centered = false
	spr.offset = Db.fig_origin(u.t, u.side) * Db.FIG_SCALE
	spr.scale = Vector2(FS, FS)
	spr.position = Vector2(0, -4)
	add_child(spr)

func _process(delta: float) -> void:
	bob += delta
	if u and u.count > 0:
		var k := 1.0 + 0.018 * sin(bob * 2.4 + float(u.c * 3 + u.r))
		spr.scale = Vector2(FS, FS * k)
	queue_redraw()

func _draw() -> void:
	if u == null or u.count <= 0:
		return
	var me: bool = u.side == "me"
	var col := Color("#2a4fb0") if me else Color("#a02a20")
	if u.t == "captain":
		col = Color("#7a2ab0")
	draw_set_transform(Vector2.ZERO, 0, Vector2(1, 0.38))
	draw_circle(Vector2(0, 8), 32, Color(0, 0, 0, 0.28))
	draw_circle(Vector2(0, 0), 27, col.darkened(0.25))
	draw_circle(Vector2(0, -2), 24, col)
	draw_arc(Vector2(0, -2), 24, 0, TAU, 40, Color("#d8a440"), 3)
	if active:
		draw_arc(Vector2(0, -2), 31, 0, TAU, 40, Color(1.0, 0.85, 0.3, 0.9), 3)
	if target:
		draw_arc(Vector2(0, -2), 31, 0, TAU, 40, Color("#ff5a3a"), 4)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# штандарт над загоном: блакитний — свій, рожево-червоний — ворог
	var h := float(Db.U[u.t].h) * 1.55
	var top := -h - 50.0
	var bw := 28.0; var bh := 30.0
	var flag := Color("#8ec5f0") if me else Color("#f0a0a8")
	if u.t == "captain":
		flag = Color("#c7a0f0")
	var lost: bool = me and u.count < u.n0
	draw_line(Vector2(0, top - 6), Vector2(0, top + bh + 14), Color("#5a4630"), 2.0, true)
	draw_rect(Rect2(-bw / 2 - 3, top - 4, bw + 6, 4), Color("#c9a040"))
	var poly := PackedVector2Array([Vector2(-bw / 2, top), Vector2(bw / 2, top), Vector2(bw / 2, top + bh), Vector2(0, top + bh + 9), Vector2(-bw / 2, top + bh)])
	draw_colored_polygon(poly, flag.darkened(0.35) if lost else flag)
	var ol := poly.duplicate(); ol.append(poly[0])
	draw_polyline(ol, Color("#c9a040"), 1.5, true)
	var font := Db.font(true)
	var txt := str(u.count)
	var fs := 18 if txt.length() < 4 else 14
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(-tw / 2, top + bh / 2 + 6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#1a2230") if not lost else Color("#fff0e0"))
	# смужка здоров'я під штандартом
	var f := clampf(float(u.total()) / float(u.n0 * u.hp_max()), 0.0, 1.0)
	var hc := Color("#e8c77a") if f > 0.5 else (Color("#e8902a") if f > 0.25 else Color("#e0402a"))
	draw_rect(Rect2(-24, top + bh + 14, 48, 6), Color(0.1, 0.05, 0.05, 0.85))
	draw_rect(Rect2(-24, top + bh + 14, 48 * f, 6), hc)
	draw_rect(Rect2(-24, top + bh + 14, 48, 6), Color("#c9a040"), false, 1.0)
	if u.rk > 0:
		_star(Vector2(bw / 2 + 2, top - 2), 7.0)

func _star(p: Vector2, r: float) -> void:
	var a := PackedVector2Array()
	for i in 10:
		var rr := r if i % 2 == 0 else r * 0.45
		var ang := -PI / 2 + i * PI / 5
		a.append(p + Vector2(cos(ang), sin(ang)) * rr)
	draw_colored_polygon(a, Color("#ffd54a"))
