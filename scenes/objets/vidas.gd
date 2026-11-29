extends Node

signal vida_perdida(restantes)
signal sin_vidas

@export var vidas = 3
@export var retraso = 1.2
@export var invulnerable = 3.0

var punto = Vector3.ZERO
var reloj = 0.0
var muriendo = false
var jugador = null
var cazadores = []

func _enter_tree():
	add_to_group("vidas")

func _ready():
	jugador = get_tree().get_first_node_in_group("jugador")
	if jugador != null:
		punto = jugador.global_position

	for nodo in get_parent().get_children():
		if "rango_vision" in nodo:
			cazadores.append(nodo)

	var balizas = get_tree().get_nodes_in_group("balizas")
	for b in balizas:
		if b.has_signal("activada") and not b.activada.is_connected(_on_baliza):
			b.activada.connect(_on_baliza)

	if balizas.size() > 0:
		punto = balizas[0].global_position + Vector3.UP * 0.2
		if balizas[0].has_method("encender"):
			balizas[0].encender()

func _on_baliza(posicion: Vector3):
	punto = posicion + Vector3.UP * 0.2

func _physics_process(delta):
	reloj = maxf(reloj - delta, 0.0)
	if muriendo or reloj > 0.0:
		return
	for c in cazadores:
		if is_instance_valid(c) and "estado" in c and c.estado == c.Estado.ATACAR:
			registrar_golpe(c.global_position)
			return

func registrar_golpe(desde: Vector3 = Vector3.ZERO):
	if muriendo or reloj > 0.0 or vidas <= 0:
		return
	muriendo = true
	reloj = invulnerable
	vidas = maxi(vidas - 1, 0)
	vida_perdida.emit(vidas)

	if jugador != null and is_instance_valid(jugador) and jugador.has_method("aplicar_efecto_golpe"):
		jugador.call("aplicar_efecto_golpe", desde, vidas == 0)

	await get_tree().create_timer(retraso).timeout

	if vidas <= 0:
		muriendo = false
		sin_vidas.emit()
		return

	if jugador != null and is_instance_valid(jugador):
		jugador.global_position = punto
		if "velocity" in jugador:
			jugador.velocity = Vector3.ZERO
		if "avance" in jugador:
			jugador.avance = Vector3.ZERO
		if "empuje" in jugador:
			jugador.empuje = Vector3.ZERO
		if "invulnerable" in jugador:
			jugador.invulnerable = invulnerable
		if jugador.has_method("finalizar_golpe_y_animar"):
			jugador.call("finalizar_golpe_y_animar")

	for c in cazadores:
		if is_instance_valid(c) and "puntos" in c and c.puntos.size() > 0:
			if c.global_position.distance_to(punto) < 15.0:
				c.global_position = c.puntos[0]
				c.estado = c.Estado.PATRULLAR
				if "busca" in c:
					c.busca = 0.0

	muriendo = false
