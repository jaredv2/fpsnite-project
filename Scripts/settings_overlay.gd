extends Node
## Settings as an overlay (never unloads the underlying scene). Opened from
## pause_menu (in-match) and drawer (lobby) — keeps the match/lobby alive.
## CanvasLayer is PROCESS_MODE_ALWAYS so it works while the tree is paused.

const SETTINGS_SCENE: PackedScene = preload("res://Scenes/settings_page.tscn")

var _layer: CanvasLayer = null
var _reopen_drawer: bool = false
var _was_paused: bool = false

func is_open() -> bool:
	return _layer != null and is_instance_valid(_layer)

func open(reopen_drawer: bool = false) -> void:
	if is_open():
		return
	_reopen_drawer = reopen_drawer
	_was_paused = get_tree().paused
	var current := get_tree().current_scene
	if current == null:
		current = get_tree().root
	_layer = CanvasLayer.new()
	_layer.layer = 50
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_layer.name = "SettingsOverlay"
	current.add_child(_layer)
	var page: Control = SETTINGS_SCENE.instantiate()
	page.set_meta("overlay_reopen_drawer", reopen_drawer)
	# Remove its _ready unpause: the page will be patched to not touch pause.
	_layer.add_child(page)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("[SETTINGS] overlay opened (reopen_drawer=%s)" % reopen_drawer)

func close() -> void:
	if not is_open():
		return
	var page: Node = _layer.get_child(0) if _layer.get_child_count() > 0 else null
	var reopen := false
	if page and page.has_meta("overlay_reopen_drawer"):
		reopen = bool(page.get_meta("overlay_reopen_drawer"))
	else:
		reopen = _reopen_drawer
	_layer.queue_free()
	_layer = null
	# Restore pause state before reopening drawer (drawer set_open manages pause)
	get_tree().paused = _was_paused
	if reopen:
		# Reopen the drawer that was closed to open settings
		var drawer := _find_drawer()
		if drawer and drawer.has_method("set_open"):
			# Defer one frame so the freed overlay is gone before drawer animates
			call_deferred("_reopen_drawer_deferred", drawer)
		else:
			# Fallback: at least unpause if drawer not found
			get_tree().paused = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		# Lobby/menu case: tree should stay unpaused with visible cursor
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	print("[SETTINGS] overlay closed (reopen=%s)" % reopen)

func _reopen_drawer_deferred(drawer: Node) -> void:
	if is_instance_valid(drawer) and drawer.has_method("set_open"):
		drawer.set_open(true)

func _find_drawer() -> Node:
	# Pause menu uses group via CanvasLayer name, drawer also
	var candidates: Array[Node] = []
	candidates.append_array(get_tree().get_nodes_in_group("pause_drawer"))
	# Fallback: search by script type / name
	for n in get_tree().get_nodes_in_group("lobby"):
		var d := n.get_node_or_null("Drawer")
		if d:
			return d
	# Direct search for PauseMenu / Drawer nodes
	var root := get_tree().current_scene
	if root:
		for child in root.get_children():
			if child.has_method("set_open") and ("Drawer" in child.name or "PauseMenu" in child.name):
				return child
	return null
