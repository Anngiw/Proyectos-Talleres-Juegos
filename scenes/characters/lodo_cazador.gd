extends Node3D
## Cazador de LODO: planta carnívora que emerge por sorpresa de un charco.

enum Estado { DORMIDO, ACECHO, EMERGER, ATACAR, HUNDIRSE, ENFRIAR }
enum Fase { APUNTAR, CARGAR, LANZAR, MORDER, RECUPERAR }

const N_SEG: int = 7
const LARGO_SEG: float = 0.62
const SND_EMERGER: AudioStream = preload("res://assets/lodo/lodo_emerger.wav")
const SND_MORDIDA: AudioStream = preload("res://assets/lodo/lodo_mordida.wav")

@export_group("Comportamiento")
@export var radio_deteccion: float = 4.5
@export var alcance: float = 5.5
@export var radio_mordida: float = 3.5
@export var dano_mordida: float = 100.0
@export var tiempo_perdida: float = 1.4
@export var enfriamiento: float = 3.2
@export var tiempo_acecho: float = 0.08

@export_group("Velocidad de Ataque")
@export var tiempo_apuntar_rapido: float = 0.05
@export var tiempo_cargar_rapido: float = 0.07
@export var tiempo_lanzar_rapido: float = 0.05
@export var tiempo_morder_rapido: float = 0.04
@export var tiempo_recuperar_rapido: float = 0.16

@export_group("Aspecto")
@export var color_tallo: Color = Color(0.17, 0.37, 0.14)
@export var color_mandibula: Color = Color(0.40, 0.11, 0.46)
@export var color_interior: Color = Color(0.80, 0.08, 0.12)
@export var color_lodo: Color = Color(0.17, 0.10, 0.055)
@export var escala_planta: float = 1.0

var estado: Estado = Estado.DORMIDO
var fase: Fase = Fase.APUNTAR

var jugador: CharacterBody3D = null
var _t: float = 0.0
var _t_estado: float = 0.0
var _t_fase: float = 0.0
var _t_fuera: float = 0.0
var _t_check: float = 0.0
var _mordido: bool = false
var _ext: float = 0.0
var _ext_obj: float = 0.0
var _abre: float = 0.0
var _abre_obj: float = 0.0
var _retro: float = 0.0
var _apunta: Vector3 = Vector3.ZERO
var _semilla: float = 0.0
var _t_ripple: float = -1.0

var _charco: Node3D = null
var _planta: Node3D = null
var _segs: Array[Node3D] = []
var _cabeza: Node3D = null
var _mand_a: Node3D = null
var _mand_b: Node3D = null
var _burbujas: Array[MeshInstance3D] = []
var _burb_fase: Array[float] = []
var _ripple: MeshInstance3D = null
var _ripple_mat: StandardMaterial3D = null
var _splash: GPUParticles3D = null
var _snd_emerger: AudioStreamPlayer3D = null
var _snd_mordida: AudioStreamPlayer3D = null
var _mat_disco: StandardMaterial3D = null


func _ready() -> void:
	_semilla = randf() * 100.0
	scale = Vector3.ONE * escala_planta
	_construir_charco()
	_construir_planta()
	_construir_audio_y_particulas()
	_planta.visible = false
	jugador = get_tree().get_first_node_in_group("jugador") as CharacterBody3D


func _mat(c: Color, rugosidad: float = 0.7, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rugosidad
	m.metallic = metal
	return m


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _construir_charco() -> void:
	_charco = Node3D.new()
	_charco.name = "Charco"
	add_child(_charco)

	var disco := CylinderMesh.new()
	disco.top_radius = 1.75
	disco.bottom_radius = 1.85
	disco.height = 0.06
	disco.radial_segments = 28
	disco.rings = 1
	_mat_disco = _mat(color_lodo, 0.12, 0.25)
	_mesh(_charco, disco, _mat_disco, Vector3(0, 0.03, 0))

	var borde_mat: StandardMaterial3D = _mat(color_lodo.lightened(0.18), 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_semilla * 1000.0)
	for i in range(11):
		var a: float = TAU * float(i) / 11.0 + rng.randf_range(-0.12, 0.12)
		var r: float = rng.randf_range(1.72, 2.05)
		var bulto := SphereMesh.new()
		bulto.radius = rng.randf_range(0.2, 0.34)
		bulto.height = bulto.radius * 1.2
		bulto.radial_segments = 8
		bulto.rings = 4
		var mi: MeshInstance3D = _mesh(_charco, bulto, borde_mat, Vector3(cos(a) * r, 0.05, sin(a) * r))
		mi.scale = Vector3(rng.randf_range(1.0, 1.7), 0.55, rng.randf_range(0.9, 1.4))
		mi.rotation.y = a

	var bmat: StandardMaterial3D = _mat(color_lodo.lightened(0.35), 0.1, 0.1)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color.a = 0.8
	for i in range(6):
		var s := SphereMesh.new()
		s.radius = 0.14
		s.height = 0.2
		s.radial_segments = 8
		s.rings = 4
		var a2: float = rng.randf() * TAU
		var r2: float = sqrt(rng.randf()) * 1.35
		var b: MeshInstance3D = _mesh(_charco, s, bmat, Vector3(cos(a2) * r2, 0.05, sin(a2) * r2))
		b.scale = Vector3.ZERO
		_burbujas.append(b)
		_burb_fase.append(rng.randf() * 10.0)

	var tor := TorusMesh.new()
	tor.inner_radius = 0.92
	tor.outer_radius = 1.0
	tor.rings = 32
	tor.ring_segments = 4
	_ripple_mat = _mat(Color(0.5, 0.33, 0.18, 0.0), 0.3)
	_ripple_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ripple = _mesh(_charco, tor, _ripple_mat, Vector3(0, 0.07, 0))
	_ripple.scale = Vector3(0.01, 0.2, 0.01)


func _construir_planta() -> void:
	_planta = Node3D.new()
	_planta.name = "Planta"
	add_child(_planta)

	var padre: Node3D = _planta
	for i in range(N_SEG):
		var seg := Node3D.new()
		seg.name = "Seg%d" % i
		if i > 0:
			seg.position = Vector3(0, LARGO_SEG, 0)
		padre.add_child(seg)
		_segs.append(seg)
		var f: float = float(i) / float(N_SEG - 1)
		var r0: float = lerpf(0.42, 0.2, f)
		var r1: float = lerpf(0.42, 0.2, minf(f + 1.0 / float(N_SEG - 1), 1.0))
		var cil := CylinderMesh.new()
		cil.bottom_radius = r0
		cil.top_radius = r1
		cil.height = LARGO_SEG
		cil.radial_segments = 10
		cil.rings = 1
		var barro: float = clampf(1.0 - f * 2.2, 0.0, 1.0)
		var col: Color = color_tallo.lerp(color_lodo.lightened(0.1), barro)
		col = col.lerp(color_tallo.lightened(0.18), clampf(f - 0.6, 0.0, 1.0))
		_mesh(seg, cil, _mat(col, 0.55 + 0.4 * barro), Vector3(0, LARGO_SEG * 0.5, 0))

		var j := SphereMesh.new()
		j.radius = r1 * 1.12
		j.height = r1 * 2.24
		j.radial_segments = 10
		j.rings = 5
		_mesh(seg, j, _mat(col, 0.6), Vector3(0, LARGO_SEG, 0))

		if i >= 2 and i < N_SEG - 1:
			for lado in [-1.0, 1.0]:
				var esp := CylinderMesh.new()
				esp.top_radius = 0.0
				esp.bottom_radius = 0.07
				esp.height = 0.32
				esp.radial_segments = 5
				var e: MeshInstance3D = _mesh(seg, esp, _mat(color_mandibula.lightened(0.15), 0.5), Vector3(lado * r1 * 0.95, LARGO_SEG * 0.8, 0))
				e.rotation.z = -lado * 1.0
		padre = seg

	var hoja_mat: StandardMaterial3D = _mat(color_tallo.darkened(0.15), 0.6)
	var hoja_mat2: StandardMaterial3D = _mat(color_mandibula.darkened(0.1), 0.6)
	for i in range(7):
		var a: float = TAU * float(i) / 7.0
		var hoja := CylinderMesh.new()
		hoja.top_radius = 0.0
		hoja.bottom_radius = 0.2
		hoja.height = 1.5 if i % 2 == 0 else 1.05
		hoja.radial_segments = 4
		var h: MeshInstance3D = _mesh(_planta, hoja, hoja_mat if i % 2 == 0 else hoja_mat2, Vector3(cos(a) * 0.55, hoja.height * 0.4, sin(a) * 0.55))
		h.rotation = Vector3(sin(a) * 0.55, 0.0, -cos(a) * 0.55)
		h.scale = Vector3(1.0, 1.0, 0.45)

	_cabeza = Node3D.new()
	_cabeza.name = "Cabeza"
	_cabeza.position = Vector3(0, LARGO_SEG, 0)
	_segs[N_SEG - 1].add_child(_cabeza)
	_mand_a = _construir_mandibula(1.0)
	_mand_b = _construir_mandibula(-1.0)


func _construir_mandibula(signo: float) -> Node3D:
	var pivote := Node3D.new()
	pivote.name = "Mandibula" + ("A" if signo > 0.0 else "B")
	_cabeza.add_child(pivote)
	var r: float = 0.46
	var largo: float = 1.75
	var base: Basis = Basis(Vector3.RIGHT, signo * PI * 0.5)

	var cupula := SphereMesh.new()
	cupula.radius = r
	cupula.height = r
	cupula.is_hemisphere = true
	cupula.radial_segments = 14
	cupula.rings = 7
	var ext_mi: MeshInstance3D = _mesh(pivote, cupula, _mat(color_mandibula, 0.45), Vector3(0, r * largo * 0.9, 0))
	ext_mi.transform = Transform3D(base * Basis.from_scale(Vector3(1.0, 1.0, largo)), Vector3(0, r * largo * 0.9, 0))

	var mat_int: StandardMaterial3D = _mat(color_interior, 0.35)
	mat_int.cull_mode = BaseMaterial3D.CULL_FRONT
	var int_mi: MeshInstance3D = _mesh(pivote, cupula, mat_int, Vector3.ZERO)
	int_mi.transform = Transform3D(base * Basis.from_scale(Vector3(0.93, 0.93, largo * 0.97)), Vector3(0, r * largo * 0.9, 0))

	var mancha := CylinderMesh.new()
	mancha.top_radius = 0.02
	mancha.bottom_radius = 0.09
	mancha.height = 0.5
	mancha.radial_segments = 5
	var mm: MeshInstance3D = _mesh(pivote, mancha, _mat(color_mandibula.lightened(0.28), 0.4), Vector3(0, r * largo * 0.9, signo * r * 0.97))
	mm.rotation = Vector3(0, 0, 0)
	mm.scale = Vector3(1.0, 1.3, 0.5)

	var diente_mat: StandardMaterial3D = _mat(Color(0.95, 0.92, 0.78), 0.3)
	var n: int = 16
	for k in range(n):
		var ang: float = TAU * (float(k) + (0.5 if signo < 0.0 else 0.0)) / float(n)
		var px: float = cos(ang) * r * 0.97
		var py: float = r * largo * 0.9 + sin(ang) * r * largo * 0.97
		if py < 0.2:
			continue
		var d := CylinderMesh.new()
		d.top_radius = 0.0
		d.bottom_radius = 0.065
		d.height = 0.26 if (k % 2 == 0) else 0.19
		d.radial_segments = 5
		var dm: MeshInstance3D = _mesh(pivote, d, diente_mat, Vector3(px, py, -signo * d.height * 0.35))
		dm.basis = Basis(Vector3.RIGHT, -signo * PI * 0.5)
	return pivote


func _construir_audio_y_particulas() -> void:
	_snd_emerger = AudioStreamPlayer3D.new()
	_snd_emerger.stream = SND_EMERGER
	_snd_emerger.unit_size = 8.0
	_snd_emerger.max_distance = 45.0
	add_child(_snd_emerger)

	_snd_mordida = AudioStreamPlayer3D.new()
	_snd_mordida.stream = SND_MORDIDA
	_snd_mordida.unit_size = 8.0
	_snd_mordida.max_distance = 40.0
	add_child(_snd_mordida)

	_splash = GPUParticles3D.new()
	_splash.amount = 36
	_splash.lifetime = 0.9
	_splash.one_shot = true
	_splash.explosiveness = 0.95
	_splash.emitting = false
	_splash.position = Vector3(0, 0.15, 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 50.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 7.0
	pm.gravity = Vector3(0, -16.0, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.8
	_splash.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.22
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = _mat(color_lodo.lightened(0.1), 0.2, 0.2)
	_splash.draw_pass_1 = sm
	_splash.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 12, 12))
	add_child(_splash)


func _physics_process(delta: float) -> void:
	_t += delta
	_t_estado += delta
	if jugador == null or not is_instance_valid(jugador):
		jugador = get_tree().get_first_node_in_group("jugador") as CharacterBody3D

	if _sin_vidas_restantes():
		_disparar_perdiste_respaldo()
		if estado == Estado.ATACAR or estado == Estado.EMERGER or estado == Estado.ACECHO:
			_cambiar(Estado.HUNDIRSE)

	match estado:
		Estado.DORMIDO:
			_estado_dormido(delta)
		Estado.ACECHO:
			_estado_acecho(delta)
		Estado.EMERGER:
			_estado_emerger(delta)
		Estado.ATACAR:
			_estado_atacar(delta)
		Estado.HUNDIRSE:
			_estado_hundirse(delta)
		Estado.ENFRIAR:
			_estado_enfriar(delta)

	_animar_charco(delta)
	if _planta.visible or _ext > 0.01:
		_pose_tallo(delta)


func _cambiar(nuevo: Estado) -> void:
	estado = nuevo
	_t_estado = 0.0
	_t_fuera = 0.0
	match nuevo:
		Estado.ACECHO:
			_t_ripple = 0.0
		Estado.EMERGER:
			_planta.visible = true
			_ext = 0.05
			_abre = 0.95
			_abre_obj = 0.95
			if _snd_emerger:
				_snd_emerger.pitch_scale = randf_range(0.9, 1.1)
				_snd_emerger.play()
			if _splash:
				_splash.restart()
				_splash.emitting = true
			_t_ripple = 0.0
		Estado.ATACAR:
			_apunta_a_jugador(1.0, 35.0)
			_cambiar_fase(Fase.CARGAR)
		Estado.HUNDIRSE:
			_abre_obj = 0.0
			_t_ripple = 0.0
			if _splash:
				_splash.restart()
				_splash.emitting = true
		_:
			pass


func _cambiar_fase(f: Fase) -> void:
	fase = f
	_t_fase = 0.0
	_mordido = false


func _estado_dormido(delta: float) -> void:
	_ext = move_toward(_ext, 0.0, 3.0 * delta)
	_t_check -= delta
	if _t_check > 0.0:
		return
	_t_check = 0.05
	if _jugador_en_zona(radio_deteccion):
		_cambiar(Estado.ACECHO)


func _estado_acecho(_delta: float) -> void:
	if not _jugador_en_zona(radio_deteccion * 1.6):
		_cambiar(Estado.DORMIDO)
		return
	if _t_estado >= tiempo_acecho:
		_cambiar(Estado.EMERGER)


func _estado_emerger(delta: float) -> void:
	var t: float = clampf(_t_estado / 0.16, 0.0, 1.0)
	var c1: float = 1.2
	var c3: float = c1 + 1.0
	var e: float = 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)
	_ext = maxf(e, 0.05)
	_ext_obj = 1.0
	_apunta_a_jugador(delta, 20.0)
	_retro = 0.0
	if t >= 1.0:
		_abre_obj = 1.0
		_cambiar(Estado.ATACAR)


func _estado_atacar(delta: float) -> void:
	_t_fase += delta
	if _sin_vidas_restantes():
		_disparar_perdiste_respaldo()
		_cambiar(Estado.HUNDIRSE)
		return

	var d_h: float = _dist_h_jugador()
	if jugador == null or not is_instance_valid(jugador) or d_h > alcance or _en_baliza(jugador.global_position):
		_t_fuera += delta
	else:
		_t_fuera = 0.0
	if _t_fuera >= tiempo_perdida:
		_cambiar(Estado.HUNDIRSE)
		return

	var pecho: Vector3 = _pecho()
	match fase:
		Fase.APUNTAR:
			_apunta_a_jugador(delta, 22.0)
			_ext_obj = 1.0 + 0.05 * sin(_t * 4.0)
			_ext = lerpf(_ext, _ext_obj, 1.0 - exp(-22.0 * delta))
			_retro = lerpf(_retro, 0.0, 1.0 - exp(-22.0 * delta))
			_abre_obj = 0.95
			if _t_fase >= tiempo_apuntar_rapido and d_h <= alcance and jugador != null and is_instance_valid(jugador) and _jugador_vulnerable():
				_cambiar_fase(Fase.CARGAR)
		Fase.CARGAR:
			_apunta_a_jugador(delta, 25.0)
			_retro = lerpf(_retro, 1.0, 1.0 - exp(-40.0 * delta))
			_ext_obj = 0.85
			_ext = lerpf(_ext, _ext_obj, 1.0 - exp(-35.0 * delta))
			_abre_obj = 1.0
			if _t_fase >= tiempo_cargar_rapido:
				_cambiar_fase(Fase.LANZAR)
		Fase.LANZAR:
			_apunta = _apunta.lerp(pecho, 1.0 - exp(-55.0 * delta))
			_retro = lerpf(_retro, -0.35, 1.0 - exp(-65.0 * delta))
			var d3: float = (global_position + Vector3(0, 0.3, 0)).distance_to(pecho)
			_ext_obj = clampf(d3 / (float(N_SEG) * LARGO_SEG * 0.72), 0.75, 1.65)
			_ext = lerpf(_ext, _ext_obj, 1.0 - exp(-60.0 * delta))
			_abre_obj = 1.0
			if _t_fase >= tiempo_lanzar_rapido:
				_cambiar_fase(Fase.MORDER)
		Fase.MORDER:
			_abre_obj = 0.0
			_abre = lerpf(_abre, 0.0, 1.0 - exp(-75.0 * delta))
			if not _mordido:
				_mordido = true
				if _snd_mordida:
					_snd_mordida.pitch_scale = randf_range(0.92, 1.08)
					_snd_mordida.play()
				_morder()
			if _t_fase >= tiempo_morder_rapido:
				_cambiar_fase(Fase.RECUPERAR)
		Fase.RECUPERAR:
			_retro = lerpf(_retro, 0.0, 1.0 - exp(-20.0 * delta))
			_ext_obj = 1.0
			_ext = lerpf(_ext, _ext_obj, 1.0 - exp(-18.0 * delta))
			_abre_obj = 0.9
			_apunta_a_jugador(delta, 16.0)
			if _t_fase >= tiempo_recuperar_rapido:
				_cambiar_fase(Fase.APUNTAR)
	_abre = lerpf(_abre, _abre_obj, 1.0 - exp(-(65.0 if fase == Fase.CARGAR or fase == Fase.LANZAR else 30.0) * delta))


func _estado_hundirse(delta: float) -> void:
	var t: float = clampf(_t_estado / 0.75, 0.0, 1.0)
	_ext = lerpf(_ext, 0.0, 1.0 - exp(-(4.0 + 10.0 * t) * delta))
	_retro = lerpf(_retro, 0.6, 1.0 - exp(-8.0 * delta))
	_abre = lerpf(_abre, 0.0, 1.0 - exp(-12.0 * delta))
	if t >= 1.0 or _ext < 0.03:
		_ext = 0.0
		_planta.visible = false
		_cambiar(Estado.ENFRIAR)


func _estado_enfriar(_delta: float) -> void:
	_ext = 0.0
	if _t_estado >= enfriamiento:
		_cambiar(Estado.DORMIDO)


func _morder() -> void:
	if jugador == null or not is_instance_valid(jugador):
		return
	if _en_baliza(jugador.global_position) or not _jugador_vulnerable():
		if _sin_vidas_restantes():
			_disparar_perdiste_respaldo()
		return
	var dist_cabeza: float = _cabeza.global_position.distance_to(_pecho()) if _cabeza != null and is_instance_valid(_cabeza) else _dist_h_jugador()
	var dist_base: float = _dist_h_jugador()
	if dist_cabeza <= radio_mordida or dist_base <= radio_mordida:
		if jugador.has_method("recibir_daño"):
			jugador.call("recibir_daño", dano_mordida, global_position)

		if jugador.get("_muriendo") != true and jugador.get("_muerto_definitivo") != true:
			var anim_jugador := jugador.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if anim_jugador and anim_jugador.has_animation("Death"):
				if anim_jugador.current_animation != "Death":
					anim_jugador.play("Death")

		if _sin_vidas_restantes():
			_disparar_perdiste_respaldo()


func _sin_vidas_restantes() -> bool:
	if jugador == null or not is_instance_valid(jugador):
		return false
	if jugador.get("_muerto_definitivo") == true:
		return true
	for prop in ["vidas", "corazones", "vida", "hp", "salud"]:
		var val: Variant = jugador.get(prop)
		if val != null and float(val) <= 0.0:
			return true
	return false


func _disparar_perdiste_respaldo() -> void:
	var objetivos: Array[Node] = []
	if jugador != null and is_instance_valid(jugador):
		objetivos.append(jugador)
	if get_tree().current_scene != null:
		objetivos.append(get_tree().current_scene)
	for grupo in ["juego", "Juego", "vidas", "game_manager", "hud", "ui"]:
		for n in get_tree().get_nodes_in_group(grupo):
			if n is Node and not objetivos.has(n):
				objetivos.append(n)
	for metodo in ["_notificar_derrota", "perder", "perdiste", "game_over", "mostrar_perdiste", "morir"]:
		for obj in objetivos:
			if obj != null and is_instance_valid(obj) and obj.has_method(metodo):
				obj.call(metodo)
				return


func _apunta_a_jugador(delta: float, vel: float) -> void:
	if jugador == null or not is_instance_valid(jugador):
		return
	_apunta = _apunta.lerp(_pecho(), 1.0 - exp(-vel * delta))


func _pose_tallo(delta: float) -> void:
	if _apunta == Vector3.ZERO:
		_apunta = global_position + Vector3(0, 2.0, 1.0)
	var local: Vector3 = to_local(_apunta)
	var dx: float = local.x
	var dz: float = local.z
	var d_h: float = sqrt(dx * dx + dz * dz)
	var yaw: float = atan2(dx, dz) if d_h > 0.01 else _planta.rotation.y
	_planta.rotation.y = lerp_angle(_planta.rotation.y, yaw, 1.0 - exp(-18.0 * delta))

	var h: float = maxf(local.y, 0.2)
	var inc: float = clampf(atan2(d_h, h), 0.0, 1.55)
	inc = clampf(inc * 0.95 - _retro * 0.55, -0.7, 1.55)

	var pesos: Array[float] = [0.04, 0.09, 0.14, 0.19, 0.2, 0.17, 0.17]
	for i in range(N_SEG):
		var vaiven: float = sin(_t * 2.5 + float(i) * 0.75 + _semilla) * (0.03 + 0.012 * float(i)) * minf(_ext, 1.0)
		var rt: float = _retro * 0.12 * float(i) / float(N_SEG)
		_segs[i].rotation = Vector3(inc * pesos[i] + vaiven + rt, 0.0, vaiven * 0.6)

	var e: float = maxf(_ext, 0.001)
	var sxz: float = clampf(1.0 / sqrt(maxf(e, 0.25)), 0.82, 1.35)
	_planta.scale = Vector3(sxz, e, sxz)
	_planta.visible = _ext > 0.02

	var dir: Vector3 = (_apunta - _cabeza.global_position)
	if dir.length() > 0.05:
		var dn: Vector3 = dir.normalized()
		var q_obj: Quaternion = Quaternion(Vector3.UP, dn)
		var q_act: Quaternion = Quaternion(_cabeza.global_basis.orthonormalized())
		var q_n: Quaternion = q_act.slerp(q_obj, 1.0 - exp(-18.0 * delta))
		_cabeza.global_basis = Basis(q_n)

	var ang: float = _abre * 0.95
	_mand_a.rotation = Vector3(ang, 0, 0)
	_mand_b.rotation = Vector3(-ang, 0, 0)


func _animar_charco(delta: float) -> void:
	var agitacion: float = 0.4
	match estado:
		Estado.ACECHO:
			agitacion = 3.0
		Estado.EMERGER, Estado.ATACAR:
			agitacion = 2.0
		Estado.HUNDIRSE:
			agitacion = 1.8

	for i in range(_burbujas.size()):
		var ciclo: float = fposmod(_t * (0.35 + agitacion * 0.35) + _burb_fase[i], 1.0)
		var s: float = sin(ciclo * PI) * (1.0 - pow(ciclo, 6.0))
		_burbujas[i].scale = Vector3.ONE * clampf(s, 0.0, 1.0) * (0.9 + 0.1 * agitacion)

	if estado == Estado.ACECHO:
		var k: float = clampf(_t_estado / maxf(tiempo_acecho, 0.01), 0.0, 1.0)
		_charco.position.y = sin(_t * 70.0) * 0.012 * k
		_charco.scale = Vector3(1.0 + sin(_t * 31.0) * 0.015 * k, 1.0, 1.0 + cos(_t * 27.0) * 0.015 * k)
	else:
		_charco.position.y = 0.0
		_charco.scale = Vector3.ONE

	if _t_ripple >= 0.0:
		_t_ripple += delta
		var dur: float = 0.55
		var u: float = _t_ripple / dur
		if estado == Estado.ACECHO and u >= 1.0:
			_t_ripple = 0.0
			u = 0.0
		if u >= 1.0 and estado != Estado.ACECHO:
			_t_ripple = -1.0
			_ripple.scale = Vector3(0.01, 0.2, 0.01)
			_ripple_mat.albedo_color.a = 0.0
		else:
			var r: float = lerpf(0.3, 2.3, u)
			_ripple.scale = Vector3(r, 0.25, r)
			_ripple_mat.albedo_color.a = (1.0 - u) * 0.7


func _pecho() -> Vector3:
	if jugador == null or not is_instance_valid(jugador):
		return global_position + Vector3(0, 1.0, 0)
	return jugador.global_position + Vector3(0, 1.0, 0)


func _dist_h_jugador() -> float:
	if jugador == null or not is_instance_valid(jugador):
		return 999.0
	var p: Vector3 = jugador.global_position
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


func _jugador_en_zona(radio: float) -> bool:
	if jugador == null or not is_instance_valid(jugador):
		return false
	if _dist_h_jugador() > radio * absf(scale.x):
		return false
	var dy: float = jugador.global_position.y - global_position.y
	if dy > 2.5 or dy < -3.0:
		return false
	if _en_baliza(jugador.global_position) or not _jugador_vulnerable():
		return false
	return true


func _jugador_vulnerable() -> bool:
	if jugador == null or not is_instance_valid(jugador):
		return false
	if jugador.get("_muriendo") == true or jugador.get("_muerto_definitivo") == true:
		return false
	var inv: Variant = jugador.get("invulnerable")
	if inv != null and float(inv) > 0.0:
		return false
	return not _sin_vidas_restantes()


func _en_baliza(pos: Vector3) -> bool:
	var balizas: Array = get_tree().get_nodes_in_group("balizas")
	balizas.append_array(get_tree().get_nodes_in_group("zona_segura"))
	for b in balizas:
		if not (b is Node3D):
			continue
		if b.has_method("contiene") and b.contiene(pos):
			return true
		var bp: Vector3 = (b as Node3D).global_position
		var d: float = Vector2(bp.x - pos.x, bp.z - pos.z).length()
		var radio: float = 2.5
		if "radio" in b:
			radio = float(b.radio)
		if d <= radio and absf(bp.y - pos.y) < 3.0:
			return true
	return false
