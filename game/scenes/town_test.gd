extends Node3D
## 199: экран замка, макет без генерации — город из примитивов Godot по референсу
## references/town/castle-panorama.jpg. Взгляд со стены: площадь с навесами и колодцем, фахверковые дома,
## церковь со шпилем, замок на холме, река с мостом, мельница, ели, горы. Только композиция и масштаб;
## по этому макету потом решаем, какие объекты генерировать и какими промптами.
## Запуск: godot --path game res://scenes/town_test.tscn

const HUB_BACK := preload("res://scenes/hub_back.gd")
const SEED := 199
## 200: нарисованная подложка (небо, горы, холмы, река, дальний лес) за 3D-зданиями; камера неподвижна.
## Нет файла — всё из примитивов. `-- --layout` — кадр без города: по нему рисуется подложка.
const BACKDROP := "res://assets/town/backdrop.png"
const H_FOV := 89.2  # горизонтальный угол: кадр 3:2 подложки и окно 16:9 совпадают по ширине

const STONE := Color(0.46, 0.45, 0.43)
const STONE_DARK := Color(0.33, 0.32, 0.31)
const PLASTER := Color(0.7, 0.64, 0.53)
const TIMBER := Color(0.22, 0.16, 0.11)
const ROOF := Color(0.3, 0.22, 0.18)
const ROOF_GREY := Color(0.34, 0.33, 0.33)
const DIRT := Color(0.4, 0.34, 0.26)
const GRASS := Color(0.27, 0.31, 0.21)
const FIR := Color(0.12, 0.19, 0.14)
const BANNER := Color(0.45, 0.1, 0.08)
const CLOTH := Color(0.74, 0.69, 0.6)
const WATER := Color(0.32, 0.38, 0.42)
const SNOW := Color(0.86, 0.87, 0.89)
const ROCK := Color(0.4, 0.4, 0.42)

var _rng := RandomNumberGenerator.new()
var _materials := {}
var _root: Node3D = self  # куда добавляются примитивы: нижний город строится в развёрнутом узле
## Нижний город (площадь, дома, улицы, церковь) развёрнут относительно взгляда, как на референсе: фасады под углом.
const TOWN_TURN := deg_to_rad(-35.0)
const TOWN_PIVOT := Vector3(0, 0, -40)
const HALL_YAW := -0.45  # длинный фасад к камере, левый щипец виден — как на v2


var _layout := false  # кадр без города для подложки
var _painted := false  # подложка вместо дальнего плана


func _ready() -> void:
	_rng.seed = SEED
	_layout = "--layout" in OS.get_cmdline_user_args()
	_painted = not _layout and ResourceLoader.exists(BACKDROP)
	_environment()
	_camera()
	if _painted:
		_backdrop()
	_ground()
	_hills()
	if not _painted:
		_river()
		_forest()
		_mountains()
	if not _layout:
		var town := Node3D.new()  # нижний город — развёрнут вокруг середины площади
		town.position = TOWN_PIVOT
		town.rotation.y = TOWN_TURN
		add_child(town)
		_root = Node3D.new()
		_root.position = -TOWN_PIVOT
		town.add_child(_root)
		_square()
		_houses()
		_church()
		_root = self
		_v2_buildings()
		_hill_houses()
		_castle()
		_bridge()
		_windmill()
	if not _layout:
		HUB_BACK.add(self)


## Подложка за 3D: фон окружения — холст, картинка на нём растянута с обрезкой по высоте (ширина совпадает с камерой).
func _backdrop() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var picture := TextureRect.new()
	picture.texture = load(BACKDROP)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	layer.add_child(picture)


# --- общее -------------------------------------------------------------------

func _mat(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		_materials[color] = m
	return _materials[color]


func _add(mesh: Mesh, color: Color, pos: Vector3, rot_y := 0.0, parent: Node3D = null) -> MeshInstance3D:
	parent = parent if parent else _root
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	node.rotation.y = rot_y
	parent.add_child(node)
	return node


func _box(size: Vector3, color: Color, pos: Vector3, rot_y := 0.0, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(mesh, color, pos + Vector3(0, size.y * 0.5, 0), rot_y, parent)


func _cone(radius: float, height: float, color: Color, pos: Vector3, sides := 8, parent: Node3D = null) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return _add(mesh, color, pos + Vector3(0, height * 0.5, 0), 0.0, parent)


func _cylinder(radius: float, height: float, color: Color, pos: Vector3, sides := 12, parent: Node3D = null) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return _add(mesh, color, pos + Vector3(0, height * 0.5, 0), 0.0, parent)


## Двускатная крыша над коробкой size (конёк вдоль X).
func _gable(size: Vector3, height: float, color: Color, pos: Vector3, rot_y := 0.0, parent: Node3D = null) -> MeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(size.z + 0.6, height, size.x + 0.6)
	var node := _add(mesh, color, pos + Vector3(0, size.y + height * 0.5, 0), rot_y, parent)
	node.rotation.y = rot_y + PI * 0.5
	return node


# --- окружение -----------------------------------------------------------------

func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()  # пасмурно: серо-голубое небо, низкий контраст
	sky_mat.sky_top_color = Color(0.42, 0.45, 0.5)
	sky_mat.sky_horizon_color = Color(0.68, 0.69, 0.7)
	sky_mat.ground_horizon_color = Color(0.5, 0.5, 0.5)
	sky_mat.ground_bottom_color = Color(0.3, 0.3, 0.3)
	sky_mat.sun_angle_max = 0.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	if _painted:
		env.background_mode = Environment.BG_CANVAS
		env.fog_enabled = false
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = not _painted  # воздушная перспектива: дальние горы и замок светлее
	env.fog_light_color = Color(0.66, 0.67, 0.69)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -55, 0)  # сбоку-слева: фасад и боковая стена домов различаются по свету
	sun.light_energy = 1.15
	sun.light_color = Color(0.92, 0.9, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	add_child(sun)


func _camera() -> void:
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.fov = H_FOV
	camera.far = 1500.0
	add_child(camera)
	camera.look_at_from_position(Vector3(0, 14.5, 9), Vector3(3, 3, -100))
	camera.current = true


func _ground() -> void:
	if not _painted:
		var grass := PlaneMesh.new()
		grass.size = Vector2(1400, 1400)
		_add(grass, GRASS, Vector3(0, -0.05, -500))
	if _layout:
		return
	var square := PlaneMesh.new()
	square.size = Vector2(64, 46)
	_add(square, DIRT, Vector3(0, 0.0, -26))


# --- передний план: стена со знамёнами -------------------------------------------

func _wall() -> void:
	_box(Vector3(70, 11, 3), STONE_DARK, Vector3(0, 0, 4))
	for i in range(-12, 13):  # зубцы
		if i % 2 == 0:
			_box(Vector3(1.1, 0.9, 1.2), STONE, Vector3(i * 1.6, 11, 3.0))
	for side in [-1, 1]:  # края башен по бокам кадра
		_box(Vector3(5, 30, 5), STONE, Vector3(side * 13.5, 0, 1.5))
		_box(Vector3(5.0, 0.2, 0.2), TIMBER, Vector3(side * 10.5, 19.6, -1.5))
		var banner := _box(Vector3(1.8, 8.5, 0.08), BANNER, Vector3(side * 9.0, 11.0, -1.5))
		banner.name = "Banner"


# --- рыночная площадь ---------------------------------------------------------------

func _square() -> void:
	_cylinder(1.6, 1.0, STONE, Vector3(5, 0, -24))  # колодец
	for x in [-1.2, 1.2]:
		_box(Vector3(0.25, 2.6, 0.25), TIMBER, Vector3(5 + x, 1.0, -24))
	_gable(Vector3(3.6, 0, 3.6), 1.3, ROOF, Vector3(5, 3.6, -24))
	# Рынок — в одной области, но вразброс, как на референсе: навесы под разными углами, с просветами,
	# часть прислонена к домам на краю площади; между ними телеги и бочки. Середина площади свободна.
	var stalls: Array[Vector3] = [Vector3(-23, 0, -35), Vector3(-19, 0, -40)]  # у стен домов слева
	var area := Vector3(-13, 0, -27)
	var tries := 0
	while stalls.size() < 8 and tries < 200:
		tries += 1
		var p := area + Vector3(_rng.randf_range(-9, 9), 0, _rng.randf_range(-8, 8))
		if stalls.all(func(q: Vector3) -> bool: return q.distance_to(p) > 5.0):
			stalls.append(p)
	for i in stalls.size():
		var p: Vector3 = stalls[i]
		var yaw := _rng.randf_range(-PI, PI) if i >= 2 else 0.9 + _rng.randf_range(-0.15, 0.15)
		var w := _rng.randf_range(3.4, 4.6)
		for corner in [Vector3(-w * 0.45, 0, -1.2), Vector3(w * 0.45, 0, -1.2), Vector3(-w * 0.45, 0, 1.2), Vector3(w * 0.45, 0, 1.2)]:
			_box(Vector3(0.15, 2.4, 0.15), TIMBER, p + corner.rotated(Vector3.UP, yaw))
		var canopy := _box(Vector3(w + 0.3, 0.12, 3.2), CLOTH, p + Vector3(0, 2.3, 0), yaw)
		canopy.rotation.x = _rng.randf_range(-0.18, 0.18)
		_box(Vector3(w - 0.6, 0.9, 1.0), TIMBER, p + Vector3(0, 0, 0.8).rotated(Vector3.UP, yaw), yaw)  # прилавок
	for k in 3:  # телеги и бочки между навесами
		var p := area + Vector3(_rng.randf_range(-11, 11), 0, _rng.randf_range(-10, 10))
		if stalls.any(func(q: Vector3) -> bool: return q.distance_to(p) < 3.5):
			continue
		var yaw := _rng.randf_range(-PI, PI)
		_box(Vector3(2.4, 0.8, 1.4), TIMBER, p + Vector3(0, 0.5, 0), yaw)
		for side in [-0.8, 0.8]:
			var wheel := _cylinder(0.55, 0.15, TIMBER, p + Vector3(side, 0.0, 0.75).rotated(Vector3.UP, yaw), 10)
			wheel.rotation = Vector3(PI * 0.5, yaw, 0)
			wheel.position.y = 0.55
		for n in _rng.randi_range(1, 3):
			_cylinder(0.4, 0.9, TIMBER, p + Vector3(1.8 + n * 0.85, 0, -1.0).rotated(Vector3.UP, yaw), 10)


# --- дома ---------------------------------------------------------------------------------

## Фахверковый дом: штукатурка, тёмные брусья по углам и по этажам, двускатная крыша.
func _house(pos: Vector3, size: Vector3, yaw: float, roof := ROOF, gable_front := false, jetty := false) -> void:
	if gable_front:  # щипцом к улице: тот же дом, развёрнутый на 90°
		size = Vector3(size.z, size.y, size.x)
		yaw += PI * 0.5
	var house := Node3D.new()
	house.position = pos
	house.rotation.y = yaw
	_root.add_child(house)
	var lower := size if not jetty else Vector3(size.x, size.y * 0.5, size.z)
	_box(lower, PLASTER, Vector3.ZERO, 0.0, house)
	if jetty:  # верхний этаж нависает над нижним — как у фахверка на референсе
		var upper := Vector3(size.x + 0.9, size.y * 0.5, size.z + 0.9)
		_box(upper, PLASTER, Vector3(0, size.y * 0.5, 0), 0.0, house)
		_box(Vector3(upper.x + 0.1, 0.35, upper.z + 0.1), TIMBER, Vector3(0, size.y * 0.5 - 0.1, 0), 0.0, house)
	var top := size if not jetty else Vector3(size.x + 0.9, size.y, size.z + 0.9)
	for x in [-0.5, 0.5]:  # угловые стойки
		for z in [-0.5, 0.5]:
			_box(Vector3(0.35, size.y, 0.35), TIMBER, Vector3(x * top.x, 0, z * top.z), 0.0, house)
	var floors := int(size.y / 3.2)
	for f in range(1, floors + 1):  # пояса этажей
		_box(Vector3(top.x + 0.1, 0.3, top.z + 0.1), TIMBER, Vector3(0, f * 3.2 - 0.15, 0), 0.0, house)
	for i in range(-1, 2):  # стойки фасада
		_box(Vector3(0.25, size.y, top.z + 0.08), TIMBER, Vector3(i * top.x * 0.25, 0, 0), 0.0, house)
	_gable(top, top.x * 0.5, roof, Vector3.ZERO, 0.0, house)


## 200: здание из модели: высота height метров, низ на земле, середина рамки в pos. Без файла — коробка-дом.
func _model(path: String, pos: Vector3, height: float, yaw: float) -> void:
	if not ResourceLoader.exists(path):
		_house(pos, Vector3(height * 0.8, height * 0.8, height * 0.7), yaw)
		return
	var node: Node3D = load(path).instantiate()
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	_root.add_child(holder)
	holder.add_child(node)
	var box := AABB()
	var first := true
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var b := m.get_aabb()
		b = m.transform * b
		box = b if first else box.merge(b)
		first = false
	var k := height / box.size.y
	node.scale = Vector3.ONE * k
	node.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * k


## Улица от a к b: дома по обе стороны лицом к улице, к концу мельче; разная высота, часть щипцом.
func _street(a: Vector3, b: Vector3, count: int) -> void:
	var along := (b - a).normalized()
	var across := along.cross(Vector3.UP)
	var face := atan2(along.x, along.z)
	for i in count:
		var t := (i + 0.5) / count
		for side in [-1.0, 1.0]:
			if _rng.randf() < 0.15:
				continue  # просвет между домами
			var p: Vector3 = a.lerp(b, t) + across * side * _rng.randf_range(6.5, 8.0)
			var world := TOWN_PIVOT + (p - TOWN_PIVOT).rotated(Vector3.UP, TOWN_TURN) if _root != self else p
			p.y = _hill_height(Vector2(world.x, world.z))
			var k := 1.0 - t * 0.35
			var s := Vector3(_rng.randf_range(7, 9), _rng.randf_range(7, 11), _rng.randf_range(6, 8)) * k
			_house(p, s, face + side * PI * 0.5 + _rng.randf_range(-0.15, 0.15),
				ROOF if _rng.randf() < 0.75 else ROOF_GREY, _rng.randf() < 0.35, _rng.randf() < 0.4)


func _houses() -> void:
	# Крупные дома по краям площади развёрнуты к центру и обрамляют кадр, как на референсе.
	_house(Vector3(-25, 0, -42), Vector3(9, 10, 9), PI + 0.4, ROOF, true)
	# Дальняя сторона площади: разная высота, часть щипцом к площади, лёгкий разворот.
	_house(Vector3(-12, 0, -55), Vector3(9, 9, 8), PI + 0.15, ROOF, false, true)
	_house(Vector3(-2, 0, -58), Vector3(7, 11, 8), PI - 0.1, ROOF, true)
	_house(Vector3(8, 0, -56), Vector3(10, 8, 8), PI + 0.2, ROOF_GREY)
	_house(Vector3(17, 0, -61), Vector3(7, 10, 7), PI - 0.25, ROOF, true, true)
	# Две улицы уводят взгляд: влево к церкви, вправо вверх к замку.
	_street(Vector3(-8, 0, -66), Vector3(-34, 0, -118), 6)
	_street(Vector3(14, 0, -68), Vector3(30, 0, -132), 7)



## 202: готовые постройки замка людей на местах с references/town/castle-panorama-v2.jpg (вне развёрнутого старого макета).
func _v2_buildings() -> void:
	_model("res://assets/town/hall.glb", Vector3(-19, 0, -23), 12.0, HALL_YAW)  # 2. Ратуша
	_model("res://assets/town/house1.glb", Vector3(25, 0, -31), 16.0, PI * 0.5 - 0.55)  # 5. Таверна

## Дома на склоне замка — вне развёрнутого города: стоят на нарисованном холме.
func _hill_houses() -> void:
	# Склон замка: дома по горизонталям холма, лицом вниз по склону.
	for i in 20:
		var angle := _rng.randf_range(-1.3, 1.3)
		var r := _rng.randf_range(42, 72)
		var p := Vector3(26 + sin(angle) * r, 0, -175 + cos(angle) * r)
		p.y = _hill_height(Vector2(p.x, p.z))
		var s := Vector3(_rng.randf_range(6, 8), _rng.randf_range(6, 9), _rng.randf_range(5, 7))
		_house(p, s, angle + PI + _rng.randf_range(-0.2, 0.2), ROOF if _rng.randf() < 0.7 else ROOF_GREY, _rng.randf() < 0.3)


# --- церковь ---------------------------------------------------------------------------------

func _church() -> void:
	# В конце левой улицы, развёрнута к площади наискось: башня со шпилем — ближе к зрителю.
	var church := Node3D.new()
	church.position = Vector3(-24, 0, -112)
	church.rotation.y = 0.45
	_root.add_child(church)
	_box(Vector3(12, 14, 26), STONE, Vector3.ZERO, 0.0, church)
	_gable(Vector3(12, 14, 26), 7, ROOF_GREY, Vector3.ZERO, PI * 0.5, church)
	_box(Vector3(6, 26, 6), STONE, Vector3(0, 0, 14), 0.0, church)
	_cone(4.6, 16, ROOF_GREY, Vector3(0, 26, 14), 4, church)


# --- замок на холме -------------------------------------------------------------------------------

## Высота холма замка в точке (для домов на склоне).
func _hill_height(p: Vector2) -> float:
	var d := p.distance_to(Vector2(26, -175))
	return maxf(0.0, 34.0 * (1.0 - d / 85.0))


## Холм замка и холм мельницы: в кадре без города и без подложки; с подложкой их рисует картинка.
func _hills() -> void:
	if _painted:
		return
	var hill := CylinderMesh.new()
	hill.top_radius = 30.0
	hill.bottom_radius = 85.0
	hill.height = 34.0
	hill.radial_segments = 20
	_add(hill, GRASS, Vector3(26, 17, -175))
	var knoll := CylinderMesh.new()
	knoll.top_radius = 10.0
	knoll.bottom_radius = 30.0
	knoll.height = 10.0
	_add(knoll, GRASS, Vector3(-70, 5, -150))


func _castle() -> void:
	var top := Vector3(26, 31, -178)
	# Основание из скалы и кладки уходит в холм: вершина нарисованного холма уже, чем макет, — без него замок висит.
	_box(Vector3(64, 16, 32), STONE_DARK, top + Vector3(0, -16, 0))
	_box(Vector3(80, 10, 44), ROCK, top + Vector3(0, -24, 0))
	_box(Vector3(60, 12, 3), STONE, top + Vector3(0, 0, 14))  # куртины
	_box(Vector3(60, 12, 3), STONE, top + Vector3(0, 0, -14))
	_box(Vector3(3, 12, 28), STONE, top + Vector3(-30, 0, 0))
	_box(Vector3(3, 12, 28), STONE, top + Vector3(30, 0, 0))
	for corner in [Vector3(-30, 0, 14), Vector3(30, 0, 14), Vector3(-30, 0, -14), Vector3(30, 0, -14)]:
		_cylinder(4, 20, STONE, top + corner)
		_cone(4.8, 7, ROOF_GREY, top + corner + Vector3(0, 20, 0))
	_box(Vector3(14, 30, 14), STONE, top + Vector3(-4, 0, -2))  # донжон
	_cone(10, 10, ROOF_GREY, top + Vector3(-4, 30, -2), 4)
	_box(Vector3(9, 22, 9), STONE, top + Vector3(14, 0, 2))
	_cone(6.5, 8, ROOF_GREY, top + Vector3(14, 22, 2), 4)
	_box(Vector3(30, 14, 12), STONE_DARK, top + Vector3(6, 0, 4))  # палаты
	_gable(Vector3(30, 14, 12), 5, ROOF_GREY, top + Vector3(6, 0, 4))
	for x in [-18, 4]:  # знамёна на стене замка
		_box(Vector3(2.0, 6, 0.1), BANNER, top + Vector3(x, 5, 15.6))
	_box(Vector3(10, 14, 10), STONE, Vector3(78, 6, -120))  # отдельная башня справа
	_cone(7, 6, ROOF_GREY, Vector3(78, 20, -120), 4)


# --- река, мост, мельница ----------------------------------------------------------------------------

func _river() -> void:
	var river := PlaneMesh.new()
	river.size = Vector2(26, 260)
	var water := _add(river, WATER, Vector3(-66, 0.05, -90))
	water.rotation.y = 0.35


func _bridge() -> void:
	var bridge := Node3D.new()
	bridge.position = Vector3(-62, 0, -70)
	bridge.rotation.y = 0.35 + PI * 0.5
	add_child(bridge)
	_box(Vector3(34, 1.5, 6), STONE, Vector3(0, 6, 0), 0.0, bridge)
	for x in [-11, 0, 11]:
		_box(Vector3(2.5, 6, 6), STONE, Vector3(x, 0, 0), 0.0, bridge)


func _windmill() -> void:
	var base := Vector3(-70, 0, -150)
	var y := 10.0
	_cylinder(3.0, 10, STONE, base + Vector3(0, y, 0), 10)
	_cone(3.6, 4, ROOF, base + Vector3(0, y + 10, 0), 10)
	var hub := base + Vector3(0, y + 9, 3.4)
	for i in 4:
		var blade := _box(Vector3(1.2, 9, 0.2), CLOTH, hub, 0.0)
		blade.position = hub
		blade.rotation = Vector3(0, 0, i * PI * 0.5 + 0.4)
		blade.translate_object_local(Vector3(0, 4.5, 0))


# --- ели ---------------------------------------------------------------------------------------------

func _fir(pos: Vector3, height: float) -> void:
	_cylinder(0.3, height * 0.2, TIMBER, pos, 6)
	for i in 3:
		var r := height * (0.28 - i * 0.07)
		_cone(r, height * 0.45, FIR, pos + Vector3(0, height * (0.15 + i * 0.22), 0), 7)


## Ели у площади — перед подложкой, моделями.
func _front_firs() -> void:
	for p in [Vector3(-26, 0, -6), Vector3(-29, 0, -12), Vector3(27, 0, -8), Vector3(29, 0, -20), Vector3(-30, 0, -22)]:
		_fir(p, _rng.randf_range(10, 14))


func _forest() -> void:
	for i in 160:
		var x := _rng.randf_range(-160, 160)
		var z := _rng.randf_range(-70, -320)
		if absf(x) < 50 and z > -150:
			continue  # город
		var y := _hill_height(Vector2(x, z))
		_fir(Vector3(x, y, z), _rng.randf_range(9, 16))


# --- горы ----------------------------------------------------------------------------------------------

func _mountains() -> void:
	var peaks := [[Vector3(-210, 0, -520), 180.0, 150.0], [Vector3(-90, 0, -600), 220.0, 130.0],
		[Vector3(170, 0, -540), 200.0, 170.0], [Vector3(300, 0, -620), 240.0, 140.0], [Vector3(40, 0, -700), 260.0, 120.0]]
	for p: Array in peaks:
		_cone(p[1], p[2], ROCK, p[0], 9)
		_cone(p[1] * 0.32, p[2] * 0.32, SNOW, p[0] + Vector3(0, p[2] * 0.68, 0), 9)
