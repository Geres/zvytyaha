extends Control
## Вікна меню: нова гра (клас і складність), завантаження/збереження в слоти, налаштування.

signal closed
signal chosen(data: Dictionary)

const GOLD := Color("#e8c77a")
var box: VBoxContainer
var pc: PanelContainer

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.55); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(dim)
	var cc := CenterContainer.new(); cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(cc)
	pc = PanelContainer.new(); cc.add_child(pc)
	box = VBoxContainer.new(); box.custom_minimum_size = Vector2(620, 0); box.add_theme_constant_override("separation", 10); pc.add_child(box)

func _title(t: String) -> void:
	var l := Label.new(); l.text = t; l.add_theme_font_override("font", Db.font(true)); l.add_theme_font_size_override("font_size", 34)
	l.add_theme_color_override("font_color", GOLD); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; box.add_child(l)

var _spoke := false
func _text(t: String, sz := 16) -> RichTextLabel:
	var r := RichTextLabel.new(); r.bbcode_enabled = true; r.fit_content = true; r.text = t; r.add_theme_font_size_override("normal_font_size", sz)
	box.add_child(r)
	if not _spoke and sz >= 15 and not OS.get_cmdline_user_args().has("--pathtest"):
		_spoke = true; Snd.speak_text.call_deferred(t)
	return r

func _exit_tree() -> void:
	if _spoke: Snd.hush()

func _btn(t: String, cb: Callable, parent: Node = null) -> Button:
	var b := Button.new(); b.text = t; b.custom_minimum_size = Vector2(0, 48); b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(cb); (parent if parent else box).add_child(b); return b

func _close() -> void:
	closed.emit(); queue_free()

func _unhandled_input(e: InputEvent) -> void:
	if (e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled(); _close()

func _focus_first() -> void:
	await get_tree().process_frame
	for c in box.get_children():
		if c is Button and not c.disabled: c.grab_focus(); return
		if c is HBoxContainer:
			for c2 in c.get_children():
				if c2 is Button and not c2.disabled: c2.grab_focus(); return

# ---------- нова гра ----------
var _cls := "warrior"
var _hero := "ratybor"
var _hero_btns := {}
var _diff := 1
var _cls_btns := {}
var _diff_btns: Array = []
var _ds: RichTextLabel
func build_new_game() -> void:
	_title("Нова гра")
	var l0 := Label.new(); l0.text = "Герой"; l0.add_theme_color_override("font_color", GOLD); box.add_child(l0)
	var hb0 := HBoxContainer.new(); hb0.add_theme_constant_override("separation", 8); box.add_child(hb0)
	for k in G.HEROES:
		var hbt := _btn(G.HEROES[k].n, func(): _hero = k; _upd_ng(), hb0); hbt.toggle_mode = true; hbt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hero_btns[k] = hbt
	var l1 := Label.new(); l1.text = "Клас героя"; l1.add_theme_color_override("font_color", GOLD); box.add_child(l1)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 8); box.add_child(hb)
	for k in G.CLASSES:
		var b := _btn(G.CLASSES[k].n, func(): _cls = k; _upd_ng(), hb); b.toggle_mode = true; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.icon = Db.skill_icon({"warrior": "broadsword", "mage": "wizard-staff", "commander": "rally-the-troops"}[k], Color({"warrior": "#a03030", "mage": "#3050a8", "commander": "#3a8a4a"}[k]), Color.WHITE)
		b.add_theme_constant_override("icon_max_width", 28)
		_cls_btns[k] = b
	var l2 := Label.new(); l2.text = "Складність"; l2.add_theme_color_override("font_color", GOLD); box.add_child(l2)
	var hb2 := HBoxContainer.new(); hb2.add_theme_constant_override("separation", 8); box.add_child(hb2)
	for i in [3, 0, 1, 2]:
		var b := _btn(G.DIFF_N[i], func(): _diff = i; _upd_ng(), hb2); b.toggle_mode = true; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_diff_btns.append(b)
	_ds = _text("")
	_ds.custom_minimum_size = Vector2(600, 96)
	var hb3 := HBoxContainer.new(); hb3.add_theme_constant_override("separation", 8); box.add_child(hb3)
	var go := _btn("Почати пригоду", func(): chosen.emit({"cls": _cls, "diff": _diff, "hero": _hero}); queue_free(), hb3); go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bk := _btn("Назад", _close, hb3); bk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upd_ng()
	go.call_deferred("grab_focus")

func _upd_ng() -> void:
	for k in _cls_btns: _cls_btns[k].button_pressed = k == _cls
	for k in _hero_btns: _hero_btns[k].button_pressed = k == _hero
	for i in 4: _diff_btns[[3, 0, 1, 2].find(i)].button_pressed = i == _diff
	var dd: String = ["Вороги слабші на 30%. Для знайомства з грою.", "Збалансована гра.", "Вороги сильніші на 35%. Для досвідчених полководців.", "Для дітей: вороги вдвічі слабші, у налаштуваннях можна ввімкнути великий шрифт."][_diff]
	_ds.text = "[b][color=#e8c77a]%s.[/color][/b] %s [i]%s[/i]\n" % [G.HEROES[_hero].n, G.HEROES[_hero].bio, G.HEROES[_hero].ab + ("\n[color=#9fd0ff]" + G.hero_skill_text(_hero) + "[/color]" if G.hero_skill_text(_hero) != "" else "")] + "[b][color=#e8c77a]%s.[/color][/b] %s\n[b][color=#e8c77a]%s.[/color][/b] %s\n[color=#9c917c]Сила ворогів також зростає, коли рівень героя випереджає землю.[/color]" % [G.CLASSES[_cls].n, G.CLASSES[_cls].ds, G.DIFF_N[_diff], dd]

# ---------- слоти ----------
func build_slots(saving: bool) -> void:
	_title("Зберегти гру" if saving else "Завантажити гру")
	for i in G.SLOTS.size():
		if saving and i == 3: continue
		var inf := G.slot_info(i)
		var nm := ("Автозбереження" if i == 3 else "Слот %d" % (i + 1))
		var b := _btn("%s — %s" % [nm, inf if inf != "" else "порожньо"], func():
			if saving:
				G.slot = i; G.save(); chosen.emit({"slot": i}); queue_free()
			else:
				chosen.emit({"slot": i}); queue_free())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 16)
		if not saving and inf == "": b.disabled = true
		if saving and i == G.slot: b.text += "   ← поточний"
	_btn("Назад", _close)
	_focus_first()

# ---------- налаштування ----------
# ---------- перевірка геймпада й звуку (діагностика для Steam Deck) ----------
var _pt_lbl: RichTextLabel
var _pt_log := []
func build_padtest() -> void:
	_title("Перевірка керування й звуку")
	_text("Натискайте кнопки й рухайте стіки — нижче видно, що бачить гра. Якщо список контролерів порожній або натискання не з'являються, сфотографуйте цей екран і надішліть розробнику.", 15)
	_pt_lbl = _text("", 15)
	_btn("Програти тестовий звук", func(): Snd.sfx("coin"); Snd.say("chest"))
	_btn("Закрити (B або Esc)", _close)
	_pt_refresh()
	_focus_first()

func _pt_refresh() -> void:
	if _pt_lbl == null: return
	var pads := []
	for d in Input.get_connected_joypads(): pads.append("№%d: %s" % [d, Input.get_joy_name(d)])
	var outs := AudioServer.get_output_device_list()
	_pt_lbl.text = "[b]Контролери:[/b] %s\n[b]Звук:[/b] пристрій «%s», частота %d Гц, гучність музики %d%%\n[b]Останні натискання:[/b]\n%s" % [
		", ".join(pads) if pads.size() > 0 else "[color=#ff8a7a]жодного не знайдено[/color]", AudioServer.output_device, int(AudioServer.get_mix_rate()), int(float(Snd.cfg.music) * 100),
		"\n".join(_pt_log) if _pt_log.size() > 0 else "—"]

func _pt_input(e: InputEvent) -> void:
	if _pt_lbl == null: return
	var t := ""
	if e is InputEventJoypadButton and e.pressed: t = "кнопка %d на контролері №%d" % [e.button_index, e.device]
	elif e is InputEventJoypadMotion and absf(e.axis_value) > 0.6: t = "вісь %d = %.1f (контролер №%d)" % [e.axis, e.axis_value, e.device]
	elif e is InputEventKey and e.pressed: t = "клавіша %s" % OS.get_keycode_string(e.keycode)
	elif e is InputEventScreenTouch and e.pressed: t = "дотик до екрана"
	if t != "":
		_pt_log.push_front(t); _pt_log = _pt_log.slice(0, 6); _pt_refresh()

func build_settings() -> void:
	_title("Налаштування")
	_slider("Гучність музики", "music", 0.0, 1.0, 0.05)
	_slider("Гучність звуків", "sfx", 0.0, 1.0, 0.05)
	if not Snd.VOICE_OFF: _slider("Гучність озвучки", "voice", 0.0, 1.0, 0.05)
	_slider("Швидкість анімацій бою", "speed", 0.5, 3.0, 0.25)
	var qh := HBoxContainer.new(); qh.add_theme_constant_override("separation", 6); box.add_child(qh)
	var ql := Label.new(); ql.text = "Якість графіки:"; ql.custom_minimum_size = Vector2(220, 0); qh.add_child(ql)
	for qi in 4:
		var qb: Button = _btn(Snd.QUALITY_N[qi], func():
			Snd.cfg.quality = qi
			if qi == 0: Snd.cfg.shadows = false
			Snd.save_cfg(); Snd.apply(); Snd.changed.emit(); _rebuild(func(): build_settings()), qh)
		qb.toggle_mode = true; qb.button_pressed = int(Snd.cfg.get("quality", 2)) == qi; qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text("[color=#9c917c]Низька — найплавніше на слабкому планшеті й у браузері; ультра — найчіткіша картинка (згладжування 4×, чіткі тіні; на Steam Deck увімкнено за замовчуванням).[/color]", 13)
	_check("Повний екран", "fullscreen")
	_check("Тіні", "shadows")
	_check("Економія батареї: завжди 30 кадрів/с", "eco")
	_check("Мінікарта", "minimap")
	_check("Великий шрифт (зручно дітям і на маленькому екрані)", "bigfont")
	_check("Показувати FPS (кадри за секунду)", "fps")
	var sdl := Label.new(); sdl.text = "Steam Deck"; sdl.add_theme_color_override("font_color", GOLD); sdl.add_theme_font_size_override("font_size", 20); box.add_child(sdl)
	_check("Авто-живлення: від батареї 40 кадрів/с, від мережі 60%s" % ("  (зараз: батарея)" if Snd.on_battery else ""), "power_auto")
	_check("Великий інтерфейс: більші кнопки для пальців", "bigui")
	_check("Вібрація (удари, криті, перемога, медалі)", "rumble")
	_check("Гіроскоп: нахил пристрою обертає камеру", "gyro")
	_slider("Чутливість гіроскопа", "gyro_sens", 0.3, 3.0, 0.1)
	if not Snd.VOICE_OFF: _check("Тихіша музика, коли звучить озвучка", "duck")
	var dvh := HBoxContainer.new(); box.add_child(dvh)
	var dvl := Label.new(); dvl.text = "Гучність для «%s»" % Snd.dev_name().left(28); dvl.custom_minimum_size = Vector2(300, 0); dvh.add_child(dvl)
	var dvs := HSlider.new(); dvs.min_value = 0.1; dvs.max_value = 1.0; dvs.step = 0.05; dvs.custom_minimum_size = Vector2(220, 30); dvs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dvs.value = float(Snd.cfg.get("dev_vol", {}).get(Snd.dev_name(), 1.0)); dvh.add_child(dvs)
	dvs.value_changed.connect(func(x: float): var dv: Dictionary = Snd.cfg.get("dev_vol", {}); dv[Snd.dev_name()] = x; Snd.cfg.dev_vol = dv; Snd._apply_dev_vol())
	_text("[color=#9c917c]Окрема гучність запам'ятовується для кожного пристрою виводу: динаміків, навушників, Bluetooth. Перепризначити кнопки можна в Steam: кнопка ⊙ → Налаштування контролера. Щоб працювали гіроскоп і задні кнопки L4/R4/L5/R5, у Steam для гри має бути вимкнений «Steam Input», або налаштуйте їх там на потрібні дії.[/color]", 13)
	_btn("Перевірка керування й звуку (Steam Deck)", func(): var d2 = get_script().new(); get_parent().add_child(d2); d2.build_padtest())
	if not Snd.VOICE_OFF: _check("Субтитри до озвучки", "subs")
	var kc := CheckBox.new(); kc.text = "Дитячий режим: великий шрифт, без розстановки"; kc.button_pressed = bool(Snd.cfg.get("kid", false)); box.add_child(kc)
	kc.toggled.connect(func(v): Snd.cfg.kid = v; Snd.cfg.bigfont = v or bool(Snd.cfg.get("bigfont", false)); Snd.cfg.deploy = not v; Snd.save_cfg(); Snd.changed.emit())
	_check("Погода й ефекти на карті", "weather")
	_check("Підказки для новачка", "tips")
	_check("Швидка ходьба героя на карті", "fastwalk")
	_check("Туман війни (нові землі відкриваються, коли герой підходить)", "fog")
	var hbx := HBoxContainer.new(); hbx.add_theme_constant_override("separation", 8); box.add_child(hbx)
	_btn("Клавіші…", func(): _rebuild(build_keys), hbx)
	_btn("Хмарне збереження…", func(): _rebuild(build_cloud), hbx)
	_text("[color=#9c917c]Керування: ЛКМ — іти/атакувати, Q/E — камера, коліщатко — наближення, U — армія, K — навички, M — карта, I — герой, J — журнал, G — до найближчої цілі, H — порада радника, N — маркер, P — режим фото, R — вміння загону в бою, F5 — швидке збереження. Сенсорний екран: два пальці — поворот і наближення камери.[/color]", 14)
	_btn("Готово", func(): Snd.save_cfg(); _close())
	_focus_first()

func _slider(label: String, key: String, mn: float, mx: float, st: float) -> void:
	var hb := HBoxContainer.new(); box.add_child(hb)
	var l := Label.new(); l.text = label; l.custom_minimum_size = Vector2(300, 0); hb.add_child(l)
	var s := HSlider.new(); s.min_value = mn; s.max_value = mx; s.step = st; s.value = float(Snd.cfg[key]); s.custom_minimum_size = Vector2(220, 30)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(s)
	var v := Label.new(); v.custom_minimum_size = Vector2(60, 0); hb.add_child(v)
	var fmt := func(x: float) -> String: return ("×%.2f" % x) if key == "speed" else ("%d%%" % roundi(x * 100))
	v.text = fmt.call(s.value)
	s.value_changed.connect(func(x: float):
		Snd.cfg[key] = x; v.text = fmt.call(x); Snd.apply()
		if key == "sfx": Snd.sfx("coin", 0.7))

func _check(label: String, key: String) -> void:
	var c := CheckButton.new(); c.text = label; c.button_pressed = bool(Snd.cfg[key]); box.add_child(c)
	c.toggled.connect(func(on: bool): Snd.cfg[key] = on; Snd.apply(); Snd.emit_signal("changed"))

func _scroll(h := 400) -> VBoxContainer:
	var sc := ScrollContainer.new(); sc.follow_focus = true; sc.custom_minimum_size = Vector2(640, h); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; box.add_child(sc)
	var vb := VBoxContainer.new(); vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; vb.add_theme_constant_override("separation", 6); sc.add_child(vb)
	return vb

func _rt(parent: Node, t: String, sz := 15) -> RichTextLabel:
	var r := RichTextLabel.new(); r.bbcode_enabled = true; r.fit_content = true; r.text = t; r.add_theme_font_size_override("normal_font_size", sz)
	r.custom_minimum_size = Vector2(600, 0); parent.add_child(r); return r

func _tabs(items: Array, cur: String, cb: Callable) -> void:
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 6); box.add_child(hb); hb.add_to_group("zv_tabs")
	for it in items:
		var b := Button.new(); b.text = it[1]; b.toggle_mode = true; b.button_pressed = it[0] == cur; b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; var k: String = it[0]; b.pressed.connect(func(): cb.call(k)); hb.add_child(b)

func _rebuild(f: Callable) -> void:
	for c in box.get_children(): c.queue_free()
	await get_tree().process_frame
	f.call()

# ---------- журнал: квести, бестіарій, досягнення ----------
func build_journal(map, tab := "q") -> void:
	_title("Журнал")
	_tabs([["q", "Квести"], ["b", "Бестіарій"], ["m", "Досягнення"], ["d", "Похід"], ["l", "Легенди"], ["e", "Енциклопедія"], ["c", "Карти"], ["w", "Щоденник"], ["s", "Статистика"]], tab, func(k): _rebuild(func(): build_journal(map, k)))
	var vb := _scroll(430)
	match tab:
		"q":
			var qs := G.active_quests()
			if qs.is_empty(): _rt(vb, "[color=#9c917c]Активних завдань немає. Їх дають мешканці сіл і таверни.[/color]")
			for q in qs:
				var ln: String = Db.REGS[int(q.land)].name
				var tl := int(q.get("tland", q.land))
				var st: String = "[color=#8fe08a]виконано — поверніться по нагороду[/color]" if q.state == "ready" else ("прогрес %d/%d" % [int(q.prog), int(q.need)])
				_rt(vb, "[b][color=#e8c77a]%s[/color][/b] · %s%s\n%s\n[color=#bfb39a]%s · нагорода %d золота, %d досвіду[/color]" % [q.title, ln, (" → " + Db.REGS[tl].name) if tl != int(q.land) else "", q.desc, st, int(q.reward.gold), int(q.reward.exp)])
				var tgt: String = str(q.get("target", ""))
				if q.state == "active" and tl == G.land and tgt != "":
					var bt := Button.new(); bt.text = "Іти до цілі"; bt.custom_minimum_size = Vector2(180, 36); vb.add_child(bt)
					bt.pressed.connect(func(): queue_free(); if not map.goto_key(tgt): map._hint("Ціль поки не видно на цій землі."))
				elif q.state == "ready" and int(q.land) == G.land:
					var bt2 := Button.new(); bt2.text = "Іти по нагороду"; bt2.custom_minimum_size = Vector2(180, 36); vb.add_child(bt2)
					var gv := Vector2i(int(q.giver[0]), int(q.giver[1]))
					bt2.pressed.connect(func(): queue_free(); map.go_to(gv))
			_rt(vb, "[color=#9c917c]Перемог: %d · знищено ворогів: %d · суперників розбито: %d · фортець: %d · подія: %s[/color]" % [int(G.stats.get("wins", 0)), int(G.stats.get("kills", 0)), int(G.stats.get("rivals", 0)), G.forts.size(), G.EVENTS[G.event.id][0] if G.event_on(str(G.event.get("id", ""))) else "немає"], 14)
		"b":
			var ks := G.seen.keys(); ks.sort_custom(func(a, b): return int(Db.U[a].hp) < int(Db.U[b].hp))
			_rt(vb, "[color=#bfb39a]Зустрінуто істот: %d з %d[/color]" % [ks.size(), Db.U.size()])
			for t in ks:
				if not Db.U.has(t): continue
				var u: Dictionary = Db.U[t]
				var ab := []
				for a in u.ab:
					if Db.ABL.has(a): ab.append(Db.ABL[a][0])
				_rt(vb, "[b][color=#e8c77a]%s[/color][/b]  здоров'я %d · атака %d · захист %d · шкода %d–%d · швидкість %d%s\n[color=#bfb39a]%s[/color]%s" % [u.n, int(u.hp), int(u.a), int(u.d), int(u.dmg[0]), int(u.dmg[1]), int(u.sp), (" · постріли %d" % int(u.shots)) if int(u.shots) > 0 else "", ", ".join(ab), ("\n[i]%s[/i]" % u.lore) if u.has("lore") else ""], 14)
				var vbtn := Button.new(); vbtn.text = "Подивитися в 3D"; vbtn.custom_minimum_size = Vector2(180, 34); vb.add_child(vbtn)
				var tt: String = t
				vbtn.pressed.connect(func(): var d2 = get_script().new(); get_parent().add_child(d2); d2.build_viewer(map, tt))
		"d":
			_rt(vb, "[b]Реліквії:[/b] " + ", ".join(G.RELICS.keys().map(func(r): return ("[color=#ffd86a]%s ✓[/color]" % G.RELICS[r].n) if G.relics.has(r) else "%s %d/3" % [G.RELICS[r].n, int(G.relics.get("frag:" + r, 0))])))
			_rt(vb, "[b]Втома армії:[/b] %s (%d%%)" % [G.fatigue_name(), roundi(G.fatigue)])
		"w":
			_rt(vb, "[color=#bfb39a]Літопис ваших звитяг — записується сам.[/color]")
			if G.diary.is_empty(): _rt(vb, "[color=#9c917c]Поки що порожньо.[/color]")
			var dl: Array = G.diary.duplicate(); dl.reverse()
			for e in dl.slice(0, 80):
				_rt(vb, "[color=#9c917c]%s · %s[/color]  %s" % [G.clock_str(float(e[0])), G.land_name(int(e[1])), str(e[2])], 14)
		"c":
			var full := G.card_sets()
			_rt(vb, "[color=#bfb39a]Перемагайте нові види ворогів, щоб збирати карти. Кожна карта: +3 лідерства; повний набір раси: ще +40.[/color]\nЗібрано: [b]%d[/b] · повних наборів: [b]%d[/b] (+%d лідерства)" % [G.cards.size(), full.size(), 3 * G.cards.size() + 40 * full.size()])
			var races := {}
			for t in Db.U:
				var r := str(Db.U[t].race)
				if r == "hero" or Db.has_ab(t, "struct") or Db.player_only(t): continue
				if not races.has(r): races[r] = []
				races[r].append(t)
			for r in races:
				var lst: Array = races[r]
				var have := lst.filter(func(t): return G.cards.has(t)).size()
				var nm: String = str(Db.RACE[r]) if Db.RACE.has(r) else "Інші"
				var names := lst.map(func(t): return ("[color=#8fe08a]%s[/color]" % Db.U[t].n) if G.cards.has(t) else "[color=#5a5040]?[/color]")
				_rt(vb, "[b]%s%s[/b] %d/%d: %s" % [nm, " ★" if r in full else "", have, lst.size(), ", ".join(names)], 14)
		"e":
			_rt(vb, "[b][color=#e8c77a]Заклинання[/color][/b] [color=#9c917c](✓ — у книзі героя; решту продають маги у вежах або дають навички)[/color]")
			for sp in Db.SPELLS:
				if str(sp.id).begins_with("s_"): continue
				var known: bool = G.book.has(str(sp.id))
				_rt(vb, "%s [b]%s[/b] — мана %d · %s" % ["[color=#8fe08a]✓[/color]" if known else "·", sp.n, int(sp.cost), sp.ds if str(sp.ds) != "" else ("шкода %d" % int(sp.v) if sp.tg == "foe" else "лікування %d" % int(sp.v))], 14)
			_rt(vb, "\n[b][color=#e8c77a]Здібності загонів[/color][/b]")
			for k in Db.ABL:
				if k in ["captain", "nomorale", "struct"]: continue
				var ab: Array = Db.ABL[k]
				_rt(vb, "[b]%s[/b] — %s" % [ab[0], ab[1] if ab.size() > 1 else ""], 14)
			_rt(vb, "\n[b][color=#e8c77a]Будівлі замку[/color][/b]")
			for id in G.BUILD:
				_rt(vb, "[b]%s[/b] (рівень %d з %d) — %s" % [G.BUILD[id].n, G.bl(id), G.BUILD_MAX, G.BUILD[id].ds], 14)
			_rt(vb, "\n[b][color=#e8c77a]Ремесло[/color][/b] [color=#9c917c](у кузні поселення)[/color]")
			for r in G.RECIPES:
				var need := []
				for k2 in r.need: need.append("%s %d" % [G.RES_N[k2], int(r.need[k2])])
				_rt(vb, "[b]%s[/b] (%s) — %s" % [r.n, ", ".join(need), r.ds], 14)
			var own := {}
			for id in G.bag: own[id] = true
			for sl in G.eq: if str(G.eq[sl]) != "": own[G.eq[sl]] = true
			for id in G.found: own[id] = true
			_rt(vb, "\n[b][color=#e8c77a]Знайдені речі[/color][/b] — %d" % own.size())
			var names := []
			for id in own: if Db.ITEMS.items.has(id): names.append("[color=%s]%s[/color]" % [Db.ITEMS.rar[int(G.item(id).tier)].get("c", "#e8dcc0"), G.item(id).n])
			_rt(vb, ", ".join(names) if names.size() > 0 else "[color=#9c917c]Ще нічого не знайдено.[/color]", 14)
		"l":
			_rt(vb, "[color=#bfb39a]Старі сувої трапляються у скринях. Знайдено: %d з %d.[/color]" % [G.lore.size(), G.LORE.size()])
			for i in G.LORE.size():
				if G.lore.has(str(i)): _rt(vb, "[b][color=#e8c77a]%s[/color][/b]\n[i]%s[/i]" % [G.LORE[i][0], G.LORE[i][1]], 15)
				else: _rt(vb, "[color=#5a5040]??? — ще не знайдено[/color]", 14)
			if G.titles.size() > 0: _rt(vb, "\n[b]Турнірні титули:[/b] " + ", ".join(G.titles))
			if G.prestige != "": _rt(vb, "[b]Звання:[/b] " + G.PRESTIGE[G.prestige].n)
		"s":
			var st: Dictionary = G.stats
			var fav := ""; var fv := 0
			for t in st.get("dmg", {}):
				if int(st.dmg[t]) > fv and Db.U.has(t): fv = int(st.dmg[t]); fav = Db.U[t].n
			_rt(vb, "Час у грі: [b]%s[/b]\nПеремог: [b]%d[/b]\nЗнищено ворогів: [b]%d[/b]\nЗароблено в боях: [b]%d[/b] золота\nКроків по карті: [b]%d[/b]\nСуперників розбито: [b]%d[/b] · фортець: [b]%d[/b]\nВідвідано земель: [b]%d/36[/b] · медалей: [b]%d[/b]\nНайкращий загін: [b]%s[/b]%s\nАрена: [b]%d[/b] рівень · кампанія: [b]%d[/b]" % [
				G.clock_str(G.play_t), int(st.get("wins", 0)), int(st.get("kills", 0)), int(st.get("gold_total", 0)), int(st.get("steps", 0)), int(st.get("rivals", 0)), G.forts.size(), G.visited.size(), G.medal_points(),
				fav if fav != "" else "—", (" (%d шкоди)" % fv) if fv > 0 else "", G.arena, G.camp], 16)
			var dm: Dictionary = st.get("dmg", {})
			var ks := dm.keys().filter(func(k): return Db.U.has(k)); ks.sort_custom(func(a, b): return int(dm[a]) > int(dm[b]))
			for k in ks.slice(0, 8):
				var w := int(500.0 * int(dm[k]) / maxf(1.0, float(fv)))
				_rt(vb, "%s [color=#e8c77a]%s[/color] %d" % [Db.U[k].n, "█".repeat(maxi(1, w / 25)), int(dm[k])], 14)
		"m":
			pass
			var pts := G.medal_points()
			var gold_n := 0; var silv := 0; var bron := 0
			for a in G.ACH:
				var t := G.ach_tier(a[0])
				if t >= 1: bron += 1
				if t >= 2: silv += 1
				if t >= 3: gold_n += 1
			var hbt := {}
			for a in G.ACH: if G.ach_tier(a[0]) > 0: hbt[a[6]] = float(hbt.get(a[6], 0.0)) + float(a[7]) * G.ach_tier(a[0])
			var hbl := []
			for k in hbt: hbl.append(G.hb_text(k, hbt[k]))
			_rt(vb, "[color=#bfb39a]Кожен рівень медалі — [b]+0,5%% золота і +%d лідерства[/b] (бронза 100, срібло 200, золото 300) та бонус героєві. Золота медаль відкриває титул.[/color]\n[color=#c08850]● бронза %d[/color]   [color=#c8d0d8]● срібло %d[/color]   [color=#ffd24a]● золото %d[/color]   з %d · разом: +%s%% золота, +%d лідерства%s" % [G.MEDAL_LEAD, bron, silv, gold_n, G.ACH.size(), str(snappedf(0.5 * pts, 0.1)).replace(".", ","), G.MEDAL_LEAD * pts,
				("\n[color=#9fe08a]Герой: %s[/color]" % ", ".join(hbl)) if hbl.size() > 0 else ""])
			# титули
			var opn: Array = G.titles_open()
			var th := Label.new(); th.text = "Титул героя: " + (G.title_on if G.title_on != "" else "без титулу"); th.add_theme_color_override("font_color", GOLD); th.add_theme_font_size_override("font_size", 19); vb.add_child(th)
			if opn.is_empty():
				_rt(vb, "[color=#9c917c]Титулів ще немає: здобудьте золоту медаль або виграйте турнір.[/color]", 14)
			else:
				var fl := HFlowContainer.new(); fl.add_theme_constant_override("h_separation", 6); fl.add_theme_constant_override("v_separation", 6); vb.add_child(fl)
				for tt in [""] + opn:
					var tname: String = tt
					var tb := Button.new(); tb.text = tname if tname != "" else "Без титулу"; tb.toggle_mode = true; tb.button_pressed = G.title_on == tname
					tb.custom_minimum_size = Vector2(0, 40); fl.add_child(tb)
					tb.pressed.connect(func(): G.title_on = tname; G.save(); map._hint(("Тепер ви — %s!" % tname) if tname != "" else "Титул знято."); if map.has_method("refresh"): map.refresh(); _rebuild(func(): build_journal(map, "m")))
			# медалі
			for a in G.ACH:
				var t := G.ach_tier(a[0]); var th3: Array = a[3]; var v := G.ach_value(a[0])
				var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); vb.add_child(row)
				var col := Color(G.TIER_C[t])
				var ic := TextureRect.new(); ic.texture = Db.skill_icon(str(a[4]), col.darkened(0.35) if t > 0 else Color("#2a241c"), col.lightened(0.55) if t > 0 else Color("#6a604c"))
				ic.custom_minimum_size = Vector2(52, 52); ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(ic)
				var col2 := VBoxContainer.new(); col2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; col2.add_theme_constant_override("separation", 2); row.add_child(col2)
				var stars := ""
				for i in 3: stars += "[color=%s]●[/color]" % (G.TIER_C[i + 1] if t > i else "#3a3428")
				var nxt := "[color=#ffd24a]усі рівні здобуто![/color]" if t >= 3 else "до «%s»: %d/%d" % [G.TIER_N[t + 1], mini(v, int(th3[t])), int(th3[t])]
				var r := _rt(col2, "%s [b][color=#%s]%s[/color][/b] — %s · %s\n[color=#9fe08a]За рівень: %s[/color]%s%s" % [stars, (col.lightened(0.2) if t > 0 else Color("#bfb39a")).to_html(false), a[1], a[2], nxt,
					G.hb_text(str(a[6]), float(a[7])), (" · зараз: " + G.hb_text(str(a[6]), float(a[7]) * t)) if t > 0 else "",
					("  [color=#9c917c]· титул за золото: «%s»[/color]" % a[5]) if t < 3 else ""], 15)
				r.custom_minimum_size = Vector2(520, 0)
				if t < 3:
					var pb := ProgressBar.new(); pb.show_percentage = false; pb.custom_minimum_size = Vector2(0, 8)
					var lo := 0 if t == 0 else int(th3[t - 1])
					pb.min_value = 0; pb.max_value = maxi(1, int(th3[t]) - lo); pb.value = clampi(v - lo, 0, int(pb.max_value))
					var fs := StyleBoxFlat.new(); fs.bg_color = Color(G.TIER_C[t + 1]); fs.set_corner_radius_all(4); pb.add_theme_stylebox_override("fill", fs)
					var bs := StyleBoxFlat.new(); bs.bg_color = Color("#2a241c"); bs.set_corner_radius_all(4); pb.add_theme_stylebox_override("background", bs)
					col2.add_child(pb)
	_btn("Закрити (B)", _close)
	_focus_first()

# ---------- прапор героя ----------
func build_banner(map) -> void:
	_title("Прапор героя")
	_text("[color=#bfb39a]Колір прапора видно на кругах під вашими загонами й на їхніх штандартах, а герб — над героєм у бою.[/color]", 15)
	var prev := HBoxContainer.new(); prev.alignment = BoxContainer.ALIGNMENT_CENTER; box.add_child(prev)
	var pic := TextureRect.new(); pic.texture = Db.skill_icon(str(G.banner.get("e", "knight-banner")), G.banner_col(), Color("#fff2d0")); pic.custom_minimum_size = Vector2(96, 96)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; prev.add_child(pic)
	var cl := Label.new(); cl.text = "Колір"; cl.add_theme_color_override("font_color", GOLD); box.add_child(cl)
	var cf := HFlowContainer.new(); cf.add_theme_constant_override("h_separation", 6); box.add_child(cf)
	for i in G.BANNER_C.size():
		var ci := i
		var b := Button.new(); b.text = G.BANNER_CN[i]; b.toggle_mode = true; b.button_pressed = int(G.banner.get("c", 0)) == i; b.custom_minimum_size = Vector2(0, 44)
		b.icon = Db.skill_icon("round-shield", Color(G.BANNER_C[i]), Color(G.BANNER_C[i]).lightened(0.4)); b.add_theme_constant_override("icon_max_width", 26)
		b.pressed.connect(func(): G.banner.c = ci; G.save(); _rebuild(func(): build_banner(map))); cf.add_child(b)
	var el := Label.new(); el.text = "Герб"; el.add_theme_color_override("font_color", GOLD); box.add_child(el)
	var ef := HFlowContainer.new(); ef.add_theme_constant_override("h_separation", 6); ef.add_theme_constant_override("v_separation", 6); box.add_child(ef)
	for e in G.BANNER_E:
		var ee: String = e
		var b2 := Button.new(); b2.toggle_mode = true; b2.button_pressed = str(G.banner.get("e", "")) == ee; b2.custom_minimum_size = Vector2(60, 60)
		b2.icon = Db.skill_icon(ee, G.banner_col(), Color("#fff2d0")); b2.expand_icon = true
		b2.pressed.connect(func(): G.banner.e = ee; G.save(); _rebuild(func(): build_banner(map))); ef.add_child(b2)
	_btn("Готово (B)", _close)
	_focus_first()

# ---------- родина ----------
func build_family(map) -> void:
	_title("Шлюб і родина")
	if G.wife == "":
		_text("Жерці можуть звінчати героя. Дружина дає постійний бонус, а з часом народжуються діти (кожні 30 хвилин гри, до чотирьох): кожна дитина — +25 лідерства і +3% золота.")
		var price := 3000 + 500 * G.lvl
		for w in G.WIVES:
			var b := _btn("%s — %s · %d золота" % [G.WIVES[w].n, G.WIVES[w].ds, price], func():
				if G.gold < price: map._hint("Не вистачає золота на весілля."); return
				G.gold -= price; G.wife = w; G.kid_t = G.play_t; G.save(); map.refresh(); Snd.jingle("victory")
				map._hint("Весілля! %s тепер ваша дружина." % G.WIVES[w].n); queue_free())
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 15); b.disabled = G.gold < price
	else:
		var left := maxf(0.0, G.KID_T - (G.play_t - G.kid_t))
		_text("[b]%s[/b] — ваша дружина: %s\nДітей: [b]%d/4[/b] (+%d лідерства, +%d%% золота).%s" % [G.WIVES[G.wife].n, G.WIVES[G.wife].ds, G.kids, 25 * G.kids, 3 * G.kids, ("\nНаступна дитина — приблизно через %d хв гри." % ceili(left / 60.0)) if G.kids < 4 else ""])
	_btn("Закрити (B)", _close)
	_focus_first()

# ---------- супутники ----------
func build_comps(map) -> void:
	_title("Супутники")
	var pt := Label.new(); pt.text = "Тварина-компаньйон (б'ється поруч і росте з перемогами)"; pt.add_theme_color_override("font_color", GOLD); box.add_child(pt)
	for k in G.PETS:
		var pd: Dictionary = G.PETS[k]
		var own: bool = not G.pet.is_empty() and G.pet.t == k
		var pb := _btn("%s — %s%s" % [G.pet_name() if own else pd.n, pd.ds, ("  (ваш, рівень %d: %d у бою%s)" % [int(G.pet.lvl), G.pet_count(), "" if int(G.pet.lvl) >= 10 else ", еволюція на 10-му"]) if own else ("  · у звіринці, взяти з собою" if G.pet_owned(k) else "  · %d золота" % int(pd.price))], func():
			if own: return
			var have_it: bool = G.pet_owned(k)   # у рогалику раніше куплений звір повертається безкоштовно
			if not have_it and G.gold < int(pd.price): map._hint("Не вистачає золота."); return
			if not have_it: G.gold -= int(pd.price)
			G.pet_take(k); Snd.sfx("roar"); map._hint("%s тепер з вами!" % pd.n)
			G.save(); map.refresh(); _rebuild(func(): build_comps(map)))
		pb.alignment = HORIZONTAL_ALIGNMENT_LEFT; pb.add_theme_font_size_override("font_size", 15)
		pb.icon = Db.skill_icon(pd.ic, Color("#4a3a28"), Color("#ffe9b0")); pb.add_theme_constant_override("icon_max_width", 30)
		if own: pb.modulate = Color("#c8ffc0")
	if not G.pet.is_empty():
		var sk: Array = G.pet_skills()
		_text("[color=#bfb39a]Уміння улюбленця: %s. Наступні — на рівнях 3, 5, 7 і 10.[/color]" % (", ".join(sk) if sk.size() > 0 else "ще немає"), 14)
	var hl := Label.new(); hl.text = "Скакун героя (швидше по карті, міцніший герой)"; hl.add_theme_color_override("font_color", GOLD); box.add_child(hl)
	var hprice := [3000, 6000, 12000]
	var hn := ["Вірний кінь", "Бойовий жеребець", "Крилатий скакун"]
	if G.horse < 3:
		var hb_ := _btn("%s → %s · %d золота" % [hn[G.horse - 1] if G.horse > 0 else "Без коня", hn[G.horse], hprice[G.horse]], func():
			if G.gold < hprice[G.horse]: map._hint("Не вистачає золота."); return
			G.gold -= hprice[G.horse]; G.horse += 1; Snd.sfx("buff"); map._hint("Ваш скакун тепер — %s!" % hn[G.horse - 1]); G.save(); map.refresh(); _rebuild(func(): build_comps(map)))
		hb_.alignment = HORIZONTAL_ALIGNMENT_LEFT; hb_.add_theme_font_size_override("font_size", 15)
	else: _text("[color=#8fe08a]У вас Крилатий скакун — найкращий у королівстві.[/color]", 15)
	var lh := Label.new(); lh.text = "Мандрівні герої"; lh.add_theme_color_override("font_color", GOLD); box.add_child(lh)
	_text("Мандрівні герої приєднуються за плату й дають постійний бонус. Одночасно — не більше %d." % G.MAX_COMPS)
	for c in G.COMPS:
		var d: Dictionary = G.COMPS[c]
		var have: bool = c in G.comps
		var b := _btn("%s — %s%s" % [d.n, d.ds, "  (у загоні — відпустити)" if have else "  · %d золота" % int(d.price)], func():
			if c in G.comps:
				G.comps.erase(c); map._hint("%s покидає загін." % d.n)
			else:
				if G.comps.size() >= G.MAX_COMPS: map._hint("Уже є %d супутники — спершу відпустіть когось." % G.MAX_COMPS); return
				if G.gold < int(d.price): map._hint("Не вистачає золота."); return
				G.gold -= int(d.price); G.comps.append(c); Snd.sfx("coin"); map._hint("%s приєднується до вас!" % d.n)
			G.save(); map.refresh(); _rebuild(func(): build_comps(map)))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 15)
		b.icon = Db.skill_icon(d.ic, Color("#5a4428"), Color("#ffe9b0")); b.add_theme_constant_override("icon_max_width", 30)
		if have:
			b.modulate = Color("#c8ffc0")
			var hb2 := HBoxContainer.new(); hb2.add_theme_constant_override("separation", 6); box.add_child(hb2)
			var cur_t: String = str(G.cmd.get(c, ""))
			var cbtn := _btn("Командир: %s" % (Db.U[cur_t].n if cur_t != "" and Db.U.has(cur_t) else "не призначено"), func():
				var types: Array = G.army.map(func(a): return a[0])
				var i := types.find(cur_t)
				G.cmd[c] = "" if types.is_empty() or i == types.size() - 1 else types[(i + 1) % types.size()]
				G.save(); _rebuild(func(): build_comps(map)), hb2)
			cbtn.tooltip_text = "Клацайте, щоб вибрати загін, яким командуватиме супутник (+2 атаки й захисту)."
			var qs: String = str(G.cquests.get(c, ""))
			if qs == "":
				_btn("Особистий квест", func(): map.start_cquest(c); _rebuild(func(): build_comps(map)), hb2)
			else:
				var ql := Label.new(); ql.text = "присягнув вам (бонус ×2)" if qs == "done" else "квест: земля «%s»" % Db.REGS[int(qs.split(":")[1])].name; hb2.add_child(ql)
	_btn("Закрити (B)", _close)
	_focus_first()

# ---------- кузня: 3 речі одного слоту й рідкості -> 1 рідкісніша ----------
var _rune_sel := ""
func build_forge(map) -> void:
	_title("Кузня рун" if G.mode == "rogue" else "Кузня")
	var fv := _scroll(mini(600, int(get_viewport().get_visible_rect().size.y) - 200))
	# ---- руни ----
	var rl := Label.new(); rl.text = "Руни: зачарування вдягнутих речей"; rl.add_theme_color_override("font_color", GOLD); rl.add_theme_font_size_override("font_size", 22); fv.add_child(rl)
	_rt(fv, "Коваль вкарбовує в річ одну руну. Нова руна замінює стару. Ресурси: руда [b]%d[/b] · трави [b]%d[/b] · шкури [b]%d[/b] · золото [b]%d[/b]." % [int(G.res.get("ore", 0)), int(G.res.get("herb", 0)), int(G.res.get("hide", 0)), G.gold], 15)
	var ef := HFlowContainer.new(); ef.add_theme_constant_override("h_separation", 6); ef.add_theme_constant_override("v_separation", 6); fv.add_child(ef)
	var eqs := []
	for pair in Db.ITEMS.slots: if G.eq.get(pair[0], "") != "": eqs.append(G.eq[pair[0]])
	if eqs.is_empty(): _rt(fv, "[color=#9c917c]Спершу вдягніть речі героєві — руну можна вкарбувати лише у вдягнуту річ.[/color]", 14)
	if _rune_sel != "" and not _rune_sel in eqs: _rune_sel = ""
	if _rune_sel == "" and eqs.size() > 0: _rune_sel = eqs[0]
	for id in eqs:
		var iid: String = id
		var b := Button.new(); b.toggle_mode = true; b.button_pressed = iid == _rune_sel; b.custom_minimum_size = Vector2(64, 64)
		b.icon = Db.item_icon(iid); b.expand_icon = true; b.tooltip_text = "%s\n%s" % [G.item(iid).n, G.ds_of(iid)]
		var ru0 := str(G.ench.get(iid, ""))
		if G.RUNES.has(ru0):
			var mk := Label.new(); mk.text = "✦"; mk.add_theme_color_override("font_color", Color(G.RUNES[ru0].c)); mk.add_theme_font_size_override("font_size", 18)
			mk.add_theme_color_override("font_outline_color", Color.BLACK); mk.add_theme_constant_override("outline_size", 4); mk.position = Vector2(44, -2); mk.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(mk)
		b.pressed.connect(func(): _rune_sel = iid; _rebuild(func(): build_forge(map)))
		ef.add_child(b)
	if _rune_sel != "":
		var cur := str(G.ench.get(_rune_sel, ""))
		_rt(fv, "[b]%s[/b] — %s%s" % [G.item(_rune_sel).n, G.ds_of(_rune_sel), "" if cur == "" else "\n[color=#9c917c]Нова руна замінить руну %s.[/color]" % G.RUNES[cur].n], 15)
		var rf := GridContainer.new(); rf.columns = 2; rf.add_theme_constant_override("h_separation", 6); rf.add_theme_constant_override("v_separation", 6); fv.add_child(rf)
		for ru in G.RUNES:
			var rid: String = ru
			var rd: Dictionary = G.RUNES[rid]
			var c: Dictionary = G.rune_cost(_rune_sel, rid)
			var cs := []
			for k in c: cs.append(("%d зол." % int(c[k])) if k == "gold" else "%s %d" % [G.RES_N[k], int(c[k])])
			var fxl := []
			for k in rd.fx:
				var v := float(rd.fx[k])
				fxl.append("вампіризм" if k == "drain" else (str(G.FXN.get(k, k + " %s")) % (str(roundi(v * 100)) if absf(v) < 1.0 else ("+" + str(int(v)) if k in ["atk", "def"] else str(int(v))))))
			var rb := Button.new(); rb.text = "Руна %s: %s\n%s" % [rd.n, ", ".join(fxl), ", ".join(cs)]
			rb.icon = Db.skill_icon(str(rd.ic), Color(rd.c).darkened(0.4), Color(rd.c).lightened(0.4)); rb.add_theme_constant_override("icon_max_width", 34)
			rb.add_theme_font_size_override("font_size", 14); rb.custom_minimum_size = Vector2(300, 58); rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; rb.alignment = HORIZONTAL_ALIGNMENT_LEFT; rb.clip_text = true
			rb.disabled = not G.can_rune(_rune_sel, rid) or cur == rid
			rb.pressed.connect(func():
				if not G.can_rune(_rune_sel, rid): map._hint("Не вистачає ресурсів чи золота."); return
				G.apply_rune(_rune_sel, rid); G.save(); Snd.sfx("metal"); Snd.rumble(0.3, 0.5, 0.15)
				map._hint("Руну %s вкарбовано в «%s»!" % [rd.n, G.item(_rune_sel).n]); map.refresh(); _rebuild(func(): build_forge(map)))
			rf.add_child(rb)
	var ml := Label.new(); ml.text = "Переплавка"; ml.add_theme_color_override("font_color", GOLD); ml.add_theme_font_size_override("font_size", 22); fv.add_child(ml)
	_rt(fv, "Коваль переплавляє [b]три[/b] речі одного слоту й однакової рідкості в одну річ рідкіснішої якості для того самого слоту.")
	var groups := {}
	for id in G.bag:
		var it: Dictionary = G.item(id)
		if int(it.tier) >= 4: continue
		var k := "%s|%d" % [it.slot, int(it.tier)]
		if not groups.has(k): groups[k] = []
		groups[k].append(id)
	var any := false
	for k in groups:
		if groups[k].size() < 3: continue
		any = true
		var parts: PackedStringArray = k.split("|"); var sl := parts[0]; var tr := int(parts[1])
		var ids: Array = groups[k]
		var b := _btn("%s ×%d (%s) → 1 %s" % [map._slot_n(sl), ids.size(), Db.ITEMS.rar[tr].n, Db.ITEMS.rar[mini(tr + 1, Db.ITEMS.rar.size() - 1)].n], func():
			var pool: Array = []
			for x in Db.ITEMS.items:
				if str(Db.ITEMS.items[x].slot) == sl and int(Db.ITEMS.items[x].tier) == tr + 1 and not Db.ITEMS.items[x].get("boss", false): pool.append(x)
			if pool.is_empty(): map._hint("Для цього слоту немає рідкіснішої речі."); return
			for i in 3: G.bag.erase(ids[i])
			var nid: String = pool[randi() % pool.size()]
			G.give_item(nid); G.save(); Snd.sfx("metal"); map.item_popup(nid, "Переплавка в кузні"); queue_free())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 15)
		b.get_parent().remove_child(b); fv.add_child(b)
	if not any: _rt(fv, "[color=#9c917c]Немає трьох речей одного слоту й однакової рідкості.[/color]")
	var lh := Label.new(); lh.text = "Ремесло"; lh.add_theme_color_override("font_color", GOLD); lh.add_theme_font_size_override("font_size", 22); fv.add_child(lh)
	_rt(fv, "Ваші ресурси: руда [b]%d[/b] · трави [b]%d[/b] · шкури [b]%d[/b]. Руду й трави збирають на карті, шкури дають переможені звірі." % [int(G.res.get("ore", 0)), int(G.res.get("herb", 0)), int(G.res.get("hide", 0))], 15)
	for r in G.RECIPES:
		var need := []
		for k in r.need: need.append("%s %d" % [G.RES_N[k], int(r.need[k])])
		var ok := G.can_craft(r)
		var cb := _btn("%s (%s) — %s" % [r.n, ", ".join(need), r.ds], func():
			if not G.can_craft(r): map._hint("Не вистачає ресурсів."); return
			for k in r.need: G.res[k] = int(G.res[k]) - int(r.need[k])
			var t := int(map.R.get("t", 0))
			var rg := RandomNumberGenerator.new(); rg.randomize()
			match r.id:
				"weapon", "armor", "relic":
					var want: Array = {"weapon": ["weapon"], "armor": ["armor", "helm", "shield"], "relic": ["amulet", "ring"]}[r.id]
					var tier: int = mini(t + (3 if r.id == "relic" else 2), Db.ITEMS.rar.size() - 1)
					var pool := []
					for x in Db.ITEMS.items:
						if str(Db.ITEMS.items[x].slot) in want and int(Db.ITEMS.items[x].tier) == mini(tier, 4) and not Db.ITEMS.items[x].get("boss", false): pool.append(x)
					var nid: String = pool[rg.randi() % pool.size()] if pool.size() > 0 else G.roll_item(tier, rg)
					G.give_item(nid); map.item_popup(nid, "Ремесло: " + r.n)
				"might": G.blessing = 1; map._hint("Зілля сили випито: наступний бій із +2 до атаки й захисту.")
				"mana": G.well_mana = 1; map._hint("Зілля мани випито: у наступному бою більше мани.")
				"rest": G.fatigue = 0.0; map._hint("Армія бадьора, втоми як не було.")
			Snd.sfx("metal"); G.save(); map.refresh(); _rebuild(func(): build_forge(map)))
		cb.alignment = HORIZONTAL_ALIGNMENT_LEFT; cb.add_theme_font_size_override("font_size", 14); cb.disabled = not ok
		cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.get_parent().remove_child(cb); fv.add_child(cb)
	_btn("Закрити (B)", _close)
	_focus_first()

# ---------- перепризначення клавіш ----------
var _wait_key := ""
var _key_btns := {}
func build_keys() -> void:
	_title("Клавіші")
	var vb := _scroll(420)
	for id in Snd.KEYS:
		var hb := HBoxContainer.new(); vb.add_child(hb)
		var l := Label.new(); l.text = Snd.KEYS[id][1]; l.custom_minimum_size = Vector2(320, 0); hb.add_child(l)
		var b := Button.new(); b.custom_minimum_size = Vector2(200, 38); b.text = OS.get_keycode_string(Snd.key(id)); hb.add_child(b)
		_key_btns[id] = b
		b.pressed.connect(func(): _wait_key = id; b.text = "натисніть клавішу…")
	var hb2 := HBoxContainer.new(); box.add_child(hb2)
	_btn("Скинути", func(): Snd.cfg.keys = {}; Snd.save_cfg(); _rebuild(build_keys), hb2)
	_btn("Готово", func(): Snd.save_cfg(); _close(), hb2)

func _input(e: InputEvent) -> void:
	_pt_input(e)
	if _wait_key != "" and e is InputEventKey and e.pressed:
		get_viewport().set_input_as_handled()
		if e.keycode != KEY_ESCAPE:
			var k: Dictionary = Snd.cfg.get("keys", {})
			k[_wait_key] = int(e.keycode); Snd.cfg.keys = k
		_key_btns[_wait_key].text = OS.get_keycode_string(Snd.key(_wait_key))
		_wait_key = ""

# ---------- хмарне збереження (GitHub Gist) ----------
func build_cloud() -> void:
	_title("Хмарне збереження")
	_text("Одне спільне сховище для всіх пристроїв: Steam Deck, ПК і браузер. Введіть той самий токен на кожному пристрої — гра сама знайде збереження.\nПотрібен токен GitHub лише з правом [b]gist[/b] (github.com → Settings → Developer settings → Personal access tokens). Токен зберігається тільки на цьому пристрої.", 15)
	var th := HBoxContainer.new(); th.add_theme_constant_override("separation", 8); box.add_child(th)
	var le := LineEdit.new(); le.placeholder_text = "токен GitHub (gist)"; le.secret = true; le.text = str(Snd.cfg.get("gh_token", "")); le.custom_minimum_size = Vector2(460, 40); le.size_flags_horizontal = Control.SIZE_EXPAND_FILL; th.add_child(le)
	_btn("Вставити з буфера", func(): le.text = DisplayServer.clipboard_get().strip_edges(); Snd.cfg.gh_token = le.text; Snd.save_cfg(), th)
	var keep := func(): Snd.cfg.gh_token = le.text.strip_edges(); Snd.save_cfg()
	var st := _text("[color=#9c917c]Цей пристрій: %s[/color]" % Cloud.dev_name(), 14)
	var lst := VBoxContainer.new(); lst.add_theme_constant_override("separation", 6); box.add_child(lst)
	var refresh_list := func():
		keep.call()
		for c in lst.get_children(): c.queue_free()
		if not Cloud.has_token(): st.text = "[color=#9c917c]Вкажіть токен, щоб побачити збереження в хмарі.[/color]"; return
		st.text = "Перевіряю хмару…"
		var r = await Cloud.list(self)
		if typeof(r) == TYPE_STRING: st.text = "[color=#e0a070]%s[/color]" % r; return
		st.text = "[color=#9c917c]У хмарі (цей пристрій: %s):[/color]" % Cloud.dev_name()
		for m in r:
			var si := int(m.slot)
			var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); lst.add_child(row)
			var l := Label.new(); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(l)
			var lt := Cloud.local_t(clampi(si, 0, 2))
			var newer := int(m.get("t", 0)) > lt + 30
			l.text = "Слот %s · рівень %d · %s · %s%s" % ["?" if si < 0 else str(si + 1), int(m.get("lvl", 1)), str(m.get("dev", "")), Cloud.when(int(m.get("t", 0))), "  ★ новіше, ніж тут" if newer and lt > 0 else ""]
			var b := Button.new(); b.text = "Продовжити цю гру"; b.custom_minimum_size = Vector2(0, 42); row.add_child(b)
			b.pressed.connect(func():
				st.text = "Завантажую…"
				var e: String = await Cloud.download(self, si)
				if e != "": st.text = "[color=#e0a070]%s[/color]" % e; return
				var mn = get_parent()
				if mn and mn.has_method("cloud_continue"): mn.cloud_continue(clampi(si, 0, 2))
				else: st.text = "Завантажено в слот %d. Відкрийте його через «Завантажити»." % (clampi(si, 0, 2) + 1))
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 8); box.add_child(hb)
	_btn("Вивантажити поточну гру", func():
		keep.call()
		if G.started and get_parent() and get_parent().get("map") != null: G.save()
		st.text = "Вивантаження…"; st.text = await Cloud.upload(self); refresh_list.call(), hb)
	_btn("Оновити список", func(): refresh_list.call(), hb)
	var ca := CheckBox.new(); ca.text = "Автоматично вивантажувати: кожні 3 хвилини гри і коли гра згортається"; ca.button_pressed = bool(Snd.cfg.get("cloud_auto", false)); box.add_child(ca)
	ca.toggled.connect(func(v): Snd.cfg.cloud_auto = v; Snd.save_cfg())
	var cs := CheckBox.new(); cs.text = "Під час запуску пропонувати новішу гру з хмари"; cs.button_pressed = bool(Snd.cfg.get("cloud_check", true)); box.add_child(cs)
	cs.toggled.connect(func(v): Snd.cfg.cloud_check = v; Snd.save_cfg())
	_btn("Закрити", func(): keep.call(); _close())
	refresh_list.call()

# ---------- будівництво власного замку ----------
func build_build(map) -> void:
	_title("Будівництво замку")
	_text("Будівлі вашого замку діють на всіх землях. Кожна має 3 рівні. Золото: [b]%d[/b]" % G.gold)
	for id in G.BUILD:
		var d: Dictionary = G.BUILD[id]
		var lv := G.bl(id)
		var mx := lv >= G.BUILD_MAX
		var cost := G.build_cost(id)
		var b := _btn("%s  %s  — %s%s" % [d.n, "★".repeat(lv) + "☆".repeat(G.BUILD_MAX - lv), d.ds, "" if mx else "  · %d золота" % cost], func():
			if G.gold < cost: map._hint("Не вистачає золота."); return
			G.gold -= cost; G.build[id] = lv + 1
			if id == "treasury" and lv == 0: G.build_t = G.play_t
			Snd.sfx("metal"); G.save(); map.refresh(); map._hint("Збудовано: %s, рівень %d." % [d.n, lv + 1])
			if map.castle_open(): map._fill_castle()
			_rebuild(func(): build_build(map)))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 14); b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(620, 60)
		b.icon = Db.skill_icon(d.ic, Color("#5a4428"), Color("#ffe9b0")); b.add_theme_constant_override("icon_max_width", 34)
		b.disabled = mx or G.gold < cost
	_btn("Закрити (B)", _close)
	_focus_first()

# ---------- торгівля ----------
func build_trade(map) -> void:
	_title("Торгівля")
	_text("Ціни на товари різні в кожній землі. Купуйте там, де дешево, і продавайте там, де дорого. Золото: [b]%d[/b]" % G.gold)
	var vb := _scroll(380)
	for g in map.GOODS:
		var pr: int = map.good_price(g, G.land); var base: int = int(map.GOODS[g][1])
		var have := int(G.cargo.get(g, 0))
		var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 8); vb.add_child(hb)
		var l := RichTextLabel.new(); l.bbcode_enabled = true; l.fit_content = true; l.custom_minimum_size = Vector2(300, 0)
		var tag := "[color=#8fe08a]дешево[/color]" if pr < base * 0.85 else ("[color=#ff8a7a]дорого[/color]" if pr > base * 1.15 else "звичайна ціна")
		l.text = "[b]%s[/b] — %d зол. (%s)\nу возі: %d" % [map.GOODS[g][0], pr, tag, have]; hb.add_child(l)
		for opt in [["Купити 10", 10], ["Продати все", -1]]:
			var b := Button.new(); b.text = opt[0]; b.custom_minimum_size = Vector2(130, 42); hb.add_child(b)
			var n: int = opt[1]
			if n > 0: b.disabled = G.gold < pr * n
			else: b.disabled = have == 0
			b.pressed.connect(func():
				if n > 0: G.gold -= pr * n; G.cargo[g] = have + n; Snd.sfx("coin")
				else: G.gold += pr * have; G.cargo.erase(g); Snd.sfx("coin"); map._hint("Продано за %d золота." % (pr * have))
				G.save(); map.refresh(); _rebuild(func(): build_trade(map)))
	_btn("Закрити (B)", _close)
	_focus_first()

# ---------- 3D-перегляд істоти ----------
var _spin: Node3D
func build_viewer(map, t: String) -> void:
	var u: Dictionary = Db.U[t]
	_title(u.n)
	var svc := SubViewportContainer.new(); svc.custom_minimum_size = Vector2(620, 340); svc.stretch = true; box.add_child(svc)
	var sv := SubViewport.new(); sv.own_world_3d = true; sv.transparent_bg = false; svc.add_child(sv)
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color("#1a1610")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.45, 0.42, 0.38); env.environment = e; sv.add_child(env)
	var lt := DirectionalLight3D.new(); lt.rotation_degrees = Vector3(-45, 30, 0); sv.add_child(lt)
	var cam := Camera3D.new(); cam.position = Vector3(0, 1.6, 4.2); cam.rotation_degrees = Vector3(-14, 0, 0); sv.add_child(cam); cam.current = true
	_spin = Node3D.new(); sv.add_child(_spin)
	var m: Node3D = map.bview._make_model(map.bview._model(t)); _spin.add_child(m)
	_spin.scale = Vector3.ONE * (1.6 if map.bview._model(t).get("beast", false) else 2.2)
	var ab := []
	for a in u.ab: if Db.ABL.has(a): ab.append("[b]%s[/b] — %s" % [Db.ABL[a][0], Db.ABL[a][1]])
	_text("здоров'я %d · атака %d · захист %d · шкода %d–%d · швидкість %d%s\n%s\n[i]%s[/i]" % [int(u.hp), int(u.a), int(u.d), int(u.dmg[0]), int(u.dmg[1]), int(u.sp), (" · постріли %d" % int(u.shots)) if int(u.shots) > 0 else "", "\n".join(ab), u.get("lore", "")], 15)
	_btn("Закрити (B)", _close)

func _process(delta: float) -> void:
	if _spin and is_instance_valid(_spin): _spin.rotation.y += delta * 0.8


# ---------- обоз ----------
func build_wagon(map) -> void:
	_title("Обоз")
	_text("В обозі їдуть запасні загони — до 3. Їх можна будь-коли поміняти з армією. Обережно: на обоз іноді нападають розбійники.")
	var l1 := Label.new(); l1.text = "Армія (%d/%d)" % [G.army.size(), G.max_stacks()]; l1.add_theme_color_override("font_color", GOLD); box.add_child(l1)
	for a in G.army:
		var b := _btn("%s ×%d  → в обоз" % [Db.U[a[0]].n, int(a[1])], func():
			if G.wagon.size() >= 3: map._hint("Обоз повний."); return
			if G.army.size() <= 1: map._hint("В армії має лишитися хоча б один загін."); return
			G.army.erase(a); G.wagon.append(a); G.save(); map.refresh(); _rebuild(func(): build_wagon(map)))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var l2 := Label.new(); l2.text = "Обоз (%d/3)" % G.wagon.size(); l2.add_theme_color_override("font_color", GOLD); box.add_child(l2)
	for a in G.wagon:
		var b2 := _btn("%s ×%d  → в армію" % [Db.U[a[0]].n, int(a[1])], func():
			var merged := false
			for x in G.army: if x[0] == a[0]: x[1] = int(x[1]) + int(a[1]); merged = true
			if not merged:
				if G.army.size() >= G.max_stacks(): map._hint("В армії немає вільного місця."); return
				G.army.append(a)
			G.wagon.erase(a); G.save(); map.refresh(); _rebuild(func(): build_wagon(map)))
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_btn("Закрити (B)", _close)
	_focus_first()

# ---------- склади армії ----------
func build_presets(map) -> void:
	_title("Склади армії")
	_text("Збережіть поточний склад і відновлюйте його одним кліком: замок докупить загони цього замку до збереженої кількості.")
	for i in 3:
		var k := str(i)
		var p: Array = G.presets.get(k, [])
		var desc := ", ".join(p.map(func(a): return "%s ×%d" % [Db.U[a[0]].n, int(a[1])])) if p.size() > 0 else "порожньо"
		var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 8); box.add_child(hb)
		var l := Label.new(); l.text = "Склад %d: %s" % [i + 1, desc]; l.custom_minimum_size = Vector2(360, 0); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; hb.add_child(l)
		_btn("Зберегти", func(): G.presets[k] = G.army.duplicate(true); G.save(); _rebuild(func(): build_presets(map)), hb)
		var rb := _btn("Відновити", func():
			for a in p:
				var have: int = map.have_of(a[0])
				if have < int(a[1]) and a[0] in map.R.get("shop", []): map.hire(a[0], int(a[1]) - have)
			map._fill_castle(); map.refresh(); _rebuild(func(): build_presets(map)), hb)
		rb.disabled = p.is_empty()
	_btn("Закрити (B)", _close)
