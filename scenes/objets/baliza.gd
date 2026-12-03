extends Area3D

signal activada(posicion)

## Radio (m) de la zona segura: lo que se ve en el suelo es lo que protege.
@export var radio: float = 4.0

func _enter_tree():
	add_to_group("balizas")

func _ready():
	var forma := CylinderShape3D.new()
	forma.radius = radio
	forma.height = 2.0
	$CollisionShape3D.shape = forma
	$Zona.scale = Vector3(radio / 4.0, 1.0, radio / 4.0)
	$Aro.scale = Vector3(radio / 4.0, 1.0, radio / 4.0)
	body_entered.connect(_on_body_entered)
	var pulso := create_tween().set_loops()
	pulso.tween_property($Aro, "scale", Vector3(radio / 4.0, 1.0, radio / 4.0) * 1.04, 1.2)
	pulso.tween_property($Aro, "scale", Vector3(radio / 4.0, 1.0, radio / 4.0), 1.2)

## Los enemigos preguntan esto: dentro de la zona dibujada no te persiguen.
func contiene(pos: Vector3) -> bool:
	var d := Vector2(global_position.x - pos.x, global_position.z - pos.z).length()
	return d <= radio and absf(global_position.y - pos.y) < 3.0

func _on_body_entered(cuerpo):
	if not cuerpo.is_in_group("jugador"):
		return
	encender()
	activada.emit(global_position)

func encender():
	var base = StandardMaterial3D.new()
	base.albedo_color = Color("#00F5D4")
	base.emission_enabled = true
	base.emission = Color("#00F5D4")
	$Modelo.material_override = base
	var haz = StandardMaterial3D.new()
	haz.albedo_color = Color(0, 0.9608, 0.8314, 0.8)
	haz.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haz.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	$Haz.material_override = haz
	var zona = StandardMaterial3D.new()
	zona.albedo_color = Color(0, 0.9608, 0.8314, 0.32)
	zona.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	zona.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	$Zona.material_override = zona
	$Luz.light_energy = 2.0
