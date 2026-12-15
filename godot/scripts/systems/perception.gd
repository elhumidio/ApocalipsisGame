class_name Perception
extends RefCounted
## Reglas de percepción compartidas por todas las máquinas: qué tan rápido te «registran»,
## si estás dentro de su cono de visión y si algo les tapa la línea de tiro.

enum Stance { STAND, CROUCH, RUN }


## Cuánto sube la conciencia de una máquina (0 → 1) por cada segundo que te ve.
## 1.0 significa «te descubre en un segundo». Con 0.5 tardaría dos.
##   dist         distancia a vos, en metros
##   vision_range alcance máximo de visión de esa máquina, en metros
##   stance       Stance.STAND, Stance.CROUCH o Stance.RUN
##   night        0.0 de día … 1.0 de noche cerrada
static func exposure_rate(dist: float, vision_range: float, stance: int, night: float) -> float:
	# TODO(human): definí la curva de detección. Hoy es lineal con la cercanía y fija por postura;
	# probá, por ejemplo, que agacharte de noche te vuelva casi invisible, o que a quemarropa
	# ninguna postura te salve.
	var closeness := 1.0 - clampf(dist / maxf(vision_range, 0.1), 0.0, 1.0)
	var base := 0.35 + 1.4 * closeness
	var stance_mult := 1.0
	match stance:
		Stance.CROUCH:
			stance_mult = 0.5
		Stance.RUN:
			stance_mult = 1.6
	return base * stance_mult


static func in_cone(origin: Vector3, forward: Vector3, point: Vector3, fov_deg: float, vision_range: float) -> bool:
	var to := point - origin
	to.y = 0.0
	var d := to.length()
	if d > vision_range:
		return false
	if fov_deg >= 359.0 or d < 0.8:
		return true
	var f := Vector3(forward.x, 0.0, forward.z).normalized()
	return rad_to_deg(f.angle_to(to / d)) <= fov_deg * 0.5


## true si no hay edificios entre los dos puntos (capa física 1 = mundo).
static func line_clear(from: Vector3, to: Vector3, world: World3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return world.direct_space_state.intersect_ray(q).is_empty()


## Sector plano (abanico) para dibujar el cono de visión sobre el suelo, mirando hacia +Z.
## El alfa decrece hacia el borde para que se funda con el piso.
static func sector_mesh(radius: float, fov_deg: float, segs: int = 24) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := deg_to_rad(minf(fov_deg, 360.0)) * 0.5
	for i in segs:
		var a0 := -half + 2.0 * half * float(i) / float(segs)
		var a1 := -half + 2.0 * half * float(i + 1) / float(segs)
		st.set_color(Color(1, 1, 1, 0.55))
		st.add_vertex(Vector3.ZERO)
		st.set_color(Color(1, 1, 1, 0.08))
		st.add_vertex(Vector3(sin(a0) * radius, 0.0, cos(a0) * radius))
		st.set_color(Color(1, 1, 1, 0.08))
		st.add_vertex(Vector3(sin(a1) * radius, 0.0, cos(a1) * radius))
	return st.commit()
