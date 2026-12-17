extends SceneTree

const MIDI = preload("res://scripts/midi_file.gd")
const MODEL = preload("res://scripts/drummer_model.gd")
const SCORE = preload("res://scripts/score.gd")
const RENDER = preload("res://scripts/backing_renderer.gd")

func _initialize():
	var bytes = FileAccess.get_file_as_bytes("res://assets/songs/neon_circuit.mid")
	var begin = Time.get_ticks_usec()
	var song = {}
	for i in range(30): song = MIDI.parse(bytes)
	var parse_us = (Time.get_ticks_usec() - begin) / 30.0
	begin = Time.get_ticks_msec()
	var rendered = RENDER.render(song, true)
	var render_ms = Time.get_ticks_msec() - begin
	if rendered.has("error"):
		printerr(rendered.error)
		quit(1)
		return
	var chart = []
	for i in range(10000):
		chart.append({"time": float(i) * 0.1, "lane": i % 7, "velocity": 0.8, "state": 0})
	var scorer = SCORE.new()
	scorer.reset(chart)
	var player = MODEL.new()
	player.reset()
	begin = Time.get_ticks_usec()
	for n in chart:
		var result = player.strike(n.lane, 0.8, n.time)
		scorer.hit(n.lane, n.time, result)
		scorer.expire(n.time)
	var hit_us = (Time.get_ticks_usec() - begin) / 10000.0
	print("MIDI parse average: %.1f us" % parse_us)
	print("Backing + guide render: %d ms" % render_ms)
	print("Model + score average: %.1f us/strike" % hit_us)
	print("CPU-only measurements; no physical audio latency or GPU measurement.")
	quit()
