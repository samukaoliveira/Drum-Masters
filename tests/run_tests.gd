extends SceneTree

const MIDI = preload("res://scripts/midi_file.gd")
const MAP = preload("res://scripts/drum_map.gd")
const MODEL = preload("res://scripts/drummer_model.gd")
const SCORE = preload("res://scripts/score.gd")
const RENDER = preload("res://scripts/backing_renderer.gd")
const CAL = preload("res://scripts/calibration.gd")
const GAME = preload("res://main.tscn")
var checks := 0
var failures := 0

func check(condition: bool, message: String):
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)

func _initialize():
	run.call_deferred()

func fixture() -> PackedByteArray:
	var track = "00ff510307a120009924648360240000ff5103061a8000992a5083602a0000ff2f00".hex_decode()
	var header = "4d546864000000060000000101e04d54726b".hex_decode()
	var length = PackedByteArray()
	length.resize(4)
	length[3] = track.size()
	header.append_array(length)
	header.append_array(track)
	return header

func run():
	var midi = MIDI.parse(fixture())
	check(not midi.has("error"), "valid type-0 MIDI")
	if not midi.has("error"):
		check(midi.division == 480, "PPQ")
		check(absf(midi.durationMillis - 900.0) < 0.01, "tempo change duration")
		check(absf(MIDI.tick_to_millis(960, 480, midi.tempos) - 900.0) < 0.01, "tick conversion")
		check(MIDI.millis_to_tick(900, 480, midi.tempos) == 960, "inverse conversion")
		check(midi.events.size() == 4, "running status and note-offs")
		var chart = MAP.chart(midi.events)
		check(chart.size() == 2, "zero-velocity note excluded")
		check(chart[0].lane == 0 and chart[1].lane == 2, "GM mapping")
		check(absf(chart[1].time - 0.5) < 0.00001, "chart timestamps")
	var truncated = fixture()
	truncated.resize(truncated.size() - 2)
	check(MIDI.parse(truncated).has("error"), "truncated input rejected")
	var smpte = fixture()
	smpte[12] = 0x80
	check(MIDI.parse(smpte).has("error"), "SMPTE rejected")
	check(MIDI.parse(PackedByteArray()).has("error"), "empty input rejected")

	var demo = MIDI.parse(FileAccess.get_file_as_bytes("res://assets/songs/neon_circuit.mid"))
	check(not demo.has("error"), "bundled type-1 MIDI")
	if not demo.has("error"):
		check(MAP.chart(demo.events).size() == 216, "demo chart note count")
		check(demo.tempos.size() == 3, "tempo map includes default and changes")
		check(demo.durationMillis > 30000 and demo.durationMillis < 40000, "demo duration")

	var scorer = SCORE.new()
	scorer.reset([
		{"time": 1.0, "lane": 0, "velocity": 0.8, "state": 0},
		{"time": 2.0, "lane": 1, "velocity": 0.7, "state": 0},
		{"time": 3.0, "lane": 2, "velocity": 0.7, "state": 0}
	])
	var result = scorer.hit(0, 1.0, {"time": 1.0, "velocity": 0.8})
	check(result.label == "PERFEITO" and scorer.points == 100, "perfect score")
	scorer.hit(5, 1.5, {"time": 1.5, "velocity": 0.8})
	check(scorer.extras == 1 and scorer.combo == 0, "extra strike resets combo")
	scorer.expire(2.3)
	check(scorer.misses == 1, "miss expiry")
	scorer.hit(2, 3.0, {"time": 3.3, "velocity": 0.7})
	check(scorer.misses == 2, "late physical strike")
	check(scorer.accuracy() > 0 and scorer.accuracy() < 100, "accuracy includes misses")

	var fast = MODEL.new(MODEL.PLAYERS[2])
	var slow = MODEL.new(MODEL.PLAYERS[0])
	fast.reset()
	slow.reset()
	for i in range(20):
		fast.strike(0, 0.9, float(i) * 0.03)
		slow.strike(0, 0.9, float(i) * 0.03)
	check(fast.foot < slow.foot, "speed changes repeat delay")
	check(fast.fatigue > 0 and slow.fatigue > 0, "fatigue accumulates")
	var fatigue_before = fast.fatigue
	fast.advance(20.0)
	check(fast.fatigue < fatigue_before, "fatigue recovers")

	var small = MIDI.parse(fixture())
	var rendered = RENDER.render(small, true)
	check(not rendered.has("error") and rendered.has("pcm"), "sample-timed PCM render")
	if rendered.has("pcm"):
		check(rendered.pcm.size() == int((RENDER.PREROLL + 0.9 + 1.6) * RENDER.RATE) * 2, "PCM duration")
		check(rendered.pcm.decode_s16(int((RENDER.PREROLL + 0.01) * RENDER.RATE) * 2) != 0, "guide drum audible")

	check(CAL.nearest_beat(1.03, {}) == 0, "calibration nearest beat")
	check(CAL.nearest_beat(1.03, {0: true}) == -1, "calibration duplicate rejected")
	check(CAL.estimate([0.03, 0.04, 0.05, 0.04]).offset_ms == -40.0, "calibration median")
	check(CAL.estimate([0.02]).has("error"), "calibration insufficient taps")

	var game = GAME.instantiate()
	root.add_child(game)
	await process_frame
	check(game.state == "menu" and game.songs.size() >= 1, "main scene and library")
	var start = Time.get_ticks_msec()
	game.start_session(true)
	while game.state == "loading" and Time.get_ticks_msec() - start < 60000:
		await create_timer(0.02).timeout
	check(game.state == "playing", "background render starts session")
	if game.state == "playing":
		await create_timer(0.18).timeout
		var t1 = game.song_time()
		game.pause_session()
		await create_timer(0.10).timeout
		check(absf(game.song_time() - game.paused_time) < 0.001, "pause freezes clock")
		game.resume_session()
		check(game.state == "playing", "resume session")
		check(t1 < 0, "count-in before first beat")
		game.show_menu()
		check(game.state == "menu", "return to menu")
	game.queue_free()
	await create_timer(0.25).timeout

	print("Tests: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
