class_name InputSetup
extends RefCounted
## Default key bindings, registered in code so they're easy to read and change.
## UE5: Enhanced Input — one UInputAction per entry, mapped in an InputMappingContext.

const BINDINGS := {
	"move_forward": [KEY_W],
	"move_back": [KEY_S],
	"move_left": [KEY_A],
	"move_right": [KEY_D],
	"sprint": [KEY_SHIFT],
	"jump": [KEY_SPACE],
	"crouch": [KEY_C],
	"interact": [KEY_E],
	"reload": [KEY_R],
	"flashlight": [KEY_F],
	"toggle_view": [KEY_V],
	"inventory": [KEY_TAB, KEY_I],
	"pause": [KEY_ESCAPE],
}


static func ensure_actions() -> void:
	for action: String in BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			for key: Key in BINDINGS[action]:
				var ev := InputEventKey.new()
				ev.physical_keycode = key
				InputMap.action_add_event(action, ev)
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mb)
