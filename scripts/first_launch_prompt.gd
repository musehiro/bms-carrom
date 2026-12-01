class_name FirstLaunchPrompt
extends Control

## First-launch register prompt (v8, issue 3b; v8.1 single entry).
## The small in-app window the user asked for: on a fresh install with
## no account yet, asking to register — like other games. It is the
## ONLY screen on a first launch (Main mounts the auth screen only
## when the player picks a register / sign-in action — v8 stacked this
## window over the auth screen). Google is the prominent option (the
## in-app chooser, never a browser); Gmail + code is the second
## option; "Sign in to your existing account" is the third — a
## returning player must never be steered into registering a second
## account. "Play as Guest" is the big always-offered path (top-games
## rule 1: NEVER a hard wall — Carrom Pool / Ludo King / 8 Ball Pool
## all let the player in as a guest): it dismisses for good (durable
## local play: the player reaches home on this launch AND the next —
## the promise in the copy says so plainly, and progress stays on this
## phone only). Pure UI: it only emits signals; Main wires the
## behaviour. It never decides when to show: Main shows it only when
## there is no account yet AND it was never dismissed
## (Save.register_prompt_dismissed).

signal google_chosen
signal gmail_chosen
signal signin_chosen
signal dismissed

var _google_button: Button
var _gmail_button: Button
var _signin_button: Button
var _later_button: Button

func _ready() -> void:
	UiKit.full_rect(self)
	var pop: Dictionary = UiKit.popup_window("REGISTER TO SAVE YOUR PROGRESS", Vector2(560, 560))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	box.add_child(UiKit.body_label("Register once — your coins, level and shop items are saved to your account, so they come back even if you delete the app and reinstall.", 20))
	_google_button = UiKit.gold_button("Continue with Google", 26)
	_google_button.pressed.connect(func() -> void: google_chosen.emit())
	box.add_child(_google_button)
	_gmail_button = UiKit.dark_button("Register with Gmail", 24)
	_gmail_button.pressed.connect(func() -> void: gmail_chosen.emit())
	box.add_child(_gmail_button)
	_signin_button = UiKit.dark_button("Sign in to your existing account", 22)
	_signin_button.pressed.connect(func() -> void: signin_chosen.emit())
	box.add_child(_signin_button)
	_later_button = UiKit.gold_button("Play as Guest", 24)
	_later_button.pressed.connect(func() -> void: dismissed.emit())
	box.add_child(_later_button)
	box.add_child(UiKit.muted_label("You can still play without registering — but your progress stays only on this phone, and is lost if you delete the app. Register or sign in later from the home screen.", 16))
	(pop["close"] as Button).pressed.connect(func() -> void: dismissed.emit())
