extends Node3D

var _graphics: GraphicsManager = null
var _camera_rig: CameraRig = null
var _player: PlayerController = null
var _world_manager: WorldManager = null
var _impact_system: ImpactSystem = null
var _trigger_eval: TriggerEvaluator = null
var _cinema_runner: CinemaRunner = null
var _story_runner: StoryRunner = null
var _mission_runner: MissionRunner = null
var _llm_bridge: LLMBridge = null
var _net_sync: NetSync = null
var _menu_router: MenuRouter = null

func _ready() -> void:
	_ensure_input_map()

	# Step 0: Restore active individual game (if selected) & ensure folder structure
	var saved_slug: String = GameManager.get_active_game()
	if not saved_slug.is_empty() and DirAccess.dir_exists_absolute(GameManager.get_game_dir_abs(saved_slug)):
		Persistence.active_game_slug = saved_slug
	else:
		Persistence.active_game_slug = ""
		ProjectLayout.ensure_structure(true)
	var game_cfg: Dictionary = ProjectLayout.load_game_config()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title(str(game_cfg.get("game_title", "Hallorama Protot")))
	StateRegistry.camera_mode = str(game_cfg.get("default_camera_mode", StateRegistry.camera_mode))

	# Step 1: Locate minimal scene nodes
	var sun: DirectionalLight3D = get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	var floor_mesh: MeshInstance3D = get_node_or_null("Floor/MeshInstance3D") as MeshInstance3D

	# Step 2: Run AssetScanner baseline
	var _models: Array[String] = AssetScanner.scan_models()
	var _anims: Array[String] = AssetScanner.scan_animations()

	# Step 3: Hydrate graphics.json and feel.json
	var gfx_data: Dictionary = Persistence.load_graphics()
	StateRegistry.graphics = gfx_data.duplicate(true)
	var feel_data: Dictionary = Persistence.load_feel()
	StateRegistry.feel = feel_data.duplicate(true)

	# Presentation & Simulation systems
	_graphics = GraphicsManager.new()
	_graphics.name = "GraphicsManager"
	add_child(_graphics)
	_graphics.setup(sun, world_env)

	if floor_mesh != null:
		floor_mesh.material_override = _graphics.create_swappable_material("floor", Color(0.56, 0.59, 0.63))

	_camera_rig = CameraRig.new()
	_camera_rig.name = "CameraRig"
	add_child(_camera_rig)

	_player = PlayerController.new()
	_player.name = "Player"
	add_child(_player)
	_player.setup(_camera_rig)
	_camera_rig.target = _player

	_trigger_eval = TriggerEvaluator.new()
	_trigger_eval.name = "TriggerEvaluator"
	add_child(_trigger_eval)

	_world_manager = WorldManager.new()
	_world_manager.name = "WorldManager"
	add_child(_world_manager)
	_world_manager.setup(_player, _graphics, _trigger_eval)

	_impact_system = ImpactSystem.new()
	_impact_system.name = "ImpactSystem"
	add_child(_impact_system)
	_impact_system.setup(_camera_rig, _world_manager)

	var impact_vfx: ImpactVFX = ImpactVFX.new()
	impact_vfx.name = "ImpactVFX"
	add_child(impact_vfx)

	CommandBus.world_physics_updated.connect(func(params: Dictionary) -> void:
		if params.has("gravity") and _player != null:
			_player.gravity = clampf(float(params["gravity"]), 1.0, 60.0)
		if params.has("time_scale"):
			Engine.time_scale = clampf(float(params["time_scale"]), 0.1, 2.5)
		Persistence.write_json_atomic("res://state/world_physics.json", params)
	)

	_cinema_runner = CinemaRunner.new()
	_cinema_runner.name = "CinemaRunner"
	add_child(_cinema_runner)
	_cinema_runner.setup(_camera_rig, _world_manager, _player)

	# Emit baseline presets
	_graphics.apply_preset(str(StateRegistry.graphics.get("preset", game_cfg.get("default_graphics", "high"))))
	CommandBus.feel_updated.emit(StateRegistry.feel.duplicate(true))

	# Step 4: Hydrate region.json
	var region_data: Dictionary = Persistence.load_region_snapshot(Persistence.REGION_PATH)
	StateRegistry.region_id = str(region_data.get("region_id", game_cfg.get("start_region", "sandbox_01")))
	StateRegistry.entities.clear()
	var ent_list: Variant = region_data.get("entities", [])
	if ent_list is Array:
		for item: Variant in (ent_list as Array):
			if item is Dictionary:
				StateRegistry.set_entity(item as Dictionary)
	var mood_raw: Variant = region_data.get("mood", {})
	if mood_raw is Dictionary:
		_graphics.apply_region_mood(mood_raw as Dictionary)
	_world_manager.rebuild_from_registry()

	# Step 5: Hydrate triggers.json and story_graph.json
	StateRegistry.triggers = Persistence.load_triggers()
	StateRegistry.story_graph = Persistence.load_story_graph()
	_story_runner = StoryRunner.new()
	_story_runner.name = "StoryRunner"
	add_child(_story_runner)
	_story_runner.setup(_cinema_runner)

	_mission_runner = MissionRunner.new()
	_mission_runner.name = "MissionRunner"
	add_child(_mission_runner)
	_mission_runner.setup(_cinema_runner)

	# Procedural F1-F10 UI Menus
	var dev_menu: DevMenu = DevMenu.new()
	dev_menu.setup(_camera_rig)

	var feel_menu: FeelTriggerMenu = FeelTriggerMenu.new()
	feel_menu.setup()

	var story_menu: StoryCinemaMenu = StoryCinemaMenu.new()
	story_menu.setup(_cinema_runner, _camera_rig)

	var gfx_menu: GraphicsMenu = GraphicsMenu.new()
	gfx_menu.setup()

	var console_menu: CommandConsole = CommandConsole.new()
	console_menu.setup()

	var collab_menu: CollabMenu = CollabMenu.new()
	collab_menu.setup()

	var import_menu: AssetImportMenu = AssetImportMenu.new()
	import_menu.setup()

	var games_menu: GameHubMenu = GameHubMenu.new()
	games_menu.setup()
	games_menu.game_switched.connect(_on_game_switched)

	var build_studio: BuildMoveStudio = BuildMoveStudio.new()
	build_studio.name = "BuildMoveStudio"

	var anim_menu: AnimationMenu = AnimationMenu.new()
	anim_menu.name = "AnimationMenu"
	anim_menu.setup()

	_menu_router = MenuRouter.new()
	_menu_router.name = "MenuRouter"
	add_child(_menu_router)
	_menu_router.setup(dev_menu, feel_menu, story_menu, gfx_menu, console_menu, collab_menu, import_menu, games_menu, build_studio, anim_menu)
	build_studio.setup(_camera_rig)
	_cinema_runner.cutscene_started.connect(func(_cid: String) -> void: _menu_router.set_cinema_bars(true))
	_cinema_runner.cutscene_finished.connect(func(_cid: String) -> void: _menu_router.set_cinema_bars(false))
	_cinema_runner.playback_updated.connect(func(_cur: float, _dur: float, is_playing: bool) -> void:
		if not is_playing:
			_menu_router.set_cinema_bars(false)
	)
	_mission_runner.mission_state_changed.connect(_menu_router.update_mission_hud)
	var dlg_overlay: DialogueOverlay = DialogueOverlay.new()
	dlg_overlay.name = "DialogueOverlay"
	_menu_router.add_child(dlg_overlay)
	dlg_overlay.setup(_player)
	dlg_overlay.dialogue_opened.connect(func(_id: String) -> void: _menu_router.set_dialogue_open(true))
	dlg_overlay.dialogue_closed.connect(func(_id: String) -> void: _menu_router.set_dialogue_open(false))
	if bool(game_cfg.get("hide_editor_hud_on_play", false)):
		_menu_router.set_play_mode(true)

	# Step 6: Start LLMBridge & NetSync (LAN Co-op replication hook)
	_llm_bridge = LLMBridge.new()
	_llm_bridge.name = "LLMBridge"
	add_child(_llm_bridge)

	_net_sync = NetSync.new()
	_net_sync.name = "NetSync"
	add_child(_net_sync)

func _on_game_switched(_slug: String, display_title: String) -> void:
	var cfg: Dictionary = ProjectLayout.load_game_config()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_title(str(cfg.get("game_title", display_title)))
	StateRegistry.graphics = Persistence.load_graphics().duplicate(true)
	StateRegistry.feel = Persistence.load_feel().duplicate(true)
	StateRegistry.triggers = Persistence.load_triggers()
	StateRegistry.story_graph = Persistence.load_story_graph()
	StateRegistry.active_story_node = str(cfg.get("start_story_node", "m_01"))
	if _graphics != null:
		_graphics.apply_preset(str(StateRegistry.graphics.get("preset", "high")))
	CommandBus.feel_updated.emit(StateRegistry.feel.duplicate(true))
	var region_data: Dictionary = Persistence.load_region_snapshot(Persistence.REGION_PATH)
	StateRegistry.region_id = str(region_data.get("region_id", "sandbox_01"))
	StateRegistry.entities.clear()
	for item: Variant in (region_data.get("entities", []) as Array):
		if item is Dictionary:
			StateRegistry.set_entity(item as Dictionary)
	var mood_raw: Variant = region_data.get("mood", {})
	if _graphics != null and mood_raw is Dictionary:
		_graphics.apply_region_mood(mood_raw as Dictionary)
	if _trigger_eval != null:
		_trigger_eval.reset_once_flags()
	if _world_manager != null:
		_world_manager.rebuild_from_registry()
	if _menu_router != null:
		_menu_router.refresh_after_game_switch(display_title)

func _ensure_input_map() -> void:
	_bind_key("move_forward", KEY_W)
	_bind_key("move_back", KEY_S)
	_bind_key("move_left", KEY_A)
	_bind_key("move_right", KEY_D)
	_bind_key("jump", KEY_SPACE)
	_bind_mouse("attack", MOUSE_BUTTON_LEFT)
	_bind_mouse("parry", MOUSE_BUTTON_RIGHT)

func _bind_key(action_name: String, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if ev is InputEventKey and (ev as InputEventKey).keycode == keycode:
			return
	var k: InputEventKey = InputEventKey.new()
	k.keycode = keycode
	InputMap.action_add_event(action_name, k)

func _bind_mouse(action_name: String, button: MouseButton) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for ev: InputEvent in InputMap.action_get_events(action_name):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == button:
			return
	var m: InputEventMouseButton = InputEventMouseButton.new()
	m.button_index = button
	InputMap.action_add_event(action_name, m)
