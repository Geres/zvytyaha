extends PanelContainer
## Дерево навичок: 4 гілки (Сила, Дух, Магія — спільні очки; Герой — окремі очки).

signal closed
signal changed

var tab := 0
var sel := ""
var pts_lbl: RichTextLabel
var tabs_box: HBoxContainer
var tree: Control
var info: RichTextLabel
var learn_btn: Button
var desc_lbl: Label
var nodes := {}

func _ready() -> void:
	position = Vector2(60, 58); size = Vector2(1160, 700)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.09, 0.07, 0.05, 0.97); bg.border_color = Color("#a8843a"); bg.set_border_width_all(3)
	bg.set_corner_radius_all(10); bg.content_margin_left = 18; bg.content_margin_right = 18; bg.content_margin_top = 12; bg.content_margin_bottom = 12
	add_theme_stylebox_override("panel", bg)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); add_child(vb)
	var head := HBoxContainer.new(); vb.add_child(head)
	var t := Label.new(); t.text = "Навички героя"; t.add_theme_font_override("font", Db.font(true)); t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color("#e8c77a")); head.add_child(t)
	pts_lbl = RichTextLabel.new(); pts_lbl.bbcode_enabled = true; pts_lbl.fit_content = true; pts_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pts_lbl.add_theme_font_size_override("normal_font_size", 17); pts_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE; head.add_child(pts_lbl)
	var close := Button.new(); close.text = "Закрити (B)"; close.custom_minimum_size = Vector2(150, 42); close.pressed.connect(func(): closed.emit()); head.add_child(close)
	tabs_box = HBoxContainer.new(); tabs_box.add_theme_constant_override("separation", 8); vb.add_child(tabs_box)
	desc_lbl = Label.new(); desc_lbl.modulate = Color(1, 1, 1, 0.7); desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; desc_lbl.custom_minimum_size = Vector2(100, 0); vb.add_child(desc_lbl)
	var body := HBoxContainer.new(); body.add_theme_constant_override("separation", 18); body.size_flags_vertical = Control.SIZE_EXPAND_FILL; vb.add_child(body)
	tree = Control.new(); tree.custom_minimum_size = Vector2(700, 520); tree.draw.connect(_draw_lines); body.add_child(tree)
	var side := PanelContainer.new(); side.size_flags_horizontal = Control.SIZE_EXPAND_FILL; body.add_child(side)
	var sv := VBoxContainer.new(); sv.add_theme_constant_override("separation", 12); side.add_child(sv)
	info = RichTextLabel.new(); info.bbcode_enabled = true; info.fit_content = true; info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_theme_font_size_override("normal_font_size", 17); sv.add_child(info)
	learn_btn = Button.new(); learn_btn.custom_minimum_size = Vector2(0, 54); learn_btn.add_theme_font_size_override("font_size", 20)
	learn_btn.pressed.connect(_learn); sv.add_child(learn_btn)
	refresh()

func _branch_pts(b: int) -> int:
	match b:
		3: return G.hsp
		4: return G.bs_pts()
		5: return G.star_pts()
	return G.sp

func _in_tab(x: Dictionary, b: int) -> bool:
	return int(x.b) == b and (b != 4 or str(x.get("hero", "")) == G.hero_id)

func refresh() -> void:
	pts_lbl.text = "   Очки навичок: [b][color=#ffe08a]%d[/color][/b] [color=#9c917c](Сила, Дух, Магія; +3 за рівень)[/color]   Очки героя: [b][color=#ffc860]%d[/color][/b] [color=#9c917c](гілка «Герой»; +1 за рівень)[/color]" % [G.sp, G.hsp]
	if tab == 4: pts_lbl.text = "   Очки бойової навички: [b][color=#d9a8ff]%d[/color][/b] [color=#9c917c](+1 за рівень)[/color]" % G.bs_pts()
	elif tab == 5: pts_lbl.text = "   Вільні зорі: [b][color=#9fd0ff]%d[/color][/b] [color=#9c917c](усього %d; з 20 рівня +2 за рівень)[/color]" % [G.star_pts(), G.stars_total()]
	for c in tabs_box.get_children(): c.queue_free()
	for i in G.BR.size():
		var n := 0
		for x in G.SK: if _in_tab(x, i): n += G.skr(x.id)
		var b := Button.new(); b.text = "%s  %d" % [G.BR[i][0], n]; b.toggle_mode = true; b.button_pressed = i == tab
		b.custom_minimum_size = Vector2(170, 44); b.add_theme_font_size_override("font_size", 17)
		b.add_theme_color_override("font_color", Color(G.BR[i][1]).lightened(0.35)); b.add_theme_color_override("font_pressed_color", Color(G.BR[i][1]).lightened(0.55))
		var ii := i
		b.pressed.connect(func(): tab = ii; sel = ""; refresh())
		tabs_box.add_child(b)
	desc_lbl.text = G.BR[tab][2]
	if tab == 4: desc_lbl.text = G.hero_skill_text(G.hero_id)
	# вузли
	for c in tree.get_children(): c.queue_free()
	nodes.clear()
	var col := Color(G.BR[tab][1])
	var list := G.SK.filter(func(x): return _in_tab(x, tab))
	if sel == "" and list.size() > 0: sel = list[0].id
	for x in list:
		var r := G.skr(x.id); var ok := G.sk_req_ok(x)
		var b := Button.new(); b.custom_minimum_size = Vector2(196, 104); b.size = Vector2(196, 104)
		b.position = _node_pos(x) - b.size * 0.5
		var bg := col if r > 0 else (col.darkened(0.45) if ok else Color("#3a342a"))
		var fg := Color.WHITE if r > 0 else (Color("#e8dcc0") if ok else Color("#8a8270"))
		b.icon = Db.skill_icon(x.ic, bg, fg); b.expand_icon = false; b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s\n%s" % [x.n, "●".repeat(r) + "○".repeat(int(x.max) - r)]
		b.add_theme_font_size_override("font_size", 15); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = "%s: %s" % [x.n, G.sk_ds(x.id, maxi(1, r))]
		if x.id == sel:
			var st := StyleBoxFlat.new(); st.bg_color = Color(0.25, 0.2, 0.1, 0.95); st.border_color = Color("#ffe08a"); st.set_border_width_all(3); st.set_corner_radius_all(8)
			for k in ["normal", "hover", "focus", "pressed"]: b.add_theme_stylebox_override(k, st)
		var id: String = x.id
		b.pressed.connect(func(): sel = id; refresh())
		tree.add_child(b); nodes[x.id] = b
	tree.queue_redraw()
	_info()

func _node_pos(x: Dictionary) -> Vector2:
	return Vector2(118 + int(x.p[1]) * 232, 62 + int(x.p[0]) * 132)

func _draw_lines() -> void:
	var col := Color(G.BR[tab][1])
	for x in G.SK:
		if not _in_tab(x, tab): continue
		for rq in x.get("req", []):
			var a := _node_pos(G.sk_def(rq[0])); var b := _node_pos(x)
			var ok := G.skr(rq[0]) >= int(rq[1])
			tree.draw_line(a, b, col if ok else Color("#6a6458"), 4.0 if ok else 2.0)

func _info() -> void:
	var x := G.sk_def(sel)
	if x.is_empty(): info.text = ""; learn_btn.visible = false; return
	learn_btn.visible = true
	var r := G.skr(x.id); var mx := int(x.max); var ok := G.sk_req_ok(x)
	var col: String = G.BR[int(x.b)][1]
	var t := "[font_size=24][b][color=%s]%s[/color][/b][/font_size]\nранг %d з %d\n\n" % [Color(col).lightened(0.3).to_html(false), x.n, r, mx]
	t += ("[b]Зараз:[/b] %s.\n" % G.sk_ds(x.id, r)) if r > 0 else "Ще не вивчено.\n"
	t += ("[b]Наступний ранг:[/b] %s.\n" % G.sk_ds(x.id, r + 1)) if r < mx else "Максимальний ранг.\n"
	if x.has("req"):
		var rl := []
		for rq in x.req: rl.append("%s %d%s" % [G.sk_def(rq[0]).n, int(rq[1]), " ✓" if G.skr(rq[0]) >= int(rq[1]) else ""])
		t += "\n[color=#bfb39a]Потрібно: %s[/color]\n" % ", ".join(rl)
	if int(x.b) == 3: t += "\n[color=#ffc860]Гілка героя: вивчається за окремі очки героя.[/color]"
	if int(x.b) == 4: t += "\n[color=#d9a8ff]Покращує навичку «%s». Очки: 1 за кожен рівень героя.[/color]" % G.HERO_SKILL.get(G.hero_id, {}).get("n", "")
	if int(x.b) == 5 and G.stars_total() == 0: t += "\n[color=#9fd0ff]Зорі з'являються з 20 рівня героя: по 2 за кожен рівень.[/color]"
	info.text = t
	var pts := _branch_pts(int(x.b))
	learn_btn.disabled = r >= mx or not ok or pts < 1
	learn_btn.text = "Вивчено повністю" if r >= mx else ("Спершу вивчіть попередні" if not ok else ("Немає вільних очок" if pts < 1 else ("Вивчити за 1 очко героя" if int(x.b) == 3 else ("Запалити зорю" if int(x.b) == 5 else "Вивчити за 1 очко"))))

func _learn() -> void:
	if G.sk_learn(sel):
		G.save(); refresh(); changed.emit()
		learn_btn.grab_focus.call_deferred()

func _input(e: InputEvent) -> void:
	if not visible: return
	if (e is InputEventKey and e.pressed and (e.keycode == KEY_ESCAPE or e.keycode == KEY_K)) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B):
		closed.emit(); get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		tab = (tab + (1 if e.button_index == JOY_BUTTON_RIGHT_SHOULDER else G.BR.size() - 1)) % G.BR.size(); sel = ""; refresh(); get_viewport().set_input_as_handled()
