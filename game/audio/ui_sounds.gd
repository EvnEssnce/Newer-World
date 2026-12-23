class_name UiSounds
extends Node
## The sounds of menus, panels, dialogue and quests. Every button in the game
## clicks by itself (whatever makes it); a button's metadata `sfx` picks another
## sound, or "" for none. Panels in the modal_ui group and the full map are heard
## opening and closing. Child of AudioDirector.

const MOTIF_AGAIN_MS := 45000
const NOBODY := "-"
const LISTED := &"sound_listed"

var director: AudioDirector

var _panels: Dictionary[int, bool] = {}
## Who is talking, NOBODY while no dialogue is open ("" = a note or a letter).
var _dialogue_npc := NOBODY
var _motif_at: Dictionary[String, int] = {}
var _quests: QuestSystem
## Quest id -> step, as last seen; null before the first state.
var _quest_steps: Variant = null
var _quests_done := 0


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		if not node.has_meta(LISTED):
			node.set_meta(LISTED, true)
			node.pressed.connect(_on_pressed.bind(node))
			node.mouse_entered.connect(_on_hover.bind(node))
	elif node is TabBar:
		if not node.has_meta(LISTED):
			node.set_meta(LISTED, true)
			node.tab_clicked.connect(func(_tab: int) -> void: director.play("ui_click"))
	elif node is Slider:
		if not node.has_meta(LISTED):
			node.set_meta(LISTED, true)
			node.drag_ended.connect(func(_changed: bool) -> void: director.play("ui_click"))
	elif node is DialoguePanel and node.has_signal(&"line_shown"):
		node.connect(&"line_shown", func(_npc: String) -> void: director.play("dialogue_line"))


func _on_pressed(button: BaseButton) -> void:
	director.play(str(button.get_meta(&"sfx", "ui_click")))


func _on_hover(button: BaseButton) -> void:
	if not button.disabled and str(button.get_meta(&"sfx", "ui_click")) != "":
		director.play("ui_hover")


func _process(_delta: float) -> void:
	_watch_panels()
	_watch_quests()


func _watch_panels() -> void:
	var opened := false
	var closed := false
	var seen: Dictionary[int, bool] = {}
	var talking := false
	for group: StringName in [&"modal_ui", MapPanel.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			var panel := node as CanvasItem
			if panel == null:
				continue
			var shown := panel.is_visible_in_tree()
			var id := panel.get_instance_id()
			seen[id] = shown
			if shown and panel is DialoguePanel:
				talking = true
				_talk((panel as DialoguePanel).npc_id)
			elif shown != _panels.get(id, false):
				opened = opened or shown
				closed = closed or not shown
	# One that went away with the World while open isn't heard.
	_panels = seen
	if not talking and _dialogue_npc != NOBODY:
		_dialogue_npc = NOBODY
		closed = false  # the dialogue's own closing is quiet: the talk just ends
	if opened:
		director.play("ui_open")
	elif closed:
		director.play("ui_close")


## A dialogue with `npc_id` is open: their motif as it opens (not again if you
## come straight back).
func _talk(npc_id: String) -> void:
	if npc_id == _dialogue_npc:
		return
	_dialogue_npc = npc_id
	if npc_id.is_empty():
		director.play("ui_open")
		return
	var now := Time.get_ticks_msec()
	if now - _motif_at.get(npc_id, -MOTIF_AGAIN_MS) >= MOTIF_AGAIN_MS:
		_motif_at[npc_id] = now
		director.sting(SoundDefs.current().npc_motif(npc_id))
	else:
		director.play("dialogue_line")


func _watch_quests() -> void:
	var quests := director.world_sounds.quests()
	if quests == _quests:
		return
	_quests = quests
	_quest_steps = null
	if quests:
		quests.local_changed.connect(_on_quests_changed)


func _on_quests_changed() -> void:
	var steps := {}
	for id in _quests.local.active:
		steps[id] = _quests.local.active[id].step
	var done := _quests.local.completed.size()
	if _quest_steps != null:
		var heard := quest_sound(_quest_steps, steps, done > _quests_done)
		if heard == "quest_complete":
			Sfx.sting(heard)
		else:
			director.play(heard)
	_quest_steps = steps
	_quests_done = done


## What a change of quests sounds like: finishing one beats taking one beats
## a finished step. "" = only a counter moved.
static func quest_sound(before: Dictionary, after: Dictionary, completed: bool) -> String:
	if completed:
		return "quest_complete"
	var stepped := false
	for id: String in after:
		if not before.has(id):
			return "quest_accept"
		stepped = stepped or int(after[id]) > int(before[id])
	return "quest_step" if stepped else ""
