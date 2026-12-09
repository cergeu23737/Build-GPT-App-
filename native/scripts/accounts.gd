extends RefCounted
class_name NexusAccounts

const SAVE_PATH := "user://nexus_accounts.json"

var users: Dictionary = {}
var current_name := ""
var current_role := "Игрок"

func _init() -> void:
    _load()

func _load() -> void:
    if not FileAccess.file_exists(SAVE_PATH):
        return
    var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
    if file == null:
        return
    var parsed = JSON.parse_string(file.get_as_text())
    if parsed is Dictionary:
        users = parsed

func _save() -> void:
    var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify(users, "\t"))

func login(nickname: String) -> bool:
    var clean := nickname.strip_edges().substr(0, 20)
    if clean.is_empty():
        return false
    if not users.has(clean):
        var role := "Владелец" if users.is_empty() else "Игрок"
        users[clean] = {"role": role, "created": Time.get_datetime_string_from_system()}
        _save()
    current_name = clean
    current_role = str(users[clean].get("role", "Игрок"))
    return true

func set_role(nickname: String, role: String) -> bool:
    if current_role != "Владелец" or not users.has(nickname) or nickname == current_name:
        return false
    if role not in ["Администратор", "Игрок"]:
        return false
    users[nickname]["role"] = role
    _save()
    return true

func get_role(nickname: String) -> String:
    if users.has(nickname):
        return str(users[nickname].get("role", "Игрок"))
    return "Игрок"

func list_users() -> Array:
    return users.keys()
