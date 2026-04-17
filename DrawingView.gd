extends Node2D

@export var line_width: float = 1.5
@export var base_draw_speed: float = 550.0  # pixels per second instead of fixed time
@export var margin_px: float = 80.0
@export var pencil_tip_size: float = 8.0  # Size of the pencil tip dot
@export var pencil_tip_glow_size: float = 16.0  # Size of the glow around the tip
@export var use_easing: bool = true  # Enable/disable easing effect
@export_range(0.0, 5.0) var ease_strength: float = 2.0  # How dramatic the easing curve is

var waiting_for_input: bool = false
var reveal_progress: float = 0.0

var drawing_data: Dictionary = {}
var step_index: int = 0
var animating: bool = false

# The currently animating step data
var current_paths: Array = []
var current_path_idx: int = 0

# Current path animation state
var current_full_points: PackedVector2Array = PackedVector2Array()
var current_reveal_count: int = 0
var current_path_length: float = 0.0  # Total pixel length of current path

# Duplicate detection
var drawn_path_hashes: Dictionary = {}  # Hash -> true for quick duplicate detection

# Nodes
var completed_container: Node2D
var anim_container: Node2D

# Pencil tip visual
var pencil_tip: Node2D
var tip_core: Polygon2D  # The bright center dot
var tip_glow: Polygon2D  # The subtle glow around it

# Status label for user feedback
var status_label: Label

func _ready() -> void:
	print("DrawingView ready: ", get_script().resource_path)
	
	completed_container = Node2D.new()
	add_child(completed_container)

	anim_container = Node2D.new()
	add_child(anim_container)
	
	# Create pencil tip visual
	create_pencil_tip()
	
	# Create status label
	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 24)
	status_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7, 0.8))
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	status_label.visible = false
	add_child(status_label)
	
	# Position status label at bottom
	var viewport_size = get_viewport_rect().size
	status_label.position = Vector2(0, viewport_size.y - 60)
	status_label.size = Vector2(viewport_size.x, 40)

func load_drawing(json_path: String) -> void:
	clear_all()
	waiting_for_input = false

	print("Loading drawing JSON:", json_path)

	if not FileAccess.file_exists(json_path):
		push_error("Drawing JSON not found: " + json_path)
		return

	var text: String = FileAccess.get_file_as_string(json_path)
	print("JSON chars:", text.length())

	var parsed = JSON.parse_string(text)

	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Failed to parse drawing JSON (not a Dictionary): " + json_path)
		return
		
	drawing_data = parsed

	print("Parsed keys:", drawing_data.keys())
	var steps: Array = drawing_data.get("steps", [])
	print("Steps count:", steps.size())

	step_index = 0
	start_step(step_index)

func clear_all() -> void:
	drawing_data = {}
	step_index = 0
	animating = false
	waiting_for_input = false

	current_paths = []
	current_path_idx = 0
	current_full_points = PackedVector2Array()
	current_reveal_count = 0
	current_path_length = 0.0
	
	drawn_path_hashes.clear()

	# Clear nodes immediately (no queue_free lag)
	if is_instance_valid(completed_container):
		for c in completed_container.get_children():
			completed_container.remove_child(c)
			c.free()

	if is_instance_valid(anim_container):
		for c in anim_container.get_children():
			anim_container.remove_child(c)
			c.free()
	
	if is_instance_valid(status_label):
		status_label.visible = false

func _process(delta: float) -> void:
	if not animating:
		pencil_tip.visible = false
		return

	# Sanity check
	if current_full_points.size() < 2:
		finish_current_path_and_advance()
		return

	# Calculate eased speed
	var current_speed = base_draw_speed
	
	if use_easing and current_path_length > 0:
		# Calculate progress through the current path (0.0 to 1.0)
		var progress = clamp(reveal_progress / current_path_length, 0.0, 1.0)
		
		# Apply ease in/out curve (sine wave for smooth acceleration/deceleration)
		var ease_multiplier = ease_in_out_sine(progress)
		
		# Apply the easing to the speed
		current_speed = base_draw_speed * ease_multiplier
	
	# Speed based on PIXEL distance, not point count
	var pixels_to_reveal: float = current_speed * delta
	reveal_progress += pixels_to_reveal
	
	# Calculate how many points correspond to this pixel distance
	current_reveal_count = calculate_points_for_distance(reveal_progress)

	# Update the anim line
	if anim_container.get_child_count() == 0:
		push_error("Animation container has no Line2D; aborting animation.")
		animating = false
		return

	var line: Line2D = anim_container.get_child(0) as Line2D
	if line == null:
		push_error("Anim node is not a Line2D; aborting animation.")
		animating = false
		return

	line.points = current_full_points.slice(0, current_reveal_count)
	
	# Update pencil tip position
	update_pencil_tip()

	# Check if we've revealed the entire path
	if reveal_progress >= current_path_length or current_reveal_count >= current_full_points.size():
		finish_current_path_and_advance()

func calculate_points_for_distance(target_distance: float) -> int:
	# Walk through points and sum distances until we reach target_distance
	var accumulated: float = 0.0
	for i in range(1, current_full_points.size()):
		var segment_length = current_full_points[i].distance_to(current_full_points[i - 1])
		accumulated += segment_length
		if accumulated >= target_distance:
			return i + 1  # Return count of points (not index)
	
	return current_full_points.size()

func calculate_path_length(points: PackedVector2Array) -> float:
	var total: float = 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	return total

func finish_current_path_and_advance() -> void:
	commit_current_path()
	advance_to_next_path_in_step()

func start_step(idx: int) -> void:
	waiting_for_input = false
	status_label.visible = false
	
	if drawing_data.is_empty():
		return

	var steps: Array = drawing_data.get("steps", [])
	if idx < 0 or idx >= steps.size():
		# No more steps - drawing complete
		animating = false
		show_completion_message()
		return

	var step = steps[idx]
	if typeof(step) != TYPE_DICTIONARY:
		push_error("Step is not a Dictionary at index " + str(idx))
		animating = false
		return

	current_paths = step.get("paths", [])
	current_path_idx = 0

	if current_paths.is_empty():
		# Empty step; nothing to animate
		animating = false
		return

	# Show step progress
	update_status_message("Step %d of %d" % [idx + 1, steps.size()])
	
	start_path(current_path_idx)

func start_path(path_idx: int) -> void:
	if path_idx < 0 or path_idx >= current_paths.size():
		animating = false
		return

	var pts_raw = current_paths[path_idx]
	if typeof(pts_raw) != TYPE_ARRAY:
		push_error("Path is not an Array at step " + str(step_index) + ", path " + str(path_idx))
		animating = false
		return

	current_full_points = normalize_to_viewport(pts_raw)
	current_path_length = calculate_path_length(current_full_points)
	reveal_progress = 0.0
	current_reveal_count = 0

	# DEBUG: Log path info to diagnose issues
	print("Step %d, Path %d/%d: %d points, %.1f pixels long, est. %.2f seconds" % [
		step_index, 
		path_idx + 1, 
		current_paths.size(),
		current_full_points.size(),
		current_path_length,
		current_path_length / base_draw_speed
	])
	
	# Skip paths that are too short or have too few points
	if current_full_points.size() < 2 or current_path_length < 1.0:
		print("  -> Skipping degenerate path")
		finish_current_path_and_advance()
		return
	
	# Check for duplicate paths
	var path_hash = hash_path(current_full_points)
	if drawn_path_hashes.has(path_hash):
		print("  -> Skipping duplicate path (already drawn)")
		finish_current_path_and_advance()
		return
	
	# Mark this path as drawn
	drawn_path_hashes[path_hash] = true

	# Clear anim container immediately (no queue_free)
	for c in anim_container.get_children():
		anim_container.remove_child(c)
		c.free()

	var line := Line2D.new()
	line.width = line_width
	line.default_color = Color.WHITE
	line.antialiased = true
	anim_container.add_child(line)

	animating = true

func commit_current_path() -> void:
	# Turn the finished anim line into a completed line node
	if anim_container.get_child_count() == 0:
		return

	var finished_line: Line2D = anim_container.get_child(0) as Line2D
	if finished_line == null:
		return

	anim_container.remove_child(finished_line)
	completed_container.add_child(finished_line)

func advance_to_next_path_in_step() -> void:
	current_path_idx += 1

	if current_path_idx >= current_paths.size():
		# Finished all paths in this step; WAIT for spacebar
		animating = false
		waiting_for_input = true
		show_waiting_message()
		return

	start_path(current_path_idx)

func go_next_step() -> void:
	# Only allow GO when we've finished a step and are waiting
	if not waiting_for_input:
		return

	waiting_for_input = false
	status_label.visible = false

	if drawing_data.is_empty():
		return

	var steps: Array = drawing_data.get("steps", [])
	step_index += 1

	if step_index >= steps.size():
		# Finished all steps
		show_completion_message()
		return

	start_step(step_index)

func show_waiting_message() -> void:
	var steps: Array = drawing_data.get("steps", [])
	if step_index + 1 < steps.size():
		status_label.text = "Press SPACE to continue (Step %d of %d)" % [step_index + 1, steps.size()]
	else:
		status_label.text = "Drawing complete! Press ESC for menu"
	status_label.visible = true

func show_completion_message() -> void:
	status_label.text = "Drawing complete! Press ESC for menu"
	status_label.visible = true

func update_status_message(msg: String) -> void:
	status_label.text = msg
	status_label.visible = true
	# Auto-hide after a moment
	await get_tree().create_timer(1.5).timeout
	if not waiting_for_input:
		status_label.visible = false

func normalize_to_viewport(raw_pts: Array) -> PackedVector2Array:
	var viewport_size: Vector2 = get_viewport_rect().size
	var w: float = viewport_size.x - margin_px * 2.0
	var h: float = viewport_size.y - margin_px * 2.0
	var size: float = min(w, h)

	var origin: Vector2 = Vector2(
		(viewport_size.x - size) * 0.5,
		(viewport_size.y - size) * 0.5
	)

	var out := PackedVector2Array()
	out.resize(raw_pts.size())

	for i in range(raw_pts.size()):
		var point_arr = raw_pts[i]
		var x: float = float(point_arr[0])
		var y: float = float(point_arr[1])
		out[i] = origin + Vector2(x * size, y * size)

	return out

func hash_path(points: PackedVector2Array) -> int:
	# Create a hash from the path's key characteristics
	# We use first point, last point, length, and point count
	# This is fast and catches exact duplicates
	var hash_value: int = 0
	
	if points.size() > 0:
		var first = points[0]
		var last = points[points.size() - 1]
		
		# Combine multiple values into hash
		hash_value = hash(first.x) ^ hash(first.y)
		hash_value = hash_value ^ (hash(last.x) << 1)
		hash_value = hash_value ^ (hash(last.y) << 2)
		hash_value = hash_value ^ (points.size() << 3)
		hash_value = hash_value ^ int(current_path_length)
	
	return hash_value

func create_pencil_tip() -> void:
	# Create container for the pencil tip effect
	pencil_tip = Node2D.new()
	pencil_tip.visible = false
	add_child(pencil_tip)
	
	# Create the glow (outer circle, semi-transparent)
	tip_glow = Polygon2D.new()
	tip_glow.color = Color(1.0, 1.0, 1.0, 0.3)  # White with transparency
	tip_glow.polygon = create_circle_polygon(pencil_tip_glow_size)
	pencil_tip.add_child(tip_glow)
	
	# Create the core (inner circle, bright)
	tip_core = Polygon2D.new()
	tip_core.color = Color(1.0, 1.0, 1.0, 0.9)  # Bright white
	tip_core.polygon = create_circle_polygon(pencil_tip_size)
	pencil_tip.add_child(tip_core)

func create_circle_polygon(radius: float) -> PackedVector2Array:
	# Create a circle polygon for the pencil tip
	var points = PackedVector2Array()
	var num_points = 16  # Enough for a smooth circle
	
	for i in range(num_points):
		var angle = (i / float(num_points)) * TAU
		var x = cos(angle) * radius
		var y = sin(angle) * radius
		points.append(Vector2(x, y))
	
	return points

func update_pencil_tip() -> void:
	# Position the pencil tip at the end of the currently drawn line
	if current_reveal_count > 0 and current_reveal_count <= current_full_points.size():
		pencil_tip.visible = true
		pencil_tip.position = current_full_points[current_reveal_count - 1]
	else:
		pencil_tip.visible = false

func ease_in_out_sine(t: float) -> float:
	# Sine-based ease in/out curve
	# Input: t from 0.0 to 1.0 (progress through the path)
	# Output: derivative (speed) at that point in the curve
	
	# Use derivative of the ease curve to get speed
	# For sine ease: derivative = π/2 * sin(π * t)
	var speed = sin(PI * t) * PI / 2.0
	
	# Apply strength - higher strength = more dramatic easing
	if ease_strength != 1.0:
		# Adjust the speed curve based on strength
		var progress_curve = -(cos(PI * t) - 1.0) / 2.0
		var adjusted_progress = pow(progress_curve, 1.0 / ease_strength)
		# Calculate derivative manually
		var epsilon = 0.01
		var t_next = clamp(t + epsilon, 0.0, 1.0)
		var progress_next = -(cos(PI * t_next) - 1.0) / 2.0
		var adjusted_next = pow(progress_next, 1.0 / ease_strength)
		speed = (adjusted_next - adjusted_progress) / epsilon
	
	# Ensure minimum speed so animation always progresses
	return max(speed, 0.1)
	
func update_status_label_flip() -> void:
	# Counter the parent flip so text reads correctly in both modes
	var main = get_tree().get_root().get_child(0)
	if main and main.horizontal_flip:
		status_label.scale.x = -1
		status_label.position.x = get_viewport_rect().size.x - status_label.size.x
	else:
		status_label.scale.x = 1
		status_label.position.x = 0
