extends Control
## Книга заклинань у бою: вкладки за школами магії, картки заклинань з описом і ціною.
## Відкривається кнопкою внизу, клавішею B або L1/R1; у книзі L1/R1 гортають школи, A — вибрати, B — закрити.

signal picked(id: String)

const SCHOOLS := [
	["fire", "Вогонь", "fire", "#a83a1e", ["fire", "flamewall", "meteor", "fireshield", "inferno", "armag"]],
	["ice", "Крига", "ice-spell-cast", "#2a6a9a", ["frost", "freeze", "blizzard", "frostarmor", "shatter"]],
	["air", "Повітря", "heavy-lightning", "#5a5ab0", ["bolt", "haste", "slow"]],
	["nature", "Природа", "oak", "#3a7a3a", ["stone", "roots", "bark", "thorns", "swarm", "regrow", "wild"]],
	["light", "Світло", "sunbeams", "#b08a2a", ["heal", "holy", "resur", "mshield", "rally"]],
	["dark", "Темрява", "death-skull", "#5a2a6a", ["curse", "drainlife", "vamp"]],
	["spirit", "Дух шкатулки", "magic-swirl", "#8a3ab0", ["s_strike", "s_ward", "s_rise", "s_storm"]]]

static func school_of(id: String) -> Array:
	for s in SCHOOLS: if id in s[4]: return s
	return SCHOOLS[2]

var battle: Node
var cur := ""
var tabs: HFlowContainer
var grid: GridContainer
var info: Label
var missing: Label
var pc: PanelContainer
var close_b: Button

func _ready() -> void:
	visible = false; set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.45); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(dim)
	dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: close())
	pc = PanelContainer.new(); pc.position = Vector2(150, 70); pc.size = Vector2(980, 610); add_child(pc)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.09, 0.07, 0.05, 0.98); bg.border_color = Color("#a8843a"); bg.set_border_width_all(3); bg.set_corner_radius_all(10)
	bg.content_margin_left = 18; bg.content_margin_right = 18; bg.content_margin_top = 12; bg.content_margin_bottom = 12
	pc.add_theme_stylebox_override("panel", bg)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); pc.add_child(vb)
	var head := HBoxContainer.new(); vb.add_child(head)
	var t := Label.new(); t.text = "Книга заклинань"; t.add_theme_font_override("font", Db.font(true)); t.add_theme_font_size_override("font_size", 28); t.add_theme_color_override("font_color", Color("#e8c77a")); head.add_child(t)
	info = Label.new(); info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; info.add_theme_font_size_override("font_size", 17); info.add_theme_color_override("font_color", Color("#bfe0ff")); head.add_child(info)
	close_b = Button.new(); close_b.text = "Закрити (B)"; close_b.custom_minimum_size = Vector2(150, 46); close_b.pressed.connect(close); head.add_child(close_b)
	tabs = HFlowContainer.new(); tabs.add_theme_constant_override("h_separation", 6); tabs.add_theme_constant_override("v_separation", 6); tabs.add_to_group("zv_tabs"); vb.add_child(tabs)
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; vb.add_child(sc)
	grid = GridContainer.new(); grid.columns = 2; grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10); sc.add_child(grid)
	missing = Label.new(); missing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; missing.add_theme_font_size_override("font_size", 14); missing.modulate = Color(1, 1, 1, 0.55); vb.add_child(missing)

func known(id: String) -> bool:
	var sp: Dictionary = battle._spell(id)
	if sp.is_empty(): return false
	return G.spirit >= int(sp.slvl) if sp.has("rage") else not battle.spell_locked(sp)

func _known_in(s: Array) -> Array: return (s[4] as Array).filter(known)

func open() -> void:
	var av := SCHOOLS.filter(func(s): return _known_in(s).size() > 0)
	if av.is_empty(): return
	if not av.any(func(s): return s[0] == cur): cur = av[0][0]
	visible = true; Snd.sfx("draw", 0.6); fill()

func close() -> void:
	visible = false
	var fo := get_viewport().gui_get_focus_owner()
	if fo != null and is_ancestor_of(fo): fo.release_focus()

func fill() -> void:
	for c in tabs.get_children(): tabs.remove_child(c); c.queue_free()
	for c in grid.get_children(): grid.remove_child(c); c.queue_free()
	var left: int = battle.spell_lim() - battle.spell_used
	info.text = "Мана %d / %d%s  ·  %s" % [battle.mana, battle.mana_max, ("  ·  Ярість %d" % battle.rage) if G.spirit > 0 else "", "цього раунду можна ще %d" % left if left > 0 else "цього раунду заклинання вже використано"]
	var sch: Array = SCHOOLS[0]
	for s in SCHOOLS:
		var n := _known_in(s).size()
		if s[0] == cur: sch = s
		if n == 0: continue   # у школі ще нічого не вивчено — вкладки немає
		var b := Button.new(); b.text = "%s · %d" % [s[1], n]; b.toggle_mode = true; b.button_pressed = s[0] == cur; b.custom_minimum_size = Vector2(0, 46)
		b.icon = Db.skill_icon(s[2], Color(s[3]), Color.WHITE); b.add_theme_constant_override("icon_max_width", 28); b.focus_mode = Control.FOCUS_NONE
		var key: String = s[0]
		b.pressed.connect(func(): cur = key; fill())
		tabs.add_child(b)
	var first: Button = null
	for id in _known_in(sch):
		var b := _card(battle._spell(id), sch); grid.add_child(b)
		if first == null and not b.disabled: first = b
	var miss := []
	for s in SCHOOLS:
		if s[0] == "spirit": continue
		for id in s[4]: if not known(id): miss.append(str(battle._spell(id).get("n", "")))
	missing.text = "" if miss.is_empty() else "Ще не вивчено (навички магії або сувої): %s." % ", ".join(miss)
	(first if first else close_b).grab_focus()

func _card(sp: Dictionary, sch: Array) -> Button:
	var b := Button.new(); b.custom_minimum_size = Vector2(464, 84); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("id", sp.id); b.disabled = not battle.can_cast(sp)
	var hb := HBoxContainer.new(); hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); hb.offset_left = 12; hb.offset_right = -14; hb.offset_top = 6; hb.offset_bottom = -6
	hb.add_theme_constant_override("separation", 12); hb.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(hb)
	var ic := TextureRect.new(); ic.texture = Db.skill_icon(battle.SPELL_IC.get(sp.id, "magic-swirl"), Color(sch[3]), Color.WHITE); ic.custom_minimum_size = Vector2(54, 54)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; ic.mouse_filter = Control.MOUSE_FILTER_IGNORE; hb.add_child(ic)
	var tx := VBoxContainer.new(); tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tx.alignment = BoxContainer.ALIGNMENT_CENTER; tx.add_theme_constant_override("separation", 0); tx.mouse_filter = Control.MOUSE_FILTER_IGNORE; hb.add_child(tx)
	var n := Label.new(); n.text = str(sp.n); n.add_theme_font_size_override("font_size", 19); n.add_theme_color_override("font_color", Color("#e8c77a")); tx.add_child(n)
	var ds := Label.new(); ds.text = str(battle._spell_ds(sp)).replace(" (школа %s)" % {"nature": "Природи", "light": "Світла", "dark": "Темряви"}.get(sch[0], "-"), ""); ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; ds.max_lines_visible = 2; ds.add_theme_font_size_override("font_size", 14); tx.add_child(ds)
	var cost := Label.new(); cost.text = "%d\n%s" % [battle.spc(sp), "ярості" if sp.has("rage") else "мани"]; cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; cost.add_theme_font_size_override("font_size", 16)
	cost.add_theme_color_override("font_color", Color("#e0b0ff") if sp.has("rage") else Color("#8ac8ff")); hb.add_child(cost)
	for l in [n, ds, cost]: l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if b.disabled: hb.modulate = Color(1, 1, 1, 0.45)
	b.pressed.connect(func(): close(); picked.emit(str(sp.id)))
	return b

func switch_school(d: int) -> void:
	var av := SCHOOLS.filter(func(s): return _known_in(s).size() > 0).map(func(s): return s[0])
	if av.size() < 2: return
	cur = av[(av.find(cur) + d + av.size()) % av.size()]; Snd.sfx("metal", 0.5); fill()
