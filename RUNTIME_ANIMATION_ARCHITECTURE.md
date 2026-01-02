# Runtime Character Loading & Animation Architecture

## Overview
This document details the robust, fully programmatic method for loading 3D characters and animations in Godot 4 at runtime. This approach solves common issues with separated FBX files (mesh vs. animation) and unpredictable model scales.

## The Problem
1. **Separated Assets**: Characters often come as one FBX (`Character.fbx`) while animations come as separate FBX files (`Idle.fbx`, `Run.fbx`) containing only the skeleton/armature animation data.
2. **Runtime Targeting**: You cannot simply "play" the `Idle.fbx` on the `Character.fbx` instance because they are separate scene trees.
3. **Unpredictable Scales**: Imported models can vary wildly in size (meters vs centimeters), making hardcoded camera positions unreliable.

## The Solution: "Transfer & Focus" Pattern
The implemented solution follows a strict pipeline: **Load -> Find -> Transfer -> Focus**.

### 1. Robust Loading
We verify resources exist before attempting to instantiate them.

```gdscript
var character = load_model(CHARACTER_PATH, "Character")
# ...
var anim_source_scene = load(ANIMATION_PATH)
var anim_source_instance = anim_source_scene.instantiate()
```

### 2. Recursive Node Discovery
We never assume the `AnimationPlayer` is at the root. FBX imports often nest nodes. We use a recursive search to find the `AnimationPlayer` regardless of hierarchy depth.

```gdscript
func find_animation_player(node: Node) -> AnimationPlayer:
    if node is AnimationPlayer:
        return node
    for child in node.get_children():
        var res = find_animation_player(child)
        if res:
            return res
    return null
```

### 3. Animation Transfer (The Core Mechanic)
Instead of parenting nodes, we extract the **Animation Resource** data from the source and inject it into the target character's `AnimationLibrary`.

**Key Steps:**
1.  **Extract**: Get the animation list from the source file.
2.  **Configure**: Set properties like `loop_mode` on the resource itself.
3.  **Inject**: Get (or create) the `AnimationLibrary` on the *Target Character* and add the animation resource to it.
4.  **Play**: Play the newly added animation by its assigned name (e.g., "idle").

```gdscript
func transfer_and_play_animation(target_player: AnimationPlayer, source_player: AnimationPlayer):
    var anim_name = source_player.get_animation_list()[0]
    var anim_res = source_player.get_animation(anim_name)
    
    # 1. Modify the resource directly
    anim_res.loop_mode = Animation.LOOP_LINEAR
    
    # 2. Inject into Target
    var library = target_player.get_animation_library("")
    if not library:
        library = AnimationLibrary.new()
        target_player.add_animation_library("", library)
        
    library.add_animation("idle", anim_res)
    target_player.play("idle")
```

### 4. Automatic Camera Focusing (AABB)
To handle any model size, we calculate the Axis-Aligned Bounding Box (AABB) of the entire character hierarchy.

**Algorithm:**
1.  Recursively find all `VisualInstance3D` nodes (Meshes).
2.  Transform their local AABB to global space (`mesh.global_transform * mesh.get_aabb()`).
3.  Merge them into a single master AABB.
4.  Position the camera at `Center + (MaxDimension * 2.0)` distance.

```gdscript
func focus_camera_on(node: Node3D):
    var aabb = get_recursive_aabb(node)
    var center = aabb.get_center()
    var size = max(aabb.size.x, max(aabb.size.y, aabb.size.z))
    
    # Automatic distance calculation
    var dist = size * 2.0 
    setup_camera(center, dist)
```

## Checklist for Future Implementation
When replicating this in other projects, ensure:
- [ ] **Recursive Search**: Never `get_node("AnimationPlayer")`. Always search.
- [ ] **Library Injection**: Don't just try to play the animation name from the other file; you must *add* the resource to the character's library.
- [ ] **AABB Calculation**: Always calculate bounds for camera positioning; never guess Vector3 coordinates.
- [ ] **Error Handling**: Always check `if not resource:` before instancing.

## Reference File
- Implementation Logic: [Main.gd](Main.gd)
