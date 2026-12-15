class_name Enemy
extends CharacterBody3D
## Base de todas las máquinas y colaboradores: vista (cono + línea de tiro), oído, conciencia que
## sube mientras te ven, y una pequeña máquina de estados (patrulla → investiga → persigue → busca).
##
## Convención: el «frente» del modelo es +Z local; `heading` es el giro en Y.

enum State { PATROL, INVESTIGATE, CHASE, SEARCH, IDLE, FLEE }

@export var unit_name := "Unidad"
@export var kind := "unit"                 # prefijo de las frases (drone, dog, operario, delator)
@export var vision_range := 14.0
@export var fov_deg := 90.0
@export var hearing := 1.0                 # multiplicador del ruido que oye (0 = sordo)
@export var walk_speed := 2.0
@export var chase_speed := 4.5
@export var turn_speed := 5.0
@export var night_vision := 1.0            # multiplicador de alcance de noche (térmico > 1, humano < 1)
@export var day_speed := 1.0               # fracción de la velocidad de patrulla durante el día
@export var capture_dist := 1.3
@export var ranged_range := 0.0            # > 0: captura a distancia (táser) tras `aim_time`
@export var aim_time := 1.4
@export var eye_height := 1.4
@export var aerial := false                # lo aéreo no ve bajo techo ni follaje, pero tampoco lo tapan las casas
@export var cone_tint := Color(0.2, 0.85, 1.0)

var state: int = State.PATROL
var awareness := 0.0
var sees_player := false
var patrol: PackedVector3Array = PackedVector3Array()
var patrol_i := 0
var path: PackedVector3Array = PackedVector3Array()
var path_i := 0
var last_seen := Vector3.ZERO
var lost_timer := 0.0
var wait_timer := 0.0
var repath_timer := 0.0
var aim_clock := 0.0
var flee_timer := 0.0
var heading := 0.0
var bark_cooldown := 0.0
var scan_phase := 0.0
var _move := Vector3.ZERO
var _step_dist := 0.0
var _challenged := false
var _cone: MeshInstance3D
var _cone_mat: StandardMaterial3D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	add_to_group("machines")
	Game.units.append(self)
	Game.alert_raised.connect(_on_alert)
	Game.noise_made.connect(_on_noise)
	heading = randf() * TAU
	scan_phase = randf() * 6.0
	_build_body()
	_build_cone()
	rotation.y = heading


## Las subclases dibujan su modelo aquí.
func _build_body() -> void:
	_add_collider(0.4, 1.6)


func _add_collider(radius: float, height: float) -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	cs.shape = cap
	cs.position.y = height * 0.5
	add_child(cs)


func _build_cone() -> void:
	_cone = MeshInstance3D.new()
	_cone.mesh = Perception.sector_mesh(vision_range, fov_deg)
	_cone_mat = StandardMaterial3D.new()
	_cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cone_mat.vertex_color_use_as_albedo = true
	_cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cone_mat.albedo_color = cone_tint
	_cone.material_override = _cone_mat
	_cone.position.y = 0.07
	_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cone)


func forward() -> Vector3:
	return Vector3(sin(heading), 0.0, cos(heading))


func eff_range() -> float:
	return vision_range * lerpf(1.0, night_vision, Game.night_factor()) * (1.0 + Game.heat / 250.0)


# ───────────────────────── ciclo ─────────────────────────

func _physics_process(delta: float) -> void:
	if Game.ui_open or not Game.running or Game.player == null:
		return
	bark_cooldown = maxf(0.0, bark_cooldown - delta)
	_sense(delta)
	_think(delta)
	_apply_motion(delta)
	_update_cone()


func _can_sense() -> bool:
	return true


func _sense(delta: float) -> void:
	var p: Node3D = Game.player
	sees_player = false
	var tp := p.global_position + Vector3(0, 1.0, 0)
	var eye := global_position + Vector3(0, eye_height, 0)
	var rng := eff_range()
	var d := Vector2(tp.x - eye.x, tp.z - eye.z).length()
	if _can_sense() and d <= rng and not Game.player_hidden:
		if aerial:
			sees_player = not Game.is_covered(p.global_position)
		else:
			sees_player = Perception.in_cone(eye, forward(), tp, fov_deg, rng) \
				and Perception.line_clear(eye, tp, get_world_3d())
	if sees_player:
		var rate := Perception.exposure_rate(d, rng, Game.player_stance, Game.night_factor())
		if Game.flashlight:
			rate *= 1.0 + Game.night_factor()
		awareness = minf(1.0, awareness + rate * delta)
		last_seen = p.global_position
		lost_timer = 0.0
		if awareness > 0.4 and not _challenged:
			_challenged = true
			_say(kind + "_challenge")
		if awareness >= 1.0 and state != State.CHASE and state != State.FLEE:
			_on_full_awareness()
	else:
		var floor_aw := 0.6 if state == State.CHASE else 0.0
		awareness = maxf(floor_aw, awareness - delta * 0.25)
		if awareness < 0.05:
			_challenged = false
		if state == State.CHASE:
			lost_timer += delta
	# Oído: el ruido continuo del jugador y los ruidos puntuales (ver _on_noise).
	if hearing > 0.0 and not Game.player_hidden and Game.player_noise > 0.0:
		if state in [State.PATROL, State.IDLE, State.SEARCH] \
				and global_position.distance_to(p.global_position) < Game.player_noise * hearing:
			_investigate(p.global_position)


func _on_full_awareness() -> void:
	state = State.CHASE
	lost_timer = 0.0
	aim_clock = 0.0
	path = PackedVector3Array()
	path_i = 0
	_say(kind + "_spot")
	Sfx.play_at("spotted", global_position, -2.0, 1.0, 60.0)
	Game.raise_alert(Game.player.global_position, unit_name, 4.0)


func _on_alert(pos: Vector3, _source: String) -> void:
	if state == State.CHASE or state == State.FLEE:
		return
	if global_position.distance_to(pos) <= 160.0:
		_investigate(pos)


func _on_noise(pos: Vector3, radius: float) -> void:
	if hearing <= 0.0 or state == State.CHASE or state == State.FLEE:
		return
	if global_position.distance_to(pos) < radius * hearing:
		_investigate(pos)


func _investigate(pos: Vector3) -> void:
	state = State.INVESTIGATE
	_path_to(pos)
	awareness = maxf(awareness, 0.35)


func _enter_search(seconds: float) -> void:
	state = State.SEARCH
	wait_timer = seconds
	path = PackedVector3Array()
	path_i = 0


func _say(key: String) -> void:
	if bark_cooldown > 0.0 or Game.player == null:
		return
	if global_position.distance_to(Game.player.global_position) > 40.0:
		return
	var line := Content.bark(key)
	if line == "":
		return
	bark_cooldown = 4.0
	Game.say(line, unit_name, global_position)


# ───────────────────────── comportamiento ─────────────────────────

func _think(delta: float) -> void:
	_move = Vector3.ZERO
	var spd := walk_speed * lerpf(day_speed, 1.0, Game.night_factor())
	match state:
		State.PATROL:
			_do_patrol(spd, delta)
		State.IDLE:
			_scan(delta)
		State.INVESTIGATE:
			if _follow(spd * 1.4, delta):
				_enter_search(3.5)
		State.SEARCH:
			_do_search(delta)
		State.CHASE:
			_do_chase(delta)
		State.FLEE:
			_do_flee(delta)


func _do_patrol(spd: float, delta: float) -> void:
	if patrol.is_empty():
		state = State.IDLE
		return
	if wait_timer > 0.0:
		wait_timer -= delta
		_scan(delta)
		return
	if path_i >= path.size():
		_path_to(patrol[patrol_i])
	if _follow(spd, delta):
		patrol_i = (patrol_i + 1) % patrol.size()
		wait_timer = randf_range(0.8, 2.0)
		path = PackedVector3Array()
		path_i = 0


func _do_search(delta: float) -> void:
	wait_timer -= delta
	_scan(delta * 2.0)
	# Si te escondiste cerca, pueden encontrarte.
	if Game.player_hidden and global_position.distance_to(Game.player.global_position) < 2.4:
		if randf() < 0.35 * delta:
			Game.capture(unit_name)
			return
	if wait_timer <= 0.0:
		_say(kind + "_lost")
		state = State.PATROL
		awareness = 0.0
		path = PackedVector3Array()
		path_i = 0
		_nearest_patrol()


func _do_chase(delta: float) -> void:
	var p: Node3D = Game.player
	var d := global_position.distance_to(p.global_position)
	if ranged_range > 0.0 and sees_player and d < ranged_range:
		_face(p.global_position, delta)
		aim_clock += delta
		if aim_clock >= aim_time:
			Game.capture(unit_name)
		return
	aim_clock = maxf(0.0, aim_clock - delta * 2.0)
	if d < capture_dist and not Game.player_hidden:
		Game.capture(unit_name)
		return
	repath_timer -= delta
	if repath_timer <= 0.0 or path_i >= path.size():
		repath_timer = 0.35
		_path_to(p.global_position if sees_player else last_seen)
	_follow(chase_speed, delta)
	if lost_timer > 5.0:
		_enter_search(4.0)


func _do_flee(delta: float) -> void:
	flee_timer -= delta
	var away := global_position - Game.player.global_position
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3.RIGHT
	var dir := away.normalized()
	_move = dir * chase_speed
	_turn_to(dir, delta)
	if flee_timer <= 0.0:
		state = State.PATROL
		awareness = 0.0
		_nearest_patrol()


func _nearest_patrol() -> void:
	if patrol.is_empty():
		return
	var best := 0
	var best_d := INF
	for i in patrol.size():
		var d := global_position.distance_to(patrol[i])
		if d < best_d:
			best_d = d
			best = i
	patrol_i = best


func _scan(delta: float) -> void:
	scan_phase += delta
	heading += sin(scan_phase * 1.3) * delta * 0.9


func _path_to(dest: Vector3) -> void:
	path = Game.grid.find_path(global_position, dest) if Game.grid != null else PackedVector3Array()
	if path.is_empty():
		path = PackedVector3Array([dest])
	path_i = 0


## Avanza por la ruta. Devuelve true cuando ya llegó al final.
func _follow(speed: float, delta: float) -> bool:
	while path_i < path.size():
		var to := path[path_i] - global_position
		to.y = 0.0
		if to.length() < 0.7:
			path_i += 1
		else:
			var dir := to.normalized()
			_move = dir * speed
			_turn_to(dir, delta)
			return false
	return true


func _turn_to(dir: Vector3, delta: float) -> void:
	heading = lerp_angle(heading, atan2(dir.x, dir.z), clampf(turn_speed * delta, 0.0, 1.0))


func _face(pos: Vector3, delta: float) -> void:
	var to := pos - global_position
	to.y = 0.0
	if to.length() > 0.05:
		_turn_to(to.normalized(), delta)


func _apply_motion(delta: float) -> void:
	velocity.x = _move.x
	velocity.z = _move.z
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= 20.0 * delta
	move_and_slide()
	rotation.y = heading
	_step_sound(delta)


## Pasos en el mundo: se oyen más cerca y del lado de donde vienen. Los voladores no hacen ninguno.
func _step_sound(delta: float) -> void:
	_step_dist += Vector2(velocity.x, velocity.z).length() * delta
	var stride := 0.9 if kind == "dog" else 1.5
	if _step_dist < stride:
		return
	_step_dist = 0.0
	var pl: Node3D = Game.player
	if pl == null or global_position.distance_to(pl.global_position) > 40.0:
		return
	if kind == "dog":
		Sfx.play_at("dog_step", global_position, -4.0, randf_range(0.9, 1.15), 30.0)
	else:
		Sfx.play_at("step", global_position, -6.0, randf_range(0.75, 0.95), 32.0)


func _update_cone() -> void:
	var near := global_position.distance_to(Game.player.global_position) < 60.0
	_cone.visible = near
	if not near:
		return
	var s := eff_range() / vision_range
	_cone.scale = Vector3(s, 1.0, s)
	var danger := 1.0 if state == State.CHASE else clampf(awareness * 1.3, 0.0, 1.0)
	var tint := cone_tint.lerp(Color(1.0, 0.1, 0.08), danger)
	var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.012) if state == State.CHASE else 1.0
	_cone_mat.albedo_color = Color(tint.r, tint.g, tint.b, (0.55 + 0.45 * danger) * pulse)
