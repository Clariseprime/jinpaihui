extends "res://scripts/screen_base.gd"

signal completed
var session: Node
var review_mode := false

func build_room() -> TextureRect:
	stage = Control.new()
	stage.size = BASE
	stage.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(stage)
	var room := TextureRect.new()
	room.texture = preload("res://assets/ui/cinematic_title_room_v1.png")
	room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.size = BASE
	stage.add_child(room)
	return room

func overlay(node_name: String, shader: Shader) -> void:
	var layer := ColorRect.new()
	var material := ShaderMaterial.new()
	material.shader = shader
	layer.material = material
	place(layer, node_name, Rect2(0, 0, 1, 1))

func group(node_name: String) -> Control:
	var node := Control.new()
	node.name = node_name
	node.size = BASE
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(node)
	return node

func text_in(value: String, bounds: Rect2, pixels: int, ink: Color, parent: Control) -> Label:
	var node := label(value,bounds,pixels,ink)
	node.reparent(parent,false)
	return node
