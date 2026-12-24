extends PanelContainer
## Вікно армії: герой і всі загони з реальними характеристиками, рангами, здібностями; порядок і розпуск.

signal closed
signal changed

var list: VBoxContainer
var hero_tex: Texture2D
var head_lbl: RichTextLabel
var top_btn: Button      # «Докупити до максимуму»

func _ready() -> void:
	position = Vector2(60, 58); size = Vector2(1160, 700)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.09, 0.07, 0.05, 0.97); bg.border_color = Color("#a8843a"); bg.set_border_width_all(3)
	bg.set_corner_radius_all(10); bg.content_margin_left = 18; bg.content_margin_right = 18; bg.content_margin_top = 12; bg.content_margin_bottom = 12
	add_theme_stylebox_override("panel", bg)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); add_child(vb)
	var head := HBoxContainer.new(); vb.add_child(head)
	var t := Label.new(); t.text = "Армія"; t.add_theme_font_override("font", Db.font(true)); t.add_theme_font_size_override("font_size", 28)
	t.add_theme_color_override("font_color", Color("#e8c77a")); head.add_child(t)
	head_lbl = RichTextLabel.new(); head_lbl.bbcode_enabled = true; head_lbl.fit_content = true; head_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_lbl.add_theme_font_size_override("normal_font_size", 17); head_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE; head.add_child(head_lbl)
	var close := Button.new(); close.text = "Закрити (B)"; close.custom_minimum_size = Vector2(150, 42); close.pressed.connect(func(): closed.emit()); head.add_child(close)
	top_btn = Button.new(); top_btn.custom_minimum_size = Vector2(0, 48); top_btn.add_theme_font_size_override("font_size", 19)
	top_btn.icon = Db.skill_icon("coins-pile", Color("#4a3a28"), Color("#ffe9b0")); top_btn.add_theme_constant_override("icon_max_width", 28)
	top_btn.pressed.connect(_top_up); vb.add_child(top_btn)
	var note := Label.new(); note.modulate = Color(1, 1, 1, 0.65); note.add_theme_font_size_override("font_size", 14)
	note.text = "Характеристики вже з урахуванням рангу, навичок і спорядження. Порядок загонів визначає, де вони стануть на полі бою. Наведіть на здібність, щоб побачити, що вона дає."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; vb.add_child(note)
	var sc := ScrollContainer.new(); sc.follow_focus = true; sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; vb.add_child(sc)
	list = VBoxContainer.new(); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; list.add_theme_constant_override("separation", 8); sc.add_child(list)
	refresh()

func _row(icon: Texture2D, txt: String, btns: Array) -> void:
	var pc := PanelContainer.new(); list.add_child(pc)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); pc.add_child(row)
	var ic := TextureRect.new(); ic.texture = icon; ic.custom_minimum_size = Vector2(72, 72); ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(ic)
	var l := RichTextLabel.new(); l.bbcode_enabled = true; l.fit_content = true; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("normal_font_size", 15); l.text = txt; l.mouse_filter = Control.MOUSE_FILTER_PASS; row.add_child(l)
	for b in btns:
		var bt := Button.new(); bt.text = b[0]; bt.custom_minimum_size = Vector2(b[3] if b.size() > 3 else 52, 46); bt.disabled = b[2]
		bt.pressed.connect(b[1]); row.add_child(bt)

## чи можна зараз докуповувати: у рогалику — будь-де на карті замку, у пригоді — біля замку
func _top_up_state() -> void:
	var mp := get_parent()
	if mp == null or not mp.has_method("top_up_cost"): top_btn.visible = false; return
	if G.mode != "rogue" and not mp.near_castle():
		top_btn.text = "Докупити армію до максимуму — підійдіть до замку цієї землі"; top_btn.disabled = true; return
	var cost: int = mp.top_up_cost()
	var can: bool = mp.top_up_types().any(func(t): return mp.can_hire(t) > 0)
	top_btn.disabled = not can
	if cost <= 0: top_btn.text = "Армію докуплено до максимуму"
	elif not can: top_btn.text = "Докупити до максимуму · потрібно %d золота, у вас %d" % [cost, G.gold]
	elif G.gold >= cost: top_btn.text = "Докупити всю армію до максимуму · %d золота" % cost
	else: top_btn.text = "Докупити, на скільки вистачить золота · є %d з %d" % [G.gold, cost]

func _top_up() -> void:
	var mp := get_parent()
	if mp == null or not mp.has_method("buy_max"): return
	if int(mp.buy_max()) > 0: Snd.sfx("coin")
	refresh(); changed.emit()

func refresh() -> void:
	_top_up_state()
	for c in list.get_children(): c.queue_free()
	var bb := G.battle_bonus()
	var used := 0
	for a in G.army: used += int(a[1]) * int(Db.U[a[0]].get("lead", 1))
	head_lbl.text = "   Загонів: [b]%d / %d[/b]   Лідерство героя: [b]%d[/b] [color=#9c917c](кожен загін окремо не більший за лідерство)[/color]" % [G.army.size(), G.max_stacks(), G.lead_total()]
	# герой
	var hs := G.hero_unit_stats()
	var hbits := []
	if bb.hregen > 0: hbits.append("відновлення %d%%" % roundi(bb.hregen * 100))
	if bb.hcrit > 0: hbits.append("крит %d%%" % roundi(bb.hcrit * 100))
	if bb.hlife: hbits.append("друге дихання")
	if bb.hduel: hbits.append("дуелянт")
	_row(hero_tex if hero_tex else Db.skill_icon("breastplate", Color("#3a6ad0"), Color.WHITE), "[font_size=20][b][color=#a8c8ff]Герой[/color][/b][/font_size]  рівень %d\n[color=#d8ccb0]здоров’я [b]%d[/b] · атака [b]%d[/b] · захист [b]%d[/b] · шкода [b]%d–%d[/b] · швидкість [b]%d[/b][/color]%s\n%s" % [
		G.lvl, hs.hp, hs.a, hs.d, hs.dmg[0], hs.dmg[1], hs.sp, ("  [color=#ffc860]%s[/color]" % ", ".join(hbits)) if hbits.size() else "", Db.abl_bb("captain")], [])
	for i in G.army.size():
		var t: String = G.army[i][0]; var n: int = G.army[i][1]
		var u: Dictionary = Db.U[t]
		var rk := G.rank_of(t)
		var a := int(u.a) + rk + int(bb.atk); var d := int(u.d) + rk + int(bb.def)
		var ini := int(u.init) + int(bb.init); var spd := int(u.sp) + int(bb.spd)
		var mult := 1.0 + 0.05 * rk
		var shots := int(u.shots) + (int(bb.shots) if int(u.shots) > 0 else 0)
		var dm := mult * (1.0 + (float(bb.rng) if int(u.shots) > 0 else float(bb.melee)))
		var mx := int(G.lead_total() / maxi(1, int(u.get("lead", 1))))
		var nx := "" if rk >= G.RANKS.size() - 1 else " · досвід %d/%d" % [int(G.ux.get(t, 0)), G.rank_need(rk + 1)]
		var txt := "[font_size=19][b]%s[/b][/font_size] ×%d [color=#9c917c](макс. %d)[/color]   [color=#e8c77a]%s «%s»[/color][color=#9c917c]%s[/color]\n" % [u.n, n, mx, G.ROM[rk], G.RANKS[rk][0], nx]
		txt += "[color=#d8ccb0]здоров’я [b]%d[/b] · атака [b]%d[/b] · захист [b]%d[/b] · шкода [b]%d–%d[/b] · швидкість [b]%d[/b] · ініціатива [b]%d[/b]%s[/color]\n" % [
			int(u.hp), a, d, roundi(int(u.dmg[0]) * dm), roundi(int(u.dmg[1]) * dm), spd, ini, (" · постріли [b]%d[/b]" % shots) if shots > 0 else ""]
		txt += "[color=#9c917c]%s · загін б’є приблизно на %d–%d[/color]   %s" % [Db.race_name(u.race), roundi(int(u.dmg[0]) * dm * n), roundi(int(u.dmg[1]) * dm * n), Db.abl_bb(t)]
		var ii := i
		var stg := int(u.get("stage", 0))
		if u.has("evo"):
			var nu: Dictionary = Db.U[u.evo]
			if G.can_evolve(t):
				var nul := str(nu.get("ult2", "")) if int(nu.get("stage", 0)) == 3 else str(nu.get("ult", ""))
				txt += "\n[color=#ffd24a][b]Готові до еволюції![/b] → %s (%s): здоров’я %d, атака %d, захист %d%s[/color]" % [nu.n, G.EVO_N[int(nu.get("stage", 1))], int(nu.hp), int(nu.a), int(nu.d), (", нова навичка «%s»" % Db.ABL[nul][0]) if nul != "" and Db.ABL.has(nul) else ""]
			else:
				txt += "\n[color=#9c917c]Еволюція на 10-му рівні → %s[/color]" % nu.n
		var btns := [["▲", func(): _move(ii, -1), i == 0], ["▼", func(): _move(ii, 1), i == G.army.size() - 1]]
		if G.can_evolve(t): btns.append(["Еволюція " + "★".repeat(stg + 1), func(): _evolve(ii), false, 160])
		btns.append(["Розпустити", func(): _dismiss(ii), G.army.size() <= 1, 130])
		_row(Db.fig_tex(t, "me"), txt, btns)

func _move(i: int, d: int) -> void:
	var j := i + d
	if j < 0 or j >= G.army.size(): return
	var tmp = G.army[i]; G.army[i] = G.army[j]; G.army[j] = tmp
	G.save(); refresh(); changed.emit()

func _evolve(i: int) -> void:
	var msg := G.evolve(i)
	if msg == "": return
	if msg.begins_with("Еволюція"): Snd.jingle("victory"); Snd.rumble(0.4, 0.7, 0.4); G.diary_add(msg)
	G.save(); refresh(); changed.emit()
	var mp := get_parent()
	if mp and mp.has_method("_hint"): mp._hint(msg)

func _dismiss(i: int) -> void:
	if G.army.size() <= 1: return
	G.army.remove_at(i); G.save(); refresh(); changed.emit()

func _input(e: InputEvent) -> void:
	if not visible: return
	if (e is InputEventKey and e.pressed and (e.keycode == KEY_ESCAPE or e.keycode == KEY_U)) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B):
		closed.emit(); get_viewport().set_input_as_handled()
