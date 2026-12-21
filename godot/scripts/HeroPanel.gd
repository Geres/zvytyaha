extends PanelContainer
## Вікно героя: портрет, 14 слотів спорядження, характеристики, сумка з вкладками і картка предмета.

signal closed
signal changed

const LEFT := ["helm", "amulet", "cloak", "armor", "shoulder", "belt", "banner"]
const RIGHT := ["weapon", "shield", "gloves", "ring", "boots", "mount", "relic"]
const PERSONAL := ["bracers", "charm", "medal"]   # речі, що посилюють героя особисто
const GOLD := Color("#e8c77a")

var tab := "all"
var sel := ""          # вибраний предмет: "bag:<індекс>" або "eq:<слот>"
var slot_btns := {}
var stats_lbl: RichTextLabel
var tabs_box: HFlowContainer
var grid: GridContainer
var card_icon: TextureRect
var card_txt: RichTextLabel
var card_btns: HBoxContainer
var title_lbl: Label
var portrait_vp: SubViewport
var portrait_model: Node3D
var bview

func _init(view_helper) -> void:
	bview = view_helper

func _ready() -> void:
	position = Vector2(30, 58); size = Vector2(1220, 700)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.09, 0.07, 0.05, 0.97); bg.border_color = Color("#a8843a"); bg.set_border_width_all(3)
	bg.set_corner_radius_all(10); bg.content_margin_left = 18; bg.content_margin_right = 18; bg.content_margin_top = 12; bg.content_margin_bottom = 12
	add_theme_stylebox_override("panel", bg)
	var root := HBoxContainer.new(); root.add_theme_constant_override("separation", 18); add_child(root)
	# ---- ліва частина: герой ----
	var left := VBoxContainer.new(); left.custom_minimum_size = Vector2(470, 0); left.add_theme_constant_override("separation", 8); root.add_child(left)
	title_lbl = Label.new(); title_lbl.add_theme_font_override("font", Db.font(true)); title_lbl.add_theme_font_size_override("font_size", 26)
	title_lbl.add_theme_color_override("font_color", GOLD); title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; left.add_child(title_lbl)
	var doll := HBoxContainer.new(); doll.add_theme_constant_override("separation", 10); doll.alignment = BoxContainer.ALIGNMENT_CENTER; left.add_child(doll)
	doll.add_child(_slot_col(LEFT))
	var mid := VBoxContainer.new(); mid.add_theme_constant_override("separation", 4); doll.add_child(mid)
	var pc := SubViewportContainer.new(); pc.custom_minimum_size = Vector2(250, 410); pc.stretch = true; mid.add_child(pc)
	portrait_vp = SubViewport.new(); portrait_vp.own_world_3d = true; portrait_vp.transparent_bg = true; portrait_vp.size = Vector2i(250, 410); pc.add_child(portrait_vp)
	_build_portrait()
	var pl := Label.new(); pl.text = "Особисто героєві"; pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; pl.add_theme_font_size_override("font_size", 14)
	pl.add_theme_color_override("font_color", GOLD); mid.add_child(pl)
	var prow := HBoxContainer.new(); prow.alignment = BoxContainer.ALIGNMENT_CENTER; prow.add_theme_constant_override("separation", 10); mid.add_child(prow)
	for sl in PERSONAL:
		var b := Button.new(); b.custom_minimum_size = Vector2(66, 66); b.expand_icon = true; b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var s2: String = sl
		b.pressed.connect(func(): _pick_slot(s2)); prow.add_child(b); slot_btns[sl] = b
	doll.add_child(_slot_col(RIGHT))
	stats_lbl = RichTextLabel.new(); stats_lbl.bbcode_enabled = true; stats_lbl.fit_content = true; stats_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_lbl.add_theme_font_size_override("normal_font_size", 15); left.add_child(stats_lbl)
	# ---- права частина: сумка ----
	var right := VBoxContainer.new(); right.size_flags_horizontal = Control.SIZE_EXPAND_FILL; right.add_theme_constant_override("separation", 8); root.add_child(right)
	var head := HBoxContainer.new(); right.add_child(head)
	var bl := Label.new(); bl.text = "Сумка"; bl.add_theme_font_override("font", Db.font(true)); bl.add_theme_font_size_override("font_size", 24)
	bl.add_theme_color_override("font_color", GOLD); bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(bl)
	var close := Button.new(); close.text = "Закрити (B)"; close.custom_minimum_size = Vector2(150, 42); close.pressed.connect(func(): closed.emit()); head.add_child(close)
	tabs_box = HFlowContainer.new(); tabs_box.add_theme_constant_override("h_separation", 6); tabs_box.add_theme_constant_override("v_separation", 6); right.add_child(tabs_box)
	var sc := ScrollContainer.new(); sc.follow_focus = true; sc.custom_minimum_size = Vector2(0, 300); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; right.add_child(sc)
	grid = GridContainer.new(); grid.columns = 8; grid.add_theme_constant_override("h_separation", 8); grid.add_theme_constant_override("v_separation", 8); sc.add_child(grid)
	# картка предмета
	var card := PanelContainer.new(); card.custom_minimum_size = Vector2(0, 190); right.add_child(card)
	var cb := HBoxContainer.new(); cb.add_theme_constant_override("separation", 14); card.add_child(cb)
	card_icon = TextureRect.new(); card_icon.custom_minimum_size = Vector2(110, 110); card_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; cb.add_child(card_icon)
	var cv := VBoxContainer.new(); cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cb.add_child(cv)
	card_txt = RichTextLabel.new(); card_txt.bbcode_enabled = true; card_txt.fit_content = true; card_txt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_txt.add_theme_font_size_override("normal_font_size", 16); card_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE; cv.add_child(card_txt)
	card_btns = HBoxContainer.new(); card_btns.add_theme_constant_override("separation", 8); cv.add_child(card_btns)
	refresh()

func _slot_col(list: Array) -> VBoxContainer:
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 6)
	for sl in list:
		var b := Button.new(); b.custom_minimum_size = Vector2(66, 66); b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var s2: String = sl
		b.pressed.connect(func(): _pick_slot(s2))
		col.add_child(b); slot_btns[sl] = b
	return col

func _build_portrait() -> void:
	var w := Node3D.new(); portrait_vp.add_child(w)
	var cam := Camera3D.new(); cam.position = Vector3(0, 1.0, 4.6); cam.fov = 30; w.add_child(cam); cam.look_at(Vector3(0, 0.62, 0))
	var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-35, 30, 0); l.light_energy = 1.2; w.add_child(l)
	var l2 := OmniLight3D.new(); l2.position = Vector3(-1.5, 1.5, 1.5); l2.light_color = Color("#ffd8a0"); l2.light_energy = 0.8; w.add_child(l2)
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.45, 0.45, 0.5); env.environment = e; w.add_child(env)
	var stand := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.7; cm.bottom_radius = 0.75; cm.height = 0.08; stand.mesh = cm
	var sm := StandardMaterial3D.new(); sm.albedo_color = Color("#3a2c1c"); stand.material_override = sm; stand.position.y = -0.04; w.add_child(stand)
	portrait_model = bview._make_model(bview._model("captain"))
	portrait_model.scale = Vector3.ONE * 0.62
	w.add_child(portrait_model)
	bview.play(portrait_model, "Idle", true)
	var tw := portrait_model.create_tween().set_loops()
	tw.tween_property(portrait_model, "rotation:y", TAU, 14.0).from(0.0)

func _rar(id: String) -> Dictionary:
	return Db.ITEMS.rar[int(G.item(id).tier)]

func _slot_name(sl: String) -> String:
	for s in Db.ITEMS.slots:
		if s[0] == sl: return s[1]
	return sl

func _style(col: Color, selected: bool) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.1, 0.08, 0.06, 0.9) if not selected else Color(0.28, 0.22, 0.1, 0.95)
	st.border_color = col; st.set_border_width_all(3 if not selected else 4); st.set_corner_radius_all(8)
	return st

func _paint(b: Button, col: Color, selected: bool) -> void:
	for k in ["normal", "hover", "pressed", "focus"]:
		var st := _style(col.lightened(0.25) if k in ["hover", "focus"] else col, selected or k == "pressed")
		b.add_theme_stylebox_override(k, st)

func refresh() -> void:
	var b := G.bonus()
	title_lbl.text = "Герой · рівень %d%s" % [G.lvl, (" · «%s»" % G.title_on) if G.title_on != "" else ""]
	# слоти
	for sl in slot_btns:
		var btn: Button = slot_btns[sl]
		var id: String = G.eq.get(sl, "")
		btn.icon = Db.item_icon(id) if id != "" else Db.item_icon("%s_3" % sl)
		btn.text = ""
		btn.self_modulate = Color.WHITE if id != "" else Color(0.45, 0.42, 0.38, 0.75)
		btn.tooltip_text = ("%s: %s" % [G.item(id).n, G.ds_of(id)]) if id != "" else "Слот «%s» порожній" % _slot_name(sl)
		_paint(btn, Color(_rar(id).c) if id != "" else Color("#6a5a40"), sel == "eq:" + sl or tab == sl)
	# характеристики
	var hs := G.hero_unit_stats()
	stats_lbl.text = "[color=#bfb39a]Особисто:[/color] здоров’я [b]%d[/b], атака [b]%d[/b], захист [b]%d[/b], шкода [b]%d–%d[/b], швидкість [b]%d[/b]\n[color=#bfb39a]Усім військам:[/color] атака [b]+%d[/b], захист [b]+%d[/b], швидкість [b]+%d[/b], крит [b]+%d%%[/b]\n[color=#bfb39a]Лідерство[/color] [b]%d[/b]   [color=#bfb39a]Інтелект[/color] [b]%d[/b]   [color=#bfb39a]Мана[/color] [b]%d[/b]   [color=#bfb39a]Заклинання[/color] [b]+%d%%[/b]" % [
		hs.hp, hs.a, hs.d, hs.dmg[0], hs.dmg[1], hs.sp, int(b.atk), int(b.def), int(b.spd), roundi(b.crit * 100), G.lead_total(), G.hero_int(), G.mana_max(), roundi(b.spell * 100)]
	var sc := G.set_counts(); var sl2 := []
	for su in sc:
		if int(sc[su]) >= 1: sl2.append("[color=%s]«%s» %d/5[/color]" % ["#8fe08a" if int(sc[su]) >= 2 else "#9c917c", str(Db.ITEMS.sets.get(su, {}).get("n", su)), int(sc[su])])
	stats_lbl.text += "\n[color=#bfb39a]Клас:[/color] [b]%s[/b]%s" % [G.CLASSES.get(G.hclass, G.CLASSES.warrior).n, ("   [color=#bfb39a]Набори:[/color] " + ", ".join(sl2)) if sl2.size() > 0 else ""]
	# вкладки
	for c in tabs_box.get_children(): c.queue_free()
	var cnt := {}
	for id in G.bag: cnt[G.item(id).slot] = int(cnt.get(G.item(id).slot, 0)) + 1
	var tl := [["all", "Усі"]]
	for s in Db.ITEMS.slots: tl.append([s[0], s[1]])
	for t in tl:
		var n: int = G.bag.size() if t[0] == "all" else int(cnt.get(t[0], 0))
		var tb := Button.new(); tb.text = "%s %d" % [t[1], n]; tb.toggle_mode = true; tb.button_pressed = tab == t[0]
		tb.add_theme_font_size_override("font_size", 14); tb.custom_minimum_size = Vector2(0, 34)
		if n == 0 and t[0] != "all": tb.modulate = Color(1, 1, 1, 0.5)
		var key: String = t[0]
		tb.pressed.connect(func(): tab = key; sel = ""; refresh())
		tabs_box.add_child(tb)
	# сумка
	for c in grid.get_children(): c.queue_free()
	var list := []
	for i in G.bag.size():
		var id: String = G.bag[i]
		if tab == "all" or G.item(id).slot == tab: list.append(i)
	list.sort_custom(func(x, y): return int(G.item(G.bag[x]).tier) > int(G.item(G.bag[y]).tier))
	for i in list:
		var id: String = G.bag[i]
		var bt := Button.new(); bt.custom_minimum_size = Vector2(76, 76); bt.icon = Db.item_icon(id); bt.expand_icon = true
		bt.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER; bt.tooltip_text = "%s\n%s" % [G.item(id).n, G.ds_of(id)]
		_paint(bt, Color(_rar(id).c), sel == "bag:%d" % i)
		var ii: int = i
		bt.pressed.connect(func(): sel = "bag:%d" % ii; refresh())
		grid.add_child(bt)
		var ru1 := str(G.ench.get(id, ""))
		if G.RUNES.has(ru1):
			var rmk := Label.new(); rmk.text = "✦"; rmk.add_theme_font_size_override("font_size", 18); rmk.add_theme_color_override("font_color", Color(G.RUNES[ru1].c))
			rmk.add_theme_color_override("font_outline_color", Color.BLACK); rmk.add_theme_constant_override("outline_size", 4); rmk.position = Vector2(4, 50); rmk.mouse_filter = Control.MOUSE_FILTER_IGNORE; bt.add_child(rmk)
		# стрілка: краща (зелена ▲) чи гірша (червона ▼) за вдягнуту річ
		var scr := G.cmp_score(id)
		if absf(scr) > 0.05:
			var ar := Label.new(); ar.text = "▲" if scr > 0 else "▼"; ar.add_theme_font_size_override("font_size", 20)
			ar.add_theme_color_override("font_color", Color("#7fff6a") if scr > 0 else Color("#ff6a5a")); ar.add_theme_color_override("font_outline_color", Color.BLACK); ar.add_theme_constant_override("outline_size", 5)
			ar.position = Vector2(54, 0); ar.mouse_filter = Control.MOUSE_FILTER_IGNORE; bt.add_child(ar)
	if list.is_empty():
		var l := Label.new(); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(600, 0)
		l.text = "Сумка порожня. Предмети лежать у скринях, випадають з переможених ворогів, а легендарні артефакти світяться на картах золотими кулями." if G.bag.is_empty() else "У сумці немає предметів для цього слота."
		grid.add_child(l)
	_card()

func _pick_slot(sl: String) -> void:
	if G.eq.get(sl, "") != "": sel = "eq:" + sl
	else: sel = ""
	tab = sl
	refresh()

func _cur_id() -> String:
	if sel.begins_with("bag:"):
		var i := int(sel.substr(4))
		return G.bag[i] if i < G.bag.size() else ""
	if sel.begins_with("eq:"):
		return G.eq.get(sel.substr(3), "")
	return ""

func _card() -> void:
	for c in card_btns.get_children(): c.queue_free()
	var id := _cur_id()
	if id == "":
		card_icon.texture = null
		if tab != "all":
			var cid: String = G.eq.get(tab, "")
			card_txt.text = "[b]Слот «%s»[/b]\n%s" % [_slot_name(tab), ("Вдягнуто: [b]%s[/b]. Виберіть його, щоб зняти чи покращити." % G.item(cid).n) if cid != "" else "Порожньо. Виберіть предмет у сумці, щоб вдягнути."]
		else:
			card_txt.text = "[color=#bfb39a]Виберіть предмет у сумці або слот героя. Вкладки вгорі показують речі для кожного слота.[/color]"
		return
	var it := G.item(id); var r := _rar(id)
	card_icon.texture = Db.item_icon(id)
	var stars := "★".repeat(G.lv_of(id) - 1)
	var cur: String = G.eq.get(it.slot, "")
	var cmp := ""
	if sel.begins_with("bag:") and cur != "":
		cmp = "\n[color=#9c917c]Зараз у слоті: %s — %s[/color]" % [G.item(cur).n, G.ds_of(cur)]
	if sel.begins_with("bag:"):
		cmp += "\n[b]Якщо вдягнути:[/b] " + G.cmp_txt(id)
	card_txt.text = "[b][font_size=20]%s[/font_size][/b]  [color=%s]%s[/color]\n[color=#bfb39a]%s · рівень %d %s[/color]\n%s%s" % [it.n, r.c, r.n, _slot_name(it.slot), G.lv_of(id), stars, G.ds_of(id), cmp]
	var su := G.set_of(id)
	if su != "":
		card_txt.text += "\n" + G.set_ds(su)
	if sel.begins_with("bag:"):
		var i := int(sel.substr(4))
		_btn("Вдягнути", func(): _equip(i), false)
		_btn("Продати · %d" % G.price_of(id), func(): _sell(i), false)
	else:
		var sl: String = sel.substr(3)
		_btn("Зняти", func(): _unequip(sl), false)
	var up := G.price_of(id)
	_btn("Покращити · %d" % up if G.lv_of(id) < G.AMAX else "Найвищий рівень", func(): _upgrade(id), G.lv_of(id) >= G.AMAX or G.gold < up)

func _btn(t: String, cb: Callable, dis: bool) -> void:
	var b := Button.new(); b.text = t; b.custom_minimum_size = Vector2(180, 44); b.disabled = dis; b.pressed.connect(cb); card_btns.add_child(b)

func _equip(i: int) -> void:
	var id: String = G.bag[i]
	var sl: String = G.item(id).slot
	G.bag.remove_at(i)
	if G.eq.get(sl, "") != "": G.bag.append(G.eq[sl])
	G.eq[sl] = id
	sel = "eq:" + sl
	_done()

func _unequip(sl: String) -> void:
	if G.eq.get(sl, "") == "": return
	G.bag.append(G.eq[sl]); G.eq.erase(sl); sel = ""
	_done()

func _sell(i: int) -> void:
	var id: String = G.bag[i]
	G.gold += G.price_of(id); G.bag.remove_at(i); sel = ""
	_done()

func _upgrade(id: String) -> void:
	var c := G.price_of(id)
	if G.gold < c or G.lv_of(id) >= G.AMAX: return
	G.gold -= c; G.alv[id] = G.lv_of(id) + 1
	_done()

func _done() -> void:
	G.save(); refresh(); changed.emit()
	await get_tree().process_frame
	if card_btns.get_child_count() > 0: card_btns.get_child(0).grab_focus()

func _input(e: InputEvent) -> void:
	if not visible: return
	if (e is InputEventKey and e.pressed and (e.keycode == KEY_ESCAPE or e.keycode == KEY_I)) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B):
		closed.emit(); get_viewport().set_input_as_handled()
