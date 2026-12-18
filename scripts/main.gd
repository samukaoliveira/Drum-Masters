extends Node

const MIDI = preload("res://scripts/midi_file.gd")
const MAP = preload("res://scripts/drum_map.gd")
const MODEL = preload("res://scripts/drummer_model.gd")
const SCORE = preload("res://scripts/score.gd")
const RENDER = preload("res://scripts/backing_renderer.gd")
const CAL = preload("res://scripts/calibration.gd")
const STAGE = preload("res://scripts/stage.gd")
const UI = preload("res://scripts/interface.gd")
const SETTINGS = "user://drum_masters.cfg"
const DEFAULT_SONG = "res://assets/songs/neon_circuit.mid"

var mobile_ui := OS.get_name() == "Android" or OS.get_cmdline_user_args().has("--mobile-ui")
var app_suspended := false
var stage
var ui
var backing: AudioStreamPlayer
var players: Array = []
var samples: Array = []
var voice_index := 0
var songs: Array = []
var selected_song := 0
var selected_player := 0
var model
var score
var state := "menu"
var thread: Thread
var cached_key := ""
var cached_stream: AudioStreamWAV
var session_demo := false
var session_guide := false
var pending: Array = []
var auto_index := 0
var feedback_age := 10.0
var pressed_age = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
var paused_time := -2.0
var last_clock := -2.1
var menu_clock := 0.0
var menu_step := 0
var frame_average := 0.016
var frame_peak := 0.0
var debug_interval := 0.0
var file_dialog: FileDialog
var settings = ConfigFile.new()
var midi_open := false
var cal_used = {}
var cal_offsets = []

func _ready():
	load_settings()
	stage = STAGE.new()
	stage.mobile_quality = mobile_ui
	add_child(stage)
	stage.auto_orbit = ui_camera
	stage.set_accent(MODEL.PLAYERS[selected_player].color)
	var layer = CanvasLayer.new()
	add_child(layer)
	ui = UI.new()
	ui.mobile = mobile_ui
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.action.connect(on_action)
	backing = AudioStreamPlayer.new()
	add_child(backing)
	for i in range(20):
		var p = AudioStreamPlayer.new()
		p.max_polyphony = 1
		add_child(p)
		players.append(p)
	for name in MAP.FILES:
		samples.append(load("res://assets/audio/" + name + ".wav"))
	file_dialog = FileDialog.new()
	file_dialog.title = "Importar música MIDI"
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = PackedStringArray(["*.mid, *.midi ; Arquivos MIDI ; audio/midi, audio/x-midi"])
	file_dialog.use_native_dialog = true
	add_child(file_dialog)
	file_dialog.file_selected.connect(import_song)
	add_song(DEFAULT_SONG, "Neon Circuit")
	var paths = settings.get_value("library", "paths", PackedStringArray())
	for path in paths:
		if FileAccess.file_exists(path):
			add_song(path, path.get_file().get_basename().rsplit("_", true, 1)[0] if OS.get_name() == "Android" else path.get_file().get_basename())
	if DisplayServer.get_name() != "headless" and OS.get_name() != "Android": refresh_midi(false)
	apply_volume()
	show_menu()
	if OS.get_cmdline_user_args().has("--demo"):
		start_session.call_deferred(true)
	elif OS.get_cmdline_user_args().has("--play"):
		start_session.call_deferred(false)

var ui_camera := true
var ui_volume := 0.8
var ui_calibration := 0.0
var ui_guide := false
var midi_map = {}
var learning := -1
var midi_names = []
var notice := ""
var tab := "music"

func load_settings():
	settings.load(SETTINGS)
	selected_player = clampi(int(settings.get_value("game", "player", 0)), 0, MODEL.PLAYERS.size() - 1)
	ui_camera = bool(settings.get_value("game", "camera", true))
	ui_volume = clampf(float(settings.get_value("audio", "volume", 0.8)), 0.0, 1.0)
	ui_calibration = clampf(float(settings.get_value("audio", "calibration_ms", 0.0)), -150.0, 150.0)
	ui_guide = bool(settings.get_value("audio", "guide", false))
	midi_map = settings.get_value("midi", "mapping", {})

func save_settings():
	settings.set_value("game", "player", selected_player)
	settings.set_value("game", "camera", ui_camera)
	settings.set_value("audio", "volume", ui_volume)
	settings.set_value("audio", "calibration_ms", ui_calibration)
	settings.set_value("audio", "guide", ui_guide)
	settings.set_value("midi", "mapping", midi_map)
	var paths = PackedStringArray()
	for song in songs:
		if song.path != DEFAULT_SONG: paths.append(song.path)
	settings.set_value("library", "paths", paths)
	settings.save(SETTINGS)

func apply_volume():
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, ui_volume)))
	AudioServer.set_bus_mute(0, ui_volume <= 0.0001)

func add_song(path: String, title: String) -> bool:
	for s in songs:
		if s.path == path: return false
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		notice = "Não foi possível abrir o arquivo MIDI."
		return false
	if file.get_length() > 16000000:
		notice = "Arquivo MIDI excede 16 MB."
		return false
	var bytes = file.get_buffer(file.get_length())
	file.close()
	return add_song_bytes(path, title, bytes)

func add_song_bytes(path: String, title: String, bytes: PackedByteArray) -> bool:
	var parsed = MIDI.parse(bytes)
	if parsed.has("error"):
		notice = parsed.error
		return false
	if parsed.durationMillis > RENDER.MAX_SECONDS * 1000:
		notice = "A reprodução aceita músicas de até 3 minutos."
		return false
	var chart = MAP.chart(parsed.events)
	if chart.is_empty():
		notice = "Nenhuma batida GM no canal 10. Use uma faixa de bateria General MIDI."
		return false
	songs.append({"path": path, "name": title, "parsed": parsed, "chart": chart})
	notice = ""
	return true

func import_song(path: String):
	var imported := false
	if OS.get_name() == "Android":
		imported = import_mobile_song(path)
	else:
		imported = add_song(path, path.get_file().get_basename())
	if imported:
		selected_song = songs.size() - 1
		save_settings()
	show_menu()

# Android's picker returns a temporary content URI. Keep a private copy
# so imported songs remain available after the app restarts.
func import_mobile_song(path: String) -> bool:
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		notice = "Não foi possível ler o arquivo selecionado."
		return false
	if file.get_length() > 16000000:
		notice = "Arquivo MIDI excede 16 MB."
		return false
	var bytes = file.get_buffer(file.get_length())
	file.close()
	var title = path.uri_decode().get_file().get_basename().get_slice(":", 1)
	if title.is_empty(): title = path.uri_decode().get_file().get_basename()
	if title.is_empty() or title.is_valid_int(): title = "Música MIDI"
	var hash = HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	var digest = hash.finish().hex_encode().substr(0, 12)
	title = title.validate_filename().substr(0, 64)
	var dest = "user://songs/%s_%s.mid" % [title, digest]
	for song in songs:
		if song.path == dest:
			notice = "Esta música já está na biblioteca."
			return false
	if not add_song_bytes(dest, title, bytes):
		return false
	var err = DirAccess.make_dir_recursive_absolute("user://songs")
	var output = FileAccess.open(dest, FileAccess.WRITE) if err == OK else null
	if output == null:
		songs.pop_back()
		notice = "Não foi possível salvar a música no aplicativo."
		return false
	var written = output.store_buffer(bytes)
	output.close()
	if not written:
		songs.pop_back()
		DirAccess.remove_absolute(dest)
		notice = "Falha ao gravar a música no armazenamento."
		return false
	return true

func refresh_midi(show_error := true):
	if OS.get_name() == "Android":
		midi_names = []
		if show_error: notice = "Entrada MIDI externa ainda não disponível no Android."
		return
	# Some Linux environments have no ALSA sequencer. Opening it in Godot
	# can fail before the backend returns an error.
	if OS.get_name() == "Linux":
		if not DirAccess.dir_exists_absolute("/dev/snd") or not DirAccess.get_files_at("/dev/snd").has("seq"):
			midi_names = []
			if show_error: notice = "ALSA MIDI indisponível neste sistema."
			return
	notice = ""
	if midi_open: OS.close_midi_inputs()
	OS.open_midi_inputs()
	midi_open = true
	midi_names = Array(OS.get_connected_midi_inputs())

func show_menu():
	state = "menu"
	backing.stop()
	backing.stream_paused = false
	pending.clear()
	for p in players: p.stop()
	stage.menu_mode = true
	stage.auto_orbit = ui_camera
	ui.current_song = selected_song
	ui.current_player = selected_player
	ui.songs = songs
	ui.tab = tab
	ui.calibration = ui_calibration
	ui.volume = ui_volume
	ui.guide = ui_guide
	ui.auto_camera = ui_camera
	ui.midi_names = midi_names
	ui.custom_map = midi_map
	ui.learning = learning
	ui.notice = notice
	ui.menu()

func on_action(action: String, value):
	match action:
		"tab":
			tab = value
			learning = -1
			notice = ""
			show_menu()
		"song":
			selected_song = int(value)
			notice = ""
			show_menu()
		"player":
			selected_player = int(value)
			stage.set_accent(MODEL.PLAYERS[selected_player].color)
			save_settings()
			show_menu()
		"import":
			file_dialog.popup_centered_ratio(0.72)
		"start", "restart":
			start_session(false)
		"demo":
			start_session(true)
		"pad":
			strike(int(value.lane), float(value.velocity))
		"calibration_tap":
			if state == "calibrating": calibration_tap()
		"pause":
			pause_session()
		"orbit":
			ui_camera = false
			stage.auto_orbit = false
			stage.orbit = clampf(stage.orbit + float(value), -1.15, 1.25)
			save_settings()
		"orbit_auto":
			ui_camera = not ui_camera
			stage.auto_orbit = ui_camera
			save_settings()
		"diagnostics":
			ui.debug_visible = not ui.debug_visible
			ui.queue_redraw()
		"resume":
			resume_session()
		"menu":
			notice = ""
			show_menu()
		"calibrate":
			start_calibration()
		"cancel_calibration":
			backing.stop()
			show_menu()
		"volume":
			ui_volume = float(value)
			apply_volume()
			save_settings()
		"calibration":
			ui_calibration = float(value)
			save_settings()
		"guide":
			ui_guide = not ui_guide
			save_settings()
			show_menu()
		"camera":
			ui_camera = not ui_camera
			save_settings()
			show_menu()
		"midi_refresh":
			refresh_midi()
			show_menu()
		"learn":
			learning = -1 if learning == int(value) else int(value)
			show_menu()
		"reset_map":
			midi_map = {}
			learning = -1
			save_settings()
			show_menu()

func start_calibration():
	state = "calibrating"
	learning = -1
	cal_used.clear()
	cal_offsets.clear()
	ui.calibrating()
	backing.stream = CAL.make_track()
	backing.stream_paused = false
	backing.play()

func calibration_time() -> float:
	return backing.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()

func calibration_tap():
	var t = calibration_time()
	var beat = CAL.nearest_beat(t, cal_used)
	if beat < 0: return
	cal_used[beat] = true
	cal_offsets.append(t - (CAL.FIRST + beat * CAL.PERIOD))
	ui.calibration_status.text = "%d / %d batidas" % [cal_offsets.size(), CAL.BEATS]

func finish_calibration():
	backing.stop()
	var result = CAL.estimate(cal_offsets)
	if result.has("error"):
		notice = result.error
	else:
		ui_calibration = result.offset_ms
		notice = "Ajuste salvo: %+.0f ms." % ui_calibration
		save_settings()
	show_menu()

func start_session(demo: bool):
	if songs.is_empty():
		notice = "Importe uma música para iniciar."
		show_menu()
		return
	learning = -1
	session_demo = demo
	session_guide = ui_guide or demo
	var key = str(selected_song) + ":" + str(session_guide)
	if cached_stream != null and cached_key == key:
		begin_play(cached_stream)
		return
	state = "loading"
	backing.stop()
	ui.loading()
	thread = Thread.new()
	var err = thread.start(RENDER.render.bind(songs[selected_song].parsed, session_guide))
	if err != OK:
		thread = null
		notice = "Não foi possível iniciar a preparação de áudio."
		show_menu()

func finish_render():
	var result = thread.wait_to_finish()
	thread = null
	if result.has("error"):
		notice = result.error
		show_menu()
		return
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = int(result.rate)
	stream.stereo = false
	stream.data = result.pcm
	cached_stream = stream
	cached_key = str(selected_song) + ":" + str(session_guide)
	begin_play(stream)
	if app_suspended: pause_session()

func begin_play(stream: AudioStreamWAV):
	state = "playing"
	model = MODEL.new(MODEL.PLAYERS[selected_player])
	model.reset()
	score = SCORE.new()
	score.reset(songs[selected_song].chart)
	auto_index = 0
	pending.clear()
	pressed_age = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
	feedback_age = 10.0
	last_clock = -RENDER.PREROLL - 0.2
	stage.menu_mode = false
	stage.auto_orbit = ui_camera
	ui.score = score
	ui.chart = score.notes
	ui.duration = songs[selected_song].parsed.durationMillis / 1000.0
	ui.demo = session_demo
	ui.session_name = songs[selected_song].name
	ui.player_name = MODEL.PLAYERS[selected_player].name
	ui.playing()
	backing.stream = stream
	backing.stream_paused = false
	backing.play()

func song_time() -> float:
	if state == "paused": return paused_time
	if not backing.playing: return last_clock
	# Position is updated by the audio mixer. Interpolate to the audible clock.
	var t = backing.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency() - RENDER.PREROLL
	# Mixing boundaries and driver reports can briefly move backwards.
	last_clock = maxf(last_clock, t)
	return last_clock

func input_time() -> float:
	return song_time() + ui_calibration / 1000.0

func pause_session():
	if state != "playing": return
	paused_time = song_time()
	backing.stream_paused = true
	state = "paused"
	ui.paused()
	for p in players: p.stop()

func resume_session():
	if state != "paused": return
	state = "playing"
	last_clock = paused_time
	backing.stream_paused = false
	ui.playing()

func play_hit(lane: int, velocity: float):
	var p = players[voice_index]
	voice_index = (voice_index + 1) % players.size()
	p.stream = samples[lane]
	p.volume_db = linear_to_db(maxf(0.03, velocity * 0.82))
	p.play()

func strike(lane: int, velocity: float):
	var started = Time.get_ticks_usec()
	if state != "playing" or session_demo: return
	var t = input_time()
	if t < -0.18: return
	var performance = model.strike(lane, velocity, t)
	var result = score.hit(lane, t, performance)
	ui.feedback = result.label
	ui.feedback_delta = result.delta
	feedback_age = 0.0
	pressed_age[lane] = 0.0
	# Queue character-limited strikes until their scheduled time.
	pending.append({"time": maxf(t, performance.time), "lane": lane, "limb": performance.limb, "velocity": performance.velocity})
	pending.sort_custom(func(a, b): return a.time < b.time)
	dispatch_pending(t)
	ui.debug_dispatch_us = Time.get_ticks_usec() - started

func dispatch_pending(t: float):
	while not pending.is_empty() and pending[0].time <= t + 0.001:
		var item = pending.pop_front()
		stage.trigger(item.lane, item.limb)
		play_hit(item.lane, item.velocity)

func _notification(what: int):
	if ui == null or backing == null: return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if OS.get_name() != "Android": return
		app_suspended = true
		if state == "playing": pause_session()
		elif state == "calibrating":
			backing.stop()
			show_menu()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		app_suspended = false
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		match state:
			"playing": pause_session()
			"paused": show_menu()
			"results", "calibrating": show_menu()
			"menu":
				if tab != "music":
					tab = "music"
					show_menu()
				else:
					get_tree().quit()

func _input(event: InputEvent):
	# Touch-down, not release: independent pointer indices allow chords
	# and keep input on the same clock/scoring path as keyboard and MIDI.
	if mobile_ui and state == "playing" and event is InputEventScreenTouch and event.pressed:
		var local = ui.get_global_transform_with_canvas().affine_inverse() * event.position
		var hit = ui.touch_hit(local)
		if not hit.is_empty():
			on_action("pad", hit)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMIDI:
		if event.message == 9 and event.velocity > 0:
			if state == "calibrating":
				calibration_tap()
				return
			var pitch = int(event.pitch)
			if state == "menu" and learning >= 0:
				# A pitch has one destination. Remove an older custom assignment.
				for k in midi_map.keys():
					if int(midi_map[k]) == pitch: midi_map.erase(k)
				midi_map[learning] = pitch
				learning = -1
				save_settings()
				show_menu()
				return
			var lane = -1
			for k in midi_map:
				if int(midi_map[k]) == pitch: lane = int(k)
			if lane < 0 and MAP.GM.has(pitch): lane = MAP.GM[pitch]
			if lane >= 0 and lane < 7: strike(lane, float(event.velocity) / 127.0)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3:
			ui.debug_visible = not ui.debug_visible
			ui.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if state == "calibrating" and event.keycode == KEY_SPACE:
			calibration_tap()
			return
		if event.keycode == KEY_ESCAPE:
			if state == "calibrating":
				backing.stop()
				show_menu()
			elif state == "playing": pause_session()
			elif state == "paused": resume_session()
			elif state == "results": show_menu()
			return
		if event.keycode == KEY_Q or event.keycode == KEY_E:
			stage.auto_orbit = false
			ui_camera = false
			stage.orbit = clampf(stage.orbit + (-0.14 if event.keycode == KEY_Q else 0.14), -1.15, 1.25)
			save_settings()
			return
		if event.keycode == KEY_C and state != "loading":
			ui_camera = not ui_camera
			stage.auto_orbit = ui_camera
			save_settings()
			if state == "menu": show_menu()
			return
		if state == "playing":
			var lane = MAP.KEYS.find(event.keycode)
			if lane >= 0:
				var velocity = 0.43 if event.shift_pressed else (1.0 if event.ctrl_pressed else 0.83)
				strike(lane, velocity)

func _process(dt: float):
	if ui == null: return
	frame_average = lerpf(frame_average, dt, 0.08)
	frame_peak = maxf(frame_peak, dt)
	debug_interval += dt
	if ui.debug_visible and debug_interval >= 0.5:
		ui.debug_fps = Engine.get_frames_per_second()
		ui.debug_frame_ms = frame_average * 1000.0
		ui.debug_peak_ms = frame_peak * 1000.0
		ui.debug_audio_ms = AudioServer.get_output_latency() * 1000.0
		ui.queue_redraw()
	if debug_interval >= 2.0:
		debug_interval = 0.0
		frame_peak = 0.0
	if state == "loading" and thread != null and not thread.is_alive():
		finish_render()
	if state == "calibrating":
		if calibration_time() >= CAL.END or not backing.playing:
			finish_calibration()
		return
	if state == "menu":
		menu_clock += dt
		if menu_clock >= 0.30:
			menu_clock = 0.0
			var pattern = [2, 0, 2, 1, 2, 0, 2, 1, 3, 4]
			var lane = pattern[menu_step % pattern.size()]
			stage.trigger(lane, menu_step % 2)
			menu_step += 1
	if state != "playing": return
	var t = song_time()
	var adjusted = t + ui_calibration / 1000.0
	model.advance(adjusted)
	stage.clear_preparation()
	var next_hand = 0 if model.hands[0] <= model.hands[1] else 1
	for i in range(MAP.lower_bound(score.notes, adjusted), score.notes.size()):
		var upcoming = score.notes[i]
		var remaining = float(upcoming.time) - adjusted
		if remaining > 0.17: break
		if upcoming.state == 0 and upcoming.lane != 0:
			stage.prepare(upcoming.lane, next_hand, remaining)
			next_hand = 1 - next_hand
	if session_demo:
		while auto_index < score.notes.size() and score.notes[auto_index].time <= adjusted:
			var n = score.notes[auto_index]
			var performance = model.strike(n.lane, n.velocity, n.time)
			var result = score.hit(n.lane, n.time, performance)
			stage.trigger(n.lane, performance.limb)
			ui.feedback = result.label
			ui.feedback_delta = result.delta
			feedback_age = 0.0
			pressed_age[n.lane] = 0.0
			auto_index += 1
	dispatch_pending(adjusted)
	score.expire(adjusted)
	feedback_age += dt
	for i in range(7): pressed_age[i] += dt
	ui.now = t
	ui.fatigue = model.fatigue
	ui.feedback_age = feedback_age
	ui.pressed_age = pressed_age
	ui.queue_redraw()
	if t > ui.duration + 0.55:
		score.expire(ui.duration + 0.5)
		state = "results"
		backing.stop()
		pending.clear()
		ui.score = score
		ui.results()

func _exit_tree():
	if backing != null: backing.stop()
	for p in players: p.stop()
	if thread != null:
		thread.wait_to_finish()
	if midi_open: OS.close_midi_inputs()
