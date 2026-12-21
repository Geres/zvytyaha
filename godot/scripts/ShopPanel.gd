extends PanelContainer
## Крамниця землі: рідкісні артефакти (ринок) або рідкісні загони-найманці (казарма). Асортимент оновлюється кожні 30 хв часу гри.

signal closed

var m          # Map3D
var mode := "arts"
var list: VBoxContainer
var head: RichTextLabel

func _init(map, md: String) -> void:
	m = map; mode = md

func _ready() -> void:
	position = Vector2(140, 70); size = Vector2(1000, 660)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.09, 0.07, 0.05, 0.97); bg.border_color = Color("#c8a040"); bg.set_border_width_all(3)
	bg.set_corner_radius_all(10); bg.content_margin_left = 18; bg.content_margin_right = 18; bg.content_margin_top = 12; bg.content_margin_bottom = 12
	add_theme_stylebox_override("panel", bg)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); add_child(vb)
	var hb := HBoxContainer.new(); vb.add_child(hb)
	var t := Label.new(); t.text = "Крамниця рідкісних артефактів" if mode == "arts" else "Найманці: рідкісні загони"
	t.add_theme_font_override("font", Db.font(true)); t.add_theme_font_size_override("font_size", 28); t.add_theme_color_override("font_color", Color("#e8c77a")); hb.add_child(t)
	head = RichTextLabel.new(); head.bbcode_enabled = true; head.fit_content = true; head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_theme_font_size_override("normal_font_size", 16); head.mouse_filter = Control.MOUSE_FILTER_IGNORE; hb.add_child(head)
	var close := Button.new(); close.text = "Вийти (B)"; close.custom_minimum_size = Vector2(140, 42); close.pressed.connect(func(): closed.emit()); hb.add_child(close)
	var sc := ScrollContainer.new(); sc.follow_focus = true; sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; vb.add_child(sc)
	list = VBoxContainer.new(); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; list.add_theme_constant_override("separation", 8); sc.add_child(list)
	refresh()

func _row(icon: Texture2D, txt: String, btn_txt: String, dis: bool, cb: Callable) -> Button:
	var pc := PanelContainer.new(); list.add_child(pc)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 14); pc.add_child(row)
	var ic := TextureRect.new(); ic.texture = icon; ic.custom_minimum_size = Vector2(80, 80); ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(ic)
	var l := RichTextLabel.new(); l.bbcode_enabled = true; l.fit_content = true; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("normal_font_size", 16); l.text = txt; l.mouse_filter = Control.MOUSE_FILTER_PASS; row.add_child(l)
	var b := Button.new(); b.text = btn_txt; b.custom_minimum_size = Vector2(200, 54); b.disabled = dis; b.pressed.connect(cb); b.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(b)
	return b

func refresh() -> void:
	for c in list.get_children(): c.queue_free()
	var sh: Dictionary = m.shop_data()
	var left := 1800.0 - (G.play_t - float(sh.t))
	head.text = "   Золото: [b][color=#ffd86a]%d[/color][/b]   [color=#9c917c]новий товар через %s часу гри[/color]" % [G.gold, G.clock_str(maxf(0, left))]
	var first: Button = null
	if mode == "arts":
		if sh.arts.is_empty():
			var l := Label.new(); l.text = "Усе розкупили. Новий товар привезуть згодом."; list.add_child(l)
		for i in sh.arts.size():
			var id: String = sh.arts[i]
			var it := G.item(id); var r: Dictionary = Db.ITEMS.rar[int(it.tier)]
			var price := int(r.p) * (3 if int(it.tier) < 4 else 2)
			var cur: String = G.eq.get(it.slot, "")
			var txt := "[font_size=20][b]%s[/b][/font_size]  [color=%s]%s[/color]\n%s%s" % [it.n, r.c, r.n, G.ds_of(id), ("\n[color=#9c917c]Зараз у слоті: %s[/color]" % G.item(cur).n) if cur != "" else ""]
			var ii: int = i
			var b := _row(Db.item_icon(id), txt, "Купити · %d" % price, G.gold < price, func():
				if G.gold < price: return
				G.gold -= price; G.give_item(id); sh.arts.remove_at(ii); G.save(); refresh(); m.refresh()
				m.item_popup(id, "Покупка"))
			if first == null and not b.disabled: first = b
	else:
		if sh.units.is_empty():
			var l2 := Label.new(); l2.text = "Найманців немає. Нові прийдуть згодом."; list.add_child(l2)
		for i in sh.units.size():
			var t: String = sh.units[i][0]; var stock: int = sh.units[i][1]
			var u: Dictionary = Db.U[t]
			var price := roundi(int(u.price) * 1.5 * (1.0 - 0.1 * G.skr("trade")))
			var have: int = m.have_of(t); var mx: int = m.max_of(t)
			var can_stack: bool = have > 0 or G.army.size() < G.max_stacks()
			var n: int = mini(mini(stock, mx - have), int(G.gold / maxi(1, price)))
			var txt2 := "[font_size=20][b]%s[/b][/font_size]  [color=#9c917c]%s · у загоні %d / %d · у продажу %d[/color]\n[color=#d8ccb0]здоров’я %d · атака %d · захист %d · шкода %d–%d · швидкість %d%s[/color]\n%s" % [
				u.n, Db.race_name(u.race), have, mx, stock, int(u.hp), int(u.a), int(u.d), int(u.dmg[0]), int(u.dmg[1]), int(u.sp), (" · постріли %d" % int(u.shots)) if int(u.shots) > 0 else "", Db.abl_bb(t)]
			if not can_stack: txt2 += "\n[color=#ff8a7a]Немає вільного місця для нового загону.[/color]"
			var ii2: int = i
			var b2 := _row(Db.fig_tex(t, "me"), txt2, ("Найняти %d · %d" % [n, n * price]) if n > 0 else "Недоступно · %d/шт." % price, n <= 0 or not can_stack, func():
				var k: int = mini(mini(int(sh.units[ii2][1]), m.max_of(t) - m.have_of(t)), int(G.gold / maxi(1, price)))
				if k <= 0: return
				G.gold -= k * price
				var found := false
				for a in G.army:
					if a[0] == t: a[1] = int(a[1]) + k; found = true
				if not found: G.army.append([t, k])
				sh.units[ii2][1] = int(sh.units[ii2][1]) - k
				if int(sh.units[ii2][1]) <= 0: sh.units.remove_at(ii2)
				G.save(); refresh(); m.refresh(); m._hint("Найнято: %s ×%d." % [u.n, k]))
			if first == null and not b2.disabled: first = b2
	if first: first.grab_focus.call_deferred()

func _input(e: InputEvent) -> void:
	if not visible: return
	if (e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B):
		closed.emit(); get_viewport().set_input_as_handled()
