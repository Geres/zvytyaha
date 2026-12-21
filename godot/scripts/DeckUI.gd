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
	if n is ScrollContainer:
		var sc := n as ScrollContainer
		sc.follow_focus = true
		sc.scroll_deadzone = 999999   # вбудоване перетягування вимикаємо — гортаємо самі
		sc.ready.connect(func(): _style_bar(sc.get_v_scroll_bar()); _style_bar(sc.get_h_scroll_bar()), CONNECT_ONE_SHOT)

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
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_kin = null; _vel = Vector2.ZERO
			_press_pos = e.position; _dragging = false
			_target = _target_at_pos(e.position)
		else:
			if _dragging:
				get_viewport().set_input_as_handled()
				# відпускаємо «мишу» поза екраном: кнопка під пальцем не спрацює
				_faking = true
				var mv := InputEventMouseMotion.new(); mv.position = Vector2(-5000, -5000); mv.global_position = mv.position; mv.button_mask = MOUSE_BUTTON_MASK_LEFT
				Input.parse_input_event(mv)
				var up := InputEventMouseButton.new(); up.button_index = MOUSE_BUTTON_LEFT; up.pressed = false; up.position = Vector2(-5000, -5000); up.global_position = up.position
				Input.parse_input_event(up)
				_faking = false
				if Time.get_ticks_msec() - _last_motion_t < 90 and _vel.length() > 2.0: _kin = _target
			_dragging = false; _target = null
	elif e is InputEventMouseMotion and _target != null and (e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		if not _dragging and e.position.distance_to(_press_pos) > DRAG_START:
			_dragging = true
		if _dragging:
			_scroll_by(_target, -e.relative)
			_vel = _vel.lerp(-e.relative, 0.5); _last_motion_t = Time.get_ticks_msec()
			get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton and e.pressed:
		_pad_button(e)

func _process(delta: float) -> void:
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
