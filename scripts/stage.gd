extends Node3D
## Procedural stage and articulated seated drummer. Coordinates are in metres.

var mobile_quality := false
var camera: Camera3D
var materials = {}
var targets: Array = []
var arms: Array = []
var flashes: Array = []
var hands_state = [
	{"lane": 1, "age": 1.0},
	{"lane": 2, "age": 1.0}
]
var clock := 0.0
var orbit := 0.42
var auto_orbit := true
var menu_mode := true
var accent := Color("4ee4c4")
var torso: Node3D
var head: Node3D
var kick_foot: Node3D
var player_trim: StandardMaterial3D
var player_shirt: StandardMaterial3D
var player_skin: StandardMaterial3D
var cymbal_groups = {}
var preparation = [{}, {}]

func mat(color: Color, emission := 0.0, metallic := 0.0) -> StandardMaterial3D:
	var key = str(color) + str(emission) + str(metallic)
	if materials.has(key): return materials[key]
	var m = StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = 0.38 if metallic > 0 else 0.72
	if emission > 0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	materials[key] = m
	return m

func shape(parent: Node3D, mesh: Mesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var n = MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = material
	parent.add_child(n)
	n.position = pos
	return n

func box(parent: Node3D, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh = BoxMesh.new()
	mesh.size = size
	return shape(parent, mesh, pos, material)

func cylinder(parent: Node3D, pos: Vector3, top: float, bottom: float, height: float, material: Material, sides := 32) -> MeshInstance3D:
	var mesh = CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = mini(sides, 20) if mobile_quality else sides
	mesh.rings = 1
	return shape(parent, mesh, pos, material)

func sphere(parent: Node3D, pos: Vector3, scale_value: Vector3, material: Material) -> MeshInstance3D:
	var mesh = SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var n = shape(parent, mesh, pos, material)
	n.scale = scale_value
	return n

func ring(parent: Node3D, pos: Vector3, radius: float, thickness: float, material: Material) -> MeshInstance3D:
	var mesh = TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	mesh.rings = 24 if mobile_quality else 48
	mesh.ring_segments = 8
	return shape(parent, mesh, pos, material)

func rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var n = cylinder(parent, Vector3.ZERO, radius, radius, 1.0, material, 12)
	set_rod(n, a, b)
	return n

func set_rod(n: Node3D, a: Vector3, b: Vector3):
	var d = b - a
	var length = d.length()
	if length < 0.0001: return
	n.position = (a + b) * 0.5
	n.quaternion = Quaternion(Vector3.UP, d / length)
	n.scale.y = length

func stand_at(p: Vector3):
	var chrome = mat(Color("8897aa"), 0.0, 0.72)
	rod(self, Vector3(p.x, 0.12, p.z), p, 0.019, chrome)
	for i in range(3):
		var a = TAU * i / 3.0
		rod(self, Vector3(p.x, 0.30, p.z), Vector3(p.x + cos(a) * 0.23, 0.08, p.z + sin(a) * 0.23), 0.016, chrome)

func drum(pos: Vector3, radius: float, depth: float, tilt: float, shell_color: Color):
	var group = Node3D.new()
	add_child(group)
	group.position = pos
	group.rotation.x = tilt
	var shell = mat(shell_color, 0.0, 0.5)
	var chrome = mat(Color("9caec1"), 0.0, 0.8)
	cylinder(group, Vector3.ZERO, radius, radius, depth, shell)
	cylinder(group, Vector3(0, depth * 0.5 + 0.008, 0), radius * 0.96, radius * 0.96, 0.016, mat(Color("bfcbd1")))
	ring(group, Vector3(0, depth * 0.5, 0), radius, 0.024, chrome)
	ring(group, Vector3(0, -depth * 0.5, 0), radius, 0.022, chrome)
	for i in range(6):
		var a = TAU * i / 6.0
		var p = Vector3(cos(a) * (radius + 0.014), 0, sin(a) * (radius + 0.014))
		rod(group, p + Vector3.UP * depth * 0.42, p - Vector3.UP * depth * 0.42, 0.014, chrome)

func cymbal(pos: Vector3, radius: float, tilt: float) -> Node3D:
	stand_at(pos - Vector3.UP * 0.05)
	var group = Node3D.new()
	add_child(group)
	group.position = pos
	group.rotation.z = tilt
	var gold = mat(Color("c99b49"), 0.0, 0.74)
	cylinder(group, Vector3.ZERO, radius * 0.18, radius, 0.045, gold)
	cylinder(group, Vector3(0, 0.043, 0), radius * 0.07, radius * 0.22, 0.07, gold)
	ring(group, Vector3(0, -0.018, 0), radius, 0.012, gold)
	return group

func build_stage():
	var dark = mat(Color("15182d"), 0.0, 0.3)
	var deck = mat(Color("252741"), 0.0, 0.22)
	var violet = mat(Color("875cff"), 1.7)
	var teal = mat(Color("31dfc2"), 1.5)
	cylinder(self, Vector3(0, -0.24, 0), 3.45, 3.58, 0.46, dark, 80)
	cylinder(self, Vector3(0, -0.015, 0), 3.36, 3.36, 0.035, deck, 80)
	ring(self, Vector3(0, -0.09, 0), 3.48, 0.035, violet)
	ring(self, Vector3(0, 0.008, 0), 2.85, 0.012, teal)
	for i in range(48):
		var a = TAU * i / 48.0
		var n = box(self, Vector3(sin(a) * 3.17, 0.012, cos(a) * 3.17), Vector3(0.025, 0.012, 0.15 if i % 4 == 0 else 0.055), teal if i % 4 == 0 else dark)
		n.rotation.y = a
	box(self, Vector3(0, -0.55, 0), Vector3(35, 0.1, 35), mat(Color("0d1020")))
	# Back wall of staggered illuminated panels.
	for i in range(-7, 8):
		var x = i * 0.72
		var height = 3.1 + 0.6 * cos(i * 1.4)
		box(self, Vector3(x, height * 0.5 - 0.25, -3.8), Vector3(0.66, height, 0.20), dark)
		var col = teal if i % 3 == 0 else violet
		box(self, Vector3(x - 0.23, height * 0.5 - 0.25, -3.67), Vector3(0.022, height * 0.76, 0.025), col)
	for side in [-1, 1]:
		for j in range(3):
			var p = Vector3(side * (2.4 + j * 0.16), 0.20, -1.7 + j * 0.54)
			box(self, p, Vector3(0.24, 0.36, 0.32), dark)
			box(self, p + Vector3(0, 0.19, 0.03), Vector3(0.17, 0.025, 0.20), teal if side == 1 else violet)

func build_kit():
	var chrome = mat(Color("8897aa"), 0.0, 0.72)
	var shell = Color("7d3aae")
	# Kick shell faces audience.
	var kick = Node3D.new()
	add_child(kick)
	kick.position = Vector3(0, 0.55, 0.76)
	kick.rotation.x = PI * 0.5
	cylinder(kick, Vector3.ZERO, 0.51, 0.51, 0.48, mat(shell, 0.0, 0.5))
	cylinder(kick, Vector3(0, -0.247, 0), 0.475, 0.475, 0.015, mat(Color("222b43")))
	ring(kick, Vector3(0, -0.25, 0), 0.51, 0.026, chrome)
	ring(kick, Vector3(0, 0.24, 0), 0.51, 0.026, chrome)
	var logo = Label3D.new()
	logo.text = "DM"
	logo.font_size = 80
	logo.pixel_size = 0.005
	logo.modulate = Color("4ee4c4")
	add_child(logo)
	logo.position = Vector3(0, 0.58, 1.025)
	for side in [-1, 1]:
		rod(self, Vector3(side * 0.41, 0.36, 0.82), Vector3(side * 0.65, 0.05, 1.12), 0.023, chrome)
	var snare = Vector3(-0.83, 0.86, 0.04)
	var high = Vector3(-0.34, 1.19, 0.47)
	var low = Vector3(0.85, 0.94, 0.13)
	drum(snare, 0.32, 0.19, 0.10, shell)
	stand_at(snare - Vector3.UP * 0.10)
	drum(high, 0.28, 0.24, 0.19, shell)
	rod(self, Vector3(0, 0.64, 0.65), high - Vector3.UP * 0.13, 0.025, chrome)
	drum(low, 0.36, 0.37, 0.07, shell)
	stand_at(low - Vector3.UP * 0.19)
	var hat = Vector3(-1.11, 1.21, -0.07)
	var crash = Vector3(-1.13, 1.67, 0.69)
	var ride = Vector3(1.23, 1.52, 0.50)
	cymbal_groups[2] = {"node": cymbal(hat, 0.31, 0.02), "tilt": 0.02}
	cymbal_groups[5] = {"node": cymbal(crash, 0.43, -0.12), "tilt": -0.12}
	cymbal_groups[6] = {"node": cymbal(ride, 0.42, 0.14), "tilt": 0.14}
	targets = [Vector3(0, 0.51, 0.48), snare + Vector3.UP * 0.11, hat + Vector3.UP * 0.06, high + Vector3.UP * 0.14, low + Vector3.UP * 0.20, crash + Vector3.UP * 0.06, ride + Vector3.UP * 0.06]
	for i in range(7):
		var flash = sphere(self, targets[i], Vector3(0.025, 0.025, 0.025), mat(Color("4ee4c4"), 2.2))
		flash.visible = false
		flashes.append({"node": flash, "age": 1.0})

func build_player():
	var skin = mat(Color("bc7959"))
	var shirt = mat(Color("394268"), 0.0, 0.12)
	player_shirt = shirt
	player_skin = skin
	var trim = mat(Color("4ee4c4"), 0.7)
	player_trim = trim
	var pants = mat(Color("20283e"))
	var hair = mat(Color("292238"))
	cylinder(self, Vector3(0, 0.59, -0.76), 0.25, 0.25, 0.10, pants)
	stand_at(Vector3(0, 0.54, -0.76))
	torso = Node3D.new()
	add_child(torso)
	torso.position = Vector3(0, 0.78, -0.73)
	var body = cylinder(torso, Vector3(0, 0.34, 0), 0.34, 0.25, 0.66, shirt, 12)
	body.scale.z = 0.64
	ring(torso, Vector3(0, 0.56, 0), 0.28, 0.012, trim).scale.z = 0.67
	var badge = box(torso, Vector3(0, 0.43, 0.205), Vector3(0.14, 0.14, 0.018), trim)
	badge.rotation.z = PI / 4.0
	for side in [-1, 1]:
		box(torso, Vector3(side * 0.19, 0.36, 0.15), Vector3(0.025, 0.30, 0.023), trim)
	cylinder(torso, Vector3(0, 0.71, 0), 0.10, 0.11, 0.16, skin, 16)
	head = Node3D.new()
	torso.add_child(head)
	head.position = Vector3(0, 0.91, 0.015)
	sphere(head, Vector3.ZERO, Vector3(0.22, 0.27, 0.22), skin)
	sphere(head, Vector3(0, 0.15, -0.035), Vector3(0.235, 0.16, 0.23), hair)
	box(head, Vector3(0, 0.015, 0.197), Vector3(0.37, 0.067, 0.064), mat(Color("273858"), 0.0, 0.6))
	box(head, Vector3(0, 0.025, 0.234), Vector3(0.30, 0.014, 0.015), trim)
	for side in [-1, 1]:
		var hip = Vector3(side * 0.15, 0.78, -0.70)
		var knee = Vector3(side * 0.32, 0.46, -0.29)
		var ankle = Vector3(side * 0.36, 0.12, 0.08)
		rod(self, hip, knee, 0.12, pants)
		rod(self, knee, ankle, 0.085, pants)
		var shoe = box(self, ankle + Vector3(0, -0.035, 0.07), Vector3(0.17, 0.11, 0.34), hair)
		if side == 1: kick_foot = shoe
	for side in [-1, 1]:
		var shoulder = sphere(self, Vector3.ZERO, Vector3(0.12, 0.12, 0.12), shirt)
		var upper = cylinder(self, Vector3.ZERO, 0.092, 0.092, 1, shirt, 12)
		var fore = cylinder(self, Vector3.ZERO, 0.065, 0.065, 1, skin, 12)
		var hand = sphere(self, Vector3.ZERO, Vector3(0.075, 0.075, 0.075), skin)
		var stick = cylinder(self, Vector3.ZERO, 0.013, 0.018, 1, mat(Color("d4ad73")), 10)
		arms.append({"side": side, "shoulder": shoulder, "upper": upper, "fore": fore, "hand": hand, "stick": stick})

func add_light(pos: Vector3, color: Color, energy: float, target: Vector3):
	var light = SpotLight3D.new()
	add_child(light)
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.spot_range = 14
	light.spot_angle = 52
	light.look_at(target)
	light.shadow_enabled = not mobile_quality and color == Color("e2eeff")

func _ready():
	var env = WorldEnvironment.new()
	var e = Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("101328")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("a6b6e3")
	e.ambient_light_energy = 0.65
	env.environment = e
	add_child(env)
	build_stage()
	build_kit()
	build_player()
	add_light(Vector3(1, 5, 3), Color("e2eeff"), 5.0, Vector3(0, 0.8, 0))
	add_light(Vector3(-3, 4, -1), Color("b378ff"), 5.0, Vector3(0, 1, 0))
	add_light(Vector3(3, 3, -2), Color("42e3ce"), 4.0, Vector3(0, 1, 0))
	camera = Camera3D.new()
	add_child(camera)
	camera.fov = 47
	camera.current = true
	update_camera()

func trigger(lane: int, limb: int):
	if lane < 0 or lane >= targets.size(): return
	flashes[lane].age = 0.0
	if lane != 0:
		var hand_index = clampi(limb, 0, 1)
		hands_state[hand_index] = {"lane": lane, "age": 0.0}

func clear_preparation():
	preparation = [{}, {}]

func prepare(lane: int, limb: int, remaining: float):
	if lane == 0 or limb < 0 or limb > 1 or remaining < 0 or remaining > 0.17: return
	if preparation[limb].is_empty():
		preparation[limb] = {"lane": lane, "remaining": remaining}

func set_accent(c: Color):
	accent = c
	if player_trim != null:
		player_trim.albedo_color = c
		player_trim.emission = c
	if player_shirt != null:
		player_shirt.albedo_color = c.darkened(0.64)
	if player_skin != null:
		if c.is_equal_approx(Color("ffb454")): player_skin.albedo_color = Color("8f573c")
		elif c.is_equal_approx(Color("a38bff")): player_skin.albedo_color = Color("d39472")
		else: player_skin.albedo_color = Color("bc7959")

func update_camera():
	if camera == null: return
	var radius = 4.6
	camera.position = Vector3(sin(orbit) * radius, 3.25 + 0.35 * cos(orbit * 1.5), cos(orbit) * radius)
	camera.look_at(Vector3(0, 0.95, 0))
	camera.h_offset = -0.96 if menu_mode else 0.0

func _process(dt: float):
	clock += dt
	if auto_orbit: orbit = 0.40 + sin(clock * 0.36) * 0.66
	update_camera()
	if torso == null: return
	torso.rotation.y = sin(clock * 2.5) * 0.055
	head.rotation.y = sin(clock * 1.8) * 0.08
	for i in range(flashes.size()):
		flashes[i].age += dt
		var n = flashes[i].node
		n.visible = flashes[i].age < 0.14
		if n.visible:
			var s = 0.035 * (1.0 - flashes[i].age / 0.14)
			n.scale = Vector3.ONE * s
	for lane in cymbal_groups:
		var group = cymbal_groups[lane]
		var age = float(flashes[lane].age)
		group.node.rotation.z = float(group.tilt) + sin(age * 43.0) * exp(-age * 9.0) * 0.15
	if kick_foot != null:
		kick_foot.rotation.x = -0.2 * maxf(0.0, 1.0 - flashes[0].age / 0.12)
	for i in range(2):
		var arm = arms[i]
		var state = hands_state[i]
		state.age += dt
		var side = float(arm.side)
		var shoulder_pos = Vector3(side * 0.28, 1.37, -0.71)
		var rest = Vector3(side * 0.34, 1.30 + sin(clock * 3 + i * PI) * 0.025, -0.16)
		var target = targets[int(state.lane)] + Vector3(0, 0.035, 0)
		var blend = maxf(0.0, 1.0 - float(state.age) / 0.22)
		blend = blend * blend * (3.0 - 2.0 * blend)
		var strike_grip = target + Vector3(side * 0.07, 0.20, -0.33)
		var base_grip = rest
		var base_tip = rest + Vector3(-side * 0.10, -0.08, 0.38)
		if not preparation[i].is_empty():
			var prep = preparation[i]
			var prep_strength = sin(PI * clampf(1.0 - float(prep.remaining) / 0.17, 0.0, 1.0) * 0.5)
			var raised_tip = targets[int(prep.lane)] + Vector3(0, 0.29, -0.12)
			var raised_grip = raised_tip + Vector3(side * 0.07, 0.20, -0.33)
			base_grip = rest.lerp(raised_grip, prep_strength)
			base_tip = base_tip.lerp(raised_tip, prep_strength)
		var grip = base_grip.lerp(strike_grip, blend)
		var reach = grip - shoulder_pos
		if reach.length() > 0.77:
			grip = shoulder_pos + reach.normalized() * 0.77
		# Two-bone analytic IK, with an outward elbow pole.
		var direction = (grip - shoulder_pos).normalized()
		var distance = clampf(shoulder_pos.distance_to(grip), 0.08, 0.77)
		var upper_length = 0.38
		var lower_length = 0.40
		var along = (upper_length * upper_length - lower_length * lower_length + distance * distance) / (2.0 * distance)
		var height = sqrt(maxf(0.0, upper_length * upper_length - along * along))
		var pole = Vector3(side, -0.55, -0.1)
		pole = (pole - direction * pole.dot(direction)).normalized()
		var elbow = shoulder_pos + direction * along + pole * height
		arm.shoulder.position = shoulder_pos
		set_rod(arm.upper, shoulder_pos, elbow)
		set_rod(arm.fore, elbow, grip)
		arm.hand.position = grip
		var tip = base_tip.lerp(target, blend)
		if grip.distance_to(tip) > 0.49:
			tip = grip + (tip - grip).normalized() * 0.49
		var stick_direction = (tip - grip).normalized()
		set_rod(arm.stick, grip - stick_direction * 0.06, tip)
