extends RefCounted
## Godot port of the cursor / event / tempo-map structure in
## sf2Player's prototipo-nativo/src/standard-midi-file.cjs (bari-metal).

class Cursor:
	var bytes: PackedByteArray
	var pos := 0
	var end := 0
	var error := ""
	func _init(data: PackedByteArray):
		bytes = data
		end = data.size()
	func need(n: int) -> bool:
		if n < 0 or pos + n > end:
			error = "Arquivo MIDI truncado."
			return false
		return true
	func u8() -> int:
		if not need(1): return 0
		var v = int(bytes[pos])
		pos += 1
		return v
	func u16() -> int:
		return (u8() << 8) | u8()
	func u32() -> int:
		return (u8() << 24) | (u8() << 16) | (u8() << 8) | u8()
	func tag() -> String:
		if not need(4): return ""
		var value = bytes.slice(pos, pos + 4).get_string_from_ascii()
		pos += 4
		return value
	func vlq() -> int:
		var v := 0
		for i in range(4):
			var b = u8()
			v = (v << 7) | (b & 127)
			if (b & 128) == 0: return v
		error = "Valor variável MIDI inválido."
		return 0

static func _before(a: Dictionary, b: Dictionary) -> bool:
	return a.tick < b.tick or (a.tick == b.tick and a.order < b.order)

static func parse(data: PackedByteArray) -> Dictionary:
	var c = Cursor.new(data)
	if c.tag() != "MThd": return {"error": "Cabeçalho MIDI inválido."}
	var header_size = c.u32()
	if header_size < 6 or not c.need(header_size): return {"error": "Cabeçalho MIDI inválido."}
	var header_end = c.pos + header_size
	var format = c.u16()
	var tracks = c.u16()
	var division = c.u16()
	c.pos = header_end
	if format > 1 or tracks < 1 or tracks > 256:
		return {"error": "Use MIDI Standard formato 0 ou 1."}
	if division == 0 or (division & 0x8000) != 0:
		return {"error": "Divisão SMPTE ou resolução zero não suportada."}
	var events: Array = []
	var tempos: Array = [{"tick": 0, "micros": 500000, "order": -1}]
	var signatures: Array = [{"tick": 0, "numerator": 4, "denominator": 4, "order": -1}]
	var order := 0
	var max_tick := 0
	for track in range(tracks):
		c.end = data.size()
		if c.tag() != "MTrk": return {"error": "Faixa MIDI inválida."}
		var length = c.u32()
		if not c.need(length): return {"error": c.error}
		var track_end = c.pos + length
		c.end = track_end
		var tick := 0
		var running := 0
		while c.pos < track_end and c.error == "":
			tick += c.vlq()
			var first = c.u8()
			var status = first if (first & 128) != 0 else running
			if status == 0: return {"error": "Status MIDI ausente."}
			if status == 0xff:
				var meta = c.u8()
				var size = c.vlq()
				if not c.need(size): return {"error": c.error}
				if meta == 0x51 and size == 3:
					var micros = (c.u8() << 16) | (c.u8() << 8) | c.u8()
					if micros <= 0: return {"error": "Andamento MIDI inválido."}
					tempos.append({"tick": tick, "micros": micros, "order": order})
				elif meta == 0x58 and size >= 2:
					var numerator = c.u8()
					var exponent = c.u8()
					if exponent > 7: return {"error": "Fórmula de compasso inválida."}
					signatures.append({"tick": tick, "numerator": numerator, "denominator": 1 << exponent, "order": order})
					c.pos += size - 2
				else:
					c.pos += size
				running = 0
			elif status == 0xf0 or status == 0xf7:
				var size = c.vlq()
				if not c.need(size): return {"error": c.error}
				c.pos += size
				running = 0
			else:
				var command = status & 0xf0
				if command < 0x80 or command > 0xe0: return {"error": "Status MIDI inválido."}
				running = status
				var data1 = c.u8() if (first & 128) != 0 else first
				var data2 = 0 if command == 0xc0 or command == 0xd0 else c.u8()
				if data1 > 127 or data2 > 127: return {"error": "Dados MIDI inválidos."}
				events.append({"tick": tick, "order": order, "command": command, "channel": status & 15, "data1": data1, "data2": data2})
			order += 1
			if order > 200000: return {"error": "Arquivo MIDI excede o limite de eventos."}
		if c.error != "": return {"error": c.error}
		c.pos = track_end
		max_tick = maxi(max_tick, tick)
	events.sort_custom(_before)
	tempos.sort_custom(_before)
	signatures.sort_custom(_before)
	var segments: Array = []
	var last_tick := 0
	var elapsed := 0.0
	var micros := 500000
	for tempo in tempos:
		elapsed += (tempo.tick - last_tick) * float(micros) / division
		last_tick = tempo.tick
		micros = tempo.micros
		segments.append({"tick": last_tick, "millis": elapsed / 1000.0, "micros": micros})
	for event in events:
		event.timeMillis = tick_to_millis(event.tick, division, segments)
	var duration = tick_to_millis(max_tick, division, segments)
	if duration > 600000: return {"error": "MIDI acima de 10 minutos."}
	return {"events": events, "durationMillis": duration, "division": division, "signatures": signatures, "tempos": segments}

static func _segment_by_tick(tick: int, segments: Array) -> Dictionary:
	var lo := 0
	var hi := segments.size()
	while lo + 1 < hi:
		var mid = (lo + hi) >> 1
		if int(segments[mid].tick) <= tick: lo = mid
		else: hi = mid
	return segments[lo]

static func tick_to_millis(tick: int, division: int, segments: Array) -> float:
	var s = _segment_by_tick(tick, segments)
	return float(s.millis) + (tick - s.tick) * float(s.micros) / division / 1000.0

static func millis_to_tick(millis: float, division: int, segments: Array) -> int:
	var t = maxf(0.0, millis)
	var lo := 0
	var hi := segments.size()
	while lo + 1 < hi:
		var mid = (lo + hi) >> 1
		if float(segments[mid].millis) <= t: lo = mid
		else: hi = mid
	var s = segments[lo]
	return int(s.tick + floor((t - s.millis) * 1000.0 * division / s.micros + 0.000001))
