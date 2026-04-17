extends Node

# This dummy script forces Godot to include thumbnail images in export
# Just reference all your PNG files here

var _preload_thumbs = [
	preload("res://assets/drawings/gumby.png"),
	preload("res://assets/drawings/pokey.png"),
	# Add more as you add drawings
]
