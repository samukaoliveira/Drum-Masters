extends SceneTree
## Real-time integration test. Takes approximately the length of the demo song.
const GAME = preload("res://main.tscn")

func _initialize():
	run.call_deferred()

func run():
	var game = GAME.instantiate()
	root.add_child(game)
	game.start_session(true)
	var deadline = Time.get_ticks_msec() + 60000
	while game.state != "results" and Time.get_ticks_msec() < deadline:
		await create_timer(0.10).timeout
	var ok = game.state == "results"
	if ok:
		var expected = game.songs[0].chart.size()
		ok = game.score.hits + game.score.misses == expected and game.score.extras == 0 and game.score.accuracy() > 70.0
		print("Session: hits=%d misses=%d extras=%d accuracy=%.1f%%" % [
			game.score.hits, game.score.misses, game.score.extras, game.score.accuracy()])
	else:
		printerr("Session timed out in state: ", game.state)
	game.queue_free()
	await create_timer(0.25).timeout
	quit(0 if ok else 1)
