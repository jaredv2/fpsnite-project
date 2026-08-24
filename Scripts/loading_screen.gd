extends Node
## Global loading screen for scene/map transitions. Shows a full-screen
## overlay while nodes/meshes load so the player doesn't see a frozen frame.
## Used for: main_lobby -> lobby/aim_training (TSCN kept visible until spawn),
## lobby -> map instantiate. Visual defined in Scenes/LoadingScreen.tscn.

const LOADING_SCENE := preload("res://Scenes/LoadingScreen.tscn")

var _layer: CanvasLayer
var _label: Label
var _bar: ProgressBar
var _shade: ColorRect

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ensure_layer() -> void:
	if _layer and is_instance_valid(_layer):
		return
	_layer = LOADING_SCENE.instantiate() as CanvasLayer
	_layer.visible = false
	# Already has process_mode ALWAYS and layer 100 from TSCN
	get_tree().root.add_child(_layer)
	_label = _layer.get_node("Center/VBox/LoadingLabel") as Label
	_bar = _layer.get_node("Center/VBox/ProgressBar") as ProgressBar
	_shade = _layer.get_node("Shade") as ColorRect

func show_loading(message: String = "LOADING...") -> void:
	_ensure_layer()
	_label.text = message
	_bar.visible = false
	_bar.value = 0
	_layer.visible = true
	# Force a frame so the overlay actually draws before the hitch
	await get_tree().process_frame

func hide_loading() -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	_layer.visible = false
	_bar.visible = false

func is_showing() -> bool:
	return _layer != null and is_instance_valid(_layer) and _layer.visible

func set_progress(percent: float, message: String = "") -> void:
	if _label and message != "":
		_label.text = message
	if _bar:
		_bar.visible = true
		_bar.value = clampf(percent, 0, 100)

## Threaded scene change with progress bar. Call instead of change_scene_to_file.
## If keep_visible is true, the overlay stays on after the new scene loads —
## caller (lobby.gd) must hide it after player spawns so the white box is never seen.
func change_scene_with_loading(path: String, message: String = "LOADING...", keep_visible: bool = false) -> void:
	await show_loading(message)
	var err := ResourceLoader.load_threaded_request(path)
	if err != OK:
		# Already loading or failed – fallback
		if err == ERR_ALREADY_IN_USE:
			# Another request for same path is in flight; just wait for it
			pass
		else:
			get_tree().change_scene_to_file(path)
			if not keep_visible:
				hide_loading()
			return
	_bar.visible = true
	while true:
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			set_progress(100, message)
			break
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_label.text = "FAILED TO LOAD"
			await get_tree().create_timer(1.0).timeout
			hide_loading()
			return
		var prog_arr: Array = []
		ResourceLoader.load_threaded_get_status(path, prog_arr)
		var p: float = prog_arr[0] * 100.0 if prog_arr.size() > 0 else 0.0
		# Clamp and if we already hit 100, break instead of looping again
		if p >= 99.9:
			set_progress(100, message)
			# Wait one frame for status to flip to LOADED
			await get_tree().process_frame
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
				break
		set_progress(p, message)
		await get_tree().process_frame
	var packed := ResourceLoader.load_threaded_get(path) as PackedScene
	if packed == null:
		hide_loading()
		return
	get_tree().change_scene_to_packed(packed)
	if keep_visible:
		# Hide bar when full so it doesn't appear stuck, but keep shade/label until spawn
		_bar.visible = false
		return
	await get_tree().process_frame
	await get_tree().process_frame
	hide_loading()

## For in-scene map instantiation (lobby.gd): shows overlay, loads PackedScene threaded, returns it.
## keep_visible mirrors change_scene — if true, caller hides.
func load_packed_with_loading(path: String, message: String = "LOADING MAP...", keep_visible: bool = false) -> PackedScene:
	await show_loading(message)
	var err := ResourceLoader.load_threaded_request(path)
	if err != OK:
		if err == ERR_ALREADY_IN_USE:
			pass
		else:
			var fallback := load(path) as PackedScene
			if not keep_visible:
				hide_loading()
			return fallback
	_bar.visible = true
	while true:
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			set_progress(100, message)
			break
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			if not keep_visible:
				hide_loading()
			return null
		var prog_arr: Array = []
		ResourceLoader.load_threaded_get_status(path, prog_arr)
		var p: float = prog_arr[0] * 100.0 if prog_arr.size() > 0 else 0.0
		if p >= 99.9:
			set_progress(100, message)
			await get_tree().process_frame
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
				break
		set_progress(p, message)
		await get_tree().process_frame
	var packed := ResourceLoader.load_threaded_get(path) as PackedScene
	if not keep_visible:
		hide_loading()
	else:
		# Hide bar when full so it doesn't look stuck; shade stays until spawn
		_bar.visible = false
	return packed
