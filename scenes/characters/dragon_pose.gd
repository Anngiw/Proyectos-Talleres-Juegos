extends SkeletonModifier3D
## Aleteo procedural del dragón. Se aplica DESPUÉS de la animación del glTF.
## Las alas (Wing1..4) se mueven entre dos poses sacadas de la propia animación
## (alas extendidas <-> alas recogidas) con un desfase entre segmentos, de modo que
## la punta del ala va retrasada y el aleteo se ve orgánico (como el de un ave grande).
##   ala = 0   -> alas extendidas (planeo)
##   ala = 1   -> alas recogidas (pose pico de la animación)
##   ala < 0   -> alas levantadas por encima de la horizontal
##   ala > 1   -> alas muy pegadas al cuerpo (picada)

var fase: float = 0.0          # fase del aleteo (rad)
var ala_base: float = 0.0      # posición media del ala
var ala_amp: float = 0.0       # amplitud del aleteo
var escala: float = 2.1        # multiplica el ángulo de la animación (aleteo más amplio)
var retardo: float = 0.5       # desfase entre segmentos del ala (rad)
var cuello: float = 0.0        # cabeceo del cuello (rad)
var cabeza: float = 0.0        # cabeceo de la cabeza (rad)
var cola: float = 0.0          # barrido lateral de la cola (rad)

var _alas: Array = []
var _i_cuello: int = -1
var _i_cabeza: int = -1
var _colas: Array = []


func configurar(sk: Skeleton3D, anim: Animation) -> void:
	_alas.clear()
	_colas.clear()
	_i_cuello = sk.find_bone("Neck")
	_i_cabeza = sk.find_bone("Head")
	for n in ["Body2", "Body3", "Body4"]:
		var bc: int = sk.find_bone(n)
		if bc >= 0:
			_colas.append(bc)
	for lado in [".L", ".R"]:
		for seg in range(1, 5):
			var nombre: String = "Wing%d%s" % [seg, lado]
			var bi: int = sk.find_bone(nombre)
			var pista: int = _buscar_track(anim, nombre)
			if bi < 0 or pista < 0:
				continue
			var q0: Quaternion = anim.rotation_track_interpolate(pista, 0.0)
			var q_pico: Quaternion = q0
			var mejor: float = 0.0
			for k in range(1, 42):
				var q: Quaternion = anim.rotation_track_interpolate(pista, float(k) * 0.01)
				var a: float = q0.angle_to(q)
				if a > mejor:
					mejor = a
					q_pico = q
			var d: Quaternion = q0.inverse() * q_pico
			if d.w < 0.0:
				d = Quaternion(-d.x, -d.y, -d.z, -d.w)
			var eje: Vector3 = d.get_axis()
			var ang: float = d.get_angle()
			if eje.length() < 0.01 or ang < 0.01:
				continue
			_alas.append({"i": bi, "q0": q0, "eje": eje, "ang": ang, "seg": seg - 1})


func _buscar_track(anim: Animation, hueso: String) -> int:
	for t in range(anim.get_track_count()):
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		if String(anim.track_get_path(t)).ends_with(":" + hueso):
			return t
	return -1


func _onda(x: float) -> float:
	# Bajada de ala más rápida que la subida (como en las aves).
	return sin(x) + 0.28 * sin(2.0 * x + 0.6)


func _process_modification() -> void:
	var sk: Skeleton3D = get_skeleton()
	if sk == null:
		return
	for w in _alas:
		var a: float = ala_base + ala_amp * _onda(fase - retardo * float(w["seg"]))
		var q: Quaternion = (w["q0"] as Quaternion) * Quaternion(w["eje"] as Vector3, float(w["ang"]) * a * escala)
		sk.set_bone_pose_rotation(int(w["i"]), q)
	if _i_cuello >= 0 and absf(cuello) > 0.0001:
		var qn: Quaternion = sk.get_bone_pose_rotation(_i_cuello)
		sk.set_bone_pose_rotation(_i_cuello, qn * Quaternion(Vector3.RIGHT, cuello))
	if _i_cabeza >= 0 and absf(cabeza) > 0.0001:
		var qh: Quaternion = sk.get_bone_pose_rotation(_i_cabeza)
		sk.set_bone_pose_rotation(_i_cabeza, qh * Quaternion(Vector3.RIGHT, cabeza))
	var k: int = 0
	for bc in _colas:
		var qc: Quaternion = sk.get_bone_pose_rotation(int(bc))
		var ph: float = fase * 0.5 - float(k) * 0.7
		sk.set_bone_pose_rotation(int(bc), qc * Quaternion(Vector3.UP, cola * sin(ph)))
		k += 1
