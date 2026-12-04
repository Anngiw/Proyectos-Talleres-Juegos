extends CharacterBody3D
#Nivel 3
enum Estado { QUIETO, CAMINAR, CORRER, AIRE, MUERTO }
const RUIDO = [0.0, 2.0, 6.0, 0.0, 0.0]
const RUTA_SCRIPT_ESFERA := "res://radar_esfera_hud.gd"
# ---
signal golpeado
signal repelido_terminado
signal salto_iniciado(con_elixir: bool)
signal murio
signal vida_cambiada(vidas_actuales: int)
signal reaparecio_en_baliza(pos: Vector3)

@export var camara: Camera3D
@export var speed_caminar: float = 6
@export var speed_correr: float = 7
@export var tiempo_arranque: float = 0.18
@export var gravedad: float = 14.0
@export var altura_salto: float = 2.5
@export var margen_salto_caida: float = 0.35

@export_group("Vidas y Baliza")
@export var vidas_iniciales: int = 3
@export var iniciar_en_baliza: bool = true
@export var tiempo_invulnerable_respawn: float = 1.8
@export var posicion_respaldo: Vector3 = Vector3.ZERO
## Si el jugador cae por debajo de esta altura (Y), cuenta como muerte.
@export var limite_caida: float = -40.0

@export_group("Muerte (Daño, Titileo e Impulso)")
@export var fuerza_lanzar_atras: float = 9.5
@export var impulso_lanzar_arriba: float = 2.6
## Segundos desde que muere hasta que reaparece en la baliza (pantalla cerrandose).
@export var duracion_muerte_video: float = 2.1
@export_group("Pantalla de muerte (cierre de pelicula)")
## Cuanto tarda el circulo en cerrarse hasta quedar todo negro (debe ser menor que duracion_muerte_video).
@export var duracion_cierre_pantalla: float = 1.8
## Cuanto tarda en abrirse de nuevo al reaparecer en la baliza.
@export var duracion_abrir_pantalla: float = 0.9
@export var color_rojo_muerte: Color = Color(0.62, 0.0, 0.04)
@export_group("Muerte (Daño, Titileo e Impulso)")
@export var energia_destello_inicial: float = 4.0
@export var frecuencia_titileo_dano: float = 24.0

@export_group("Esfera Radar (Esquina Inferior Derecha)")
@export var radar_activo: bool = true
@export var tamano_esfera_hud: Vector2 = Vector2(210.0, 178.0)
@export var margen_esfera_hud: Vector2 = Vector2(24.0, 22.0)
@export var distancia_cerca: float = 10.0
@export var distancia_media: float = 24.0
@export var frecuencia_titileo_lejos: float = 2.2
@export var frecuencia_titileo_cerca: float = 15.0

@onready var anim = $Modelo/Rogue/AnimationPlayer

@onready var audio_pasos: AudioStreamPlayer3D = $paso if has_node("paso") else null
@onready var audio_salto: AudioStreamPlayer3D = $salto if has_node("salto") else null
@onready var audio_muerte: AudioStreamPlayer3D = $muerte if has_node("muerte") else null
var _tiempo_paso: float = 0.0
@export var intervalo_caminar: float = 0.5
@export var intervalo_correr: float = 0.28

# Enchufes: otros scripts (las acciones del juego) cambian estas variables.
var multiplicador = 1.0     # 1 = rapidez normal, 0.5 = la mitad, 0 = quieto
var empuje = Vector3.ZERO   # velocidad extra en m/s (dash, retroceso)
var accion = ""             # animación de la acción; "" = ninguna
var avance = Vector3.ZERO   # [NOTA ASIGNADA POR CAMBIO DE DISEÑO 2.5D A 3.0D] La parte de la velocidad que dan las teclas
var estado = Estado.QUIETO
var ruido = 0.0

# --- Estado de vidas y muerte ---
var elixir_activo := false
var invulnerable := 0.0
var control_activo := true
var efectos = null
var oculto := false
var vidas: int = 3

var _muriendo := false
var _muerto_definitivo := false
var _id_muerte := 0
var _t_muerte_restante := 0.0
var _fase_dano := 0.0
var _capa_original := 2
var _mascara_original := 1
var _mat_destello: StandardMaterial3D = null
var _ultima_accion := ""
var _emitio_repelido := false
var _radar_hud: Control = null
var _punto_inicio := Vector3.ZERO  # donde reaparece si aun no activo ninguna baliza
var _t_desde_suelo: float = 0.0
var _capa_muerte: CanvasLayer = null
var _velo_muerte: ColorRect = null
var _mat_cierre: ShaderMaterial = null
var _tween_cierre: Tween = null
const GRUPO_BALIZA_ACTIVA := "baliza_activa"


func _ready() -> void:
	add_to_group("jugador")
	floor_snap_length = 0.2
	_preparar_input_daga()
	call_deferred("_aviso_daga")
	_capa_original = collision_layer
	_mascara_original = collision_mask
	if posicion_respaldo == Vector3.ZERO:
		posicion_respaldo = global_position
	_punto_inicio = posicion_respaldo

	vidas = maxi(1, vidas_iniciales)
	var nodo_vidas := _obtener_nodo_vidas()
	if nodo_vidas != null and "vidas" in nodo_vidas and int(nodo_vidas.vidas) > 0:
		vidas = int(nodo_vidas.vidas)

	_configurar_loops_animacion(["Idle", "Walk", "Run", "Roll"])
	_preparar_destello_blanco()
	call_deferred("_montar_esfera_radar")
	if iniciar_en_baliza:
		call_deferred("_ubicar_en_baliza_inicial")
	call_deferred("_notificar_hud_vidas")
	animar()


func _montar_esfera_radar() -> void:
	if not is_inside_tree():
		return
	if not ResourceLoader.exists(RUTA_SCRIPT_ESFERA):
		print("[radar_esfera] No se encontró el script en: ", RUTA_SCRIPT_ESFERA)
		return
	var script_esfera: Script = load(RUTA_SCRIPT_ESFERA) as Script
	if script_esfera == null:
		return

	var existente := get_tree().root.find_child("RadarEsferaInferiorDerecha", true, false)
	if existente is Control:
		_radar_hud = existente as Control
	else:
		var layer := CanvasLayer.new()
		layer.name = "CapaRadarEsfera"
		layer.layer = 15
		get_tree().root.add_child(layer)

		_radar_hud = Control.new()
		_radar_hud.name = "RadarEsferaInferiorDerecha"
		_radar_hud.set_script(script_esfera)
		layer.add_child(_radar_hud)

	if _radar_hud:
		_radar_hud.set("activo", radar_activo)
		_radar_hud.set("tamano_radar", tamano_esfera_hud)
		_radar_hud.set("margen_inferior_derecho", margen_esfera_hud)
		_radar_hud.set("distancia_cerca", distancia_cerca)
		_radar_hud.set("distancia_media", distancia_media)
		_radar_hud.set("frecuencia_lejos", frecuencia_titileo_lejos)
		_radar_hud.set("frecuencia_cerca", frecuencia_titileo_cerca)
		if _radar_hud.has_method("configurar_jugador"):
			_radar_hud.call("configurar_jugador", self)


func _configurar_loops_animacion(nombres: Array) -> void:
	if not anim:
		return
	for nombre in nombres:
		if anim.has_animation(nombre):
			var clip: Animation = anim.get_animation(nombre)
			if clip:
				clip.loop_mode = Animation.LOOP_LINEAR


func _obtener_nodo_vidas() -> Node:
	var n := get_tree().get_first_node_in_group("vidas")
	if n == null and get_parent() and get_parent().has_node("Vidas"):
		n = get_parent().get_node("Vidas")
	return n


func _obtener_nodos_hud() -> Array[Node]:
	var encontrados: Array[Node] = []
	for nodo in get_tree().get_nodes_in_group("hud"):
		if is_instance_valid(nodo) and nodo not in encontrados:
			encontrados.append(nodo)
	var hud_por_nombre := get_tree().root.find_child("Hud", true, false)
	if hud_por_nombre and is_instance_valid(hud_por_nombre) and hud_por_nombre not in encontrados:
		encontrados.append(hud_por_nombre)
	return encontrados


func _notificar_hud_vidas() -> void:
	vida_cambiada.emit(vidas)
	for nodo in _obtener_nodos_hud():
		if nodo.has_method("_on_vida_perdida"):
			nodo.call("_on_vida_perdida", vidas)
		if nodo.has_node("Corazones"):
			var cont := nodo.get_node("Corazones")
			for i in range(cont.get_child_count()):
				cont.get_child(i).visible = i < vidas


func _llamar_si_coincide(obj: Object, metodo: String, args: Array = []) -> bool:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(metodo):
		return false
	for info in obj.get_method_list():
		if info.get("name", "") == metodo:
			var total_args: int = info.get("args", []).size()
			var max_args: int = total_args
			var min_args: int = maxi(0, total_args - info.get("default_args", []).size())
			if args.size() >= min_args and args.size() <= max_args:
				obj.callv(metodo, args)
				return true
	return false


func _notificar_derrota() -> void:
	var juego := get_tree().get_first_node_in_group("juego")
	if juego == null and get_parent() and get_parent().has_node("Juego"):
		juego = get_parent().get_node("Juego")
	if juego:
		if not _llamar_si_coincide(juego, "perder", []):
			if not _llamar_si_coincide(juego, "fin_juego", [false]):
				_llamar_si_coincide(juego, "game_over", [])

	var pantallas := get_tree().root.find_child("Pantallas", true, false)
	if pantallas:
		if not _llamar_si_coincide(pantallas, "mostrar_derrota", []):
			if not _llamar_si_coincide(pantallas, "derrota", []):
				_llamar_si_coincide(pantallas, "perder", [])


func _ubicar_en_baliza_inicial() -> void:
	if not is_inside_tree():
		return
	var baliza_ini := _obtener_baliza_cercana()
	if baliza_ini != Vector3.ZERO or _tiene_baliza_en_escena():
		global_position = baliza_ini
		_punto_inicio = baliza_ini
		velocity = Vector3.ZERO
		avance = Vector3.ZERO
		empuje = Vector3.ZERO


func _tiene_baliza_en_escena() -> bool:
	for b in get_tree().get_nodes_in_group("balizas"):
		if b is Node3D and is_instance_valid(b):
			return true
	for b in get_tree().get_nodes_in_group("zona_segura"):
		if b is Node3D and is_instance_valid(b):
			return true
	return false


## SOLO para la colocacion inicial al empezar el nivel. Para reaparecer se usa
## _obtener_punto_reaparicion(), que solo considera balizas ya activadas.
func _obtener_baliza_cercana() -> Vector3:
	var balizas := get_tree().get_nodes_in_group("balizas")
	balizas.append_array(get_tree().get_nodes_in_group("zona_segura"))
	var mejor_pos := posicion_respaldo
	var mejor_dist := INF
	for b in balizas:
		if b is Node3D and is_instance_valid(b):
			var pos_b: Vector3 = b.global_position + Vector3(0.0, 0.5, 0.0)
			if b.has_method("obtener_punto_reaparicion"):
				pos_b = b.obtener_punto_reaparicion()
			var dist := global_position.distance_to(pos_b)
			if dist < mejor_dist:
				mejor_dist = dist
				mejor_pos = pos_b
	return mejor_pos


func _preparar_destello_blanco() -> void:
	_mat_destello = StandardMaterial3D.new()
	_mat_destello.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_mat_destello.emission_enabled = true
	_mat_destello.emission = Color(1.0, 1.0, 1.0, 1.0)
	_mat_destello.emission_energy_multiplier = energia_destello_inicial
	_mat_destello.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _aplicar_destello_blanco(activo: bool) -> void:
	if not has_node("Modelo"):
		return
	$Modelo.visible = true
	if activo and _mat_destello:
		_mat_destello.emission_energy_multiplier = energia_destello_inicial
	for mesh_inst in _buscar_meshes($Modelo):
		if activo:
			mesh_inst.material_override = _mat_destello
		else:
			if mesh_inst.material_override == _mat_destello:
				mesh_inst.material_override = null


func _buscar_meshes(nodo: Node) -> Array[MeshInstance3D]:
	var lista: Array[MeshInstance3D] = []
	for hijo in nodo.get_children():
		if hijo is MeshInstance3D:
			lista.append(hijo)
		lista.append_array(_buscar_meshes(hijo))
	return lista


func _physics_process(delta):
	if not is_inside_tree():
		return

	if _muerto_definitivo:
		empuje = empuje.move_toward(Vector3.ZERO, 15.0 * delta)
		velocity.x = empuje.x
		velocity.z = empuje.z
		if not is_on_floor():
			velocity.y -= gravedad * delta
		elif velocity.y < 0.0:
			velocity.y = 0.0
		move_and_slide()
		estado = Estado.MUERTO
		ruido = 0.0
		return

	if _muriendo:
		_fase_dano += delta * frecuencia_titileo_dano
		empuje = empuje.move_toward(Vector3.ZERO, 14.0 * delta)
		if empuje.length() < 0.2 and not _emitio_repelido:
			_emitio_repelido = true
			repelido_terminado.emit()
		velocity.x = empuje.x
		velocity.z = empuje.z
		if not is_on_floor():
			velocity.y -= gravedad * delta
		elif velocity.y < 0.0:
			velocity.y = 0.0
		move_and_slide()

		if has_node("Modelo"):
			var f := clampf(_t_muerte_restante / maxf(duracion_muerte_video, 0.01), 0.0, 1.0)
			var onda := sin(_fase_dano)
			$Modelo.visible = onda > -0.35
			if _mat_destello:
				var pulso := 0.5 + 0.5 * absf(onda)
				_mat_destello.emission_energy_multiplier = lerpf(1.2, energia_destello_inicial, f) * pulso

		estado = Estado.MUERTO
		ruido = RUIDO[estado]
		_prueba()
		return

	# Cayo al vacio: cuenta como muerte (aunque este invulnerable).
	if global_position.y < limite_caida:
		invulnerable = 0.0
		morir(Vector3.ZERO)
		return

	invulnerable = maxf(0.0, invulnerable - delta)
	if has_node("Modelo") and invulnerable > 0.0:
		$Modelo.visible = int(invulnerable * 10.0) % 2 == 0
	elif has_node("Modelo"):
		$Modelo.visible = true

	_actualizar_daga(delta)

	# --- Gravedad y salto (con margen al caer y sin arrastre de piso) ------
	if is_on_floor():
		_t_desde_suelo = 0.0
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		_t_desde_suelo += delta
		velocity.y -= gravedad * delta

	var puede_saltar := is_on_floor() or (_t_desde_suelo <= margen_salto_caida and velocity.y > -12.0)
	if control_activo and puede_saltar and Input.is_action_just_pressed("saltar"):
		_t_desde_suelo = margen_salto_caida + 1.0
		velocity.y = sqrt(2.0 * gravedad * altura_salto)
		salto_iniciado.emit(elixir_activo)
		if audio_salto and audio_salto.stream:
			audio_salto.play()

	# --- Movimiento en X y Z con Cámara, Correr, Arranque y Frenado --------
	var entrada = Input.get_vector("move_left", "move_right", "move_up", "move_down") if control_activo else Vector2.ZERO

	var giro_cam = camara.global_rotation.y if camara else 0.0
	var direction = Vector3(entrada.x, 0.0, entrada.y).rotated(Vector3.UP, giro_cam).normalized()

	var corre = control_activo and Input.is_action_pressed("correr")
	var speed = speed_correr if corre else speed_caminar

	var objetivo = direction * speed * multiplicador
	var paso = (speed / tiempo_arranque) * delta

	avance = avance.move_toward(objetivo, paso)

	velocity.x = avance.x + empuje.x
	velocity.z = avance.z + empuje.z

	# --- Rotación suave hacia donde camina según la cámara -------------------
	if direction.length() > 0:
		var angulo_objetivo = atan2(-direction.x, -direction.z)
		rotation.y = lerp_angle(rotation.y, angulo_objetivo, 14.0 * delta)

	# --- Control rítmico de pasos al caminar o correr ------------------------
	if is_on_floor() and direction.length() > 0:
		_tiempo_paso += delta
		var intervalo_actual = intervalo_correr if corre else intervalo_caminar
		if _tiempo_paso >= intervalo_actual:
			_tiempo_paso = 0.0
			if audio_pasos and audio_pasos.stream:
				audio_pasos.play()
	else:
		_tiempo_paso = intervalo_caminar

	move_and_slide()
	var antes = estado
	estado = elegir_estado()
	ruido = RUIDO[estado]
	if estado != antes or accion != _ultima_accion:
		print("estado ", Estado.keys()[estado], " · ruido ", ruido, " m")
		animar()
	elif anim and not anim.is_playing() and anim.current_animation != "":
		anim.speed_scale = 1.0
		anim.play()
	_prueba()


func golpear(desde: Vector3) -> void:
	golpeado.emit()
	morir(desde)


func quitar_vida(desde: Vector3 = Vector3.ZERO) -> void:
	morir(desde)


func perder_vida(desde: Vector3 = Vector3.ZERO) -> void:
	morir(desde)


func recibir_daño(_cantidad: float = 1.0, desde: Vector3 = Vector3.ZERO) -> void:
	golpeado.emit()
	morir(desde)


## Punto de reaparicion: SOLO la ultima baliza que el jugador activo.
## Si todavia no activo ninguna, vuelve al punto de inicio del nivel.
func _obtener_punto_reaparicion() -> Vector3:
	var baliza := get_tree().get_first_node_in_group(GRUPO_BALIZA_ACTIVA)
	if baliza != null and is_instance_valid(baliza) and baliza.has_method("obtener_punto_reaparicion"):
		return baliza.obtener_punto_reaparicion()
	return _punto_inicio


## Suma vidas (sin pasar de vidas_iniciales). Devuelve true si recupero vida.
func recuperar_vida(cantidad: int = 1) -> bool:
	if cantidad <= 0 or _muriendo or _muerto_definitivo:
		return false
	if vidas >= vidas_iniciales:
		return false
	vidas = mini(vidas + cantidad, vidas_iniciales)
	var nodo_vidas := _obtener_nodo_vidas()
	if nodo_vidas != null:
		if "vidas" in nodo_vidas:
			nodo_vidas.vidas = vidas
		if nodo_vidas.has_signal("vida_perdida"):
			nodo_vidas.emit_signal("vida_perdida", vidas)
	_notificar_hud_vidas()
	return true


func morir(desde: Vector3 = Vector3.ZERO) -> void:
	if _muerto_definitivo or _muriendo or invulnerable > 0.0 or not is_inside_tree():
		return
	_muriendo = true
	_emitio_repelido = false
	_id_muerte += 1
	var token_actual := _id_muerte
	_t_muerte_restante = duracion_muerte_video
	_fase_dano = 0.0

	vidas = maxi(0, vidas - 1)
	var nodo_vidas := _obtener_nodo_vidas()
	if nodo_vidas != null:
		if "vidas" in nodo_vidas:
			nodo_vidas.vidas = vidas
		if nodo_vidas.has_signal("vida_perdida"):
			nodo_vidas.emit_signal("vida_perdida", vidas)
	_notificar_hud_vidas()

	control_activo = false
	multiplicador = 0.0
	avance = Vector3.ZERO
	accion = ""
	estado = Estado.MUERTO
	ruido = RUIDO[estado]

	collision_layer = 0
	collision_mask = _mascara_original

	var dir_atras := Vector3.ZERO
	if desde != Vector3.ZERO:
		dir_atras = Vector3(global_position.x - desde.x, 0.0, global_position.z - desde.z)
	if dir_atras.length_squared() < 0.001:
		dir_atras = -global_transform.basis.z
	dir_atras = dir_atras.normalized()

	empuje = dir_atras * fuerza_lanzar_atras
	velocity = Vector3(empuje.x, impulso_lanzar_arriba, empuje.z)

	_aplicar_destello_blanco(true)
	if audio_muerte and audio_muerte.stream:
		audio_muerte.play()
	_cerrar_pantalla_muerte()
	animar()
	_resolver_muerte_video(token_actual)


func _resolver_muerte_video(token_actual: int) -> void:
	var paso := 0.04
	while _t_muerte_restante > 0.0:
		if not is_inside_tree() or token_actual != _id_muerte or not _muriendo:
			return
		var espera_t := minf(paso, _t_muerte_restante)
		await get_tree().create_timer(espera_t).timeout
		_t_muerte_restante = maxf(0.0, _t_muerte_restante - espera_t)

	if not is_inside_tree() or token_actual != _id_muerte or not _muriendo:
		return

	_aplicar_destello_blanco(false)
	if not _emitio_repelido:
		_emitio_repelido = true
		repelido_terminado.emit()

	if vidas > 0:
		_reaparecer_en_baliza()
	else:
		_muriendo = false
		_muerto_definitivo = true
		control_activo = false
		multiplicador = 0.0
		avance = Vector3.ZERO
		if has_node("Modelo"):
			$Modelo.visible = false
		_notificar_derrota()
		_desvanecer_pantalla_derrota()
		murio.emit()


func _reaparecer_en_baliza() -> void:
	var destino_respawn := _obtener_punto_reaparicion()
	_muriendo = false
	_t_muerte_restante = 0.0
	_fase_dano = 0.0
	global_position = destino_respawn
	velocity = Vector3.ZERO
	avance = Vector3.ZERO
	empuje = Vector3.ZERO
	accion = ""
	multiplicador = 1.0
	control_activo = true
	collision_layer = _capa_original
	collision_mask = _mascara_original
	invulnerable = tiempo_invulnerable_respawn
	_t_desde_suelo = 0.0

	_aplicar_destello_blanco(false)
	if has_node("Modelo"):
		$Modelo.visible = true

	estado = elegir_estado()
	ruido = RUIDO[estado]
	animar()
	_abrir_pantalla_muerte()
	reaparecio_en_baliza.emit(destino_respawn)


# ---------------------------------------------------------------------------
# PANTALLA DE MUERTE: se cierra como un circulo de pelicula (rojo -> negro).
# ---------------------------------------------------------------------------
const SHADER_CIERRE := """
shader_type canvas_item;
uniform float cierre : hint_range(0.0, 1.0) = 0.0;
uniform vec4 rojo : source_color = vec4(0.62, 0.0, 0.04, 1.0);

void fragment() {
	float aspecto = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 uv = UV - vec2(0.5);
	uv.x *= aspecto;
	float d = length(uv);
	float max_r = length(vec2(0.5 * aspecto, 0.5));
	float borde = 0.07;
	float r = (max_r + borde + 0.05) * (1.0 - cierre);
	float fuera = smoothstep(r - borde, r, d);
	float aparece = smoothstep(0.0, 0.15, cierre);
	float halo = smoothstep(r - 0.45, r, d) * (1.0 - fuera) * aparece;
	float tinte = 0.38 * cierre;
	float a = max(tinte, halo * 0.85);
	a = mix(a, 1.0, fuera);
	vec3 color = mix(rojo.rgb, vec3(0.0), fuera);
	COLOR = vec4(color, a);
}
"""


func _crear_pantalla_muerte() -> void:
	if _velo_muerte != null and is_instance_valid(_velo_muerte):
		return
	_capa_muerte = CanvasLayer.new()
	_capa_muerte.name = "CapaMuerte"
	_capa_muerte.layer = 25
	_capa_muerte.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_capa_muerte)

	var sh := Shader.new()
	sh.code = SHADER_CIERRE
	_mat_cierre = ShaderMaterial.new()
	_mat_cierre.shader = sh
	_mat_cierre.set_shader_parameter("rojo", color_rojo_muerte)
	_mat_cierre.set_shader_parameter("cierre", 0.0)

	_velo_muerte = ColorRect.new()
	_velo_muerte.name = "VeloMuerte"
	_velo_muerte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_velo_muerte.set_anchors_preset(Control.PRESET_FULL_RECT)
	_velo_muerte.material = _mat_cierre
	_velo_muerte.visible = false
	_capa_muerte.add_child(_velo_muerte)


func _animar_cierre(desde: float, hasta: float, duracion: float) -> void:
	if _tween_cierre and _tween_cierre.is_valid():
		_tween_cierre.kill()
	_tween_cierre = _velo_muerte.create_tween()
	_tween_cierre.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween_cierre.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween_cierre.tween_method(_poner_cierre, desde, hasta, maxf(duracion, 0.01))


func _poner_cierre(valor: float) -> void:
	if _mat_cierre:
		_mat_cierre.set_shader_parameter("cierre", valor)


func _cerrar_pantalla_muerte() -> void:
	_crear_pantalla_muerte()
	_velo_muerte.modulate.a = 1.0
	_poner_cierre(0.0)
	_velo_muerte.visible = true
	_animar_cierre(0.0, 1.0, minf(duracion_cierre_pantalla, duracion_muerte_video))


func _abrir_pantalla_muerte() -> void:
	if _velo_muerte == null or not is_instance_valid(_velo_muerte):
		return
	_animar_cierre(1.0, 0.0, duracion_abrir_pantalla)
	_tween_cierre.finished.connect(func():
		if is_instance_valid(_velo_muerte):
			_velo_muerte.visible = false)


## Sin vidas: la pantalla negra se desvanece para dejar ver la pantalla de derrota.
func _desvanecer_pantalla_derrota() -> void:
	if _velo_muerte == null or not is_instance_valid(_velo_muerte):
		return
	if _tween_cierre and _tween_cierre.is_valid():
		_tween_cierre.kill()
	_tween_cierre = _velo_muerte.create_tween()
	_tween_cierre.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween_cierre.tween_property(_velo_muerte, "modulate:a", 0.0, 0.6)
	_tween_cierre.finished.connect(func():
		if is_instance_valid(_velo_muerte):
			_velo_muerte.visible = false)


func elegir_estado():
	if _muriendo or _muerto_definitivo:
		return Estado.MUERTO
	if not is_on_floor():
		return Estado.AIRE
	var rapidez = Vector2(velocity.x, velocity.z).length()
	if rapidez < 0.1:
		return Estado.QUIETO
	if rapidez > speed_caminar + 0.1:
		return Estado.CORRER
	return Estado.CAMINAR


func animar():
	var animacion_deseada = ""

	if accion != "":
		animacion_deseada = accion
	else:
		match estado:
			Estado.QUIETO:
				animacion_deseada = "Idle"
			Estado.CAMINAR:
				animacion_deseada = "Walk"
			Estado.CORRER:
				animacion_deseada = "Run"
			Estado.AIRE:
				animacion_deseada = "Roll"
			Estado.MUERTO:
				animacion_deseada = "Idle"

	_ultima_accion = accion
	if anim and animacion_deseada != "":
		anim.speed_scale = 1.0
		if anim.current_animation != animacion_deseada or not anim.is_playing():
			anim.play(animacion_deseada)


# ---------------------------------------------------------------------------
# PRUEBAS AUTOMÁTICAS. No hace falta entender esta parte: en el Inspector del
# Personaje elijan "Prueba" (y, si la prueba usa una acción, escriban su nombre
# en "Accion Prueba"). Con F5 el personaje se mueve solo y escribe los números
# en el panel Output. La última línea de _physics_process() es _prueba().
# ---------------------------------------------------------------------------
@export_enum("Ninguna", "Avanzar 60 cuadros", "Avanzar 60 y soltar", "Avanzar y la acción desde el cuadro 30", "Mantener la acción 2 s", "Avanzar con la acción 60 cuadros", "Diagonal W+D 60 cuadros") var prueba = 0
@export var accion_prueba = ""
var _cuadro = 0
var _termino = false
var _y_max = 0.0
var _cuadro_max = 0


func _prueba():
	if prueba == 0 or _termino:
		return
	_cuadro += 1
	var avanzar = "move_right"
	var lado = "move_up"
	if _cuadro == 1:
		if prueba <= 3 or prueba == 5:
			_apretar(avanzar)
		if prueba == 4 or prueba == 5:
			_apretar(accion_prueba)
		if prueba == 6:
			_apretar(avanzar)
			_apretar(lado)
		return
	var n = _cuadro - 1
	if prueba == 3 and n == 30:
		_apretar(accion_prueba)
	if prueba == 2 and n == 60:
		Input.action_release(avanzar)
	var marcas = []
	if prueba == 1 or prueba == 5:
		marcas = [1, 2, 3, 5, 10, 15, 20, 30, 60]
	elif prueba == 2:
		marcas = [59, 60, 61, 62, 63, 65, 70, 80, 90]
	elif prueba == 3:
		marcas = [29, 30, 31, 32, 33, 35, 40, 45, 50, 60, 75, 90]
	elif prueba == 6:
		marcas = [1, 30, 60]
	else:
		marcas = [1, 15, 30, 45, 60, 75, 90, 105, 120, 135, 150]
	if n in marcas:
		print("[prueba] cuadro ", n, ": ", _resumen())
	_cambios(n)
	if global_position.y > _y_max + 0.0001:
		_y_max = global_position.y
		_cuadro_max = n
	if n == marcas[-1]:
		Input.action_release(avanzar)
		Input.action_release(lado)
		_soltar(accion_prueba)
		_termino = true
		if _y_max > 0.01:
			print("[prueba] altura máxima ", snappedf(_y_max, 0.01), " en el cuadro ", _cuadro_max)


func _resumen():
	var t = "posición " + str(global_position.snappedf(0.01))
	t += " · rapidez " + str(snappedf(avance.length(), 0.01))
	t += " · y " + str(snappedf(global_position.y, 0.01))
	t += " · animación " + str(anim.current_animation)
	for nodo in _con_estado():
		t += " · " + str(nodo.name) + ".estado " + _nombre(nodo)
	return t


# Escribe el cuadro exacto en el que cambia cualquier variable "estado".
var _antes = {}


func _cambios(n):
	for nodo in _con_estado():
		var e = _nombre(nodo)
		if _antes.has(nodo) and _antes[nodo] != e:
			print("[prueba] cuadro ", n, ": ", nodo.name, ".estado cambia a ", e)
		_antes[nodo] = e


func _con_estado():
	var lista = []
	for nodo in [self] + get_children() + get_tree().get_nodes_in_group("probar"):
		if nodo.get_script() != null and "estado" in nodo:
			lista.append(nodo)
	return lista


func _nombre(nodo):
	var nombres = nodo.get_script().get_script_constant_map().get("Estado", {})
	for k in nombres:
		if nombres[k] == nodo.estado:
			return k
	return str(nodo.estado)


func _apretar(a):
	if a == "":
		print("[prueba] escriban el nombre de la acción en 'Accion Prueba'")
	elif not InputMap.has_action(a):
		print("[prueba] falta la acción '", a, "' en el Input Map")
	else:
		Input.action_press(a)


func _soltar(a):
	if a != "" and InputMap.has_action(a):
		Input.action_release(a)


# ---------------------------------------------------------------------------
# DAGA: F o clic izquierdo. Rompe lo que esté en el grupo "rompible"
# (cajas que pueden esconder un elixir).
# ---------------------------------------------------------------------------
@export_group("Daga")
@export var alcance_daga: float = 2.4
@export var duracion_ataque: float = 0.42
@export var momento_golpe: float = 0.14
var _t_ataque := -1.0
var _golpeo := false
var _combo := false

func _preparar_input_daga() -> void:
	if not InputMap.has_action("atacar"):
		InputMap.add_action("atacar")
		var k := InputEventKey.new()
		k.physical_keycode = KEY_F
		InputMap.action_add_event("atacar", k)
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("atacar", m)


func _actualizar_daga(delta: float) -> void:
	if _t_ataque < 0.0:
		if control_activo and Input.is_action_just_pressed("atacar"):
			iniciar_ataque()
		return
	_t_ataque += delta
	if not _golpeo and _t_ataque >= momento_golpe:
		_golpeo = true
		_golpe_daga()
	if _t_ataque >= duracion_ataque:
		_t_ataque = -1.0
		accion = ""


func iniciar_ataque() -> void:
	if _t_ataque >= 0.0 or _muriendo or _muerto_definitivo:
		return
	_t_ataque = 0.0
	_golpeo = false
	_combo = not _combo
	var nombre := "Dagger_Attack2" if _combo else "Dagger_Attack"
	accion = nombre if (anim and anim.has_animation(nombre)) else ""
	if anim and accion != "":
		anim.speed_scale = maxf(0.5, anim.get_animation(nombre).length / duracion_ataque)
		anim.play(nombre)
		_ultima_accion = accion


func _golpe_daga() -> void:
	var frente := -global_transform.basis.z
	frente.y = 0.0
	frente = frente.normalized()
	var centro := global_position + frente * (alcance_daga * 0.5) + Vector3(0, 0.9, 0)
	for n in get_tree().get_nodes_in_group("rompible"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var c: Vector3 = (n as Node3D).global_position + Vector3(0, 0.65, 0)
		var d := c - (global_position + Vector3(0, 0.9, 0))
		var plano := Vector2(d.x, d.z)
		if plano.length() <= alcance_daga + 0.6 and absf(d.y) <= 1.8:
			var cos_ang := 1.0 if plano.length() < 0.8 else frente.dot(Vector3(d.x, 0, d.z).normalized())
			if cos_ang > 0.25 and n.has_method("golpeada"):
				n.call("golpeada", global_position)


func _aviso_daga() -> void:
	if get_tree().get_nodes_in_group("rompible").is_empty():
		return
	var capa := CanvasLayer.new()
	capa.layer = 20
	var l := Label.new()
	l.text = "F / clic: daga — rompe las cajas, una esconde el elixir"
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(1, 0.8, 0.3))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	l.position = Vector2(24, 80)
	capa.add_child(l)
	add_child(capa)
	await get_tree().create_timer(9.0).timeout
	if is_instance_valid(capa):
		capa.queue_free()
