extends RefCounted
## Deterministic performance limits. All times are seconds.

const PLAYERS = [
	{"name": "Luna", "title": "Precisão", "precision": 0.94, "speed": 0.71, "dynamics": 0.83, "endurance": 0.78, "color": Color("4ee4c4")},
	{"name": "Atlas", "title": "Potência", "precision": 0.72, "speed": 0.83, "dynamics": 0.98, "endurance": 0.76, "color": Color("ffb454")},
	{"name": "Vega", "title": "Velocidade", "precision": 0.82, "speed": 0.98, "dynamics": 0.73, "endurance": 0.94, "color": Color("a38bff")}
]
var profile: Dictionary
var fatigue := 0.0
var hands := [0.0, 0.0]
var foot := 0.0
var last_time := -2.0
var count := 0

func _init(p: Dictionary = PLAYERS[0]):
	profile = p

func reset():
	fatigue = 0.0
	hands = [-2.0, -2.0]
	foot = -2.0
	last_time = -2.0
	count = 0

func advance(t: float):
	var dt = maxf(0.0, t - last_time)
	fatigue = maxf(0.0, fatigue - dt * (0.11 + 0.13 * profile.endurance))
	last_time = maxf(last_time, t)

func strike(lane: int, velocity: float, t: float) -> Dictionary:
	advance(t)
	var is_foot = lane == 0
	var preferred = 0 if lane in [1, 2, 3, 5] else 1
	var limb = 0 if is_foot else preferred
	if not is_foot and hands[limb] > hands[1 - limb] + 0.045:
		limb = 1 - limb
	var ready = foot if is_foot else hands[limb]
	var speed = float(profile.speed) * (1.0 - fatigue * 0.36)
	var interval = lerpf(0.19, 0.055, speed) * (1.12 if is_foot else 1.0)
	var actual = maxf(t, ready + interval)
	var jitter = sin(float(count) * 2.39996 + lane * 1.73) * (1.0 - float(profile.precision)) * (0.047 + fatigue * 0.055)
	actual += jitter
	var power = clampf(velocity, 0.0, 1.0) * (0.69 + 0.31 * float(profile.dynamics)) * (1.0 - fatigue * 0.13)
	if is_foot: foot = actual
	else: hands[limb] = actual
	fatigue = clampf(fatigue + (0.018 + velocity * 0.023) * (1.2 - float(profile.endurance) * 0.65), 0.0, 1.0)
	count += 1
	return {"time": actual, "velocity": power, "limb": limb, "fatigue": fatigue}
