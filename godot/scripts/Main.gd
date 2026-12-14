extends Control
## Головний екран першого етапу: підготовка тестового бою і сам бій.

var setup_box: VBoxContainer
var land_opt: OptionButton
var grp_opt: OptionButton
var army_opt: OptionButton
var lvl_spin: SpinBox
var preview: RichTextLabel
var battle: Control
var races: Array = []

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = make_theme()
	_build_setup()
	battle = preload("res://scripts/Battle.gd").new()
	battle.visible = false
	battle.finished.connect(_on_finished)
	add_child(battle)

static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 18
	var ink := Color("#2b2a22")
	th.set_color("font_color", "Label", ink)
	th.set_color("default_color", "RichTextLabel", ink)
	var mk := func(c: Color) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new(); sb.bg_color = c; sb.set_corner_radius_all(10)
		sb.content_margin_left = 12; sb.content_margin_right = 12; sb.content_margin_top = 6; sb.content_margin_bottom = 6
		return sb
	for ty in ["Button", "OptionButton"]:
		th.set_stylebox("normal", ty, mk.call(Color("#5b4a32")))
		th.set_stylebox("hover", ty, mk.call(Color("#715c3e")))
		th.set_stylebox("pressed", ty, mk.call(Color("#2f5fd0")))
		th.set_stylebox("hover_pressed", ty, mk.call(Color("#3d6ee0")))
		th.set_stylebox("disabled", ty, mk.call(Color("#b3ad9f")))
		var f: StyleBoxFlat = mk.call(Color("#715c3e")); f.border_color = Color("#ffd54a"); f.set_border_width_all(3)
		th.set_stylebox("focus", ty, f)
		th.set_color("font_color", ty, Color.WHITE)
		th.set_color("font_disabled_color", ty, Color("#f4f1e8"))
		th.set_color("font_pressed_color", ty, Color.WHITE)
		th.set_color("font_hover_color", ty, Color.WHITE)
	th.set_stylebox("normal", "LineEdit", mk.call(Color("#5b4a32")))
	th.set_color("font_color", "LineEdit", Color.WHITE)
	var pn: StyleBoxFlat = mk.call(Color("#fffdf3")); pn.border_color = Color("#e8b23a"); pn.set_border_width_all(3)
	pn.content_margin_left = 20; pn.content_margin_right = 20; pn.content_margin_top = 16; pn.content_margin_bottom = 16
	pn.shadow_size = 12; pn.shadow_color = Color(0, 0, 0, 0.3)
	th.set_stylebox("panel", "PanelContainer", pn)
	return th

func _build_setup() -> void:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	setup_box = VBoxContainer.new()
	setup_box.custom_minimum_size = Vector2(760, 0)
	setup_box.add_theme_constant_override("separation", 10)
	cc.add_child(setup_box)
	var t := Label.new(); t.text = "Звитяга · Godot"
	t.add_theme_font_size_override("font_size", 40)
	t.add_theme_color_override("font_color", Color("#5b3a12"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	setup_box.add_child(t)
	var st := Label.new(); st.text = "Етап 1: тестовий бій. Виберіть суперника й армію."
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	setup_box.add_child(st)

	land_opt = _row("Земля", OptionButton.new())
	for R in Db.REGS:
		land_opt.add_item("%d. %s (%s)" % [int(R.i) + 1, R.name, R.castle])
	land_opt.item_selected.connect(func(_i): _fill_groups())
	grp_opt = _row("Ворожий загін", OptionButton.new())
	grp_opt.item_selected.connect(func(_i): _update_preview())
	army_opt = _row("Ваша армія", OptionButton.new())
	army_opt.add_item("Стартова армія")
	army_opt.add_item("Посилена стартова (×3)")
	for r in Db.RACE.keys():
		if r == "hero":
			continue
		races.append(r)
		army_opt.add_item("Армія раси: %s" % Db.race_name(r))
	army_opt.item_selected.connect(func(_i): _update_preview())
	lvl_spin = _row("Рівень героя", SpinBox.new())
	lvl_spin.min_value = 1; lvl_spin.max_value = 40; lvl_spin.value = 1
	lvl_spin.value_changed.connect(func(_v): _update_preview())

	preview = RichTextLabel.new(); preview.bbcode_enabled = true; preview.fit_content = true
	preview.custom_minimum_size = Vector2(760, 120)
	setup_box.add_child(preview)
	var go := Button.new(); go.text = "До бою!  (Enter / A / Start)"
	go.custom_minimum_size = Vector2(0, 60)
	go.add_theme_font_size_override("font_size", 24)
	go.pressed.connect(_start)
	setup_box.add_child(go)
	var help := Label.new()
	help.text = "Миша: ліва кнопка — хід, атака, вибір; права — скасувати заклинання; наведення показує характеристики. Клавіатура: стрілки — курсор, Enter/пробіл — дія, D — захист, W — чекати, A — автобій, 1–8 — заклинання, Esc — скасувати, F11 або Alt+Enter — повний екран. Геймпад: хрестовина — курсор, A — дія, B — скасувати, X — захист, Y — чекати, LB/RB — заклинання, LT/RT — автобій. F11 — повний екран."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 15)
	setup_box.add_child(help)
	_fill_groups()
	go.grab_focus()
	if "--autotest" in OS.get_cmdline_user_args():
		_autotest.call_deferred()
	if "--shot" in OS.get_cmdline_user_args():
		_shot.call_deferred()

func _shot() -> void:
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_setup.png")
	land_opt.select(3); _fill_groups(); grp_opt.select(2); army_opt.select(1)
	_start()
	await get_tree().create_timer(3.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_battle.png")
	battle.click_hex(Vector2i(3, 3))
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_battle2.png")
	get_tree().quit()

var _tests := 0
func _autotest() -> void:
	land_opt.select(_tests % Db.REGS.size()); _fill_groups()
	grp_opt.select(_tests % grp_opt.item_count)
	army_opt.select(_tests % army_opt.item_count)
	lvl_spin.value = 1 + _tests * 3
	_start()
	battle._set_auto(true)

func _row(label: String, ctl: Control) -> Control:
	var h := HBoxContainer.new()
	var l := Label.new(); l.text = label; l.custom_minimum_size = Vector2(200, 0)
	h.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctl.custom_minimum_size = Vector2(0, 44)
	h.add_child(ctl)
	setup_box.add_child(h)
	return ctl

func _fill_groups() -> void:
	grp_opt.clear()
	var R: Dictionary = Db.REGS[land_opt.selected]
	for g in R.groups.keys():
		grp_opt.add_item("%s: %s" % [g, R.groups[g].n])
		grp_opt.set_item_metadata(grp_opt.item_count - 1, g)
	_update_preview()

func _hero_lead() -> int:
	return 150 + 40 * (int(lvl_spin.value) - 1)

func _army() -> Array:
	var a := []
	var sel := army_opt.selected
	if sel <= 1:
		for t in Db.START_ARMY:
			a.append([t, int(Db.START_ARMY[t]) * (3 if sel == 1 else 1)])
		return a
	var r: String = races[sel - 2]
	var list := []
	for t in Db.U:
		if Db.U[t].race == r and int(Db.U[t].lead) > 0:
			list.append(t)
	list.sort_custom(func(x, y): return int(Db.U[x].lead) > int(Db.U[y].lead))
	var lead := _hero_lead()
	for t in list:
		var n := lead / int(Db.U[t].lead)
		if n >= 1:
			a.append([t, n])
		if a.size() >= 5:
			break
	return a

func _foe() -> Dictionary:
	var R: Dictionary = Db.REGS[land_opt.selected]
	return R.groups[grp_opt.get_item_metadata(grp_opt.selected)]

func _update_preview() -> void:
	if grp_opt.item_count == 0:
		return
	var f := _foe()
	var me := []
	for st in _army():
		me.append("%s ×%d" % [Db.U[st[0]].n, st[1]])
	var fo := []
	for st in f.st:
		fo.append("%s ×%d" % [Db.U[st[0]].n, int(st[1])])
	preview.text = "[b]Ви:[/b] %s, Архівампір\n[b]Суперник:[/b] %s" % [", ".join(me), ", ".join(fo)]

func _start() -> void:
	var lv := int(lvl_spin.value)
	var c: Dictionary = Db.U.captain
	c.hp = 150 + 40 * lv; c.a = 8 + lv; c.d = 8 + lv; c.dmg = [12 + 3 * lv, 18 + 4 * lv]
	battle.hero_int = 2 + lv
	battle.mana_max = 20 + 4 * (lv - 1) + 2 * battle.hero_int
	setup_box.get_parent().visible = false
	battle.visible = true
	var R: Dictionary = Db.REGS[land_opt.selected]
	battle.start(_army(), _foe().st, "%s — %s" % [R.name, _foe().n])

func _on_finished(_res: String) -> void:
	if "--autotest" in OS.get_cmdline_user_args():
		print("TEST %d: %s, раундів %d" % [_tests, _res, battle.round_n])
		_tests += 1
		if _tests >= 6:
			get_tree().quit(); return
		_autotest(); return
	battle.visible = false
	setup_box.get_parent().visible = true

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and (e.keycode == KEY_F11 or (e.keycode == KEY_ENTER and e.alt_pressed)):
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN else Window.MODE_FULLSCREEN
	if setup_box.get_parent().visible and e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START:
		_start()
