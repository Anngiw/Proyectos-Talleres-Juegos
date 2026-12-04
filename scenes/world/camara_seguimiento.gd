extends Camera3D

@export var objetivo: Node3D
@export var distancia: float = 6.0
@export var distancia_minima: float = 1.2
@export var altura_inicial: float = 2.5
@export var sensibilidad_mouse: float = 0.0065
@export var invertir_x: bool = false
@export var invertir_y: bool = false

@export_group("Suavizado")
@export var suavizado_posicion: float = 11.0
@export var suavizado_rotacion: float = 24.0
@export var suavizado_mirada: float = 16.0

@export var margen_colision: float = 0.25
@export_flags_3d_physics var mascara_colision: int = 1

var yaw: float = 0.0
var pitch: float = 0.35 # inclinación inicial hacia abajo

const PITCH_MIN: float = -0.6
const PITCH_MAX: float = 1.3

var _yaw_objetivo: float = 0.0
var _pitch_objetivo: float = 0.35
var _foco_actual: Vector3 = Vector3.ZERO
var _listo: bool = false


func _ready() -> void:
	top_level = true
	_yaw_objetivo = yaw
	_pitch_objetivo = pitch
	# Captura el cursor al iniciar el juego para la vista 360
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if objetivo:
		_foco_actual = objetivo.global_position + Vector3(0.0, 1.0, 0.0)
		global_position = _evitar_colision(objetivo.global_position + _calcular_offset())
		look_at(_foco_actual, Vector3.UP)
		_listo = true


# Control con ESC para liberar/capturar el cursor
func _unhandled_input(event: InputEvent) -> void:
	if Input.is_action_just_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and event is InputEventMouseMotion:
		var dx: float = float(event.relative.x) * sensibilidad_mouse
		var dy: float = float(event.relative.y) * sensibilidad_mouse
		_yaw_objetivo += dx if invertir_x else -dx
		_pitch_objetivo += dy if invertir_y else -dy
		_pitch_objetivo = clampf(_pitch_objetivo, PITCH_MIN, PITCH_MAX)


func _physics_process(delta: float) -> void:
	if not objetivo or not is_instance_valid(objetivo):
		return

	var k_rot := 1.0 - exp(-maxf(suavizado_rotacion, 0.1) * delta)
	yaw = lerpf(yaw, _yaw_objetivo, k_rot)
	pitch = lerpf(pitch, _pitch_objetivo, k_rot)

	var destino := objetivo.global_position + _calcular_offset()
	destino = _evitar_colision(destino)

	var k_pos := 1.0 - exp(-maxf(suavizado_posicion, 0.1) * delta)
	global_position = global_position.lerp(destino, k_pos)

	var foco_objetivo := objetivo.global_position + Vector3(0.0, 1.0, 0.0)
	if not _listo:
		_foco_actual = foco_objetivo
		_listo = true
	else:
		var k_mirada := 1.0 - exp(-maxf(suavizado_mirada, 0.1) * delta)
		_foco_actual = _foco_actual.lerp(foco_objetivo, k_mirada)

	if global_position.distance_to(_foco_actual) > 0.01:
		look_at(_foco_actual, Vector3.UP)


func _calcular_offset() -> Vector3:
	var dist := maxf(distancia, distancia_minima)
	return Vector3(
		sin(yaw) * cos(pitch) * dist,
		sin(pitch) * dist + altura_inicial,
		cos(yaw) * cos(pitch) * dist
	)


func _evitar_colision(destino: Vector3) -> Vector3:
	var origen := objetivo.global_position + Vector3(0.0, 1.2, 0.0)
	var direccion := destino - origen
	var largo := direccion.length()
	if largo <= 0.001:
		return origen

	var consulta := PhysicsRayQueryParameters3D.create(origen, destino, mascara_colision)
	consulta.exclude = [self, objetivo]
	if objetivo is CollisionObject3D:
		consulta.exclude.append(objetivo.get_rid())

	var golpe := get_world_3d().direct_space_state.intersect_ray(consulta)
	var resultado := destino

	if not golpe.is_empty():
		var dist_golpe: float = origen.distance_to(golpe.position)
		var dist_segura: float = maxf(dist_golpe - margen_colision, distancia_minima)
		resultado = origen + (direccion / largo) * dist_segura

	# Evita quedar por debajo del piso
	if resultado.y < 0.2:
		resultado.y = 0.2

	return resultado
