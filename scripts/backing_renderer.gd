extends RefCounted
## Offline, sample-timed GM-style backing synthesizer for the MVP.
## The worker returns PCM bytes. Audio resources are created on the main thread.

const RATE = 24000
const PREROLL = 2.0
const MAX_SECONDS = 180.0
const MAP = preload("res://scripts/drum_map.gd")
const TABLE_SIZE = 2048
const HARMONICS = [
	[1.0, 0.48, 0.23, 0.13, 0.08, 0.05],
	[1.0, 0.29, 0.19, 0.10, 0.07],
	[1.0, 0.45, 0.31, 0.21, 0.13, 0.09, 0.07],
	[1.0, 0.13, 0.25, 0.05, 0.10]
]

static func _tables() -> Array:
	var tables = []
	for harmonics in HARMONICS:
		var table = PackedFloat32Array()
		table.resize(TABLE_SIZE)
		for i in range(TABLE_SIZE):
			var v := 0.0
			for h in range(harmonics.size()):
				v += sin(TAU * i * (h + 1) / TABLE_SIZE) * harmonics[h]
			table[i] = v / 1.8
		tables.append(table)
	return tables

static func _family(program: int) -> int:
	if program >= 32 and program <= 39: return 1
	if program >= 40 and program <= 55: return 2
	if program >= 64: return 3
	return 0

static func _drums() -> Array:
	var result = []
	var lengths = [0.48, 0.34, 0.15, 0.43, 0.55, 1.1, 0.75]
	for lane in range(7):
		var samples = PackedFloat32Array()
		samples.resize(int(lengths[lane] * RATE))
		var phase := 0.0
		var seed_value := 973 + lane * 137
		var prev := 0.0
		for i in range(samples.size()):
			var t = float(i) / RATE
			seed_value = (seed_value * 1664525 + 1013904223) & 0xffffffff
			var noise = float(seed_value) / 2147483648.0 - 1.0
			var v := 0.0
			if lane == 0:
				phase += TAU * (48.0 + 125.0 * exp(-t * 37.0)) / RATE
				v = sin(phase) * exp(-t * 10.0)
			elif lane == 1:
				phase += TAU * (175.0 + 60.0 * exp(-t * 38.0)) / RATE
				v = 0.48 * sin(phase) * exp(-t * 21.0) + 0.70 * noise * exp(-t * 13.0)
			elif lane == 3 or lane == 4:
				phase += TAU * ((175.0 if lane == 3 else 105.0) + 65.0 * exp(-t * 24.0)) / RATE
				v = (sin(phase) + 0.24 * sin(phase * 1.53)) * exp(-t * 9.0)
			else:
				var decay = 36.0 if lane == 2 else (3.8 if lane == 5 else 6.5)
				v = (0.44 * (noise - prev) + 0.20 * sin(TAU * 3271.0 * t) + 0.15 * sin(TAU * 5279.0 * t)) * exp(-t * decay)
			prev = noise
			samples[i] = v * minf(1.0, t * 2000.0) * minf(1.0, (lengths[lane] - t) * 100.0)
		result.append(samples)
	return result

static func render(song: Dictionary, guide: bool) -> Dictionary:
	if song.events.size() > 60000:
		return {"error": "Muitos eventos para o sintetizador inicial."}
	var work := 0
	var duration = float(song.durationMillis) / 1000.0
	if duration <= 0 or duration > MAX_SECONDS:
		return {"error": "A reprodução aceita músicas de até 3 minutos."}
	var total = int((PREROLL + duration + 1.6) * RATE)
	var mix = PackedFloat32Array()
	mix.resize(total)
	var tables = _tables()
	var drums = _drums() if guide else []
	# Count-in, four quarter notes at 120 BPM.
	for beat in range(4):
		var start = int(beat * 0.5 * RATE)
		var freq = 1250.0 if beat == 0 else 950.0
		for j in range(int(RATE * 0.075)):
			var t = float(j) / RATE
			mix[start + j] += 0.20 * sin(TAU * freq * t) * exp(-t * 75.0)
	var programs = []
	var volumes = []
	var sustain = []
	for c in range(16):
		programs.append(0)
		volumes.append(1.0)
		sustain.append(false)
	var held = {}
	var deferred = {}
	var voices: Array = []
	for e in song.events:
		var ch = int(e.channel)
		var time = float(e.timeMillis) / 1000.0
		if ch == 9:
			if guide and e.command == 0x90 and e.data2 > 0 and MAP.GM.has(e.data1):
				var samples: PackedFloat32Array = drums[MAP.GM[e.data1]]
				var start = int((PREROLL + time) * RATE)
				var gain = float(e.data2) / 127.0 * 0.37
				work += samples.size()
				if work > 180000000: return {"error": "A trilha excede o limite de síntese inicial."}
				for j in range(mini(samples.size(), total - start)):
					mix[start + j] += samples[j] * gain
			continue
		if e.command == 0xc0:
			programs[ch] = e.data1
		elif e.command == 0xb0 and e.data1 == 7:
			volumes[ch] = float(e.data2) / 127.0
		elif e.command == 0xb0 and e.data1 == 64:
			sustain[ch] = e.data2 >= 64
			if not sustain[ch]:
				for key in deferred.keys():
					if str(key).begins_with(str(ch) + ":"):
						for voice in deferred[key]:
							voice.end = time
						deferred.erase(key)
		elif e.command == 0x90 and e.data2 > 0:
			var key = str(ch) + ":" + str(e.data1)
			var voice = {"start": time, "end": duration, "pitch": int(e.data1), "family": _family(programs[ch]), "gain": float(e.data2) / 127.0 * volumes[ch] * 0.16}
			if not held.has(key): held[key] = []
			held[key].append(voice)
			voices.append(voice)
		elif e.command == 0x80 or (e.command == 0x90 and e.data2 == 0):
			var key = str(ch) + ":" + str(e.data1)
			if held.has(key) and not held[key].is_empty():
				var voice = held[key].pop_front()
				if sustain[ch]:
					if not deferred.has(key): deferred[key] = []
					deferred[key].append(voice)
				else:
					voice.end = time
		if voices.size() > 30000:
			return {"error": "Muitas notas para o sintetizador inicial."}
	for voice in voices:
		var start = maxi(0, int((PREROLL + float(voice.start)) * RATE))
		var family = int(voice.family)
		var held_seconds = clampf(float(voice.end) - float(voice.start), 0.01, 12.0)
		var release = 0.16 if family != 2 else 0.30
		var count = mini(int((held_seconds + release) * RATE), total - start)
		work += count
		if work > 180000000: return {"error": "A trilha excede o limite de síntese inicial."}
		var step = 440.0 * pow(2.0, (float(voice.pitch) - 69.0) / 12.0) * TABLE_SIZE / RATE
		var table: PackedFloat32Array = tables[family]
		var phase := 0.0
		var gain = float(voice.gain)
		for j in range(count):
			var t = float(j) / RATE
			var envelope = minf(1.0, t / 0.008)
			if family == 0 or family == 1:
				envelope *= exp(-t * (2.1 if family == 0 else 2.7))
			if t > held_seconds:
				envelope *= maxf(0.0, 1.0 - (t - held_seconds) / release)
			mix[start + j] += table[int(phase) & (TABLE_SIZE - 1)] * envelope * gain
			phase += step
	var pcm = PackedByteArray()
	pcm.resize(total * 2)
	for i in range(total):
		# Soft limiter keeps chords within 16-bit range.
		var v = clampf(mix[i], -1.5, 1.5)
		v = v / (1.0 + absf(v) * 0.35)
		pcm.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	return {"pcm": pcm, "rate": RATE}
