extends StaticBody3D
## Vasija que se rompe con la daga (grupo "rompible") y suelta un elixir de vida quieto en su posición.

@export var elixir_scene: PackedScene
@export var tiene_elixir: bool = true

var _rota := false


## Lo llama la daga del personaje con su posición global.
func golpeada(_desde: Vector3) -> void:
	if _rota:
		return
	_rota = true

	var pos_quieta := Vector3(global_position.x, global_position.y + 0.45, global_position.z)
	var centro := global_position + Vector3.UP * 0.5

	if has_node("CollisionShape3D"):
		$CollisionShape3D.set_deferred("disabled", true)
	if has_node("Cuerpo"):
		$Cuerpo.visible = false
	if has_node("Cuello"):
		$Cuello.visible = false
	if has_node("Sello"):
		$Sello.visible = false

	_soltar.call_deferred(centro, pos_quieta)


func _soltar(centro: Vector3, pos_quieta: Vector3) -> void:
	var padre := get_parent()
	if padre == null:
		queue_free()
		return

	_lanzar_fragmentos(padre, centro)

	if tiene_elixir and elixir_scene:
		var elixir := elixir_scene.instantiate()
		padre.add_child(elixir)
		if elixir is Node3D:
			elixir.global_position = pos_quieta
		if elixir.has_method("fijar_en_suelo"):
			elixir.call("fijar_en_suelo", pos_quieta)

	queue_free()


func _lanzar_fragmentos(padre: Node, centro: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.75, 0.4, 0.2)

	for i in 8:
		var trozo := MeshInstance3D.new()
		var caja := BoxMesh.new()
		caja.size = Vector3.ONE * randf_range(0.08, 0.2)
		trozo.mesh = caja
		trozo.material_override = material
		padre.add_child(trozo)
		trozo.global_position = centro

		var a := randf() * TAU
		var destino := centro + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.4, 0.9) + Vector3.DOWN * 0.45
		var tw := trozo.create_tween()
		tw.tween_property(trozo, "global_position", destino, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(trozo, "scale", Vector3.ZERO, 0.4).set_delay(0.3)
		tw.tween_callback(trozo.queue_free)
