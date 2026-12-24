extends Node
## Звук, музика й налаштування гри (автозавантаження).

const CFG := "user://zvytyaha_settings.json"
const MUS := "res://assets/audio/music/"
const SFX := "res://assets/audio/sfx/"

signal changed
signal subtitle(text: String)   # поточна репліка озвучки ("" — сховати)
var cfg := {"music": 0.6, "sfx": 0.8, "speed": 1.0, "fullscreen": true, "shadows": true, "minimap": true, "weather": true, "tips": true, "eco": false, "fastwalk": false, "fog": true, "voice": 0.9, "subs": true, "bigfont": false, "fps": false, "keys": {}, "gh_token": "", "gist": "", "quality": 2, "cloud_auto": false, "deploy": true, "kid": false, "rumble": true, "gyro": false, "gyro_sens": 1.0, "bigui": false, "power_auto": true, "duck": true, "dev_vol": {}, "deck_q3": false, "cloud_check": true, "quick": []}
var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _cur := ""
var _pool: Array = []
var _cache := {}
var _last := {}
var _stinger: AudioStreamPlayer

var crashed := false
const FLAG := "user://running.flag"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	pad_ui_map()
	if OS.get_cmdline_user_args().is_empty():
		crashed = FileAccess.file_exists(FLAG)
		var ff := FileAccess.open(FLAG, FileAccess.WRITE)
		if ff: ff.store_string(Time.get_datetime_string_from_system())
	# Steam Deck: за замовчуванням легша графіка
	if OS.get_environment("SteamDeck") == "1" or OS.get_environment("SteamOS") != "":
		cfg.shadows = false; cfg.eco = false; cfg.bigui = true; cfg.power_auto = true
	# браузер і телефони/планшети: середня якість за замовчуванням
	if OS.has_feature("web") or OS.has_feature("mobile"):
		cfg.quality = 1; cfg.shadows = false
	load_cfg()
	# Steam Deck: один раз переводимо на «Ультра» з тінями — кращу картинку (кадри тримає авто-режим живлення)
	if (OS.get_environment("SteamDeck") == "1" or OS.get_environment("SteamOS") != "") and not bool(cfg.get("deck_q3", false)):
		cfg.quality = 3; cfg.shadows = true; cfg.deck_q3 = true; save_cfg()
	_a = AudioStreamPlayer.new(); add_child(_a)
	_b = AudioStreamPlayer.new(); add_child(_b)
	_stinger = AudioStreamPlayer.new(); add_child(_stinger)
	for i in 8:
		var p := AudioStreamPlayer.new(); add_child(p); _pool.append(p)
	_a.finished.connect(func(): if _cur != "": _a.play())
	_b.finished.connect(func(): if _cur != "": _b.play())
	apply()
	get_tree().node_added.connect(_on_node)

const KEYS := {"army": [KEY_U, "Армія"], "skills": [KEY_K, "Навички"], "map": [KEY_M, "Карта землі"], "hero": [KEY_I, "Герой"], "journal": [KEY_J, "Журнал"],
	"save": [KEY_F5, "Швидке збереження"], "cam_l": [KEY_Q, "Камера ліворуч"], "cam_r": [KEY_E, "Камера праворуч"],
	"b_def": [KEY_D, "Бій: захист"], "b_wait": [KEY_W, "Бій: чекати"], "b_auto": [KEY_A, "Бій: автобій"], "b_act": [KEY_R, "Бій: вміння загону"]}

func key(id: String) -> int:
	var k: Dictionary = cfg.get("keys", {})
	return int(k.get(id, KEYS[id][0]))

## натиснута клавіша -> стандартна клавіша дії (для перепризначення)
func canon(kc: int) -> int:
	for id in KEYS:
		if key(id) == kc: return int(KEYS[id][0])
	for id in KEYS:
		if int(KEYS[id][0]) == kc and key(id) != kc: return 0
	return kc

func _headless() -> bool:
	return DisplayServer.get_name() == "headless"

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if FileAccess.file_exists(FLAG): DirAccess.remove_absolute(FLAG)

func load_cfg() -> void:
	if not FileAccess.file_exists(CFG): return
	var j = JSON.parse_string(FileAccess.get_file_as_string(CFG))
	if typeof(j) != TYPE_DICTIONARY: return
	for k in j:
		if cfg.has(k): cfg[k] = j[k]

## Якість графіки: 0 — низька (швидко на слабкому планшеті), 1 — середня, 2 — висока.
const QUALITY_N := ["Низька", "Середня", "Висока", "Ультра"]
func _apply_quality() -> void:
	if _headless() or not is_inside_tree(): return
	var q := int(cfg.get("quality", 2))
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = [0.6, 0.8, 1.0, 1.0][clampi(q, 0, 3)]
	# ультра: згладжування країв 4× і чіткіші тіні
	vp.msaa_3d = Viewport.MSAA_4X if q >= 3 else (Viewport.MSAA_2X if q >= 2 else Viewport.MSAA_DISABLED)
	RenderingServer.directional_shadow_atlas_set_size(4096 if q >= 3 else 2048, true)
	if q == 0: cfg.shadows = false

func save_cfg() -> void:
	var f := FileAccess.open(CFG, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(cfg))

func apply() -> void:
	if _a:
		var v := _db(float(cfg.music))
		_a.volume_db = v if _a == _active() else _a.volume_db
		_b.volume_db = v if _b == _active() else _b.volume_db
		_stinger.volume_db = _db(float(cfg.music))
	Engine.max_fps = 30 if bool(cfg.eco) else (_power_fps if bool(cfg.get("power_auto", true)) else 0)
	_apply_dev_vol()
	_apply_quality()
	if not OS.get_cmdline_user_args().is_empty() or _headless(): return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if bool(cfg.fullscreen) else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want and not (want == DisplayServer.WINDOW_MODE_FULLSCREEN and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN):
		DisplayServer.window_set_mode(want)

# ---------- живлення: від батареї 40 кадрів, від мережі 60 (Steam Deck, ноутбуки) ----------
var _power_fps := 0
var _power_t := 0.0
var on_battery := false
func _power_tick() -> void:
	var bat := false; var found := false
	var d := DirAccess.open("/sys/class/power_supply")
	if d:
		for n in d.get_directories():
			var st := "/sys/class/power_supply/%s/status" % n
			if n.begins_with("BAT") and FileAccess.file_exists(st):
				found = true
				var f := FileAccess.open(st, FileAccess.READ)
				if f and f.get_as_text().strip_edges() == "Discharging": bat = true
	var want := (40 if bat else 60) if found else 0
	on_battery = bat
	if want != _power_fps:
		_power_fps = want
		if bool(cfg.get("power_auto", true)) and not bool(cfg.eco): Engine.max_fps = _power_fps
		changed.emit()

# ---------- гучність окремо для кожного пристрою виводу (динаміки / навушники) ----------
var _dev := ""
func dev_name() -> String:
	return AudioServer.get_output_device()
func _apply_dev_vol() -> void:
	var dv: Dictionary = cfg.get("dev_vol", {})
	var k := dev_name()
	AudioServer.set_bus_volume_db(0, _db(float(dv.get(k, 1.0))) if float(dv.get(k, 1.0)) < 0.999 else 0.0)

var _duck := 0.0
var _fps_lbl: Label
func _process(_d: float) -> void:
	_power_t -= _d
	if _power_t <= 0.0:
		_power_t = 5.0; _power_tick()
		var dn := dev_name()
		if dn != _dev: _dev = dn; _apply_dev_vol()
	# приглушення музики, поки звучить озвучка
	var want_duck := 1.0 if (bool(cfg.get("duck", true)) and _voice != null and _voice.playing) else 0.0
	if absf(want_duck - _duck) > 0.01 and _a:
		_duck = move_toward(_duck, want_duck, _d * 3.0)
		var v := _db(float(cfg.music)) - 10.0 * _duck
		_active().volume_db = v
	if bool(cfg.get("fps", false)):
		if _fps_lbl == null:
			var cl := CanvasLayer.new(); cl.layer = 100; add_child(cl)
			_fps_lbl = Label.new(); _fps_lbl.position = Vector2(1180, 776); _fps_lbl.add_theme_color_override("font_color", Color.YELLOW); cl.add_child(_fps_lbl)
		_fps_lbl.visible = true; _fps_lbl.text = "FPS %d" % Engine.get_frames_per_second()
	elif _fps_lbl: _fps_lbl.visible = false

func _db(v: float) -> float:
	return -80.0 if v <= 0.01 else linear_to_db(v)

var _act_a := true
func _active() -> AudioStreamPlayer:
	return _a if _act_a else _b

func _stream(path: String) -> AudioStream:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]

## Музика з плавним переходом. name — файл без розширення.
func music(name: String) -> void:
	if name == _cur: return
	_cur = name
	var st := _stream(MUS + name + ".ogg")
	var old := _active(); _act_a = not _act_a
	var nw := _active()
	var tv := _db(float(cfg.music))
	if st:
		nw.stream = st; nw.volume_db = -40.0; nw.play()
		var t1 := create_tween(); t1.tween_property(nw, "volume_db", tv, 1.5)
	if old.playing:
		var t2 := create_tween(); t2.tween_property(old, "volume_db", -60.0, 1.2); t2.tween_callback(old.stop)

func stop_music() -> void:
	_cur = ""
	for p in [_a, _b]:
		var t := create_tween(); t.tween_property(p, "volume_db", -60.0, 1.0); t.tween_callback(p.stop)

## Коротка мелодія поверх (перемога): музика притихає.
func jingle(name: String) -> void:
	var st := _stream(MUS + name + ".ogg")
	if st == null: return
	_stinger.stream = st; _stinger.volume_db = _db(float(cfg.music)); _stinger.play()
	var m := _active()
	var tv := _db(float(cfg.music))
	var t := create_tween(); t.tween_property(m, "volume_db", tv - 18.0, 0.3); t.tween_interval(5.0); t.tween_property(m, "volume_db", tv, 1.5)

const GROUPS := {"hit": ["clash1", "clash2", "clash3", "blade1", "blade2", "blade3"], "hurt": ["hurt1", "hurt2"], "coin": ["coins", "coin2"]}

## Звуковий ефект; name може бути групою (hit, hurt, coin).
func sfx(name: String, vol := 1.0, pitch_var := 0.08) -> void:
	if float(cfg.sfx) <= 0.01: return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(name, 0)) < 45: return   # не накладати однакові звуки
	_last[name] = now
	var nm := name
	if GROUPS.has(name):
		var g: Array = GROUPS[name]; nm = g[randi() % g.size()]
	var st := _stream(SFX + nm + ".ogg")
	if st == null: return
	var p: AudioStreamPlayer = null
	for x in _pool:
		if not x.playing: p = x; break
	if p == null: p = _pool[randi() % _pool.size()]
	p.stream = st; p.volume_db = _db(float(cfg.sfx) * vol); p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()

# клацання всіх кнопок гри
func _on_node(n: Node) -> void:
	if n is BaseButton:
		(n as BaseButton).pressed.connect(func(): sfx("click", 0.5, 0.12))

## Озвучка українською: assets/audio/voice/<ключ>_<n>.ogg (див. README там же). Немає файлу — тиша.
var _voice: AudioStreamPlayer
var _vlast := 0
## Озвучка вмикається сама, коли є репліки Fish Speech (tools/gen_voice_fish.py → assets/audio/voice/fish/)
const FISH := "res://assets/audio/voice/fish/"
var VOICE_OFF := not ResourceLoader.exists(FISH + "_probe.ogg")

func say(key: String) -> void:
	if VOICE_OFF or float(cfg.get("voice", 0.9)) <= 0.01: return
	var now := Time.get_ticks_msec()
	if now - _vlast < 2500: return
	var opts := []
	for i in range(1, 6):
		for ext in ["ogg", "wav"]:
			var pth := "res://assets/audio/voice/%s_%d.%s" % [key, i, ext]
			if ResourceLoader.exists(pth): opts.append(pth)
	if opts.is_empty():
		var g := "f" if G.hero_id in ["zoryana", "bohdana"] else "m"
		for i in range(1, 6):
			var fp := FISH + "hero_%s/%s_%d.ogg" % [g, key, i]
			var tp := "res://assets/audio/voice/tts/hero_%s/%s_%d.ogg" % [g, key, i]
			if ResourceLoader.exists(fp): opts.append(fp)
			elif ResourceLoader.exists(tp): opts.append(tp)
	if opts.is_empty(): return
	_vlast = now
	if _voice == null: _voice = AudioStreamPlayer.new(); add_child(_voice)
	_voice.stream = _stream(opts[randi() % opts.size()]); _voice.volume_db = _db(float(cfg.get("voice", 0.9))); _voice.play()

## Озвучка діалогів вільними голосами (Piper, uk_UA ukrainian_tts — MIT/CC0), файли генерує збірка CI:
## res://assets/audio/voice/tts/<md5 очищеного тексту>.ogg. Немає файлу — тиша.
static func vclean(t: String) -> String:
	var re := RegEx.new(); re.compile("\\[[^\\]]*\\]")
	return re.sub(t, "", true).replace("«", "").replace("»", "").strip_edges()

static func vpath(t: String) -> String:
	var h := vclean(t).md5_text()
	if ResourceLoader.exists(FISH + h + ".ogg"): return FISH + h + ".ogg"
	return "res://assets/audio/voice/tts/%s.ogg" % h

## Промовляє репліку; повертає тривалість у секундах (0 — озвучки немає).
func speak(t: String) -> float:
	if VOICE_OFF or float(cfg.get("voice", 0.9)) <= 0.01: return 0.0
	var pth := vpath(t)
	if not ResourceLoader.exists(pth): return 0.0
	var st := _stream(pth)
	if st == null: return 0.0
	_vq.clear(); _vtq.clear()
	_ensure_voice()
	_voice.stream = st; _voice.volume_db = _db(float(cfg.get("voice", 0.9))); _voice.play()
	_vlast = Time.get_ticks_msec()
	subtitle.emit(vclean(t))
	return st.get_length()

func _ensure_voice() -> void:
	if _voice == null: _voice = AudioStreamPlayer.new(); add_child(_voice)
	if not _voice.finished.is_connected(_vnext): _voice.finished.connect(_vnext)

## Геймпад: опитуємо ВСІ підключені контролери (на Steam Deck вбудований зазвичай має номер 1, не 0).
## кнопки, які прийшли подіями (на випадок, коли пристрій не в списку під'єднаних — віртуальний контролер Steam)
var _held := {}
func joy_btn(b: int) -> bool:
	if _held.get(b, false): return true
	for d in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(d, b): return true
	return false

## вібрація геймпада (Steam Deck); вимикається в налаштуваннях
func rumble(weak: float, strong: float, dur: float) -> void:
	if not bool(cfg.get("rumble", true)): return
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, clampf(weak, 0, 1), clampf(strong, 0, 1), dur)

var _axes := {}
func joy_axis(ax: int) -> float:
	var best: float = float(_axes.get(ax, 0.0))
	for d in Input.get_connected_joypads():
		var v := Input.get_joy_axis(d, ax)
		if absf(v) > absf(best): best = v
	return best

func hush() -> void:
	_vq.clear(); _vtq.clear()
	if _voice: _voice.stop()
	subtitle.emit("")

## Розбиває текст на речення (так само, як tools/gen_voice.py) і повертає шляхи наявних реплік.
static func vparts(t: String) -> Array:
	return vparts_t(t).map(func(x): return x[0])

## [[шлях, текст речення], ...]
static func vparts_t(t: String) -> Array:
	var re := RegEx.new(); re.compile("[^.!?…\\n]+[.!?…]*")
	var out := []
	var whole := vpath(t)
	if ResourceLoader.exists(whole): return [[whole, vclean(t)]]
	for line in vclean(t).split("\n"):
		var lp := "res://assets/audio/voice/tts/%s.ogg" % line.strip_edges().md5_text()
		if line.strip_edges() != "" and ResourceLoader.exists(lp): out.append([lp, line.strip_edges()]); continue
		for m in re.search_all(line):
			var sn := m.get_string().strip_edges()
			if sn.split(" ", false).size() < 3: continue
			var pth := "res://assets/audio/voice/tts/%s.ogg" % sn.md5_text()
			if ResourceLoader.exists(pth): out.append([pth, sn])
	return out

static func text_dur(t: String) -> float:
	var d := 0.0
	for pth in vparts(t):
		var st: AudioStream = load(pth)
		if st: d += st.get_length() + 0.15
	return d

var _vq := []
var _vtq := []
## Озвучує текст вікна: ціле — якщо є, інакше всі сталі речення по черзі (числа й імена пропускає).
func speak_text(t: String) -> float:
	if VOICE_OFF or float(cfg.get("voice", 0.9)) <= 0.01: return 0.0
	var pt := vparts_t(t)
	if pt.is_empty(): return 0.0
	_vq = pt.slice(1).map(func(x): return x[0]); _vtq = pt.slice(1).map(func(x): return x[1])
	_ensure_voice()
	_voice.stream = _stream(pt[0][0]); _voice.volume_db = _db(float(cfg.get("voice", 0.9))); _voice.play()
	subtitle.emit(pt[0][1])
	_vlast = Time.get_ticks_msec()
	return text_dur(t)

func _vnext() -> void:
	if _vq.is_empty(): subtitle.emit(""); return
	await get_tree().create_timer(0.15).timeout
	if _vq.is_empty(): subtitle.emit(""); return
	_voice.stream = _stream(_vq.pop_front()); _voice.play()
	if not _vtq.is_empty(): subtitle.emit(_vtq.pop_front())

## Музика для біому карти.
## своя мелодія для лісу, пустелі, півночі й пекла (якщо трек є), інакше — загальні
func map_music(biome: String) -> void:
	var own := {"forest": "forest", "desert": "desert", "steppe": "desert", "snow": "snow", "volcano": "hell", "dead": "hell"}
	if own.has(biome) and ResourceLoader.exists(MUS + str(own[biome]) + ".ogg"):
		music(str(own[biome])); return
	music("dark" if biome in ["dead", "volcano", "swamp"] else ("map2" if biome in ["forest", "snow", "hills"] else "map1"))

## Godot 4.7: у типових діях інтерфейсу немає кнопок геймпада A/B — додаємо самі,
## інакше A не натискає кнопки в меню й вікнах (саме це було на Steam Deck)
func pad_ui_map() -> void:
	for spec in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B], ["ui_up", JOY_BUTTON_DPAD_UP], ["ui_down", JOY_BUTTON_DPAD_DOWN], ["ui_left", JOY_BUTTON_DPAD_LEFT], ["ui_right", JOY_BUTTON_DPAD_RIGHT]]:
		if not InputMap.has_action(spec[0]): continue
		var has := false
		for ev in InputMap.action_get_events(spec[0]):
			if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == spec[1]: has = true
		if not has:
			var j := InputEventJoypadButton.new(); j.button_index = spec[1]; j.device = -1
			InputMap.action_add_event(spec[0], j)

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton:
		_held[(e as InputEventJoypadButton).button_index] = e.pressed
	elif e is InputEventJoypadMotion:
		_axes[(e as InputEventJoypadMotion).axis] = (e as InputEventJoypadMotion).axis_value
