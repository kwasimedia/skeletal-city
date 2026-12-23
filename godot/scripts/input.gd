class_name GameInput
extends RefCounted
## Polls the project's Input Map actions once per fixed step (keyboard, mouse and controller).
## Rebind keys in Project > Project Settings > Input Map.

const ACTIONS := ["left", "right", "up", "down", "jump", "attack", "melee", "heavy", "augment", "dash", "block", "pause", "map", "sub", "confirm", "back", "delete", "scan", "subcycle"]

var held := {}
var pressed := {}
var last_device := "keyboard"
var pad_name = null
var pad_event = null
var _prev := {}

## Signal Scan (Floor 4) is bound here at runtime so project.godot's Input Map stays untouched:
## R on the keyboard, right-stick click on a controller. Rebinding it in the Input Map still works.
static func ensure_scan_action() -> void:
	if InputMap.has_action("scan"): return
	InputMap.add_action("scan", 0.5)
	var k := InputEventKey.new(); k.physical_keycode = KEY_R
	InputMap.action_add_event("scan", k)
	var b := InputEventJoypadButton.new(); b.button_index = JOY_BUTTON_RIGHT_STICK
	b.device = -1  # accept the action from any connected controller, not just device 0
	InputMap.action_add_event("scan", b)

func _init() -> void:
	ensure_scan_action()
	SubWeapons.setup_action()
	for a in ACTIONS:
		held[a] = false; pressed[a] = false; _prev[a] = false
	Input.joy_connection_changed.connect(_on_joy)
	var pads := Input.get_connected_joypads()
	if pads.size() > 0:
		pad_name = Input.get_joy_name(pads[0])

func _on_joy(device: int, connected: bool) -> void:
	if connected:
		pad_name = Input.get_joy_name(device)
		pad_event = {"text": "Controller connected"}
	else:
		pad_name = null if Input.get_connected_joypads().is_empty() else Input.get_joy_name(Input.get_connected_joypads()[0])
		pad_event = {"text": "Controller disconnected"}

## Called once per physics tick. "pressed" is true only on the tick the action went down.
func poll() -> void:
	for a in ACTIONS:
		var h := Input.is_action_pressed(a)
		pressed[a] = h and not _prev[a]
		held[a] = h
		_prev[a] = h

func clear() -> void:
	for a in ACTIONS:
		pressed[a] = false
