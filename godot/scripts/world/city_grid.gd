class_name CityGrid
extends RefCounted
## Grilla de caminos de la ciudad (A* en 2D). Las máquinas terrestres buscan ruta por las calles
## en lugar de chocar contra las casas. Celdas de 2 m sobre un mapa de 160 × 160 m.

const CELL := 2.0
const HALF := 80.0
const N := 80

var astar := AStarGrid2D.new()


func _init() -> void:
	astar.region = Rect2i(0, 0, N, N)
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = Vector2(-HALF + CELL * 0.5, -HALF + CELL * 0.5)  # los puntos caen en el centro de la celda
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()


func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(
		clampi(int(floor((p.x + HALF) / CELL)), 0, N - 1),
		clampi(int(floor((p.z + HALF) / CELL)), 0, N - 1))


## Marca como intransitable un rectángulo (x, z, ancho, fondo) con un margen opcional.
func block_rect(r: Rect2, pad: float = 0.0) -> void:
	var a := cell_of(Vector3(r.position.x - pad, 0.0, r.position.y - pad))
	var b := cell_of(Vector3(r.end.x + pad, 0.0, r.end.y + pad))
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			astar.set_point_solid(Vector2i(x, y), true)


func is_solid_at(p: Vector3) -> bool:
	return astar.is_point_solid(cell_of(p))


## Celda libre más cercana (por si el origen o el destino caen dentro de un edificio).
func _free_cell(c: Vector2i) -> Vector2i:
	if not astar.is_point_solid(c):
		return c
	for r in range(1, 8):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if astar.is_in_boundsv(n) and not astar.is_point_solid(n):
					return n
	return c


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var pts: PackedVector2Array = astar.get_point_path(_free_cell(cell_of(from)), _free_cell(cell_of(to)))
	for p in pts:
		out.append(Vector3(p.x, 0.0, p.y))
	return out


func random_free(rng: RandomNumberGenerator) -> Vector3:
	for i in 60:
		var c := Vector2i(rng.randi_range(2, N - 3), rng.randi_range(2, N - 3))
		if not astar.is_point_solid(c):
			return Vector3(-HALF + (c.x + 0.5) * CELL, 0.0, -HALF + (c.y + 0.5) * CELL)
	return Vector3.ZERO
