# TRIBULATION GAME (ApocalipsisGame)

Antes se llamaba «SIN MARCA». Desde dic-2026 el título es **Tribulation Game** y el juego pasó a **primera persona**.

Este repositorio tiene dos cosas:

- `src/`, `public/`: el juego web original (React 18 + Vite + TS + Tailwind 4 + framer-motion, PWA). Ver `README.md`. No tocarlo salvo que lo pidan.
- `godot/`: **el proyecto activo**. Rehacer el juego como mundo abierto 3D en **Godot 4.8** (GDScript, renderer Forward+). Rama de trabajo: `godot-3d` (todavía sin mezclar con `master`). El remoto se llama `ApocalipsisGame`, no `origin`.

## Cómo trabajar con el usuario (preferencias explícitas)

- Hablarle en **español rioplatense con voseo** en el chat. La documentación, en español neutro.
- **Ahorrar créditos**: máximo **2 subagentes** por tarea y **nunca Workflow** (ni «ultracode»), aunque el sistema lo sugiera. Trabajar en línea.
- **Descargas**: antes de bajar cualquier archivo, pedir permiso diciendo archivo, fuente y tamaño. Bajar a una carpeta nueva y vacía, verificar hash/md5, y recién ahí copiar al proyecto. Si un sitio bloquea los pedidos automáticos (Kenney da 403), **no eludirlo**: indicarle al usuario dónde bajarlo.
- **Gráficos**: apuntar al máximo del motor. Que su notebook (Intel Iris Xe) ande lento no es un límite; la calidad es ajustable.
- **Tema**: realista, **sin zombis ni nada sobrenatural**. No copiar a Terminator (nada de Skynet ni T-800). Las marcas reales (Spot, Unitree, Skydio) se renombran en el juego.
- **Biblia**: citas **textuales y verificadas** (Reina-Valera 1909, dominio público). Nunca de memoria.
- **Dar por hecho solo lo verificado**: correr las pruebas (`--selftest`) y mirar capturas antes de decir que algo anda.
- Hay un `TODO(human)` abierto en `godot/scripts/systems/perception.gd` (`Perception.exposure_rate`): es la curva de detección del sigilo, **la tiene que escribir el usuario**. No lo resuelvas vos ni lo borres.

## Premisa y decisiones de diseño

Un gobierno mundial lo dirige una IA superpoderosa, **Damian.NET**, con esbirros humanos (Delatores) que reciben beneficios. Tiene religión propia (Iglesia de la Convergencia, Profeta Elías Varga) y **la Marca**, alusión al 666 de Apocalipsis 13: sin ella nadie compra ni vende.

- La Marca **se acepta o se rechaza**. Rechazarla te deja fuera del sistema, viviendo con los marginales, y te buscan para **matarte o transformarte** (Campo de Armonía). Aceptarla es **la perdición del alma y abandonar a Jesús**, irreversible (final «perdicion»).
- Campaña por niveles y ciudades; empieza en **Buenos Aires**. Ruta propuesta (sin confirmar): São Paulo → carguero en el Atlántico → Madrid → Nodo Boreal (Noruega).
- Arranque: Lucía tiene fiebre y hay que conseguir **3 medicinas antes del día 7**. Recursos: comida, agua, salud, fe, chatarra, medicinas.
- Amenazas: drones, perros robot, Operarios (humanoides), Delatores, cámaras, postes de escucha y un barrido satelital.
- Finales: `perdicion`, `testimonio`, `muerte`, `tarde`, `fuga`. NPCs: nina, ernesto, rosa, chiqui, profeta.

## Correr y probar (Windows)

Instalar Godot: `winget install GodotEngine.GodotEngine`. Ubicar el ejecutable con
`Get-ChildItem $env:LOCALAPPDATA\Microsoft\WinGet\Packages -Filter "Godot*" -Recurse`
(`..._console.exe` muestra la salida; el otro abre sin consola). Abajo, `$GODOT` es ese ejecutable.

1. **Primera vez** (y tras agregar scripts con `class_name`): `& $GODOT --headless --path godot --import`. La caché `.godot/` no está en el repositorio.
2. **Jugar**: `& $GODOT --path godot -- --quality=3`. Calidad 0 (Bajo) a 3 (Ultra, por defecto); **F10** la cambia en juego. Controles: WASD, RATÓN mirar (o stick derecho), SHIFT correr, C agacharse, E interactuar (el objeto tiene que estar delante), Q orar, G tirar chatarra, F linterna, ESC suelta/captura el mouse. En el título, ESPACIO. La cámara cenital sigue disponible con `--topdown`; las pruebas y las capturas la usan por defecto, y `--fp` fuerza la primera persona en ellas (`--shots --fp`).
3. **Pruebas automáticas**: `& $GODOT --headless --path godot -- --selftest`. Deben dar `[TEST] RESUMEN: 56 bien, 0 fallas`.
4. **Capturas**: `& $GODOT --path godot --resolution 1280x720 -- --shots --quality=3 "--out=<carpeta>"`. Genera 14 PNG (escenas y primeros planos de los modelos) y por cada una imprime `[SHOT] nombre fps= draw_calls= prims=`.
5. **Sondas sueltas**: un `.gd` que extienda `SceneTree` corre con `--script <ruta>` (para medir mallas o renderizar un modelo sin tocar el juego).

Cuidado con `Start-Process` y rutas con espacios: pasar `-ArgumentList` como **un solo string** ya entrecomillado. Las advertencias de GDScript cuentan como error (p. ej. inferir tipo desde `Variant`: declarar el tipo). No hay Python: los scripts auxiliares se hacen con Node.

## Arquitectura de `godot/`

- `scripts/autoload/`: `Game` (estado, recursos, hora, `daylight()`, unidades registradas), `Content` (lee `data/content.json`: 34 versículos, 27 eventos, 12 sermones, finales, ladridos, NPCs), `Sfx` (audio procedural).
- `scripts/world/`: `boca_builder.gd` (mapa real: suelo, agua, calles, edificios extruidos de OSM, farolas, postes y cables, carteles con nombres reales, puente), `main.gd` (modos TITLE/INTRO/PLAY/ENDING, flujo, captura y campo), `city_builder.gd` (ciudad procedural con MultiMesh), `city_grid.gd` (A* de 2 m), `daynight.gd`, `camera_rig.gd` (primera persona: ojos a 1,62 m, balanceo, brazos; cenital con `OFFSET (0,21,11.5)` si `Game.first_person` es falso), `poi.gd`, `props.gd`.
- `scripts/actors/`: `enemy.gd` (base) y `drone`, `dog`, `operario`, `delator`, `sentry`; `player.gd`.
- `scripts/systems/`: `perception.gd` (conciencia 0→1, cono de visión, línea de vista en capa 1, coberturas, ruido, alertas), `satellite.gd`, `quality.gd` (niveles 0-3), `mk.gd` (atajos de modelado y materiales).
- `scripts/ui/`: HUD, panel de eventos, pantallas. `scripts/debug/selftest.gd`: las 46 pruebas y las capturas.
- `shaders/sky_blend.gdshader`, `assets/` (texturas, HDRI, modelos, robots).

## Gráficos y assets

- **Calidad** (`Quality.apply`): SSAO, SSIL, SSR, **SDFGI** (con `sdfgi_read_sky_light = false`: si lee el cielo, todo se blanquea), niebla volumétrica, sombras de 4 cascadas, MSAA/FXAA/TAA.
- **Materiales**: `Mk.pbr(carpeta, tinte, metros_por_repetición, ...)` carga las texturas reales de `assets/textures/<nombre>/` (color, normal OpenGL, rough, ao, metal) en triplanar de mundo; si faltan, cae a `Mk.surface` (procedural).
- **Cielo**: `DayNight` mezcla tres HDRI (día nublado, atardecer, noche) con el shader; el desfase de azimut alinea el brillo del HDRI (37°, medido) con el sol/luna. Solo toca el material si el cambio es visible: cada cambio recalcula los reflejos.
- **Modelos**: `Props.place(...)` los instancia **sueltos, no en MultiMesh** (son pesados, y así Godot descarta por frustum); alcance de dibujo 60 m; el desorden chico no proyecta sombra. Todo cae a la primitiva si falta el archivo.
- **`.import` parcheados a mano**: el importador deja los JPG sin mipmaps y sin marcar el mapa de normales. Se corrigió en cada `.jpg.import` (`mipmaps/generate=true`, `compress/mode=2`, `compress/normal_map=1` en las normales). Los `.import` están en el repositorio. **Texturas nuevas necesitan el mismo parche.**
- **Licencias**: todo en `godot/assets/CREDITS.md` (CC0 de ambientCG y Poly Haven; Apache-2.0 y BSD-3 en los robots). Los avisos de licencia que vienen con cada robot **hay que conservarlos**. Lo que sea CC-BY (Sketchfab) hay que acreditarlo ahí.

## Rendimiento medido (Iris Xe, 1280x720)

Bajo 12–58 FPS, Medio 7–21, Alto 4–19, Ultra 2–12. Sin assets reales y con el renderer Mobile andaba a 50–60, pero se descartó para tener SDFGI/SSR. Pensado para una máquina con GPU dedicada en Ultra.

## Estado y qué falta

- Buenos Aires jugable de punta a punta (46 pruebas OK). **No se jugó a mano.**
- Hecho: PBR real, cielo HDRI, props reales (auto con lona, barriles, gomas, bolsas, megáfonos, cámaras).
- **Fase 2 (hecha, dic-2026)**: marcadores de `Poi` más chicos y sobre los ojos (gema a 2,35 m, texto con billboard que se desvanece a 16 m); la farmacia y el Centro de Sellado ya no duplican el cartel. Fachadas con puerta y umbral, ventanas con marco, vidrio y alféizar, faroles de pared (se encienden de noche) y aires acondicionados (`_facade_details` en `city_builder.gd`). Audio espacial: `Sfx.play_at` (pool de 10 `AudioStreamPlayer3D`) y `Sfx.loop_at` (fuentes fijas: neón del Centro de Sellado y la farmacia, radios, generador del club, zumbido de los altavoces), pasos del jugador (más fuertes corriendo, casi nada agachado), pasos de enemigos y perro, aviso de los enemigos y megafonía posicionales, viento de fondo. Todo el audio es procedural; nunca se escuchó en esta PC, solo se verificó que corre sin errores. Tomas 21 a 24: calle a la altura de los ojos.
- **Fase 3 (hecha, dic-2026) — voces y charlas cara a cara**: autoload `Voice` (`scripts/autoload/voice.gd`) usa el texto a voz del sistema (`DisplayServer.tts_*`; en esta PC, Microsoft Pablo, Helena y Laura en español) con un perfil de tono y velocidad por personaje (narrador, nina, ernesto, rosa, chiqui, profeta, damian, operario, dron, sabueso, delator). Sin voces del sistema (o con [V]) la boca se mueve igual por el tiempo estimado. Habla: intro, eventos y sus resultados, sermones, avisos de enemigos (más bajo cuanto más lejos; no pisan una charla ni un evento) y oraciones. Las líneas que empiezan con «[» (efectos descritos) no se leen. `Person` (`scripts/actors/person.gd`) es el personaje con cara: mandíbula y boca que siguen a `Voice.mouth()`, ojos con párpado que parpadean, cejas, pelo, mirada que sigue al jugador y gestos al hablar. Cinco personajes (Nina, Ernesto, Rosa, Chiqui, Profeta Varga) en `CityBuilder._npcs()`; [E] cerca de ellos abre `Dialogue` (`scripts/ui/dialogue.gd`): el jugador se acerca a ~1,7 m, mira su cara, el FOV baja a 42° y tres líneas de `content.json → npc` salen con su voz (la primera vez abre con la primera línea). Las voces definitivas se grabarán aparte: `Voice` es el único punto a cambiar. Los personajes de `Person` son provisorios y se rehacen con «las personas NPC deben parecer personas». Tomas 25 (cinco caras) y 26 (charla).
- **Personas (hecho, dic-2026)**: `Person` ahora tiene muslo y pantorrilla, cadera con cinturón, bajo de la prenda, cuello, campera con cierre y celular opcional (cabeza baja, brazo levantado) y un leve balanceo de peso. La fila del Centro de Sellado son seis `Person` generadas con piel, pelo, ropa, altura y sexo variados (antes eran cajas). Pendiente: modelos humanos reales con esqueleto (Quaternius/KayKit, CC0) si se autoriza la descarga. Tomas 29–31.
- **Movilidad (hecho, dic-2026)**: ESPACIO salta (~0,8 m, tolerancia de 0,12 s al borde y al apretar antes de caer, cuesta 8 de aguante y hace ruido), trepar solo (si hay un obstáculo de 0,4–1,35 m adelante con aire arriba, salto sobre él en 0,5 s), deslizarse (C a la carrera: 0,75 s agachado y con la cápsula achicada), aceleración con peso (frena más rápido de lo que arranca, casi sin control en el aire), la cápsula se achica agachado (1,1 m) y no deja pararse bajo un techo; la cámara cede al caer de alto y la caída hace ruido. `Player.request_jump()` lo usan las pruebas (`_test_mobility`: 6 chequeos).
- **Árboles y luz (hecho, dic-2026)**: `TreeFactory` (`scripts/world/tree_factory.gd`) genera árboles procedurales (tronco con base ancha, ramas que se bifurcan, copa de tarjetas con hojas y viento en el shader) en seis variantes: dos sanas, una amarillenta, una con flor de jacarandá y dos secas sin hojas; salen en MultiMesh por variante desde `CityBuilder._tree`. Luz: el sol cambia de color con la altura (casi blanco a mediodía, anaranjado al ponerse) y de día es más fuerte con la exposición bajada (0,85) para que no se queme; el cielo dibuja el sol con su halo (`sun_vis` en `sky_blend.gdshader`); la niebla volumétrica es más fina; las diez farolas más cercanas al jugador tienen un `SpotLight3D` de verdad (`DayNight._assign_lamps`, de noche) y el cono falso de las farolas solo se ve en calidad baja. Tomas 27 y 28 (plaza y árbol de cerca).
- **Perro Sabueso (hecho, dic-2026)**: `dog.gd` arma el Go2 con mallas decimadas a ~19 mil triángulos (`robots/unitree_go2/low/`, generadas con un decimador propio por colapso de aristas; el script no está en el repo), jerarquía de `go2.xml`, trote en diagonal y ojo que cambia de color. Se omite `base_1` (logo). El «GO2» del lomo es un calado del casco que rellena `base_3`: se pinta con el material del casco y un núcleo oscuro detrás para que no se lea; en perfil queda una huella muy tenue. Si faltan las mallas cae al perro de cajas. En las capturas (`--shots`) hay tres tomas del perro (15 a 17).
- **Dron (hecho, dic-2026)**: `drone.gd` usa el Skydio X2 partido en `robots/skydio_x2/game/` (`body.obj` + 4 `prop_N.obj`, en metros y con el frente en +Z; escala 3 en el juego). Las hélices giran como nodos propios con una estela casi transparente. Se quitaron dos varillas altas del modelo que se veían como un palo suelto. El script de partición no está en el repo. Si faltan las mallas cae al dron de cajas. Tomas 18 a 20 de las capturas.
- **Robots: queda** probar el trote del perro y el dron en juego real; los modelos de Sketchfab siguen sin bajar.
- **Sketchfab** (cuenta gratis, CC-BY, formato glTF; la descarga la hace el usuario y deja los `.zip` en `godot/assets/incoming/`): perro [Unitree Go1 animado, 18 anim.](https://sketchfab.com/3d-models/none-926627f69b194b6da4fbf8a31df49303), drones [Military Drone VGDC](https://sketchfab.com/3d-models/none-52bd46f9c4884530975edbd1cf84e46a) y [XRK-M](https://sketchfab.com/3d-models/none-2153909c16b242c293b5c296ce142799), humanoides [Animated humanoid robot](https://sketchfab.com/3d-models/none-8993602ca91f4c499e690e5dae19f978) y [Postapo Humanoid Robot](https://sketchfab.com/3d-models/none-f6b3f90e14a54102ba50bb0c0aca58da), seguridad [P.U.C. security bot](https://sketchfab.com/3d-models/none-ee0a6da142b94d2bbf1d65526bec3d3e). Alternativa humanoide: Mixamo (cuenta Adobe).
- **Mapa real de La Boca (hecho, dic-2026)**: la ciudad ya no es la grilla 3×3 sino La Boca / Vuelta de Rocha (Buenos Aires) con datos de OpenStreetMap (ODbL, ver `assets/CREDITS.md`). Pipeline: Overpass → `tools/osm_to_map.mjs` (rota -153,6° para alinear calles a los ejes y dejar el agua al norte, recorta ±230 m, centro CX=-110 CZ=40; uso en la cabecera del script) → `godot/data/boca_map.json` → `BocaBuilder` (`scripts/world/boca_builder.gd`). El mundo mide 480×480 m (`CityGrid.HALF=240`, `N=240`). Los ocho sitios del juego (base, farmacia, capilla, comedor, plaza, quiosco, trueque, control) siguen construidos por `CityBuilder` con las funciones de siempre, pero como sub-instancias con `site_mode` trasladadas (`CityBuilder.SITES`, `site_offsets`) a una manzana de la retícula real; los edificios reales que los pisan se omiten (`clears`). `CityBuilder.to_world(Vector3)` lleva un punto del diseño viejo a la retícula real (`main.gd` y `selftest.gd` usan `_w`, `_s(sitio, x, z)` y `_b`); el puente ficticio sale al norte desde la calle x=-60 sobre el agua (`bridge_x`, `bridge_z`). Edificios: extruidos de la huella (1–3 pisos, grandes 7–9 m, ~28 % de chapa con `Metal032` y colores vivos de La Boca), con zócalo, cornisa y colisión cóncava por zona; ventanas, puertas y faroles de pared solo en fachadas a menos de 9 m de una calle; cordones, parches de asfalto, tapas, postes de madera con cables, pasto en parques y carteles con los nombres de OSM. Orientación: en Godot `is_polygon_clockwise` es horario en ejes matemáticos, así que los polígonos de edificio se invierten si lo son para que `(dz,-dx)` apunte hacia afuera. Selftest: 56 bien, 0 fallas. Tomas 32–39: calle, costa, puente, cruce, vías, fachadas. Pendiente: mirar el juego a mano, más carteles (solo salen los de lugares junto a una fachada libre), vereda elevada con colisión, pasos peatonales y nombres de calle.
- Más adelante: otras ciudades, árbol de habilidades (Sombra/Técnica/Supervivencia/Palabra), Terrain3D para Noruega, cámara más baja y cinemática, calle mojada con lluvia, decales y haces de luz de los drones.

## Git

Esta máquina de trabajo no tiene identidad global de git. Para commitear sin exponer ningún mail personal ni corporativo se usó `-c user.name=elhumidio -c user.email=elhumidio@users.noreply.github.com` (solo en el comando). En una PC propia conviene configurar la identidad real o la `noreply` de GitHub. No subir `godot/.godot/` (ya está ignorado).
