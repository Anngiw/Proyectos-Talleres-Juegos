extends AnimatableBody3D
## Plataforma que va y viene entre su posición inicial y (inicial + desplazamiento).
## Movimiento suave (acelera y frena en los extremos) para poder subirse con calma.

@export var desplazamiento: Vector3 = Vector3(0, 0, 8)
@export var periodo: float = 6.0
@export var fase: float = 0.0

var _origen: Vector3
var _t: float = 0.0


func _ready() -> void:
	sync_to_physics = true
	_origen = position
	_t = fase


func _physics_process(delta: float) -> void:
	_t += delta
	var s: float = 0.5 - 0.5 * cos(TAU * _t / maxf(periodo, 0.1))
	position = _origen + desplazamiento * s
