extends Control
## UI in the same canvas as the game HUD. All menus use native Controls.
signal action(name: String, value)

const MAP = preload("res://scripts/drum_map.gd")
const MODEL = preload("res://scripts/drummer_model.gd")
const INK = Color("0d1225")
const PANEL = Color("171d35")
const LINE = Color("313b59")
const WHITE = Color("f0f3ff")
const MUTED = Color("a7b3cf")
const TEAL = Color("4ee4c4")
const PURPLE = Color("a38bff")
const GOLD = Color("ffb454")

var mobile := false
var play_tools: HBoxContainer
var mode := "menu"
var tab := "music"
var panel: PanelContainer
var content: VBoxContainer
var current_song := 0
var current_player := 0
var songs: Array = []
var score
var now := -2.0
var duration := 0.0
var chart: Array = []
var feedback := ""
var feedback_delta := 0.0
var feedback_age := 10.0
var fatigue := 0.0
var pressed_age = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
var calibration := 0.0
var volume := 0.8
var guide := false
var auto_camera := true
var midi_names = []
var learning := -1
var custom_map = {}
var notice := ""
var demo := false
var session_name := ""
var player_name := ""
var debug_visible := false
var debug_fps := 0
var debug_frame_ms := 0.0
var debug_peak_ms := 0.0
var debug_audio_ms := 0.0
var debug_dispatch_us := 0
var calibration_status: Label
var font: Font
var scroll_ref: ScrollContainer
var scroll_positions = {}
var active_tab := ""

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	resized.connect(_resize_panel)

func _resize_panel():
	if is_instance_valid(play_tools):
		play_tools.position = Vector2(size.x - 476, 98)
		play_tools.size = Vector2(420, 55)
	if panel == null: return
	if mode == "menu":
		panel.position = Vector2(54 if mobile else 28, 100)
		panel.size = Vector2(500 if mobile else 402, maxf(350, size.y - 130))
	else:
		var w = 540.0 if mobile else 420.0
		var h = minf(500.0, size.y - 90.0)
		panel.position = (size - Vector2(w, h)) * 0.5
		panel.size = Vector2(w, h)

func style(bg: Color, border: Color, radius := 10, padding := 0) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = padding
	s.content_margin_right = padding
	s.content_margin_top = padding
	s.content_margin_bottom = padding
	return s

func clear_panel():
	if is_instance_valid(play_tools):
		remove_child(play_tools)
		play_tools.queue_free()
		play_tools = null
	if panel != null:
		remove_child(panel)
		panel.queue_free()
		panel = null
		content = null

func new_panel():
	clear_panel()
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style(PANEL, LINE, 16, 19))
	add_child(panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 9)
	panel.add_child(content)
	_resize_panel()

func label(text: String, points := 16, color := WHITE) -> Label:
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", points)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func button(text: String, callback: Callable, selected := false, accent := TEAL) -> Button:
	var b = Button.new()
	b.text = text
	b.custom_minimum_size.y = 54 if mobile else 37
	b.add_theme_font_size_override("font_size", 19 if mobile else 15)
	if mobile: b.focus_mode = Control.FOCUS_NONE
	b.add_theme_color_override("font_color", INK if selected else WHITE)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_stylebox_override("normal", style(accent if selected else Color("222b46"), accent if selected else LINE, 8, 9))
	b.add_theme_stylebox_override("hover", style(accent, accent, 8, 9))
	b.add_theme_stylebox_override("pressed", style(accent.darkened(0.15), accent, 8, 9))
	b.add_theme_stylebox_override("focus", style(Color(0, 0, 0, 0), WHITE, 8, 0))
	b.pressed.connect(callback)
	return b

func emit_action(name: String, value = null):
	action.emit(name, value)

func add_button(parent: Node, title: String, name: String, value = null, selected := false, accent := TEAL):
	var b = button(title, func(): emit_action(name, value), selected, accent)
	parent.add_child(b)
	return b

func menu():
	if mode == "menu" and is_instance_valid(scroll_ref):
		scroll_positions[active_tab] = scroll_ref.scroll_vertical
	active_tab = tab
	mode = "menu"
	new_panel()
	content.add_child(label("SESSÃO DE PALCO", 13, TEAL))
	content.add_child(label("Preparar apresentação", 26))
	var tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	content.add_child(tabs)
	for item in [["music", "Música"], ["player", "Baterista"], ["settings", "Ajustes"]]:
		var b = button(item[1], func(): emit_action("tab", item[0]), tab == item[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(b)
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	scroll_ref = scroll
	scroll.set_deferred("scroll_vertical", int(scroll_positions.get(tab, 0)))
	var body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 9)
	scroll.add_child(body)
	if tab == "music":
		body.add_child(label("Biblioteca MIDI", 18))
		for i in range(songs.size()):
			var s = songs[i]
			var secs = int(s.parsed.durationMillis / 1000.0)
			var title = "%s   ·   %d:%02d" % [s.name, secs / 60, secs % 60]
			var b = add_button(body, title, "song", i, current_song == i)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_button(body, "+ Importar arquivo .mid", "import")
		if current_song < songs.size():
			var n = songs[current_song].chart.size()
			body.add_child(label("%d batidas · 7 peças · MIDI GM" % n, 14, MUTED))
		if mobile:
			body.add_child(label("Toque nos 7 pads quando as notas chegarem à linha.", 20, MUTED))
			body.add_child(label("Mais perto da linha = leve; mais abaixo = forte. Dois ou mais dedos podem tocar juntos.", 16, MUTED))
		else:
			body.add_child(label("Teclas A S D F G H J ou controlador MIDI.", 14, MUTED))
			body.add_child(label("Shift suaviza · Ctrl acentua a batida.", 13, MUTED))
		add_button(body, "Assistir demonstração", "demo")
	elif tab == "player":
		body.add_child(label("Escolha o baterista", 18))
		for i in range(MODEL.PLAYERS.size()):
			var p = MODEL.PLAYERS[i]
			add_button(body, "%s  ·  %s" % [p.name, p.title], "player", i, current_player == i, p.color)
		var p = MODEL.PLAYERS[current_player]
		for item in [["Precisão", p.precision], ["Velocidade", p.speed], ["Dinâmica", p.dynamics], ["Resistência", p.endurance]]:
			var row = HBoxContainer.new()
			body.add_child(row)
			var l = label(item[0], 14, MUTED)
			l.custom_minimum_size.x = 100
			row.add_child(l)
			var bar = ProgressBar.new()
			bar.min_value = 0
			bar.max_value = 100
			bar.value = item[1] * 100
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(0, 12)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.add_theme_stylebox_override("background", style(INK, LINE, 5))
			bar.add_theme_stylebox_override("fill", style(p.color, p.color, 5))
			row.add_child(bar)
			row.add_child(label("%d" % roundi(item[1] * 100), 13, WHITE))
		body.add_child(label("A fadiga reduz a velocidade e a dinâmica durante a execução.", 14, MUTED))
	else:
		body.add_child(label("Áudio e sincronização", 18))
		var vol_label = label("Volume mestre  %d%%" % roundi(volume * 100), 14, MUTED)
		body.add_child(vol_label)
		var vol = HSlider.new()
		vol.max_value = 1.0
		vol.step = 0.05
		vol.value = volume
		vol.custom_minimum_size.y = 42 if mobile else 22
		vol.value_changed.connect(func(v):
			vol_label.text = "Volume mestre  %d%%" % roundi(v * 100)
			emit_action("volume", v))
		body.add_child(vol)
		var cal_label = label("Ajuste de entrada  %+.0f ms" % calibration, 14, MUTED)
		body.add_child(cal_label)
		var cal = HSlider.new()
		cal.min_value = -150
		cal.max_value = 150
		cal.step = 5
		cal.value = calibration
		cal.custom_minimum_size.y = 42 if mobile else 22
		cal.value_changed.connect(func(v):
			cal_label.text = "Ajuste de entrada  %+.0f ms" % v
			emit_action("calibration", v))
		body.add_child(cal)
		body.add_child(label("Valores positivos avaliam o toque mais tarde.", 12, MUTED))
		add_button(body, "Calibrar com 8 batidas", "calibrate")
		add_button(body, "Guia de bateria: %s" % ("ligado" if guide else "desligado"), "guide")
		add_button(body, "Câmera: %s" % ("automática" if auto_camera else "manual"), "camera")
		if mobile:
			body.add_child(label("MIDI externo: ainda indisponível na edição Android. A importação de músicas MIDI está disponível.", 16, MUTED))
			add_button(body, "Alternar diagnóstico", "diagnostics")
		else:
			body.add_child(label("MIDI · %s" % (", ".join(midi_names) if not midi_names.is_empty() else "nenhum dispositivo"), 14, MUTED))
			add_button(body, "Atualizar dispositivos", "midi_refresh")
			body.add_child(label("Mapear pads MIDI", 16))
			for i in range(7):
				var mapped = str(custom_map.get(i, "GM"))
				add_button(body, "%s · %s%s" % [MAP.NAMES[i], mapped, " · toque agora" if learning == i else ""], "learn", i, learning == i)
			add_button(body, "Restaurar mapa GM", "reset_map")
	if not notice.is_empty():
		content.add_child(label(notice, 13, GOLD))
	var start = add_button(content, "▶   INICIAR SESSÃO", "start", null, true)
	start.custom_minimum_size.y = 64 if mobile else 48
	queue_redraw()

func loading():
	mode = "loading"
	new_panel()
	content.add_child(label("Preparando áudio", 24))
	content.add_child(label("Renderizando a trilha MIDI…", 16, MUTED))
	queue_redraw()

func calibrating():
	mode = "calibrating"
	new_panel()
	content.add_child(label("CALIBRAÇÃO", 14, TEAL))
	content.add_child(label("Toque junto aos cliques", 25))
	content.add_child(label("Toque no botão a cada clique. Prefira fones com fio." if mobile else "Pressione Espaço ou um pad MIDI a cada clique. Use fones para reduzir a interferência do alto-falante.", 18 if mobile else 16, MUTED))
	calibration_status = label("0 / 8 batidas", 21, TEAL)
	content.add_child(calibration_status)
	if mobile:
		var tap = add_button(content, "TOCAR NO CLIQUE", "calibration_tap", null, true)
		tap.custom_minimum_size.y = 110
		tap.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	add_button(content, "Cancelar", "cancel_calibration")
	queue_redraw()

func paused():
	mode = "paused"
	new_panel()
	content.add_child(label("SESSÃO PAUSADA", 14, TEAL))
	content.add_child(label("Pausa", 30))
	add_button(content, "Continuar", "resume", null, true)
	add_button(content, "Reiniciar", "restart")
	add_button(content, "Voltar ao menu", "menu")
	queue_redraw()

func results():
	mode = "results"
	new_panel()
	content.add_child(label("FIM DA SESSÃO", 14, TEAL))
	content.add_child(label("Resultado", 30))
	if score != null:
		content.add_child(label("%07d" % score.points, 36, WHITE))
		content.add_child(label("Precisão  %.1f%%" % score.accuracy(), 20, TEAL))
		content.add_child(label("%d acertos · %d erros · %d extras" % [score.hits, score.misses, score.extras], 15, MUTED))
		content.add_child(label("Maior sequência  %d" % score.best_combo, 16))
	add_button(content, "Jogar novamente", "restart", null, true)
	add_button(content, "Voltar ao menu", "menu")
	queue_redraw()

func playing():
	mode = "playing"
	clear_panel()
	if mobile:
		play_tools = HBoxContainer.new()
		play_tools.add_theme_constant_override("separation", 7)
		add_child(play_tools)
		for item in [["←", "orbit", -0.18], ["Auto", "orbit_auto", null], ["→", "orbit", 0.18], ["FPS", "diagnostics", null], ["Pausa", "pause", null]]:
			var b = add_button(play_tools, item[0], item[1], item[2])
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_resize_panel()
	queue_redraw()

# Geometry shared by the renderer and hit detection. The seven pads are
# contiguous but separated visibly; no overlap or reliance on mouse events.
func mobile_geometry() -> Dictionary:
	var lane_width = minf(180.0, (size.x - 108.0) / 7.0)
	var left = (size.x - lane_width * 7.0) * 0.5
	var pad_top = size.y - 140.0
	return {"width": lane_width, "left": left, "top": pad_top, "bottom": size.y - 24.0}

func touch_hit(pos: Vector2) -> Dictionary:
	if not mobile or mode != "playing" or demo:
		return {}
	var g = mobile_geometry()
	if pos.y < g.top or pos.y >= g.bottom or pos.x < g.left or pos.x >= g.left + g.width * 7.0:
		return {}
	var lane = clampi(floori((pos.x - g.left) / g.width), 0, 6)
	# Screen touch has no reliable pressure; vertical location represents dynamics.
	var velocity = lerpf(0.40, 1.0, clampf((pos.y - g.top) / (g.bottom - g.top), 0.0, 1.0))
	return {"lane": lane, "velocity": velocity}


func _text(p: Vector2, text: String, sz: int, color: Color):
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, color)

func _rect(r: Rect2, color: Color, radius := 8):
	draw_style_box(style(color, Color(color, 0.0), radius), r)

func _draw():
	if font == null: font = ThemeDB.fallback_font
	var w = size.x
	var h = size.y
	# Brand strip and a four-bar drum-meter mark.
	draw_rect(Rect2(0, 0, w, 80), Color(0.035, 0.05, 0.11, 0.93))
	draw_line(Vector2(0, 79), Vector2(w, 79), LINE, 1)
	for i in range(4):
		var heights = [15, 27, 21, 12]
		_rect(Rect2(29 + i * 7, 49 - heights[i], 4, heights[i]), TEAL if i < 3 else PURPLE, 2)
	_text(Vector2(66, 43), "DRUM MASTERS", 23, WHITE)
	_text(Vector2(67, 62), "RHYTHM  /  STAGE SERIES", 11, MUTED)
	if mode == "menu":
		var badge = Rect2(w - 193, 23, 163, 34)
		_rect(badge, PANEL)
		_text(badge.position + Vector2(13, 22), "●  ESTÚDIO  /  01", 13, TEAL)
		if current_player < MODEL.PLAYERS.size():
			var p = MODEL.PLAYERS[current_player]
			var x = maxf(455, w * 0.59)
			_rect(Rect2(x - 10, h - 100, minf(310, w - x - 15), 70), Color(0.07, 0.09, 0.18, 0.86))
			_text(Vector2(x + 3, h - 71), p.name.to_upper() + "  /  " + p.title.to_upper(), 17, p.color)
			_text(Vector2(x + 3, h - 48), "Palco 01 · modo toque" if mobile else "Palco 01 · Q/E câmera · C alterna", 12, MUTED)
	elif mode == "playing" or mode == "paused":
		if score != null:
			var x = maxf(300, w * 0.34)
			_text(Vector2(x, 31), "PONTUAÇÃO", 11, MUTED)
			_text(Vector2(x, 59), "%07d" % score.points, 23, WHITE)
			_text(Vector2(x + 155, 31), "SEQUÊNCIA", 11, MUTED)
			_text(Vector2(x + 155, 59), "%dx" % score.combo, 23, TEAL)
			_text(Vector2(x + 280, 31), "PRECISÃO", 11, MUTED)
			_text(Vector2(x + 280, 59), "%.1f%%" % score.accuracy(), 23, WHITE)
		var meter = Rect2(w - 153, 47, 120, 7)
		_text(Vector2(w - 153, 33), "FADIGA %d%%" % roundi(fatigue * 100), 12, MUTED)
		_rect(meter, LINE, 3)
		_rect(Rect2(meter.position, Vector2(meter.size.x * fatigue, meter.size.y)), GOLD, 3)
		if mode == "playing":
			_rect(Rect2(24, 98, 205, 62), Color(0.06, 0.08, 0.16, 0.83))
			_text(Vector2(36, 121), session_name, 16, WHITE)
			_text(Vector2(36, 143), player_name + ("  ·  DEMO" if demo else ""), 12, TEAL)
			var progress = clampf(now / maxf(duration, 0.1), 0.0, 1.0)
			draw_rect(Rect2(0, 78, w * progress, 2), TEAL)
			if mobile: _draw_mobile_highway(w, h)
			else: _draw_highway(w, h)
			if now < 0:
				var count = ceili(-now * 2.0)
				_text(Vector2(w * 0.5 - 56, h * 0.32), "PREPARE", 19, TEAL)
				_text(Vector2(w * 0.5 - 16, h * 0.32 + 44), str(count), 38, WHITE)
			elif feedback_age < 0.65:
				_rect(Rect2(24, h * 0.40, 165, 65), Color(0.06, 0.08, 0.16, 0.83))
				_text(Vector2(36, h * 0.40 + 25), feedback, 20, TEAL)
				_text(Vector2(36, h * 0.40 + 46), "%+.0f ms" % (feedback_delta * 1000), 13, MUTED)
	if debug_visible:
		var x = w - 270 if mobile else w - 244
		var dy = 70 if mobile and mode == "playing" else 0
		_rect(Rect2(x, 100 + dy, 220, 132), Color(0.06, 0.08, 0.16, 0.94))
		_text(Vector2(x + 12, 122 + dy), "DIAGNÓSTICO" if mobile else "DIAGNÓSTICO  /  F3", 13, TEAL)
		_text(Vector2(x + 12, 146 + dy), "%d FPS · %.1f ms/quadro" % [debug_fps, debug_frame_ms], 14, WHITE)
		_text(Vector2(x + 12, 167 + dy), "Pico %.1f ms" % debug_peak_ms, 14, MUTED)
		_text(Vector2(x + 12, 188 + dy), "Saída estimada %.1f ms" % debug_audio_ms, 14, MUTED)
		_text(Vector2(x + 12, 209 + dy), "Toque CPU %d µs" % debug_dispatch_us, 14, MUTED)
	if mode == "paused" or mode == "results" or mode == "loading" or mode == "calibrating":
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.07, 0.64))

func _draw_highway(w: float, h: float):
	var lane_width = minf(96.0, w / 8.5)
	var total = lane_width * 7
	var left = (w - total) * 0.5
	var top = h - 250
	var hit = h - 53
	draw_rect(Rect2(0, top - 12, w, 262), Color(0.035, 0.05, 0.11, 0.91))
	draw_line(Vector2(0, top - 12), Vector2(w, top - 12), LINE, 1)
	for i in range(7):
		var x = left + i * lane_width
		draw_rect(Rect2(x + 2, top, lane_width - 4, h - top - 8), Color(MAP.COLORS[i], 0.075 if i % 2 == 0 else 0.11))
		draw_line(Vector2(x, top), Vector2(x, h - 8), LINE, 1)
		var lit = pressed_age[i] < 0.13
		_rect(Rect2(x + 5, hit - 11, lane_width - 10, 23), MAP.COLORS[i] if lit else Color(MAP.COLORS[i], 0.27), 6)
		_text(Vector2(x + 8, h - 15), MAP.KEY_NAMES[i] + " · " + MAP.NAMES[i], 11, WHITE)
	draw_line(Vector2(left, hit), Vector2(left + total, hit), Color(1, 1, 1, 0.55), 2)
	for index in range(MAP.lower_bound(chart, now - 0.20), chart.size()):
		var n = chart[index]
		if n.time > now + 1.65: break
		if n.state != 0: continue
		var y = hit - (float(n.time) - now) / 1.65 * (hit - top)
		var x = left + int(n.lane) * lane_width + 7
		var thickness = 7 + float(n.velocity) * 8
		_rect(Rect2(x, y - thickness * 0.5, lane_width - 14, thickness), MAP.COLORS[n.lane], 4)

func _draw_mobile_highway(w: float, h: float):
	var g = mobile_geometry()
	var lane_width: float = g.width
	var left: float = g.left
	var hit: float = g.top
	var top = hit - 188.0
	var bottom: float = g.bottom
	draw_rect(Rect2(0, top - 10, w, h - top + 10), Color(0.035, 0.05, 0.11, 0.93))
	for i in range(7):
		var x = left + i * lane_width
		draw_rect(Rect2(x + 2, top, lane_width - 4, hit - top), Color(MAP.COLORS[i], 0.10))
		var lit = pressed_age[i] < 0.13
		_rect(Rect2(x + 4, hit + 3, lane_width - 8, bottom - hit - 3), MAP.COLORS[i] if lit else Color(MAP.COLORS[i], 0.24), 10)
		draw_line(Vector2(x + 10, (hit + bottom) * 0.5), Vector2(x + lane_width - 10, (hit + bottom) * 0.5), Color(MAP.COLORS[i], 0.45), 1)
		var name = MAP.NAMES[i]
		var text_width = font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		_text(Vector2(x + (lane_width - text_width) * 0.5, hit + 36), name, 20, INK if lit else WHITE)
		_text(Vector2(x + lane_width * 0.5 - 22, bottom - 22), "forte", 15, INK if lit else MUTED)
		draw_line(Vector2(x, top), Vector2(x, hit), LINE, 1)
	draw_line(Vector2(left, hit), Vector2(left + lane_width * 7, hit), WHITE, 3)
	for index in range(MAP.lower_bound(chart, now - 0.20), chart.size()):
		var n = chart[index]
		if n.time > now + 1.65: break
		if n.state != 0: continue
		var y = hit - (float(n.time) - now) / 1.65 * (hit - top)
		var x = left + int(n.lane) * lane_width + 8
		var thickness = 9 + float(n.velocity) * 10
		_rect(Rect2(x, y - thickness * 0.5, lane_width - 16, thickness), MAP.COLORS[n.lane], 4)
