extends CharacterBody3D

@export var walk_speed: float = 5.0
@export var sprint_speed: float = 9.0
@export var ground_acceleration: float = 14.0
@export var air_acceleration: float = 4.0
@export var gravity: float = 20.0
@export var jump_height: float = 1.2

@export var mouse_sensitivity: float = 0.0025
@export var base_fov: float = 75.0
@export var sprint_fov_boost: float = 10.0
@export var strafe_lean_deg: float = 3.0

@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.12
@export var vault_min_speed: float = 4.0
@export var vault_up_speed: float = 6.0
@export var vault_forward_speed: float = 7.0

@export var wall_min_speed: float = 4.0
@export var wall_run_speed: float = 9.0
@export var wall_run_gravity: float = 3.5
@export var wall_run_max_time: float = 1.6
@export var wall_jump_up: float = 7.0
@export var wall_jump_away: float = 6.0
@export var wall_jump_camera_tilt: float = 12.0

@export var landing_dip_strength: float = 0.25
@export var landing_dip_speed: float = 8.0
@export var slide_min_speed: float = 6.0
@export var slide_boost: float = 1.2
@export var slide_friction: float = 2.6
@export var slide_steer: float = 4.0
@export var slide_max_time: float = 1.6
@export var slide_jump_up: float = 6.5
@export var slide_camera_drop: float = 0.65
@export var bob_amount: float = 0.03
@export var bob_sway: float = 0.02

@onready var head: Node3D = $Head
@onready var cam: Camera3D = $Head/Camera3D
@onready var vault_ray_low: RayCast3D = $RayVaultLow
@onready var vault_ray_high: RayCast3D = $RayVaultHigh
@onready var wall_ray_left: RayCast3D = $RayVaultLeft
@onready var wall_ray_right: RayCast3D = $RayVaultRight
@onready var arms_rig: Node3D = $Head/Arms/arms_rig/ArmsRig
@onready var arms_anim: AnimationPlayer = $Head/Arms/arms_rig/AnimationPlayer
@onready var king_anim: AnimationPlayer = $King/AnimationPlayer
@onready var leg_left: Node3D = $LegPivotL
@onready var leg_right: Node3D = $LegPivotR
@onready var shape_stand: CollisionShape3D = $CollisionShape3D
@onready var shape_slide: CollisionShape3D = $ShapeSlide
@onready var ray_ceiling: RayCast3D = $RayCeiling

var arm_swing: float = 0.0
var arm_fade: float = 0.0
var current_anim: StringName = &""
var rig_base_y: float = 0.0
var leg_phase: float = 0.0
var air_time: float = 0.0
var jump_buffer: float = 0.0
var vault_cooldown: float = 0.0
var was_on_floor: bool = true
var peak_fall_speed: float = 0.0
var dip_offset: float = 0.0
var head_base_y: float = 0.0
var is_wall_running: bool = false
var wall_normal: Vector3 = Vector3.ZERO
var wall_side: float = 0.0
var wall_time: float = 0.0
var last_wall_normal: Vector3 = Vector3.ZERO
var spawn_point: Vector3
var is_sliding: bool = false
var slide_time: float = 0.0
var slide_cooldown: float = 0.0
var slide_want_stand: bool = false
var slide_offset: float = 0.0
var bob_phase: float = 0.0
var bob_fade: float = 0.0

func _ready() -> void:
	spawn_point = global_position
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	head_base_y = head.position.y
	rig_base_y = arms_rig.position.y
	
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
		
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
func _physics_process(delta: float) -> void:
	jump_buffer = jump_buffer_time if Input.is_action_just_pressed("jump") else maxf(jump_buffer - delta, 0.0)
	vault_cooldown = maxf(vault_cooldown - delta, 0.0)
	slide_cooldown = maxf(slide_cooldown - delta, 0.0)
	
	if is_on_floor():
		air_time = 0.0
		last_wall_normal = Vector3.ZERO
	else:
		air_time += delta

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")

	if is_wall_running:
		_update_wall_run(delta, input_dir)
	elif is_sliding:
		_update_slide(delta, input_dir)
	else:
		_try_vault(input_dir)
		_try_start_wall_run(input_dir)
		_try_start_slide()
		if not is_wall_running and not is_sliding:
			_normal_movement(delta, input_dir)
	
	move_and_slide()
	
	if not is_on_floor():
		peak_fall_speed = maxf(peak_fall_speed, -velocity.y)
	if was_on_floor == false and is_on_floor() == true:
		dip_offset = -landing_dip_strength * clampf(peak_fall_speed / 15.0, 0.35, 1.0)
		peak_fall_speed = 0.0
	was_on_floor = is_on_floor()
	
	if global_position.y < -10.0:
		global_position = spawn_point
		velocity = Vector3.ZERO
	
	dip_offset = lerpf(dip_offset, 0.0, landing_dip_speed * delta)
	slide_offset = lerpf(slide_offset, -slide_camera_drop if is_sliding else 0.0, 10.0 * delta)
	head.position.y = head_base_y + dip_offset + slide_offset
	
	var tilt_target: float = deg_to_rad(wall_jump_camera_tilt) * wall_side if is_wall_running else 0.0
	tilt_target -= input_dir.x * deg_to_rad(strafe_lean_deg)
	cam.rotation.z = lerpf(cam.rotation.z, tilt_target, 8.0 * delta)
	
	var h_speed: float = Vector2(velocity.x, velocity.z).length()
	var speed_ratio:float = clampf(h_speed / sprint_speed, 0.0, 1.0)
	cam.fov = lerpf(cam.fov, base_fov + sprint_fov_boost * speed_ratio, 10.0 * delta)
	var moving: bool = is_on_floor() and h_speed > 0.5 and not is_sliding
	bob_fade = lerpf(bob_fade, 1.0 if moving else 0.0, 6.0 * delta)
	if moving:
		bob_phase += delta * (7.0 + 7.0 * speed_ratio)
	cam.position.x = sin(bob_phase) * bob_sway * bob_fade
	cam.position.y = sin(bob_phase * 2.0) * bob_amount * bob_fade
	_update_arms(delta)
	_update_legs(delta)
	
func _normal_movement(delta: float, input_dir: Vector2) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
		
	var can_jump: bool = is_on_floor() or air_time <= coyote_time
	if jump_buffer > 0.0 and can_jump:
		velocity.y = sqrt(2.0 * gravity * jump_height)
		jump_buffer = 0.0
		air_time = coyote_time + 1.0
	
	var direction: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var target_speed: float = sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var target_velocity: Vector3 = direction * target_speed
	var accel: float = ground_acceleration if is_on_floor() else air_acceleration
	
	velocity.x = move_toward(velocity.x, target_velocity.x, accel * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, accel * delta)

func _try_start_slide() -> void:
	if slide_cooldown > 0.0 or not is_on_floor():
		return
	if not Input.is_action_just_pressed("crouch_slide"):
		return
	var h_speed: float = Vector2(velocity.x, velocity.z).length()
	if h_speed < slide_min_speed:
		return
	
	is_sliding = true
	slide_time = 0.0
	slide_want_stand = false
	
	var dir: Vector2 = Vector2(velocity.x, velocity.z).normalized()
	var boost: float = minf(h_speed + slide_boost, 12.0)
	velocity.x = dir.x * boost
	velocity.z = dir.y * boost
	
	shape_stand.disabled = true
	shape_slide.disabled = false

func _update_slide(delta: float, input_dir: Vector2) -> void:
	slide_time += delta
	
	if not is_on_floor():
		_end_slide()
		return
		
	velocity.y -= gravity * delta
	
	if jump_buffer > 0.0 and not ray_ceiling.is_colliding():
		velocity.y = slide_jump_up
		jump_buffer = 0.0
		_end_slide()
		return
		
	var h_speed: float = Vector2(velocity.x, velocity.z).length()
	if not Input.is_action_pressed("crouch_slide") or h_speed < 3.0 or slide_time > slide_max_time:
		slide_want_stand = true
		
	if slide_want_stand and not ray_ceiling.is_colliding():
		_end_slide()
		return
		
	if ray_ceiling.is_colliding():
		var crawl: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
		velocity.x = move_toward(velocity.x, crawl.x * 2.5, 6.0 * delta)
		velocity.z = move_toward(velocity.z, crawl.z * 2.5, 6.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, slide_friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, slide_friction * delta)
		var steer: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)) * slide_steer * delta
		velocity.x += steer.x
		velocity.z += steer.z

func _end_slide() -> void:
	is_sliding = false
	slide_time = 0.0
	slide_cooldown = 0.35
	slide_want_stand = false
	shape_slide.disabled = true
	shape_stand.disabled = false

func _update_arms(delta: float) -> void:
	var h_speed: float = Vector2(velocity.x, velocity.z).length()
	var next_anim: StringName = &"relax"
	if is_wall_running:
		next_anim = &"rest"
	elif is_sliding:
		next_anim = &"rest"
	elif not is_on_floor():
		next_anim = &"rest"

	if next_anim != current_anim:
		arms_anim.play(next_anim, 0.18)
		king_anim.play("Idle_Neutral")
		current_anim = next_anim
	
	var bob_life: float = sin(bob_phase * 2.0) * 0.012 * bob_fade
	arms_rig.position.y = lerpf(arms_rig.position.y, rig_base_y + bob_life, 10.0 * delta)
	arms_rig.position.x = sin(bob_phase) * 0.02 * bob_fade
	
	var target_l: float = 0.0
	var target_r: float = 0.0
	var ratio: float = clampf(h_speed / sprint_speed, 0.0, 1.0)
	arm_fade = lerpf(arm_fade, 1.0 if (is_on_floor() or is_wall_running) and h_speed > 0.6 else 0.0, 8.0 * delta)
	
	if is_sliding:
		target_l = -0.45
		target_r = -0.65
	elif is_on_floor():
		arm_swing += delta * (6.0 + 8.0 * ratio) * arm_fade
		var swing: float = sin(arm_swing) * (0.18 + 0.5 * ratio) * arm_fade
		target_l = swing
		target_r = -swing * 0.92
	else:
		target_l = 0.55
		target_r = 0.55 

func _update_legs(delta: float) -> void:
	var h_speed: float = Vector2(velocity.x, velocity.z).length()
	var ratio: float = clampf(h_speed / sprint_speed, 0.0, 1.0)
	var target_l: float = 0.0
	var target_r: float = 0.0
	if is_sliding:
		target_l = 1.25
		target_r = 0.95
	elif is_on_floor() and h_speed > 0.5:
		leg_phase += delta * (5.0 + 9.0 * ratio)
		var swing: float = sin(leg_phase) * (0.22 + 0.6 * ratio)
		target_l = swing
		target_r = -swing
	elif not is_on_floor():
		target_l = 0.45
		target_r = -0.25
		
	leg_left.rotation.x = lerpf(leg_left.rotation.x, target_l, 12.0 * delta)
	leg_right.rotation.x = lerpf(leg_right.rotation.x, target_r, 12.0 * delta)

func _try_vault(input_dir: Vector2) -> void:
	if vault_cooldown > 0.0 or not is_on_floor():
		return
	if input_dir.y > -0.3:
		return
	var h_speed: float = Vector2(velocity.x, velocity.z).length()
	if h_speed < vault_min_speed:
		return
	if not vault_ray_low.is_colliding():
		return
	if vault_ray_high.is_colliding():
		return
	
	velocity.y = vault_up_speed
	var forward: Vector3 = -global_transform.basis.z
	velocity.x = forward.x * vault_forward_speed
	velocity.z = forward.z * vault_forward_speed
	vault_cooldown = 0.35
	
func _try_start_wall_run(input_dir: Vector2) -> void:
	if is_on_floor():
		return
	if input_dir.y > -0.3:
		return
	var h_speed: float = Vector2(velocity.x, velocity.z).length()
	if h_speed < wall_min_speed:
		return
		
	var found: bool = false
	if wall_ray_left.is_colliding():
		var n: Vector3 = wall_ray_left.get_collision_normal()
		if absf(n.y) < 0.2 and n.dot(last_wall_normal) < 0.9:
			wall_normal = n
			wall_side = -1.0
			found = true
	if not found and wall_ray_right.is_colliding():
		var n: Vector3 = wall_ray_right.get_collision_normal()
		if absf(n.y) < 0.2 and n.dot(last_wall_normal) < 0.9:
			wall_normal = n
			wall_side = 1.0
			found = true
	if not found:
		return
		
	is_wall_running = true
	wall_time = 0.0
	velocity.y = maxf(velocity.y, 0.0)
	
func _update_wall_run(delta: float, input_dir: Vector2) -> void:
	wall_time += delta
	
	var ray: RayCast3D = wall_ray_left if wall_side < 0.0 else wall_ray_right
	if not ray.is_colliding():
		_end_wall_run()
		return
	wall_normal = ray.get_collision_normal()
	
	var along: Vector3 = wall_normal.cross(Vector3.UP).normalized()
	if along.dot(velocity) < 0.0:
		along = -along
	
	if jump_buffer > 0.0:
		var keep_speed: float = Vector2(velocity.x, velocity.z).length() * 0.8
		velocity.x = wall_normal.x * wall_jump_away + along.x * keep_speed
		velocity.z = wall_normal.z * wall_jump_away + along.z * keep_speed
		velocity.y = wall_jump_up
		jump_buffer = 0.0
		_end_wall_run()
		return
		
	if input_dir.y > -0.3 or is_on_floor() or wall_time > wall_run_max_time:
		_end_wall_run()
		return
	if Vector2(velocity.x, velocity.z).length() < wall_min_speed:
		_end_wall_run()
		return
	
	velocity.y = maxf(velocity.y - wall_run_gravity * delta, -3.0)
	velocity.x = move_toward(velocity.x, along.x * wall_run_speed, 10.0 * delta)
	velocity.z = move_toward(velocity.z, along.z * wall_run_speed, 10.0 * delta)
	
	velocity.x += -wall_normal.x * 2.0 * delta
	velocity.z += -wall_normal.z * 2.0 * delta
	
func _end_wall_run() -> void:
	is_wall_running = false
	last_wall_normal = wall_normal
	wall_time = 0.0
	wall_side = 0.0
