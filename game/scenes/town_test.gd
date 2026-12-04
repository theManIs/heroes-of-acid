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
const GRASS := Color(0.27, 0.31, 0.21)
const FIR := Color(0.12, 0.19, 0.14)
const BANNER := Color(0.45, 0.1, 0.08)
const CLOTH := Color(0.74, 0.69, 0.6)
const WATER := Color(0.32, 0.38, 0.42)
const SNOW := Color(0.86, 0.87, 0.89)
const ROCK := Color(0.4, 0.4, 0.42)

var _rng := RandomNumberGenerator.new()
var _materials := {}
var _root: Node3D = self  # куда добавляются примитивы
const OUTLINE_COLOR := Color(1.0, 0.84, 0.4)  # 208: обводка здания под мышью
const OUTLINE_M := 0.25  # толщина обводки, м
const SHADOW_TINT := Color(0.12, 0.11, 0.1)  # 205: тень и пятно контакта на нарисованной земле
const SHADOW_ALPHA := 0.6
const CONTACT_ALPHA := 0.6
const SKIRT_FOOT := 0.85  # доля рамки модели под стенами
const GRASS_PER_HEIGHT := 0.08  # высота травы от высоты здания: на дальних — крупнее, на экране одинаково
const TAVERN_YAW := -0.85  # длинная сторона к площади, развёрнута влево — как на v2
const HALL_POS := Vector3(-19, 0, -23)
const FORGE_AT := Vector3(7.8, 0, -4)  # место кузни в осях ратуши: +X — к площади (перед фасадом), −Z — к правому торцу
const FORGE_TURN := 0.0
const MARKET_YAW := 0.35 + PI * 0.5  # длинная сторона к площади, левый щипец виден — как на v2
const WELL_YAW := -0.45 + PI * 0.25  # три четверти, левый щипец виден — как ратуша и рынок
const KENNEL_POS := Vector3(25, 0, -23)  # 212: луч камеры в точку v2 (x 0,86, y 0,79 кадра)
const KENNEL_YAW := -1.15  # левый щипец с дверью к колодцу, длинная стена к камере, будки справа — как на v2
const CITADEL_POS := Vector3(87, 12, -240)  # луч камеры в склон под вершиной холма на подложке, глубина 250 м
const CITADEL_YAW := -0.3
const CITADEL_TILT := deg_to_rad(10.0)
const HALL_YAW := -0.45  # длинный фасад к камере, левый щипец виден — как на v2


var _layout := false  # кадр без города для подложки
var _painted := false  # подложка вместо дальнего плана
var _cam: Camera3D
var _backdrop_img: Image  # 205: цвет земли под зданием для травы
var _tuft: ArrayMesh
var _contact_shader: Shader
var _menu: CanvasLayer  # 213: открытое меню здания
const MENU_PARCHMENT := preload("res://assets/ui/town/parchment.png")  # 214
const MENU_ROD := preload("res://assets/ui/town/rod.png")
const MENU_INK := Color(0.24, 0.16, 0.09)
const MENU_INK_HOVER := Color(0.5, 0.12, 0.08)
const MENU_ROD_OUT := 14  # насколько рейка шире листа с каждой стороны
const MENU_ROD_OVERLAP := 10  # насколько рейка заходит на лист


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
		get_viewport().physics_object_picking = true  # 208: наведение на здания
		_v2_buildings()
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
	# 213: щелчок мимо меню попадает в картинку — закрыть меню (щелчок по зданию затем откроет его меню).
	# Отключать картинке мышь нельзя: тогда перестаёт работать наведение на здания.
	picture.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_close_menu())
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
	env.ambient_light_energy = 0.5 if not _painted else 0.85  # 205: пасмурный фон — больше рассеянного света
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = not _painted  # воздушная перспектива: дальние горы и замок светлее; у подложки дымка нарисована
	env.fog_light_color = Color(0.66, 0.67, 0.69)
	env.fog_density = 0.0016
	if _painted:  # 205: цвет моделей ближе к приглушённой подложке
		env.adjustment_enabled = true
		env.adjustment_saturation = 0.85
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -55, 0)  # сбоку-слева: фасад и боковая стена домов различаются по свету
	sun.light_energy = 1.15 if not _painted else 0.8  # 205: пасмурно — солнце слабее
	sun.light_angular_distance = 0.0 if not _painted else 1.5  # 205: мягкие края теней
	sun.light_color = Color(0.92, 0.9, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	add_child(sun)


func _camera() -> void:
	var camera := Camera3D.new()
	_cam = camera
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
	elif not _layout:
		# 205: ловец теней — прозрачная земля, видна только тень зданий на нарисованной земле.
		var plane := PlaneMesh.new()
		plane.size = Vector2(240, 240)
		var catcher := MeshInstance3D.new()
		catcher.mesh = plane
		catcher.position = Vector3(0, 0.01, -40)
		catcher.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = _catcher_shader()
		mat.set_shader_parameter("tint", Color(SHADOW_TINT, SHADOW_ALPHA))
		catcher.material_override = mat
		add_child(catcher)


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
func _model(path: String, pos: Vector3, height: float, yaw: float, title := "") -> Node3D:
	if not ResourceLoader.exists(path):
		_house(pos, Vector3(height * 0.8, height * 0.8, height * 0.7), yaw)
		return null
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
	_hoverable(node, k, title)
	if _painted:
		_skirt(holder, Vector2(box.size.x, box.size.z) * k, height)
	return holder


## 205: ловец теней: цвет SHADOW_TINT, непрозрачность — сколько солнца закрыто (рассеянный свет не мешает).
func _catcher_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled;
uniform vec4 tint : source_color;
void fragment() { ALBEDO = vec3(0.0); EMISSION = tint.rgb; ALPHA = 0.0; }
void light() { ALPHA = max(ALPHA, (1.0 - ATTENUATION) * tint.a); }
"""
	return sh


## 205: основание здания в нарисованной земле — тёмное пятно контакта и трава по периметру цвета земли с подложки.
func _skirt(holder: Node3D, size: Vector2, height: float) -> void:
	var foot := size * SKIRT_FOOT  # рамка модели шире стен: свесы крыш
	var spot := PlaneMesh.new()
	spot.size = foot * 1.35
	if _contact_shader == null:
		_contact_shader = Shader.new()
		# Тёмный прямоугольник со скруглённым мягким краем: темно до стен (inner), дальше гаснет.
		_contact_shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
uniform vec4 tint : source_color;
uniform float inner = 0.7;
void fragment() {
	vec2 d = abs(UV - 0.5) * 2.0;
	float f = length(max(d - vec2(inner), vec2(0.0))) / (1.0 - inner);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * (1.0 - smoothstep(0.0, 1.0, f));
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _contact_shader
	mat.set_shader_parameter("tint", Color(SHADOW_TINT, CONTACT_ALPHA))
	mat.set_shader_parameter("inner", 0.95 / 1.35)
	var contact := MeshInstance3D.new()
	contact.mesh = spot
	contact.material_override = mat
	contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact.position.y = 0.03
	holder.add_child(contact)
	# Трава: пучки вдоль периметра, цвет каждого — цвет подложки в этой точке экрана.
	if _tuft == null:
		_tuft = _make_tuft()
	var blade := height * GRASS_PER_HEIGHT
	var pts: Array[Vector3] = []
	var half := foot * 0.5
	var corners := [Vector3(-half.x, 0, -half.y), Vector3(half.x, 0, -half.y), Vector3(half.x, 0, half.y), Vector3(-half.x, 0, half.y)]
	for i in 4:  # кусты травы с прогалами, а не сплошная полоса
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var n := int(a.distance_to(b) / (blade * 2.5))
		for j in n:
			if _rng.randf() < 0.35:
				continue
			var c := a.lerp(b, (j + _rng.randf()) / n)
			var out := c.normalized()
			for _k in _rng.randi_range(3, 7):
				var off := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * blade * 0.7
				pts.append(c + off + out * _rng.randf_range(-0.2, 0.5) * blade)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _tuft
	mm.instance_count = pts.size()
	for i in pts.size():
		var t := Transform3D(Basis(Vector3.UP, _rng.randf_range(0, TAU)).scaled(Vector3.ONE * blade * _rng.randf_range(0.6, 1.2)), pts[i])
		mm.set_instance_transform(i, t)
		mm.set_instance_color(i, _ground_color(holder.to_global(pts[i])) * _rng.randf_range(0.75, 0.95))
	var grass := MultiMeshInstance3D.new()
	grass.multimesh = mm
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gmat := StandardMaterial3D.new()
	gmat.vertex_color_use_as_albedo = true
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED  # цвет как на подложке, без своего света
	gmat.vertex_color_is_srgb = true  # цвет взят из картинки (sRGB)
	grass.material_override = gmat
	holder.add_child(grass)


## Пучок травы высотой 1: тонкие травинки вразлёт, у корня темнее.
func _make_tuft() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 9:
		var ang := rng.randf_range(0, TAU)
		var dir := Vector3(cos(ang), 0, sin(ang))
		var side := dir.cross(Vector3.UP) * rng.randf_range(0.07, 0.12)
		var root := dir * rng.randf_range(0.0, 0.25)
		var tip := root + dir * rng.randf_range(0.15, 0.45) + Vector3.UP * rng.randf_range(0.6, 1.0)
		st.set_color(Color(0.55, 0.55, 0.55))
		st.add_vertex(root - side)
		st.set_color(Color(0.55, 0.55, 0.55))
		st.add_vertex(root + side)
		st.set_color(Color(1.05, 1.05, 1.05))
		st.add_vertex(tip)
	st.generate_normals()
	return st.commit()


## Цвет нарисованной земли в точке мира: проекция камерой в кадр подложки (подложка растянута на ширину окна).
func _ground_color(world: Vector3) -> Color:
	if _backdrop_img == null:
		_backdrop_img = (load(BACKDROP) as Texture2D).get_image()
		if _backdrop_img.is_compressed():
			_backdrop_img.decompress()
	var view := get_viewport().get_visible_rect().size
	var px := _cam.unproject_position(world)
	var k := _backdrop_img.get_width() / view.x
	var ix := clampi(int(px.x * k), 0, _backdrop_img.get_width() - 1)
	var iy := clampi(int((px.y - view.y * 0.5) * k + _backdrop_img.get_height() * 0.5), 0, _backdrop_img.get_height() - 1)
	return _backdrop_img.get_pixel(ix, iy)


## 208: здание откликается на наведение — обводка по силуэту (стенсил-обводка материала), выбор лучом по сетке.
func _hoverable(node: Node3D, k: float, title: String) -> void:
	var body := StaticBody3D.new()
	node.add_child(body)
	var mats: Array[BaseMaterial3D] = []
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var shape := CollisionShape3D.new()
		shape.shape = m.mesh.create_trimesh_shape()
		body.add_child(shape)
		shape.global_transform = m.global_transform
		for i in m.mesh.get_surface_count():
			var mat := m.get_active_material(i) as BaseMaterial3D
			if mat == null:
				continue
			mat = mat.duplicate()
			mat.stencil_color = OUTLINE_COLOR
			mat.stencil_outline_thickness = OUTLINE_M / k  # обводка растёт в осях модели — делим на масштаб
			m.set_surface_override_material(i, mat)
			mats.append(mat)
	# Выбор лучом на щелчке шлёт «ушла/пришла» в одном кадре: применяем последнее состояние в конце кадра.
	var hover := {"on": false}
	body.mouse_entered.connect(func() -> void:
		hover.on = true
		_outline.call_deferred(mats, hover))
	body.mouse_exited.connect(func() -> void:
		hover.on = false
		_outline.call_deferred(mats, hover))
	body.input_event.connect(func(_c: Node, event: InputEvent, _p: Vector3, _n: Vector3, _i: int) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_open_menu(title))


## 213: меню здания — пока только название. 214: пергамент между двумя дубовыми рейками, как висящий свиток.
func _open_menu(title: String) -> void:
	_close_menu()
	_menu = CanvasLayer.new()
	_menu.layer = 50
	var scroll := VBoxContainer.new()
	scroll.add_theme_constant_override("separation", -MENU_ROD_OVERLAP)  # рейки лежат на краях листа
	scroll.set_anchors_preset(Control.PRESET_CENTER_TOP)
	scroll.grow_horizontal = Control.GROW_DIRECTION_BOTH
	scroll.offset_top = 70
	var sheet := PanelContainer.new()
	var paper := StyleBoxTexture.new()
	paper.texture = MENU_PARCHMENT
	paper.set_texture_margin_all(24)  # тёмные края листа не растягиваются
	paper.content_margin_left = 36
	paper.content_margin_right = 14
	paper.content_margin_top = 12 + MENU_ROD_OVERLAP
	paper.content_margin_bottom = 12 + MENU_ROD_OVERLAP
	sheet.add_theme_stylebox_override("panel", paper)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Times New Roman", "serif"])
	var label := Label.new()
	label.text = title
	label.add_theme_font_override("font", serif)
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", MENU_INK)
	row.add_child(label)
	var close := Button.new()
	close.text = "×"
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.add_theme_font_override("font", serif)
	close.add_theme_font_size_override("font_size", 28)
	for state in ["font_color", "font_pressed_color", "font_focus_color"]:
		close.add_theme_color_override(state, MENU_INK)
	close.add_theme_color_override("font_hover_color", MENU_INK_HOVER)
	close.pressed.connect(_close_menu)
	row.add_child(close)
	sheet.add_child(row)
	var side := MarginContainer.new()  # лист уже реек: концы реек с набалдашниками выступают
	side.add_theme_constant_override("margin_left", MENU_ROD_OUT)
	side.add_theme_constant_override("margin_right", MENU_ROD_OUT)
	side.add_child(sheet)
	scroll.add_child(_menu_rod())
	scroll.add_child(side)
	scroll.add_child(_menu_rod())
	_menu.add_child(scroll)
	add_child(_menu)
	side.z_index = -1  # лист под рейками


func _menu_rod() -> NinePatchRect:
	var rod := NinePatchRect.new()
	rod.texture = MENU_ROD
	rod.patch_margin_left = 30  # железные наконечники не растягиваются
	rod.patch_margin_right = 30
	rod.custom_minimum_size.y = MENU_ROD.get_height()
	rod.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rod


func _close_menu() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null


## Меню закрывается по Esc; щелчок мимо — в `_backdrop()`.
func _unhandled_input(event: InputEvent) -> void:
	if _menu and event.is_action_pressed("ui_cancel"):
		_close_menu()
		get_viewport().set_input_as_handled()


func _outline(mats: Array[BaseMaterial3D], hover: Dictionary) -> void:
	var mode := BaseMaterial3D.STENCIL_MODE_OUTLINE if hover.on else BaseMaterial3D.STENCIL_MODE_DISABLED
	for mat in mats:
		if mat.stencil_mode != mode:
			mat.stencil_mode = mode


## 202: готовые постройки замка людей на местах с references/town/castle-panorama-v2.jpg 
func _v2_buildings() -> void:
	_model("res://assets/town/hall.glb", HALL_POS, 12.0, HALL_YAW, "Ратуша")  # 2. Ратуша
	# 10. Кузница — пристроена перед фасадом ратуши (решение пользователя), открытой стороной к площади.
	_model("res://assets/town/forge.glb", HALL_POS + FORGE_AT.rotated(Vector3.UP, HALL_YAW), 9.0, HALL_YAW + FORGE_TURN, "Кузница")
	_model("res://assets/town/house1.glb", Vector3(28, 0, -33), 16.0, TAVERN_YAW, "Таверна")  # 5. Таверна
	_model("res://assets/town/market.glb", Vector3(3, 0, -30), 8.0, MARKET_YAW, "Рынок")  # 4. Рынок — павильон в центре площади, как на v2
	_model("res://assets/town/well.glb", Vector3(13, 0, -18), 5.0, WELL_YAW, "Колодец")  # 11. Колодец — справа на площади, ближе к зрителю, как на v2
	_model("res://assets/town/kennel.glb", KENNEL_POS, 6.0, KENNEL_YAW, "Псарня")  # 8. Псарня — домик, будки и плетень справа от колодца, как на v2
	# 1. Цитадель — на вершине нарисованного холма, куда ведёт дорога. Холм на подложке выше взгляда камеры:
	# без наклона снизу видно днище — наклоняем верх к камере, как замок нарисован (вид чуть сверху).
	var citadel := _model("res://assets/town/citadel.glb", CITADEL_POS, 55.0, CITADEL_YAW, "Цитадель")
	if citadel:
		var to_cam := Vector3(-CITADEL_POS.x, 0, 9.0 - CITADEL_POS.z).normalized()
		citadel.basis = Basis(Vector3.UP.cross(to_cam).normalized(), CITADEL_TILT) * citadel.basis


# --- холмы (только без подложки) -------------------------------------------------------------------------------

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


# --- река ----------------------------------------------------------------------------

func _river() -> void:
	var river := PlaneMesh.new()
	river.size = Vector2(26, 260)
	var water := _add(river, WATER, Vector3(-66, 0.05, -90))
	water.rotation.y = 0.35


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
