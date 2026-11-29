extends CanvasLayer

var juego = null

func _ready():
	juego = get_tree().get_first_node_in_group("juego")
	if juego != null:
		if juego.has_signal("pausa_cambiada") and not juego.pausa_cambiada.is_connected(_on_pausa):
			juego.pausa_cambiada.connect(_on_pausa)
		if juego.has_signal("terminado") and not juego.terminado.is_connected(_on_terminado):
			juego.terminado.connect(_on_terminado)

	if has_node("Panel/Centro/Caja/BotonContinuar") and juego != null:
		$Panel/Centro/Caja/BotonContinuar.pressed.connect(juego.reanudar)
	if has_node("Panel/Centro/Caja/BotonSiguiente") and juego != null:
		$Panel/Centro/Caja/BotonSiguiente.pressed.connect(juego.ir_al_siguiente_nivel)
	if has_node("Panel/Centro/Caja/BotonReiniciar") and juego != null:
		$Panel/Centro/Caja/BotonReiniciar.pressed.connect(juego.reiniciar)
	if has_node("Panel/Centro/Caja/BotonMenu") and juego != null:
		$Panel/Centro/Caja/BotonMenu.pressed.connect(juego.ir_al_menu)

func _on_pausa(activa: bool):
	if activa:
		mostrar("PAUSA", "El juego está detenido", Color("#00F5D4"), true)
	else:
		$Panel.visible = false

func _on_terminado(ganado: bool, motivo: String):
	if ganado:
		var tiene_siguiente := false
		if juego != null and "siguiente_nivel" in juego:
			tiene_siguiente = String(juego.siguiente_nivel) != ""
		mostrar("¡GANASTE!", motivo, Color("#FFB703"), false, tiene_siguiente)
	else:
		mostrar("PERDISTE", motivo, Color("#D90429"), false)

# Alias de compatibilidad
func mostrar_derrota(motivo: String = "Te quedaste sin vidas"):
	_on_terminado(false, motivo)

func derrota(motivo: String = "Te quedaste sin vidas"):
	_on_terminado(false, motivo)

func perder(motivo: String = "Te quedaste sin vidas"):
	_on_terminado(false, motivo)

func mostrar(titulo: String, mensaje: String, color: Color, con_continuar: bool, con_siguiente: bool = false):
	$Panel/Centro/Caja/Titulo.text = titulo
	$Panel/Centro/Caja/Titulo.add_theme_color_override("font_color", color)
	$Panel/Centro/Caja/Mensaje.text = mensaje
	$Panel/Centro/Caja/BotonContinuar.visible = con_continuar
	$Panel/Centro/Caja/BotonSiguiente.visible = con_siguiente
	$Panel.visible = true
	if con_continuar:
		$Panel/Centro/Caja/BotonContinuar.grab_focus()
	elif con_siguiente:
		$Panel/Centro/Caja/BotonSiguiente.grab_focus()
	else:
		$Panel/Centro/Caja/BotonReiniciar.grab_focus()
