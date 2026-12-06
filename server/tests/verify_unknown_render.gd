extends Node

# Exercise the real card scene/materials, including its initial texture cache.
var failures: Array[String] = []

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func _check_material(face: MeshInstance3D, expected_offset: Vector3, message: String) -> void:
	var material := face.get_surface_override_material(0) as StandardMaterial3D
	_check(material != null, message + ": material initialized")
	if material != null:
		_check(material.albedo_texture == Card3D.SPRITE_SHEET, message + ": card atlas assigned")
		_check(material.uv1_offset.is_equal_approx(expected_offset), message + ": correct atlas cell")

func _ready() -> void:
	var card := preload("res://card_3d.tscn").instantiate() as Card3D
	# Setup before tree entry is the ordinary hand/deck creation path.
	card.setup(GameManager._dict_to_card({}))
	add_child(card)
	await get_tree().process_frame
	var back_offset := Vector3(0.0, 4.0 / 5.0, 0.0)
	_check_material(card.front_face, back_offset, "First unknown front")
	_check_material(card.back_face, back_offset, "First unknown back")
	_check(not card.data.identity_known and not card.data.is_face_up, "Unknown stays face-down without an identity")
	card.setup(CardData.new("Queen", "Diamonds"))
	_check_material(card.front_face, Vector3(11.0 / 13.0, 1.0 / 5.0, 0.0), "Private reveal front")
	_check_material(card.back_face, back_offset, "Private reveal back")
	card.setup(GameManager._dict_to_card({}))
	_check_material(card.front_face, back_offset, "Revoked reveal front")
	_check_material(card.back_face, back_offset, "Revoked reveal back")
	_check(card.get_node("Visuals").rotation_degrees.y == 0.0, "Revoked reveal returns face-down")
	card.queue_free()
	await get_tree().process_frame
	if failures.is_empty():
		print("PASS: real Card3D unknown/reveal/unknown atlas materials and face-down state")
	get_tree().quit(0 if failures.is_empty() else 1)
