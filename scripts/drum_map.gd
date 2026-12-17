extends RefCounted

const NAMES = ["Bumbo", "Caixa", "Chimbal", "Tom alto", "Tom grave", "Crash", "Ride"]
const KEYS = [KEY_A, KEY_S, KEY_D, KEY_F, KEY_G, KEY_H, KEY_J]
const KEY_NAMES = ["A", "S", "D", "F", "G", "H", "J"]
const COLORS = [Color("ffb454"), Color("ff668f"), Color("4ee4c4"), Color("67adff"), Color("a38bff"), Color("ff759c"), Color("f2d46f")]
const GM = {35: 0, 36: 0, 38: 1, 37: 1, 40: 1, 42: 2, 44: 2, 46: 2, 50: 3, 48: 3, 47: 3, 41: 4, 43: 4, 45: 4, 49: 5, 52: 5, 55: 5, 57: 5, 51: 6, 53: 6, 59: 6}
const FILES = ["kick", "snare", "hat", "tom_high", "tom_low", "crash", "ride"]

static func chart(events: Array) -> Array:
	var notes: Array = []
	for e in events:
		if e.channel == 9 and e.command == 0x90 and e.data2 > 0 and GM.has(e.data1):
			notes.append({"time": e.timeMillis / 1000.0, "lane": GM[e.data1], "velocity": e.data2 / 127.0, "pitch": e.data1, "state": 0})
	return notes

static func lower_bound(notes: Array, t: float) -> int:
	var lo := 0
	var hi := notes.size()
	while lo < hi:
		var mid = (lo + hi) >> 1
		if float(notes[mid].time) < t: lo = mid + 1
		else: hi = mid
	return lo
