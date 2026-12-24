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
var menu_bg: TextureRect
var menu_pc: PanelContainer
var new_btn: Button
var setup_pc: PanelContainer
var map: Control
var map_key := ""
var cont_btn: Button
var load_btn: Button
var _base_fs := 16
var dlg: Control

func _ready() -> void:
	var dk: Node = load("res://scripts/DeckUI.gd").new(); dk.name = "DeckUI"; add_child(dk)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = make_theme()
	_base_fs = theme.default_font_size if theme.default_font_size > 0 else 16
	var fs_apply := func(): theme.default_font_size = _base_fs + (4 if bool(Snd.cfg.get("bigfont", false)) else 0)
	fs_apply.call(); Snd.changed.connect(fs_apply)
	_build_setup()
	_build_subs()
	# журнал: які контролери бачить гра (для діагностики Steam Deck)
	var pads := []
	for d in Input.get_connected_joypads(): pads.append("%d:%s" % [d, Input.get_joy_name(d)])
	print("JOYPADS at start: ", pads, " audio: ", AudioServer.output_device, " ", AudioServer.get_mix_rate(), " env SteamDeck=", OS.get_environment("SteamDeck"), " gamescope=", OS.get_environment("GAMESCOPE_WAYLAND_DISPLAY"))
	_build_padbar()
	battle = preload("res://scripts/Battle.gd").new()
	battle.visible = false
	battle.finished.connect(_on_finished)
	rogue = preload("res://scripts/Rogue.gd").new(); rogue.main = self; add_child(rogue)
	add_child(battle)
	battle.set_world(false)
	_show_menu()
	if OS.get_cmdline_user_args().is_empty() and not OS.has_feature("web"):   # у тестових режимах і в браузері лаунчер не потрібен
		var lc := preload("res://scripts/Launcher.gd").new()
		add_child(lc)
		lc.done.connect(func(): lc.queue_free(); _show_menu(); _crash_note())

## версія гри з data/version.json (номер записує збірка)
func _version() -> String:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/version.json"))
	return str(j.get("ver", "1.0.0")) if typeof(j) == TYPE_DICTIONARY else "1.0.0"

func _build_menu(cc: Control) -> void:
	menu_pc = PanelContainer.new(); cc.add_child(menu_pc)
	var vb := VBoxContainer.new(); vb.custom_minimum_size = Vector2(580, 0); vb.add_theme_constant_override("separation", 10); menu_pc.add_child(vb)
	# логотип «Звитяга: Шлях Героя»
	var lg := TextureRect.new(); lg.texture = load("res://assets/ui/logo.png"); lg.custom_minimum_size = Vector2(460, 150)
	lg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; lg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; vb.add_child(lg)
	var st := Label.new(); st.text = "Покрокова тактична гра  ·  Версія %s" % _version(); st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; vb.add_child(st)
	cont_btn = _mbtn(vb, "Продовжити", func(): _play(false))
	# решта пунктів — у дві колонки, щоб усе вміщалося на екрані Steam Deck
	var mg := GridContainer.new(); mg.columns = 2; mg.add_theme_constant_override("h_separation", 10); mg.add_theme_constant_override("v_separation", 10); vb.add_child(mg)
	new_btn = _mbtn(mg, "Нова гра", func(): _new_game_dialog())
	_mbtn(mg, "Рогалик", func(): rogue.open_menu())
	load_btn = _mbtn(mg, "Завантажити", func(): _slots_dialog(false))
	_mbtn(mg, "Випробування", func(): _trials_dialog())
	_mbtn(mg, "Навчання", func(): _tutorial_dialog())
	_mbtn(mg, "Гаряче місце (2 гравці)", func(): _hotseat_dialog())
	_mbtn(mg, "Налаштування", func(): open_settings())
	_mbtn(mg, "Тестовий бій", func(): _show_setup())
	for mb in mg.get_children(): mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; mb.add_theme_font_size_override("font_size", 21)
	_mbtn(vb, "Вийти", func(): get_tree().quit())
	var cr := Label.new(); cr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; cr.add_theme_font_size_override("font_size", 13)
	cr.modulate = Color(1, 1, 1, 0.6); cr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cr.text = "Іконки предметів: game-icons.net — Lorc, Delapouite, Skoll, Willdabeast, Caro Asercion, Lucas, Sbed, Zeromancer (CC BY 3.0).\nМоделі: KayKit, Quaternius та інші автори CC0. Музика й звуки: OpenGameArt, Kenney (CC0)."
	vb.add_child(cr)

# ---------- анімоване тло меню: 3D-сцена з військами, камера повільно кружляє ----------
var menu_view: Node3D
func _menu3d(on: bool) -> void:
	if on and menu_view == null and DisplayServer.get_name() != "headless":
		var rocks := {}
		for r in Db.ROCKS: rocks[r] = true
		menu_view = preload("res://scripts/View3D.gd").new(); add_child(menu_view); move_child(menu_view, 0)
		menu_view.setup(rocks)
		Db.apply_biome(menu_view, ["meadow", "forest", "snow", "volcano"][randi() % 4])
		var lst := [["knight", 2, 2], ["archer", 1, 4], ["griffin", 3, 1], ["captain", 1, 3], ["mage", 2, 5], ["orc", 6, 2], ["troll", 6, 4], ["reddragon", 7, 3], ["wolfrider", 5, 5]]
		for e in lst:
			var u := BUnit.new(e[0], "me" if e[1] < 4 else "foe", e[1], e[2], 1)
			menu_view.add_unit(u)
		menu_view.cam.current = true
		menu_bg.modulate.a = 0.0
	elif not on and menu_view != null:
		menu_view.queue_free(); menu_view = null; menu_bg.modulate.a = 1.0

var _cine := false   # іде ролик: 3D-сцену меню не прибирати
var _cam_hold := false
func _menu_tick(delta: float) -> void:
	if menu_view != null and is_instance_valid(menu_view):
		if not _cine and not menu_pc.is_visible_in_tree() and not (dlg != null and is_instance_valid(dlg)): _menu3d(false); return
		if not _cam_hold: menu_view.orbit(delta * 4.0)

func _mbtn(vb: Control, txt: String, cb: Callable) -> Button:
	var b := Button.new(); b.text = txt; b.custom_minimum_size = Vector2(0, 50); b.add_theme_font_size_override("font_size", 23)
	b.pressed.connect(cb); vb.add_child(b); return b

func _show_menu() -> void:
	menu_bg.visible = true; setup_box.get_parent().get_parent().visible = true
	setup_pc.visible = false; menu_pc.visible = true
	battle.visible = false; battle.set_world(false)
	_menu3d(true)
	if map: map.visible = false; map.set_world(false)
	cont_btn.disabled = not G.has_save(); load_btn.disabled = not G.has_save()
	(cont_btn if G.has_save() else new_btn).grab_focus()
	Snd.music("menu"); Engine.time_scale = 1.0
	_cloud_check.call_deferred()

# ---------- хмара: продовжити новішу гру з іншого пристрою ----------
var cloud_btn: Button
var _cloud_checked := false
func _cloud_check() -> void:
	if _cloud_checked or not Cloud.has_token() or not bool(Snd.cfg.get("cloud_check", true)) or not OS.get_cmdline_user_args().is_empty(): return
	_cloud_checked = true
	var r = await Cloud.list(self)
	if typeof(r) != TYPE_ARRAY or not menu_pc.visible: return
	var best: Dictionary = {}
	for m in r:
		var si := int(m.slot)
		if si < 0: continue
		if int(m.get("t", 0)) > Cloud.local_t(si) + 30 and int(m.get("t", 0)) > int(best.get("t", 0)): best = m
	if best.is_empty(): return
	if cloud_btn and is_instance_valid(cloud_btn): cloud_btn.queue_free()
	var vb: VBoxContainer = menu_pc.get_child(0)
	cloud_btn = _mbtn(vb, "Продовжити з хмари: рівень %d\n%s, %s" % [int(best.get("lvl", 1)), str(best.get("dev", "")), Cloud.when(int(best.get("t", 0)))], func():
		var si := int(best.slot)
		cloud_btn.text = "Завантажую з хмари…"
		var e: String = await Cloud.download(self, si)
		if e != "": cloud_btn.text = e; return
		cloud_continue(si))
	vb.move_child(cloud_btn, 2); cloud_btn.add_theme_font_size_override("font_size", 18); cloud_btn.custom_minimum_size = Vector2(0, 62)
	cloud_btn.add_theme_color_override("font_color", Color("#9fd0ff")); cloud_btn.grab_focus()

func cloud_continue(si: int) -> void:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	if cloud_btn and is_instance_valid(cloud_btn): cloud_btn.queue_free()
	G.slot = si
	_play(false, si)

func _cloud_auto(now := false) -> void:
	if G.mode == "rogue" or not bool(Snd.cfg.get("cloud_auto", false)) or not Cloud.has_token() or not OS.get_cmdline_user_args().is_empty(): return
	if not now and Time.get_ticks_msec() - _cloud_t < 180000: return
	_cloud_t = Time.get_ticks_msec(); Cloud.upload(self)

func _show_setup() -> void:
	menu_pc.visible = false; setup_pc.visible = true

func _play(fresh: bool, si := -1) -> void:
	if fresh or not G.load_game(si):
		G.new_game()
	_make_map()

# ---------- випробування: бої-головоломки з готовими арміями ----------
var trial_id := ""
var rogue: Node
const TRIALS := [
	["t1", "Троє проти драконів", "Три загони мають здолати п'ятьох драконів.", 8, [["knight", 40], ["archer", 80], ["priest", 30]], [["greendragon", 2], ["reddragon", 2], ["drake", 4]]],
	["t2", "Остання застава", "Мала залога проти орди орків.", 6, [["pike", 60], ["xbow", 50], ["monk", 20]], [["orc", 120], ["orcbow", 80], ["grunt", 150], ["troll", 6]]],
	["t3", "Нічний жах", "Нежить у темряві: навіть стіни не врятують.", 10, [["paladin", 25], ["templar", 20], ["inquis", 30]], [["vampire", 20], ["lich", 6], ["graveknight", 60], ["ghost", 40]]],
	["t4", "Північна буря", "Північні велетні сунуть з гір.", 12, [["dwarf", 80], ["runelord", 10], ["ballista", 4]], [["frostgiant", 6], ["yeti", 12], ["mammoth", 4], ["icewolf", 50]]],
	["t5", "Без жодного стрільця", "Лише піхота проти стрільців з укриттів.", 9, [["sword", 120], ["cav", 30], ["royalguard", 10]], [["elf", 120], ["ranger", 60], ["xbow", 80]]],
	["t6", "Брама безодні", "Генеральна битва з демонами.", 18, [["paladin", 40], ["griffin", 30], ["mage", 40], ["templar", 30], ["golddragon", 1]], [["pitlord", 5], ["demon", 30], ["hellcaster", 25], ["cerberus", 20]]]]

# ---------- навчальна кампанія: 5 коротких місій ----------
var tut_id := -1
const TUTOR := [
	["Перші кроки", "Ваші загони ходять по черзі — хто швидший, той перший. Торкніться підсвіченої клітинки, щоб піти, або ворога поруч, щоб ударити. Ворог відповідає один раз за раунд, тож нападайте першими. Переможіть розбійників.", 1,
		[["sword", 30], ["archer", 20]], [["bandit", 18]], "meadow", ""],
	["Стрільці й укриття", "Лучники б'ють здалеку, але поруч із ворогом стріляють удвічі слабше. Ліс захищає від стріл, а пагорб посилює удар. Тримайте стрільців позаду, а мечників попереду.", 2,
		[["archer", 40], ["pike", 30]], [["orcbow", 25], ["goblin", 50]], "forest", ""],
	["Сила магії", "Герой чаклує раз на хід свого загону: оберіть закляття внизу, потім ціль. Блискавка б'є одного ворога, Зцілення повертає полеглих. Мана відновлюється щораунду.", 4,
		[["sword", 25], ["priest", 10]], [["skeleton", 50], ["zombie", 15]], "dead", ""],
	["Вміння загонів і захист", "Кнопка «Натиск» (клавіша R або R2) — разове вміння загону. «Захист» (X) додає захисту до наступного ходу, «Чекати» (Y) — походити пізніше. Автобій (L2) — гра воює сама.", 5,
		[["knight", 12], ["archer", 30], ["monk", 15]], [["wolf", 30], ["orc", 20]], "hills", ""],
	["Облога", "Ворог за стіною з брамою й вежами. Розбийте браму або перелетіть, стрільці на вежах б'ють здалеку. Перед боєм можна розставити загони — поставте найміцніших навпроти брами.", 7,
		[["knight", 20], ["archer", 50], ["priest", 15], ["sword", 40]], [["pike", 60], ["xbow", 40], ["halberd", 15]], "meadow", "siege"]]

func _tutorial_dialog() -> void:
	var d := _dialog()
	d._title("Навчання")
	d._text("П'ять коротких місій покажуть усе головне в бою. Пройдені позначено зіркою. Наприкінці гра підкаже, як грати на карті.", 16)
	var done: Dictionary = Snd.cfg.get("tutor", {})
	for i in TUTOR.size():
		var t: Array = TUTOR[i]
		var b: Button = d._btn("%s %d. %s" % ["★" if done.has(str(i)) else "☆", i + 1, t[0]], func(): d.queue_free(); _tutor_intro(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	d._btn("Назад", func(): d.queue_free())
	d._focus_first()

func _tutor_intro(i: int) -> void:
	var t: Array = TUTOR[i]
	var d := _dialog()
	d._title("Місія %d: %s" % [i + 1, t[0]])
	d._text(t[1], 18)
	d._btn("До бою!", func(): d.queue_free(); _start_tutor(i))
	d._btn("Назад", func(): d.queue_free(); _tutorial_dialog())
	d._focus_first()

func _start_tutor(i: int) -> void:
	var t: Array = TUTOR[i]
	tut_id = i
	setup_box.get_parent().get_parent().visible = false; menu_bg.visible = false
	_hero_stats(int(t[2])); battle.hb = {}; battle.ranks = {}; battle.weather = ""; battle.foe_hero = 0
	battle.siege = t[6] == "siege"; battle.siege_def = false; battle.pet_t = ""; battle.map_mode = false; battle.view.set_banner(Color("#2a4fb0"), ""); battle.ally_t = ""; battle.fatigue = 0.0; battle.boss_mode = ""
	battle.deploy_on = false; battle.mana_max = 30
	battle.visible = true; battle.set_world(true)
	Db.apply_biome(battle.view, t[5])
	Snd.music("battle1")
	battle.start(t[3], t[4], "Навчання %d: %s" % [i + 1, t[0]])

func _tutor_done(res: String) -> void:
	var i := tut_id; tut_id = -1
	var d := _dialog()
	if res == "win":
		var done: Dictionary = Snd.cfg.get("tutor", {}); done[str(i)] = true; Snd.cfg.tutor = done; Snd.save_cfg()
		d._title("Місію %d пройдено!" % (i + 1))
		if i + 1 < TUTOR.size():
			d._text("Чудово! Наступна місія: «%s»." % TUTOR[i + 1][0], 18)
			d._btn("Далі", func(): d.queue_free(); _tutor_intro(i + 1))
		else:
			d._text("Навчання завершено! На карті: торкайтеся клітинки, щоб іти; скрині й ресурси підбираються самі; у замку наймайте військо; знаки «!» на будівлях — завдання. Клавіша H (або R3) — порада радника, G (або Ⓧ) — до найближчої цілі. Удачі, герою!", 17)
			d._btn("Почати пригоду", func(): d.queue_free(); _new_game_dialog())
	else:
		d._title("Спробуйте ще раз")
		d._text("Не біда! Порада: тримайте стрільців позаду, нападайте першими й не забувайте про закляття.", 17)
		d._btn("Ще раз", func(): d.queue_free(); _start_tutor(i))
	d._btn("До меню", func(): d.queue_free())

func _trials_dialog() -> void:
	var d := _dialog()
	d._title("Випробування")
	d._text("Окремі бої з готовими арміями — без впливу на вашу пригоду. Пройдені позначено зіркою.", 16)
	var dl := _daily_spec()
	var best := int(Snd.cfg.get("daily", {}).get(dl.date, -1))
	var db: Button = d._btn("☀ Щоденне випробування: %s проти «%s»%s" % [dl.name, dl.foe_n, (" — ваш рекорд сьогодні: %d" % best) if best >= 0 else " — нове на сьогодні!"], func(): d.queue_free(); _start_daily())
	db.alignment = HORIZONTAL_ALIGNMENT_LEFT; db.add_theme_font_size_override("font_size", 15)
	var done: Dictionary = Snd.cfg.get("trials", {})
	for t in TRIALS:
		var b: Button = d._btn("%s %s — %s (герой %d рівня)" % ["★" if done.has(t[0]) else "☆", t[1], t[2], t[3]], func():
			d.queue_free(); _start_trial(t))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.add_theme_font_size_override("font_size", 15)
	d._btn("Назад", func(): d.queue_free())
	d._focus_first()

# ---------- гаряче місце: двоє гравців по черзі на одному пристрої ----------
const HOT_ARMIES := [["Королівство", [["knight", 30], ["xbow", 50], ["priest", 25], ["griffin", 12], ["paladin", 8]]],
	["Орда", [["orc", 70], ["orcbow", 60], ["troll", 8], ["wolfrider", 25], ["orcshaman", 15]]],
	["Нежить", [["skeleton", 120], ["skelbow", 70], ["vampire", 10], ["ghost", 25], ["lich", 4]]],
	["Ліс", [["elf", 70], ["ranger", 35], ["treant", 6], ["dryad", 30], ["unicorn", 8]]],
	["Північ", [["barbarian", 60], ["huntress", 40], ["valkyrie", 12], ["yeti", 6], ["icewolf", 30]]]]
var _hot := [0, 1]
func _hotseat_dialog() -> void:
	var d := _dialog()
	d._title("Гаряче місце")
	d._text("Двоє гравців по черзі керують своїми арміями на одному пристрої (зручно на Steam Deck). Гравець 1 — сині, гравець 2 — червоні.", 16)
	for p in 2:
		var l := Label.new(); l.text = "Армія гравця %d" % (p + 1); l.add_theme_color_override("font_color", GOLD); d.box.add_child(l)
		var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 6); d.box.add_child(hb)
		for i in HOT_ARMIES.size():
			if not HOT_ARMIES[i][1].all(func(a): return Db.U.has(a[0])): continue
			var b: Button = d._btn(HOT_ARMIES[i][0], func(): _hot[p] = i; d.queue_free(); _hotseat_dialog(), hb)
			b.toggle_mode = true; b.button_pressed = _hot[p] == i; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d._btn("До бою!", func(): d.queue_free(); _start_hotseat())
	d._btn("Назад", func(): d.queue_free())

func _start_hotseat() -> void:
	setup_box.get_parent().get_parent().visible = false; menu_bg.visible = false
	_hero_stats(10); battle.hb = {"locked": []}; battle.ranks = {}; battle.weather = ""; battle.foe_hero = 0; battle.siege = false; battle.pet_t = ""; battle.map_mode = false; battle.view.set_banner(Color("#2a4fb0"), ""); battle.ally_t = ""; battle.fatigue = 0.0
	battle.mana_max = 0; battle.hotseat = true
	battle.visible = true; battle.set_world(true)
	Db.apply_biome(battle.view, "meadow"); Snd.music("battle1")
	battle.start(HOT_ARMIES[_hot[0]][1], HOT_ARMIES[_hot[1]][1], "Гаряче місце: %s проти %s" % [HOT_ARMIES[_hot[0]][0], HOT_ARMIES[_hot[1]][0]])

# ---------- щоденне випробування: однаковий для всіх бій на сьогодні ----------
var daily_on := false
func _daily_spec() -> Dictionary:
	var date := Time.get_date_string_from_system()
	var rng := RandomNumberGenerator.new(); rng.seed = hash("zvytyaha-daily-" + date)
	var ha: Array = HOT_ARMIES.filter(func(h): return h[1].all(func(a): return Db.U.has(a[0])))
	var mine: Array = ha[rng.randi() % ha.size()]
	var lands: Array = range(Db.REGS.size()).filter(func(i): return int(Db.REGS[i].get("t", 0)) >= 1 and i != G.BOSS_LAND)
	var li: int = lands[rng.randi() % lands.size()]
	var R_: Dictionary = Db.REGS[li]; var gk: Array = R_.groups.keys(); var g: Dictionary = R_.groups[gk[rng.randi() % gk.size()]]
	var k := rng.randf_range(1.6, 2.4)
	var foe := []
	for a in g.st: foe.append([a[0], maxi(1, int(int(a[1]) * k))])
	var army := []
	for a in mine[1]: army.append([a[0], int(int(a[1]) * rng.randf_range(0.8, 1.2))])
	return {"date": date, "name": mine[0], "army": army, "foe": foe, "foe_n": g.n, "land": li, "lvl": 6 + rng.randi() % 8,
		"weather": ["", "", "rain", "fog", "night", "snow"][rng.randi() % 6], "biome": str(R_.get("bn", "meadow"))}

func _start_daily() -> void:
	var dl := _daily_spec()
	daily_on = true
	setup_box.get_parent().get_parent().visible = false; menu_bg.visible = false
	_hero_stats(int(dl.lvl)); battle.hb = {}; battle.ranks = {}; battle.weather = dl.weather; battle.foe_hero = 2; battle.siege = false; battle.siege_def = false; battle.pet_t = ""; battle.map_mode = false; battle.view.set_banner(Color("#2a4fb0"), ""); battle.ally_t = ""; battle.fatigue = 0.0
	battle.visible = true; battle.set_world(true)
	Db.apply_biome(battle.view, dl.biome if dl.biome != "" else "meadow")
	Snd.music("battle2")
	battle.start(dl.army, dl.foe, "Щоденне випробування %s: %s проти «%s»" % [dl.date, dl.name, dl.foe_n])

func _daily_done(res: String) -> void:
	var dl := _daily_spec()
	var score := 0
	if res == "win":
		var n0 := 0; var lost := 0
		for u in battle.units:
			if u.side == "me" and u.t != "captain" and not u.pet: n0 += u.n0; lost += u.n0 - u.count
		score = maxi(100, 1000 - 25 * battle.round_n - int(400.0 * lost / maxf(1.0, n0)))
	var all: Dictionary = Snd.cfg.get("daily", {})
	var prev := int(all.get(dl.date, -1))
	if score > prev: all[dl.date] = score
	var keys := all.keys(); keys.sort()
	while keys.size() > 30: all.erase(keys.pop_front())
	Snd.cfg.daily = all; Snd.save_cfg()
	var streak := 0
	var day := Time.get_unix_time_from_system()
	while all.has(Time.get_date_string_from_unix_time(int(day))) and int(all[Time.get_date_string_from_unix_time(int(day))]) > 0: streak += 1; day -= 86400
	var d := _dialog()
	d._title("Щоденне випробування")
	d._text(("[color=#8fe08a][b]Перемога![/b][/color] Очки: [b]%d[/b]" % score) + (" — новий рекорд дня!" if score > prev and prev >= 0 else "") + "\nРекорд сьогодні: %d. Днів поспіль із перемогою: %d.\nОчки: 1000 мінус 25 за раунд і до 400 за втрати." % [maxi(score, prev), streak] if res == "win" else "[color=#ff8a7a][b]Поразка.[/b][/color] Спробуйте ще раз — сьогоднішній бій однаковий для всіх, завтра буде новий.", 16)
	d._btn("Ще раз", func(): d.queue_free(); _start_daily())
	d._btn("До меню", func(): d.queue_free())

func _start_trial(t: Array) -> void:
	trial_id = t[0]
	setup_box.get_parent().get_parent().visible = false; menu_bg.visible = false
	_hero_stats(int(t[3])); battle.hb = {}; battle.ranks = {}; battle.weather = ""; battle.foe_hero = 0; battle.siege = false; battle.pet_t = ""; battle.map_mode = false; battle.view.set_banner(Color("#2a4fb0"), ""); battle.ally_t = ""; battle.fatigue = 0.0
	battle.visible = true; battle.set_world(true)
	Db.apply_biome(battle.view, ["meadow", "forest", "dead", "snow", "hills", "volcano"][TRIALS.find(t) % 6])
	Snd.music("battle2")
	battle.start(t[4], t[5], "Випробування: " + t[1])

# ---------- вступний ролик: 3D-сцена меню, оповідь рядками ----------
func _intro(camp2 := false) -> void:
	var lines: Array = G.INTRO1 + [G.intro_hero_line(G.hero_id)]
	if camp2: lines = (G.INTRO3 if G.camp >= 3 else G.INTRO2).duplicate()
	setup_box.get_parent().get_parent().visible = false
	_cine = true
	_menu3d(true)
	var ov := ColorRect.new(); ov.color = Color(0, 0, 0, 0.55); ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(ov)
	var lb := Label.new(); lb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lb.add_theme_font_override("font", Db.font(true)); lb.add_theme_font_size_override("font_size", 34); lb.add_theme_color_override("font_color", GOLD); lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ov.add_child(lb)
	var sk := Button.new(); sk.text = "Пропустити"; sk.position = Vector2(1100, 740); sk.custom_minimum_size = Vector2(160, 44); ov.add_child(sk)
	var done := [false]
	sk.pressed.connect(func(): done[0] = true)
	Snd.music("menu")
	for ln in lines:
		if done[0]: break
		lb.text = ln; lb.modulate.a = 0.0
		var tw := lb.create_tween(); tw.tween_property(lb, "modulate:a", 1.0, 0.8)
		var vl := Snd.speak(ln)
		var t0 := Time.get_ticks_msec()
		var wait_ms := maxi(3200, int(vl * 1000.0) + 700)
		while Time.get_ticks_msec() - t0 < wait_ms and not done[0]: await get_tree().process_frame
	Snd.hush()
	ov.queue_free(); _cine = false
	_make_map()

# ---------- субтитри озвучки ----------
var _subs: PanelContainer
var _subs_lbl: Label
func _build_subs() -> void:
	var cl := CanvasLayer.new(); cl.layer = 60; add_child(cl)
	_subs = PanelContainer.new(); cl.add_child(_subs)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0, 0, 0, 0.62); sb.set_corner_radius_all(8); sb.content_margin_left = 18; sb.content_margin_right = 18; sb.content_margin_top = 8; sb.content_margin_bottom = 8
	_subs.add_theme_stylebox_override("panel", sb)
	_subs_lbl = Label.new(); _subs_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _subs_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subs_lbl.add_theme_font_size_override("font_size", 22); _subs_lbl.add_theme_color_override("font_color", Color("#fff4d6"))
	_subs_lbl.add_theme_color_override("font_outline_color", Color.BLACK); _subs_lbl.add_theme_constant_override("outline_size", 4)
	_subs.add_child(_subs_lbl); _subs.visible = false; _subs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Snd.subtitle.connect(_on_sub)

func _on_sub(t: String) -> void:
	if t == "" or not bool(Snd.cfg.get("subs", true)): _subs.visible = false; return
	_subs_lbl.text = t
	var vs := get_viewport_rect().size
	var w := minf(900.0, vs.x - 80.0)
	_subs_lbl.custom_minimum_size = Vector2(w - 36.0, 0)
	_subs.size = Vector2(w, 0)
	_subs.visible = true
	await get_tree().process_frame
	_subs.size = Vector2(w, 0); _subs.reset_size()
	_subs.position = Vector2((vs.x - _subs.size.x) / 2.0, vs.y - _subs.size.y - 70.0)

# ---------- геймпад: підказки кнопок (як на Steam Deck) і фокус у вікнах ----------
var pad_mode := false
var _cloud_t := 0
var _pad_bar: PanelContainer
var _pad_lbl: Label
func _build_padbar() -> void:
	var cl := CanvasLayer.new(); cl.layer = 55; add_child(cl)
	_pad_bar = PanelContainer.new(); cl.add_child(_pad_bar)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.05, 0.04, 0.03, 0.78); sb.set_corner_radius_all(6); sb.content_margin_left = 12; sb.content_margin_right = 12; sb.content_margin_top = 4; sb.content_margin_bottom = 4
	_pad_bar.add_theme_stylebox_override("panel", sb)
	_pad_lbl = Label.new(); _pad_lbl.add_theme_font_size_override("font_size", 15); _pad_lbl.add_theme_color_override("font_color", Color("#f2e6c8")); _pad_bar.add_child(_pad_lbl)
	_pad_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; _pad_bar.visible = false

func _modal_open() -> bool:
	if dlg != null and is_instance_valid(dlg): return true
	if menu_pc.is_visible_in_tree() or setup_pc.is_visible_in_tree(): return true
	if battle.visible: return battle.result_panel.visible or battle.book_open()
	if map and is_instance_valid(map) and map.visible:
		return map.panel.visible or map.castle_open() or map.hero_open() or map.shop_open() or map.panels_open() or map.popup_open() or map.overview_open()
	return false

func _pad_tick() -> void:
	if _pad_bar == null: return
	_pad_bar.visible = pad_mode
	if not pad_mode: return
	var t := ""
	if _modal_open(): t = "Ⓐ Вибрати   Ⓑ Назад   ✚ Кнопки   R-стік або палець — гортати   L1/R1 Вкладки"
	elif battle.visible: t = "Ⓐ Дія   Ⓑ Скасувати   Ⓧ Захист   Ⓨ Чекати   L1/R1 Книга заклинань   R2 Вміння загону   L2 Автобій"
	elif map and is_instance_valid(map) and map.visible: t = "Ⓐ Іти   Ⓧ До цілі   Ⓨ Герой   L1 Армія   R1 Навички   L3 Журнал   R3 Порада   ⧉ Карта   ☰ Меню"
	_pad_lbl.text = t
	_pad_bar.reset_size()
	var vs := get_viewport_rect().size
	_pad_bar.position = Vector2((vs.x - _pad_bar.size.x) / 2.0, vs.y - _pad_bar.size.y - 4)
	# фокус на першій кнопці відкритого вікна, щоб ним можна було керувати хрестовиною
	if _modal_open():
		var fo := get_viewport().gui_get_focus_owner()
		if fo == null or not fo.is_visible_in_tree():
			var b := _first_button(_modal_root())
			if b: b.grab_focus()

func _modal_root() -> Node:
	if dlg != null and is_instance_valid(dlg): return dlg
	if battle.visible: return battle.book.pc if battle.book_open() else battle.result_panel
	if map and is_instance_valid(map) and map.visible:
		for c in [map.pop_pc, map.castle_pc, map.hero_pc, map.shop_pc, map.dlg, map.army_pc, map.skills_pc, map.overview]:
			if c != null and is_instance_valid(c) and c is Control and (c as Control).is_visible_in_tree(): return c
		if map.panel.visible: return map.panel
	return self

func _first_button(n: Node) -> BaseButton:
	for c in n.get_children():
		if c is BaseButton and (c as BaseButton).is_visible_in_tree() and not (c as BaseButton).disabled and (c as Control).focus_mode != Control.FOCUS_NONE:
			return c
		var r := _first_button(c)
		if r: return r
	return null

func _pad_back() -> bool:
	if map == null or not is_instance_valid(map) or not map.visible: return false
	if map.hero_open(): map.hero_pc.visible = false; map.refresh(); return true
	if map.shop_open(): map.shop_pc.visible = false; map.refresh(); return true
	if map.overview_open(): map.overview.visible = false; return true
	if map.army_pc != null and map.army_pc.visible: map.army_pc.visible = false; map.refresh(); return true
	if map.skills_pc != null and map.skills_pc.visible: map.skills_pc.visible = false; map.refresh(); return true
	return false

func _crash_note() -> void:
	if not Snd.crashed: return
	Snd.crashed = false
	var d := _dialog()
	d._title("Гра закрилася аварійно")
	d._text("Минулого разу гра завершилася несподівано. Журнал роботи збережено в теці логів (файли godot*.log) — покажіть його розробнику, щоб виправити помилку.\nТека: [b]%s[/b]" % ProjectSettings.globalize_path("user://logs"), 16)
	d._btn("Відкрити теку з логами", func(): OS.shell_open(ProjectSettings.globalize_path("user://logs")))
	d._btn("Гаразд", func(): d.queue_free())

func _dialog() -> Control:
	if dlg and is_instance_valid(dlg): dlg.queue_free()
	dlg = preload("res://scripts/Menus.gd").new(); add_child(dlg)
	return dlg

func _new_game_dialog() -> void:
	var d := _dialog(); d.build_new_game()
	d.chosen.connect(func(x: Dictionary):
		G.slot = 0
		for i in 3:
			if not FileAccess.file_exists(G.SLOTS[i]): G.slot = i; break
		G.hclass = x.cls; G.diff = x.diff; G.hero_id = str(x.get("hero", "ratybor"))
		G.new_game(); _intro())
	d.closed.connect(func(): cont_btn.grab_focus() if not cont_btn.disabled else null)

func _slots_dialog(saving: bool) -> void:
	var d := _dialog(); d.build_slots(saving)
	if not saving:
		d.chosen.connect(func(x: Dictionary): _play(false, int(x.slot)))

func open_settings() -> void:
	var d := _dialog(); d.build_settings()

var _asave_t := 0.0
## Steam Deck: кнопка Steam, сон чи перемикання вікна — одразу зберігаємо
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST]:
		if map and is_instance_valid(map) and map.visible and not map.busy and G.slot >= 0 and OS.get_cmdline_user_args().is_empty():
			G.save(); _asave_t = 0.0
			if Time.get_ticks_msec() - _cloud_t > 20000: _cloud_auto(true)

func _process(delta: float) -> void:
	_menu_tick(delta)
	_pad_tick()
	# час гри іде на карті й у боях пригоди (не в меню і не в тестовому бою)
	if map and is_instance_valid(map) and (map.visible or (battle.visible and map_key != "")) and not (map.menu_paused and map.panel.visible):
		G.play_t += delta
		# автозбереження кожні 3 хвилини на карті (Steam Deck може заснути будь-коли)
		_asave_t += delta
		if _asave_t > 180.0 and map.visible and not map.busy:
			_asave_t = 0.0; G.save()
		if map.visible and not map.busy and bool(Snd.cfg.get("cloud_auto", false)) and Time.get_ticks_msec() - _cloud_t > 180000:
			G.save(); _cloud_auto()

func _make_map() -> void:
	_menu3d(false)
	if map:
		map.set_world(false); map.queue_free()
	map = preload("res://scripts/Map3D.gd").new()
	map.start_battle.connect(_map_battle)
	map.to_menu.connect(func(): G.save(); _show_menu())
	map.want_save.connect(func():
		if G.mode == "rogue": G.save(); map._hint("Кампанію-рогалик збережено.")
		else: _slots_dialog(true))
	map.rogue_ui.connect(func(w): rogue.on_ui(w))
	map.want_settings.connect(open_settings)
	map.game_won.connect(_victory_screen)
	map.travel.connect(func(_l): _make_map.call_deferred())
	add_child(map)
	move_child(map, battle.get_index())
	setup_box.get_parent().get_parent().visible = false; menu_bg.visible = false
	map.visible = true; map.set_world(true)
	Snd.map_music(map.biome)

var _outro_done := false
func _outro() -> void:
	var lines: Array = G.OUTRO3 if G.camp >= 3 else (G.OUTRO2 if G.camp >= 2 else G.OUTRO1)
	_cine = true
	_menu3d(true)
	var ov := ColorRect.new(); ov.color = Color(0, 0, 0, 0.35); ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(ov)
	var lb := Label.new(); lb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lb.add_theme_font_override("font", Db.font(true)); lb.add_theme_font_size_override("font_size", 34); lb.add_theme_color_override("font_color", GOLD); lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ov.add_child(lb)
	var sk := Button.new(); sk.text = "Пропустити"; sk.position = Vector2(1100, 740); sk.custom_minimum_size = Vector2(160, 44); ov.add_child(sk)
	var done := [false]; sk.pressed.connect(func(): done[0] = true)
	Snd.music("victory")
	for ln in lines:
		if done[0]: break
		lb.text = ln; lb.modulate.a = 0.0
		lb.create_tween().tween_property(lb, "modulate:a", 1.0, 0.8)
		var vl := Snd.speak(ln); var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < maxi(3500, int(vl * 1000.0) + 800) and not done[0]:
			if menu_view: menu_view.orbit(get_process_delta_time() * 9.0)
			await get_tree().process_frame
	Snd.hush(); ov.queue_free(); _cine = false; _menu3d(false)
	if map and is_instance_valid(map) and map.cam: map.cam.current = true

func _victory_screen() -> void:
	if not _outro_done and G.ending == "":
		_outro_done = true
		await _outro()
	if G.ending == "":
		var c := _dialog()
		c._title("Повелитель безодні повалений")
		c._text(G.ENDINGS.ask, 18); Snd.speak(G.ENDINGS.ask)
		c._btn("Помилувати", func(): G.ending = "mercy"; G.save(); c.queue_free(); _victory_screen())
		c._btn("Знищити назавжди", func(): G.ending = "destroy"; G.save(); c.queue_free(); _victory_screen())
		return
	var d := _dialog()
	d._title("Королівство врятоване!")
	var good := G.karma >= 4; var bad := G.karma < 0
	var en: String = G.ENDINGS["%s_%s" % [G.ending, "good" if good else ("bad" if bad else "mid")]]
	Snd.speak(en)
	d._text(en + "\n[color=#9c917c](Добрих вчинків: %d. Кінцівка залежить від того, як ви поводилися з людьми у квестах, і від вашого рішення.)[/color]" % G.karma, 16)
	d._text(["Повелителя безодні переможено. Орди відступили", "Крижаного короля переможено. Зима відступила", "Султана-чорнокнижника переможено. Мертві піски заснули"][clampi(G.camp - 1, 0, 2)] + ", і король Ратибор вітає вас як рятівника королівства.\n\n[b]Ваш шлях:[/b] рівень героя %d, клас — %s, складність — %s.\nЧас гри: %s. Перемог у боях: %d, знищено ворогів: %d.\n\nВи можете продовжувати мандрувати землями — вороги й скарби відроджуються." % [G.lvl, G.CLASSES[G.hclass].n, G.DIFF_N[G.diff], G.clock_str(G.play_t), int(G.stats.get("wins", 0)), int(G.stats.get("kills", 0))], 18)
	d._text("[color=#9c917c]Музика й звуки: OpenGameArt і Kenney (CC0). Моделі: KayKit, Quaternius (CC0). Іконки: game-icons.net (CC BY 3.0). Голоси: Piper ukrainian_tts (MIT, датасет CC0).[/color]", 14)
	d._btn("Продовжити мандри", func(): d.queue_free())
	if G.camp < 2:
		d._btn("Кампанія II: Північ (Крижаний король; герой, речі й золото лишаються)", func():
			d.queue_free(); G.start_campaign2(); _intro(true))
	elif G.camp == 2:
		d._btn("Кампанія III: Пустельний султанат (Султан-чорнокнижник; герой, речі й золото лишаються)", func():
			d.queue_free(); G.start_campaign3(); _intro(true))
	d._btn("Нова гра+ (вороги сильніші, кращі трофеї; герой, речі й золото лишаються)", func():
		d.queue_free(); G.new_game_plus(); _make_map())
	Snd.jingle("victory")

func _hero_stats(lv: int) -> void:
	var c: Dictionary = Db.U.captain
	c.sp = 4
	# характеристики героя потроєні
	c.hp = 3 * (150 + 40 * lv); c.a = 3 * (8 + lv); c.d = 3 * (8 + lv); c.dmg = [3 * (12 + 3 * lv), 3 * (18 + 4 * lv)]
	battle.hero_int = 2 + lv
	battle.mana_max = 20 + 4 * (lv - 1) + 2 * battle.hero_int

func _map_battle(key: String, st: Array, title: String) -> void:
	map_key = key
	if map and is_instance_valid(map) and not key.contains("boss"): st = map.diversify(st, key, true)
	_hero_stats(G.lvl)
	battle.hero_int = G.hero_int()
	battle.mana_max = G.mana_max()
	battle.hb = G.battle_bonus()
	if key.begins_with("rg:"):
		# реліквії й тренування забігу кампанії-рогалика
		var rfx: Dictionary = rogue.battle_fx()
		for k in rfx:
			if k == "int": battle.hero_int += int(rfx[k])
			elif k != "goldk": battle.hb[k] = float(battle.hb.get(k, 0.0)) + float(rfx[k])
	G.blessing = 0; G.well_mana = 0   # благословення і мана колодязя діють лише на один бій
	var hs := G.hero_unit_stats()
	var c: Dictionary = Db.U.captain
	c.hp = hs.hp; c.a = hs.a; c.d = hs.d; c.dmg = hs.dmg; c.sp = hs.sp
	map.visible = false; map.set_world(false)
	battle.visible = true; battle.set_world(true)
	battle.ranks = G.ranks()
	G.autosave()
	battle.siege = key.ends_with(":fort")
	battle.siege_def = key.contains(":raid:")
	battle.engines = G.engines.keys() if battle.siege else []
	battle.def_towers = mini(5, 2 + G.bl("dtowers")); battle.def_gate = 1 + G.bl("walls")
	battle.def_garrison = []
	var tg := int(map.R.get("t", 0)) + 1
	if G.bl("garrison") >= 1: battle.def_garrison.append(["xbow", 18 * tg])
	if G.bl("garrison") >= 2: battle.def_garrison.append(["pike", 25 * tg])
	if G.bl("garrison") >= 3: battle.def_garrison.append(["halberd", 12 * tg])
	battle.pet_t = "" if (G.pet.is_empty() or key.begins_with("arena:")) else G.pet_unit()
	battle.map_mode = true
	battle.view.set_banner(G.banner_col(), str(G.banner.get("e", "")))
	battle.pet_n = G.pet_count(); battle.pet_lvl = int(G.pet.get("lvl", 1)) if not G.pet.is_empty() else 1
	battle.fatigue = G.fatigue
	battle.ally_t = ""; battle.ally_n = 0
	var t_ := int(map.R.get("t", 0))
	battle.foe_hero = (t_ + 1) if key.ends_with(":rival") else (8 if key.ends_with(":boss") else (t_ + 1 if key.ends_with(":fort") else 0))
	var wr := randf(); var wth := ""
	var light := 0.5 + 0.5 * cos(fmod(G.play_t / 720.0, 1.0) * TAU)
	if key.contains(":dunr"): wth = ""
	elif light < 0.25: wth = "night"
	elif map.biome == "swamp" and wr < 0.6: wth = "rain"
	elif map.biome == "snow" and wr < 0.6: wth = "snow"
	elif map.biome in ["forest", "dead"] and wr < 0.4: wth = "fog"
	elif wr < 0.12: wth = "rain"
	if map.biome == "desert" and wr < 0.5 and wth == "": wth = "sand"
	battle.weather = wth
	battle.biome = map.biome
	battle.cmd_t = []
	for cc in G.cmd: if cc in G.comps and G.cmd[cc] != "": battle.cmd_t.append(str(G.cmd[cc]))
	battle.foe_name = ""; battle.foe_style = ""
	if key.ends_with(":rival") or key.ends_with(":boss"):
		battle.foe_name = title.split(" — ")[-1].replace("Суперник: ", "")
		battle.foe_style = ["bolt", "slow", "heal"][absi(hash(battle.foe_name)) % 3]
	for a in st: if not str(a[0]).begins_with("rgb_"): G.seen[str(a[0])] = true
	var boss: bool = key.ends_with(":boss") or key.ends_with(":rival")
	Snd.music("boss" if boss else ["battle1", "battle2"][absi(hash(key)) % 2])
	Engine.time_scale = float(Snd.cfg.speed)
	if key.ends_with(":boss"):
		var bt: String = G.BOSS_TAUNT.get(clampi(G.camp, 1, 3), G.BOSS_TAUNT[1])
		if key.begins_with("rg:"): bt = rogue.boss_taunt()
		if Snd.speak(bt) <= 0.0: Snd.say("boss")
		battle.call_deferred("add_log", "[i]«%s»[/i]" % bt, "foe")
	elif key.ends_with(":rival") or key.contains(":wboss") or key.ends_with(":fort"):
		var tt: String = G.TAUNTS[absi(hash(key)) % G.TAUNTS.size()]
		if Snd.speak(tt) <= 0.0: Snd.say("battle_start")
		battle.call_deferred("add_log", "[i]«%s»[/i]" % tt, "foe")
	else:
		Snd.say("battle_start")
	battle.boss_mode = (["abyss", "abyss", "ice", "sand"][clampi(G.camp, 0, 3)]) if key.ends_with(":boss") else ("wild" if key.contains(":wboss") and not key.contains(":night") else "")
	if key.begins_with("rg:") and key.ends_with(":boss"): battle.boss_mode = rogue.boss_mode()
	battle.deploy_on = false   # розстановку військ перед боєм вимкнено
	battle.start(G.army, st, title)
	if "--botplay" in OS.get_cmdline_user_args(): battle._set_auto(true); Engine.time_scale = 8.0
	Db.apply_biome(battle.view, map.biome)

const GOLD := Color("#e8c77a")
const INK := Color("#eadfc6")

static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = Db.font(false)
	th.default_font_size = 19
	th.set_color("font_color", "Label", INK)
	th.set_color("default_color", "RichTextLabel", INK)
	th.set_font("bold_font", "RichTextLabel", Db.font(true))
	var tx := func(n: String, m: int) -> StyleBoxTexture:
		var sb := StyleBoxTexture.new(); sb.texture = Db.tex(n)
		sb.texture_margin_left = m; sb.texture_margin_right = m; sb.texture_margin_top = m; sb.texture_margin_bottom = m
		sb.content_margin_left = 16; sb.content_margin_right = 16; sb.content_margin_top = 7; sb.content_margin_bottom = 7
		return sb
	var focus := StyleBoxFlat.new(); focus.draw_center = false; focus.border_color = Color("#ffe27a"); focus.set_border_width_all(2)
	for ty in ["Button", "OptionButton"]:
		th.set_stylebox("normal", ty, tx.call("dbtn", 8))
		th.set_stylebox("hover", ty, tx.call("dbtn_hover", 8))
		th.set_stylebox("pressed", ty, tx.call("dbtn_pressed", 8))
		th.set_stylebox("hover_pressed", ty, tx.call("dbtn_pressed", 8))
		th.set_stylebox("disabled", ty, tx.call("dbtn_disabled", 8))
		th.set_stylebox("focus", ty, focus)
		th.set_font("font", ty, Db.font(false))
		th.set_color("font_color", ty, GOLD)
		th.set_color("font_hover_color", ty, Color("#fff0c8"))
		th.set_color("font_pressed_color", ty, Color.WHITE)
		th.set_color("font_hover_pressed_color", ty, Color.WHITE)
		th.set_color("font_disabled_color", ty, Color("#7d776c"))
	th.set_stylebox("normal", "LineEdit", tx.call("dbtn", 8))
	th.set_color("font_color", "LineEdit", GOLD)
	var pn: StyleBoxTexture = tx.call("panel_dark", 12)
	pn.content_margin_left = 22; pn.content_margin_right = 22; pn.content_margin_top = 16; pn.content_margin_bottom = 16
	th.set_stylebox("panel", "PanelContainer", pn)
	th.set_stylebox("panel", "PopupMenu", tx.call("tip", 6))
	th.set_color("font_color", "PopupMenu", INK); th.set_color("font_hover_color", "PopupMenu", GOLD)
	th.set_stylebox("hover", "PopupMenu", tx.call("dbtn_pressed", 8))
	th.set_stylebox("panel", "TooltipPanel", tx.call("tip", 6))
	th.set_color("font_color", "TooltipLabel", INK)
	return th

func _build_setup() -> void:
	var bg := TextureRect.new(); bg.texture = Db.tex("bg_menu"); menu_bg = bg
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new()
	add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_menu(cc)
	var pc := PanelContainer.new(); cc.add_child(pc); setup_pc = pc
	setup_box = VBoxContainer.new()
	setup_box.custom_minimum_size = Vector2(760, 0)
	setup_box.add_theme_constant_override("separation", 10)
	pc.add_child(setup_box)
	var t := Label.new(); t.text = "Звитяга: Шлях Героя"
	t.add_theme_font_override("font", Db.font(true))
	t.add_theme_font_size_override("font_size", 46)
	t.add_theme_color_override("font_color", GOLD)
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
	var back := Button.new(); back.text = "Назад"; back.custom_minimum_size = Vector2(0, 44); back.pressed.connect(_show_menu); setup_box.add_child(back)
	var help := Label.new()
	help.text = "Камера: Q/E або середня кнопка миші — обертати, коліщатко — наближати, правий стік на геймпаді. Миша: ліва кнопка — хід, атака, вибір; права — скасувати заклинання; наведення показує характеристики. Клавіатура: стрілки — курсор, Enter/пробіл — дія, D — захист, W — чекати, A — автобій, B — книга заклинань, 1–6 — швидкі заклинання, Esc — скасувати, F11 або Alt+Enter — повний екран. Геймпад: хрестовина — курсор, A — дія, B — скасувати, X — захист, Y — чекати, LB/RB — книга заклинань, LT/RT — автобій. F11 — повний екран."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 15)
	setup_box.add_child(help)
	_fill_groups()
	go.grab_focus()
	if "--autotest" in OS.get_cmdline_user_args():
		_autotest.call_deferred()
	if "--shot" in OS.get_cmdline_user_args():
		_shot.call_deferred()
	if "--lineup" in OS.get_cmdline_user_args():
		_lineup.call_deferred()
	if "--pathtest" in OS.get_cmdline_user_args():
		_pathtest.call_deferred()
	if "--qshot" in OS.get_cmdline_user_args():
		_qshot.call_deferred()
	if "--popshot" in OS.get_cmdline_user_args():
		_popshot.call_deferred()
	if "--skshot" in OS.get_cmdline_user_args():
		_skshot.call_deferred()
	if "--ovshot" in OS.get_cmdline_user_args():
		_ovshot.call_deferred()
	if "--tipshot" in OS.get_cmdline_user_args():
		_tipshot.call_deferred()
	if "--beastshot" in OS.get_cmdline_user_args():
		_beastshot.call_deferred()
	if "--resptest" in OS.get_cmdline_user_args():
		_resptest.call_deferred()
	if "--landshot" in OS.get_cmdline_user_args():
		_landshot.call_deferred()
	if "--mapshot" in OS.get_cmdline_user_args():
		_mapshot.call_deferred()
	if "--newshot" in OS.get_cmdline_user_args():
		_newshot.call_deferred()
	if "--newshot2" in OS.get_cmdline_user_args():
		_newshot2.call_deferred()
	if "--balance" in OS.get_cmdline_user_args():
		_balance.call_deferred()
	if "--siegetest" in OS.get_cmdline_user_args():
		_siegetest.call_deferred()
	if "--botplay" in OS.get_cmdline_user_args():
		_botplay.call_deferred()
	if OS.has_feature("web") and str(JavaScriptBridge.eval("location.search", true)).contains("zvtest"):
		_webtest.call_deferred()
	if "--vocheck" in OS.get_cmdline_user_args():
		G.hero_id = "zoryana"
		print("VOCHECK intro ", Snd.speak(G.INTRO1[0]), " tip ", ResourceLoader.exists(Snd.vpath("x")), " hero ", ResourceLoader.exists("res://assets/audio/voice/tts/hero_f/chest_1.ogg"))
		get_tree().quit(); return
	if "--dumpvoice" in OS.get_cmdline_user_args():
		var f := FileAccess.open(OS.get_environment("ZV_DUMP"), FileAccess.WRITE)
		f.store_string(JSON.stringify(G.voice_lines(), " ")); f.close()
		print("VOICE LINES ", G.voice_lines().size()); get_tree().quit(); return
	if "--bridgeshot" in OS.get_cmdline_user_args():
		_bridgeshot.call_deferred()
	if "--castleshot" in OS.get_cmdline_user_args():
		_castleshot.call_deferred()
	if "--padshot" in OS.get_cmdline_user_args():
		_padshot.call_deferred()
	if "--deploytest" in OS.get_cmdline_user_args():
		_deploytest.call_deferred()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bohtest="): _bohtest.call_deferred(int(a.split("=")[1]))
	if "--speedtest" in OS.get_cmdline_user_args(): _speedtest.call_deferred()
	if "--dpadtest" in OS.get_cmdline_user_args(): _dpadtest.call_deferred()
	if "--treetest" in OS.get_cmdline_user_args(): _treetest.call_deferred()
	if "--gobshot" in OS.get_cmdline_user_args(): _gobshot.call_deferred()
	if "--mixtest" in OS.get_cmdline_user_args(): _mixtest.call_deferred()
	if "--roguetest" in OS.get_cmdline_user_args(): _roguetest.call_deferred()
	if "--hubwalk" in OS.get_cmdline_user_args(): _hubwalk.call_deferred()
	if "--markettest" in OS.get_cmdline_user_args(): _markettest.call_deferred()
	if "--minetest" in OS.get_cmdline_user_args(): _minetest.call_deferred()
	if "--questtest" in OS.get_cmdline_user_args(): _questtest.call_deferred()
	if "--necrotest" in OS.get_cmdline_user_args(): _necrotest.call_deferred()
	if "--evonew" in OS.get_cmdline_user_args(): _evonew.call_deferred()
	if "--evomarket" in OS.get_cmdline_user_args(): _evomarket.call_deferred()
	if "--bossfight" in OS.get_cmdline_user_args(): _bossfight.call_deferred()
	if "--bosstest" in OS.get_cmdline_user_args(): _bosstest.call_deferred()
	if "--arttest" in OS.get_cmdline_user_args(): _arttest.call_deferred()
	if "--pettest" in OS.get_cmdline_user_args(): _pettest.call_deferred()
	if "--allmarket" in OS.get_cmdline_user_args(): _allmarket.call_deferred()
	if "--dragontest" in OS.get_cmdline_user_args(): _dragontest.call_deferred()
	if "--booktest" in OS.get_cmdline_user_args(): _booktest.call_deferred()
	if "--startstress" in OS.get_cmdline_user_args(): _startstress.call_deferred()
	for a2 in OS.get_cmdline_user_args():
		if a2.begins_with("--runtest="): _runtest.call_deferred(a2.split("=")[1])
	if "--combotest" in OS.get_cmdline_user_args(): _combotest.call_deferred()
	if "--menushot" in OS.get_cmdline_user_args():
		(func(): await get_tree().create_timer(3.0).timeout; await _snap("menu_logo"); get_tree().quit()).call_deferred()
	if "--evoshot" in OS.get_cmdline_user_args():
		_evoshot.call_deferred()
	if "--prodshot" in OS.get_cmdline_user_args():
		_prodshot.call_deferred()
	if "--runeshot" in OS.get_cmdline_user_args():
		_runeshot.call_deferred()
	if "--heroshot" in OS.get_cmdline_user_args():
		_heroshot.call_deferred()
	if "--itemtest" in OS.get_cmdline_user_args():
		_itemtest.call_deferred()
	if "--featshot" in OS.get_cmdline_user_args():
		_featshot.call_deferred()
	if "--radialtest" in OS.get_cmdline_user_args():
		_radialtest.call_deferred()
	if "--artshot" in OS.get_cmdline_user_args():
		_artshot.call_deferred()
	if "--deckpanels" in OS.get_cmdline_user_args():
		_deckpanels.call_deferred()
	if "--decktest" in OS.get_cmdline_user_args():
		_decktest.call_deferred()
	if "--achshot" in OS.get_cmdline_user_args():
		_achshot.call_deferred()
	if "--petshot" in OS.get_cmdline_user_args():
		_petshot.call_deferred()
	if "--padmap" in OS.get_cmdline_user_args():
		_padmap.call_deferred()
	if "--newshot12" in OS.get_cmdline_user_args():
		_newshot12.call_deferred()
	if "--newshot11" in OS.get_cmdline_user_args():
		_newshot11.call_deferred()
	if "--newshot10" in OS.get_cmdline_user_args():
		_newshot10.call_deferred()
	if "--newshot9" in OS.get_cmdline_user_args():
		_newshot9.call_deferred()
	if "--newshot8" in OS.get_cmdline_user_args():
		_newshot8.call_deferred()
	if "--newshot7" in OS.get_cmdline_user_args():
		_newshot7.call_deferred()
	if "--newshot6" in OS.get_cmdline_user_args():
		_newshot6.call_deferred()
	if "--newshot5" in OS.get_cmdline_user_args():
		_newshot5.call_deferred()
	if "--newshot4" in OS.get_cmdline_user_args():
		_newshot4.call_deferred()
	if "--newshot3" in OS.get_cmdline_user_args():
		_newshot3.call_deferred()

func _snap(n: String) -> void:
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_%s.png" % n)

## тест балансу: типова армія для кожної землі проти її ворогів (автобій)
var _bal_rows := []
func _balance() -> void:
	print("BAL start")
	await get_tree().process_frame
	G.new_game(); G.diff = 1
	setup_box.get_parent().get_parent().visible = false; menu_bg.visible = false
	battle.visible = true; battle.set_world(true)
	Engine.time_scale = 8.0
	var only := []
	for a in OS.get_cmdline_user_args(): if a.begins_with("--lands="): for x in a.substr(8).split(","): only.append(int(x))
	var lands := only if only.size() > 0 else [0, 2, 4, 7, 10, 13, 16, 19, 22, 25, 28, 31, 34]
	for l in lands:
		var R: Dictionary = Db.REGS[l]
		var t := int(R.get("t", 0))
		G.land = l; G.lvl = 1 + int(1.6 * t); G.lead = 100 + 120 * (G.lvl - 1)
		G.sk = {}; G.eq = {}
		var lt := G.lead_total()
		var shop: Array = R.get("shop", []).duplicate()
		shop.sort_custom(func(a, b): return int(Db.U[a].price) > int(Db.U[b].price))
		G.army = []
		for u in shop.slice(0, 5): G.army.append([u, maxi(1, int(lt / maxi(1, int(Db.U[u].lead))))])
		var line := "BAL land %d (t%d, lvl %d, %s):" % [l, t, G.lvl, R.name]
		for gk in R.groups:
			var st: Array = G.scale_st(R.groups[gk].st)
			_hero_stats(G.lvl); battle.hero_int = G.hero_int(); battle.mana_max = G.mana_max(); battle.hb = G.battle_bonus(); battle.ranks = {}
			battle.weather = ""; battle.foe_hero = 0; battle.siege = false
			setup_box.get_parent().get_parent().visible = false; menu_bg.visible = false
			battle.visible = true; battle.set_world(true)
			battle.start(G.army, st, "bal")
			await get_tree().process_frame
			battle._set_auto(true)
			var res = await battle.finished
			print("  fight ", gk, " ", res, " r", battle.round_n)
			var lost := 0; var tot := 0
			for a in G.army: tot += int(Db.U[a[0]].hp) * int(a[1])
			var ls: Dictionary = battle.losses()
			for k in ls: lost += int(Db.U[k].hp) * int(ls[k])
			var lp := roundi(100.0 * lost / maxi(1, tot))
			line += "  %s=%s/%d%%" % [gk, str(res).substr(0, 1), lp]
			_bal_rows.append([R.name, str(R.groups[gk].n), str(res), lp])
		print(line)
	if OS.get_environment("ZV_BAL_OUT") != "":
		var out := ["Звіт про баланс «Звитяги» (%s)" % Time.get_datetime_string_from_system().substr(0, 16), "Типова армія з крамниці замку проти кожного загону землі (автобій).", ""]
		var hard := []; var easy := []
		for r in _bal_rows:
			var verdict := "нормально"
			if r[2] != "win" or int(r[3]) > 60: verdict = "ЗАСИЛЬНИЙ"; hard.append("%s — %s" % [r[0], r[1]])
			elif int(r[3]) < 8: verdict = "заслабкий"; easy.append("%s — %s" % [r[0], r[1]])
			out.append("%-22s %-28s %-5s втрати %3d%%  %s" % [r[0], r[1], "перемога" if r[2] == "win" else "поразка", int(r[3]), verdict])
		out.append(""); out.append("Засильні вороги (%d): %s" % [hard.size(), ", ".join(hard) if hard.size() else "немає"])
		out.append("Заслабкі вороги (%d): %s" % [easy.size(), ", ".join(easy) if easy.size() else "немає"])
		var bf := FileAccess.open(OS.get_environment("ZV_BAL_OUT"), FileAccess.WRITE)
		if bf: bf.store_string("\n".join(out)); bf.close()
	get_tree().quit()

func _siegetest() -> void:
	await get_tree().process_frame
	Engine.time_scale = 8.0
	G.slot = 1; G.new_game(); G.lvl = 20; G.lead = 3000; G.gold = 0
	G.army = [["knight", 60], ["griffin", 30], ["archer", 120], ["priest", 40], ["paladin", 20]]
	G.land = 2; G.visited[2] = true
	_make_map()
	await get_tree().create_timer(1.0).timeout
	var fv := Vector2i(-1, -1)
	for v in map.objs: if map.objs[v].kind == "fort": fv = v
	var o: Dictionary = map.objs[fv]
	map.start_battle.emit(o.key, o.st, "облога")
	await get_tree().process_frame
	battle._set_auto(true)
	var res = await battle.finished
	await get_tree().create_timer(1.0).timeout
	print("SIEGE ", res, " forts ", G.forts, " gold ", G.gold, " bag ", G.bag.size(), " fortobj ", map.objs.get(fv, {}).get("kind", "-"))
	G.play_t += 700.0; map._world_tick()
	print("INCOME gold ", G.gold)
	get_tree().quit()

# ---------- бот-тестер: сам проходить гру й шукає застрягання ----------
var _bot_log := []
var _bot_st := 0
var _bot_wait := 0.0
func _blog(t: String) -> void:
	var line := "[%5ds] %s" % [int(Time.get_ticks_msec() / 1000), t]
	print("BOT ", line); _bot_log.append(line)

func _bot_power(st: Array) -> float:
	return map._power(st)

func _botplay() -> void:
	await get_tree().create_timer(0.3).timeout
	var max_min := float(OS.get_environment("ZV_BOT_MIN")) if OS.get_environment("ZV_BOT_MIN") != "" else 20.0
	G.slot = 2; G.new_game(); G.diff = 1; G.tut = {"start": true}
	Snd.cfg.fastwalk = true; Snd.cfg.tips = false
	_make_map(); await get_tree().create_timer(1.5).timeout
	Engine.time_scale = 4.0
	var t_end := Time.get_ticks_msec() + int(max_min * 60000.0)
	var idle := 0; var last_sig := ""; var lands := {}; var battles := 0; var wins := 0
	_blog("старт: земля %d, армія %s" % [G.land, str(G.army)])
	while Time.get_ticks_msec() < t_end:
		await get_tree().create_timer(0.25).timeout
		if OS.get_environment("ZV_BOT_DBG") != "": print("BOTTICK bv ", battle.visible, " mv ", map.visible if map else null, " busy ", map.busy if map else null, " key ", map_key)
		if battle.visible:
			continue
		if map == null or not is_instance_valid(map) or not map.visible:
			continue
		# закрити все, що заважає
		if map.panel.visible: map._hide_panel()
		if map.popup_open(): map._pop_queue.clear(); map.pop_pc.visible = false
		if map.castle_open(): map.close_castle()
		if map.dlg and is_instance_valid(map.dlg): map.dlg.queue_free()
		if map.busy: continue
		if Time.get_ticks_msec() - _bot_st > 60000:
			_bot_st = Time.get_ticks_msec(); _blog("стан: земля %d, рівень %d, золото %d, боїв %d (перемог %d), зачищено %d" % [G.land, G.lvl, G.gold, battles, wins, G.done.size()])
		if G.sp + G.hsp > 0: _bot_skills()
		if not lands.has(G.land):
			lands[G.land] = true
			_blog("ЗЕМЛЯ %d «%s» · рівень %d · сила армії %d · золото %d · боїв %d (перемог %d)" % [G.land, Db.REGS[G.land].name, G.lvl, int(_bot_power(G.army)), G.gold, battles, wins])
		var sig := "%d|%d|%d|%d|%s" % [G.land, G.done.size(), G.gold, G.lvl, str(map.hero_pos)]
		if sig == last_sig: idle += 1
		else: idle = 0; last_sig = sig
		if idle > 60:
			# спершу дочекатися відродження ворогів і скринь (до 35 хв часу гри), лише потім — застряг
			var soon := 1e9
			for v in map.objs:
				var o: Dictionary = map.objs[v]
				if o.has("key") and G.done.has(o.key):
					var r: int = map.resp_of(o)
					if r > 0: soon = minf(soon, G.time_left(o.key, r))
			if soon < 35 * 60 and _bot_wait < 35 * 60:
				if idle == 61: _blog("чекаю відродження ворогів (~%s часу гри)" % G.clock_str(soon))
				_bot_wait += 0.25 * Engine.time_scale; idle = 61
				Engine.time_scale = 8.0
				continue
			_blog("ЗАСТРЯГ на землі %d біля %s: немає доступних цілей і шляху далі (рівень %d, сила %d)" % [G.land, str(map.hero_pos), G.lvl, int(_bot_power(G.army))]); break
		if idle == 0: _bot_wait = 0.0
		var act := _bot_pick()
		if OS.get_environment("ZV_BOT_DBG") != "": print("BOTDBG ", act, " hero ", map.hero_pos, " busy ", map.busy)
		match act[0]:
			"go":
				map.go_to(act[1])
			"fight":
				var o: Dictionary = map.objs[act[1]]
				var nb := _bot_adj(act[1])
				if nb.x > -999 and nb != map.hero_pos:
					map.go_to(nb); continue
				battles += 1
				var g: Dictionary = map.foe_group(o)
				var key: String = o.key
				map.start_battle.emit(key, g.st, "бот")
				while battle.visible or map_key != "": await get_tree().create_timer(0.3).timeout
				Engine.time_scale = 4.0
				if G.done.has(key): wins += 1
				else: _blog("поразка/відступ: %s (%s) на землі %d, рівень %d" % [o.get("qname", key), str(g.st), G.land, G.lvl])
			"castle":
				var nb2 := _bot_adj(map.castle)
				if nb2 != map.hero_pos and nb2.x > -999: map.go_to(nb2); continue
				map.open_castle(); await get_tree().create_timer(0.3).timeout
				if map.castle_open(): map.buy_max(); map.close_castle()
				idle += 6
			"portal":
				var to: int = map.objs[act[1]].to
				var nb3 := _bot_adj(act[1])
				if nb3 != map.hero_pos and nb3.x > -999: map.go_to(nb3); continue
				G.from_land = G.land; G.land = to; G.save(); map.travel.emit(to)
				await get_tree().create_timer(1.5).timeout
			"wait":
				pass
		if G.won or G.ending != "":
			_blog("ГРУ ПРОЙДЕНО!"); break
	Engine.time_scale = 1.0
	_blog("ПІДСУМОК: земель відвідано %d, остання %d, рівень %d, боїв %d, перемог %d, час гри %s" % [lands.size(), G.land, G.lvl, battles, wins, G.clock_str(G.play_t)])
	var outp := OS.get_environment("ZV_BOT_OUT") if OS.get_environment("ZV_BOT_OUT") != "" else "user://bot_report.txt"
	var f := FileAccess.open(outp, FileAccess.WRITE)
	if f: f.store_string("\n".join(_bot_log)); f.close()
	get_tree().quit()

func _bot_adj(v: Vector2i) -> Vector2i:
	var best := Vector2i(-999, -999); var bd := 1 << 30
	for i in 6:
		var n: Vector2i = map.nbr(v, i)
		if n == map.hero_pos: return n
		if not map.passable(n) or (map.objs.has(n) and not G.done.has(map.objs[n].get("key", "~"))): continue
		var p: Array = map.find_path(map.hero_pos, n)
		if p.size() > 0 and p.size() < bd: bd = p.size(); best = n
	return best

func _bot_skills() -> void:
	for pass_i in 3:
		for sk in G.SK:
			if G.sp + G.hsp <= 0: return
			G.sk_learn(str(sk.id))

func _bot_pick() -> Array:
	var my := maxf(1.0, _bot_power(G.army))
	var best := []; var bd := 1e9
	var guard := []; var portals := []
	for v in map.objs:
		var o: Dictionary = map.objs[v]
		if o.has("key") and G.done.has(o.key): continue
		if o.kind in ["chest", "flag", "art"]:
			var p: Array = map.find_path(map.hero_pos, v)
			if p.size() > 0 and p.size() < bd: bd = p.size(); best = ["go", v]
		elif o.kind == "foe" and map.quest_active(o) and not o.get("boss", false):
			var r := _bot_power(map.foe_group(o).st) / my
			if o.get("guard", false): guard = [v, r]; continue
			if r < 0.75:
				var nb := _bot_adj(v)
				if nb.x > -999:
					var d := float(map.find_path(map.hero_pos, nb).size()) + 2.0
					if d < bd: bd = d; best = ["fight", v]
		elif o.kind == "portal":
			portals.append(v)
	if not best.is_empty(): return best
	if not guard.is_empty() and guard[1] < 1.15 and _bot_adj(guard[0]).x > -999: return ["fight", guard[0]]
	var guard_dead := guard.is_empty()
	if guard_dead and portals.size() > 0:
		portals.sort_custom(func(a, b): return (1 if G.visited.has(map.objs[a].to) else 0) * 100 + int(Db.REGS[map.objs[a].to].lvl) < (1 if G.visited.has(map.objs[b].to) else 0) * 100 + int(Db.REGS[map.objs[b].to].lvl))
		for pv in portals:
			if _bot_adj(pv).x > -999: return ["portal", pv]
	if G.gold > 300: return ["castle", map.castle]
	# бос останньої землі
	for v in map.objs:
		var o2: Dictionary = map.objs[v]
		if o2.kind == "foe" and o2.get("boss", false) and not G.done.has(o2.key) and _bot_adj(v).x > -999 and _bot_power(map.foe_group(o2).st) / my < 1.1: return ["fight", v]
	return ["wait"]

func _webtest() -> void:
	await get_tree().create_timer(1.0).timeout
	G.slot = 1; G.new_game(); G.tut = {"start": true, "story0": true}
	_make_map(); await get_tree().create_timer(3.0).timeout
	map._hide_panel()
	print("WEBTEST map ready, world children ", map.world.get_child_count())

func _bridgeshot() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game()
	var li := int(OS.get_environment("ZV_LAND")) if OS.get_environment("ZV_LAND") != "" else 6
	G.land = li; _make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel(); map.reveal_all()
	print("BRIDGES ", map.cross)
	var k := 0
	for v in map.cross.keys().slice(0, 3):
		map.hero_pos = v + Vector2i(-1, 0); map.hero.position = map.hex_pos(map.hero_pos); map.dist = 9.0
		await get_tree().create_timer(1.5).timeout
		await _snap("b_bridge%d" % k); k += 1
	get_tree().quit()

func _castleshot() -> void:
	await get_tree().create_timer(0.3).timeout
	Snd.cfg.bigfont = true; Snd.changed.emit()
	G.slot = 1; G.new_game(); G.gold = 1437; G.army = [["archer", 37], ["sword", 18], ["knight", 5], ["priest", 8], ["moonarcher", 7], ["bonedragon", 1]]
	G.land = 0; _make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.open_castle(); await get_tree().create_timer(0.5).timeout
	print("CASTLE size ", map.castle_pc.size, " pos ", map.castle_pc.position)
	await _snap("c_castle"); Snd.cfg.bigfont = false; get_tree().quit()

func _mev(pos: Vector2, pressed: int) -> void:
	# pressed: 1 — натиснути, 0 — відпустити, -1 — рух із затиснутою кнопкою
	if pressed == -1:
		var mm := InputEventMouseMotion.new(); mm.position = pos; mm.global_position = pos; mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		mm.relative = pos - _mlast; _mlast = pos; Input.parse_input_event(mm)
	else:
		var mb := InputEventMouseButton.new(); mb.button_index = MOUSE_BUTTON_LEFT; mb.pressed = pressed == 1; mb.position = pos; mb.global_position = pos
		_mlast = pos; Input.parse_input_event(mb)
	await get_tree().process_frame; await get_tree().process_frame
var _mlast := Vector2.ZERO

## тест Steam Deck: гортання пальцем журналу без випадкових натискань, правий стік, L1/R1
func _decktest() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0
	for i in 12: G.add_quest_spawn(0, {"key": "q:t%d" % i, "st": [["wolf", 8]], "resp": 120, "name": "Тест %d" % i})
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.open_journal("m"); await get_tree().create_timer(0.6).timeout
	var sc: ScrollContainer = null
	for n in map.dlg.find_children("*", "ScrollContainer", true, false): sc = n; break
	var y0 := sc.scroll_vertical
	var r := sc.get_global_rect(); var p := r.position + Vector2(r.size.x * 0.4, r.size.y * 0.8)
	var fired := [false]
	for b in sc.find_children("*", "Button", true, false): (b as Button).pressed.connect(func(): fired[0] = true)
	# тягнемо пальцем угору, починаючи на кнопці титулу чи рядку
	await _mev(p, 1)
	for k in 10: await _mev(p - Vector2(0, 30 * (k + 1)), -1)
	await _mev(p - Vector2(0, 300), 0)
	await get_tree().create_timer(0.3).timeout
	print("DECK drag scroll %d -> %d %s, button fired: %s" % [y0, sc.scroll_vertical, "OK" if sc.scroll_vertical > y0 + 100 else "BAD", "BAD" if fired[0] else "OK"])
	# правий стік
	var y1 := sc.scroll_vertical
	var ev := InputEventJoypadMotion.new(); ev.axis = JOY_AXIS_RIGHT_Y; ev.axis_value = -1.0; ev.device = 0; Input.parse_input_event(ev)
	await get_tree().create_timer(0.4).timeout
	ev = InputEventJoypadMotion.new(); ev.axis = JOY_AXIS_RIGHT_Y; ev.axis_value = 0.0; ev.device = 0; Input.parse_input_event(ev)
	print("DECK stick (joypads %s) %d -> %d" % [Input.get_connected_joypads(), y1, sc.scroll_vertical])
	# короткий дотик — кнопка натискається як звичайно
	var tb: Button = null
	for b in map.dlg.find_children("*", "Button", true, false): if (b as Button).text == "Статистика": tb = b
	var c := tb.get_global_rect().get_center()
	await _mev(c + Vector2(1, 0), -1); await _mev(c, 1); await _mev(c, 0)
	await get_tree().create_timer(0.5).timeout
	await _snap("deck_tap")
	# L1/R1 — вкладки
	_pjb(JOY_BUTTON_RIGHT_SHOULDER, true); await get_tree().create_timer(0.1).timeout; _pjb(JOY_BUTTON_RIGHT_SHOULDER, false)
	await get_tree().create_timer(0.6).timeout
	var cur := ""
	for n in get_tree().get_nodes_in_group("zv_tabs"):
		if (n as Control).is_visible_in_tree():
			for b in n.get_children(): if b is BaseButton and (b as BaseButton).button_pressed: cur = b.text
	print("DECK tab after R1: ", cur)
	await _snap("deck_tab")
	get_tree().quit()

func _deploytest() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; Snd.cfg.deploy = true
	G.army = [["sword", 20], ["archer", 20], ["knight", 5], ["xbow", 10], ["priest", 8]]
	G.formation = {"archer": [2, 3], "sword": [0, 1]}   # стара запам'ятована розстановка — не має застосовуватися
	G.ftemplates = [{"archer": [2, 0]}]
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.start_battle.emit("x:test", [["wolf", 10]], "test"); await get_tree().create_timer(3.0).timeout
	var pos := []
	for u in battle.units:
		if u.side == "me": pos.append("%s(%d,%d)%s" % [u.t, u.c, u.r, " стрілець" if u.shots > 0 else ""])
	var ok := true
	for u in battle.units:
		if u.side == "me" and u.t != "captain" and not u.pet:
			if (u.shots > 0) != (u.c == 0): ok = false
	print("DEPLOY ", pos)
	print("DEPLOY ranged-back: ", "OK" if ok else "BAD", " · templates visible: ", battle.b_tpl.visible or battle.b_tpl_save.visible, " · deploying: ", battle.deploying)
	if not battle.deploying: battle._start_deploy()
	await get_tree().create_timer(0.3).timeout
	print("DEPLOY in deploy phase — templates visible: ", battle.b_tpl.visible or battle.b_tpl_save.visible)
	await _snap("deploy")
	get_tree().quit()

# тестовий бій за Богдану: перевірка «Клича ватажка» на 1, 7, 11 раундах
func _bohtest(n: int) -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; Snd.cfg.deploy = false; G.hero_id = "bohdana"; G.lvl = 3 + 3 * n
	var armies := [[["sword", 25], ["archer", 25], ["knight", 6]], [["archer", 30], ["xbow", 12], ["sword", 20]], [["knight", 10], ["priest", 10], ["sword", 30]], [["sword", 60], ["priest", 25], ["knight", 15]]]
	var foes := [[["wolf", 20], ["xbow", 12]], [["orc", 15], ["archer", 25], ["wolf", 10]], [["skeleton", 40], ["xbow", 15], ["orc", 10]], [["orc", 70], ["skeleton", 150], ["wolf", 60], ["orc", 50]]]
	G.army = armies[n]
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	var fz: Array = foes[n].filter(func(f): return Db.U.has(f[0]))
	map.start_battle.emit("x:test", fz, "Тест Богдани %d" % (n + 1)); await get_tree().create_timer(1.5).timeout
	var ini0 := []
	for u in battle.units: if u.side == "me": ini0.append("%s ініц.%d(+%d)" % [u.t, battle.ini(u), u.b_i])
	print("BOH%d інт %d · %s" % [n + 1, battle.hero_int, ", ".join(ini0)])
	await _snap("boh%d_start" % (n + 1))
	Engine.time_scale = 4.0; battle._set_auto(true)
	var t := 0.0
	while battle.over == "" and t < 900.0:
		await get_tree().create_timer(1.0).timeout; t += 4.0
	var lines := []
	for l in battle.log_box.get_parsed_text().split("\n"):
		if "Клич" in l or "Блискавка ватажка" in l or "Ініціатива" in l or "— Раунд" in l: lines.append(l)
	print("BOH%d результат: %s · раундів %d" % [n + 1, battle.over, battle.round_n])
	for l in lines: if not ("— Раунд" in l) or ("7" in l or "11" in l or "12" in l): print("BOH%d   %s" % [n + 1, l])
	get_tree().quit()

# кнопка швидкості: чи доходить дотик/клік до неї (великий інтерфейс Steam Deck)
func _speedtest() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; Snd.cfg.bigui = true; Snd.cfg.speed = 1.0; Snd.changed.emit()
	G.army = [["sword", 20], ["archer", 20]]
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.start_battle.emit("x:test", [["wolf", 10]], "test"); await get_tree().create_timer(2.5).timeout
	var b: Button = battle.b_speed
	var p: Vector2 = b.get_global_rect().get_center()
	Input.warp_mouse(p); await get_tree().process_frame; await get_tree().process_frame
	var hv := get_viewport().gui_get_hovered_control()
	print("SPEED rect ", b.get_global_rect(), " visible ", b.is_visible_in_tree(), " hovered: ", hv, " ", hv.get_path() if hv else "")
	for pr in [true, false]:
		var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pr; ev.position = p; ev.global_position = p
		Input.parse_input_event(ev); await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	print("SPEED after click: ", Snd.cfg.speed, " time_scale ", Engine.time_scale, " text ", b.text)
	var jb := InputEventJoypadButton.new(); jb.button_index = JOY_BUTTON_BACK; jb.pressed = true
	Input.parse_input_event(jb); await get_tree().process_frame
	print("SPEED after View button: ", Snd.cfg.speed, " · deploying: ", battle.deploying, " · deploy_on: ", battle.deploy_on)
	await _snap("speed")
	get_tree().quit()

# хрестовина на карті: герой іде одразу; заодно знімок якості «Ультра»
func _dpadtest() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; Snd.cfg.quality = 3; Snd.cfg.shadows = true; Snd.apply(); Snd.changed.emit()
	_make_map(); await get_tree().create_timer(2.5).timeout; map._hide_panel()
	var p0: Vector2i = map.hero_pos
	for k in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP]:
		var jb := InputEventJoypadButton.new(); jb.button_index = k; jb.pressed = true; Input.parse_input_event(jb)
		await get_tree().create_timer(1.6).timeout
		jb = InputEventJoypadButton.new(); jb.button_index = k; jb.pressed = false; Input.parse_input_event(jb)
		await get_tree().create_timer(1.2).timeout
		print("DPAD ", k, ": ", p0, " -> ", map.hero_pos); p0 = map.hero_pos
	print("DPAD msaa ", get_viewport().msaa_3d)
	await _snap("ultra_map")
	get_tree().quit()

# дерево бойової навички, зорі, хмара (без прогону боїв)
func _treetest() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; G.hero_id = "zoryana"; G.lvl = 22
	print("TREE bs_pts ", G.bs_pts(), " stars ", G.stars_total(), " atk0 ", G.bonus().atk, " lead0 ", G.bonus().lead)
	for id in ["bs_z1", "bs_z1", "bs_z2", "bs_z2", "bs_z3", "bs_z3", "bs_z4", "bs_r1", "st_perun", "st_perun", "st_mokosh", "st_khors"]:
		print("TREE learn ", id, " -> ", G.sk_learn(id))
	print("TREE bs_pts ", G.bs_pts(), " star_pts ", G.star_pts(), " atk ", G.bonus().atk, " lead ", G.bonus().lead, " rounds ", G.hero_skill_rounds())
	print("TREE ds ", G.sk_ds("st_lado", 2), " | ", G.sk_ds("bs_z2", 2))
	G.save()
	var jj = JSON.parse_string(FileAccess.get_file_as_string(G.SLOTS[1]))
	print("TREE saved_at ", jj.get("saved_at", 0), " · Cloud.local_t ", Cloud.local_t(1), " · dev ", Cloud.dev_name(), " · when ", Cloud.when(Cloud.local_t(1)))
	print("TREE cloud list without token: ", await Cloud.list(self))
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.open_skills(); map.skills_pc.tab = 4; map.skills_pc.sel = ""; map.skills_pc.refresh()
	await get_tree().create_timer(0.5).timeout; await _snap("tree_skill")
	map.skills_pc.tab = 5; map.skills_pc.sel = ""; map.skills_pc.refresh()
	await get_tree().create_timer(0.5).timeout; await _snap("tree_stars")
	map.skills_pc.visible = false
	# навичка героя в бою: лише один виклик, без автобою
	map.start_battle.emit("x:test", [["wolf", 20], ["xbow", 12], ["orc", 8]], "test"); await get_tree().create_timer(1.5).timeout
	battle.hero_int = 6; battle._hero_skill()
	await get_tree().create_timer(0.4).timeout
	for l in battle.log_box.get_parsed_text().split("\n"):
		if "залп" in l.to_lower() or "Залп" in l: print("TREE log ", l)
	var dd := []
	for u in battle.units: if u.side == "foe": dd.append("%s n=%d b_d=%d" % [u.t, u.count, u.b_d])
	print("TREE foes ", dd)
	var d := _dialog(); d.build_cloud(); await get_tree().create_timer(0.8).timeout; await _snap("cloud")
	get_tree().quit()

# гобліни-стрільці з луком: великий план
func _gobshot() -> void:
	await get_tree().create_timer(0.3).timeout
	menu_pc.visible = false
	var v: Node3D = menu_view
	if v == null: print("GOB no menu view"); get_tree().quit(); return
	_cine = true; _cam_hold = true
	for e in [["goblinarch", 4, 6], ["goblin", 5, 6]]:
		v.add_unit(BUnit.new(e[0], "foe", e[1], e[2], 10))
	var p: Vector3 = v.hex_pos(4, 6)
	v.cam.current = true
	for ang in [[-70.0, "front"], [-130.0, "side"]]:
		var a := deg_to_rad(ang[0])
		v.cam.position = p + Vector3(sin(a) * 3.0, 1.3, cos(a) * 3.0); v.cam.look_at(p + Vector3(0, 0.5, 0))
		await get_tree().create_timer(1.0).timeout
		await _snap("gob_" + ang[1])
	get_tree().quit()

# склад ворожих загонів на карті (без боїв)
func _mixtest() -> void:
	await get_tree().create_timer(0.3).timeout
	for land in [0, 5, 17]:
		G.slot = 1; G.new_game(); G.land = land
		_make_map(); await get_tree().create_timer(2.0).timeout
		var n := 0
		for v in map.objs:
			var o: Dictionary = map.objs[v]
			if o.kind != "foe": continue
			var g: Dictionary = map.foe_group(o); var pw0 := 0; var pw1 := 0
			var src: Array = o.st if o.has("st") else map.R.groups[o.g].st
			for s2 in G.scale_st(src): pw0 += int(Db.U[s2[0]].hp) * int(s2[1])
			for s2 in g.st: pw1 += int(Db.U[s2[0]].hp) * int(s2[1])
			print("MIX land%d %s · %d видів · сила %d→%d · %s" % [land, g.n, g.st.size(), pw0, pw1, ", ".join(g.st.map(func(a): return "%s×%d" % [Db.U[a[0]].n, a[1]]))])
			n += 1
			if n >= 6: break
	get_tree().quit()

# кампанія-рогалик: хаб, стела, ринок, шахта, забіг, бій, нагорода (без прогону бою)
func _roguetest() -> void:
	await get_tree().create_timer(0.5).timeout
	rogue._new_campaign("bohdana"); await get_tree().create_timer(2.5).timeout
	var kinds := {}
	for v in map.objs: kinds[map.objs[v].kind] = kinds.get(map.objs[v].kind, 0) + 1
	print("ROGUE hub objs ", kinds, " mode ", G.mode, " slot ", G.slot, " gold ", G.gold)
	map._hide_panel(); map.reveal_all(); await get_tree().create_timer(0.5).timeout
	await _snap("rg_hub")
	var gv := Vector2i(-1, -1)
	for v in map.objs: if map.objs[v].kind == "site" and map.objs[v].r == "gold": gv = v
	map.site_interact(gv); await get_tree().create_timer(0.3).timeout
	await _snap("rg_mine")
	map._hide_panel(); G.prod[map.objs[gv].key] = {"r": "gold", "land": 0, "lvl": 2}; G.prod_t = G.play_t
	var g0 := G.gold; G.play_t += 301.0; map._prod_tick()
	print("ROGUE mine lvl2 gold +", G.gold - g0)
	rogue.on_ui("market"); await get_tree().create_timer(0.5).timeout; await _snap("rg_market"); _close_dlgs()
	G.rg.sparks = 20; rogue.on_ui("stele"); await get_tree().create_timer(0.4).timeout; await _snap("rg_stele"); _close_dlgs()
	rogue._new_run(); await get_tree().create_timer(0.4).timeout; await _snap("rg_runmap"); _close_dlgs()
	rogue._enter(rogue._reachable()[0]); await get_tree().create_timer(2.0).timeout
	var foes := []
	for u in battle.units: if u.side == "foe": foes.append("%s×%d" % [u.t, u.count])
	print("ROGUE battle ", battle.visible, " key ", map_key, " foes ", foes, " hb atk ", battle.hb.get("atk", 0))
	var lv0 := G.lvl; var ex0 := G.exp
	battle.over = "win"; _on_finished("win"); await get_tree().create_timer(1.0).timeout
	print("ROGUE after win: exp ", ex0, "->", G.exp, " lvl ", lv0, "->", G.lvl, " gold ", G.gold, " map visible ", map.visible)
	await _snap("rg_reward")
	var b := _first_button(_modal_root()); if b: b.pressed.emit()
	await get_tree().create_timer(0.5).timeout
	print("ROGUE floor ", rogue.run().get("floor"), " army ", G.army)
	_close_dlgs()
	G.save(); var ok := G.load_game(G.ROGUE_SLOT)
	print("ROGUE reload ok ", ok, " mode ", G.mode, " run floor ", G.rg.get("run", {}).get("floor"), " sparks ", G.rg.get("sparks"))
	print("ROGUE has normal save listing excludes rogue: latest ", G.latest_slot())
	get_tree().quit()

# кампанія-рогалик: герой сам іде до Стели, Ринку й Брами — чи відкриваються вікна
func _hubwalk() -> void:
	await get_tree().create_timer(0.5).timeout
	rogue._new_campaign("ratybor"); await get_tree().create_timer(2.5).timeout
	map._hide_panel()
	for k in (["runeforge", "artshop"] if "--new" in OS.get_cmdline_user_args() else ["stele", "umarket", "rgate", "runeforge", "artshop"]):
		var tv := Vector2i(-1, -1)
		for v in map.objs: if map.objs[v].kind == k: tv = v
		map.go_to(tv)
		var t := 0.0
		while (map.busy or t < 0.5) and t < 30.0:
			await get_tree().create_timer(0.25).timeout; t += 0.25
		await get_tree().create_timer(0.5).timeout
		var titles := []
		for c in get_children():
			if c is Control and c.has_method("_title") and c.get("box") != null:
				for l in c.box.get_children(): if l is Label: titles.append(l.text); break
		printerr("HUB ", k, " at ", tv, " hero ", map.hero_pos, " dist ", map.cube_dist(map.hero_pos, tv), " dialogs ", titles)
		await _snap("hub_" + k)
		if map.dlg != null and is_instance_valid(map.dlg): map.dlg.queue_free()
		_close_dlgs(); await get_tree().create_timer(0.3).timeout; await _snap("hubm_" + k)
	get_tree().quit()

# реліквії-комбінації й трофей боса забігу (без прогону бою)
func _combotest() -> void:
	await get_tree().create_timer(0.5).timeout
	rogue._new_campaign("zoryana"); await get_tree().create_timer(2.5).timeout
	map._hide_panel(); rogue._new_run(); _close_dlgs()
	print("COMBO a ", rogue._gain_relic("r_atk"), " | hint def: ", rogue._combo_hint("r_def"))
	print("COMBO b ", rogue._gain_relic("r_def"))
	print("COMBO fx ", rogue.run().fx, " combos ", rogue.run().combos)
	rogue._rewards(false); await get_tree().create_timer(0.4).timeout; _close_dlgs()
	rogue.run().floor = 11; rogue.run().step = 20
	rogue._fight("boss"); await get_tree().create_timer(2.0).timeout
	var bf := []
	for u in battle.units: if u.side == "foe": bf.append("%s×%d" % [u.t, u.count])
	print("COMBO boss ", rogue.run().get("boss_t"), " foes ", bf, " hb atk ", battle.hb.get("atk"), " def ", battle.hb.get("def"))
	battle.over = "win"; _on_finished("win"); await get_tree().create_timer(1.5).timeout
	var got := []
	for k in Db.BOSSES.values().map(func(b): return b.item): if G.found.has(k): got.append(k)
	print("COMBO trophies found ", got, " bag has ", G.bag.filter(func(x): return str(x).begins_with("rg_tr")), " run left ", G.rg.has("run"), " sparks ", G.rg.sparks)
	await _snap("rg_trophy")
	get_tree().quit()

# Ринок військ: справжні натискання «Макс», «+1», «+10» у всіх вкладках рас
func _markettest() -> void:
	await get_tree().create_timer(0.5).timeout
	Snd.cfg.bigui = true; Snd.changed.emit()
	rogue._new_campaign("zoryana"); await get_tree().create_timer(2.5).timeout
	map._hide_panel(); rogue.on_ui("market"); await get_tree().create_timer(0.5).timeout
	for rc in rogue.RACES:
		rogue._mrace = rc[0]; rogue._market_fill(); await get_tree().create_timer(0.2).timeout
		var n: int = rogue._mlist.get_child_count()
		for i in n:
			for bi in [3, 2, 1]:
				G.gold = 100000
				if i >= rogue._mlist.get_child_count(): continue
				var row: Node = rogue._mlist.get_child(i)
				if not row is HBoxContainer or row.get_child_count() <= bi: continue
				var b: Button = row.get_child(bi)
				if b.disabled: continue
				print("MARKET press ", rc[0], " row ", i, " ", b.text, " ", (row.get_child(0) as Label).text.left(24))
				rogue._mlist.get_parent().ensure_control_visible(b)
				await get_tree().process_frame; await get_tree().process_frame
				var p := b.get_global_rect().get_center()
				for pr in [true, false]:
					var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pr; ev.position = p; ev.global_position = p
					Input.parse_input_event(ev); await get_tree().process_frame
				await get_tree().create_timer(0.05).timeout
				print("MARKET ok army ", G.army)
		G.army = [["archer", 22]]
	_close_dlgs(); await get_tree().process_frame
	G.gold = 100000; map.open_castle(); await get_tree().process_frame
	var tc: String = map.R.shop[0]; var h0: int = map.have_of(tc); map.hire(tc, 1); await get_tree().process_frame
	print("MARKET castle hire ", tc, " ", h0, "->", map.have_of(tc)); map.close_castle(); map.buy_max()
	print("MARKET ALL DONE")
	get_tree().quit()

# Золота шахта: нарахування саме через звичайний хід гри (без прямого виклику)
func _minetest() -> void:
	await get_tree().create_timer(0.5).timeout
	rogue._new_campaign("ratybor"); await get_tree().create_timer(2.0).timeout
	map._hide_panel()
	var gv := Vector2i(-1, -1); var ov := Vector2i(-1, -1)
	for v in map.objs:
		if map.objs[v].kind == "site" and map.objs[v].r == "gold": gv = v
		if map.objs[v].kind == "site" and map.objs[v].r == "ore": ov = v
	for bv in [gv, ov]:
		G.gold = 5000; map.site_interact(bv); await get_tree().create_timer(0.2).timeout
		var b := _first_button(map.panel); printerr("MINE build: ", b.text); b.pressed.emit(); await get_tree().create_timer(0.3).timeout
	var g0 := G.gold; var o0 := int(G.res.get("ore", 0))
	G.play_t += 290.0; await get_tree().create_timer(3.0).timeout
	printerr("MINE +290с: золото +", G.gold - g0, " руда +", int(G.res.get("ore", 0)) - o0)
	G.play_t += 12.0; await get_tree().create_timer(3.0).timeout
	printerr("MINE +5хв: золото +", G.gold - g0, " руда +", int(G.res.get("ore", 0)) - o0, " на екрані ", map.top_vals.gold.text if map.top_vals.has("gold") else "?")
	# борг за час, коли нарахування не працювало: три поставки разом, після збереження й завантаження
	G.play_t += 900.0; G.save(); G.load_game(G.ROGUE_SLOT); g0 = G.gold; _make_map(); await get_tree().create_timer(5.0).timeout
	printerr("MINE борг 15хв після завантаження: +", G.gold - g0)
	get_tree().quit()

# завдання рогалика: два джерела, без караванів, приймаються, виконуються, здаються, переживають завантаження
func _questtest() -> void:
	await get_tree().create_timer(0.5).timeout
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.5).timeout
	# старе завдання з караваном має зникнути
	G.quests["Qold"] = {"id": "Qold", "land": 0, "giver": [1, 1], "type": "escort", "need": 1, "prog": 0, "reward": {"gold": 1, "exp": 1}, "state": "active", "target": "qp:Qold", "cell": [9, 9], "title": "Супровід каравану"}
	G.save(); G.load_game(G.ROGUE_SLOT); _make_map(); await get_tree().create_timer(1.5).timeout; map._hide_panel()
	printerr("Q старий караван: ", G.quests["Qold"].state)
	var seen := {}
	for round_i in 14:
		var givers: Array = map.objs.keys().filter(func(v): return map.objs[v].kind == "bld" and map.objs[v].role in ["quest", "tavern"])
		if round_i == 0: printerr("Q джерел: ", givers.size(), " позначок «!»: ", map._markers.values().filter(func(l): return l.text == "!").size()); await _snap("rg_quests")
		var qs := []
		for v in givers:
			map._quest_dialog(v, ""); await get_tree().process_frame; await get_tree().process_frame
			var b: Button = _first_button(map.panel)
			if b.text != "Допомогти (A)": printerr("Q ПОМИЛКА: немає завдання у ", v, " ", b.text); continue
			b.pressed.emit(); var q := G.quest_for_giver(0, v); seen[q.type] = int(seen.get(q.type, 0)) + 1; qs.append(q.id)
			if round_i < 4: printerr("Q ", map.objs[v].role, ": ", q.title, " — ", q.desc, " · ", map._reward_txt(q.reward))
		if round_i % 5 == 0:   # збереження й нове завантаження посеред завдань
			G.save(); G.load_game(G.ROGUE_SLOT); _make_map(); await get_tree().create_timer(1.2).timeout; map._hide_panel()
		if round_i == 3: G.rg.best = 9
		for id in qs:
			var q: Dictionary = G.quests[id]; var gv := Vector2i(int(q.giver[0]), int(q.giver[1]))
			match q.type:
				"hunt", "treasure":
					var tv := Vector2i(-1, -1)
					for v in map.objs: if map.objs[v].get("key", "") == q.target: tv = v
					if tv.x < 0 or map.find_path(map.hero_pos, tv).is_empty(): printerr("Q ПОМИЛКА: ціль недосяжна ", q.type, tv)
					elif q.type == "hunt":
						if map.foe_group(map.objs[tv]).st.is_empty(): printerr("Q ПОМИЛКА: порожній загін")
						map.battle_done(q.target, "win", G.army)
					else: G.quest_progress("treasure", 0, q.target); map._remove_obj(tv); map.objs.erase(tv)
				"letter": map.bld_interact(Vector2i(int(q.target[0]), int(q.target[1])))
				"rg_floor": G.quest_progress("rg_floor", 0, str(q.need))
				_: for i in int(q.need): G.quest_progress(q.type, 0)
			map._hide_panel()
			if q.type != "letter":
				if q.state != "ready": printerr("Q ПОМИЛКА: не зараховано ", q.type)
				map._quest_dialog(gv, ""); map._hide_panel()
			if q.state != "done": printerr("Q ПОМИЛКА: не здано ", q.type)
	printerr("Q типи: ", seen, " рівень ", G.lvl)
	get_tree().quit()

# меню на екрані Steam Deck і навички після перемоги в забігу
func _necrotest() -> void:
	Snd.cfg.bigui = true; Snd.cfg.bigfont = "--bigfont" in OS.get_cmdline_user_args(); Snd.changed.emit()
	await get_tree().create_timer(1.5).timeout
	printerr("N меню: ", menu_pc.get_global_rect(), " екран ", get_viewport().get_visible_rect().size)
	await _snap("menu_deck")
	cloud_btn = _mbtn(menu_pc.get_child(0), "Продовжити з хмари: рівень 12\nSteam Deck, 24.12 о 21:00", func(): pass); cloud_btn.custom_minimum_size.y = 62; menu_pc.get_child(0).move_child(cloud_btn, 2)
	await get_tree().create_timer(0.4).timeout
	printerr("N меню з хмарою: ", menu_pc.get_global_rect()); cloud_btn.queue_free()
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.5).timeout; map._hide_panel()
	G.lead = 2000; G.rg.sparks = 50; rogue.on_ui("stele"); await get_tree().create_timer(0.5).timeout; await _snap("stele_deck"); _close_dlgs()
	for rk in [0, 1, 3]:
		for full in [false, true]:
			G.sk = {"aid": 2, "necro": rk}; G.gar = {}
			G.army = [["archer", 100], ["sword", 80], ["knight", 20], ["priest", 30]]
			if full: while G.army.size() < G.max_stacks(): G.army.append([["pike", 30], ["xbow", 20], ["halberd", 10], ["monk", 10]][G.army.size() - 4])
			rogue._new_run(); _close_dlgs(); await get_tree().process_frame
			rogue._fight("fight"); await get_tree().create_timer(0.8).timeout
			for u in battle.units:
				if u.side == "foe": u.count = 0
				elif u.t == "sword": u.count = 40
			var killed: int = battle.foes_killed()
			battle.over = "win"; _on_finished("win"); await get_tree().create_timer(0.5).timeout; _close_dlgs()
			printerr("N ранг ", rk, " повна армія ", full, " вбито ", killed, " → снайперів в армії ", map.have_of("boneshot"), ", у гарнізоні ", map.garrison(), ", мечників ", map.have_of("sword"))
	get_tree().quit()

# еволюція військ, яких не купити: через вікно армії, усі стадії, старт бою з кожною
func _evonew() -> void:
	await get_tree().create_timer(0.5).timeout
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.5).timeout; map._hide_panel()
	for t in ["dragon", "wolf", "bandit", "scorp", "mummy", "zombie", "spider", "boneshot", "mushroom", "cavefrog"]:
		G.army = [["archer", 20], [t, 7]]; G.ux = {t: G.rank_need(9)}
		if t == "dragon":
			map.open_army(); await get_tree().create_timer(0.6).timeout; await _snap("evo_dragon"); map.army_pc.visible = false; await get_tree().process_frame
		var chain := [t]
		for k in 3:
			G.ux[chain[-1]] = G.rank_need(9)
			var m: String = G.evolve(1)
			if m == "": printerr("EVO ПОМИЛКА ", chain[-1]); break
			chain.append(str(G.army[1][0]))
			map.start_battle.emit("rg:1:fight", [["wolf", 5]], "тест"); await get_tree().create_timer(0.7).timeout
			if t == "dragon": await _snap("evo_dragon_%d" % (k + 1))
			battle.over = "stop"; battle.visible = false; battle.set_world(false); map_key = ""; map.visible = true; map.set_world(true)
			await get_tree().process_frame
		printerr("EVO ", chain, " · ", Db.U[chain[-1]].n)
	# кнопка «Докупити до максимуму» у вікні армії: справжнє натискання
	for gold in [1000000, 500, 0]:
		G.lead = 600; G.gold = gold; G.army = [["archer", 10], ["knight_e2", 3], ["dragon", 2], ["elf", 5]]
		map.open_army(); await get_tree().create_timer(0.4).timeout
		var tb: Button = map.army_pc.top_btn; printerr("TOP до: ", tb.text, " | вимкнена ", tb.disabled)
		if gold > 1000: await _snap("army_top")
		if not tb.disabled:
			var p := tb.get_global_rect().get_center()
			for pr in [true, false]:
				var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pr; ev.position = p; ev.global_position = p
				Input.parse_input_event(ev); await get_tree().process_frame
			await get_tree().create_timer(0.3).timeout
		printerr("TOP після: ", tb.text, " | армія ", G.army, " макс лицарів ", map.max_of("knight_e2"), " золото ", G.gold)
		map.army_pc.visible = false; await get_tree().create_timer(0.2).timeout
	get_tree().quit()

# еволюції на Ринку й у замку: видно, купуються, зберігаються
func _evomarket() -> void:
	await get_tree().create_timer(0.5).timeout
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.5).timeout; map._hide_panel()
	G.lead = 600; G.gold = 100000
	printerr("EM до еволюції: ", G.evo_unlocked())
	G.army = [["archer", 20], ["knight", 5]]; G.ux = {"archer": 1100, "knight": 1100}
	G.evolve(0); G.ux["archer_e1"] = 1100; G.evolve(0); G.evolve(1)
	G.army = [["sword", 10]]   # самих загонів уже немає, але стадії відкриті
	G.save(); G.load_game(G.ROGUE_SLOT); printerr("EM після завантаження: ", G.evo_unlocked())
	rogue._mrace = "human"; rogue.on_ui("market"); await get_tree().create_timer(0.5).timeout; await _snap("market_evo")
	for want in ["archer_e2", "knight_e1"]:
		for row in rogue._mlist.get_children():
			if row.is_queued_for_deletion() or str(row.get_meta("t", "")) != want: continue
			var b: Button = row.get_child(3); var g0 := G.gold
			var p := b.get_global_rect().get_center()
			for pr in [true, false]:
				var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pr; ev.position = p; ev.global_position = p
				Input.parse_input_event(ev); await get_tree().process_frame
			await get_tree().create_timer(0.3).timeout
			printerr("EM купівля ", want, ": ", map.have_of(want), " з ", map.max_of(want), " за ", g0 - G.gold); break
	_close_dlgs(); map.open_castle(); await get_tree().create_timer(0.5).timeout; await _snap("castle_evo")
	var h0: int = map.have_of("archer_e1"); map.hire("archer_e1", 1); printerr("EM замок archer_e1 ", h0, "->", map.have_of("archer_e1")); map.close_castle()
	get_tree().quit()

# один бій з босом до кінця: фази, ослаблення, трофей
func _bossfight() -> void:
	await get_tree().create_timer(0.5).timeout
	Snd.cfg.bigui = true; Snd.changed.emit()
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.0).timeout; map._hide_panel()
	G.lvl = 20; G.army = [["knight_e3", 150], ["archer_e2", 300], ["priest", 100], ["golddragon_e1", 8], ["sword", 200]]
	G.rg.run = {"seed": 7, "step": 20, "floor": 11, "lane": 0, "relics": [], "fx": {"atk": 8, "def": 8}, "revive": false, "elites": 0, "clan": "wood", "map": []}
	rogue._fight("boss"); await get_tree().create_timer(1.0).timeout; await _snap("boss_fight0")
	battle._set_auto(true); Engine.time_scale = 8.0; var t := 0; var ph := 0
	while battle.over == "" and t < 4000:
		await get_tree().process_frame; t += 1
		if battle.boss_phase != ph: ph = battle.boss_phase; printerr("BF фаза ", ph, " раунд ", battle.round_n); await _snap("boss_phase%d" % ph)
	Engine.time_scale = 1.0; printerr("BF кінець: ", battle.over, " раунд ", battle.round_n)
	var r: String = battle.over; if battle.visible: _on_finished(r)
	await get_tree().create_timer(1.5).timeout; await _snap("boss_win")
	printerr("BF трофеї: ", Db.BOSSES.values().map(func(b): return b.item).filter(func(i): return G.found.has(i)), " забіг ", G.rg.has("run")); get_tree().quit()

# 30 босів забігу: кожен виходить у бій зі своїм почтом, трофей падає, комплект дає бонуси
func _bosstest() -> void:
	await get_tree().create_timer(0.5).timeout
	Snd.cfg.bigui = true; Snd.changed.emit()
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.0).timeout; map._hide_panel()
	G.rg.clan = "abyss"; rogue._gate(); await get_tree().create_timer(0.3).timeout; await _snap("boss_gate"); _close_dlgs()
	for c in (["drake"] if "--one" in OS.get_cmdline_user_args() else Db.CLANS.keys()):
		for i in 5:
			G.army = [["knight", 60], ["archer", 200], ["priest", 60]]; G.rg.clan = c; G.rg.run = {"seed": 100 + i, "step": 20, "floor": 11, "lane": 0, "relics": [], "fx": {}, "revive": false, "elites": 0, "clan": c, "map": []}
			rogue._fight("boss"); for k in 6: await get_tree().process_frame
			var bf := []; var tot := 0
			for u in battle.units:
				if u.side == "foe": bf.append("%s×%d(%d)" % [u.name(), u.count, u.total()]); tot += u.total()
			var bu: Dictionary = Db.U["rgb_" + rogue.pending_boss]
			printerr("BS ", c, " ", i + 1, ": ", ", ".join(bf), " шкода ", bu.dmg, " фази ", battle.boss_mode)
			if i in [2, 3] or "--one" in OS.get_cmdline_user_args(): await get_tree().create_timer(0.8).timeout; await _snap("boss_%s_%d" % [c, i])
			battle.over = "win"; _on_finished("win"); for k in 6: await get_tree().process_frame
			_close_dlgs(); map._pop_queue.clear()
			await get_tree().process_frame
		var b0: Dictionary = G.bonus().duplicate(); G.eq = {}
		for id in Db.BOSSES.values().filter(func(b): return b.clan == c).map(func(b): return b.item): if G.found.has(id): G.eq[G.item(id).slot] = id
		printerr("BS комплект ", c, ": ", rogue.clan_got(c), "/5 у слотах ", G.set_counts(), " · ", G.set_bonuses())
	printerr("BS трофеїв разом ", rogue.clan_got("")); get_tree().quit()

# Лавка артефактів і Кузня рун на карті рогалика
func _arttest() -> void:
	await get_tree().create_timer(0.5).timeout
	Snd.cfg.bigui = true; Snd.changed.emit()
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.0).timeout; map._hide_panel()
	G.gold = 10000; rogue._artshop(); await get_tree().create_timer(0.3).timeout
	var tot := 0
	for t in [1, 2, 3, 4]:
		(rogue._atabs.get_child(t - 1) as Button).pressed.emit(); await get_tree().process_frame
		var bs: Array = rogue._alist.find_children("*", "Button", true, false); tot += bs.size()
		printerr("AR вкладка ", rogue._atabs.get_child(t - 1).text, ": речей ", bs.size(), " перша ", rogue._asel, " ціна ", rogue.art_price(rogue._asel))
		if t == 3: await get_tree().create_timer(0.2).timeout; await _snap("art_3")
	printerr("AR усього ", tot, " з ", Db.ITEMS.items.size(), " трофей ", rogue.art_price("rg_tr_bone"))
	var g0: int = G.gold; var id: String = rogue._asel
	for b in rogue._alist.find_children("*", "Button", true, false): if b.get_meta("id") == id: b.grab_focus()
	await get_tree().process_frame
	var fw := func(w: String): var f := get_viewport().gui_get_focus_owner(); printerr("AR ", w, " фокус ", f, " ", f.get_meta("id", "-") if f else "", " ", f.text if f is Button else "")
	fw.call("до A"); _pjb(JOY_BUTTON_A, true); for i in 8: await get_tree().process_frame
	fw.call("A натиснута"); _pjb(JOY_BUTTON_A, false); for i in 8: await get_tree().process_frame
	fw.call("A відпущена")
	printerr("AR фокус на «Купити»: ", get_viewport().gui_get_focus_owner() == rogue._abuy)
	_pjb(JOY_BUTTON_A, true); for i in 8: await get_tree().process_frame
	_pjb(JOY_BUTTON_A, false); for i in 8: await get_tree().process_frame
	printerr("AR куплено ", id, " -", g0 - G.gold, " сумка ", G.bag, " кнопка: ", rogue._abuy.text)
	await _snap("art_4")
	_pjb(JOY_BUTTON_RIGHT_SHOULDER, true); for i in 4: await get_tree().process_frame
	_pjb(JOY_BUTTON_RIGHT_SHOULDER, false); for i in 4: await get_tree().process_frame
	printerr("AR R1 → вкладка ", rogue._atier, " навички не відкрились: ", map.skills_pc == null or not map.skills_pc.visible)
	_pjb(JOY_BUTTON_B, true); for i in 4: await get_tree().process_frame
	_pjb(JOY_BUTTON_B, false); for i in 4: await get_tree().process_frame
	printerr("AR B закрила: ", not is_instance_valid(dlg)); _close_dlgs()
	G.eq[G.item(id).slot] = id; G.bag.clear(); G.res = {"ore": 50, "herb": 50, "hide": 50}
	var n0: int = G.gold; rogue.on_ui("runeforge"); await get_tree().create_timer(0.4).timeout; await _snap("runeforge")
	for b in map.dlg.find_children("*", "Button", true, false): if b.text.begins_with("Руна Вогню"): b.pressed.emit(); break
	await get_tree().process_frame; printerr("AR руна: ", G.ench, " золото ", n0, "->", G.gold, " ресурси ", G.res)
	get_tree().quit()

# звірі-компаньйони в рогалику: купівля, зміна, ріст, бій у Брамі, збереження
func _pet_btn(k: String) -> Button:
	for row in rogue._mlist.get_children():
		if not row.is_queued_for_deletion() and str(row.get_meta("t", "")) == "pet_" + k: return row.get_child(2)
	return null
func _pettest() -> void:
	await get_tree().create_timer(0.5).timeout
	Snd.cfg.bigui = true; Snd.changed.emit()
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.0).timeout; map._hide_panel()
	G.gold = 4000; rogue._mrace = "pets"; rogue._market(); await get_tree().create_timer(0.3).timeout; await _snap("pets_0")
	_pet_btn("wolf").pressed.emit(); await get_tree().process_frame
	printerr("PT купив вовка: ", G.pet, " золото ", G.gold)
	for i in 8: map.rogue_pending = {"gold": 1, "exp": 1}; map._rogue_done("win", G.army); _close_dlgs()
	printerr("PT після 8 перемог: ", G.pet, " у бою ", G.pet_count())
	await get_tree().create_timer(0.3).timeout
	G.gold = 2300; rogue._mrace = "pets"; rogue._market(); await get_tree().process_frame
	_pet_btn("porcupine").pressed.emit(); await get_tree().process_frame
	printerr("PT купив дикобраза: ", G.pet, " золото ", G.gold, " ведмідь недоступний: ", _pet_btn("bear").disabled)
	_pet_btn("wolf").pressed.emit(); await get_tree().process_frame
	printerr("PT повернув вовка: ", G.pet, " золото ", G.gold, " звіринець ", G.rg.pets)
	G.save(); G.pet = {}; G.load_game(G.ROGUE_SLOT); printerr("PT після завантаження: ", G.pet, " ", G.rg.pets.keys())
	rogue._market_fill(); await get_tree().create_timer(0.3).timeout; await _snap("pets_1"); _close_dlgs()
	map.start_battle.emit("rg:1:fight", [["orc", 20], ["goblin", 30]], "тест"); await get_tree().create_timer(1.5).timeout
	for u in battle.units: if u.pet: printerr("PT у бою: ", u.t, " ×", u.count, " +атака ", u.b_a)
	await _snap("pets_battle"); get_tree().quit()

# Ринок: кожне військо гри є в продажу й купується справжньою кнопкою
func _allmarket() -> void:
	await get_tree().create_timer(0.5).timeout
	Snd.cfg.bigui = true; Snd.changed.emit()
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.0).timeout; map._hide_panel()
	var sold := {}
	rogue._market(); await get_tree().process_frame
	for rc in rogue.RACES:
		rogue._mrace = rc[0]; rogue._market_fill(); await get_tree().process_frame
		for row in rogue._mlist.get_children(): if not row.is_queued_for_deletion() and row.has_meta("t"): sold[str(row.get_meta("t"))] = true
	var miss := []
	for t in Db.U: if not sold.has(t) and int(Db.U[t].get("stage", 0)) == 0: miss.append(t)
	printerr("AM у продажу ", sold.size(), " · немає: ", miss)
	for t in ["wolf", "mushroom", "cavefrog"]:
		G.lead = 2000; G.gold = 100000; G.army = [["archer", 1]]; rogue._mrace = str(Db.U[t].race); rogue._market_fill(); await get_tree().process_frame
		for row in rogue._mlist.get_children():
			if row.is_queued_for_deletion() or str(row.get_meta("t", "")) != t: continue
			var bs: Array = row.find_children("*", "Button", true, false).filter(func(b): return not b.disabled)
			bs[-1].pressed.emit(); break
		await get_tree().process_frame; await get_tree().process_frame
		printerr("AM ", Db.U[t].n, " ціна ", Db.U[t].price, " лід ", Db.U[t].lead, " куплено ", map.have_of(t), " з ", map.max_of(t), " за ", 100000 - G.gold)
	rogue._mrace = "none"; rogue._market_fill(); await get_tree().create_timer(0.3).timeout; await _snap("market_undead")
	get_tree().quit()

# чорні дракони займають 400 лідерства; зайві йдуть у гарнізон
func _dragontest() -> void:
	await get_tree().create_timer(0.5).timeout
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.5).timeout; map._hide_panel()
	for l in [150, 1700]:
		G.lead = l; G.army = [["archer", 10]]; map.garrison().clear()
		var note: String = rogue._add_unit("dragon", 6)
		printerr("DR лідерство ", G.lead_total(), " макс ", map.max_of("dragon"), "/", map.max_of("dragon_e3"), " армія ", G.army, " гарнізон ", map.garrison(), note)
		map.from_garrison("dragon"); printerr("DR після «забрати»: ", G.army, " ", map.garrison())
	var zero := {}
	for tr in 10: for t in rogue._pool(tr): if rogue._shop_price(t, 1) <= 0: zero[t] = Db.U[t].n
	printerr("DR безкоштовні в торговця: ", zero)
	printerr("DR ціна 1/2 драконів: ", rogue._shop_price("dragon", 1), "/", rogue._shop_price("dragon", 2), " золотий ", rogue._shop_price("golddragon", 1), " лучники ×10 ", rogue._shop_price("archer", 10))
	# справжній торговець: шукаємо забіг, де він пропонує драконів, і купуємо
	G.rg.run = {"seed": 1, "step": 0, "floor": 11, "lane": 0, "relics": [], "fx": {}, "revive": false, "elites": 0}; var found := false
	printerr("DR у доборі: ", rogue._pool(rogue._tier() + 2).has("dragon"))
	for sd in 5000:
		if found: break
		rogue.run()["seed"] = sd; G.lead = 1700; G.army = [["archer", 10]]; map.garrison().clear(); G.gold = 100000
		var rr: RandomNumberGenerator = rogue._rng(); var has := false
		for i in 3: if rogue._unit_offer(rr, i == 2)[0] == "dragon": has = true
		if not has: continue
		rogue._shop(); await get_tree().process_frame
		for b in find_children("*", "Button", true, false):
			if not found and not b.is_queued_for_deletion() and b.text.begins_with("Чорні дракони"):
				found = true; var g0: int = G.gold; printerr("DR торговець: ", b.text); b.pressed.emit()
				printerr("DR купівля: -", g0 - G.gold, " ", G.army, " ", map.garrison())
		if found: await _snap("trader")
		_close_dlgs(); await get_tree().process_frame
	printerr("DR знайдено ", found); G.rg.erase("run")
	G.lead = 150; G.army = [["archer", 10], ["dragon", 5]]; map.garrison().clear(); G.sk["aid"] = 3; map.last_losses = {"dragon": 40}
	map._after_win_skills(); printerr("DR старий загін не зменшився: ", G.army)
	G.army = [["archer", 10]]; map._after_win_skills(); printerr("DR без порожніх загонів: ", G.army)
	get_tree().quit()

# книга заклинань: кнопки джойстика, дотик, швидкі клітинки
func _booktest() -> void:
	await get_tree().create_timer(0.5).timeout
	Snd.cfg.bigui = true; Snd.cfg.quick = []; Snd.changed.emit()
	var all := []
	for sch in battle.SpellBook.SCHOOLS: all.append_array(sch[4])
	printerr("BOOK без школи: ", Db.SPELLS.filter(func(s): return not s.id in all).map(func(s): return s.id))
	rogue._new_campaign("ratybor"); await get_tree().create_timer(1.5).timeout; map._hide_panel()
	G.army = [["griffin", 30], ["archer", 50]]; G.spirit = 4; G.lvl = 15
	map.start_battle.emit("rg:1:fight", [["ogre", 60], ["troll", 40], ["orc", 90]], "тест"); battle.hb["locked"] = ["armag", "vamp"]
	await get_tree().create_timer(1.5).timeout
	battle.mana = 60; battle.mana_max = 60; battle.rage = 100
	var t := 0.0
	while (battle.busy or battle.cur() == null or battle.cur().side != "me") and t < 10.0: await get_tree().create_timer(0.2).timeout; t += 0.2
	battle._quick_fill(); battle.refresh(); await get_tree().process_frame
	printerr("BOOK швидкі: ", battle.quick); await _snap("book_bar")
	_ptap(JOY_BUTTON_LEFT_SHOULDER); await get_tree().create_timer(0.4).timeout
	printerr("BOOK L1 відкрила: ", battle.book_open(), " школа ", battle.book.cur, " вкладок ", battle.book.tabs.get_child_count()); await _snap("book_fire")
	for i in 3: _ptap(JOY_BUTTON_RIGHT_SHOULDER); await get_tree().create_timer(0.3).timeout
	printerr("BOOK після 3×R1: ", battle.book.cur); await _snap("book_nature")
	var c0: Vector2i = battle.cursor
	_ptap(JOY_BUTTON_DPAD_DOWN); await get_tree().create_timer(0.3).timeout
	var fo := get_viewport().gui_get_focus_owner(); printerr("BOOK фокус: ", fo.get_meta("id") if fo and fo.has_meta("id") else fo, " курсор поля не рухався: ", battle.cursor == c0)
	_ptap(JOY_BUTTON_B); await get_tree().create_timer(0.3).timeout; printerr("BOOK B закрила: ", not battle.book_open())
	battle.book.cur = "fire"; _ptap(JOY_BUTTON_RIGHT_SHOULDER); await get_tree().create_timer(0.3).timeout
	_ptap(JOY_BUTTON_DPAD_RIGHT); await get_tree().create_timer(0.2).timeout
	fo = get_viewport().gui_get_focus_owner(); printerr("BOOK перед A: відкрита ", battle.book_open(), " фокус ", fo.get_meta("id") if fo and fo.has_meta("id") else fo, " хід ", battle.cur().side, " busy ", battle.busy)
	_pjb(JOY_BUTTON_A, true); for i in 6: await get_tree().process_frame
	printerr("BOOK A натиснута: ", battle.spell_mode, " відкрита ", battle.book_open())
	_pjb(JOY_BUTTON_A, false); for i in 6: await get_tree().process_frame
	printerr("BOOK A вибрала: ", battle.spell_mode, " книга закрита ", not battle.book_open())
	for u in battle.units: if u.side == "foe" and u.count > 0: battle.cursor = Vector2i(u.c, u.r); break
	var m0: int = battle.mana; var hp0 := 0
	for u in battle.units: if u.side == "foe": hp0 += u.total()
	_pjb(JOY_BUTTON_A, true); for i in 4: await get_tree().process_frame
	_pjb(JOY_BUTTON_A, false); await get_tree().create_timer(1.0).timeout
	var hp1 := 0
	for u in battle.units: if u.side == "foe": hp1 += u.total()
	printerr("BOOK закляття: мана ", m0, "->", battle.mana, " HP ворогів ", hp0, "->", hp1, " швидкі ", battle.quick)
	battle.spell_used = 0; battle.open_book(); battle.book.cur = "light"; battle.book.fill(); await get_tree().create_timer(0.3).timeout
	for card in battle.book.grid.get_children():
		if card.get_meta("id") != "mshield": continue
		var p: Vector2 = card.get_global_rect().get_center()
		for pr in [true, false]:
			var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pr; ev.position = p; ev.global_position = p
			Input.parse_input_event(ev); await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
	printerr("BOOK дотик вибрав: ", battle.spell_mode)
	battle.spell_mode = ""; battle.book.cur = "spirit"; battle.open_book(); await get_tree().create_timer(0.3).timeout; await _snap("book_spirit")
	get_tree().quit()

# масовий старт боїв забігу: різні поверхи, зерна, герої
func _startstress() -> void:
	await get_tree().create_timer(0.5).timeout
	Snd.cfg.quality = 0; Snd.cfg.shadows = false; Snd.apply()
	for hid in ["ratybor", "zoryana", "bohdana", "vseslav"]:
		rogue._new_campaign(hid); await get_tree().create_timer(1.0).timeout
		map._hide_panel(); rogue._new_run(); _close_dlgs()
		for k in 14:
			for fl in [2, 0, 1, 5, 9]:
				if k > 6 and fl != 2: continue
				rogue.run().seed = 1000 + k * 77; rogue.run().floor = fl; rogue.run().step = fl + 1
				printerr("ST ", hid, " k", k, " floor ", fl + 1)
				rogue._fight("fight")
				printerr("ST   foes ", battle.units.filter(func(u): return u.side == "foe").map(func(u): return "%s×%d" % [u.t, u.count]), " w=", battle.weather, " over=", battle.over)
				await get_tree().create_timer(0.35).timeout
				battle.over = "stop"; battle.visible = false; battle.set_world(false); map_key = ""; map.visible = true; map.set_world(true)
				await get_tree().process_frame
	printerr("ST DONE"); get_tree().quit()

# повний забіг через Браму зі справжніми боями (автобій), натискаючи перші доступні кнопки вікон
func _runtest(hid: String) -> void:
	await get_tree().create_timer(0.5).timeout
	Snd.cfg.bigui = true; Snd.cfg.quality = 0; Snd.cfg.shadows = false; Snd.apply()
	rogue._new_campaign(hid); await get_tree().create_timer(2.0).timeout
	map._hide_panel(); G.lvl = 12; G.lead = 1500; G.gold = 5000
	G.army = [["archer", 200], ["sword", 180], ["knight", 50], ["priest", 60]]
	rogue.on_ui("gate"); await get_tree().create_timer(0.4).timeout
	var idle := 0; var t0 := Time.get_ticks_msec(); var last := ""
	while Time.get_ticks_msec() - t0 < 900000:
		if battle.visible:
			Engine.time_scale = 6.0
			var tag := "%s r%d" % [map_key, battle.round_n]
			if tag != last:
				last = tag; printerr("RUN battle ", tag, " foes ", battle.units.filter(func(u): return u.side == "foe" and u.count > 0).map(func(u): return "%s×%d" % [u.t, u.count]))
			if not battle.auto_b and battle.over == "": battle._set_auto(true)
			if battle.over != "" and battle.result_panel.visible:
				var rb := _first_button(battle.result_panel)
				printerr("RUN over ", battle.over, " -> ", rb.text if rb else "нема кнопки")
				if rb: rb.pressed.emit()
			await get_tree().create_timer(1.0).timeout; idle = 0; continue
		Engine.time_scale = 1.0
		var b := _first_button(_modal_root())
		for c in get_children():   # у торговця бот нічого не купує — одразу далі
			if c is Control and c.has_method("_title") and c.get("box") != null and not c.is_queued_for_deletion():
				for x in c.box.get_children(): if x is Button and x.text.begins_with("Далі в дорогу"): b = x
		if b != null and not b.disabled:
			var nm: String = b.text.replace("\n", " ").left(60)
			printerr("RUN press [", nm, "] floor ", rogue.run().get("floor", "-"))
			if nm == "До замку": break
			b.pressed.emit(); idle = 0
		else:
			idle += 1
			if idle > 20: printerr("RUN stuck"); await _snap("run_stuck"); break
		await get_tree().create_timer(0.4).timeout
	printerr("RUN DONE sparks ", G.rg.get("sparks"), " lvl ", G.lvl, " army ", G.army)
	get_tree().quit()

func _close_dlgs() -> void:
	for c in get_children():
		if c is Control and c.has_method("_title"): c.queue_free()

func _evoshot() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; G.gold = 20000; G.lead = 2000
	G.army = [["archer", 20], ["knight", 6], ["sword", 20]]
	G.ux = {"archer": 4400, "knight": 4400, "sword": 900}
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.open_army(); await get_tree().create_timer(0.4).timeout; await _snap("evo_army0")
	print("EVO ", G.evolve(0), " gold ", G.gold)
	G.ux["archer_e1"] = 4400
	print("EVO ", G.evolve(0), " | ", G.evolve(1), " gold ", G.gold, " army ", G.army)
	G.ux["archer_e2"] = 4400
	print("EVO3 ", G.evolve(0), " gold ", G.gold, " army ", G.army)
	map.army_pc.refresh(); await get_tree().create_timer(0.3).timeout; await _snap("evo_army1")
	map.army_pc.visible = false
	map.start_battle.emit("x:test", [["wolf", 20], ["archer_e2", 30]], "test"); await get_tree().create_timer(3.5).timeout
	var foes := []; var mine := []
	for u in battle.units:
		if u.side == "foe": foes.append(u.t)
		else: mine.append(u.name())
	print("EVO battle mine ", mine, " foes ", foes)
	await _snap("evo_battle")
	for u in battle.units:
		if u.t == "archer_e3":
			var v = battle.view; v.target = v.hex_pos(u.c, u.r); v.dist = 5.5; v.pitch = 28.0; v.yaw = 30.0; v.update_camera()
	await get_tree().create_timer(0.8).timeout
	await _snap("evo_close")
	get_tree().quit()

func _prodshot() -> void:
	await get_tree().create_timer(0.3).timeout
	Snd.cfg.fog = false; G.slot = 1; G.new_game(); G.land = 0; G.gold = 9000
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	var sites := []
	for v in map.objs: if map.objs[v].kind == "site": sites.append(v)
	print("PROD sites ", sites.size())
	map.site_interact(sites[0]); await _snap("prod_build"); map.panel_btns.get_child(0).emit_signal("pressed"); await get_tree().create_timer(0.3).timeout
	for i in range(1, sites.size()):
		var k: String = map.objs[sites[i]].key; G.prod[k] = {"r": map.objs[sites[i]].r, "land": 0, "lvl": 3}; map._respawn_obj(sites[i])
	print("PROD built ", G.prod.keys(), " gold ", G.gold)
	var r0: Dictionary = G.res.duplicate()
	G.play_t += 610.0; map._prod_tick()
	print("PROD res ", r0, " -> ", G.res); G.play_t -= 610.0; map._world_tick() if map.has_method("_world_tick") else null
	map.hero.position = map.hex_pos(sites[0]) + Vector3(0.8, 0, 0.8); map.dist = 10.0; await get_tree().create_timer(1.2).timeout
	await _snap("prod_map")
	map.site_interact(sites[0]); await _snap("prod_built")
	get_tree().quit()

func _runeshot() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; G.gold = 9000; G.res = {"ore": 20, "herb": 20, "hide": 20}
	for id in ["weapon_sfire", "armor_3", "ring_e3", "excal"]: G.give_item(id)
	G.eq["weapon"] = "excal"; G.eq["armor"] = "armor_3"; G.eq["ring"] = "ring_e3"
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	var a0: float = G.bonus().atk
	G.apply_rune("excal", "fire"); G.apply_rune("armor_3", "life")
	print("RUNE atk ", a0, " -> ", G.bonus().atk, " hhp ", G.bonus().hhp, " gold left ", G.gold, " res ", G.res)
	G.save(); G.ench = {}; G.load_game(1)
	print("RUNE saved ench ", G.ench)
	map.open_forge(); await get_tree().create_timer(0.6).timeout; await _snap("rune_forge")
	map.dlg.queue_free(); await get_tree().create_timer(0.2).timeout
	G.give_item("weapon_sfire"); G.ench["weapon_sfire"] = "vamp"
	map.open_hero(); await get_tree().create_timer(0.5).timeout; map.hero_pc.sel = "eq:weapon"; map.hero_pc.refresh(); await _snap("rune_hero")
	get_tree().quit()

func _heroshot() -> void:
	await get_tree().create_timer(0.3).timeout
	_new_game_dialog(); dlg._hero = "bohdana"; dlg._upd_ng(); await get_tree().create_timer(0.8).timeout; await _snap("h_newgame"); dlg.queue_free()
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.hero_id = "bohdana"; G.new_game(); G.land = 0
	G.give_item("weapon_0"); G.eq["weapon"] = "weapon_0"; G.give_item("cloak_0"); G.eq["cloak"] = "cloak_0"
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.open_hero(); await get_tree().create_timer(0.8).timeout; await _snap("h_panel"); map.hero_pc.visible = false
	G.eq["weapon"] = "excal"; G.give_item("excal")
	map.start_battle.emit("x:test", [["wolf", 10]], "test"); await get_tree().create_timer(3.0).timeout
	for u in battle.units:
		if u.t == "captain":
			var v = battle.view; v.target = v.hex_pos(u.c, u.r); v.dist = 5.0; v.pitch = 22.0; v.yaw = 60.0; v.update_camera()
	await get_tree().create_timer(0.8).timeout
	await _snap("h_battle")
	get_tree().quit()

func _itemtest() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0
	print("ITEM migrate ", G.migrate_id("weapon.1.fire"), " ", G.migrate_id("ring.3.kings"), " ", G.migrate_id("dawn"), " ", G.migrate_id("zzz"))
	var per := {}
	for k in Db.ITEMS.items:
		var it: Dictionary = Db.ITEMS.items[k]; var key := "%s/%d" % [it.slot, int(it.tier)]; per[key] = int(per.get(key, 0)) + 1
	print("ITEM total ", Db.ITEMS.items.size(), " weapon ", [per.get("weapon/1"), per.get("weapon/2"), per.get("weapon/3"), per.get("weapon/4")])
	for sl in Db.ITEMS.sets.fire.slots:
		var id := "%s_sfire" % sl; G.give_item(id); G.eq[sl] = id
	print("ITEM sets ", G.set_counts(), " bonus ", G.set_bonuses())
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.open_hero(); await get_tree().create_timer(0.3).timeout
	map.hero_pc.sel = "eq:weapon"; map.hero_pc.refresh(); await _snap("item_set")
	map.hero_pc.visible = false
	var rr := RandomNumberGenerator.new(); rr.seed = 5; var legs := 0
	for i in 400: if int(G.item(G.roll_item(8, rr)).tier) == 4: legs += 1
	print("ITEM legendary drops /400 at land 8: ", legs)
	get_tree().quit()

func _featshot() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; G.gold = 20000; G.lvl = 12
	G.pet = {"t": "porcupine", "lvl": 10, "xp": 0}; G.banner = {"c": 1, "e": "dragon-head"}
	G.vet = {"archer": 25}; G.vet_n = {"archer": "Сірі Вовки"}
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	# ялинка біля замку
	map.cursor = map.castle; map.yaw = 20.0; map.dist = 11.0
	var cp: Vector3 = map.hex_pos(map.castle)
	map.hero.position = cp; await get_tree().create_timer(1.5).timeout
	await _snap("f_xmas")
	map.hero.position = map.hex_pos(map.hero_pos)
	# маг
	map._mg_t = 0.0; map._mage_tick()
	var mv := Vector2i(-1, -1); for v in map.objs: if map.objs[v].kind == "mage": mv = v
	print("FEAT mage ", mv)
	if mv.x >= 0: map.mage_interact(mv); await _snap("f_mage"); map._hide_panel()
	# швидкий найм біля замку
	map.hero_pos = map.castle; print("FEAT near castle ", map.near_castle())
	map.open_map_menu(); await _snap("f_pause"); map._hide_panel()
	# прапор
	map.open_banner(); await get_tree().create_timer(0.4).timeout; await _snap("f_banner"); map.dlg.queue_free()
	# сумка з порівнянням
	for id in ["dawn", "berserk"]: G.give_item(id)
	map.open_hero(); await get_tree().create_timer(0.4).timeout; await _snap("f_bag"); map.hero_pc.visible = false
	# сфінкс на 2-й землі
	G.land = 1; G.visited[1] = true; _make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	var sv := Vector2i(-1, -1); for v in map.objs: if map.objs[v].kind == "sphinx": sv = v
	print("FEAT sphinx ", sv)
	if sv.x >= 0:
		map.hero.position = map.hex_pos(sv) + Vector3(1, 0, 1); map.dist = 9.0; await get_tree().create_timer(1.2).timeout
		map.sphinx_interact(sv); await _snap("f_sphinx"); map._hide_panel()
	# бій: король голок, ветерани, прапор
	G.army = [["archer", 30], ["knight", 6]]
	map.start_battle.emit("x:test", [["wolf", 20]], "test"); await get_tree().create_timer(3.5).timeout
	var names := []
	for u in battle.units: if u.side == "me": names.append(u.name())
	print("FEAT battle ", names)
	await _snap("f_battle")
	get_tree().quit()

func _jax(ax: int, v: float) -> void:
	var ev := InputEventJoypadMotion.new(); ev.axis = ax; ev.axis_value = v; ev.device = 0; Input.parse_input_event(ev)

func _radialtest() -> void:
	await get_tree().create_timer(0.3).timeout
	Snd.cfg.bigui = true
	G.slot = 1; G.new_game(); G.land = 0
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	var dk = find_child("DeckUI", false, false)
	# короткий Y — герой
	await _ptap(JOY_BUTTON_Y); await get_tree().create_timer(0.3).timeout
	print("RADIAL tap Y hero: ", "OK" if map.hero_open() else "BAD"); map.hero_pc.visible = false; map.refresh()
	await get_tree().create_timer(0.3).timeout
	# затиснути Y — кругове меню, стік на «Журнал» (4-й із 9), відпустити
	_pjb(JOY_BUTTON_Y, true); await get_tree().create_timer(0.6).timeout
	var a := -PI / 2.0 + TAU * 3 / 9.0
	_jax(JOY_AXIS_RIGHT_X, cos(a)); _jax(JOY_AXIS_RIGHT_Y, sin(a)); await get_tree().create_timer(0.3).timeout
	await _snap("radial_map")
	print("RADIAL open: ", dk._radial != null, " sel ", dk._r_sel)
	_jax(JOY_AXIS_RIGHT_X, 0.0); _jax(JOY_AXIS_RIGHT_Y, 0.0)
	_pjb(JOY_BUTTON_Y, false); await get_tree().create_timer(0.6).timeout
	print("RADIAL journal opened: ", "OK" if (map.dlg != null and is_instance_valid(map.dlg)) else "BAD")
	if map.dlg and is_instance_valid(map.dlg): map.dlg.queue_free()
	await get_tree().create_timer(0.3).timeout
	# пауза
	map.open_map_menu(); await get_tree().create_timer(0.4).timeout; await _snap("pause_menu"); map._hide_panel()
	# армія у великому інтерфейсі
	G.army = [["knight", 12], ["archer", 30], ["monk", 15], ["sword", 40], ["priest", 9]]
	map.open_army(); await get_tree().create_timer(0.4).timeout; await _snap("bigui_army"); map.army_pc.visible = false
	# бій: затиснути Y — заклинання
	G.army = [["knight", 12], ["archer", 30]]
	map.start_battle.emit("x:test", [["wolf", 20]], "test"); await get_tree().create_timer(3.0).timeout
	for i in 8:
		var cu = battle.cur()
		if cu != null and cu.side == "me" and not battle.busy: break
		await get_tree().create_timer(1.0).timeout
	_pjb(JOY_BUTTON_Y, true); await get_tree().create_timer(0.6).timeout
	await _snap("radial_battle")
	print("RADIAL battle items: ", dk._r_items.size())
	_pjb(JOY_BUTTON_B, true); _pjb(JOY_BUTTON_B, false); _pjb(JOY_BUTTON_Y, false)
	await get_tree().create_timer(0.3).timeout
	print("RADIAL closed by B: ", "OK" if dk._radial == null else "BAD")
	get_tree().quit()

## чисті кадри без інтерфейсу для обкладинок Steam
func _hide_ui(root: Node, keep: Node) -> void:
	for c in root.get_children():
		if c == keep: continue
		if c is CanvasItem: (c as CanvasItem).visible = false
func _artshot() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 3; G.lvl = 20
	_make_map(); await get_tree().create_timer(2.5).timeout; map._hide_panel()
	_hide_ui(self, map); _hide_ui(map, null)
	Snd.cfg.weather = false
	for spec in [[20.0, 48.0, 22.0, "a"], [140.0, 40.0, 26.0, "b"], [260.0, 52.0, 20.0, "c"]]:
		map.yaw = spec[0]; map.pitch = spec[1]; map.dist = spec[2]
		await get_tree().create_timer(1.6).timeout
		await _snap("art_map_" + spec[3])
	map.start_battle.emit("x:art", [["dragon", 3], ["troll", 20], ["orc", 40]], "art")
	await get_tree().create_timer(3.5).timeout
	_hide_ui(self, battle); _hide_ui(battle, null)
	var v = battle.view; v.pitch = 32.0; v.dist = v.dist * 0.8; v.yaw = 25.0; v.update_camera()
	await get_tree().create_timer(1.0).timeout
	await _snap("art_battle")
	get_tree().quit()

func _deckpanels() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; G.lvl = 15; G.gold = 50000
	G.army = [["knight", 12], ["archer", 30], ["monk", 15], ["sword", 40], ["priest", 9]]
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.open_army(); await _snap("dp_army"); map.army_pc.visible = false
	map.open_skills(); await _snap("dp_skills"); map.skills_pc.visible = false
	map.open_hero(); await _snap("dp_hero"); map.hero_pc.visible = false; map.refresh()
	map.open_castle(); await get_tree().create_timer(0.5).timeout; await _snap("dp_castle"); map.close_castle()
	map.open_map_menu(); await get_tree().create_timer(0.5).timeout; await _snap("dp_menu")
	get_tree().quit()

func _achshot() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0
	G.medals = {"win10": true, "fort3": true, "family": true}; G._medals_migrate(); print("ACH migrated ", G.medals)
	G.stats.wins = 160; G.stats.kills = 3500; G.stats.flawless = 4; G.lvl = 12; G.stats.steps = 1200
	G.pet = {"t": "porcupine", "lvl": 7, "xp": 0}
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	var got := G.check_medals(); print("ACH got ", got, " pts ", G.medal_points(), " titles ", G.titles_open())
	for m in got: map.medal_toast(m)
	await get_tree().create_timer(0.7).timeout
	await _snap("ach_toast")
	G.title_on = "Непереможний"; map.refresh()
	map.open_journal("m"); await get_tree().create_timer(0.6).timeout
	await _snap("ach_journal")
	get_tree().quit()

func _petshot() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; G.pet = {"t": "porcupine", "lvl": 5, "xp": 0}
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.start_battle.emit("x:test", [["wolf", 20], ["goblin", 30]], "test")
	await get_tree().create_timer(3.0).timeout
	var ord := []
	for u in battle.order: ord.append("%s(%d)" % [u.t, u.count])
	print("PETSHOT order ", ord)
	await _snap("pet_battle")
	for u in battle.units:
		if u.t == "porcupine":
			var v = battle.view; v.target = v.hex_pos(u.c, u.r); v.dist = 7.0; v.pitch = 38.0
			for yw in [0.0, 120.0, 240.0]:
				v.yaw = yw; v.update_camera(); await _snap("pet_close%d" % int(yw))
			break
	var d := _dialog(); d.build_comps(map); await _snap("pet_comps")
	get_tree().quit()

func _pjb(b: int, on: bool) -> void:
	var ev := InputEventJoypadButton.new(); ev.button_index = b; ev.pressed = on; ev.device = 0; Input.parse_input_event(ev)

func _ptap(b: int) -> void:
	_pjb(b, true); await get_tree().create_timer(0.1).timeout; _pjb(b, false); await get_tree().create_timer(0.35).timeout

## тест геймпада на карті: хрестовина відносно екрана, A — іти, A у вікні — натискає кнопку
func _padmap() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.land = 0; _make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.cursor = map.hero_pos
	for spec in [[JOY_BUTTON_DPAD_UP, "u"], [JOY_BUTTON_DPAD_DOWN, "d"], [JOY_BUTTON_DPAD_LEFT, "l"], [JOY_BUTTON_DPAD_RIGHT, "r"]]:
		for yw in [0.0, 90.0, 200.0]:
			map.yaw = yw; await get_tree().create_timer(0.6).timeout
			var a: Vector2 = map.cam.unproject_position(map.hex_pos(map.cursor))
			await _ptap(spec[0])
			await get_tree().create_timer(0.2).timeout
			var b: Vector2 = map.cam.unproject_position(map.hex_pos(map.cursor))
			var d := b - a
			var ok := false
			match spec[1]:
				"u": ok = d.y < -1 and absf(d.y) > absf(d.x) * 0.5
				"d": ok = d.y > 1 and absf(d.y) > absf(d.x) * 0.5
				"l": ok = d.x < -1 and absf(d.x) > absf(d.y) * 0.5
				"r": ok = d.x > 1 and absf(d.x) > absf(d.y) * 0.5
			print("PADMAP dir %s yaw %d delta %s %s" % [spec[1], int(yw), d, "OK" if ok else "BAD"])
	map.yaw = 0.0
	# A — іти до курсора
	map.cursor = map.hero_pos; map._move_cursor("d"); map._move_cursor("d")
	var hp0: Vector2i = map.hero_pos
	await _ptap(JOY_BUTTON_A)
	await get_tree().create_timer(3.0).timeout
	print("PADMAP A walk %s -> %s %s" % [hp0, map.hero_pos, "OK" if map.hero_pos != hp0 else "BAD"])
	# A у вікні
	var hit := [0]
	for _i in 6: _pad_back()
	if map.shop_pc: map.shop_pc.visible = false
	map._hide_panel(); await get_tree().create_timer(0.3).timeout
	map._show_panel("Тест", [["Перша", func(): hit[0] = 1; map._hide_panel()], ["Друга", func(): hit[0] = 2; map._hide_panel()]], "")
	await get_tree().create_timer(0.5).timeout
	await _ptap(JOY_BUTTON_DPAD_DOWN)
	await _snap("p_panel")
	await _ptap(JOY_BUTTON_A)
	await get_tree().create_timer(0.4).timeout
	print("PADMAP panel A -> %d %s" % [hit[0], "OK" if hit[0] > 0 else "BAD"])
	get_tree().quit()

func _padshot() -> void:
	await get_tree().create_timer(0.5).timeout
	var d := _dialog(); d.build_padtest()
	var ev := InputEventJoypadButton.new(); ev.button_index = 0; ev.pressed = true; ev.device = 1; d._pt_input(ev)
	await _snap("p_padtest"); get_tree().quit()

func _newshot12() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.gold = 20000; G.lvl = 8; G.army = [["knight", 40], ["archer", 80]]
	G.pet = {"t": "wolf", "lvl": 7, "xp": 0}; G.engines = {"ram": true, "catapult": true}
	G.land = 0; _make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	var fv := Vector2i(-1, -1)
	for v in map.objs: if map.objs[v].kind == "foe" and not map.objs[v].get("guard", false): fv = v; break
	map._tip_pos = Vector2(500, 300); map.hover = fv; map._hover_tip(fv); await _snap("w_tip"); map._tip_lbl.visible = false
	map._gn_t = 0.0; map._gnome_tick()
	var gv := Vector2i(-1, -1); for v in map.objs: if map.objs[v].kind == "gnome": gv = v
	print("GNOME ", gv); if gv.x >= 0: map.gnome_interact(gv); await _snap("w_gnome"); map._hide_panel()
	G.play_t = 360.0; map._night_tick()
	var wv := Vector2i(-1, -1); for v in map.objs: if map.objs[v].kind == "wisp": wv = v
	print("WISP ", wv); if wv.x >= 0: map.wisp_interact(wv); await _snap("w_wisp"); map._hide_panel()
	map.open_engines(); await _snap("w_engines"); map._hide_panel()
	G.diary_add("Тестовий запис щоденника."); map.open_journal("w"); await _snap("w_diary"); map.dlg.queue_free()
	var fk := ""
	for v in map.objs: if map.objs[v].kind == "fort": fk = map.objs[v].key
	map.start_battle.emit("0:fort:test:fort", [["pike", 30], ["xbow", 20]], "test fort")
	await get_tree().create_timer(2.5).timeout
	battle._end_deploy(); await get_tree().create_timer(1.0).timeout
	print("SIEGE ", battle.siege, " me ", battle.units.filter(func(u): return u.side == "me").map(func(u): return "%s b_a%d" % [u.t, u.b_a]))
	await _snap("w_siege")
	get_tree().quit()

func _newshot11() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.gold = 9000; G.lvl = 12; G.army = [["knight", 40], ["archer", 80], ["priest", 20]]
	G.camp = 3; G.land = 35; _make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	print("CAMP3 biome ", map.biome, " land ", G.land_name(35))
	for v in map.objs: if map.objs[v].get("boss", false): print("BOSS ", map.objs[v].qname)
	await _snap("v_camp3")
	map.open_town(); await _snap("v_town"); map._hide_panel()
	G.cards = {"wolf": true, "goblin": true}; map.open_journal("c"); await _snap("v_cards"); map.dlg.queue_free()
	battle.force_river = true; map.biome = "swamp"
	map.start_battle.emit("x:test", [["wolf", 20], ["goblin", 40]], "test")
	await get_tree().create_timer(2.0).timeout
	battle._end_deploy(); await get_tree().create_timer(1.0).timeout
	var tc := {}; for v in battle.terr: tc[battle.terr[v]] = int(tc.get(battle.terr[v], 0)) + 1
	print("TERR ", tc)
	await _snap("v_river")
	get_tree().quit()

func _newshot10() -> void:
	await get_tree().create_timer(0.5).timeout
	await _snap("u_menu")
	_tutor_intro(4); await _snap("u_tutor"); dlg.queue_free()
	_start_tutor(4); await get_tree().create_timer(2.0).timeout
	print("TUT deploying ", battle.deploying, " siege ", battle.siege)
	await _snap("u_deploy")
	battle._end_deploy(); await get_tree().create_timer(1.0).timeout; print("TUT started round ", battle.round_n)
	battle.visible = false; battle.set_world(false); tut_id = -1
	G.slot = 1; G.new_game(); G.gold = 9000; G.lvl = 6; G.ship = true; G.army = [["knight", 40], ["archer", 80]]
	G.land = 0; _make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map._car_t = 0.0; map._caravan_tick()
	var cv := Vector2i(-1, -1); for v in map.objs: if map.objs[v].kind == "caravan": cv = v
	print("CARAVAN ", cv)
	if cv.x >= 0: map.caravan_interact(cv); await _snap("u_caravan"); map._hide_panel()
	map._voy_start(); await _snap("u_voyage"); map._hide_panel(); map.voy = {}
	G.path = ""; map.R["t"] = 2; map._path_offer(); await _snap("u_path"); map._hide_panel()
	map.open_journal("e"); await _snap("u_ency")
	get_tree().quit()

func _newshot9() -> void:
	await get_tree().create_timer(0.3).timeout
	var dl := _daily_spec(); print("DAILY ", dl.date, " ", dl.name, " vs ", dl.foe_n, " ", dl.foe)
	G.slot = 1; G.new_game(); G.gold = 9000; G.lvl = 6; G.army = [["knight", 40], ["archer", 80]]
	G.res = {"ore": 10, "herb": 8, "hide": 7}; G.build = {"dtowers": 2, "garrison": 3, "walls": 1}
	G.land = 0; _make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	var nres := 0; for v in map.objs: if map.objs[v].kind == "res": nres += 1
	print("RES nodes ", nres)
	pad_mode = true; Snd.subtitle.emit("Жерці можуть благословити ваше військо: +2 до атаки й захисту.")
	await _snap("t_padmap")
	map.open_forge(); await _snap("t_forge")
	map.dlg.queue_free(); Snd.subtitle.emit("")
	map.dun = {"key": "x", "i": 0, "rooms": map._dun_gen(3), "gold": 0, "floor": 3}; print("DUN floor3 ", map.dun.rooms, " k ", map._dun_k())
	map._dun_room(); await _snap("t_dun"); map._hide_panel(); map.dun = {}
	map.start_raid(); map._hide_panel(); map.open_castle(); await get_tree().create_timer(2.0).timeout
	print("DEF units ", battle.units.filter(func(u): return u.side == "me" and u.pet).map(func(u): return "%s×%d" % [u.t, u.count]))
	await _snap("t_defbattle")
	get_tree().quit()

func _newshot8() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.gold = 5000; G.lvl = 6; G.army = [["knight", 40], ["archer", 80], ["priest", 20]]
	G.land = 0; _make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map.start_raid(); await _snap("s_raidpanel"); map._hide_panel()
	print("RAID key ", map._raid_key, " cell ", map._raid_cell)
	map.open_castle()
	await get_tree().create_timer(2.0).timeout
	print("SIEGE_DEF ", battle.siege_def, " walls ", battle.walls.size(), " me struct ", battle.units.filter(func(u): return u.side == "me" and u.has("struct")).size())
	await _snap("s_raidbattle")
	battle._set_auto(true); Engine.time_scale = 6.0
	while battle.over == "": await get_tree().create_timer(0.5).timeout
	Engine.time_scale = 1.0
	print("RESULT ", battle.over, " rec ", battle.rec.size())
	battle.play_replay(); await get_tree().create_timer(3.0).timeout
	await _snap("s_replay")
	print("REPLAYING ", battle.replaying)
	battle._rep_stop = true
	while battle.replaying: await get_tree().create_timer(0.3).timeout
	print("REPLAY DONE panel ", battle.result_panel.visible)
	get_tree().quit()

func _newshot7() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.gold = 30000; G.lvl = 20; G.hclass = "warrior"; G.army = [["knight", 60], ["archer", 120], ["priest", 30]]
	G.comps = ["lina"]; G.cmd = {"lina": "archer"}
	G.land = 0; _make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	map._prestige_offer(); await _snap("r_prestige"); map.panel_btns.get_child(0).pressed.emit()
	print("PRESTIGE ", G.prestige, " def ", G.bonus().def)
	map.open_comps(); await _snap("r_comps")
	map.dlg.queue_free()
	map.start_cquest("lina"); print("CQ ", G.cquests)
	map.advisor(); await _snap("r_advisor"); map._hide_panel()
	map.toggle_mark(map.hero_pos + Vector2i(2, 0))
	map.auto_go(); await get_tree().create_timer(1.0).timeout; print("AUTOGO busy ", map.busy)
	await get_tree().create_timer(3.0).timeout
	G.play_t = 360.0; map._night_tick()
	var nn := 0; for v in map.objs: if map.objs[v].get("night", false): nn += 1
	print("NIGHT foes ", nn)
	G.play_t = 0.0; map._night_tick()
	nn = 0; for v in map.objs: if map.objs[v].get("night", false): nn += 1
	print("DAY foes ", nn)
	G.lore = {"0": true, "4": true}; map.open_journal("l"); await _snap("r_lore"); map.dlg.queue_free()
	map.open_tourney(); await _snap("r_tourney"); map._hide_panel()
	var fv := Vector2i(-1, -1)
	for v in map.objs: if map.objs[v].kind == "foe" and not map.objs[v].get("guard", false) and not G.done.has(map.objs[v].key): fv = v; break
	var o: Dictionary = map.objs[fv]
	map.start_battle.emit(o.key, map.foe_group(o).st, "test")
	await get_tree().create_timer(1.5).timeout
	print("CMD ", battle.cmd_t)
	await _snap("r_battle")
	get_tree().quit()

func _newshot6() -> void:
	await get_tree().create_timer(0.3).timeout
	G.slot = 1; G.new_game(); G.gold = 20000; G.lvl = 10
	_intro.call_deferred(); await get_tree().create_timer(1.5).timeout; await _snap("q_intro")
	await get_tree().create_timer(17.0).timeout
	if map == null: _make_map()
	await get_tree().create_timer(1.5).timeout; map._hide_panel()
	var sv := Vector2i(-1, -1)
	for v in map.objs: if map.objs[v].kind == "secret": sv = v
	print("SECRET ", sv, " ", map.objs.get(sv, {}).get("sub", "-"))
	if sv.x >= 0: map.secret_interact(sv); await _snap("q_secret"); map._hide_panel()
	G.relics = {"frag:sviatoslav": 2}; G.fatigue = 65
	for t in ["d", "s"]: map.open_journal(t); await _snap("q_j" + t); map.dlg.queue_free()
	map._dlg_call("build_wagon"); await _snap("q_wagon"); map.dlg.queue_free()
	map.open_castle(); map._dlg_call("build_presets"); await _snap("q_presets"); map.dlg.queue_free(); map.close_castle()
	map.open_map_menu(); await _snap("q_menu"); map._hide_panel()
	map.photo_mode(true); await _snap("q_photo"); map.photo_mode(false)
	print("RELIC ", G.relic_frag("sviatoslav"), " atk ", G.bonus().atk)
	G.camp = 2; G.land = 35; _make_map(); await get_tree().create_timer(2.0).timeout
	for v in map.objs: if map.objs[v].get("boss", false): print("BOSS2 ", map.objs[v].qname)
	print("TITLE ", G.land_name(35), " mult ", G.foe_mult())
	get_tree().quit()

func _newshot5() -> void:
	await get_tree().create_timer(0.3).timeout
	_hotseat_dialog(); await _snap("p_hotdlg"); dlg.queue_free()
	_hot = [0, 2]; _start_hotseat()
	await get_tree().create_timer(1.5).timeout
	for i in 40:
		var s0 = battle.cur()
		if s0 and battle.flipped: break
		if s0 and not battle.busy: battle._on_wait() if s0.side == "me" else null
		await get_tree().create_timer(0.4).timeout
	print("HOT flipped ", battle.flipped, " cur ", battle.cur().t if battle.cur() else "-", " side ", battle.cur().side if battle.cur() else "-")
	await _snap("p_hot")
	battle._end_battle("lose"); battle.finished.emit("lose")
	print("HOT result ", battle.result_lbl.text.substr(0, 60))
	await get_tree().create_timer(0.5).timeout
	G.slot = 1; G.new_game(); G.gold = 20000; G.lvl = 10; G.army = [["knight", 80], ["archer", 150], ["griffin", 30]]
	G.pet = {"t": "bear", "lvl": 3, "xp": 0}; G.book["holy"] = true; G.book["roots"] = true
	G.land = 0; _make_map(); await get_tree().create_timer(2.0).timeout
	await _snap("p_season")
	map._hide_panel()
	var fv := Vector2i(-1, -1)
	for v in map.objs: if map.objs[v].kind == "foe" and not map.objs[v].get("guard", false): fv = v; break
	var o: Dictionary = map.objs[fv]; var g: Dictionary = map.foe_group(o)
	var ratio: float = map._power(g.st) / map._power(G.army)
	print("QUICK ratio ", ratio)
	map._interact(fv); await _snap("p_quick")
	var a0 := 0; for a in G.army: a0 += int(a[1])
	map.quick_battle(o, g, ratio); await get_tree().create_timer(0.5).timeout
	var a1 := 0; for a in G.army: a1 += int(a[1])
	print("QUICK army ", a0, " -> ", a1, " done ", G.done.has(o.key), " gold ", G.gold)
	map.open_comps(); await _snap("p_pets"); map.dlg.queue_free()
	map.open_duel(); print("CODE ", map.parse_code(map.army_code())); await _snap("p_duel"); map.dlg.queue_free()
	var fv2 := Vector2i(-1, -1)
	for v in map.objs: if map.objs[v].kind == "foe" and not G.done.has(map.objs[v].key) and not map.objs[v].get("guard", false): fv2 = v; break
	var o2: Dictionary = map.objs[fv2]
	map.start_battle.emit(o2.key, map.foe_group(o2).st, "pet")
	await get_tree().create_timer(1.5).timeout
	print("PET in battle ", battle.units.filter(func(u): return u.pet).size())
	for u in battle.units:
		if u.side == "foe": battle.cast(battle._spell("holy"), u); break
	await _snap("p_battle")
	battle._set_auto(true); await battle.finished
	await get_tree().create_timer(0.5).timeout
	print("ARMY after ", G.army)
	get_tree().quit()

func _newshot4() -> void:
	await get_tree().create_timer(0.3).timeout
	_new_game_dialog(); dlg._hero = "zoryana"; dlg._upd_ng(); await _snap("m_newgame"); dlg.queue_free()
	_trials_dialog(); await _snap("m_trials"); dlg.queue_free()
	G.slot = 1; G.hero_id = "bohdana"; G.new_game(); G.gold = 9000; G.lvl = 6
	G.ux["sword"] = 500
	G.land = 3; G.visited[3] = true
	_make_map(); await get_tree().create_timer(2.0).timeout; map._hide_panel()
	print("FOG hidden ", map.fog.count(0), " shown objs ", map.obj_nodes.values().filter(func(n): return n.visible).size(), "/", map.obj_nodes.size())
	await _snap("m_fog")
	map.open_castle(); await get_tree().create_timer(0.3).timeout
	map.castle_list.get_parent().scroll_vertical = 2000; await _snap("m_elite"); map.close_castle()
	map.open_arena(); await _snap("m_arena"); map._hide_panel()
	map.open_trade(); await _snap("m_trade"); map.dlg.queue_free()
	G.seen["griffin"] = true
	var d2 = preload("res://scripts/Menus.gd").new(); map.add_child(d2); d2.build_viewer(map, "griffin"); await get_tree().create_timer(0.8).timeout; await _snap("m_viewer"); d2.queue_free()
	G.wboss_t = 1.0; G.play_t = 5.0; map._wboss_check()
	var wb := 0
	for v in map.objs: if map.objs[v].get("wboss", false): wb += 1
	print("WBOSS ", wb)
	map.open_hero(); await get_tree().create_timer(0.5).timeout; await _snap("m_hero")
	get_tree().quit()

func _newshot3() -> void:
	await get_tree().create_timer(0.3).timeout
	_menu3d(true)
	await get_tree().create_timer(1.5).timeout
	await _snap("k_menu")
	G.slot = 1; G.new_game(); G.gold = 50000; G.lvl = 8; G.karma = 5
	G.eq["weapon"] = "weapon_sfire" if Db.ITEMS.items.has("weapon_sfire") else G.eq.get("weapon", "")
	G.land = 4; G.visited[4] = true
	_make_map()
	await get_tree().create_timer(2.0).timeout
	map._hide_panel()
	map.open_castle(); map.open_build(); await _snap("k_build")
	map.dlg._rebuild(func(): pass)
	G.build = {"barracks": 3, "treasury": 1}
	map.dlg.queue_free(); map._fill_castle(); await _snap("k_castle"); map.close_castle()
	var dv := Vector2i(-1, -1)
	for v in map.objs: if map.objs[v].kind == "dungeon": dv = v
	print("DUNGEON ", dv)
	if dv.x >= 0:
		map.hero.position = map.hex_pos(dv) + Vector3(1.5, 0, 1.5)
		map.dungeon_interact(dv); await _snap("k_dun0"); map._hide_panel()
		map._dun_start(map.objs[dv].key)
		await _snap("k_dun1")
		print("ROOMS ", map.dun.rooms)
	map._hide_panel(); map.cutscene(map.hex_pos(map.castle), 3.0)
	await get_tree().create_timer(1.5).timeout
	await _snap("k_cut")
	get_tree().quit()

func _newshot2() -> void:
	await get_tree().create_timer(0.5).timeout
	G.slot = 1; G.hclass = "warrior"; G.diff = 1; G.new_game()
	G.lvl = 12; G.gold = 60000; G.spirit = 3; G.army = [["knight", 40], ["archer", 60], ["griffin", 12], ["priest", 20]]
	var fl := -1; var hl := -1
	for l in Db.REGS.size():
		if int(Db.REGS[l].get("t", 0)) >= 2 and fl < 0: fl = l
	G.land = fl; G.visited[fl] = true
	_make_map()
	await get_tree().create_timer(2.0).timeout
	var fv := Vector2i(-1, -1); var hv := Vector2i(-1, -1); var sea := 0
	for v in map.objs:
		if map.objs[v].kind == "fort": fv = v
		if map.objs[v].kind == "harbor": hv = v
		if map.objs[v].get("sea", false): sea += 1
	print("FORT land ", fl, " at ", fv, " harbor ", hv, " sea ", sea)
	for t in ["q", "b", "m"]:
		G.seen["wolf"] = true; G.seen["knight"] = true
		map.open_journal(t); await _snap("j_" + t); map.dlg.queue_free()
	map.open_comps(); await _snap("j_comps"); map.dlg.queue_free()
	map.open_family(); await _snap("j_family"); map.dlg.queue_free()
	for id in ["weapon.1.str", "ring.1.str", "boots.1.str", "boots.1.fire", "boots.1.ice"]: if Db.ITEMS.items.has(id): G.give_item(id)
	map.open_forge(); await _snap("j_forge"); map.dlg.queue_free()
	var rng := RandomNumberGenerator.new(); rng.randomize()
	map._start_event("merchant", rng); await _snap("j_event"); map._hide_panel()
	G.ship = true
	open_settings(); dlg._rebuild(dlg.build_keys); await _snap("j_keys"); dlg.queue_free()
	if fv.x >= 0:
		map.fort_interact(fv); await _snap("j_fortpanel"); map._hide_panel()
		var o: Dictionary = map.objs[fv]
		map.start_battle.emit(o.key, o.st, "облога")
		await get_tree().create_timer(1.5).timeout
		print("SIEGE units ", battle.units.filter(func(u): return u.has("struct")).size(), " walls ", battle.walls.size(), " rage ", battle.rage)
		battle.rage = 100
		for u in battle.units:
			if u.side == "foe" and not u.has("struct"):
				battle.cast(battle._spell("s_strike"), u); break
		await get_tree().create_timer(0.15).timeout
		await _snap("j_siege")
		battle._set_auto(true)
		var res = await battle.finished
		print("SIEGE RESULT ", res, " forts ", G.forts, " spirit ", G.spirit, " xp ", G.spirit_xp)
		await get_tree().create_timer(1.5).timeout
		await _snap("j_after")
	print("MEDALS ", G.check_medals())
	get_tree().quit()

# перевірка нових можливостей: меню, нова гра, мінікарта, погода, суперник, бій з місцевістю, сувої
func _newshot() -> void:
	await get_tree().create_timer(0.5).timeout
	await _snap("n_menu")
	_new_game_dialog(); dlg._cls = "mage"; dlg._diff = 2; dlg._upd_ng()
	await _snap("n_newgame")
	dlg.queue_free()
	G.slot = 1; G.hclass = "mage"; G.diff = 2; G.new_game()
	print("CLASS mage int ", G.hero_int(), " mana ", G.mana_max(), " book ", G.book, " lead ", G.lead_total())
	G.land = 13; G.visited[13] = true; G.lvl = 6; G.gold = 5000
	for id in Db.ITEMS.sets.fire.slots.map(func(sl): return "%s_sfire" % sl):
		if Db.ITEMS.items.has(id): G.give_item(id); G.eq[str(Db.ITEMS.items[id].slot)] = id
	print("SETS ", G.set_counts(), " ", G.set_bonuses(), " atk ", G.bonus().atk)
	_make_map()
	await get_tree().create_timer(2.5).timeout
	print("LAND ", map.R.name, " biome ", map.biome)
	var rv := Vector2i(-1, -1)
	for v in map.objs: if map.objs[v].get("rival", false): rv = v
	print("RIVAL at ", rv, " ", map.objs.get(rv, {}).get("qname", "-"))
	var foes0 := {}
	for v in map.objs: if map.objs[v].kind == "foe": foes0[map.objs[v].key] = v
	for i in 4: map._ai_tick(); await get_tree().create_timer(1.0).timeout
	var moved := 0
	for v in map.objs: if map.objs[v].kind == "foe" and foes0.get(map.objs[v].key, v) != v: moved += 1
	print("MOVED foes ", moved)
	map._hide_panel()
	await _snap("n_map")
	G.play_t = 360.0; map._daynight()
	await _snap("n_night")
	G.play_t = 0.0; map._daynight()
	map.open_scrolls()
	await _snap("n_scrolls")
	map.dlg.queue_free()
	open_settings()
	await _snap("n_settings")
	dlg.queue_free()
	map.open_map_menu()
	await _snap("n_mapmenu")
	map._hide_panel()
	G.book["mshield"] = true; G.book["rally"] = true
	var fv := Vector2i(-1, -1)
	for v in map.objs: if map.objs[v].kind == "foe" and not map.objs[v].get("guard", false) and not map.objs[v].get("rival", false): fv = v; break
	var o: Dictionary = map.objs[fv]
	map.start_battle.emit(o.key, map.foe_group(o).st, "test")
	print("TERR ", battle.terr.size(), " rocks ", battle.xrocks.size(), " locked ", battle.hb.locked)
	await get_tree().create_timer(1.5).timeout
	for i in 6:
		var s0 = battle.cur()
		if s0 and s0.side == "me" and battle.active_of(s0) != "":
			battle.use_active(); print("ACT ", s0.t, " ", battle.active_of(s0)); break
		await get_tree().create_timer(0.5).timeout
	await _snap("n_battle")
	battle._set_auto(true)
	var res = await battle.finished
	print("BATTLE ", res, " wins ", G.stats)
	await get_tree().create_timer(1.0).timeout
	# інший слот і збереження
	_slots_dialog(false)
	await _snap("n_slots")
	print("SLOTS ", G.slot_info(0), " | ", G.slot_info(1), " | ", G.slot_info(3))
	get_tree().quit()

func _lineup() -> void:
	await get_tree().create_timer(0.5).timeout
	setup_box.get_parent().get_parent().visible = false; menu_bg.visible = false
	battle.visible = true; battle.set_world(true)
	battle.start([["archer", 1]], [["archer", 1]], "lineup")
	for u in battle.units: battle.view.squads[u].root.visible = false
	var v = battle.view
	var ts := ["archer", "sword", "knight", "paladin", "templar", "pike", "elf", "dwarf", "mage", "priest", "jarl", "inquis", "halberd", "boneshot", "wolfrider"]
	for i in ts.size():
		var spec: Dictionary = v._model(ts[i])
		var m: Node3D = v._make_model(spec)
		m.position = v.hex_pos(2, 2) + Vector3((i % 5) * 1.6, 0, (i / 5) * 1.9); v.add_child(m); m.rotation.y = PI * 0.12
		v.play(m, spec.idle, true)
	v.dist = 9.0; v.pitch = 28.0; v.target = v.hex_pos(2, 2) + Vector3(3.2, 0.6, 2.2); v.cam.h_offset = 0.0; v.cam.v_offset = 0.0; v.update_camera()
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_lineup.png")
	get_tree().quit()

# перевірка прохідності всіх земель: від героя й від кожного порталу до всіх об'єктів
func _pathtest() -> void:
	await get_tree().create_timer(0.3).timeout
	G.new_game()
	var bad_total := 0
	for l in Db.REGS.size():
		G.land = l; G.from_land = -1; G.pos = {}
		var mp = preload("res://scripts/Map3D.gd").new()
		add_child(mp)
		var starts := [mp.hero_pos]
		for p in mp.portal_to: starts.append(p)
		var bad := []
		for st in starts:
			var reach: Dictionary = mp.reach_from(st)
			for v in mp.objs:
				var o: Dictionary = mp.objs[v]
				var ok := false
				if o.get("sea", false): ok = true
				elif o.kind in ["bld", "castle", "portal", "foe", "fort", "harbor", "dungeon", "secret", "sphinx", "mage", "gnome", "caravan", "wisp", "site"]:
					for i in 6:
						if reach.has(mp.nbr(v, i)): ok = true
					if reach.has(v): ok = true
				else:
					ok = reach.has(v)
				if not ok: bad.append("%s %s з %s" % [o.kind, v, st])
		if bad.size() or l % 6 == 0: print("LAND %d %s: об'єктів %d, недосяжних %d %s" % [l, Db.REGS[l].name, mp.objs.size(), bad.size(), str(bad.slice(0, 6)) if bad.size() else ""])
		bad_total += bad.size()
		mp.queue_free()
		await get_tree().process_frame
	print("PATHTEST TOTAL BAD ", bad_total)
	get_tree().quit()

func _qshot() -> void:
	await get_tree().create_timer(0.5).timeout
	G.new_game(); G.gold = 5000; _make_map()
	await get_tree().create_timer(1.2).timeout
	var tav := Vector2i(-1, -1); var mk := Vector2i(-1, -1); var bar := Vector2i(-1, -1)
	for v in map.objs:
		var o: Dictionary = map.objs[v]
		if o.kind == "bld":
			print("BLD ", v, " ", o.file, " ", o.role)
			if o.role == "tavern": tav = v
			if o.role == "artshop": mk = v
			if o.role == "unitshop": bar = v
	map.hero.position = map.hex_pos(tav) + Vector3(2, 0, 2)
	map.dist = 13.0
	await get_tree().create_timer(1.2).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_q0.png")
	map.bld_interact(tav)
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_q1.png")
	map.panel_btns.get_child(0).pressed.emit()
	await get_tree().create_timer(0.5).timeout
	print("QUESTS ", G.active_quests())
	# усі типи квестів: прогнати кілька
	for i in 6:
		var nq: Dictionary = map._make_quest(Vector2i(map.castle.x + 1, map.castle.y - 2)); G.qn += 1
		print("TYPE ", nq.get("type"), " ", nq.get("title"), " ", nq.get("reward"))
	map.bld_interact(mk)
	await get_tree().create_timer(0.3).timeout
	map.panel_btns.get_child(0).pressed.emit()
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_shop1.png")
	map.shop_pc.closed.emit()
	map.bld_interact(bar)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_shop2.png")
	map.shop_pc.closed.emit()
	map.open_army()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_army2.png")
	get_tree().quit()

func _popshot() -> void:
	await get_tree().create_timer(0.5).timeout
	G.new_game(); _make_map()
	await get_tree().create_timer(1.0).timeout
	# справжній бій із трофеєм
	var fv := Vector2i(-1, -1)
	for v in map.objs:
		if map.objs[v].kind == "foe" and map.objs[v].get("guard", false): fv = v; break
	G.army = [["knight", 30], ["archer", 60]]; G.lead = 3000
	var o: Dictionary = map.objs[fv]
	map.start_battle.emit(o.key, map.foe_group(o).st, "трофей")
	battle._set_auto(true)
	await battle.finished
	G.give_item("excal"); map.item_popup("excal", "Легендарний артефакт!")
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_pop.png")
	print("POP open ", map.popup_open(), " queue ", map._pop_queue.size(), " bag ", G.bag)
	map.pop_pc.find_children("*", "Button", true, false)[0].pressed.emit()
	await get_tree().create_timer(0.6).timeout
	print("second popup ", map.popup_open())
	if map.popup_open(): map.pop_pc.find_children("*", "Button", true, false)[0].pressed.emit()
	await get_tree().create_timer(0.6).timeout
	print("after equip eq ", G.eq, " open ", map.popup_open())
	get_viewport().get_texture().get_image().save_png("/tmp/zv_pop2.png")
	get_tree().quit()

func _skshot() -> void:
	await get_tree().create_timer(0.5).timeout
	G.new_game(); G.sp = 12; G.hsp = 5
	for id in ["atk", "atk", "archery", "def", "lead", "hvit", "hvit", "hstr", "hregen"]: G.sk_learn(id)
	_make_map()
	await get_tree().create_timer(1.0).timeout
	map.open_skills(); map.skills_pc.tab = 3; map.skills_pc.sel = "hblade"; map.skills_pc.refresh()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_skills.png")
	map.skills_pc.tab = 2; map.skills_pc.sel = ""; map.skills_pc.refresh()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_skills2.png")
	map.skills_pc.closed.emit()
	map.open_army()
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_army.png")
	print("SK ", G.sk, " sp ", G.sp, " hsp ", G.hsp, " lead ", G.lead_total(), " HS ", G.hero_unit_stats(), " BB atk ", G.battle_bonus().atk, " locked ", G.battle_bonus().locked)
	# бій з навичками
	map.army_pc.closed.emit()
	var fv := Vector2i(-1, -1)
	for v in map.objs:
		if map.objs[v].kind == "foe" and not map.objs[v].get("guard", false): fv = v; break
	var o: Dictionary = map.objs[fv]
	map.start_battle.emit(o.key, map.foe_group(o).st, "навички")
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_skbattle.png")
	battle._set_auto(true)
	var res = await battle.finished
	print("BATTLE ", res, " army ", G.army)
	get_tree().quit()

func _ovshot() -> void:
	await get_tree().create_timer(0.5).timeout
	G.new_game(); G.land = 5
	_make_map()
	await get_tree().create_timer(1.0).timeout
	# камера на легендарний артефакт
	for v in map.objs:
		if map.objs[v].kind == "art": map.hero.position = map.hex_pos(v) + Vector3(-3, 0, 2)
	map.dist = 16.0; map.pitch = 45.0
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_beacon.png")
	map.hero.position = map.hex_pos(map.hero_pos)
	map.open_overview()
	var ev := InputEventMouseMotion.new(); ev.position = map.overview.cell_pos(Vector2i(15, 10)); map.overview._gui_input(ev)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_overview.png")
	map.overview.closed.emit()
	for id in ["titanbr", "charm.3.rage", "medal.2.might", "bracers.1.vit"]: G.give_item(id)
	map.open_hero()
	await get_tree().create_timer(0.3).timeout
	map.hero_pc._equip(0); map.hero_pc._equip(0); map.hero_pc._equip(0)
	map.hero_pc.sel = "bag:0"; map.hero_pc.refresh()
	print("HS ", G.hero_unit_stats())
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_hero2.png")
	get_tree().quit()

func _tipshot() -> void:
	await get_tree().create_timer(0.5).timeout
	_hero_stats(3)
	setup_box.get_parent().get_parent().visible = false; menu_bg.visible = false
	battle.visible = true; battle.set_world(true)
	battle.start([["vampire", 5], ["archer", 10]], [["wolf", 8]], "tip")
	await get_tree().create_timer(1.0).timeout
	battle.info(battle.units[0])
	await get_tree().create_timer(0.3).timeout
	var cap: BUnit = null
	for u in battle.units: if u.t == "captain": cap = u
	print("HERO hp ", Db.U.captain.hp, " a ", Db.U.captain.a, " dmg ", Db.U.captain.dmg)
	# шукаємо слово здібності в рядку підказки і наводимо мишу
	for x in range(400, 980, 12):
		var ev := InputEventMouseMotion.new(); ev.position = Vector2(x, 61); ev.global_position = ev.position
		get_viewport().push_input(ev)
		await get_tree().process_frame
		if battle.hint_lbl.get_tooltip(Vector2(x, 61) - battle.hint_lbl.global_position) != "":
			print("TIP at ", x, ": ", battle.hint_lbl.get_tooltip(Vector2(x, 61) - battle.hint_lbl.global_position)); break
	await get_tree().create_timer(1.6).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_tip.png")
	get_tree().quit()

func _beastshot() -> void:
	await get_tree().create_timer(0.5).timeout
	_hero_stats(5)
	setup_box.get_parent().get_parent().visible = false; menu_bg.visible = false
	battle.visible = true; battle.set_world(true)
	var sets := [[[["eagle", 10], ["griffin", 5], ["ent", 2], ["ballista", 2], ["bat", 9]], [["reddragon", 1], ["ghost", 6], ["banshee", 3], ["wraith", 4], ["roc", 2]]],
		[[["treant", 6], ["flamecannon", 2], ["drake", 3], ["frostdragon", 1], ["golddragon", 1]], [["dragon", 1], ["bonedragon", 1], ["greendragon", 1], ["wyvern", 3], ["pegasus", 2]]]]
	for i in sets.size():
		battle.start(sets[i][0], sets[i][1], "звірі")
		await get_tree().create_timer(2.0).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/zv_beast%d.png" % i)
		battle.view.orbit(0, -14, -9)
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/zv_beast%dz.png" % i)
		battle.view.orbit(0, 14, 9)
	battle._set_auto(true)
	for k in 6:
		await get_tree().create_timer(5.0).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/zv_bfight%d.png" % k)
	get_tree().quit()

func _resptest() -> void:
	await get_tree().create_timer(0.5).timeout
	G.new_game()
	G.add_quest_spawn(0, {"key": "q:test", "st": [["wolf", 8]], "resp": 120, "name": "Вовки мисливця"})
	_make_map()
	await get_tree().create_timer(1.0).timeout
	var foe := ""; var chest := ""; var qv := Vector2i(-1, -1)
	for v in map.objs:
		var o: Dictionary = map.objs[v]
		if o.kind == "foe" and not o.get("guard", false) and not o.get("quest", false) and foe == "": foe = o.key
		if o.kind == "chest" and chest == "": chest = o.key
		if o.get("quest", false): qv = v
	print("QUEST at ", qv, " node ", map.obj_nodes.has(qv))
	for k in [foe, chest, "q:test"]:
		G.clear(k)
		for v in map.objs:
			if map.objs[v].get("key", "") == k: map._remove_obj(v)
	G.play_t += 125; await get_tree().create_timer(1.3).timeout
	print("T+2m quest back ", not G.done.has("q:test"), " foe back ", not G.done.has(foe))
	G.set_quest_active("q:test", false); G.clear("q:test"); map._remove_obj(qv)
	G.play_t += 800; await get_tree().create_timer(1.3).timeout
	print("T+15m foe back ", not G.done.has(foe), " chest back ", not G.done.has(chest), " inactive quest node ", map.obj_nodes.has(qv))
	G.play_t += 900; await get_tree().create_timer(1.3).timeout
	print("T+30m chest back ", not G.done.has(chest), " clock ", G.clock_str(G.play_t))
	G.save(); G.load_game(); print("SAVE play_t ", G.play_t, " quests ", G.quest_spawns)
	get_viewport().get_texture().get_image().save_png("/tmp/zv_resp.png")
	get_tree().quit()

func _landshot() -> void:
	await get_tree().create_timer(0.5).timeout
	G.new_game()
	for l in ([11] if "--one" in OS.get_cmdline_user_args() else [0, 2, 4, 5, 11, 17, 23, 29, 34]):
		G.land = l; G.from_land = -1
		_make_map()
		map.dist = 15.0; map.pitch = 48.0; map.yaw = 35.0
		await get_tree().create_timer(2.5).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/zv_land%d.png" % l)
		print("LAND ", l, " ", map.R.name, " portals ", map.portal_to, " hero ", map.hero_pos)
	# перехід через портал
	G.land = 0; G.from_land = -1; _make_map()
	await get_tree().process_frame
	for v in map.objs:
		if map.objs[v].get("guard", false): G.clear(map.objs[v].key)
	var pv: Vector2i = map.portal_to.keys()[0]
	map._interact(pv)
	await get_tree().create_timer(0.3).timeout
	map.panel_btns.get_child(0).pressed.emit()
	await get_tree().create_timer(2.5).timeout
	print("TRAVEL land ", G.land, " ", map.R.name, " hero ", map.hero_pos, " portals ", map.portal_to)
	get_viewport().get_texture().get_image().save_png("/tmp/zv_travel.png")
	get_tree().quit()

func _mapshot() -> void:
	await get_tree().create_timer(0.5).timeout
	_play(true)
	await get_tree().create_timer(3.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_map1.png")
	map.dist = 30.0; map.pitch = 62.0
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_map2.png")
	map.dist = 17.0; map.pitch = 56.0
	var tgt: Vector2i = map.hero_pos + Vector2i(5, 1)
	print("PATH ", map.find_path(map.hero_pos, tgt))
	map.go_to(tgt)
	await get_tree().create_timer(4.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_map3.png")
	print("HERO ", map.hero_pos, " gold ", G.gold)
	var fv := Vector2i(-1, -1)
	for v in map.objs:
		if map.objs[v].kind == "foe" and not map.objs[v].get("guard", false): fv = v; break
	map._interact(fv)
	await get_tree().create_timer(0.8).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_map4.png")
	map._hide_panel()
	var o: Dictionary = map.objs[fv]
	map.start_battle.emit(o.key, map.foe_group(o).st, "test")
	battle._set_auto(true)
	var res = await battle.finished
	await get_tree().create_timer(0.2).timeout
	print("BATTLE ", res, " army ", G.army, " done ", G.done.has(o.key), " gold ", G.gold, " exp ", G.exp)
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_map5.png")
	map.open_castle()
	map.hire("knight", 999999)
	map.hire("cav", 3)
	await get_tree().create_timer(0.5).timeout
	print("ARMY ", G.army, " gold ", G.gold)
	get_viewport().get_texture().get_image().save_png("/tmp/zv_map6.png")
	G.gold = 2000
	map.to_garrison("cav"); map.to_garrison("archer")
	map.from_garrison("archer")
	map.train("knight"); map.train("knight")
	print("GAR ", G.gar, " ARMY ", G.army, " UX ", G.ux, " ranks ", G.ranks(), " gold ", G.gold)
	await get_tree().create_timer(0.3).timeout
	var sc: ScrollContainer = map.castle_list.get_parent()
	sc.scroll_vertical = 2000
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_map7.png")
	map.close_castle()
	for id in ["excal", "aegis2", "general", "weapon.2.fire", "ring.3.kings", "boots.1.wind", "cloak.3.shade", "mount.2.drake", "tome"]: G.give_item(id)
	map.open_hero()
	await get_tree().create_timer(0.3).timeout
	map.hero_pc._equip(0); map.hero_pc._equip(0); map.hero_pc._equip(0)
	map.hero_pc.sel = "bag:0"; map.hero_pc.refresh()
	print("EQ ", G.eq, " BONUS ", G.bonus(), " lead ", G.lead_total())
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_hero.png")
	get_tree().quit()

func _shot() -> void:
	_show_setup()
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_setup.png")
	land_opt.select(3); _fill_groups(); grp_opt.select(2); army_opt.select(1)
	_start()
	await get_tree().create_timer(6.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_battle.png")
	var cpos: Vector2 = battle.view.cam.unproject_position(battle.view.hex_pos(3, 3))
	var before: Vector2i = battle.pos(battle.cur())
	for pr in [true, false]:
		var ev := InputEventMouseButton.new(); ev.button_index = MOUSE_BUTTON_LEFT; ev.pressed = pr; var wpos: Vector2 = get_viewport().get_final_transform() * cpos
		ev.position = wpos; ev.global_position = wpos
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout
	print("MOUSETEST: ", before, " -> ", battle.pos(battle.cur()), " at ", cpos)
	await get_tree().create_timer(2.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_battle2.png")
	battle.view.orbit(25, -14, -9)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/zv_battle3.png")
	get_tree().quit()

var _tests := int(OS.get_environment("ZV_T0")) if OS.get_environment("ZV_T0") != "" else 0
func _autotest() -> void:
	_show_setup()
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
	preview.text = "[b]Ви:[/b] %s, Герой\n[b]Суперник:[/b] %s" % [", ".join(me), ", ".join(fo)]

func _start() -> void:
	map_key = ""
	battle.ranks = {}
	battle.hb = {}
	battle.siege_def = false
	_hero_stats(int(lvl_spin.value))
	setup_box.get_parent().get_parent().visible = false
	menu_bg.visible = false
	battle.visible = true; battle.set_world(true)
	Snd.music("battle1"); Engine.time_scale = float(Snd.cfg.speed)
	Db.apply_biome(battle.view, "meadow")
	var R: Dictionary = Db.REGS[land_opt.selected]
	battle.start(_army(), _foe().st, "%s — %s" % [R.name, _foe().n])

func _on_finished(_res: String) -> void:
	if "--autotest" in OS.get_cmdline_user_args():
		print("TEST %d: %s, раундів %d" % [_tests, _res, battle.round_n])
		_tests += 1
		if _tests >= 6:
			get_tree().quit(); return
		_autotest(); return
	Engine.time_scale = 1.0
	if map_key != "" and map:
		Snd.map_music(map.biome)
		var surv: Array = battle.survivors()
		var dmd: Dictionary = G.stats.get("dmg", {})
		for u in battle.units:
			if u.side == "me" and u.dealt > 0: dmd[u.t] = int(dmd.get(u.t, 0)) + u.dealt
		G.stats.dmg = dmd
		map.last_losses = battle.losses(); map.last_killed = battle.foes_killed()
		battle.visible = false; battle.set_world(false)
		map.visible = true; map.set_world(true)
		map.battle_done(map_key, _res, surv)
		map_key = ""
		return
	battle.visible = false; battle.set_world(false)
	menu_bg.visible = true
	setup_box.get_parent().get_parent().visible = true
	Snd.music("menu")
	if battle.hotseat:
		battle.hotseat = false; _show_menu(); return
	if daily_on:
		daily_on = false; _show_menu(); _daily_done(_res); return
	if tut_id >= 0:
		_show_menu(); _tutor_done(_res); return
	if trial_id != "":
		var tr := trial_id; trial_id = ""
		if _res == "win":
			var t2: Dictionary = Snd.cfg.get("trials", {}); t2[tr] = true; Snd.cfg.trials = t2; Snd.save_cfg()
		_show_menu(); _trials_dialog()

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		pad_mode = true
	elif e is InputEventMouseButton or e is InputEventKey or e is InputEventScreenTouch:
		pad_mode = false

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B and _pad_back():
		get_viewport().set_input_as_handled(); return
	if e is InputEventKey and e.pressed and (e.keycode == KEY_F11 or (e.keycode == KEY_ENTER and e.alt_pressed)):
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN or w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN else Window.MODE_FULLSCREEN
	if setup_box.get_parent().get_parent().visible and setup_pc.visible and e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START:
		_start()
