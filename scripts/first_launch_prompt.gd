class_name FirstLaunchPrompt
extends Control

## First-launch register prompt (v8, issue 3b). The small in-app window
## the user asked for: right at the very start, on a fresh install with
## no account yet, asking to register — like other games. Google is the
## prominent option (the in-app chooser, never a browser); Gmail + code
## is the second option; "Maybe later" dismisses it for good (local
## play stays reachable — never a trap). Pure UI: it only emits
## signals; Main wires the behaviour (Google tap -> the auth screen's
## own handler, Gmail -> the auth screen, dismiss -> persist + home).
## It never decides when to show: Main shows it only when there is no
## account yet AND it was never dismissed (Save.register_prompt_dismissed).

signal google_chosen
signal gmail_chosen
signal dismissed

var _google_button: Button
var _gmail_button: Button
var _later_button: Button

func _ready() -> void:
	UiKit.full_rect(self)
	var pop: Dictionary = UiKit.popup_window("REGISTER TO SAVE YOUR PROGRESS", Vector2(560, 520))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("Register once — your coins, level and shop items are saved to your account, so they come back even if you delete the app and reinstall.", 20))
	_google_button = UiKit.gold_button("Continue with Google", 26)
	_google_button.pressed.connect(func() -> void: google_chosen.emit())
	box.add_child(_google_button)
	_gmail_button = UiKit.dark_button("Register with Gmail", 24)
	_gmail_button.pressed.connect(func() -> void: gmail_chosen.emit())
	box.add_child(_gmail_button)
	_later_button = UiKit.dark_button("Maybe later", 22)
	_later_button.pressed.connect(func() -> void: dismissed.emit())
	box.add_child(_later_button)
	box.add_child(UiKit.muted_label("You can still play without registering — register later from the home screen.", 16))
	(pop["close"] as Button).pressed.connect(func() -> void: dismissed.emit())
