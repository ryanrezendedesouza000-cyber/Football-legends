extends Node3D
# Football Legends - versao 0.1 (6x6, partida 3D, estadio dia/noite)

const HL := 35.0          # meio comprimento do campo
const HW := 22.0          # meia largura do campo
const GOAL_W := 7.32
const GOAL_H := 2.44
const BALL_R := 0.32
const WALK := 6.5
const RUN := 9.0
const GRAV := 20.0
const MATCH_SECONDS := 180.0
const PPM := 16
const LINE_COLOR := Color(0.95, 0.95, 0.95)
const AD_COLORS := [Color(0.9, 0.7, 0.1), Color(0.1, 0.5, 0.9), Color(0.9, 0.2, 0.2), Color(0.95, 0.95, 0.95), Color(0.1, 0.8, 0.4)]
const SKIN := [Color(0.85, 0.65, 0.5), Color(0.6, 0.4, 0.3), Color(0.4, 0.27, 0.2)]


class Player extends Node3D:
	var team := 0
	var role := "FW"
	var home := Vector3.ZERO
	var facing := Vector3.RIGHT
	var vel := Vector3.ZERO
	var protect := 0.0
	var hold := 0.0
	var phase := 0.0
	var body: MeshInstance3D
	var marker: MeshInstance3D


var hud
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var spots: Array[SpotLight3D] = []
var ball: MeshInstance3D
var ball_vel := Vector3.ZERO
var players: Array[Player] = []
var carrier: Player = null
var controlled: Player = null
var chasers := [null, null]
var last_touch := 0
var kick_cd := 0.0
var score := [0, 0]
var time_left := MATCH_SECONDS
var state := "menu"   # menu, play, goal, end
var state_t := 0.0
var conceding := 0
var message := ""
var msg_t := 0.0
var menu_t := 0.0
var sel_t := 0.0
var night := true
var quality := 2


func _ready() -> void:
	randomize()
	Engine.max_fps = 60
	_build_environment()
	_build_pitch()
	_build_goals()
	_build_stadium()
	_build_players()
	_build_ball()
	cam = Camera3D.new()
	cam.fov = 42.0
	cam.far = 500.0
	add_child(cam)
	cam.position = Vector3(0, 19, 25)
	hud = preload("res://hud.gd").new()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.pressed.connect(_on_hud_pressed)
	_apply_quality()
	_set_night(true)
	_kickoff(0)


# ---------------------------------------------------------------- construcao

func _mat(c: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _glow_mat(c: Color, energy := 0.7) -> StandardMaterial3D:
	var m := _mat(c, 0.6)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)

	var tower_mat := _mat(Color(0.2, 0.2, 0.22), 0.6)
	var lamp_mat := _glow_mat(Color(1, 0.97, 0.9), 3.0)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var pos := Vector3(sx * (HL + 9.0), 0, sz * (HW + 9.0))
			_box(Vector3(1.0, 24.0, 1.0), Vector3(pos.x, 12.0, pos.z), tower_mat)
			_box(Vector3(5.0, 2.0, 0.4), Vector3(pos.x, 24.5, pos.z), lamp_mat, false)
			var sp := SpotLight3D.new()
			sp.position = Vector3(pos.x, 24.0, pos.z)
			sp.spot_range = 130.0
			sp.spot_angle = 38.0
			sp.light_energy = 2.5
			sp.light_color = Color(1.0, 0.97, 0.9)
			sp.shadow_enabled = (sx == sz)
			add_child(sp)
			sp.look_at(Vector3(-sx * 8.0, 0, -sz * 4.0), Vector3.UP)
			spots.append(sp)


func _rect_outline(img: Image, x0: float, z0: float, x1: float, z1: float) -> void:
	var t := 2
	var a := Vector2i(int((x0 + 38.0) * PPM), int((z0 + 25.0) * PPM))
	var b := Vector2i(int((x1 + 38.0) * PPM), int((z1 + 25.0) * PPM))
	var lo := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var hi := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	img.fill_rect(Rect2i(lo.x, lo.y, hi.x - lo.x, t), LINE_COLOR)
	img.fill_rect(Rect2i(lo.x, hi.y - t, hi.x - lo.x, t), LINE_COLOR)
	img.fill_rect(Rect2i(lo.x, lo.y, t, hi.y - lo.y), LINE_COLOR)
	img.fill_rect(Rect2i(hi.x - t, lo.y, t, hi.y - lo.y), LINE_COLOR)


func _arc(img: Image, cx: float, cz: float, r: float, a0: float, a1: float) -> void:
	var steps := int(r * PPM * 6.0)
	for i in steps:
		var a := a0 + (a1 - a0) * float(i) / float(steps)
		var x := int((cx + cos(a) * r + 38.0) * PPM)
		var y := int((cz + sin(a) * r + 25.0) * PPM)
		img.fill_rect(Rect2i(x - 1, y - 1, 2, 2), LINE_COLOR)


func _dot(img: Image, x: float, z: float) -> void:
	img.fill_rect(Rect2i(int((x + 38.0) * PPM) - 3, int((z + 25.0) * PPM) - 3, 6, 6), LINE_COLOR)


func _build_pitch() -> void:
	var tw := 76 * PPM
	var th := 50 * PPM
	var img := Image.create(tw, th, false, Image.FORMAT_RGB8)
	var c1 := Color(0.09, 0.33, 0.09)
	var c2 := Color(0.12, 0.40, 0.11)
	for sx in range(0, 76, 5):
		img.fill_rect(Rect2i(sx * PPM, 0, 5 * PPM, th), c1 if (sx / 5) % 2 == 0 else c2)
	_rect_outline(img, -HL, -HW, HL, HW)
	img.fill_rect(Rect2i(int(38.0 * PPM) - 1, int((25.0 - HW) * PPM), 2, int(2.0 * HW * PPM)), LINE_COLOR)
	_rect_outline(img, -HL, -13.0, -HL + 11.0, 13.0)
	_rect_outline(img, HL - 11.0, -13.0, HL, 13.0)
	_rect_outline(img, -HL, -6.0, -HL + 4.0, 6.0)
	_rect_outline(img, HL - 4.0, -6.0, HL, 6.0)
	_arc(img, 0.0, 0.0, 6.0, 0.0, TAU)
	var ang := acos(4.0 / 6.0)
	_arc(img, -HL + 7.0, 0.0, 6.0, -ang, ang)
	_arc(img, HL - 7.0, 0.0, 6.0, PI - ang, PI + ang)
	_dot(img, 0.0, 0.0)
	_dot(img, -HL + 7.0, 0.0)
	_dot(img, HL - 7.0, 0.0)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var m := _mat(Color.WHITE, 0.95)
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(76, 50)
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_goals() -> void:
	var post_mat := _glow_mat(Color(0.95, 0.95, 0.95), 0.25)
	var net_mat := _mat(Color(1, 1, 1, 0.18), 1.0)
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for side in [-1, 1]:
		var x: float = side * HL
		_box(Vector3(0.14, GOAL_H, 0.14), Vector3(x, GOAL_H * 0.5, -GOAL_W * 0.5), post_mat)
		_box(Vector3(0.14, GOAL_H, 0.14), Vector3(x, GOAL_H * 0.5, GOAL_W * 0.5), post_mat)
		_box(Vector3(0.14, 0.14, GOAL_W + 0.14), Vector3(x, GOAL_H, 0), post_mat)
		_box(Vector3(0.05, GOAL_H, GOAL_W), Vector3(x + side * 2.0, GOAL_H * 0.5, 0), net_mat, false)
		_box(Vector3(2.0, 0.05, GOAL_W), Vector3(x + side * 1.0, GOAL_H, 0), net_mat, false)
		_box(Vector3(2.0, GOAL_H, 0.05), Vector3(x + side * 1.0, GOAL_H * 0.5, -GOAL_W * 0.5), net_mat, false)
		_box(Vector3(2.0, GOAL_H, 0.05), Vector3(x + side * 1.0, GOAL_H * 0.5, GOAL_W * 0.5), net_mat, false)


func _build_stadium() -> void:
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(400, 400)
	ground.mesh = gm
	ground.material_override = _mat(Color(0.07, 0.07, 0.08), 0.9)
	ground.position.y = -0.03
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)

	var step_mat := _mat(Color(0.32, 0.32, 0.34), 0.9)
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var sides := [
		{"out": Vector3(0, 0, 1), "base": HW + 4.0, "length": 92.0},
		{"out": Vector3(0, 0, -1), "base": HW + 4.0, "length": 92.0},
		{"out": Vector3(1, 0, 0), "base": HL + 6.0, "length": 64.0},
		{"out": Vector3(-1, 0, 0), "base": HL + 6.0, "length": 64.0},
	]
	for sd in sides:
		var out: Vector3 = sd.out
		var along := Vector3(out.z, 0, out.x).abs()
		var length: float = sd.length
		for i in 16:
			var dist: float = sd.base + i * 1.0
			var y := 0.45 + i * 0.9
			var c := out * dist + Vector3(0, y, 0)
			var bsize := Vector3(length, 0.9, 1.0) if out.x == 0.0 else Vector3(1.0, 0.9, length)
			_box(bsize, c, step_mat, false)
			var n := int(length)
			for k in n:
				if randf() < 0.1:
					continue
				var t := -length * 0.5 + (k + 0.5) * length / n
				xforms.append(Transform3D(Basis.IDENTITY, c + along * t + Vector3(0, 1.0, 0)))
				var r := randf()
				if r < 0.55:
					colors.append(Color(0.92, 0.92, 0.92))
				elif r < 0.93:
					colors.append(Color(0.08, 0.08, 0.08))
				else:
					colors.append(Color(0.8, 0.65, 0.2))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var cm := CapsuleMesh.new()
	cm.radius = 0.25
	cm.height = 1.1
	cm.radial_segments = 6
	cm.rings = 2
	mm.mesh = cm
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var crowd_mat := _mat(Color.WHITE, 0.9)
	crowd_mat.vertex_color_use_as_albedo = true
	mmi.material_override = crowd_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

	# placas de publicidade
	var seg := 6.0
	for side in [-1, 1]:
		for k in 12:
			var x := -HL + seg * (k + 0.5)
			_box(Vector3(seg - 0.2, 0.9, 0.15), Vector3(x, 0.45, side * (HW + 2.0)), _glow_mat(AD_COLORS[randi() % AD_COLORS.size()]), false)
		for k in 7:
			var z := -HW + seg * (k + 0.5)
			_box(Vector3(0.15, 0.9, seg - 0.2), Vector3(side * (HL + 3.5), 0.45, z), _glow_mat(AD_COLORS[randi() % AD_COLORS.size()]), false)


func _build_players() -> void:
	var forms := [Vector3(-33, 0, 0), Vector3(-22, 0, -9), Vector3(-22, 0, 9), Vector3(-8, 0, -12), Vector3(-8, 0, 12), Vector3(6, 0, 0)]
	var roles := ["GK", "DF", "DF", "MF", "MF", "FW"]
	for team in 2:
		for i in forms.size():
			var p := Player.new()
			p.team = team
			p.role = roles[i]
			var h: Vector3 = forms[i]
			if team == 1:
				h.x = -h.x
			p.home = h
			p.position = h
			p.facing = Vector3.RIGHT if team == 0 else Vector3.LEFT
			_make_body(p)
			add_child(p)
			players.append(p)


func _make_body(p: Player) -> void:
	var shirt: Color
	var shorts: Color
	if p.role == "GK":
		shirt = Color(0.12, 0.12, 0.14) if p.team == 0 else Color(0.95, 0.5, 0.1)
		shorts = Color(0.1, 0.1, 0.1)
	elif p.team == 0:
		shirt = Color(0.93, 0.93, 0.95)
		shorts = Color(0.93, 0.93, 0.95)
	else:
		shirt = Color(0.75, 0.06, 0.08)
		shorts = Color(0.08, 0.08, 0.08)
	var legs := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.2
	cyl.bottom_radius = 0.17
	cyl.height = 0.75
	cyl.radial_segments = 10
	legs.mesh = cyl
	legs.material_override = _mat(shorts)
	legs.position = Vector3(0, 0.38, 0)
	p.add_child(legs)
	var torso := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 0.95
	cap.radial_segments = 12
	cap.rings = 4
	torso.mesh = cap
	torso.material_override = _mat(shirt)
	torso.position = Vector3(0, 1.15, 0)
	p.add_child(torso)
	p.body = torso
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.2
	sph.height = 0.4
	sph.radial_segments = 12
	sph.rings = 6
	head.mesh = sph
	head.material_override = _mat(SKIN[randi() % SKIN.size()])
	head.position = Vector3(0, 1.85, 0)
	p.add_child(head)
	var mk := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.28
	cone.height = 0.5
	cone.radial_segments = 8
	mk.mesh = cone
	mk.material_override = _glow_mat(Color(1.0, 0.85, 0.2), 1.5)
	mk.position = Vector3(0, 2.6, 0)
	mk.rotation_degrees.x = 180.0
	mk.visible = false
	mk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mk)
	p.marker = mk


func _build_ball() -> void:
	ball = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = BALL_R
	sph.height = BALL_R * 2.0
	sph.radial_segments = 16
	sph.rings = 8
	ball.mesh = sph
	ball.material_override = _mat(Color(0.97, 0.97, 0.97), 0.35)
	add_child(ball)


# ---------------------------------------------------------------- ambiente

func _set_night(on: bool) -> void:
	night = on
	if on:
		env.background_color = Color(0.01, 0.015, 0.03)
		env.ambient_light_color = Color(0.25, 0.3, 0.45)
		env.ambient_light_energy = 0.3
		sun.light_energy = 0.1
		sun.light_color = Color(0.6, 0.7, 1.0)
		sun.shadow_enabled = false
	else:
		env.background_color = Color(0.45, 0.65, 0.9)
		env.ambient_light_color = Color(0.8, 0.85, 1.0)
		env.ambient_light_energy = 0.7
		sun.light_energy = 1.3
		sun.light_color = Color(1.0, 0.96, 0.88)
		sun.shadow_enabled = true
	for sp in spots:
		sp.visible = on


func _apply_quality() -> void:
	var presets := [
		{"scale": 0.6, "msaa": Viewport.MSAA_DISABLED, "shadow": 1024, "glow": false},
		{"scale": 0.8, "msaa": Viewport.MSAA_2X, "shadow": 2048, "glow": false},
		{"scale": 1.0, "msaa": Viewport.MSAA_2X, "shadow": 4096, "glow": true},
		{"scale": 1.0, "msaa": Viewport.MSAA_4X, "shadow": 8192, "glow": true},
	]
	var cfg: Dictionary = presets[quality]
	var vp := get_viewport()
	vp.scaling_3d_scale = cfg.scale
	vp.msaa_3d = cfg.msaa
	vp.positional_shadow_atlas_size = cfg.shadow
	RenderingServer.directional_shadow_atlas_set_size(cfg.shadow, true)
	env.glow_enabled = cfg.glow


# ---------------------------------------------------------------- entrada

func _on_hud_pressed(a: String) -> void:
	match a:
		"night":
			_set_night(not night)
		"quality":
			quality = (quality + 1) % 4
			_apply_quality()
		"start":
			if state == "menu" or state == "end":
				_start_match()
		"pass", "shoot", "lob":
			_human_action(a)


func _input(e: InputEvent) -> void:
	if e is InputEventKey:
		var k: InputEventKey = e
		if not k.pressed or k.echo:
			return
		match k.keycode:
			KEY_J: _on_hud_pressed("pass")
			KEY_K: _on_hud_pressed("shoot")
			KEY_L: _on_hud_pressed("lob")
			KEY_N: _on_hud_pressed("night")
			KEY_Q: _switch_player()
			KEY_ENTER, KEY_SPACE: _on_hud_pressed("start")
	elif e is InputEventJoypadButton:
		var j: InputEventJoypadButton = e
		if not j.pressed:
			return
		match j.button_index:
			JOY_BUTTON_X: _on_hud_pressed("pass")                 # quadrado = passe
			JOY_BUTTON_B, JOY_BUTTON_RIGHT_SHOULDER: _on_hud_pressed("shoot")   # bola / R1 = chute
			JOY_BUTTON_Y: _on_hud_pressed("lob")                  # triangulo = lancamento
			JOY_BUTTON_LEFT_SHOULDER: _switch_player()            # L1 = trocar jogador
			JOY_BUTTON_A, JOY_BUTTON_START: _on_hud_pressed("start")


func _get_move() -> Vector2:
	var best: Vector2 = hud.move
	var k := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	if k.length() > best.length():
		best = k.limit_length(1.0)
	var j := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if j.length() > 0.2 and j.length() > best.length():
		best = j.limit_length(1.0)
	return best


func _is_running() -> bool:
	return hud.run or Input.is_key_pressed(KEY_SHIFT) or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.4


func _switch_player() -> void:
	if state != "play":
		return
	var cand := _nearest_player(0, ball.position, true, controlled)
	if cand != null:
		_set_controlled(cand)


func _human_action(a: String) -> void:
	if state != "play" or controlled == null or carrier != controlled:
		return
	var m := _get_move()
	var dir := controlled.facing
	if m.length() > 0.25:
		dir = Vector3(m.x, 0, m.y).normalized()
	match a:
		"pass": _do_pass(controlled, dir, false)
		"lob": _do_pass(controlled, dir, true)
		"shoot": _shoot(controlled, clampf(m.y * 3.2, -3.2, 3.2) if m.length() > 0.25 else randf_range(-2.5, 2.5))


# ---------------------------------------------------------------- fluxo da partida

func _start_match() -> void:
	score = [0, 0]
	time_left = MATCH_SECONDS
	message = ""
	state = "play"
	_kickoff(0)


func _kickoff(team: int) -> void:
	for p in players:
		p.position = p.home
		p.vel = Vector3.ZERO
		p.protect = 0.0
		p.hold = 0.0
		p.facing = Vector3.RIGHT if p.team == 0 else Vector3.LEFT
		p.rotation.y = atan2(p.facing.x, p.facing.z)
	carrier = null
	for p in players:
		if p.team == team and p.role == "FW":
			p.position = Vector3(-1.5 if team == 0 else 1.5, 0, 0)
			p.protect = 1.0
			carrier = p
	ball_vel = Vector3.ZERO
	ball.position = Vector3(0, BALL_R, 0)
	last_touch = team
	if team == 0:
		_set_controlled(carrier)
	else:
		_set_controlled(_nearest_player(0, Vector3.ZERO, true))


func _set_controlled(p: Player) -> void:
	if controlled != null:
		controlled.marker.visible = false
	controlled = p
	if p != null:
		p.marker.visible = true


func _goal(scorer: int) -> void:
	score[scorer] += 1
	state = "goal"
	state_t = 3.2
	conceding = 1 - scorer
	carrier = null
	message = "GOOOL!"


func _resume(p: Player, spot: Vector3, msg: String) -> void:
	ball_vel = Vector3.ZERO
	p.position = spot
	p.vel = Vector3.ZERO
	var f := Vector3(-spot.x, 0, -spot.z)
	p.facing = f.normalized() if f.length() > 0.1 else Vector3.RIGHT
	p.rotation.y = atan2(p.facing.x, p.facing.z)
	carrier = p
	p.protect = 1.2
	p.hold = 0.0
	last_touch = p.team
	message = msg
	msg_t = 1.2
	if p.team == 0 and p.role != "GK":
		_set_controlled(p)


func _check_bounds() -> void:
	var b := ball.position
	if absf(b.x) > HL:
		if absf(b.z) < GOAL_W * 0.5 and b.y < GOAL_H:
			_goal(0 if b.x > 0.0 else 1)
		else:
			_out_end(b)
	elif absf(b.z) > HW:
		var team := 1 - last_touch
		var spot := Vector3(clampf(b.x, -HL + 3.0, HL - 3.0), 0, signf(b.z) * (HW - 0.6))
		_resume(_nearest_player(team, spot, true), spot, "Lateral")


func _out_end(b: Vector3) -> void:
	var dteam := 1 if b.x > 0.0 else 0
	if last_touch != dteam:
		var gk: Player = null
		for q in players:
			if q.team == dteam and q.role == "GK":
				gk = q
		_resume(gk, Vector3(signf(b.x) * (HL - 4.0), 0, 0), "Tiro de meta")
	else:
		var spot := Vector3(signf(b.x) * (HL - 0.7), 0, signf(b.z) * (HW - 0.7))
		_resume(_nearest_player(1 - dteam, spot, true), spot, "Escanteio")


func _nearest_player(team: int, pos: Vector3, skip_gk := true, exclude: Player = null) -> Player:
	var best: Player = null
	var bd := INF
	for q in players:
		if q.team != team or q == exclude or (skip_gk and q.role == "GK"):
			continue
		var d := q.position.distance_squared_to(pos)
		if d < bd:
			bd = d
			best = q
	return best


# ---------------------------------------------------------------- loop

func _process(_delta: float) -> void:
	hud.screen = "play" if (state == "play" or state == "goal") else state
	hud.score = score
	hud.night = night
	hud.quality_name = ["Baixo", "Médio", "Alto", "Ultra"][quality]
	hud.message = message
	hud.clock = "%d'" % int((1.0 - time_left / MATCH_SECONDS) * 90.0)


func _physics_process(delta: float) -> void:
	_update_camera(delta)
	if state == "menu" or state == "end":
		return
	if state == "goal":
		state_t -= delta
		_update_ball(delta)
		if state_t <= 0.0:
			state = "play"
			message = ""
			_kickoff(conceding)
		return

	time_left -= delta
	if time_left <= 0.0:
		state = "end"
		message = "FIM DE JOGO  %d x %d" % [score[0], score[1]]
		return
	msg_t -= delta
	if msg_t <= 0.0:
		message = ""
	sel_t -= delta
	if sel_t <= 0.0:
		sel_t = 0.15
		_auto_select()
	chasers[0] = _nearest_player(0, ball.position, true, controlled)
	chasers[1] = _nearest_player(1, ball.position, true)
	_update_human(delta)
	for p in players:
		p.protect -= delta
		if p != controlled:
			_ai(p, delta)
	_separate()
	_update_ball(delta)
	_check_possession(delta)
	_check_bounds()


func _update_camera(delta: float) -> void:
	if state == "menu":
		menu_t += delta * 0.15
		cam.position = Vector3(sin(menu_t) * 48.0, 17.0, cos(menu_t) * 48.0)
		cam.look_at(Vector3(0, 0, 0), Vector3.UP)
		return
	var focus := Vector3(clampf(ball.position.x * 0.9, -HL + 10.0, HL - 10.0), 0, ball.position.z * 0.35)
	var want := focus + Vector3(0, 19, 25)
	cam.position = cam.position.lerp(want, minf(1.0, 4.0 * delta))
	cam.look_at(focus, Vector3.UP)


func _auto_select() -> void:
	if carrier != null and carrier.team == 0 and carrier.role != "GK":
		_set_controlled(carrier)
		return
	var cand := _nearest_player(0, ball.position, true)
	if cand == null or cand == controlled:
		return
	if controlled == null or cand.position.distance_to(ball.position) < controlled.position.distance_to(ball.position) - 2.0:
		_set_controlled(cand)


func _update_human(delta: float) -> void:
	if controlled == null:
		return
	var m := _get_move()
	var spd := RUN if _is_running() else WALK
	if carrier == controlled:
		spd *= 0.93
	_apply_vel(controlled, Vector3(m.x, 0, m.y) * spd, delta)


func _apply_vel(p: Player, desired: Vector3, delta: float) -> void:
	p.vel = p.vel.move_toward(desired, 38.0 * delta)
	p.position += p.vel * delta
	p.position.x = clampf(p.position.x, -HL - 1.5, HL + 1.5)
	p.position.z = clampf(p.position.z, -HW - 1.5, HW + 1.5)
	var sp := p.vel.length()
	if sp > 0.8:
		var nf := p.facing.lerp(p.vel / sp, minf(1.0, 12.0 * delta))
		if nf.length() > 0.05:
			p.facing = nf.normalized()
	p.rotation.y = lerp_angle(p.rotation.y, atan2(p.facing.x, p.facing.z), minf(1.0, 14.0 * delta))
	p.phase += sp * delta * 1.6
	p.body.position.y = 1.15 + absf(sin(p.phase)) * 0.07 * minf(sp / RUN, 1.0)


func _move_player(p: Player, target: Vector3, speed: float, delta: float) -> void:
	var d := target - p.position
	d.y = 0.0
	var dist := d.length()
	var desired := Vector3.ZERO
	if dist > 0.5:
		desired = d / dist * minf(speed, dist * 3.5)
	_apply_vel(p, desired, delta)


func _separate() -> void:
	for i in players.size():
		for j in range(i + 1, players.size()):
			var a := players[i]
			var b := players[j]
			var d := b.position - a.position
			d.y = 0.0
			var l := d.length()
			if l < 0.9 and l > 0.001:
				var push := d / l * (0.9 - l) * 0.5
				a.position -= push
				b.position += push


# ---------------------------------------------------------------- IA

func _ai(p: Player, delta: float) -> void:
	var gs := 1.0 if p.team == 0 else -1.0
	var bp := ball.position
	var target := p.home
	var speed := WALK
	if carrier == p:
		p.hold += delta
		var to_goal := Vector3(gs * HL, 0, 0) - p.position
		to_goal.y = 0.0
		if p.role == "GK":
			target = p.position
			speed = 0.0
			if p.hold > 1.3:
				_do_pass(p, Vector3(gs, 0, 0), true)
		else:
			target = p.position + to_goal.normalized() * 6.0
			speed = RUN * 0.9
			var opp := _nearest_player(1 - p.team, p.position, false)
			var close := opp != null and opp.position.distance_to(p.position) < 2.6
			if opp != null and opp.position.distance_to(p.position) < 4.0:
				target.z += signf(p.position.z - opp.position.z + 0.01) * 4.0
			if to_goal.length() < 18.0 and randf() < 1.6 * delta:
				_shoot(p, randf_range(-3.0, 3.0))
			elif close and randf() < 2.0 * delta:
				_do_pass(p, to_goal.normalized(), randf() < 0.25)
			elif p.hold > 2.5 and randf() < 0.8 * delta:
				_do_pass(p, to_goal.normalized(), false)
	else:
		var team_has := carrier != null and carrier.team == p.team
		var chaser: Player = chasers[p.team]
		if p.role == "GK":
			var gx := p.home.x
			if absf(bp.x - p.home.x) < 10.0 and not team_has:
				gx -= signf(p.home.x) * 2.5
			target = Vector3(gx, 0, clampf(bp.z * 0.35, -3.5, 3.5))
			speed = WALK + 1.5
		elif p == chaser and not team_has:
			if carrier != null:
				target = carrier.position
			else:
				target = bp + ball_vel * 0.3
			target.y = 0.0
			speed = RUN * 0.95
		else:
			var f := 0.3 if p.role == "DF" else 0.5
			var tx := p.home.x + bp.x * f
			if team_has:
				tx += gs * 12.0
			target = Vector3(clampf(tx, -HL + 3.0, HL - 3.0), 0, clampf(p.home.z + bp.z * 0.25, -HW + 2.0, HW - 2.0))
	_move_player(p, target, speed, delta)


# ---------------------------------------------------------------- bola

func _update_ball(delta: float) -> void:
	if carrier != null:
		ball_vel = carrier.vel
		ball.position = carrier.position + carrier.facing * 0.85 + Vector3(0, BALL_R, 0)
		return
	ball_vel.y -= GRAV * delta
	ball.position += ball_vel * delta
	if ball.position.y <= BALL_R:
		ball.position.y = BALL_R
		if ball_vel.y < -1.5:
			ball_vel.y = -ball_vel.y * 0.55
		else:
			ball_vel.y = 0.0
		var k := exp(-1.2 * delta)
		ball_vel.x *= k
		ball_vel.z *= k
	else:
		var k2 := exp(-0.12 * delta)
		ball_vel.x *= k2
		ball_vel.z *= k2
	if state == "goal":
		ball.position.x = clampf(ball.position.x, -HL - 1.9, HL + 1.9)
		ball.position.z = clampf(ball.position.z, -GOAL_W * 0.5 + 0.3, GOAL_W * 0.5 - 0.3)
	var sp := Vector2(ball_vel.x, ball_vel.z).length()
	if sp > 0.1:
		ball.rotate(Vector3(ball_vel.z, 0, -ball_vel.x).normalized(), sp * delta / BALL_R)


func _check_possession(delta: float) -> void:
	kick_cd -= delta
	if carrier != null:
		if carrier.protect > 0.0:
			return
		for q in players:
			if q.team == carrier.team or q.role == "GK":
				continue
			if q.position.distance_to(carrier.position) < 1.1:
				var chance := 2.4 if q == controlled else 1.5
				if randf() < chance * delta:
					carrier = q
					q.hold = 0.0
					q.protect = 0.5
					last_touch = q.team
					if q.team == 0:
						_set_controlled(q)
					break
		return
	if kick_cd > 0.0:
		return
	var best: Player = null
	var bd := 99.0
	var spd := Vector2(ball_vel.x, ball_vel.z).length()
	for q in players:
		var d := Vector2(q.position.x - ball.position.x, q.position.z - ball.position.z).length()
		var reach := 1.0
		var maxh := 1.1
		if q.role == "GK":
			reach = 1.9
			maxh = 2.5
		if d < reach and ball.position.y < maxh and d < bd:
			best = q
			bd = d
	if best == null:
		return
	if best.role == "GK" and spd > 14.0 and randf() > 0.5:
		ball_vel = Vector3(-ball_vel.x * 0.35, 3.0, ball_vel.z * 0.4 + randf_range(-6.0, 6.0))
		kick_cd = 0.4
		last_touch = best.team
		message = "Defendeu!"
		msg_t = 0.8
		return
	carrier = best
	best.hold = 0.0
	best.protect = 0.3
	last_touch = best.team
	if best.team == 0 and best.role != "GK":
		_set_controlled(best)


func _kick(p: Player, dir: Vector3, speed: float, up: float) -> void:
	var d := dir
	d.y = 0.0
	d = d.normalized()
	carrier = null
	ball_vel = d * speed + Vector3(0, up, 0)
	ball.position = p.position + d * 0.9 + Vector3(0, BALL_R, 0)
	kick_cd = 0.35
	last_touch = p.team


func _best_mate(p: Player, dir: Vector3) -> Player:
	var best: Player = null
	var best_s := -INF
	for q in players:
		if q.team != p.team or q == p or q.role == "GK":
			continue
		var d := q.position - p.position
		d.y = 0.0
		var dist := d.length()
		if dist < 3.0 or dist > 38.0:
			continue
		var al := d.normalized().dot(dir)
		if al < 0.55:
			continue
		var s := al * 10.0 - dist * 0.12
		if s > best_s:
			best_s = s
			best = q
	return best


func _do_pass(p: Player, dir: Vector3, lob: bool) -> void:
	var d := dir
	d.y = 0.0
	if d.length() < 0.01:
		d = p.facing
	d = d.normalized()
	var mate := _best_mate(p, d)
	var dist := 14.0
	if mate != null:
		var a := mate.position + mate.vel * 0.5 - p.position
		a.y = 0.0
		dist = a.length()
		if dist > 0.1:
			d = a / dist
	if lob:
		var vy := clampf(7.0 + dist * 0.15, 7.0, 12.0)
		var t := 2.0 * vy / GRAV
		_kick(p, d, clampf(dist / t, 8.0, 30.0), vy)
	else:
		_kick(p, d, clampf(dist * 1.25 + 2.0, 8.0, 28.0), 0.0)


func _shoot(p: Player, tz: float) -> void:
	var gs := 1.0 if p.team == 0 else -1.0
	var target := Vector3(gs * (HL + 0.5), 0, tz)
	var d := target - p.position
	d.y = 0.0
	var speed := 27.0
	var t := maxf(d.length() / speed, 0.15)
	var h := randf_range(0.4, 1.9)
	var up := clampf((h + 0.5 * GRAV * t * t - BALL_R) / t, 0.0, 13.0)
	_kick(p, d, speed, up)
