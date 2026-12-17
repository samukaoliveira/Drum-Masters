extends RefCounted

const WINDOW = 0.180
const MAP = preload("res://scripts/drum_map.gd")
var expiry_index := 0
var points := 0
var combo := 0
var best_combo := 0
var hits := 0
var misses := 0
var extras := 0
var quality_sum := 0.0
var notes: Array = []

func reset(chart: Array):
	notes = chart.duplicate(true)
	points = 0
	combo = 0
	best_combo = 0
	hits = 0
	misses = 0
	extras = 0
	quality_sum = 0.0
	expiry_index = 0

func expire(t: float):
	while expiry_index < notes.size():
		var n = notes[expiry_index]
		if t - float(n.time) <= WINDOW: break
		if n.state == 0:
			n.state = 2
			misses += 1
			combo = 0
		expiry_index += 1

func hit(lane: int, pressed: float, performance: Dictionary) -> Dictionary:
	var best = -1
	var distance = WINDOW + 0.00001
	for i in range(MAP.lower_bound(notes, pressed - WINDOW), notes.size()):
		var n = notes[i]
		if n.time > pressed + WINDOW: break
		if n.state != 0 or n.lane != lane: continue
		var d = absf(float(n.time) - pressed)
		if d < distance:
			distance = d
			best = i
	if best < 0:
		extras += 1
		combo = 0
		return {"label": "EXTRA", "quality": 0.0, "delta": 0.0}
	var note = notes[best]
	note.state = 1
	var delta = float(performance.time) - float(note.time)
	var timing = clampf(1.0 - absf(delta) / WINDOW, 0.0, 1.0)
	var dynamics = clampf(1.0 - absf(float(performance.velocity) - float(note.velocity)) / 0.65, 0.0, 1.0)
	var quality = timing * 0.72 + dynamics * 0.28
	# A strike outside the window after character constraints cannot score.
	if absf(delta) > WINDOW:
		note.state = 2
		misses += 1
		combo = 0
		return {"label": "ATRASO", "quality": 0.0, "delta": delta}
	hits += 1
	combo += 1
	best_combo = maxi(best_combo, combo)
	quality_sum += quality
	var multiplier = 1 + mini(int(combo / 10.0), 3)
	points += roundi(100.0 * quality) * multiplier
	var label = "PERFEITO" if quality >= 0.88 else ("ÓTIMO" if quality >= 0.68 else "OK")
	return {"label": label, "quality": quality, "delta": delta}

func accuracy() -> float:
	var total = hits + misses + extras
	return 100.0 * quality_sum / total if total > 0 else 0.0
