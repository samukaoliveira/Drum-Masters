extends RefCounted
## Eight audible clicks for estimating input offset on the current PC.

const RATE = 24000
const FIRST = 1.0
const PERIOD = 0.6
const BEATS = 8
const END = FIRST + (BEATS - 1) * PERIOD + 0.45

static func make_track() -> AudioStreamWAV:
	var pcm = PackedByteArray()
	pcm.resize(int(END * RATE) * 2)
	for beat in range(BEATS):
		var start = int((FIRST + beat * PERIOD) * RATE)
		var frequency = 1250.0 if beat == 0 else 950.0
		for j in range(int(0.09 * RATE)):
			var t = float(j) / RATE
			var value = sin(TAU * frequency * t) * exp(-t * 65.0) * minf(1.0, t * 2000.0) * 0.38
			pcm.encode_s16((start + j) * 2, int(value * 32767.0))
	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	return stream

static func nearest_beat(t: float, used: Dictionary) -> int:
	var beat = roundi((t - FIRST) / PERIOD)
	if beat < 0 or beat >= BEATS or used.has(beat): return -1
	if absf(t - (FIRST + beat * PERIOD)) > 0.27: return -1
	return beat

static func estimate(offsets: Array) -> Dictionary:
	if offsets.size() < 4:
		return {"error": "Foram registradas poucas batidas. Tente novamente."}
	var sorted = offsets.duplicate()
	sorted.sort()
	var m = sorted.size() / 2
	var median = float(sorted[m]) if sorted.size() % 2 else (float(sorted[m - 1]) + float(sorted[m])) * 0.5
	return {"offset_ms": clampf(roundf(-median * 1000.0 / 5.0) * 5.0, -150.0, 150.0)}
