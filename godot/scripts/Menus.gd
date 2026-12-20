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

func _text(t: String, sz := 16) -> RichTextLabel:
	var r := RichTextLabel.new(); r.bbcode_enabled = true; r.fit_content = true; r.text = t; r.add_theme_font_size_override("normal_font_size", sz)
	box.add_child(r); return r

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
var _diff := 1
var _cls_btns := {}
var _diff_btns: Array = []
var _ds: RichTextLabel
func build_new_game() -> void:
	_title("Нова гра")
	var l1 := Label.new(); l1.text = "Клас героя"; l1.add_theme_color_override("font_color", GOLD); box.add_child(l1)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 8); box.add_child(hb)
	for k in G.CLASSES:
		var b := _btn(G.CLASSES[k].n, func(): _cls = k; _upd_ng(), hb); b.toggle_mode = true; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.icon = Db.skill_icon({"warrior": "broadsword", "mage": "wizard-staff", "commander": "rally-the-troops"}[k], Color({"warrior": "#a03030", "mage": "#3050a8", "commander": "#3a8a4a"}[k]), Color.WHITE)
		b.add_theme_constant_override("icon_max_width", 28)
		_cls_btns[k] = b
	var l2 := Label.new(); l2.text = "Складність"; l2.add_theme_color_override("font_color", GOLD); box.add_child(l2)
	var hb2 := HBoxContainer.new(); hb2.add_theme_constant_override("separation", 8); box.add_child(hb2)
	for i in 3:
		var b := _btn(G.DIFF_N[i], func(): _diff = i; _upd_ng(), hb2); b.toggle_mode = true; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_diff_btns.append(b)
	_ds = _text("")
	_ds.custom_minimum_size = Vector2(600, 96)
	var hb3 := HBoxContainer.new(); hb3.add_theme_constant_override("separation", 8); box.add_child(hb3)
	var go := _btn("Почати пригоду", func(): chosen.emit({"cls": _cls, "diff": _diff}); queue_free(), hb3); go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bk := _btn("Назад", _close, hb3); bk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upd_ng()
	go.call_deferred("grab_focus")

func _upd_ng() -> void:
	for k in _cls_btns: _cls_btns[k].button_pressed = k == _cls
	for i in 3: _diff_btns[i].button_pressed = i == _diff
	var dd: String = ["Вороги слабші на 30%. Для знайомства з грою.", "Збалансована гра.", "Вороги сильніші на 35%. Для досвідчених полководців."][_diff]
	_ds.text = "[b][color=#e8c77a]%s.[/color][/b] %s\n[b][color=#e8c77a]%s.[/color][/b] %s\n[color=#9c917c]Сила ворогів також зростає, коли рівень героя випереджає землю.[/color]" % [G.CLASSES[_cls].n, G.CLASSES[_cls].ds, G.DIFF_N[_diff], dd]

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
func build_settings() -> void:
	_title("Налаштування")
	_slider("Гучність музики", "music", 0.0, 1.0, 0.05)
	_slider("Гучність звуків", "sfx", 0.0, 1.0, 0.05)
	_slider("Швидкість анімацій бою", "speed", 0.5, 3.0, 0.25)
	_check("Повний екран", "fullscreen")
	_check("Тіні (вимкніть на Steam Deck для плавності)", "shadows")
	_check("Економія батареї: 30 кадрів/с (Steam Deck)", "eco")
	_check("Мінікарта", "minimap")
	_check("Погода й ефекти на карті", "weather")
	_check("Підказки для новачка", "tips")
	_text("[color=#9c917c]Керування: ЛКМ — іти/атакувати, Q/E — камера, коліщатко — наближення, U — армія, K — навички, M — карта, I — герой, R — вміння загону в бою, F5 — швидке збереження.[/color]", 14)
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
