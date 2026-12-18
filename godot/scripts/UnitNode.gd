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
		draw_arc(Vector2(0, -2), 31, 0, TAU, 40, Color("#ffd54a"), 5)
	if target:
		draw_arc(Vector2(0, -2), 31, 0, TAU, 40, Color("#ff5a3a"), 4)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# значок кількості і смужка здоров'я над головою
	var h := float(Db.U[u.t].h) * 1.55
	var y := -h - 30.0
	var lost: bool = me and u.count < u.n0
	var txt := ("%d/%d" % [u.count, u.n0]) if lost else str(u.count)
	var font := ThemeDB.fallback_font
	var fs := 17
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := maxf(40.0, tw + 14.0)
	var bg := Color("#5a1414") if lost else (Color("#1f3f9a") if me else Color("#8a1f17"))
	draw_rect(Rect2(-w / 2, y, w, 22), bg)
	draw_rect(Rect2(-w / 2, y, w, 22), Color(1, 1, 1, 0.85), false, 1.5)
	draw_string(font, Vector2(-tw / 2, y + 17), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	var f := clampf(float(u.total()) / float(u.n0 * u.hp_max()), 0.0, 1.0)
	var hc := Color("#5fd35a") if f > 0.66 else (Color("#f2c94c") if f > 0.33 else Color("#ef5a4a"))
	draw_rect(Rect2(-w / 2, y + 24, w, 6), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(-w / 2, y + 24, w * f, 6), hc)
	if u.rk > 0:
		draw_circle(Vector2(-w / 2 - 12, y + 11), 11, Color("#e8b23a"))
		var rs := str(u.rk)
		draw_string(font, Vector2(-w / 2 - 12 - font.get_string_size(rs, 0, -1, 14).x / 2, y + 16), rs, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#2a1c00"))
