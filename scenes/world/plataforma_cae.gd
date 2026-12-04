extends AnimatableBody3D
## Plataforma frágil: al pisarla tiembla, se desploma con margen para saltar y reaparece.

@export var espera: float = 0.65
@export var caida: float = 1.45
@export var distancia_caida: float = 11.0
@export var reaparicion: float = 3.5

var _origen: Vector3
var _t: float = 0.0
var _fase: int = 0   # 0 quieta, 1 temblando, 2 cayendo, 3 oculta
var _col: CollisionShape3D
var _visual: Node3D


func _ready() -> void:
	sync_to_physics = false
	_origen = position
	for h in get_children():
		if h is CollisionShape3D:
			_col = h
	_visual = get_node_or_null("Visual") as Node3D
	var sensor: Area3D = get_node_or_null("Sensor") as Area3D
	if sensor and not sensor.body_entered.is_connected(_on_entra):
		sensor.body_entered.connect(_on_entra)


func _on_entra(cuerpo: Node) -> void:
	if _fase == 0 and cuerpo and cuerpo.is_in_group("jugador"):
		_fase = 1
		_t = 0.0


func _physics_process(delta: float) -> void:
	match _fase:
		1:
			_t += delta
			var a: float = 0.04 + 0.08 * clampf(_t / maxf(espera, 0.01), 0.0, 1.0)
			position = _origen + Vector3(
				randf_range(-a, a),
				randf_range(-a, a) * 0.35,
				randf_range(-a, a)
			)
			if _t >= espera:
				_fase = 2
				_t = 0.0
				if _col:
					_col.disabled = true
		2:
			_t += delta
			var k: float = clampf(_t / maxf(caida, 0.01), 0.0, 1.0)
			position = _origen + Vector3(0.0, -distancia_caida * (k * k), 0.0)
			if _visual:
				_visual.rotation.x = 0.28 * k
			if _t >= caida:
				_fase = 3
				_t = 0.0
				visible = false
		3:
			_t += delta
			if _t >= reaparicion:
				position = _origen
				visible = true
				if _visual:
					_visual.rotation = Vector3.ZERO
				if _col:
					_col.disabled = false
				_fase = 0
