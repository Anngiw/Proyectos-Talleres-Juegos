extends Area3D

signal activada(posicion)

## Radio (m) de la zona segura: lo que se ve en el suelo es lo que protege.
@export var radio: float = 4.0

const COLOR_ACTIVO := Color("#00F5D4")
const GRUPO_ACTIVA := "baliza_activa"

## Texto del letrero sobre la baliza.
@export var texto_letrero: String = "ZONA SEGURA"

var esta_encendida := false

# Progreso que sobrevive a recargas de escena (morir y reiniciar el nivel).
static var _ultimo_punto = null  # Vector3 o null
static var _ultima_escena := ""

func _enter_tree():
	add_to_group("balizas")

func _ready():
	var forma := CylinderShape3D.new()
	forma.radius = radio
	forma.height = 2.0
	$CollisionShape3D.shape = forma
	var escala := Vector3(radio / 4.0, 1.0, radio / 4.0)
	$Letrero.text = texto_letrero
	if _ultimo_punto != null and get_tree().current_scene \
			and get_tree().current_scene.scene_file_path == _ultima_escena \
			and obtener_punto_reaparicion().distance_to(_ultimo_punto) < 0.05:
		encender()
		add_to_group(GRUPO_ACTIVA)
	$Zona.scale = escala
	$Aro.scale = escala
	body_entered.connect(_on_body_entered)

	var pulso := create_tween().set_loops()
	pulso.tween_property($Aro, "scale", escala * 1.04, 1.2)
	pulso.tween_property($Aro, "scale", escala, 1.2)

	# Nucleo flotante: gira y se mece suavemente.
	var nucleo := $Estructura/Nucleo as MeshInstance3D
	var giro := create_tween().set_loops()
	giro.tween_property(nucleo, "rotation:y", TAU, 6.0).from(0.0)
	var y0: float = nucleo.position.y
	var vaiven := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	vaiven.tween_property(nucleo, "position:y", y0 + 0.15, 1.5)
	vaiven.tween_property(nucleo, "position:y", y0 - 0.15, 1.5)

## Los enemigos preguntan esto: dentro de la zona dibujada no te persiguen.
func contiene(pos: Vector3) -> bool:
	var d := Vector2(global_position.x - pos.x, global_position.z - pos.z).length()
	return d <= radio and absf(global_position.y - pos.y) < 3.0

## Punto exacto donde el jugador aparece/reaparece en esta baliza.
func obtener_punto_reaparicion() -> Vector3:
	var marcador := get_node_or_null("PuntoRespawn") as Node3D
	if marcador:
		return marcador.global_position
	return global_position + Vector3(0.0, 0.4, 0.0)

## Ultima baliza activada en el nivel (o null si aun no se activo ninguna).
static func ultima_activada(arbol: SceneTree) -> Node3D:
	return arbol.get_first_node_in_group(GRUPO_ACTIVA) as Node3D

## Punto donde debe reaparecer el jugador: SOLO la ultima baliza que activo.
## Devuelve null si todavia no activo ninguna (usar el spawn inicial).
static func obtener_ultimo_punto(arbol: SceneTree):
	var viva := ultima_activada(arbol)
	if viva and viva.has_method("obtener_punto_reaparicion"):
		return viva.obtener_punto_reaparicion()
	if _ultimo_punto != null and arbol.current_scene \
			and arbol.current_scene.scene_file_path == _ultima_escena:
		return _ultimo_punto
	return null

## Borra el progreso (usar al empezar una partida nueva).
static func reiniciar_progreso() -> void:
	_ultimo_punto = null
	_ultima_escena = ""

func _on_body_entered(cuerpo):
	if not cuerpo.is_in_group("jugador"):
		return
	encender()
	_registrar_como_ultima(cuerpo)
	activada.emit(obtener_punto_reaparicion())

func _registrar_como_ultima(cuerpo: Node) -> void:
	for otra in get_tree().get_nodes_in_group(GRUPO_ACTIVA):
		if otra != self:
			otra.remove_from_group(GRUPO_ACTIVA)
	add_to_group(GRUPO_ACTIVA)
	cuerpo.set_meta("ultima_baliza", self)
	_ultimo_punto = obtener_punto_reaparicion()
	_ultima_escena = get_tree().current_scene.scene_file_path if get_tree().current_scene else ""

func encender():
	esta_encendida = true
	var obelisco := $Estructura/Obelisco as MeshInstance3D
	var punta := $Estructura/Punta as MeshInstance3D
	var nucleo := $Estructura/Nucleo as MeshInstance3D
	var haz_mesh := $Haz as MeshInstance3D
	var zona_mesh := $Zona as MeshInstance3D
	var luz := $Luz as OmniLight3D

	var piedra_viva := StandardMaterial3D.new()
	piedra_viva.albedo_color = Color(0.1, 0.35, 0.33)
	piedra_viva.metallic = 0.3
	piedra_viva.roughness = 0.4
	piedra_viva.emission_enabled = true
	piedra_viva.emission = COLOR_ACTIVO
	piedra_viva.emission_energy_multiplier = 1.2
	obelisco.material_override = piedra_viva
	punta.material_override = piedra_viva

	var cristal := StandardMaterial3D.new()
	cristal.albedo_color = COLOR_ACTIVO
	cristal.emission_enabled = true
	cristal.emission = COLOR_ACTIVO
	cristal.emission_energy_multiplier = 3.0
	nucleo.material_override = cristal

	var haz := StandardMaterial3D.new()
	haz.albedo_color = Color(0, 0.9608, 0.8314, 0.8)
	haz.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haz.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haz_mesh.material_override = haz

	var zona := StandardMaterial3D.new()
	zona.albedo_color = Color(0, 0.9608, 0.8314, 0.32)
	zona.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	zona.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	zona_mesh.material_override = zona

	luz.light_energy = 2.0
