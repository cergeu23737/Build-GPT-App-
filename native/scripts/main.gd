extends Node3D

# NEXUS native runtime 4.0.0

const ACCOUNTS_SCRIPT = preload("res://scripts/accounts.gd")
const PORT := 24560
const SPEED := 7.0
const JUMP_VELOCITY := 8.5

var accounts = ACCOUNTS_SCRIPT.new()
var player: CharacterBody3D
var camera: Camera3D
var velocity_y := 0.0
var on_floor := false
var started := false
var elapsed := 0.0
var platforms: Array[Dictionary] = []
var checkpoint := Vector3(0, 0.9, 0)
var active_finish_z := 19.0
var room_members: Dictionary = {}
var remote_players: Dictionary = {}
var net_sync_timer := 0.0
var room_name := "LOCAL"
var active_role := "Игрок"
var move_vector := Vector2.ZERO
var touch_forward := false
var touch_back := false
var touch_left := false
var touch_right := false
var ui_status: Label
var fps_label: Label
var fps_elapsed := 0.0
var progress_label: Label
var map_elapsed := 0.0
var map_coins := 0
var map_finished := false
var active_map_name := ""
var collectibles: Array[Area3D] = []
var map_records: Dictionary = {}
const RECORDS_PATH := "user://nexus_records.json"
var chat_log: RichTextLabel
var chat_input: LineEdit
var target_input: LineEdit
var nickname_input: LineEdit
var role_label: Label
var role_button: Button
var login_panel: PanelContainer
var game_ui: Control
var touch_controls: Array[Control] = []
var editor_button: Button
var add_block_button: Button
var save_map_button: Button
var hub_layer: CanvasLayer
var hub_screen: Control
var avatar_screen: Control
var worlds_screen: Control
var world_list: VBoxContainer
var world_name_input: LineEdit
var world_library: Dictionary = {}
var face_picker: FileDialog
var avatar_torso: MeshInstance3D
var avatar_head: MeshInstance3D
var avatar_face: MeshInstance3D
var avatar_hat: MeshInstance3D
var avatar_skin_parts: Array[MeshInstance3D] = []
var avatar_preview_container: SubViewportContainer
var avatar_preview_viewport: SubViewport
var avatar_preview_root: Node3D
var avatar_preview_model: Node3D
var avatar_color := Color("#62e5ff")
var avatar_skin_color := Color("#e6b995")
var avatar_hat_style := 0
var editor_mode := false
var placed_blocks: Array[Dictionary] = []
const MAP_SAVE_PATH := "user://nexus_map.json"
const WORLD_LIBRARY_PATH := "user://nexus_worlds.json"

func _ready() -> void:
    _load_map_records()
    _build_world()
    _build_player()
    _build_ui()
    _build_hub()
    _load_avatar_settings()
    _load_world_library()
    multiplayer.peer_connected.connect(_peer_connected)
    multiplayer.connected_to_server.connect(_connected_to_server)
    multiplayer.peer_disconnected.connect(_peer_disconnected)
    ui_status.text = "автономный режим · интернет не требуется"

func _build_world() -> void:
    var env := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    environment.sky = Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color("#10284a")
    sky_mat.sky_horizon_color = Color("#426b91")
    sky_mat.ground_bottom_color = Color("#080e1b")
    sky_mat.ground_horizon_color = Color("#253a55")
    environment.sky.sky_material = sky_mat
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("#9bbde0")
    environment.ambient_light_energy = 0.7
    env.environment = environment
    add_child(env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-52, -28, 0)
    sun.light_energy = 1.4
    sun.shadow_enabled = false
    add_child(sun)

    _build_obby_level()

func _build_obby_level() -> void:
    _platform("Старт", Vector3(0, -0.45, 0), Vector3(8, 0.8, 8), Color("#203b60"))
    _platform("Чекпоинт 1", Vector3(0, 0, 5), Vector3(2.4, 0.45, 2), Color("#25d9b0"))
    _platform("Движущаяся 1", Vector3(2.8, 0.35, 8), Vector3(2, 0.45, 2), Color("#328fe8"), "moving")
    _platform("Исчезающая", Vector3(0, 0.7, 11), Vector3(2, 0.45, 2), Color("#ff805e"), "vanish")
    _platform("Движущаяся 2", Vector3(-2.8, 1, 14), Vector3(2, 0.45, 2), Color("#9875ff"), "moving")
    _platform("Чекпоинт 2", Vector3(0, 1.15, 17), Vector3(2.5, 0.5, 2.5), Color("#25d9b0"))
    _platform("Финиш", Vector3(0, 1.8, 21), Vector3(3.5, 0.5, 3), Color("#ffd36c"))
    var portal := MeshInstance3D.new()
    portal.name = "FinishPortal"
    var ring := TorusMesh.new()
    ring.inner_radius = 0.9
    ring.outer_radius = 1.08
    portal.mesh = ring
    portal.position = Vector3(0, 3.1, 22)
    portal.material_override = _mat(Color("#62f4d0"), 1.8)
    add_child(portal)

func _clear_world_geometry() -> void:
    for collectible in collectibles:
        if is_instance_valid(collectible):
            collectible.queue_free()
    collectibles.clear()
    for item in platforms.duplicate():
        var body: StaticBody3D = item.node
        if is_instance_valid(body):
            body.queue_free()
    platforms.clear()
    placed_blocks.clear()
    var portal := get_node_or_null("FinishPortal")
    if portal:
        portal.queue_free()

func _build_sandbox_world() -> void:
    _clear_world_geometry()
    _platform("Площадка мира", Vector3(0, -0.45, 0), Vector3(14, 0.8, 14), Color("#203b60"))
    checkpoint = Vector3(0, 0.9, 0)
    player.global_position = checkpoint
    player.velocity = Vector3.ZERO


func _mat(color: Color, emission := 0.15) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.metallic = 0.12
    material.roughness = 0.48
    material.emission_enabled = true
    material.emission = color
    material.emission_energy_multiplier = emission
    return material

func _platform(label: String, pos: Vector3, size: Vector3, color: Color, kind := "static") -> void:
    var body := StaticBody3D.new()
    body.name = label
    body.position = pos
    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    mesh.material_override = _mat(color)
    body.add_child(mesh)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collision.shape = shape
    body.add_child(collision)
    add_child(body)
    platforms.append({"node": body, "kind": kind, "base": pos, "phase": platforms.size() * 0.8, "hidden": 0.0})

func _build_player() -> void:
    player = CharacterBody3D.new()
    player.name = "LocalPlayer"
    player.position = checkpoint
    var avatar := Node3D.new()
    avatar.name = "AvatarModel"
    player.add_child(avatar)

    avatar_torso = MeshInstance3D.new()
    var torso_mesh := BoxMesh.new()
    torso_mesh.size = Vector3(0.78, 0.92, 0.38)
    avatar_torso.mesh = torso_mesh
    avatar_torso.position.y = 0.88
    avatar_torso.material_override = _mat(avatar_color, 0.35)
    avatar.add_child(avatar_torso)

    avatar_head = MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.29
    head_mesh.height = 0.58
    avatar_head.mesh = head_mesh
    avatar_head.position = Vector3(0, 1.58, 0)
    avatar_head.material_override = _mat(Color("#e6b995"), 0.08)
    avatar_head.material_override = _mat(avatar_skin_color, 0.08)
    avatar_skin_parts.append(avatar_head)
    avatar.add_child(avatar_head)

    avatar_hat = MeshInstance3D.new()
    var hat_mesh := CylinderMesh.new()
    hat_mesh.top_radius = 0.22
    hat_mesh.bottom_radius = 0.32
    hat_mesh.height = 0.18
    avatar_hat.mesh = hat_mesh
    avatar_hat.position.y = 1.88
    avatar_hat.material_override = _mat(Color("#ffcf70"), 0.25)
    avatar_hat.visible = false
    avatar.add_child(avatar_hat)

    var face_mesh := QuadMesh.new()
    face_mesh.size = Vector2(0.32, 0.25)
    avatar_face = MeshInstance3D.new()
    avatar_face.mesh = face_mesh
    avatar_face.position = Vector3(0, 1.59, -0.255)
    avatar_face.rotation.y = PI
    avatar_face.material_override = _mat(Color("#ffffff"), 0.0)
    avatar.add_child(avatar_face)

    for side in [-1.0, 1.0]:
        var leg := MeshInstance3D.new()
        var leg_mesh := CapsuleMesh.new()
        leg_mesh.radius = 0.13
        leg_mesh.height = 0.72
        leg.mesh = leg_mesh
        leg.position = Vector3(side * 0.2, 0.27, 0)
        leg.material_override = _mat(Color("#263b59"), 0.08)
        avatar.add_child(leg)
        var arm := MeshInstance3D.new()
        var arm_mesh := CapsuleMesh.new()
        arm_mesh.radius = 0.105
        arm_mesh.height = 0.72
        arm.mesh = arm_mesh
        arm.position = Vector3(side * 0.49, 0.9, 0)
        arm.rotation.z = side * -0.12
        arm.material_override = _mat(avatar_skin_color, 0.08)
        avatar_skin_parts.append(arm)
        avatar.add_child(arm)

    var collision := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = 0.34
    shape.height = 1.45
    collision.shape = shape
    collision.position.y = 0.72
    player.add_child(collision)
    add_child(player)

    camera = Camera3D.new()
    camera.current = true
    add_child(camera)
    camera.global_position = player.global_position + Vector3(0, 5, -9)
    camera.look_at(player.global_position + Vector3(0, 1, 3), Vector3.UP)

func _build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    game_ui = Control.new()
    game_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(game_ui)

    var top := Label.new()
    top.text = "N E X U S     ·     LOCAL GAME"
    top.position = Vector2(18, 14)
    top.add_theme_font_size_override("font_size", 20)
    game_ui.add_child(top)
    fps_label = Label.new()
    fps_label.position = Vector2(270, 17)
    fps_label.add_theme_font_size_override("font_size", 14)
    game_ui.add_child(fps_label)
    progress_label = Label.new()
    progress_label.position = Vector2(430, 17)
    progress_label.add_theme_font_size_override("font_size", 14)
    game_ui.add_child(progress_label)

    ui_status = Label.new()
    ui_status.position = Vector2(18, 46)
    ui_status.add_theme_font_size_override("font_size", 13)
    game_ui.add_child(ui_status)

    role_label = Label.new()
    role_label.position = Vector2(18, 70)
    role_label.add_theme_font_size_override("font_size", 13)
    game_ui.add_child(role_label)

    var panel := PanelContainer.new()
    panel.position = Vector2(18, 108)
    panel.custom_minimum_size = Vector2(280, 0)
    var controls := VBoxContainer.new()
    panel.add_child(controls)
    game_ui.add_child(panel)
    var menu_btn := Button.new()
    menu_btn.text = "← ГЛАВНОЕ МЕНЮ"
    menu_btn.pressed.connect(_return_to_hub)
    controls.add_child(menu_btn)
    var room_title := Label.new()
    room_title.text = "ЛОКАЛЬНАЯ КОМНАТА"
    controls.add_child(room_title)
    var host_btn := Button.new()
    host_btn.text = "создать комнату (этот телефон — хост)"
    host_btn.pressed.connect(_host_room)
    controls.add_child(host_btn)
    var address := LineEdit.new()
    address.name = "AddressInput"
    address.placeholder_text = "IP хоста в Wi-Fi, например 192.168.1.5"
    controls.add_child(address)
    var join_btn := Button.new()
    join_btn.text = "подключиться к комнате"
    join_btn.pressed.connect(func(): _join_room(address.text.strip_edges()))
    controls.add_child(join_btn)

    chat_log = RichTextLabel.new()
    chat_log.custom_minimum_size = Vector2(260, 100)
    chat_log.scroll_following = true
    chat_log.bbcode_enabled = false
    chat_log.text = "чат комнаты появится после подключения."
    controls.add_child(chat_log)
    chat_input = LineEdit.new()
    chat_input.placeholder_text = "сообщение в LAN-чат…"
    controls.add_child(chat_input)
    var send_btn := Button.new()
    send_btn.text = "отправить"
    send_btn.pressed.connect(_send_chat)
    controls.add_child(send_btn)

    target_input = LineEdit.new()
    target_input.placeholder_text = "ник игрока для управления ролью"
    target_input.hide()
    controls.add_child(target_input)
    role_button = Button.new()
    role_button.text = "назначить администратором"
    role_button.pressed.connect(_promote_target)
    role_button.hide()
    controls.add_child(role_button)
    var demote_btn := Button.new()
    demote_btn.text = "снять права администратора"
    demote_btn.pressed.connect(_demote_target)
    demote_btn.hide()
    controls.add_child(demote_btn)
    var kick_btn := Button.new()
    kick_btn.text = "исключить игрока из комнаты"
    kick_btn.pressed.connect(_kick_target)
    kick_btn.hide()
    controls.add_child(kick_btn)
    editor_button = Button.new()
    editor_button.text = "открыть редактор карт"
    editor_button.pressed.connect(_toggle_editor)
    editor_button.hide()
    controls.add_child(editor_button)
    add_block_button = Button.new()
    add_block_button.text = "поставить платформу впереди"
    add_block_button.pressed.connect(_place_custom_block)
    add_block_button.hide()
    controls.add_child(add_block_button)
    save_map_button = Button.new()
    save_map_button.text = "сохранить мою карту"
    save_map_button.pressed.connect(_save_custom_blocks)
    save_map_button.hide()
    controls.add_child(save_map_button)
    var login := PanelContainer.new()
    login.set_anchors_preset(Control.PRESET_CENTER)
    login.position = Vector2(-150, -100)
    login.custom_minimum_size = Vector2(300, 200)
    login_panel = login
    var login_box := VBoxContainer.new()
    login.add_child(login_box)
    var login_title := Label.new()
    login_title.text = "NEXUS · ЛОКАЛЬНЫЙ ПРОФИЛЬ"
    login_box.add_child(login_title)
    nickname_input = LineEdit.new()
    nickname_input.placeholder_text = "никнейм"
    login_box.add_child(nickname_input)
    var enter := Button.new()
    enter.text = "создать профиль / войти"
    enter.pressed.connect(_login)
    login_box.add_child(enter)
    var note := Label.new()
    note.text = "профили и роли хранятся только на этом устройстве."
    note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    login_box.add_child(note)
    game_ui.add_child(login)

    _add_touch_button("◀", Vector2(20, -90), Vector2(64, 64), func(v): touch_left = v)
    _add_touch_button("▶", Vector2(158, -90), Vector2(64, 64), func(v): touch_right = v)
    _add_touch_button("▲", Vector2(89, -158), Vector2(64, 64), func(v): touch_forward = v)
    _add_touch_button("▼", Vector2(89, -22), Vector2(64, 64), func(v): touch_back = v)
    _add_touch_button("ПРЫЖОК", Vector2(-112, -80), Vector2(100, 72), _touch_jump)


func _build_hub() -> void:
    hub_layer = CanvasLayer.new()
    hub_layer.layer = 5
    add_child(hub_layer)
    hub_screen = Control.new()
    hub_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    hub_layer.add_child(hub_screen)

    var background := ColorRect.new()
    background.color = Color("#081321")
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    hub_screen.add_child(background)

    var title := Label.new()
    title.text = "NEXUS"
    title.position = Vector2(28, 22)
    title.add_theme_font_size_override("font_size", 38)
    title.add_theme_color_override("font_color", Color("#e9f4ff"))
    hub_screen.add_child(title)

    var subtitle := Label.new()
    subtitle.text = "ИГРОВАЯ ПЛАТФОРМА"
    subtitle.position = Vector2(31, 68)
    subtitle.add_theme_font_size_override("font_size", 12)
    subtitle.add_theme_color_override("font_color", Color("#75a8d8"))
    hub_screen.add_child(subtitle)

    var profile := Label.new()
    profile.name = "HubProfile"
    profile.text = "локальный профиль"
    profile.position = Vector2(30, 105)
    profile.add_theme_font_size_override("font_size", 15)
    hub_screen.add_child(profile)

    var menu := VBoxContainer.new()
    menu.position = Vector2(28, 160)
    menu.custom_minimum_size = Vector2(300, 0)
    menu.add_theme_constant_override("separation", 12)
    hub_screen.add_child(menu)

    var play := Button.new()
    play.text = "▶   ИГРАТЬ"
    play.custom_minimum_size = Vector2(290, 58)
    play.add_theme_font_size_override("font_size", 20)
    play.pressed.connect(_start_game)
    menu.add_child(play)

    var avatar_btn := Button.new()
    avatar_btn.text = "✦   МОЙ ПЕРСОНАЖ"
    avatar_btn.custom_minimum_size = Vector2(290, 52)
    avatar_btn.pressed.connect(_show_avatar_editor)
    menu.add_child(avatar_btn)

    var games := Button.new()
    games.text = "МИРЫ И РЕЖИМЫ"
    games.custom_minimum_size = Vector2(290, 48)
    games.pressed.connect(_show_worlds)
    menu.add_child(games)

    var create_world := Button.new()
    create_world.text = "СОЗДАТЬ СВОЙ МИР"
    create_world.custom_minimum_size = Vector2(290, 48)
    create_world.pressed.connect(_show_worlds)
    menu.add_child(create_world)

    var rooms := Button.new()
    rooms.text = "КОМНАТЫ И СЕТЕВАЯ ИГРА"
    rooms.custom_minimum_size = Vector2(290, 48)
    rooms.pressed.connect(_start_game)
    menu.add_child(rooms)

    var footer := Label.new()
    footer.text = "NEXUS 4.0.0 · локальный профиль"
    footer.position = Vector2(28, 0)
    footer.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    footer.position = Vector2(28, -34)
    footer.add_theme_color_override("font_color", Color("#7890aa"))
    hub_screen.add_child(footer)

    avatar_screen = Control.new()
    avatar_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    avatar_screen.hide()
    hub_layer.add_child(avatar_screen)
    var avatar_bg := ColorRect.new()
    avatar_bg.color = Color("#0b1727")
    avatar_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    avatar_screen.add_child(avatar_bg)
    var avatar_title := Label.new()
    avatar_title.text = "МОЙ ПЕРСОНАЖ"
    avatar_title.position = Vector2(24, 22)
    avatar_title.add_theme_font_size_override("font_size", 26)
    avatar_screen.add_child(avatar_title)

    avatar_preview_container = SubViewportContainer.new()
    avatar_preview_container.position = Vector2(350, 105)
    avatar_preview_container.size = Vector2(230, 330)
    avatar_preview_container.stretch = true
    avatar_screen.add_child(avatar_preview_container)
    avatar_preview_viewport = SubViewport.new()
    avatar_preview_viewport.size = Vector2i(460, 660)
    avatar_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    avatar_preview_container.add_child(avatar_preview_viewport)
    avatar_preview_root = Node3D.new()
    avatar_preview_viewport.add_child(avatar_preview_root)
    var preview_camera := Camera3D.new()
    preview_camera.position = Vector3(0, 1.2, -3.2)
    preview_camera.look_at(Vector3(0, 1.0, 0), Vector3.UP)
    preview_camera.current = true
    avatar_preview_root.add_child(preview_camera)
    var preview_light := DirectionalLight3D.new()
    preview_light.rotation_degrees = Vector3(-35, -25, 0)
    preview_light.light_energy = 1.4
    avatar_preview_root.add_child(preview_light)
    _refresh_avatar_preview()

    var preview := Label.new()
    preview.text = "выбери цвет одежды и своё лицо"
    preview.position = Vector2(26, 66)
    avatar_screen.add_child(preview)

    var colors := HBoxContainer.new()
    colors.position = Vector2(24, 112)
    colors.add_theme_constant_override("separation", 8)
    avatar_screen.add_child(colors)
    _add_avatar_color_button(colors, "голубой", Color("#62e5ff"))
    _add_avatar_color_button(colors, "красный", Color("#ff667d"))
    _add_avatar_color_button(colors, "фиолетовый", Color("#a78bfa"))
    _add_avatar_color_button(colors, "зелёный", Color("#52d6a0"))

    var skin_title := Label.new()
    skin_title.text = "ЦВЕТ КОЖИ"
    skin_title.position = Vector2(24, 164)
    avatar_screen.add_child(skin_title)
    var skin_colors := HBoxContainer.new()
    skin_colors.position = Vector2(24, 190)
    skin_colors.add_theme_constant_override("separation", 8)
    avatar_screen.add_child(skin_colors)
    _add_skin_button(skin_colors, "светлый", Color("#f1cfad"))
    _add_skin_button(skin_colors, "средний", Color("#c58e68"))
    _add_skin_button(skin_colors, "тёмный", Color("#80543c"))

    var hat_button := Button.new()
    hat_button.text = "НАДЕТЬ / СНЯТЬ КЕПКУ"
    hat_button.position = Vector2(24, 242)
    hat_button.custom_minimum_size = Vector2(290, 42)
    hat_button.pressed.connect(_toggle_avatar_hat)
    avatar_screen.add_child(hat_button)

    var photo := Button.new()
    photo.text = "ЗАГРУЗИТЬ ФОТО НА ЛИЦО"
    photo.position = Vector2(24, 296)
    photo.custom_minimum_size = Vector2(290, 48)
    photo.pressed.connect(_open_face_picker)
    avatar_screen.add_child(photo)

    var back := Button.new()
    back.text = "← НАЗАД"
    back.position = Vector2(24, 356)
    back.custom_minimum_size = Vector2(140, 44)
    back.pressed.connect(func():
        avatar_screen.hide()
        hub_screen.show()
    )
    avatar_screen.add_child(back)

    worlds_screen = Control.new()
    worlds_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    worlds_screen.hide()
    hub_layer.add_child(worlds_screen)
    var worlds_bg := ColorRect.new()
    worlds_bg.color = Color("#0b1727")
    worlds_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    worlds_screen.add_child(worlds_bg)
    var worlds_title := Label.new()
    worlds_title.text = "МИРЫ NEXUS"
    worlds_title.position = Vector2(24, 20)
    worlds_title.add_theme_font_size_override("font_size", 28)
    worlds_screen.add_child(worlds_title)
    var worlds_hint := Label.new()
    worlds_hint.text = "выбери готовую карту или создай собственную"
    worlds_hint.position = Vector2(26, 60)
    worlds_screen.add_child(worlds_hint)
    world_name_input = LineEdit.new()
    world_name_input.placeholder_text = "название твоего мира"
    world_name_input.position = Vector2(24, 104)
    world_name_input.custom_minimum_size = Vector2(280, 44)
    worlds_screen.add_child(world_name_input)
    var create_world_btn := Button.new()
    create_world_btn.text = "+ СОЗДАТЬ И РЕДАКТИРОВАТЬ"
    create_world_btn.position = Vector2(24, 158)
    create_world_btn.custom_minimum_size = Vector2(280, 48)
    create_world_btn.pressed.connect(_create_world_from_hub)
    worlds_screen.add_child(create_world_btn)
    var worlds_scroll := ScrollContainer.new()
    worlds_scroll.position = Vector2(24, 222)
    worlds_scroll.size = Vector2(310, 350)
    worlds_screen.add_child(worlds_scroll)
    world_list = VBoxContainer.new()
    world_list.custom_minimum_size = Vector2(285, 0)
    world_list.add_theme_constant_override("separation", 8)
    worlds_scroll.add_child(world_list)
    var worlds_back := Button.new()
    worlds_back.text = "← НАЗАД"
    worlds_back.position = Vector2(24, 590)
    worlds_back.custom_minimum_size = Vector2(140, 44)
    worlds_back.pressed.connect(func():
        worlds_screen.hide()
        hub_screen.show()
    )
    worlds_screen.add_child(worlds_back)
    _refresh_world_list()

    face_picker = FileDialog.new()
    face_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
    face_picker.access = FileDialog.ACCESS_FILESYSTEM
    face_picker.filters = PackedStringArray(["*.png, *.jpg, *.jpeg ; изображения"])
    face_picker.file_selected.connect(_set_avatar_face)
    avatar_screen.add_child(face_picker)

func _load_world_library() -> void:
    if not FileAccess.file_exists(WORLD_LIBRARY_PATH):
        return
    var file := FileAccess.open(WORLD_LIBRARY_PATH, FileAccess.READ)
    if file == null:
        return
    var parsed = JSON.parse_string(file.get_as_text())
    if parsed is Dictionary:
        world_library = parsed
    _refresh_world_list()

func _save_world_library() -> void:
    var file := FileAccess.open(WORLD_LIBRARY_PATH, FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify(world_library, "\t"))

func _refresh_world_list() -> void:
    if world_list == null:
        return
    for child in world_list.get_children():
        child.queue_free()
    var built_in_maps := [
        "🏙  Неоновый мегаполис", "❄  Ледяные вершины", "🌋  Ядро вулкана",
        "☁  Небесные острова", "🍬  Конфетная долина", "🏜  Затерянный храм",
        "🚀  Орбитальная станция", "🌴  Джунгли древних", "🌊  Подводный мир",
        "⚙  Фабрика игрушек"
    ]
    for map_id in range(built_in_maps.size()):
        var map_button := Button.new()
        map_button.text = "▶  " + built_in_maps[map_id]
        map_button.custom_minimum_size = Vector2(280, 48)
        map_button.pressed.connect(func(): _start_builtin_map(map_id))
        world_list.add_child(map_button)
    for key in world_library.keys():
        var world_name := str(key)
        var world_button := Button.new()
        world_button.text = "МИР · " + world_name
        world_button.custom_minimum_size = Vector2(280, 48)
        world_button.pressed.connect(func(): _open_saved_world(world_name))
        world_list.add_child(world_button)

func _show_worlds() -> void:
    hub_screen.hide()
    avatar_screen.hide()
    worlds_screen.show()
    _refresh_world_list()

func _create_world_from_hub() -> void:
    var world_name := world_name_input.text.strip_edges()
    if world_name.is_empty():
        world_name = "Мой мир"
    world_name_input.text = world_name
    _build_sandbox_world()
    world_library[world_name] = []
    _save_world_library()
    worlds_screen.hide()
    hub_screen.hide()
    game_ui.show()
    started = true
    editor_mode = true
    editor_button.show()
    editor_button.text = "закрыть редактор карт"
    add_block_button.show()
    save_map_button.show()
    ui_status.text = "создан мир «%s» · добавляй платформы" % world_name

func _open_saved_world(world_name: String) -> void:
    _build_sandbox_world()
    var entries = world_library.get(world_name, [])
    if entries is Array:
        for entry in entries:
            if entry is Dictionary:
                var position := Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0)))
                placed_blocks.append({"x": position.x, "y": position.y, "z": position.z})
                _platform("Моя платформа %d" % placed_blocks.size(), position, Vector3(2, 0.45, 2), Color("#6f9cff"))
    worlds_screen.hide()
    hub_screen.hide()
    game_ui.show()
    started = true
    editor_mode = false
    add_block_button.hide()
    ui_status.text = "открыт мир «%s»" % world_name

func _clear_custom_blocks() -> void:
    for item in platforms.duplicate():
        var body: StaticBody3D = item.node
        if is_instance_valid(body) and str(body.name).begins_with("Моя платформа"):
            body.queue_free()
            platforms.erase(item)
    placed_blocks.clear()

func _refresh_hub_profile() -> void:
    var profile := hub_screen.find_child("HubProfile", true, false) as Label
    if profile:
        profile.text = "%s  ·  %s" % [accounts.current_name, active_role]

func _return_to_hub() -> void:
    started = false
    editor_mode = false
    game_ui.hide()
    worlds_screen.hide()
    avatar_screen.hide()
    hub_screen.show()

func _start_game() -> void:
    _start_builtin_map(0)

func _start_builtin_map(map_id: int) -> void:
    _clear_world_geometry()
    var names := ["Неоновый мегаполис", "Ледяные вершины", "Ядро вулкана", "Небесные острова", "Конфетная долина", "Затерянный храм", "Орбитальная станция", "Джунгли древних", "Подводный мир", "Фабрика игрушек"]
    var palettes := [Color("#38d9ff"), Color("#9de8ff"), Color("#ff7048"), Color("#a78bfa"), Color("#ff91c8"), Color("#d6a35d"), Color("#8b9cff"), Color("#69c982"), Color("#35c9c8"), Color("#f5c84c")]
    var layouts := [
        [0.0, 2.8, 2.8, 0.0, -2.8, -2.8, 0.0, 2.8, 2.8, 0.0, -2.8, 0.0],
        [0.0, -2.8, -2.8, -1.0, 1.8, 2.8, 1.0, -1.8, -2.8, -1.0, 1.8, 0.0],
        [0.0, 0.0, 2.0, 3.0, 1.0, -1.5, -3.0, -2.0, 0.0, 2.0, 3.0, 0.0],
        [0.0, 1.4, -1.4, 1.4, -1.4, 1.4, -1.4, 1.4, -1.4, 1.4, -1.4, 0.0],
        [0.0, -2.0, 0.0, 2.0, 3.0, 1.0, -1.0, -3.0, -2.0, 0.0, 2.0, 0.0],
        [0.0, 2.5, 2.5, 0.0, -2.5, -2.5, 0.0, 2.5, 2.5, 0.0, -2.5, 0.0],
        [0.0, 0.0, 2.7, 2.7, 0.0, -2.7, -2.7, 0.0, 2.7, 2.7, 0.0, 0.0],
        [0.0, -2.7, -1.0, 1.0, 2.7, 1.0, -1.0, -2.7, -1.0, 1.0, 2.7, 0.0],
        [0.0, 2.0, 3.0, 2.0, 0.0, -2.0, -3.0, -2.0, 0.0, 2.0, 3.0, 0.0],
        [0.0, -1.3, 1.3, -1.3, 1.3, -1.3, 1.3, -1.3, 1.3, -1.3, 1.3, 0.0]
    ]
    map_id = clampi(map_id, 0, 9)
    var accent: Color = palettes[map_id]
    active_map_name = names[map_id]
    active_finish_z = 37.0
    map_elapsed = 0.0
    map_coins = 0
    map_finished = false
    _platform("Старт", Vector3(0, -0.45, 0), Vector3(9, 0.8, 9), Color("#203b60"))
    for i in range(12):
        var z := 4.0 + float(i) * 2.75
        var x := float(layouts[map_id][i])
        var y := 0.12 + float(i) * 0.13
        if map_id in [1, 3, 6]:
            y += sin(float(i) * 0.9) * 0.28
        elif map_id in [2, 5, 9]:
            y += float(i % 3) * 0.18
        var kind := "static"
        if i in [2, 8] or (map_id == 3 and i in [1, 5, 9]):
            kind = "moving"
        elif i in [4, 10] or (map_id == 4 and i in [2, 7]):
            kind = "vanish"
        var label := "Чекпоинт %d" % (i / 4 + 1) if i in [3, 7] else "Платформа %d" % (i + 1)
        var width := 2.8 if i % 3 == 0 else 2.1
        if map_id == 6:
            width = 1.7
        elif map_id == 4:
            width = 2.5
        var block_color := accent if i % 3 != 1 else Color("#f2f6ff")
        _platform(label, Vector3(x, y, z), Vector3(width, 0.48, 2.2), block_color, kind)
        if i in [1, 3, 5, 7, 9, 11]:
            _spawn_collectible(Vector3(x, y + 1.25, z))
    _platform("Финишная площадка", Vector3(0, 2.2, active_finish_z), Vector3(5, 0.7, 5), Color("#ffd36c"))
    for side in [-1.0, 1.0]:
        var pillar_color := accent.darkened(0.22)
        if map_id in [0, 6, 9]:
            _platform("Тематическая башня", Vector3(side * 7.0, 2.5, 12.0), Vector3(1.2, 5.0, 1.2), pillar_color)
            _platform("Тематическая башня", Vector3(side * 7.0, 2.5, 25.0), Vector3(1.2, 5.0, 1.2), pillar_color)
        elif map_id in [1, 2]:
            _platform("Тематический утёс", Vector3(side * 7.0, 1.0, 18.0), Vector3(2.0, 8.0, 3.0), pillar_color)
        elif map_id in [3, 8]:
            _platform("Парящий монолит", Vector3(side * 6.0, 4.5, 19.0), Vector3(1.4, 1.4, 1.4), pillar_color)
        else:
            _platform("Тематическая декорация", Vector3(side * 7.0, 2.5, 19.0), Vector3(2.0, 3.5, 2.0), pillar_color)
    var portal := MeshInstance3D.new()
    portal.name = "FinishPortal"
    var ring := TorusMesh.new()
    ring.inner_radius = 1.0
    ring.outer_radius = 1.22
    portal.mesh = ring
    portal.position = Vector3(0, 4.0, active_finish_z)
    portal.material_override = _mat(Color("#62f4d0"), 1.8)
    add_child(portal)
    checkpoint = Vector3(0, 0.9, 0)
    player.global_position = checkpoint
    player.velocity = Vector3.ZERO
    velocity_y = 0.0
    hub_screen.hide()
    avatar_screen.hide()
    worlds_screen.hide()
    game_ui.show()
    started = true
    editor_mode = false
    add_block_button.hide()
    if active_role in ["Владелец", "Администратор"]:
        editor_button.show()
        editor_button.text = "открыть редактор карт"
    else:
        editor_button.hide()
    save_map_button.hide()
    ui_status.text = "карта: %s · собери кристаллы и доберись до портала!" % active_map_name
    _update_progress_hud()

func _spawn_collectible(position: Vector3) -> void:
    var pickup := Area3D.new()
    pickup.name = "Кристалл"
    pickup.position = position
    pickup.collision_layer = 0
    pickup.collision_mask = 1
    var mesh := MeshInstance3D.new()
    var crystal := SphereMesh.new()
    crystal.radius = 0.28
    crystal.height = 0.62
    mesh.mesh = crystal
    mesh.material_override = _mat(Color("#ffe36e"), 1.5)
    pickup.add_child(mesh)
    var collision := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 0.72
    collision.shape = sphere
    pickup.add_child(collision)
    pickup.body_entered.connect(func(body: Node3D):
        if body == player:
            map_coins += 1
            pickup.queue_free()
            collectibles.erase(pickup)
            _update_progress_hud()
            ui_status.text = "кристалл найден! всего: %d" % map_coins
    )
    add_child(pickup)
    collectibles.append(pickup)

func _update_progress_hud() -> void:
    if progress_label:
        progress_label.text = "◆ %d/6   ·   ⏱ %s" % [map_coins, _format_time(map_elapsed)]

func _format_time(value: float) -> String:
    var total := int(value)
    return "%02d:%02d" % [int(total / 60), total % 60]

func _load_map_records() -> void:
    if not FileAccess.file_exists(RECORDS_PATH):
        return
    var file := FileAccess.open(RECORDS_PATH, FileAccess.READ)
    if file == null:
        return
    var parsed = JSON.parse_string(file.get_as_text())
    if parsed is Dictionary:
        map_records = parsed

func _save_map_record() -> void:
    var previous := float(map_records.get(active_map_name, 0.0))
    if previous <= 0.0 or map_elapsed < previous:
        map_records[active_map_name] = map_elapsed
        var file := FileAccess.open(RECORDS_PATH, FileAccess.WRITE)
        if file:
            file.store_string(JSON.stringify(map_records, "\t"))
        ui_status.text = "новый личный рекорд на карте «%s»: %s" % [active_map_name, _format_time(map_elapsed)]
    else:
        ui_status.text = "финиш! время: %s · рекорд: %s" % [_format_time(map_elapsed), _format_time(previous)]

func _finish_map() -> void:
    if map_finished:
        return
    map_finished = true
    _save_map_record()
    _update_progress_hud()

func _show_avatar_editor() -> void:
    hub_screen.hide()
    avatar_screen.show()

func _add_avatar_color_button(parent: HBoxContainer, caption: String, color: Color) -> void:
    var button := Button.new()
    button.text = caption
    button.custom_minimum_size = Vector2(72, 42)
    button.pressed.connect(func(): _set_avatar_color(color))
    parent.add_child(button)

func _refresh_avatar_preview() -> void:
    if avatar_preview_root == null or player == null:
        return
    if is_instance_valid(avatar_preview_model):
        avatar_preview_model.queue_free()
    var source := player.get_node_or_null("AvatarModel") as Node3D
    if source:
        avatar_preview_model = source.duplicate() as Node3D
        avatar_preview_model.position = Vector3(0, -0.05, 0)
        avatar_preview_root.add_child(avatar_preview_model)

func _set_avatar_color(color: Color) -> void:
    avatar_color = color
    if avatar_torso:
        avatar_torso.material_override = _mat(color, 0.35)
    _refresh_avatar_preview()
    _save_avatar_settings()

func _add_skin_button(parent: HBoxContainer, caption: String, color: Color) -> void:
    var button := Button.new()
    button.text = caption
    button.custom_minimum_size = Vector2(86, 40)
    button.pressed.connect(func(): _set_avatar_skin(color))
    parent.add_child(button)

func _set_avatar_skin(color: Color) -> void:
    avatar_skin_color = color
    for part in avatar_skin_parts:
        if is_instance_valid(part):
            part.material_override = _mat(color, 0.08)
    _refresh_avatar_preview()
    _save_avatar_settings()

func _toggle_avatar_hat() -> void:
    avatar_hat_style = 0 if avatar_hat_style > 0 else 1
    if avatar_hat:
        avatar_hat.visible = avatar_hat_style > 0
    _refresh_avatar_preview()
    _save_avatar_settings()

func _open_face_picker() -> void:
    face_picker.popup_centered(Vector2i(640, 480))

func _set_avatar_face(path: String) -> void:
    var photo := Image.new()
    var error := photo.load(path)
    if error != OK:
        ui_status.text = "не удалось открыть изображение"
        return
    photo.resize(256, 256, Image.INTERPOLATE_LANCZOS)
    photo.save_png("user://nexus_face.png")
    var texture := ImageTexture.create_from_image(photo)
    var material := StandardMaterial3D.new()
    material.albedo_texture = texture
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    avatar_face.material_override = material
    _refresh_avatar_preview()
    ui_status.text = "фото лица применено только к твоему персонажу"
    _save_avatar_settings()

func _save_avatar_settings() -> void:
    var data := {
        "shirt_color": avatar_color.to_html(true),
        "skin_color": avatar_skin_color.to_html(true),
        "hat_style": avatar_hat_style,
        "face_path": "user://nexus_face.png" if FileAccess.file_exists("user://nexus_face.png") else ""
    }
    var file := FileAccess.open("user://nexus_avatar.json", FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify(data))

func _load_avatar_settings() -> void:
    if not FileAccess.file_exists("user://nexus_avatar.json"):
        return
    var file := FileAccess.open("user://nexus_avatar.json", FileAccess.READ)
    if file == null:
        return
    var data = JSON.parse_string(file.get_as_text())
    if not (data is Dictionary):
        return
    avatar_color = Color.from_string(str(data.get("shirt_color", "#62e5ffff")), Color("#62e5ff"))
    avatar_skin_color = Color.from_string(str(data.get("skin_color", "#e6b995")), Color("#e6b995"))
    avatar_hat_style = int(data.get("hat_style", 0))
    if avatar_torso:
        avatar_torso.material_override = _mat(avatar_color, 0.35)
    for part in avatar_skin_parts:
        if is_instance_valid(part):
            part.material_override = _mat(avatar_skin_color, 0.08)
    if avatar_hat:
        avatar_hat.visible = avatar_hat_style > 0
    var face_path := str(data.get("face_path", ""))
    if not face_path.is_empty() and FileAccess.file_exists(face_path):
        var photo := Image.new()
        if photo.load(face_path) == OK:
            avatar_face.material_override = StandardMaterial3D.new()
            var material := avatar_face.material_override as StandardMaterial3D
            material.albedo_texture = ImageTexture.create_from_image(photo)
            material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
            material.cull_mode = BaseMaterial3D.CULL_DISABLED
    _refresh_avatar_preview()

func _touch_jump(pressed: bool) -> void:
    if pressed:
        _jump()

func _add_touch_button(caption: String, offset: Vector2, size: Vector2, callback: Callable) -> void:
    var button := Button.new()
    button.text = caption
    button.custom_minimum_size = size
    button.hide()
    touch_controls.append(button)
    button.anchor_left = 0.0 if offset.x >= 0 else 1.0
    button.anchor_right = button.anchor_left
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.position = offset
    button.button_down.connect(func(): callback.call(true))
    button.button_up.connect(func(): callback.call(false))
    game_ui.add_child(button)

func _login() -> void:
    if not accounts.login(nickname_input.text):
        ui_status.text = "введи никнейм"
        return
    started = false
    login_panel.hide()
    game_ui.hide()
    hub_screen.show()
    active_role = accounts.current_role
    role_label.text = "ИГРОК: %s  ·  РОЛЬ: %s" % [accounts.current_name, active_role]
    var is_owner := active_role == "Владелец"
    var is_staff := active_role in ["Владелец", "Администратор"]
    role_button.visible = is_owner
    target_input.visible = is_staff
    editor_button.visible = is_staff
    save_map_button.visible = is_staff
    for child in role_button.get_parent().get_children():
        if child is Button and child.text == "снять права администратора":
            child.visible = is_owner
        if child is Button and child.text == "исключить игрока из комнаты":
            child.visible = is_staff
    for touch_control in touch_controls:
        touch_control.show()
    ui_status.text = "профиль сохранён локально · %s" % accounts.current_name
    _refresh_hub_profile()

func _host_room() -> void:
    if not started:
        ui_status.text = "сначала войди в локальный профиль"
        return
    var peer := ENetMultiplayerPeer.new()
    var error := peer.create_server(PORT, 16)
    if error != OK:
        ui_status.text = "не удалось создать комнату: %s" % error
        return
    multiplayer.multiplayer_peer = peer
    room_members[1] = {"nickname": accounts.current_name, "role": "Владелец"}
    active_role = "Владелец"
    role_label.text = "ИГРОК: %s  ·  РОЛЬ: Владелец" % accounts.current_name
    role_button.visible = true
    target_input.visible = true
    editor_button.visible = true
    save_map_button.visible = true
    for control in role_button.get_parent().get_children():
        if control is Button and control.text in ["снять права администратора", "исключить игрока из комнаты"]:
            control.visible = true
    room_name = "NEXUS-%s" % str(randi_range(100, 999))
    var local_ips: Array[String] = []
    for address in IP.get_local_addresses():
        if address.find(":") == -1 and not address.begins_with("127."):
            local_ips.append(address)
    var ip_text := ", ".join(local_ips) if not local_ips.is_empty() else "IP не найден"
    ui_status.text = "хост %s · %s · порт %d" % [room_name, ip_text, PORT]
    _refresh_chat("комната создана на этом устройстве.")

func _join_room(address: String) -> void:
    if not started:
        ui_status.text = "сначала войди в локальный профиль"
        return
    if address.is_empty():
        ui_status.text = "введи локальный IP хоста"
        return
    var peer := ENetMultiplayerPeer.new()
    var error := peer.create_client(address, PORT)
    if error != OK:
        ui_status.text = "ошибка подключения: %s" % error
        return
    multiplayer.multiplayer_peer = peer
    ui_status.text = "подключаемся к %s:%d…" % [address, PORT]

func _peer_connected(id: int) -> void:
    if multiplayer.is_server():
        room_members[id] = {"nickname": "Игрок-%d" % id, "role": "Игрок"}
        _ensure_remote_avatar(id)
        rpc("client_roster", room_members)

func _peer_disconnected(id: int) -> void:
    room_members.erase(id)
    if remote_players.has(id):
        remote_players[id].queue_free()
        remote_players.erase(id)
    if multiplayer.is_server():
        rpc("client_roster", room_members)
    _refresh_chat("игрок отключился.")

func _connected_to_server() -> void:
    rpc_id(1, "server_register", accounts.current_name)

func _ensure_remote_avatar(peer_id: int) -> void:
    if remote_players.has(peer_id):
        return
    var avatar := Node3D.new()
    avatar.name = "RemoteAvatar_%d" % peer_id
    var torso := MeshInstance3D.new()
    var torso_mesh := BoxMesh.new()
    torso_mesh.size = Vector3(0.78, 0.92, 0.38)
    torso.mesh = torso_mesh
    torso.position.y = 0.88
    torso.material_override = _mat(Color("#ffcf70"), 0.2)
    avatar.add_child(torso)
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.29
    head_mesh.height = 0.58
    head.mesh = head_mesh
    head.position.y = 1.58
    head.material_override = _mat(Color("#e6b995"), 0.05)
    avatar.add_child(head)
    for side in [-1.0, 1.0]:
        var leg := MeshInstance3D.new()
        var leg_mesh := CapsuleMesh.new()
        leg_mesh.radius = 0.13
        leg_mesh.height = 0.72
        leg.mesh = leg_mesh
        leg.position = Vector3(side * 0.2, 0.27, 0)
        leg.material_override = _mat(Color("#263b59"), 0.05)
        avatar.add_child(leg)
        var arm := MeshInstance3D.new()
        var arm_mesh := CapsuleMesh.new()
        arm_mesh.radius = 0.105
        arm_mesh.height = 0.72
        arm.mesh = arm_mesh
        arm.position = Vector3(side * 0.49, 0.9, 0)
        arm.material_override = _mat(Color("#e6b995"), 0.05)
        avatar.add_child(arm)
    avatar.position = Vector3(0, 1, 0)
    add_child(avatar)
    remote_players[peer_id] = avatar

@rpc("any_peer", "unreliable")
func server_position(position: Vector3) -> void:
    if not multiplayer.is_server():
        return
    var sender := multiplayer.get_remote_sender_id()
    if room_members.has(sender):
        rpc("client_position", sender, position)

@rpc("authority", "call_local", "unreliable")
func client_position(peer_id: int, position: Vector3) -> void:
    if peer_id == multiplayer.get_unique_id():
        return
    _ensure_remote_avatar(peer_id)
    remote_players[peer_id].global_position = position

@rpc("any_peer", "reliable")
func server_register(nickname: String) -> void:
    if not multiplayer.is_server():
        return
    var id := multiplayer.get_remote_sender_id()
    room_members[id] = {"nickname": nickname.substr(0, 20), "role": "Игрок"}
    _ensure_remote_avatar(id)
    rpc("client_roster", room_members)

@rpc("authority", "call_local", "reliable")
func client_roster(roster: Dictionary) -> void:
    room_members = roster
    for peer_id in roster:
        if int(peer_id) == multiplayer.get_unique_id():
            active_role = str(roster[peer_id].get("role", "Игрок"))
            role_label.text = "ИГРОК: %s  ·  РОЛЬ: %s" % [accounts.current_name, active_role]
            var staff := active_role in ["Владелец", "Администратор"]
            target_input.visible = staff
            editor_button.visible = staff
            save_map_button.visible = staff
            if not staff:
                editor_mode = false
                add_block_button.hide()
                editor_button.text = "открыть редактор карт"
            for control in role_button.get_parent().get_children():
                if control is Button and control.text == "исключить игрока из комнаты":
                    control.visible = staff
                if control is Button and control.text in ["назначить администратором", "снять права администратора"]:
                    control.visible = active_role == "Владелец"
        if int(peer_id) != multiplayer.get_unique_id():
            _ensure_remote_avatar(int(peer_id))
    var names: Array[String] = []
    for item in roster.values():
        names.append("%s [%s]" % [item.nickname, item.role])
    _refresh_chat("участники: " + ", ".join(names))

@rpc("any_peer", "reliable")
func server_chat(message: String) -> void:
    if not multiplayer.is_server():
        return
    var sender := multiplayer.get_remote_sender_id()
    if not room_members.has(sender):
        return
    var nickname := str(room_members.get(sender, {}).get("nickname", "Игрок"))
    rpc("client_chat", nickname, message.substr(0, 240))

@rpc("authority", "call_local", "reliable")
func client_chat(nickname: String, message: String) -> void:
    chat_log.append_text("\n%s: %s" % [nickname, message])

func _send_chat() -> void:
    var message := chat_input.text.strip_edges()
    if message.is_empty():
        return
    if multiplayer.multiplayer_peer == null:
        _refresh_chat("чат доступен после создания или подключения к LAN-комнате.")
        return
    if multiplayer.is_server():
        rpc("client_chat", accounts.current_name, message.substr(0, 240))
    else:
        rpc_id(1, "server_chat", message)
    chat_input.clear()

func _promote_target() -> void:
    if active_role != "Владелец":
        ui_status.text = "только владелец может назначать администраторов"
        return
    var nickname := target_input.text.strip_edges()
    if nickname.is_empty():
        ui_status.text = "введи ник игрока"
        return
    if multiplayer.multiplayer_peer != null and multiplayer.is_server():
        for peer_id in room_members:
            if str(room_members[peer_id].get("nickname", "")) == nickname and int(peer_id) != 1:
                room_members[peer_id]["role"] = "Администратор"
                rpc("client_roster", room_members)
                ui_status.text = "%s назначен администратором комнаты" % nickname
                return
    if accounts.users.has(nickname) and accounts.current_role == "Владелец":
        if accounts.set_role(nickname, "Администратор"):
            ui_status.text = "%s теперь администратор на этом устройстве" % nickname
        else:
            ui_status.text = "не удалось изменить локальную роль"
        return
    ui_status.text = "игрок с таким ником не найден"

func _kick_target() -> void:
    if active_role not in ["Владелец", "Администратор"]:
        return
    var nickname := target_input.text.strip_edges()
    if nickname.is_empty():
        ui_status.text = "введи ник игрока"
        return
    if multiplayer.multiplayer_peer == null or not multiplayer.is_server():
        if multiplayer.multiplayer_peer != null:
            rpc_id(1, "server_kick_request", nickname)
        else:
            ui_status.text = "сначала подключись к комнате"
        return
    _server_kick_by_name(nickname, active_role)

@rpc("any_peer", "reliable")
func server_kick_request(nickname: String) -> void:
    if not multiplayer.is_server():
        return
    var sender := multiplayer.get_remote_sender_id()
    var sender_role := str(room_members.get(sender, {}).get("role", "Игрок"))
    if sender_role not in ["Владелец", "Администратор"]:
        return
    _server_kick_by_name(nickname, sender_role)

func _server_kick_by_name(nickname: String, actor_role: String) -> void:
    var target_id := -1
    for peer_id in room_members:
        if str(room_members[peer_id].get("nickname", "")) == nickname:
            target_id = int(peer_id)
            break
    if target_id < 0:
        ui_status.text = "игрок не найден"
        return
    var target_role := str(room_members[target_id].get("role", "Игрок"))
    if target_id == 1 or target_role == "Владелец":
        ui_status.text = "владельца нельзя исключить"
        return
    if target_role == "Администратор" and actor_role != "Владелец":
        ui_status.text = "администратор может исключать только игроков"
        return
    rpc_id(target_id, "client_kicked")
    await get_tree().create_timer(0.2).timeout
    var enet_peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
    if enet_peer != null:
        enet_peer.disconnect_peer(target_id, true)
    room_members.erase(target_id)
    if remote_players.has(target_id):
        remote_players[target_id].queue_free()
        remote_players.erase(target_id)
    rpc("client_roster", room_members)
    ui_status.text = "%s исключён из комнаты" % nickname

@rpc("authority", "reliable")
func client_kicked() -> void:
    multiplayer.multiplayer_peer = null
    ui_status.text = "тебя исключили из комнаты администратором"

func _demote_target() -> void:
    if active_role != "Владелец":
        return
    var nickname := target_input.text.strip_edges()
    if nickname.is_empty():
        ui_status.text = "введи ник игрока"
        return
    if multiplayer.multiplayer_peer != null and multiplayer.is_server():
        for peer_id in room_members:
            if str(room_members[peer_id].get("nickname", "")) == nickname and int(peer_id) != 1:
                room_members[peer_id]["role"] = "Игрок"
                rpc("client_roster", room_members)
                ui_status.text = "%s теперь игрок" % nickname
                return
    if accounts.users.has(nickname) and accounts.current_role == "Владелец":
        if accounts.set_role(nickname, "Игрок"):
            ui_status.text = "роль %s изменена на игрока" % nickname
        else:
            ui_status.text = "не удалось изменить локальную роль"
        return
    ui_status.text = "игрок с таким ником не найден"

func _toggle_editor() -> void:
    if active_role not in ["Владелец", "Администратор"]:
        ui_status.text = "редактор доступен владельцу и администраторам"
        return
    editor_mode = not editor_mode
    add_block_button.visible = editor_mode
    editor_button.text = "закрыть редактор карт" if editor_mode else "открыть редактор карт"
    ui_status.text = "редактор включён · блоки сохраняются локально" if editor_mode else "режим игры"

func _place_custom_block() -> void:
    if not editor_mode:
        return
    var position := Vector3(
        round(player.global_position.x / 2.0) * 2.0,
        max(-0.2, player.global_position.y - 0.9),
        round((player.global_position.z + 3.0) / 2.0) * 2.0
    )
    var block_data := {"x": position.x, "y": position.y, "z": position.z}
    placed_blocks.append(block_data)
    _platform("Моя платформа %d" % placed_blocks.size(), position, Vector3(2, 0.45, 2), Color("#6f9cff"))
    ui_status.text = "платформа добавлена · всего: %d" % placed_blocks.size()

func _save_custom_blocks() -> void:
    var file := FileAccess.open(MAP_SAVE_PATH, FileAccess.WRITE)
    if file == null:
        ui_status.text = "не удалось сохранить карту"
        return
    file.store_string(JSON.stringify(placed_blocks, "\t"))
    var world_name := world_name_input.text.strip_edges()
    if world_name.is_empty():
        world_name = "Моя карта"
    world_library[world_name] = placed_blocks.duplicate(true)
    _save_world_library()
    _refresh_world_list()
    ui_status.text = "мир «%s» сохранён в локальной библиотеке · блоков: %d" % [world_name, placed_blocks.size()]

func _load_custom_blocks() -> void:
    if not FileAccess.file_exists(MAP_SAVE_PATH):
        return
    var file := FileAccess.open(MAP_SAVE_PATH, FileAccess.READ)
    if file == null:
        return
    var parsed = JSON.parse_string(file.get_as_text())
    if not (parsed is Array):
        return
    for entry in parsed:
        if entry is Dictionary:
            var position := Vector3(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)), float(entry.get("z", 0.0)))
            placed_blocks.append({"x": position.x, "y": position.y, "z": position.z})
            _platform("Моя платформа %d" % placed_blocks.size(), position, Vector3(2, 0.45, 2), Color("#6f9cff"))

func _jump() -> void:
    if on_floor and started:
        velocity_y = JUMP_VELOCITY
        on_floor = false

func _physics_process(delta: float) -> void:
    if not started:
        return
    elapsed += delta
    if not map_finished and not editor_mode:
        map_elapsed += delta
        _update_progress_hud()
    var input := Vector2(
        float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) or touch_right) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) or touch_left),
        float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or touch_back) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or touch_forward)
    )
    if input.length() > 1:
        input = input.normalized()
    player.velocity.x = input.x * SPEED
    player.velocity.z = input.y * SPEED
    if player.is_on_floor():
        on_floor = true
        velocity_y = 0.0
        if Input.is_key_pressed(KEY_SPACE):
            _jump()
    else:
        on_floor = false
        velocity_y -= 22.0 * delta
    player.velocity.y = velocity_y
    player.move_and_slide()
    if player.is_on_floor() and velocity_y < 0.0:
        velocity_y = 0.0
        on_floor = true
    net_sync_timer += delta
    if multiplayer.multiplayer_peer != null and net_sync_timer >= 0.08:
        net_sync_timer = 0.0
        if multiplayer.is_server():
            rpc("client_position", 1, player.global_position)
        else:
            rpc_id(1, "server_position", player.global_position)
    if player.global_position.y < -8:
        player.global_position = checkpoint
        player.velocity = Vector3.ZERO
        velocity_y = 0
    if player.global_position.z > active_finish_z - 1.0 and player.global_position.y > 0.5:
        _finish_map()
    if player.is_on_floor():
        for collision_index in range(player.get_slide_collision_count()):
            var floor_collision := player.get_slide_collision(collision_index)
            var floor_node = floor_collision.get_collider()
            if floor_collision.get_normal().y < 0.65 or not (floor_node is StaticBody3D):
                continue
            if floor_node.name.contains("Чекпоинт"):
                checkpoint = player.global_position + Vector3(0, 0.15, 0)
            if floor_node.name == "Исчезающая":
                for platform_item in platforms:
                    if platform_item.node == floor_node and platform_item.hidden <= 0:
                        platform_item.hidden = 2.0
                        floor_node.visible = false
                        for child in floor_node.get_children():
                            if child is CollisionShape3D:
                                child.disabled = true
    camera.global_position = player.global_position + Vector3(0, 5, -9)
    camera.look_at(player.global_position + Vector3(0, 1, 3), Vector3.UP)
    for item in platforms:
        var body: StaticBody3D = item.node
        if item.kind == "moving":
            body.position.x = item.base.x + sin(elapsed * 1.5 + item.phase) * 1.7
        elif item.kind == "vanish":
            if item.hidden > 0:
                item.hidden -= delta
                if item.hidden <= 0:
                    body.visible = true
                    for child in body.get_children():
                        if child is CollisionShape3D:
                            child.disabled = false

func _process(delta: float) -> void:
    fps_elapsed += delta
    if fps_elapsed >= 0.5:
        fps_elapsed = 0.0
        if fps_label:
            fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
        _update_progress_hud()

func _refresh_chat(message: String) -> void:
    if chat_log:
        chat_log.append_text("\n" + message)