extends Node
## Зручність для Steam Deck і сенсорних екранів:
##  • гортання пальцем (чи мишею) будь-якого списку, з інерцією, без випадкових натискань;
##  • правий стік гортає відкрите вікно, L1/R1 — вкладки;
##  • хрестовина гортає вікно, коли далі немає кнопок;
##  • усі списки тримають вибрану кнопку в полі зору, смуги прокрутки ширші.

const DRAG_START := 14.0

var _press_pos := Vector2.ZERO
var _target: Control = null        # ScrollContainer чи RichTextLabel, який тягнемо
var _dragging := false
var _vel := Vector2.ZERO
var _kin: Control = null           # що ще котиться за інерцією
var _last_motion_t := 0
var _faking := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().node_added.connect(_on_node_added)

## кожен новий список: тримати фокус у полі зору, ширша смуга прокрутки
var _scs: Array = []    # усі списки, що можна гортати
func _on_node_added(n: Node) -> void:
	if n is ScrollContainer or n is RichTextLabel:
		_scs.append(n)
		n.tree_exiting.connect(func(): _scs.erase(n), CONNECT_ONE_SHOT)
	if n is BaseButton:
		_big_btn_id.call_deferred(n.get_instance_id())   # кнопку можуть видалити раніше, ніж дійде черга
	if n is ScrollContainer:
		var sc := n as ScrollContainer
		sc.follow_focus = true
		sc.scroll_deadzone = 999999   # вбудоване перетягування вимикаємо — гортаємо самі
		sc.ready.connect(func(): _style_bar(sc.get_v_scroll_bar()); _style_bar(sc.get_h_scroll_bar()), CONNECT_ONE_SHOT)

## великий інтерфейс: дрібні кнопки стають щонайменше 46×46, зручні для пальця
const BIG := 46.0
func _big_btn_id(id: int) -> void:
	var b := instance_from_id(id) as BaseButton
	if b != null: _big_btn(b)

func _big_btn(b: BaseButton) -> void:
	if not is_instance_valid(b) or not bool(Snd.cfg.get("bigui", false)): return
	var m := b.custom_minimum_size
	var sz := b.size
	if maxf(m.y, sz.y) < BIG: m.y = BIG
	if maxf(m.x, sz.x) < BIG: m.x = BIG
	b.custom_minimum_size = m

func _style_bar(b: ScrollBar) -> void:
	if b == null: return
	var g := StyleBoxFlat.new(); g.bg_color = Color("#c9a25a"); g.set_corner_radius_all(6)
	g.content_margin_left = 7; g.content_margin_right = 7; g.content_margin_top = 7; g.content_margin_bottom = 7
	var gh := g.duplicate(); gh.bg_color = Color("#ffd98a")
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0, 0, 0, 0.35); bg.set_corner_radius_all(6)
	bg.content_margin_left = 7; bg.content_margin_right = 7; bg.content_margin_top = 7; bg.content_margin_bottom = 7
	b.add_theme_stylebox_override("grabber", g); b.add_theme_stylebox_override("grabber_highlight", gh); b.add_theme_stylebox_override("grabber_pressed", gh)
	b.add_theme_stylebox_override("scroll", bg); b.add_theme_stylebox_override("scroll_focus", bg)
	if b is VScrollBar: b.custom_minimum_size.x = 16
	else: b.custom_minimum_size.y = 16

# ---------- що під пальцем ----------
func _scroll_target_at(c: Control) -> Control:
	var n: Node = c
	while n != null:
		if n is Slider or n is ScrollBar or n is LineEdit or n is TextEdit or n is SpinBox: return null
		if n is RichTextLabel and (n as RichTextLabel).scroll_active and (n as RichTextLabel).get_v_scroll_bar().visible: return n
		if n is ScrollContainer and _can_scroll(n): return n
		n = n.get_parent()
	return null

## найглибший видимий список під точкою; повзунки й поля вводу не чіпаємо
func _target_at_pos(p: Vector2) -> Control:
	var hov := get_viewport().gui_get_hovered_control()
	if hov and hov.get_global_rect().has_point(p):
		return _scroll_target_at(hov)
	var best: Control = null; var bd := -1
	for n in _scs:
		if not is_instance_valid(n) or not (n as Control).is_visible_in_tree(): continue
		if not (n as Control).get_global_rect().has_point(p): continue
		var ok := (n is ScrollContainer and _can_scroll(n)) or (n is RichTextLabel and (n as RichTextLabel).scroll_active and (n as RichTextLabel).get_v_scroll_bar().visible)
		if not ok: continue
		var d := 0; var q: Node = n
		while q: d += 1; q = q.get_parent()
		if d > bd: bd = d; best = n
	return best

func _can_scroll(sc: ScrollContainer) -> bool:
	var vb := sc.get_v_scroll_bar(); var hb := sc.get_h_scroll_bar()
	return (vb and vb.max_value - vb.page > 1.0) or (hb and hb.max_value - hb.page > 1.0)

func _scroll_by(t: Control, d: Vector2) -> void:
	if t == null or not is_instance_valid(t): return
	if t is ScrollContainer:
		var sc := t as ScrollContainer
		if sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED: sc.scroll_vertical = int(sc.scroll_vertical + d.y)
		if sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED: sc.scroll_horizontal = int(sc.scroll_horizontal + d.x)
	elif t is RichTextLabel:
		var vb := (t as RichTextLabel).get_v_scroll_bar(); vb.value += d.y

# ---------- дотик і миша ----------
func _input(e: InputEvent) -> void:
	if _faking: return
	if _radial_input(e):
		get_viewport().set_input_as_handled(); return
	if e is InputEventJoypadButton and not e.pressed and e.button_index == JOY_BUTTON_Y and _y_ctx != "":
		if _y_t < HOLD_T: _y_tap()
		_y_ctx = ""
	if e is InputEventJoypadButton and e.pressed and e.button_index >= JOY_BUTTON_PADDLE1 and e.button_index <= JOY_BUTTON_PADDLE4:
		var cx := _ctx_now()
		if cx != "": open_radial(cx, e.button_index); get_viewport().set_input_as_handled(); return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_kin = null; _vel = Vector2.ZERO
			_press_pos = e.position; _dragging = false
			_lp_t = 0.0; _lp_shown = false
			var hv := get_viewport().gui_get_hovered_control()
			_lp_ctrl = _tip_owner(hv) if hv and hv.get_global_rect().has_point(e.position) and (bool(Snd.cfg.get("bigui", false)) or DisplayServer.is_touchscreen_available()) else null
			_target = _target_at_pos(e.position)
		else:
			_lp_ctrl = null
			if _lp_shown:
				_hide_tip(); _lp_shown = false
				_cancel_click(); get_viewport().set_input_as_handled()
				_dragging = false; _target = null; return
			if _dragging:
				get_viewport().set_input_as_handled()
				# відпускаємо «мишу» поза екраном: кнопка під пальцем не спрацює
				_cancel_click()
				if Time.get_ticks_msec() - _last_motion_t < 90 and _vel.length() > 2.0: _kin = _target
			_dragging = false; _target = null
	elif e is InputEventMouseMotion and _target != null and (e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		if not _dragging and e.position.distance_to(_press_pos) > DRAG_START:
			_dragging = true; _lp_ctrl = null
		if _dragging:
			_scroll_by(_target, -e.relative)
			_vel = _vel.lerp(-e.relative, 0.5); _last_motion_t = Time.get_ticks_msec()
			get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton and e.pressed:
		_pad_button(e)

## відпустити «мишу» поза екраном: кнопка під пальцем не спрацює
func _cancel_click() -> void:
	_faking = true
	var mv := InputEventMouseMotion.new(); mv.position = Vector2(-5000, -5000); mv.global_position = mv.position; mv.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(mv)
	var up := InputEventMouseButton.new(); up.button_index = MOUSE_BUTTON_LEFT; up.pressed = false; up.position = Vector2(-5000, -5000); up.global_position = up.position
	Input.parse_input_event(up)
	_faking = false

# ---------- утримання пальця — підказка (як наведення мишею) ----------
const LP_T := 0.55
var _lp_ctrl: Control = null
var _lp_t := 0.0
var _lp_shown := false
var _tip: PanelContainer = null
func _tip_owner(c: Control) -> Control:
	var n: Node = c
	while n != null and n is Control:
		if (n as Control).tooltip_text != "": return n
		n = n.get_parent()
	return null

func _show_tip(c: Control, at: Vector2) -> void:
	_hide_tip()
	_tip = PanelContainer.new(); _tip.z_index = 120; _tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := StyleBoxFlat.new(); st.bg_color = Color(0.07, 0.05, 0.03, 0.96); st.border_color = Color("#c9a25a"); st.set_border_width_all(2); st.set_corner_radius_all(8)
	st.content_margin_left = 12; st.content_margin_right = 12; st.content_margin_top = 8; st.content_margin_bottom = 8; _tip.add_theme_stylebox_override("panel", st)
	var l := RichTextLabel.new(); l.bbcode_enabled = true; l.fit_content = true; l.scroll_active = false; l.custom_minimum_size = Vector2(320, 0); l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", 16); l.text = c.tooltip_text; _tip.add_child(l)
	_main().add_child(_tip); _tip.reset_size()
	var vs := get_viewport().get_visible_rect().size
	_tip.position = Vector2(clampf(at.x - _tip.size.x / 2.0, 8, vs.x - _tip.size.x - 8), clampf(at.y - _tip.size.y - 40, 8, vs.y - _tip.size.y - 8))
	Snd.rumble(0.15, 0.0, 0.05)

func _hide_tip() -> void:
	if _tip and is_instance_valid(_tip): _tip.queue_free()
	_tip = null

func _process(delta: float) -> void:
	if _lp_ctrl != null and not _lp_shown and not _dragging:
		_lp_t += delta
		if _lp_t >= LP_T and is_instance_valid(_lp_ctrl):
			_lp_shown = true; _show_tip(_lp_ctrl, _press_pos)
	if _y_ctx != "":
		_y_t += delta
		if _y_t >= HOLD_T and _radial == null:
			var ctx := _y_ctx; _y_ctx = ""
			if _ctx_now() == ctx: open_radial(ctx, JOY_BUTTON_Y)
	if _radial != null:
		_radial_tick(); return
	_gyro_tick(delta)
	# інерція після свайпу
	if _kin != null and is_instance_valid(_kin) and _vel.length() > 0.4:
		_scroll_by(_kin, _vel)
		_vel *= pow(0.04, delta)
	else:
		_kin = null
	# правий стік гортає відкрите вікно
	var ry := Snd.joy_axis(JOY_AXIS_RIGHT_Y); var rx := Snd.joy_axis(JOY_AXIS_RIGHT_X)
	if absf(ry) > 0.2 or absf(rx) > 0.2:
		var t := _modal_scroll()
		if t: _scroll_by(t, Vector2(rx, ry) * 900.0 * delta)
	# хрестовина вгору/вниз: якщо фокус не зрушив — гортаємо
	if _dpad_check > 0:
		_dpad_check -= 1
		if _dpad_check == 0:
			var fo := get_viewport().gui_get_focus_owner()
			if fo == _dpad_focus:
				var t2 := _modal_scroll()
				if t2: _scroll_by(t2, Vector2(0, 120 * _dpad_dir))

var _dpad_check := 0
var _dpad_focus: Control = null
var _dpad_dir := 0

## список, який гортати геймпадом: де фокус, або перший видимий у відкритому вікні
func _modal_scroll() -> Control:
	var fo := get_viewport().gui_get_focus_owner()
	if fo:
		var t := _scroll_target_at(fo)
		if t: return t
	var main := get_parent()
	if main == null or not main.has_method("_modal_open") or not main._modal_open(): return null
	var root: Node = main._modal_root()
	if root == null or root == main:
		root = get_viewport()
	return _find_scroll(root)

func _find_scroll(n: Node) -> Control:
	for c in n.get_children():
		if c is CanvasItem and not (c as CanvasItem).is_visible_in_tree(): continue
		if c is ScrollContainer and _can_scroll(c): return c
		if c is RichTextLabel and (c as RichTextLabel).scroll_active and (c as RichTextLabel).get_v_scroll_bar().visible: return c
		var r := _find_scroll(c)
		if r: return r
	return null

func _pad_button(e: InputEventJoypadButton) -> void:
	match e.button_index:
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			var main := get_parent()
			if main and main.has_method("_modal_open") and main._modal_open():
				_dpad_focus = get_viewport().gui_get_focus_owner(); _dpad_dir = -1 if e.button_index == JOY_BUTTON_DPAD_UP else 1
				_dpad_check = 2
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			if _switch_tab(-1 if e.button_index == JOY_BUTTON_LEFT_SHOULDER else 1):
				get_viewport().set_input_as_handled()

## L1/R1 — сусідня вкладка (журнал тощо)
func _switch_tab(dir: int) -> bool:
	for n in get_tree().get_nodes_in_group("zv_tabs"):
		if not (n is Control) or not (n as Control).is_visible_in_tree(): continue
		var btns: Array = (n as Control).get_children().filter(func(b): return b is BaseButton)
		var cur := -1
		for i in btns.size(): if (btns[i] as BaseButton).button_pressed: cur = i
		if cur < 0 or btns.size() < 2: continue
		var nx: BaseButton = btns[(cur + dir + btns.size()) % btns.size()]
		nx.emit_signal("pressed")
		Snd.sfx("metal", 0.5)
		return true
	return false

# ---------- кругове меню: затиснути Y або задню кнопку (L4/R4/L5/R5) ----------
const HOLD_T := 0.35
var _y_ctx := ""          # "map" / "battle" — де затиснули Y
var _y_t := 0.0
var _radial: Control = null
var _r_items: Array = []
var _r_btns: Array = []
var _r_sel := -1
var _r_hold_btn := -1     # яка кнопка тримає меню (відпустив — виконати)

func _main() -> Node: return get_parent()

## Map3D/Battle кличуть це на натиск Y замість миттєвої дії
func y_down(ctx: String) -> void:
	_y_ctx = ctx; _y_t = 0.0

func _y_tap() -> void:
	var m := _main()
	if _y_ctx == "map" and m.map and is_instance_valid(m.map): m.map.open_hero()
	elif _y_ctx == "battle" and m.battle: m.battle._on_wait()

func _ctx_now() -> String:
	var m := _main()
	if m == null or not m.has_method("_modal_open") or m._modal_open(): return ""
	if m.battle and m.battle.visible:
		var s = m.battle.cur()
		if m.battle.over == "" and not m.battle.busy and s != null and s.side == "me": return "battle"
		return ""
	if m.map and is_instance_valid(m.map) and m.map.visible and not m.map.busy: return "map"
	return ""

func _radial_items(ctx: String) -> Array:
	var m := _main(); var l := []
	if ctx == "map":
		var mp = m.map
		l = [["Армія", "rally-the-troops", func(): mp.open_army()], ["Навички", "upgrade", func(): mp.open_skills()],
			["Герой", "black-knight-helm", func(): mp.open_hero()], ["Журнал", "open-book", func(): mp.open_journal()],
			["Огляд карти", "treasure-map", func(): mp.open_overview()], ["Зберегти", "scroll-unfurled", func(): G.save(); mp._hint("Гру збережено (слот %d)." % (G.slot + 1))],
			["До цілі", "run", func(): mp.auto_go()], ["Порада", "philosopher-bust", func(): mp.advisor()], ["Меню", "castle", func(): mp.open_map_menu()]]
		if mp.near_castle(): l.insert(1, ["Докупити армію", "coins-pile", func(): mp.quick_buy()])
	elif ctx == "battle":
		var b = m.battle
		l = [["Захист", "round-shield", func(): b._on_def()], ["Чекати", "hourglass", func(): b._on_wait()]]
		for sp in Db.SPELLS:
			if b.mana >= b.spc(sp) and b.spell_used < b.spell_lim() and not b.spell_locked(sp):
				var id: String = sp.id
				l.append([str(sp.n), str(b.SPELL_IC.get(id, "magic-swirl")), func(): b._pick_spell(id)])
				if l.size() >= 12: break
	return l

func open_radial(ctx: String, hold_btn: int) -> void:
	close_radial()
	_r_items = _radial_items(ctx)
	if _r_items.is_empty(): return
	_r_hold_btn = hold_btn; _r_sel = -1; _r_btns = []
	var vs := get_viewport().get_visible_rect().size
	var ov := Control.new(); ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ov.z_index = 90
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.45); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); ov.add_child(dim)
	dim.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: close_radial())
	var c := vs / 2.0 - Vector2(0, 10); var n := _r_items.size()
	var rad := Vector2(minf(vs.x * 0.33, 430.0), minf(vs.y * 0.37, 290.0))   # еліпс — щоб усе вмістилося на широкому екрані
	var hint := Label.new(); hint.text = "Стік — вибрати\nвідпустіть кнопку або Ⓐ — виконати\nⒷ — скасувати"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 15); hint.add_theme_color_override("font_color", Color("#e8dcc0"))
	ov.add_child(hint); hint.reset_size(); hint.position = c - hint.size / 2.0
	for i in n:
		var it: Array = _r_items[i]
		var a := -PI / 2.0 + TAU * i / n
		var b := Button.new(); b.text = it[0]; b.focus_mode = Control.FOCUS_NONE
		b.icon = Db.skill_icon(it[1], Color("#4a3a28"), Color("#ffe9b0")); b.add_theme_constant_override("icon_max_width", 34)
		b.custom_minimum_size = Vector2(196, 54); b.size = Vector2(196, 54); b.clip_text = true; b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_theme_font_size_override("font_size", 16)
		ov.add_child(b)
		b.position = c + Vector2(cos(a) * rad.x, sin(a) * rad.y) - b.size / 2.0
		var idx := i
		b.pressed.connect(func(): _r_sel = idx; _radial_go())
		_r_btns.append(b)
	_main().add_child(ov); _radial = ov
	Snd.sfx("metal", 0.5); Snd.rumble(0.3, 0.0, 0.06)

func close_radial() -> void:
	if _radial and is_instance_valid(_radial): _radial.queue_free()
	_radial = null; _r_btns = []; _r_hold_btn = -1

func _radial_go() -> void:
	if _r_sel < 0 or _r_sel >= _r_items.size(): close_radial(); return
	var cb: Callable = _r_items[_r_sel][2]
	close_radial()
	cb.call()
	Snd.rumble(0.2, 0.4, 0.08)

func _radial_tick() -> void:
	# напрямок будь-якого стіка або хрестовини
	var v := Vector2(Snd.joy_axis(JOY_AXIS_LEFT_X), Snd.joy_axis(JOY_AXIS_LEFT_Y))
	var v2 := Vector2(Snd.joy_axis(JOY_AXIS_RIGHT_X), Snd.joy_axis(JOY_AXIS_RIGHT_Y))
	if v2.length() > v.length(): v = v2
	var dp := Vector2(float(Snd.joy_btn(JOY_BUTTON_DPAD_RIGHT)) - float(Snd.joy_btn(JOY_BUTTON_DPAD_LEFT)), float(Snd.joy_btn(JOY_BUTTON_DPAD_DOWN)) - float(Snd.joy_btn(JOY_BUTTON_DPAD_UP)))
	if dp.length() > 0.1: v = dp
	if v.length() > 0.5:
		var n := _r_items.size()
		var a := fposmod(v.angle() + PI / 2.0, TAU)
		var s := int(round(a / (TAU / n))) % n
		if s != _r_sel: _r_sel = s; Snd.rumble(0.15, 0.0, 0.03)
	for i in _r_btns.size():
		var b: Button = _r_btns[i]
		b.modulate = Color(1.35, 1.25, 0.9) if i == _r_sel else Color(0.85, 0.85, 0.85)
		b.scale = Vector2.ONE * (1.12 if i == _r_sel else 1.0); b.pivot_offset = b.size / 2.0

func _radial_input(e: InputEvent) -> bool:
	if _radial == null: return false
	if e is InputEventJoypadButton:
		var jb := e as InputEventJoypadButton
		if jb.pressed and jb.button_index == JOY_BUTTON_A: _radial_go(); return true
		if jb.pressed and jb.button_index == JOY_BUTTON_B: close_radial(); return true
		if not jb.pressed and jb.button_index == _r_hold_btn:
			if _r_sel >= 0: _radial_go()
			else: _r_hold_btn = -1   # меню лишається — оберіть і натисніть A
			return true
		return true   # поки відкрите меню, інші кнопки не діють
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE: close_radial(); return true
	return false

# ---------- гіроскоп: нахил Deck'а обертає камеру (вмикається в налаштуваннях) ----------
var _gyro_on := {}
func _gyro_tick(delta: float) -> void:
	if not bool(Snd.cfg.get("gyro", false)): return
	var g := Vector3.ZERO
	for d in Input.get_connected_joypads():
		if not Input.has_joy_motion_sensors(d): continue
		if not _gyro_on.has(d): Input.set_joy_motion_sensors_enabled(d, true); _gyro_on[d] = true
		var v := Input.get_joy_gyroscope(d)
		if v.length() > g.length(): g = v
	if g.length() < 0.03: return   # мертва зона від тремтіння рук
	var sens := float(Snd.cfg.get("gyro_sens", 1.0)) * 57.3 * delta
	var m := _main()
	if m.battle and m.battle.visible and m.battle.view:
		m.battle.view.yaw = fmod(m.battle.view.yaw + g.y * sens, 360.0); m.battle.view.pitch = clampf(m.battle.view.pitch + g.x * sens * 0.6, 20.0, 80.0); m.battle.view.update_camera()
	elif m.map and is_instance_valid(m.map) and m.map.visible and not m._modal_open():
		m.map.yaw += g.y * sens; m.map.pitch = clampf(m.map.pitch + g.x * sens * 0.6, 25.0, 80.0)
