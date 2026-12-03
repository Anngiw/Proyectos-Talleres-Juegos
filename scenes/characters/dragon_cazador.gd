extends CharacterBody3D

signal murio
signal vida_cambiada(actual: float, maxima: float)

enum Estado { PATRULLAR, ALERTA, PERSEGUIR, ATACAR, ASCENDER, BUSCAR, MUERTO }

const PoseScript: GDScript = preload("res://scenes/characters/dragon_pose.gd")
const TEX_SOMBRA: Texture2D = preload("res://assets/dragon/sombra_dragon.png")

@export_group("Vida y resistencia")
@export var vida_maxima: float = 300.0
@export var reduccion_dano_picada: float = 0.25
@export var regeneracion_patrulla: float = 4.0
@export var dano_garra: float = 100.0

@export_group("Radar y ataque")
## Radio (m) de la sombra en el suelo: solo persigue si la sombra cubre al personaje.
@export var radio_sombra: float = 6.0
@export var factor_persecucion: float = 1.45
@export var tiempo_perdida: float = 0.65
var rango_vision: float = 3.6
@export var rango_ataque: float = 2.2
@export var tiempo_alerta: float = 1.05
@export var duracion_ataque: float = 0.6
@export var retraso_golpe: float = 0.24
@export var enfriamiento_picada: float = 1.0
@export var tiempo_busqueda: float = 5.0
@export var duracion_max_picada: float = 3.1

@export_group("Vuelo")
@export var altura_vuelo: float = 9.0
@export var nivel_suelo: float = 0.0
@export var rapidez_patrulla: float = 6.2
@export var rapidez_picada: float = 16.5
@export var rapidez_ascenso: float = 10.0
@export var giro_picada: float = 1.95
@export var factor_anticipacion: float = 0.35
## Radio amplio para recorrer todo el plano del nivel desde el punto inicial.
@export var radio_patrulla: float = 45.0
@export var radio_busqueda: float = 8.0
## Probabilidad (0 a 1) de que el siguiente recorrido pase por encima del jugador.
@export var probabilidad_sobrevolar_jugador: float = 0.6

@export_group("Aspecto")
@export var mostrar_radar: bool = false
@export var mostrar_sombra: bool = true
@export var escala_dragon: float = 1.0
@export var depurar: bool = false

# --- Compatibilidad con Vidas.gd ---------------------------------------------
var estado: Estado = Estado.PATRULLAR
var puntos: Array[Vector3] = []
var busca: float = 0.0

# --- Vida e IA ---------------------------------------------------------------
var vida_actual: float = 300.0
var esta_muerto: bool = false
var jugador: CharacterBody3D = null
var ultimo_visto: Vector3 = Vector3.ZERO
var _dir_ultimo_visto: Vector3 = Vector3.FORWARD
var _vel_jugador_prev: Vector3 = Vector3.ZERO
var _pos_sombra: Vector3 = Vector3.ZERO
var _sombra_valida: bool = false
var tiempo: float = 0.0

var _home: Vector3 = Vector3.ZERO
var _estado_aplicado: Estado = Estado.PATRULLAR
var _reloj_estado: float = 0.0
var _enfriamiento: float = 0.0
var _t_picada: float = 0.0
var _golpe_dado: bool = false
var _dir_vuelo: Vector3 = Vector3(0.0, 0.0, -1.0)
var _vel_actual: float = 0.0
var _centro_busqueda: Vector3 = Vector3.ZERO
var _marcadores: Array[Vector3] = []
var _indice_marcador: int = 0
var _sentido_orbita: float = 1.0
var _fase_deriva: float = 0.0
var _dist_presa: float = 99.0
var _t_sin_sombra: float = 0.0
var _paseo_obj: Vector3 = Vector3.ZERO
var _paseo_t: float = 0.0
var _rafaga: bool = false
var _vel_obj_paseo: float = 6.0

# Pose / animación
var _roll: float = 0.0
var _yaw_prev: float = 0.0
var _yaw_rate_suave: float = 0.0
var _fase_ala: float = 0.0
var _frec: float = 0.4
var _ala_base: float = 0.1
var _ala_amp: float = 0.1
var _tilt: float = 1.1
var _aleteando: bool = false
var _t_planeo: float = 2.5
var _fase_ala_prev: float = 0.0

var _anim: AnimationPlayer = null
var _anim_actual: String = ""
var _pose: SkeletonModifier3D = null
var _radar_nodo: Node3D = null
var _radar_mat: StandardMaterial3D = null
var _sombra: MeshInstance3D = null
var _sombra_mat: StandardMaterial3D = null

@onready var modelo: Node3D = $Modelo
@onready var inclinacion: Node3D = $Modelo/Inclinacion
@onready var grito: AudioStreamPlayer3D = $Grito if has_node("Grito") else null
@onready var sonido_ala: AudioStreamPlayer3D = $Aleteo if has_node("Aleteo") else null


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 0
	collision_mask = 1

	vida_maxima = maxf(vida_maxima, 1.0)
	vida_actual = vida_maxima
	rango_vision = radio_sombra
	_home = global_position
	_pos_sombra = Vector3(global_position.x, nivel_suelo, global_position.z)
	jugador = get_tree().get_first_node_in_group("jugador") as CharacterBody3D
	ultimo_visto = _home
	_centro_busqueda = _home
	_sentido_orbita = 1.0 if (absi(String(name).hash()) % 2) == 0 else -1.0
	_fase_deriva = float(absi(String(name).hash()) % 628) / 100.0
	_dir_vuelo = -global_transform.basis.z
	_dir_vuelo.y = 0.0
	if _dir_vuelo.length() < 0.1:
		_dir_vuelo = Vector3(0.0, 0.0, -1.0)
	_dir_vuelo = _dir_vuelo.normalized()
	_yaw_prev = atan2(-_dir_vuelo.x, -_dir_vuelo.z)
	_vel_actual = rapidez_patrulla

	inclinacion.scale = Vector3.ONE * escala_dragon
	_anim = modelo.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_configurar_animaciones()
	_construir_ruta()
	if mostrar_sombra:
		_crear_sombra()
	if mostrar_radar:
		_crear_radar_visual()
	_estado_aplicado = estado
	_reproducir("Flying_Idle", 1.0)
	_nuevo_paseo()


# ---------------------------------------------------------------------------
# Preparación
# ---------------------------------------------------------------------------
func _configurar_animaciones() -> void:
	if _anim == null:
		return
	for nombre in ["Flying_Idle", "Fast_Flying"]:
		if _anim.has_animation(nombre):
			var clip: Animation = _anim.get_animation(nombre)
			if clip:
				clip.loop_mode = Animation.LOOP_LINEAR
	var sk: Skeleton3D = modelo.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk and _anim.has_animation("Fast_Flying"):
		_pose = PoseScript.new() as SkeletonModifier3D
		_pose.name = "PoseDragon"
		sk.add_child(_pose)
		_pose.call("configurar", sk, _anim.get_animation("Fast_Flying"))


func _construir_ruta() -> void:
	puntos.clear()
	_marcadores.clear()
	for hijo in get_children():
		if hijo is Marker3D:
			var p: Vector3 = (hijo as Marker3D).global_position
			_marcadores.append(Vector3(p.x, nivel_suelo + altura_vuelo, p.z))
	if not _marcadores.is_empty():
		puntos = _marcadores.duplicate()
		return
	for i in range(12):
		var a: float = TAU * float(i) / 12.0
		puntos.append(Vector3(
			_home.x + cos(a) * radio_patrulla,
			nivel_suelo + altura_vuelo,
			_home.z + sin(a) * radio_patrulla))


func _crear_sombra() -> void:
	_sombra = MeshInstance3D.new()
	_sombra.name = "Sombra"
	_sombra.top_level = true
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	_sombra.mesh = q
	_sombra_mat = StandardMaterial3D.new()
	_sombra_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sombra_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sombra_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sombra_mat.albedo_texture = TEX_SOMBRA
	_sombra_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.4)
	_sombra_mat.no_depth_test = false
	_sombra.material_override = _sombra_mat
	_sombra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sombra.visible = false
	add_child(_sombra)


func _crear_radar_visual() -> void:
	_radar_nodo = Node3D.new()
	_radar_nodo.top_level = true
	add_child(_radar_nodo)
	_radar_mat = StandardMaterial3D.new()
	_radar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_radar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_radar_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.06)
	var m := CylinderMesh.new()
	m.top_radius = rango_vision
	m.bottom_radius = rango_vision
	m.height = 0.02
	m.radial_segments = 64
	m.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _radar_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_radar_nodo.add_child(mi)


# ---------------------------------------------------------------------------
# Bucle principal
# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	rango_vision = radio_sombra

	if esta_muerto or estado == Estado.MUERTO:
		_estado_muerto(delta)
		return

	if estado != _estado_aplicado:
		_entrar_estado(estado)

	_reloj_estado += delta
	busca = maxf(busca - delta, 0.0)
	_enfriamiento = maxf(_enfriamiento - delta, 0.0)
	tiempo += delta

	if jugador == null or not is_instance_valid(jugador):
		jugador = get_tree().get_first_node_in_group("jugador") as CharacterBody3D

	var en_baliza: bool = false
	var sombra_sobre_jugador: bool = false
	_dist_presa = 99.0
	if jugador != null:
		var vel_j: Vector3 = jugador.velocity
		if vel_j.length_squared() > 0.04:
			_dir_ultimo_visto = Vector3(vel_j.x, 0.0, vel_j.z).normalized()
		_vel_jugador_prev = vel_j

		en_baliza = esta_en_baliza_segura(jugador.global_position)
		var cazando: bool = estado == Estado.ALERTA or estado == Estado.PERSEGUIR or estado == Estado.ATACAR
		var r_det: float = radio_sombra * (factor_persecucion if cazando else 1.0)
		var debajo: bool = global_position.y - jugador.global_position.y > 0.8
		var dist_sombra_j: float = Vector2(
			jugador.global_position.x - _pos_sombra.x,
			jugador.global_position.z - _pos_sombra.z
		).length()
		sombra_sobre_jugador = _sombra_valida and dist_sombra_j <= r_det and debajo and not en_baliza and _jugador_vulnerable()
		_dist_presa = global_position.distance_to(jugador.global_position + Vector3(0.0, 1.0, 0.0))
		if sombra_sobre_jugador:
			ultimo_visto = jugador.global_position

	match estado:
		Estado.PATRULLAR:
			_estado_patrullar(delta, sombra_sobre_jugador)
		Estado.ALERTA:
			_estado_alerta(delta, sombra_sobre_jugador)
		Estado.PERSEGUIR:
			_estado_picada(delta, en_baliza, sombra_sobre_jugador)
		Estado.ATACAR:
			_estado_atacar(delta)
		Estado.ASCENDER:
			_estado_ascender(delta, sombra_sobre_jugador)
		Estado.BUSCAR:
			_estado_buscar(delta, sombra_sobre_jugador)
		Estado.MUERTO:
			_estado_muerto(delta)

	_actualizar_orientacion(delta)
	_actualizar_pose(delta)
	move_and_slide()
	_despues_de_mover()
	_actualizar_sombra(sombra_sobre_jugador)
	_actualizar_radar_visual()


# ---------------------------------------------------------------------------
# Vida y daño
# ---------------------------------------------------------------------------
func recibir_dano(cantidad: float, _origen: Vector3 = Vector3.ZERO) -> void:
	if esta_muerto or cantidad <= 0.0:
		return
	var dano_final: float = cantidad
	if estado == Estado.PERSEGUIR:
		dano_final *= (1.0 - clampf(reduccion_dano_picada, 0.0, 0.85))
	vida_actual = maxf(vida_actual - dano_final, 0.0)
	vida_cambiada.emit(vida_actual, vida_maxima)

	if vida_actual <= 0.0:
		_morir()
		return

	if estado == Estado.PATRULLAR:
		if jugador != null and not esta_en_baliza_segura(jugador.global_position):
			ultimo_visto = jugador.global_position
			_cambiar_estado(Estado.ALERTA)
		else:
			_cambiar_estado(Estado.BUSCAR)


func curar(cantidad: float) -> void:
	if esta_muerto or cantidad <= 0.0:
		return
	vida_actual = minf(vida_actual + cantidad, vida_maxima)
	vida_cambiada.emit(vida_actual, vida_maxima)


func _morir() -> void:
	if esta_muerto:
		return
	esta_muerto = true
	_cambiar_estado(Estado.MUERTO)
	if _sombra:
		_sombra.visible = false
	if _radar_nodo:
		_radar_nodo.visible = false
	if grito and grito.stream:
		grito.pitch_scale = 0.78
		grito.play()
	murio.emit()


func _estado_muerto(delta: float) -> void:
	_reproducir("Death", 1.0)
	velocity.x = move_toward(velocity.x, 0.0, 6.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 6.0 * delta)
	velocity.y = maxf(velocity.y - 18.0 * delta, -22.0)
	move_and_slide()


# ---------------------------------------------------------------------------
# Estados
# ---------------------------------------------------------------------------
func _cambiar_estado(nuevo: Estado) -> void:
	if nuevo == estado and nuevo == _estado_aplicado:
		return
	estado = nuevo
	_entrar_estado(nuevo)


func _entrar_estado(nuevo: Estado) -> void:
	estado = nuevo
	_estado_aplicado = nuevo
	_reloj_estado = 0.0
	if depurar:
		print(name, " -> Estado: ", Estado.keys()[nuevo], " | HP: ", vida_actual, "/", vida_maxima)
	match nuevo:
		Estado.ALERTA:
			if grito and grito.stream:
				grito.pitch_scale = randf_range(0.92, 1.08)
				grito.play()
		Estado.PERSEGUIR:
			_t_picada = 0.0
			_t_sin_sombra = 0.0
			if jugador != null:
				var hacia: Vector3 = _objetivo_picada() - global_position
				if hacia.length() > 0.1:
					_dir_vuelo = hacia.normalized()
			_vel_actual = maxf(_vel_actual, 4.5)
		Estado.ATACAR:
			_golpe_dado = false
		Estado.BUSCAR:
			if busca <= 0.001:
				busca = tiempo_busqueda
			_centro_busqueda = ultimo_visto + _dir_ultimo_visto * 2.5
		_:
			pass


func _estado_patrullar(delta: float, sombra_sobre_jugador: bool) -> void:
	if vida_actual < vida_maxima and regeneracion_patrulla > 0.0:
		curar(regeneracion_patrulla * delta)

	if sombra_sobre_jugador and _enfriamiento <= 0.0:
		_cambiar_estado(Estado.ALERTA)
		return

	_reproducir("Flying_Idle", 1.0)
	_gestionar_planeo(delta)
	var vel: float = rapidez_patrulla * (1.14 if _aleteando else 0.92)
	if not _marcadores.is_empty():
		var destino: Vector3 = _marcadores[_indice_marcador]
		if _dist_h(destino) < 3.5:
			_indice_marcador = (_indice_marcador + 1) % _marcadores.size()
			destino = _marcadores[_indice_marcador]
		_volar_hacia(destino, vel, delta, 1.1)
	else:
		_paseo(delta)


func _estado_alerta(delta: float, sombra_sobre_jugador: bool) -> void:
	_reproducir("Flying_Idle", 1.0)
	if jugador == null or not sombra_sobre_jugador:
		busca = tiempo_busqueda
		_cambiar_estado(Estado.BUSCAR)
		return

	var obj_pred: Vector3 = _objetivo_picada()
	var hacia: Vector3 = obj_pred - global_position
	hacia.y = 0.0
	if hacia.length() > 0.05:
		_dir_vuelo = _girar_hacia(_dir_vuelo, hacia.normalized(), 3.8 * delta)
	_vel_actual = move_toward(_vel_actual, 2.0, 10.0 * delta)
	var y_obj: float = maxf(global_position.y, nivel_suelo + altura_vuelo + 1.0)
	var sube: float = clampf((y_obj - global_position.y) * 1.5, -1.0, 2.0)
	var d_h: float = hacia.length()
	var acerca: float = 3.2 if d_h > 1.8 else 0.0
	velocity = Vector3(_dir_vuelo.x, 0.0, _dir_vuelo.z).normalized() * (_vel_actual + acerca) + Vector3.UP * sube

	if _reloj_estado >= tiempo_alerta:
		_cambiar_estado(Estado.PERSEGUIR)


func _estado_picada(delta: float, en_baliza: bool, sombra_sobre_jugador: bool) -> void:
	_t_picada += delta
	_t_sin_sombra = 0.0 if sombra_sobre_jugador else _t_sin_sombra + delta

	if _t_sin_sombra >= tiempo_perdida and _dist_presa > rango_ataque * 2.5:
		_enfriamiento = enfriamiento_picada
		busca = tiempo_busqueda * 0.65
		_cambiar_estado(Estado.ASCENDER)
		return

	_reproducir("Fast_Flying", 1.0)
	if jugador == null or en_baliza:
		busca = tiempo_busqueda
		_cambiar_estado(Estado.ASCENDER)
		return

	var objetivo: Vector3 = _objetivo_picada()
	var hacia: Vector3 = objetivo - global_position
	var dist: float = hacia.length()
	if dist < 0.01:
		return

	var dir_obj: Vector3 = hacia / dist
	var flare: bool = dist < 6.5
	var giro: float = giro_picada * (1.85 if flare else 1.0)
	_dir_vuelo = _girar_hacia(_dir_vuelo, dir_obj, giro * delta)

	var vmax: float = rapidez_picada * (0.82 if flare else 1.0)
	var acel: float = 18.0 if not flare else -6.5
	if acel > 0.0:
		_vel_actual = minf(_vel_actual + acel * delta, vmax)
	else:
		_vel_actual = maxf(_vel_actual + acel * delta, vmax)
	velocity = _dir_vuelo * _vel_actual

	if dist <= rango_ataque and _jugador_vulnerable():
		_cambiar_estado(Estado.ATACAR)
		return

	var paso_de_largo: bool = _dir_vuelo.dot(dir_obj) < 0.0 and dist > rango_ataque * 1.4
	if paso_de_largo or _t_picada >= duracion_max_picada:
		_enfriamiento = enfriamiento_picada * (0.35 if dist < rango_ataque * 2.4 else 0.7)
		_cambiar_estado(Estado.ASCENDER)


func _estado_atacar(delta: float) -> void:
	_reproducir("Punch", 1.6)
	if not _golpe_dado and _reloj_estado >= retraso_golpe:
		_golpe_dado = true
		_golpear_jugador()
	_vel_actual = move_toward(_vel_actual, 5.5, 24.0 * delta)
	velocity = _dir_vuelo * _vel_actual
	if _reloj_estado >= duracion_ataque:
		_enfriamiento = enfriamiento_picada
		_cambiar_estado(Estado.ASCENDER)


func _estado_ascender(delta: float, sombra_sobre_jugador: bool) -> void:
	_reproducir("Fast_Flying", 1.0)
	var h: Vector3 = Vector3(_dir_vuelo.x, 0.0, _dir_vuelo.z)
	if h.length() < 0.2:
		h = -global_transform.basis.z
		h.y = 0.0
	h = h.normalized()
	h = h.rotated(Vector3.UP, _sentido_orbita * 0.25 * delta).normalized()

	var dir_obj: Vector3 = (h * 0.78 + Vector3.UP * 0.68).normalized()
	_dir_vuelo = _girar_hacia(_dir_vuelo, dir_obj, 2.4 * delta)
	_vel_actual = move_toward(_vel_actual, rapidez_ascenso, 13.0 * delta)
	velocity = _dir_vuelo * _vel_actual

	var y_objetivo: float = nivel_suelo + altura_vuelo
	if global_position.y >= y_objetivo - 0.8 and _reloj_estado > 0.75:
		if sombra_sobre_jugador and jugador != null:
			ultimo_visto = jugador.global_position
		busca = tiempo_busqueda
		_cambiar_estado(Estado.BUSCAR)


func _estado_buscar(delta: float, sombra_sobre_jugador: bool) -> void:
	_reproducir("Flying_Idle", 1.0)
	_gestionar_planeo(delta)
	if sombra_sobre_jugador:
		busca = tiempo_busqueda
		_centro_busqueda = ultimo_visto
		if _enfriamiento <= 0.0:
			_cambiar_estado(Estado.ALERTA)
			return
	if busca <= 0.0:
		_nuevo_paseo()
		_cambiar_estado(Estado.PATRULLAR)
		return
	_volar_orbita(_centro_busqueda, radio_busqueda, rapidez_patrulla * 1.15, altura_vuelo - 1.0, delta)


# ---------------------------------------------------------------------------
# Movimiento por todo el plano del nivel
# ---------------------------------------------------------------------------
func _gestionar_planeo(delta: float) -> void:
	_t_planeo -= delta
	if _t_planeo <= 0.0:
		_rafaga = not _rafaga
		_t_planeo = randf_range(1.2, 2.2) if _rafaga else randf_range(2.8, 5.5)
	var objetivo_y: float = nivel_suelo + altura_vuelo
	var sube: bool = _dir_vuelo.y > 0.07 or global_position.y < objetivo_y - 2.0
	_aleteando = _rafaga or sube


func _nuevo_paseo() -> void:
	# Selecciona un punto lejano dentro de todo el radio de patrulla para cruzar el nivel
	var a: float = randf() * TAU
	var r: float = randf_range(radio_patrulla * 0.45, radio_patrulla)
	var candidato := Vector3(
		_home.x + cos(a) * r,
		nivel_suelo + altura_vuelo + randf_range(-2.0, 2.5),
		_home.z + sin(a) * r
	)
	if _dist_h(candidato) < radio_patrulla * 0.35:
		candidato = Vector3(
			_home.x - cos(a) * r,
			candidato.y,
			_home.z - sin(a) * r
		)
	if jugador != null and is_instance_valid(jugador) and randf() < probabilidad_sobrevolar_jugador:
		candidato = Vector3(
			jugador.global_position.x + randf_range(-10.0, 10.0),
			nivel_suelo + altura_vuelo + randf_range(-2.0, 2.5),
			jugador.global_position.z + randf_range(-10.0, 10.0)
		)
	_paseo_obj = candidato
	_paseo_t = randf_range(6.0, 10.0)
	_sentido_orbita = 1.0 if randf() < 0.5 else -1.0
	_vel_obj_paseo = rapidez_patrulla * randf_range(0.9, 1.2)


func _paseo(delta: float) -> void:
	_paseo_t -= delta
	if _paseo_t <= 0.0 or _dist_h(_paseo_obj) < 4.5 or _paseo_obj == Vector3.ZERO:
		_nuevo_paseo()

	var vel: float = _vel_obj_paseo * (1.0 - 0.25 * clampf(_dir_vuelo.y * 3.0, -1.0, 1.0)) * (0.92 + 0.08 * sin(tiempo * 0.7 + _fase_deriva))
	var y_min: float = nivel_suelo + altura_vuelo - 2.5
	var y_max: float = nivel_suelo + altura_vuelo + 3.5
	if global_position.y < y_min and _dir_vuelo.y < 0.25:
		_dir_vuelo = Vector3(_dir_vuelo.x, 0.25, _dir_vuelo.z).normalized()
	elif global_position.y > y_max and _dir_vuelo.y > -0.2:
		_dir_vuelo = Vector3(_dir_vuelo.x, -0.2, _dir_vuelo.z).normalized()

	_volar_hacia(_paseo_obj, vel, delta, 0.85)


func _volar_hacia(objetivo: Vector3, vel_mov: float, delta: float, giro: float = 1.5) -> void:
	var hacia: Vector3 = objetivo - global_position
	if hacia.length() > 0.05:
		var dir_obj: Vector3 = hacia.normalized()
		dir_obj.y = clampf(dir_obj.y, -0.4, 0.4)
		dir_obj = dir_obj.normalized()
		_dir_vuelo = _girar_hacia(_dir_vuelo, dir_obj, giro * delta)
	_vel_actual = move_toward(_vel_actual, vel_mov, 3.2 * delta)
	velocity = _dir_vuelo * _vel_actual


func _volar_orbita(centro: Vector3, radio: float, vel_mov: float, altura: float, delta: float) -> void:
	var rel: Vector3 = Vector3(global_position.x - centro.x, 0.0, global_position.z - centro.z)
	var ang: float = atan2(rel.z, rel.x)
	var ang_obj: float = ang + _sentido_orbita * 0.5
	var deriva: float = sin(tiempo * 0.55 + _fase_deriva) * 1.2
	var r: float = radio * (1.0 + 0.12 * sin(tiempo * 0.31 + _fase_deriva * 2.0))
	var objetivo: Vector3 = Vector3(
		centro.x + cos(ang_obj) * r,
		nivel_suelo + altura + deriva,
		centro.z + sin(ang_obj) * r)
	_volar_hacia(objetivo, vel_mov, delta)


func _girar_hacia(actual: Vector3, deseada: Vector3, max_ang: float) -> Vector3:
	var ang: float = actual.angle_to(deseada)
	if ang < 0.0001:
		return deseada
	var eje: Vector3 = actual.cross(deseada)
	if eje.length_squared() < 0.00001:
		eje = Vector3.UP
	return actual.rotated(eje.normalized(), minf(ang, max_ang)).normalized()


func _objetivo_picada() -> Vector3:
	var obj: Vector3 = jugador.global_position + Vector3(0.0, 1.0, 0.0)
	var vh: Vector3 = Vector3(jugador.velocity.x, 0.0, jugador.velocity.z)
	if vh.length() > 0.15:
		var d: float = global_position.distance_to(obj)
		var t: float = clampf(d / maxf(rapidez_picada, 1.0), 0.03, factor_anticipacion * 2.0)
		obj += vh * t
	return obj


func _despues_de_mover() -> void:
	if get_slide_collision_count() == 0:
		return
	match estado:
		Estado.PERSEGUIR:
			_enfriamiento = enfriamiento_picada * 0.6
			_cambiar_estado(Estado.ASCENDER)
		Estado.PATRULLAR:
			_nuevo_paseo()
			_dir_vuelo = (_dir_vuelo + Vector3.UP * 1.2).normalized()
		Estado.BUSCAR, Estado.ALERTA:
			_dir_vuelo = (_dir_vuelo + Vector3.UP * 1.2).normalized()
		_:
			pass


# ---------------------------------------------------------------------------
# Pose y animación
# ---------------------------------------------------------------------------
func _actualizar_orientacion(delta: float) -> void:
	var dir: Vector3 = _dir_vuelo
	if dir.length() < 0.01:
		return
	if absf(dir.y) < 0.985:
		var q_obj: Quaternion = Quaternion(Basis.looking_at(dir, Vector3.UP))
		var q_act: Quaternion = Quaternion(global_transform.basis.orthonormalized())
		quaternion = q_act.slerp(q_obj, 1.0 - exp(-7.0 * delta))
	var yaw: float = atan2(-dir.x, -dir.z)
	var yaw_rate: float = wrapf(yaw - _yaw_prev, -PI, PI) / maxf(delta, 0.0001)
	_yaw_prev = yaw
	_yaw_rate_suave = lerpf(_yaw_rate_suave, yaw_rate, 1.0 - exp(-4.0 * delta))
	var roll_obj: float = clampf(-_yaw_rate_suave * 0.95, -0.75, 0.75)
	if estado == Estado.PERSEGUIR:
		roll_obj *= 0.35
	_roll = lerpf(_roll, roll_obj, 1.0 - exp(-5.0 * delta))
	modelo.rotation = Vector3(0.0, PI, _roll)


func _actualizar_pose(delta: float) -> void:
	var t_tilt: float = 1.15
	var t_base: float = 0.12
	var t_amp: float = 0.08
	var t_frec: float = 0.45
	var t_cuello: float = 0.0
	var t_cola: float = 0.18
	match estado:
		Estado.PATRULLAR, Estado.BUSCAR:
			if _aleteando:
				t_tilt = 1.0; t_base = 0.2; t_amp = 0.85; t_frec = 1.5
			else:
				t_tilt = 1.2; t_base = 0.1; t_amp = 0.07; t_frec = 0.4
		Estado.ALERTA:
			t_tilt = 0.7; t_base = -0.05; t_amp = 1.0; t_frec = 2.5; t_cuello = 0.5; t_cola = 0.35
		Estado.PERSEGUIR:
			if _dist_presa > 6.5:
				t_tilt = 1.5; t_base = 1.55; t_amp = 0.04; t_frec = 0.6; t_cuello = -0.15; t_cola = 0.05
			else:
				t_tilt = 0.65; t_base = -0.2; t_amp = 0.9; t_frec = 3.0; t_cuello = 0.4; t_cola = 0.1
		Estado.ATACAR:
			t_tilt = 0.45; t_base = -0.15; t_amp = 1.0; t_frec = 3.2; t_cuello = 0.55; t_cola = 0.1
		Estado.ASCENDER:
			t_tilt = 0.9; t_base = 0.15; t_amp = 1.0; t_frec = 2.2; t_cuello = 0.2; t_cola = 0.25
		Estado.MUERTO:
			t_tilt = 0.2; t_base = 0.6; t_amp = 0.0; t_frec = 0.0; t_cuello = -0.3; t_cola = 0.0

	var k_tilt: float = 1.0 - exp(-5.0 * delta)
	var k_ala: float = 1.0 - exp(-6.0 * delta)
	_tilt = lerpf(_tilt, t_tilt, k_tilt)
	_ala_base = lerpf(_ala_base, t_base, k_ala)
	_ala_amp = lerpf(_ala_amp, t_amp, k_ala)
	_frec = lerpf(_frec, t_frec, 1.0 - exp(-3.5 * delta))
	_fase_ala += TAU * _frec * delta

	inclinacion.rotation.x = _tilt - clampf(_dir_vuelo.y, -0.5, 0.5) * 0.5 * (1.0 if (estado == Estado.PATRULLAR or estado == Estado.BUSCAR) else 0.0)
	var bob: float = sin(_fase_ala - 0.6) * 0.14 * clampf(_ala_amp, 0.0, 1.0)
	modelo.position.y = bob
	if _pose:
		_pose.set("fase", _fase_ala)
		_pose.set("ala_base", _ala_base)
		_pose.set("ala_amp", _ala_amp)
		_pose.set("cuello", t_cuello)
		_pose.set("cola", t_cola)
	if sonido_ala and _ala_amp > 0.5:
		var f0: float = fposmod(_fase_ala_prev, TAU)
		var f1: float = fposmod(_fase_ala, TAU)
		if f1 < f0:
			sonido_ala.pitch_scale = randf_range(0.9, 1.1)
			sonido_ala.play()
	_fase_ala_prev = _fase_ala


func _actualizar_sombra(_en_radar: bool) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 140.0, 1)
	q.exclude = [get_rid()]
	var r: Dictionary = space.intersect_ray(q)
	if r.is_empty():
		_sombra_valida = false
		_pos_sombra = Vector3(global_position.x, nivel_suelo, global_position.z)
		if _sombra:
			_sombra.visible = false
		return

	var punto: Vector3 = r["position"]
	_pos_sombra = punto
	_sombra_valida = true

	if _sombra == null:
		return

	var h: float = global_position.y - punto.y
	_sombra.visible = true
	var yaw: float = atan2(-_dir_vuelo.x, -_dir_vuelo.z)
	var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5)
	var cercania: float = clampf(1.0 - h / (altura_vuelo + 3.0), 0.0, 1.0)
	var alfa: float = lerpf(0.3, 0.55, cercania)
	var tam: float = lerpf(7.2, 6.0, cercania)
	match estado:
		Estado.ALERTA:
			alfa = 0.5 + 0.12 * sin(_fase_ala) + 0.25 * clampf(_reloj_estado / tiempo_alerta, 0.0, 1.0)
			tam = 6.6
		Estado.PERSEGUIR, Estado.ATACAR:
			alfa = lerpf(0.65, 0.95, cercania)
			tam = lerpf(6.6, 4.8, cercania)
		_:
			pass
	_sombra.global_transform = Transform3D(b * Basis.from_scale(Vector3(tam, tam, tam)), punto + Vector3.UP * 0.06)
	_sombra_mat.albedo_color = Color(0.0, 0.0, 0.0, clampf(alfa, 0.0, 1.0))


func _actualizar_radar_visual() -> void:
	if _radar_nodo == null:
		return
	_radar_nodo.global_position = Vector3(_pos_sombra.x, _pos_sombra.y + 0.15, _pos_sombra.z)


func _reproducir(nombre: String, velocidad: float) -> void:
	if _anim == null or not _anim.has_animation(nombre):
		return
	_anim.speed_scale = velocidad
	if _anim_actual != nombre or not _anim.is_playing():
		_anim_actual = nombre
		_anim.play(nombre, 0.25)


# ---------------------------------------------------------------------------
# Daño y utilidades
# ---------------------------------------------------------------------------
func _golpear_jugador() -> void:
	if jugador == null or not is_instance_valid(jugador):
		return
	if jugador.has_method("recibir_daño"):
		jugador.call("recibir_daño", dano_garra, global_position)
	elif jugador.has_method("recibir_dano"):
		jugador.call("recibir_dano", dano_garra, global_position)
	var anim_jugador: AnimationPlayer = jugador.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim_jugador and anim_jugador.has_animation("Death"):
		anim_jugador.play("Death")


func _jugador_vulnerable() -> bool:
	if jugador == null or not is_instance_valid(jugador):
		return false
	if jugador.get("_muriendo") == true or jugador.get("_muerto_definitivo") == true:
		return false
	var inv: Variant = jugador.get("invulnerable")
	if inv != null and float(inv) > 0.0:
		return false
	return true


func esta_en_baliza_segura(pos: Vector3) -> bool:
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


func _dist_h(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()
