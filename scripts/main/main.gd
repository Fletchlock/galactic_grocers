extends Node

const MAIN_MENU := "res://scenes/menus/main_menu.tscn"
const LOBBY := "res://scenes/menus/lobby.tscn"
const PAUSE_MENU := "res://scenes/menus/pause_menu.tscn"


var main_menu: Control
var lobby: Control
var lobby_browser: Control

func _ready() -> void:
	
	GameManager.game_state_changed.connect(_on_game_state_changed)

	var menu_scene := load(MAIN_MENU) as PackedScene

	if menu_scene == null:
		push_error("Could not load main menu")
		return

	main_menu = menu_scene.instantiate() as Control
	$UI.add_child(main_menu)

	GameManager.set_game_state(GameManager.GameState.MAIN_MENU)



func _on_game_state_changed(new_state: GameManager.GameState) -> void:
	print("MAIN: Game state changed to: ", new_state)

	if new_state == GameManager.GameState.MAIN_MENU:
		print("MAIN: Returning to main menu.")

		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

		var pause_menu: Node = get_node_or_null("UI/PauseMenu")
		if pause_menu != null:
			pause_menu.free()

		if is_instance_valid(lobby):
			lobby.free()
			lobby = null

		if is_instance_valid(lobby_browser):
			lobby_browser.free()
			lobby_browser = null

		if is_instance_valid(main_menu):
			main_menu.free()
			main_menu = null

		var menu_scene: PackedScene = load(MAIN_MENU) as PackedScene

		if menu_scene == null:
			push_error("Could not load main menu")
			return

		main_menu = menu_scene.instantiate() as Control
		$UI.add_child(main_menu)

	elif (
		new_state == GameManager.GameState.LOBBY
		or new_state == GameManager.GameState.LATE_JOIN_WAITING
	):
		print("MAIN: Opening lobby")

		if is_instance_valid(lobby_browser):
			lobby_browser.queue_free()
			lobby_browser = null

		var pause_menu: Node = get_node_or_null("UI/PauseMenu")
		if pause_menu != null:
			pause_menu.free()

		if is_instance_valid(main_menu):
			print("MAIN: Hiding main menu")
			main_menu.hide()

		if not is_instance_valid(lobby):
			open_lobby()

	elif new_state == GameManager.GameState.PLAYING:
		if is_instance_valid(main_menu):
			print("MAIN: Removing main menu")
			main_menu.queue_free()
			main_menu = null

		if is_instance_valid(lobby):
			print("MAIN: Removing lobby")
			lobby.queue_free()
			lobby = null

		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED



func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return

	if get_tree().has_group("tutorial_popup_open"):
		return

	if GameManager.current_state == GameManager.GameState.PLAYING:
		if event.is_action_pressed("quit"):
			_open_pause_menu()
			get_viewport().set_input_as_handled()

	elif GameManager.current_state == GameManager.GameState.PAUSED:
		if not event.is_action_pressed("quit") and not event.is_action_pressed("ui_cancel"):
			return

		var pause_menu: Control = get_node_or_null("UI/PauseMenu") as Control

		if pause_menu == null:
			return

		if is_instance_valid(pause_menu.options_menu):
			return

		_close_pause_menu()
		get_viewport().set_input_as_handled()


func _open_pause_menu() -> void:
	var pause_scene := load(PAUSE_MENU) as PackedScene
	
	if pause_scene == null:
		push_error("Could not load pause menu")
		return
		
	var pause_menu := pause_scene.instantiate()
	
	$UI.add_child(pause_menu)
	
	GameManager.set_game_state(GameManager.GameState.PAUSED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	

func _close_pause_menu() -> void:
	GameManager.set_game_state(GameManager.GameState.PLAYING)
	#get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var pause_menu = get_node("UI/PauseMenu")
	pause_menu.queue_free()


func open_lobby() -> void:

	var lobby_scene := load(LOBBY) as PackedScene

	if lobby_scene == null:

		push_error("Could not load lobby")

		return

	lobby = lobby_scene.instantiate() as Control
	$UI.add_child(lobby)


func close_lobby() -> void:
	if is_instance_valid(lobby):
		print("MAIN: Removing lobby")
		lobby.queue_free()
		lobby = null

	if is_instance_valid(main_menu):
		print("MAIN: Showing main menu")
		main_menu.show()


func open_lobby_browser() -> void:
	if is_instance_valid(lobby_browser):
		return

	var browser_scene: PackedScene = load(
		"res://scenes/menus/lobby_browser.tscn"
	) as PackedScene

	if browser_scene == null:
		push_error("Could not load lobby browser")
		return

	lobby_browser = browser_scene.instantiate() as Control
	$UI.add_child(lobby_browser)

	if is_instance_valid(main_menu):
		main_menu.hide()


func close_lobby_browser() -> void:
	if is_instance_valid(lobby_browser):
		lobby_browser.hide()
		lobby_browser.queue_free()
		lobby_browser = null

	if not is_instance_valid(main_menu):
		return

	main_menu.show()

	await get_tree().process_frame

	if not is_instance_valid(main_menu):
		return

	main_menu.focus_join_button()
