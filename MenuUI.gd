extends Control

const DRAWINGS_PATH = "res://assets/drawings/"

# Thumbnail resources - Godot will include these in export
# Thumbnail resources - ADD NEW THUMBNAILS FOR DRAWINGS HERE OR ELSE THEY WONT EXPORT!
# When adding a new drawing, add its thumbnail to this dictionary
const THUMBNAIL_RESOURCES = {
	"Gumby 1": preload("res://assets/drawings/Gumby 1.png"),
	"Gumby & Pokey": preload("res://assets/drawings/Gumby & Pokey.png"),
	"Gumby 3": preload("res://assets/drawings/Gumby 3.png"),
	"Pokey": preload("res://assets/drawings/Pokey.png"),
	"Gumby 5": preload("res://assets/drawings/Gumby 5.png"),
}

# ===== EASY CUSTOMIZATION =====
const THUMBNAIL_SIZE = Vector2(400, 400)
const THUMBNAIL_SPACING = 40
const SCROLL_SPEED = 8.0
# ==============================

var drawings: Array = []
var selected_index: int = 0
var target_scroll_offset: float = 0.0
var current_scroll_offset: float = 0.0

var title_label: Label
var drawing_name_label: Label
var thumbnail_container: Control
var thumbnails: Array = []

func _ready() -> void:
	setup_ui()
	discover_drawings()
	create_thumbnails()
	update_selection()

func setup_ui() -> void:
	var bg = ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	
	title_label = Label.new()
	title_label.text = "SELECT A DRAWING"
	title_label.add_theme_font_size_override("font_size", 100)
	title_label.add_theme_color_override("font_color", Color.WHITE)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.position = Vector2(0, 80)
	title_label.size = Vector2(get_viewport_rect().size.x, 50)
	add_child(title_label)
	
	title_label = Label.new()
	title_label.text = "SELECT A DRAWING"
	title_label.add_theme_font_size_override("font_size", 100)
	title_label.add_theme_color_override("font_color", Color.WHITE)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.position = Vector2(0, 80)
	title_label.size = Vector2(get_viewport_rect().size.x, 50)
	add_child(title_label)
	
	drawing_name_label = Label.new()
	drawing_name_label.add_theme_font_size_override("font_size", 50)
	drawing_name_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	drawing_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var viewport_size = get_viewport_rect().size
	drawing_name_label.position = Vector2(0, viewport_size.y - 300)
	drawing_name_label.size = Vector2(viewport_size.x, 35)
	add_child(drawing_name_label)
	
	var instructions = Label.new()
	instructions.text = "← → to navigate  |  OK to Select  |  BACK to return to Menu"
	instructions.add_theme_font_size_override("font_size", 35)
	instructions.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	instructions.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	instructions.position = Vector2(0, viewport_size.y - 170)
	instructions.size = Vector2(viewport_size.x, 30)
	add_child(instructions)
	
	thumbnail_container = Control.new()
	thumbnail_container.position = Vector2(-THUMBNAIL_SIZE.x, viewport_size.y / 2 - THUMBNAIL_SIZE.y / 2 - 20)
	thumbnail_container.size = Vector2(viewport_size.x + THUMBNAIL_SIZE.x * 2, THUMBNAIL_SIZE.y + 40)
	thumbnail_container.clip_contents = false
	add_child(thumbnail_container)
	
	thumbnail_container = Control.new()
	thumbnail_container.position = Vector2(-THUMBNAIL_SIZE.x, viewport_size.y / 2 - THUMBNAIL_SIZE.y / 2 - 20)
	thumbnail_container.size = Vector2(viewport_size.x + THUMBNAIL_SIZE.x * 2, THUMBNAIL_SIZE.y + 40)
	thumbnail_container.clip_contents = false
	add_child(thumbnail_container)

func discover_drawings() -> void:
	drawings.clear()
	
	var dir = DirAccess.open(DRAWINGS_PATH)
	if dir == null:
		push_error("Could not open drawings directory: " + DRAWINGS_PATH)
		drawings.append({
			"name": "circle",
			"json_path": "res://assets/drawings/circle.json",
			"thumb_path": ""
		})
		return
	
	dir.list_dir_begin()
	var file_name = dir.get_next()
	
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var base_name = file_name.get_basename()
			var json_path = DRAWINGS_PATH + file_name
			
			var thumb_path = ""
			if FileAccess.file_exists(DRAWINGS_PATH + base_name + ".png"):
				thumb_path = DRAWINGS_PATH + base_name + ".png"
			elif FileAccess.file_exists(DRAWINGS_PATH + base_name + ".jpg"):
				thumb_path = DRAWINGS_PATH + base_name + ".jpg"
			
			drawings.append({
				"name": base_name.capitalize(),
				"json_path": json_path,
				"thumb_path": thumb_path,
				"base_name": base_name
			})
			
			print("Found drawing: ", base_name)
		
		file_name = dir.get_next()
	
	dir.list_dir_end()
	
	drawings.sort_custom(func(a, b): return a.name < b.name)
	
	print("Total drawings found: ", drawings.size())

func create_thumbnails() -> void:
	for thumb in thumbnails:
		thumb.queue_free()
	thumbnails.clear()
	
	if drawings.is_empty():
		return
	
	for i in range(drawings.size()):
		var drawing = drawings[i]
		var thumb_rect = TextureRect.new()
		thumb_rect.custom_minimum_size = THUMBNAIL_SIZE
		thumb_rect.size = THUMBNAIL_SIZE
		thumb_rect.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
		thumb_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		
		# Try to load from preloaded resources first
		var base_name = drawing.base_name
		if THUMBNAIL_RESOURCES.has(base_name):
			thumb_rect.texture = THUMBNAIL_RESOURCES[base_name]
			print("✓ Loaded preloaded thumbnail: ", base_name)
		elif drawing.thumb_path != "":
			var texture = load(drawing.thumb_path)
			if texture:
				thumb_rect.texture = texture
				print("✓ Loaded thumbnail dynamically: ", drawing.thumb_path)
			else:
				print("✗ FAILED to load thumbnail: ", drawing.thumb_path)
		
		if thumb_rect.texture == null:
			thumb_rect.texture = create_placeholder_texture(drawing.name)
			print("Using placeholder for: ", drawing.name)
		
		var panel = Panel.new()
		var panel_size = THUMBNAIL_SIZE + Vector2(10, 10)
		panel.custom_minimum_size = panel_size
		panel.size = panel_size
		
		var style = StyleBoxFlat.new()
		style.bg_color = Color(0.2, 0.2, 0.2)
		style.border_color = Color.WHITE
		style.border_width_left = 2
		style.border_width_right = 2
		style.border_width_top = 2
		style.border_width_bottom = 2
		panel.add_theme_stylebox_override("panel", style)
		
		panel.add_child(thumb_rect)
		thumb_rect.position = Vector2(5, 5)
		
		panel.clip_contents = true
		
		thumbnail_container.add_child(panel)
		thumbnails.append(panel)
	
	update_thumbnail_positions()

func create_placeholder_texture(name: String) -> ImageTexture:
	var img = Image.create(int(THUMBNAIL_SIZE.x), int(THUMBNAIL_SIZE.y), false, Image.FORMAT_RGB8)
	img.fill(Color(0.15, 0.15, 0.15))
	
	return ImageTexture.create_from_image(img)

func update_thumbnail_positions() -> void:
	var viewport_width = get_viewport_rect().size.x
	var center_x = viewport_width / 2.0 + THUMBNAIL_SIZE.x
	
	var panel_size = THUMBNAIL_SIZE + Vector2(10, 10)
	
	for i in range(thumbnails.size()):
		var thumb = thumbnails[i]
		var offset_from_selected = i - selected_index
		
		var x_pos = center_x - panel_size.x / 2.0
		x_pos += offset_from_selected * (panel_size.x + THUMBNAIL_SPACING)
		x_pos += current_scroll_offset
		
		thumb.position.x = x_pos
		thumb.position.y = 0
		
		thumb.size = panel_size
		thumb.custom_minimum_size = panel_size
		
		var distance = abs(offset_from_selected)
		var scale = 1.0 - min(distance * 0.2, 0.5)
		var alpha = 1.0 - min(distance * 0.3, 0.7)
		
		thumb.scale = Vector2(scale, scale)
		thumb.modulate.a = alpha
		
		var style = thumb.get_theme_stylebox("panel") as StyleBoxFlat
		if style:
			if i == selected_index:
				style.border_color = Color(1.0, 0.8, 0.2)
				style.border_width_left = 4
				style.border_width_right = 4
				style.border_width_top = 4
				style.border_width_bottom = 4
			else:
				style.border_color = Color(0.5, 0.5, 0.5)
				style.border_width_left = 2
				style.border_width_right = 2
				style.border_width_top = 2
				style.border_width_bottom = 2

func _process(delta: float) -> void:
	if abs(current_scroll_offset - target_scroll_offset) > 0.1:
		current_scroll_offset = lerp(current_scroll_offset, target_scroll_offset, SCROLL_SPEED * delta)
		update_thumbnail_positions()

func move_left() -> void:
	if drawings.is_empty():
		return
	
	selected_index = (selected_index - 1 + drawings.size()) % drawings.size()
	target_scroll_offset = 0.0
	update_selection()

func move_right() -> void:
	if drawings.is_empty():
		return
	
	selected_index = (selected_index + 1) % drawings.size()
	target_scroll_offset = 0.0
	update_selection()

func update_selection() -> void:
	if drawings.is_empty():
		drawing_name_label.text = "No drawings found"
		return
	
	var drawing = drawings[selected_index]
	drawing_name_label.text = drawing.name
	
	update_thumbnail_positions()

func get_selected_drawing_path() -> String:
	if drawings.is_empty():
		return ""
	
	return drawings[selected_index].json_path
