extends Area3D

@export var cantidad_vidas: int = 1
@export var velocidad_giro: float = 3.0
@export var amplitud_flotacion: float = 0.08

var _base_pos := Vector3.ZERO
var _tiene_base := false
var _tiempo := 0.0
var _recogido := false


func _ready() -> void:
	monitoring = true
	monitorable = true
	if not _tiene_base:
		_base_pos = global_position
		_tiene_base = true
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func fijar_en_suelo(pos: Vector3) -> void:
	_base_pos = pos
	_tiene_base = true
	global_position = pos


func _physics_process(delta: float) -> void:
	if _recogido:
		return
	_tiempo += delta
	rotation.y += velocidad_giro * delta
	if _tiene_base:
		global_position = Vector3(
			_base_pos.x,
			_base_pos.y + sin(_tiempo * 4.0) * amplitud_flotacion,
			_base_pos.z
		)


func _on_body_entered(body: Node) -> void:
	if _recogido or body == null or not is_instance_valid(body):
		return
	if not body.is_in_group("jugador"):
		return

	if body.has_method("recuperar_vida"):
		var recupero: bool = body.call("recuperar_vida", cantidad_vidas)
		if recupero:
			_recogido = true
			queue_free()
