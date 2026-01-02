extends Node3D

# Configuration
const CHARACTER_PATH = "res://assets/char/Parasite L Starkie.fbx"
const ANIMATIONS = {
	"idle": "res://assets/animations/Orc Idle.fbx",
	"walk": "res://assets/animations/Walking.fbx",
	"run": "res://assets/animations/Fast Run.fbx",
	"jump": "res://assets/animations/Jumping.fbx",
	"running_jump": "res://assets/animations/Running Jump.fbx"
}

var debug_label: Label
var player_controller_script = preload("res://PlayerController.gd")

func _ready():
	setup_environment()
	setup_ui()
	
	log_message("Starting Programmatic Setup...")
	
	# 1. Create the Player Root (CharacterBody3D)
	var player_root = CharacterBody3D.new()
	player_root.name = "Player"
	player_root.set_script(player_controller_script)
	add_child(player_root)
	
	# 2. Load the Character Visuals
	var character_visuals = load_model(CHARACTER_PATH, "Visuals")
	if not character_visuals:
		log_error("Failed to load character.")
		return
	
	player_root.add_child(character_visuals)
	
	# 3. Setup Collision (Capsule)
	# We'll calculate AABB to guess size
	var aabb = get_recursive_aabb(character_visuals)
	var height = aabb.size.y
	var radius = max(aabb.size.x, aabb.size.z) / 2.0
	
	var collision = CollisionShape3D.new()
	var capsule = CapsuleShape3D.new()
	capsule.height = height
	capsule.radius = radius * 0.8 # Slightly tighter fit
	collision.shape = capsule
	collision.position.y = height / 2.0
	player_root.add_child(collision)
	
	log_message("Created Collision Capsule: H=" + str(height) + " R=" + str(radius))

	# 4. Transfer Animations
	var char_anim_player = find_animation_player(character_visuals)
	if char_anim_player:
		for anim_name in ANIMATIONS:
			var path = ANIMATIONS[anim_name]
			transfer_animation(char_anim_player, path, anim_name)
	else:
		log_error("No AnimationPlayer found in character visuals.")
		
	# 5. Setup Third Person Camera
	var spring_arm = SpringArm3D.new()
	spring_arm.name = "SpringArm3D"
	spring_arm.position.y = height * 0.8 # Shoulder height
	spring_arm.spring_length = height * 2.5
	spring_arm.margin = 0.5
	player_root.add_child(spring_arm)
	
	var camera = Camera3D.new()
	spring_arm.add_child(camera)
	
	# 6. Inject Dependencies into PlayerController
	if player_root.has_method("setup"):
		player_root.setup(character_visuals, spring_arm)
	else:
		log_error("PlayerController missing 'setup' method!")
	
	# Add floor
	create_floor(0)

	log_message("Setup Complete. Use WASD to Move, Shift to Run, Space to Jump.")

func load_model(path: String, name_tag: String) -> Node3D:
	if not ResourceLoader.exists(path):
		log_error("File not found: " + path)
		return null
		
	var scene = load(path)
	if not scene:
		log_error("Failed to load Resource: " + path)
		return null
		
	var instance = scene.instantiate()
	instance.name = name_tag
	return instance

func find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var res = find_animation_player(child)
		if res:
			return res
	return null

func transfer_animation(target_player: AnimationPlayer, source_path: String, target_name: String):
	if not ResourceLoader.exists(source_path):
		log_error("Animation file missing: " + source_path)
		return
		
	var source_scene = load(source_path)
	var source_instance = source_scene.instantiate()
	
	var source_player = find_animation_player(source_instance)
	if source_player:
		var anim_list = source_player.get_animation_list()
		if anim_list.size() > 0:
			var anim_data = source_player.get_animation(anim_list[0])
			
			# Configure Animation
			if target_name == "jump" or target_name == "running_jump":
				anim_data.loop_mode = Animation.LOOP_NONE
			else:
				anim_data.loop_mode = Animation.LOOP_LINEAR
				
			# FORCE IN-PLACE (Remove Root Motion)
			force_animation_in_place(anim_data)
			
			# Trim Animation (Optional)
			if target_name == "running_jump":
				trim_animation_end(anim_data, 0.2) # Cut last 20%
				
			# Inject
			var library = target_player.get_animation_library("")
			if not library:
				library = AnimationLibrary.new()
				target_player.add_animation_library("", library)
				
			library.add_animation(target_name, anim_data)
			log_message("Loaded animation: " + target_name)
		else:
			log_error("No animations in " + source_path)
	else:
		log_error("No AnimationPlayer in " + source_path)
		
	source_instance.queue_free()

func force_animation_in_place(anim: Animation, lock_y_to_start: bool = false):
	var track_count = anim.get_track_count()
	for i in range(track_count):
		if anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
			# This is a position track. For simple skeletons, this is usually the root/hips.
			# We want to remove X and Z motion (horizontal).
			# If lock_y_to_start is true, we also flatten Y to the first frame's value.
			
			var key_count = anim.track_get_key_count(i)
			if key_count == 0:
				continue
				
			var start_y = 0.0
			if lock_y_to_start:
				start_y = anim.track_get_key_value(i, 0).y
			
			for k in range(key_count):
				var val = anim.track_get_key_value(i, k)
				# Zero out X and Z
				val.x = 0
				val.z = 0
				if lock_y_to_start:
					val.y = start_y
				anim.track_set_key_value(i, k, val)

func trim_animation_end(anim: Animation, percentage_to_cut: float):
	var original_length = anim.length
	var new_length = original_length * (1.0 - percentage_to_cut)
	anim.length = new_length
	log_message("Trimmed " + str(percentage_to_cut * 100) + "% off animation. New length: " + str(new_length))

func get_recursive_aabb(node: Node3D) -> AABB:
	var aabb = AABB()
	var first = true
	var meshes = find_visual_instances(node)
	for mesh in meshes:
		var transformed_aabb = mesh.global_transform * mesh.get_aabb()
		if first:
			aabb = transformed_aabb
			first = false
		else:
			aabb = aabb.merge(transformed_aabb)
	return aabb

func find_visual_instances(node: Node) -> Array[VisualInstance3D]:
	var list: Array[VisualInstance3D] = []
	if node is VisualInstance3D:
		list.append(node)
	for child in node.get_children():
		list.append_array(find_visual_instances(child))
	return list

func create_floor(y_pos: float):
	var mesh_inst = MeshInstance3D.new()
	var plane = PlaneMesh.new()
	plane.size = Vector2(50, 50)
	mesh_inst.mesh = plane
	mesh_inst.position.y = y_pos
	
	# Static Body for collision
	var static_body = StaticBody3D.new()
	var col_shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(50, 0.1, 50)
	col_shape.shape = box
	col_shape.position.y = -0.05
	static_body.add_child(col_shape)
	mesh_inst.add_child(static_body)
	
	# Checkerboard material
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.2, 0.2)
	mat.uv1_scale = Vector3(25, 25, 25)
	mesh_inst.material_override = mat
	
	add_child(mesh_inst)

func setup_environment():
	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	
	var world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	
	var light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, 45, 0)
	light.shadow_enabled = true
	add_child(light)

func setup_ui():
	var canvas = CanvasLayer.new()
	add_child(canvas)
	debug_label = Label.new()
	debug_label.position = Vector2(20, 20)
	debug_label.modulate = Color(1, 1, 0) # Yellow
	canvas.add_child(debug_label)

func log_message(msg: String):
	print(msg)
	if debug_label:
		debug_label.text += msg + "\n"

func log_error(msg: String):
	push_error(msg)
	if debug_label:
		debug_label.text += "[ERROR] " + msg + "\n"
