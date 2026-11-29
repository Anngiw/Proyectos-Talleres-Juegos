extends Area3D
## Zona de lava: quien cae pierde una vida y reaparece en la baliza más cercana.

func _ready() -> void:
	body_entered.connect(_on_cuerpo)


func _on_cuerpo(cuerpo: Node) -> void:
	if not (cuerpo is Node3D):
		return
	_chispas((cuerpo as Node3D).global_position)
	if cuerpo.is_in_group("jugador"):
		var inv: Variant = cuerpo.get("invulnerable")
		if inv != null and float(inv) > 0.0 and cuerpo.has_method("_obtener_baliza_cercana"):
			cuerpo.global_position = cuerpo.call("_obtener_baliza_cercana")
			if "velocity" in cuerpo:
				cuerpo.velocity = Vector3.ZERO
		elif cuerpo.has_method("recibir_daño"):
			cuerpo.call("recibir_daño", 1.0, global_position)
	elif cuerpo is CharacterBody3D:
		cuerpo.queue_free()


func _chispas(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 40
	p.lifetime = 1.1
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 40.0
	p.initial_velocity_min = 5.0
	p.initial_velocity_max = 10.0
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.15
	p.scale_amount_max = 0.35
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.55, 0.12)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.material = m
	p.mesh = q
	var raiz: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	raiz.add_child(p)
	p.global_position = Vector3(pos.x, global_position.y + 0.5, pos.z)
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)
