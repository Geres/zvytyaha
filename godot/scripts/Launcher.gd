extends Control
## Лаунчер: при запуску перевіряє реліз «godot» на GitHub, завантажує нову збірку для цієї системи і замінює файл гри.

signal done

const REPO := "https://github.com/Geres/zvytyaha-releases/releases/download/godot/"
const PAGE := "https://github.com/Geres/zvytyaha-releases/releases/tag/godot"
const GOLD := Color("#e8c77a")

var local := {}
var remote := {}
var http: HTTPRequest
var status: Label
var notes: Label
var bar: ProgressBar
var btns: HBoxContainer
var downloading := false
var new_path := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new(); bg.color = Color(0.05, 0.04, 0.03, 0.92); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var cc := CenterContainer.new(); cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(cc)
	var pc := PanelContainer.new(); cc.add_child(pc)
	var vb := VBoxContainer.new(); vb.custom_minimum_size = Vector2(620, 0); vb.add_theme_constant_override("separation", 14); pc.add_child(vb)
	var t := Label.new(); t.text = "Звитяга"; t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", Db.font(true)); t.add_theme_font_size_override("font_size", 60); t.add_theme_color_override("font_color", GOLD); vb.add_child(t)
	local = _read_json(FileAccess.get_file_as_string("res://data/version.json"))
	if OS.get_environment("ZV_BUILD_OVERRIDE") != "": local.build = int(OS.get_environment("ZV_BUILD_OVERRIDE"))   # для перевірки оновлення
	var ver := Label.new(); ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; ver.modulate = Color(1, 1, 1, 0.7)
	ver.text = "Версія %s · %s" % [str(local.get("build", 0)), _platform_name()]; vb.add_child(ver)
	status = Label.new(); status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 20); vb.add_child(status)
	notes = Label.new(); notes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.modulate = Color(1, 1, 1, 0.75); vb.add_child(notes)
	bar = ProgressBar.new(); bar.custom_minimum_size = Vector2(0, 26); bar.visible = false; vb.add_child(bar)
	btns = HBoxContainer.new(); btns.alignment = BoxContainer.ALIGNMENT_CENTER; btns.add_theme_constant_override("separation", 12); vb.add_child(btns)
	http = HTTPRequest.new(); http.timeout = 12.0; add_child(http)
	_cleanup_old()
	if not _can_update():
		done.emit.call_deferred(); return
	status.text = "Перевіряю оновлення…"
	_buttons([["Грати", _play]])
	http.request_completed.connect(_on_version)
	var err := http.request(REPO + "version.json?t=%d" % Time.get_unix_time_from_system())
	if err != OK: _offline()

# оновлюємо лише експортовану гру на ПК (не в редакторі й не в автотестах)
func _can_update() -> bool:
	if not OS.has_feature("template") or OS.has_feature("editor"): return false
	if OS.get_environment("ZV_EXTERNAL_LAUNCHER") == "1": return false   # оновлює окремий лаунчер Steam Deck
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"): return false
	return OS.get_name() in ["Windows", "Linux", "macOS"]

func _platform_name() -> String:
	return {"Windows": "Windows", "Linux": "Steam Deck / Linux", "macOS": "Mac"}.get(OS.get_name(), OS.get_name())

func _asset() -> String:
	if OS.get_name() == "macOS": return "Zvytyaha-macOS.zip"
	return "Zvytyaha.exe" if OS.get_name() == "Windows" else "Zvytyaha-Godot.x86_64"

func _read_json(s: String) -> Dictionary:
	var j = JSON.parse_string(s)
	return j if j is Dictionary else {}

func _buttons(list: Array) -> void:
	for c in btns.get_children(): c.queue_free()
	var first: Button = null
	for b in list:
		var bt := Button.new(); bt.text = b[0]; bt.custom_minimum_size = Vector2(220, 54); bt.add_theme_font_size_override("font_size", 22)
		bt.pressed.connect(b[1]); btns.add_child(bt)
		if first == null: first = bt
	if first: first.grab_focus.call_deferred()

func _on_version(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	http.request_completed.disconnect(_on_version)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_offline(); return
	remote = _read_json(body.get_string_from_utf8())
	var rb := int(remote.get("build", 0)); var lb := int(local.get("build", 0))
	if rb <= lb:
		status.text = "У вас найновіша версія."
		await get_tree().create_timer(0.8).timeout
		_play(); return
	var sizes: Dictionary = remote.get("size", {})
	var mb := float(sizes.get(_asset(), 0)) / 1048576.0
	status.text = "Доступна нова версія %d%s." % [rb, (" (%.0f МБ)" % mb) if mb > 0 else ""]
	notes.text = str(remote.get("notes", ""))
	if OS.get_name() == "macOS":
		# на Mac застосунок — це тека .app; простіше завантажити новий архів у браузері
		_buttons([["Завантажити нову версію", func(): OS.shell_open("https://github.com/Geres/zvytyaha-releases/releases/tag/godot")], ["Грати", _play]])
		return
	_buttons([["Оновити", _download], ["Грати без оновлення", _play]])
	if OS.get_environment("ZV_AUTO_UPDATE") == "1": _download()

func _offline() -> void:
	status.text = "Не вдалося перевірити оновлення — немає зв’язку з GitHub. Можна грати й так."
	_buttons([["Грати", _play], ["Спробувати ще", func(): get_tree().reload_current_scene()]])

func _download() -> void:
	new_path = OS.get_executable_path() + ".new"
	http.download_file = new_path
	http.timeout = 0.0
	http.request_completed.connect(_on_downloaded)
	var err := http.request(REPO + _asset() + "?t=%d" % Time.get_unix_time_from_system())
	if err != OK:
		_fail("Не вдалося почати завантаження (код %d)." % err); return
	downloading = true
	bar.visible = true; bar.value = 0
	status.text = "Завантажую оновлення…"
	_buttons([])

func _process(_d: float) -> void:
	if downloading:
		var total := http.get_body_size(); var got := http.get_downloaded_bytes()
		if total > 0:
			bar.value = 100.0 * got / total
			status.text = "Завантажую оновлення… %.1f / %.1f МБ" % [got / 1048576.0, total / 1048576.0]

func _on_downloaded(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	downloading = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(new_path)
		_fail("Завантаження не вдалося (помилка %d, код %d)." % [result, code]); return
	var sizes: Dictionary = remote.get("size", {})
	var want := int(sizes.get(_asset(), 0))
	var f := FileAccess.open(new_path, FileAccess.READ)
	var got := f.get_length() if f else 0
	if f: f.close()
	if got < 1000000 or (want > 0 and got != want):
		DirAccess.remove_absolute(new_path)
		_fail("Завантажений файл пошкоджений (%d з %d байт). Спробуйте ще раз." % [got, want]); return
	_install()

# заміна файлу гри: працюючий файл можна перейменувати і на Windows, і на Linux
func _install() -> void:
	var exe := OS.get_executable_path()
	var old := exe + ".old"
	if FileAccess.file_exists(old): DirAccess.remove_absolute(old)
	var e1 := DirAccess.rename_absolute(exe, old)
	if e1 != OK:
		DirAccess.remove_absolute(new_path)
		_fail("Немає дозволу замінити файл гри в цій теці. Перенесіть гру в теку користувача або завантажте нову версію вручну."); return
	var e2 := DirAccess.rename_absolute(new_path, exe)
	if e2 != OK:
		DirAccess.rename_absolute(old, exe)
		_fail("Не вдалося встановити оновлення (код %d)." % e2); return
	if OS.get_name() != "Windows":
		OS.execute("chmod", ["+x", exe])
	bar.value = 100
	status.text = "Оновлення до версії %d встановлено!" % int(remote.get("build", 0))
	notes.text = "Гра перезапуститься. На Steam Deck в ігровому режимі, якщо гра не відкрилась сама, запустіть її з бібліотеки ще раз."
	_buttons([["Перезапустити", _restart], ["Вийти", func(): get_tree().quit()]])
	print("UPDATED to ", remote.get("build"))
	if OS.get_environment("ZV_AUTO_UPDATE") == "1": get_tree().quit()

func _restart() -> void:
	OS.create_process(OS.get_executable_path(), [])
	get_tree().quit()

func _fail(msg: String) -> void:
	bar.visible = false
	status.text = msg
	_buttons([["Грати", _play], ["Сторінка завантаження", func(): OS.shell_open(PAGE)]])

func _cleanup_old() -> void:
	if not OS.has_feature("template"): return
	var old := OS.get_executable_path() + ".old"
	if FileAccess.file_exists(old): DirAccess.remove_absolute(old)
	var nw := OS.get_executable_path() + ".new"
	if FileAccess.file_exists(nw): DirAccess.remove_absolute(nw)

func _play() -> void:
	if downloading: return
	done.emit()
