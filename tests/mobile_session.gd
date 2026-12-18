extends SceneTree
## Headless regression for the Android UI using the real game and touch events.
const GAME = preload("res://main.tscn")
var checks := 0
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", description)

func touch(game, index: int, point: Vector2, pressed := true):
	var event = InputEventScreenTouch.new()
	event.index = index
	event.position = game.ui.get_global_transform_with_canvas() * point
	event.pressed = pressed
	game._input(event)

func run():
	var game = GAME.instantiate()
	game.mobile_ui = true
	root.add_child(game)
	await process_frame
	check(game.ui.mobile, "mobile layout enabled")
	check(game.stage.mobile_quality, "mobile performance profile")
	game.ui.size = Vector2(1280, 800)
	game.start_session(false)
	var deadline = Time.get_ticks_msec() + 15000
	while game.state == "loading" and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	check(game.state == "playing", "start real audio session")
	if game.state != "playing":
		game.queue_free()
		quit(1)
		return
	for resolution in [Vector2(1280,800), Vector2(1778,800), Vector2(1920,800)]:
		game.ui.size = resolution
		var g = game.ui.mobile_geometry()
		for lane in range(7):
			var x = g.left + (lane + 0.5) * g.width
			var soft = game.ui.touch_hit(Vector2(x, g.top + 3))
			var strong = game.ui.touch_hit(Vector2(x, g.bottom - 3))
			check(not soft.is_empty() and soft.lane == lane and strong.lane == lane, "all pads mapped")
			check(soft.velocity < 0.5 and strong.velocity > 0.95, "touch dynamics")
		check(game.ui.touch_hit(Vector2(g.left, g.top - 1)).is_empty(), "highway not touch pad")
		check(game.ui.touch_hit(Vector2(g.left + g.width * 7, g.top + 2)).is_empty(), "outside pads ignored")
		check(game.ui.touch_hit(Vector2(g.left, g.bottom)).is_empty(), "bottom margin ignored")
	game.ui.size = Vector2(1280,800)
	var g = game.ui.mobile_geometry()
	# Skip the audio preroll while keeping the real hit/model path.
	game.backing.seek(2.3)
	game.last_clock = 0.3
	var before = game.score.hits + game.score.extras + game.score.misses
	touch(game, 1, Vector2(g.left + g.width * 0.5, g.top + 50))
	touch(game, 2, Vector2(g.left + g.width * 1.5, g.top + 50))
	check(game.pressed_age[0] == 0 and game.pressed_age[1] == 0, "two independent finger strikes")
	var after = game.score.hits + game.score.extras + game.score.misses
	check(after > before, "touch reaches scoring path")
	touch(game, 1, Vector2(g.left + g.width * 0.5, g.top + 50), false)
	check(game.score.hits + game.score.extras + game.score.misses == after, "release not scored")
	game.on_action("pause", null)
	check(game.state == "paused" and game.backing.stream_paused, "pause control")
	check(game.ui.touch_hit(Vector2(g.left, g.top + 30)).is_empty(), "paused input blocked")
	game.on_action("resume", null)
	check(game.state == "playing" and not game.backing.stream_paused, "resume control")
	game.on_action("orbit", -0.18)
	check(not game.stage.auto_orbit, "manual camera")
	game.on_action("orbit_auto", null)
	check(game.stage.auto_orbit, "automatic camera")
	game.show_menu()
	game.start_calibration()
	check(game.state == "calibrating", "touch calibration mode")
	game.on_action("cancel_calibration", null)
	check(game.state == "menu", "calibration cancellation")
	# Private MIDI import is exercised with a local path in place of the system URI.
	check(game.import_mobile_song("res://assets/songs/neon_circuit.mid"), "private MIDI import")
	var imported = game.songs.back().path
	check(FileAccess.file_exists(imported), "local copy persists")
	check(not game.import_mobile_song("res://assets/songs/neon_circuit.mid"), "duplicate rejected")
	DirAccess.remove_absolute(imported)
	game.songs.pop_back()
	game.queue_free()
	await create_timer(0.25).timeout
	print("Mobile checks: %d, failures: %d" % [checks, failures])
	quit(0 if failures == 0 else 1)
