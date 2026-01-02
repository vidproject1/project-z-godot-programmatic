extends CharacterBody3D

@export_group("Movement Settings")
@export var speed_walk: float = 3.0
@export var speed_run: float = 6.0
@export var jump_velocity: float = 4.5
@export var rotation_speed: float = 10.0

@export_group("Jump Settings")
@export var jump_windup_time: float = 0.05 # Delay in seconds (e.g., 0.005 = 5ms)
@export var jump_animation_speed: float = 0.6# Speed multiplier for jump animation

# Get the gravity from the project settings to be synced with RigidBody nodes.
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")

var animation_player: AnimationPlayer
var spring_arm: SpringArm3D
var visuals: Node3D
var is_jumping_windup: bool = false
var jump_windup_timer: float = 0.0
var current_jump_anim: String = "jump"

func _ready():
	# If references weren't injected, try to find them (fallback)
	if not visuals:
		visuals = get_node_or_null("Visuals")
		if visuals:
			print("PlayerController: Found Visuals via get_node")
			animation_player = find_animation_player(visuals)
	
	if not spring_arm:
		spring_arm = get_node_or_null("SpringArm3D")
		if spring_arm:
			print("PlayerController: Found SpringArm3D via get_node")

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func setup(visuals_node: Node3D, spring_arm_node: SpringArm3D):
	visuals = visuals_node
	spring_arm = spring_arm_node
	if visuals:
		animation_player = find_animation_player(visuals)
		print("PlayerController: Dependencies Injected. AnimationPlayer found: " + str(animation_player != null))

func _unhandled_input(event):
	if event is InputEventMouseMotion and spring_arm:
		spring_arm.rotation.x -= event.relative.y * 0.005
		spring_arm.rotation.y -= event.relative.x * 0.005
		spring_arm.rotation.x = clamp(spring_arm.rotation.x, -PI/2.5, PI/4)
		
	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta):
	# Add the gravity.
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Handle Jump Windup
	if is_jumping_windup:
		jump_windup_timer -= delta
		if jump_windup_timer <= 0:
			velocity.y = jump_velocity
			is_jumping_windup = false

	var current_speed = speed_walk
	if Input.is_key_pressed(KEY_SHIFT):
		current_speed = speed_run

	# Handle Jump.
	if Input.is_action_just_pressed("ui_accept") and is_on_floor() and not is_jumping_windup:
		is_jumping_windup = true
		jump_windup_timer = jump_windup_time
		
		# Determine which jump animation to play
		if velocity.length() > 0.1 and current_speed == speed_run:
			current_jump_anim = "running_jump"
		else:
			current_jump_anim = "jump"
			
		play_anim(current_jump_anim, 0.05, jump_animation_speed)

	# Get the input direction and handle the movement/deceleration.
	var input_dir = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var direction = Vector3.ZERO
	
	if spring_arm:
		# Move relative to camera
		var cam_basis = spring_arm.global_transform.basis
		direction = (cam_basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
		direction.y = 0
	elif visuals:
		# Fallback relative to character
		direction = (visuals.global_transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	# Speed already calculated above for jump logic

	if direction:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
		
		# Rotate visuals to face movement direction
		if visuals:
			var target_rotation = atan2(direction.x, direction.z)
			visuals.rotation.y = lerp_angle(visuals.rotation.y, target_rotation, rotation_speed * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, current_speed)
		velocity.z = move_toward(velocity.z, 0, current_speed)

	move_and_slide()
	update_animation(current_speed)

func update_animation(current_move_speed):
	if is_jumping_windup:
		return

	if not animation_player:
		return
		
	if not is_on_floor():
		if velocity.y > 0:
			play_anim(current_jump_anim, 0.2, jump_animation_speed)
		return # Usually falling anim, but we might just hold jump or idle
		
	if velocity.length() > 0.1:
		if current_move_speed == speed_run:
			play_anim("run")
		else:
			play_anim("walk")
	else:
		play_anim("idle")

func play_anim(anim_name: String, blend: float = 0.2, speed: float = 1.0):
	if animation_player and animation_player.has_animation(anim_name):
		if animation_player.current_animation != anim_name:
			animation_player.play(anim_name, blend, speed)

func find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var res = find_animation_player(child)
		if res:
			return res
	return null
