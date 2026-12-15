# Créditos de assets

Todos son **CC0 (dominio público)**: no exigen atribución, pero se dejan registrados por orden y trazabilidad.
Descargados el 2026-12-14; cada archivo de Poly Haven se verificó contra el md5 que publica su API.
El 2026-12-15 se subieron las texturas de 1K a 2K y los cielos de 2K a 4K (mismos nombres de archivo en las texturas; los cielos pasan a `_4k`). Los HDRI se verificaron por md5 y los zip de ambientCG por tamaño (la API no publica hash).

## Texturas PBR — ambientCG (https://ambientcg.com), 2K JPG
`textures/<nombre>/` guarda color, normal (OpenGL), rugosidad, oclusión y, si hay, metalicidad.

| Carpeta | Uso en el juego |
|---|---|
| Asphalt026C | calzada (agrietada, algo mojada) |
| PavingStones070 | veredas empedradas |
| Concrete034 | paredes enlucidas, techos, terrenos, puente |
| Bricks076A | casas de ladrillo a la vista |
| Metal032 | contenedores, postes de cámaras |
| Rust004 | autos y tinglados oxidados |

## Cielos HDRI — Poly Haven (https://polyhaven.com), 4K .hdr
| Archivo | Uso |
|---|---|
| kloofendal_overcast_puresky_4k.hdr | cielo nublado de día |
| industrial_sunset_puresky_4k.hdr | atardecer y amanecer |
| kloppenheim_07_puresky_4k.hdr | noche |

## Modelos 3D — Poly Haven, glTF 1K
`models/<nombre>/` (colección «Hidden Alley» y afines).

| Modelo | Uso | Nota |
|---|---|---|
| covered_car | autos abandonados bajo lona | 12 mil triángulos |
| Barrel_01 | barriles de calle | 2,7 mil |
| old_tyre | gomas apiladas | 2,9 mil |
| trashbag | bolsas de basura | 4,5 mil |
| Megaphone_01 | bocina de los altavoces de la Iglesia | |
| security_camera_02 | cámaras de vigilancia (Sentry) | |

Descargados pero **sin usar todavía** por su peso en triángulos: concrete_road_barrier (61 mil),
concrete_road_barrier_02 (24 mil), street_lamp_01 (31 mil), metal_trash_can (14 mil, 8 mallas),
barrel_stove (9 mil), fire_hydrant (86 mil), old_military_crate (21 mil, 10 mallas).
Para usarlos en cantidad hace falta bajarles el detalle (LOD) o instanciarlos pocos.

## Robots — MuJoCo Menagerie (Google DeepMind), descargados el 2026-12-14
Fuente: https://github.com/google-deepmind/mujoco_menagerie, commit `c78175e250ba36b0c131b8886bdce64eb77bb22a`.
Cada archivo se verificó contra el hash git que publica la API de GitHub. Viven en `robots/<nombre>/` junto con
su `LICENSE` y `README.md` originales (**hay que conservarlos**: ambas licencias lo exigen).

| Carpeta | Licencia | Detalle |
|---|---|---|
| skydio_x2 | Apache-2.0 | Dron. Malla de 2,5 mil triángulos (un solo OBJ en centímetros, Y arriba) + textura. Los entregó Skydio directamente. |
| unitree_go2 | BSD-3-Clause (Unitree Robotics) | Perro. 16 OBJ en metros, eje Z arriba, una pieza por eslabón; unos 300 mil triángulos en total. Colores y jerarquía de articulaciones en `go2.xml`. |

Notas para usarlos:
- Los OBJ citan archivos `.mtl` que Menagerie no incluye; se generaron `.mtl` mínimos (el del dron apunta a su textura) para que Godot no dé errores al importar. Los OBJ no se tocaron.
- Ejes del Go2: MuJoCo es x adelante, y izquierda, z arriba; Godot es -z adelante, x derecha, y arriba. Un nodo raíz con `Basis(Vector3(0,0,-1), Vector3(-1,0,0), Vector3(0,1,0))` convierte todo el esqueleto sin tocar las mallas. Pose de pie: muslo 0,9 rad y pantorrilla -1,8 rad sobre el eje Y local, con la base a unos 0,29 m del piso.
- La malla del Go2 trae «UniTree» y «GO2» en relieve. Spot, Unitree y Skydio son marcas de terceros: en el juego se renombran y no se usan para promocionar nada (la BSD lo prohíbe expresamente).
- **Rendimiento:** el LOD automático de Godot solo baja el perro a la mitad (piso ~107 mil triángulos con un perro y un dron en pantalla). Para usarlos en cantidad hay que decimar el Go2 a unos 15-20 mil triángulos.

### Obra derivada: perro del juego (2026-12-15)
`robots/unitree_go2/low/` contiene versiones **simplificadas** de las mallas del Go2 (misma licencia BSD-3-Clause,
con su `LICENSE` en `robots/unitree_go2/`). Se redujo la cantidad de triángulos y se recalcularon las normales; no se
usa el nombre del fabricante dentro del juego: se omite la pieza del logo y el «GO2» del lomo se rellena con el
material del casco (en perfil queda una huella muy tenue).

### Obra derivada: dron del juego (2026-12-15)
`robots/skydio_x2/game/` parte el OBJ del X2 (Apache-2.0) en cuerpo y cuatro hélices, lo pasa a metros y a los ejes del
juego, y quita dos varillas altas. La textura es la original. El nombre del fabricante no aparece en el juego.

### Mapa real de La Boca (2026-12-15)
`godot/data/boca_map.json` se genera con `tools/osm_to_map.mjs` a partir de datos de **OpenStreetMap** (© colaboradores de OpenStreetMap, licencia ODbL 1.0, https://www.openstreetmap.org/copyright), descargados el 15-12-2026 con la API Overpass para la zona de La Boca / Vuelta de Rocha (Buenos Aires). Trae calles, huellas de edificios, agua, parques, vías y nombres de lugares; el juego los rota, recorta y extruye. Obra derivada con la misma licencia (ODbL).
