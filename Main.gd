extends Control

@onready var drawing_view: Node2D = $DrawingView
@onready var menu_ui: Control = $MenuUI

const LICENSE_CHECK_ENABLED: bool = true #toggle on or off license check
const LICENSE_FILE_PATH: String = "/usr/share/mime/packages/x-scheme-handler.xml"

var horizontal_flip: bool = true
var in_menu: bool = true

const TIMEOUT_SECONDS: float = 180.0
const WARNING_SECONDS: float = 10.0
var inactivity_timer: float = 0.0
var warning_shown: bool = false

# Warning label
var timeout_label: Label

func check_license() -> void:
	if not LICENSE_CHECK_ENABLED:
		return
	if not FileAccess.file_exists(LICENSE_FILE_PATH):
		print("License check failed — exiting")
		await get_tree().create_timer(3.0).timeout
		get_tree().quit()

func _ready() -> void:
	check_license()
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	apply_horizontal_flip()
	create_timeout_label()
	show_menu()

func _process(delta: float) -> void:
	if not in_menu:
		inactivity_timer -= delta

		# Show warning when we enter the final WARNING_SECONDS
		if inactivity_timer <= WARNING_SECONDS and not warning_shown:
			warning_shown = true
			timeout_label.visible = true

		# Update the countdown number each second
		if warning_shown:
			var seconds_left = ceili(inactivity_timer)
			timeout_label.text = "Returning to menu in %d seconds..." % seconds_left

		if inactivity_timer <= 0.0:
			print("Inactivity timeout — returning to menu")
			show_menu()

func _unhandled_input(event: InputEvent) -> void:
	# Reset inactivity timer on any input while drawing
	if not in_menu:
		reset_inactivity_timer()

	# Global F key for flip (works anywhere - menu or drawing)
	if event is InputEventKey and event.pressed and not event.is_echo():
		if event.keycode == KEY_F:
			toggle_horizontal_flip()
			accept_event()
			return

	# BACK / ESC
	if event.is_action_pressed("ui_cancel"):
		if not in_menu:
			show_menu()
			accept_event()
			return

	if in_menu:
		handle_menu_input(event)
	else:
		handle_drawing_input(event)

func handle_menu_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		menu_ui.move_left()
		accept_event()

	elif event.is_action_pressed("ui_right"):
		menu_ui.move_right()
		accept_event()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		var drawing_path: String = menu_ui.get_selected_drawing_path()
		start_drawing(drawing_path)
		accept_event()

func handle_drawing_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") and not event.is_echo():
		drawing_view.go_next_step()
		accept_event()

func start_drawing(json_path: String) -> void:
	in_menu = false
	menu_ui.visible = false
	drawing_view.visible = true
	drawing_view.load_drawing(json_path)
	reset_inactivity_timer()

func show_menu() -> void:
	in_menu = true
	inactivity_timer = 0.0
	warning_shown = false
	timeout_label.visible = false
	menu_ui.visible = true
	drawing_view.visible = false
	drawing_view.clear_all()

func reset_inactivity_timer() -> void:
	inactivity_timer = TIMEOUT_SECONDS
	warning_shown = false
	timeout_label.visible = false

func create_timeout_label() -> void:
	timeout_label = Label.new()
	timeout_label.add_theme_font_size_override("font_size", 28)
	timeout_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4, 0.9))
	timeout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timeout_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	timeout_label.visible = false
	add_child(timeout_label)

	var viewport_size = get_viewport_rect().size
	timeout_label.position = Vector2(0, 20)
	timeout_label.size = Vector2(viewport_size.x, 40)

func toggle_horizontal_flip() -> void:
	horizontal_flip = !horizontal_flip
	apply_horizontal_flip()

func apply_horizontal_flip() -> void:
	var viewport_width = get_viewport_rect().size.x
	if horizontal_flip:
		scale.x = -1
		position.x = viewport_width
		print("Horizontal flip: ON")
	else:
		scale.x = 1
		position.x = 0
		print("Horizontal flip: OFF")
