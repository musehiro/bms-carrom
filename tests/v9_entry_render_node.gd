extends Node

## v9-entry render check (manual eyes-on verification, NOT part of
## the test runner): renders 720x1280 frames under Xvfb and saves
## PNGs to /tmp/v9-renders/ for a human to inspect:
##   entry.png         — login-choice screen: Google first, Guest
##                       second, benefit heading, benefits panel
##   namepick.png      — name-pick sheet over the entry screen after
##                       a Google sign-in whose provider name was
##                       taken (pre-filled with the suggested variant)
##   namepick-taken.png — the same sheet after typing the taken name:
##                       plain refusal + suggestion re-offered
## Run: xvfb-run -a godot --resolution 720x1280 --path . res://tests/v9_entry_render.tscn
## Exit 0 when all three PNGs are written.

const OUT_DIR := "/tmp/v9-renders"

var _save0 := {}

func _ready() -> void:
	_save0 = {"player_name": Save.player_name, "entry_choice_made": Save.entry_choice_made}
	Save.player_name = "Player"
	Save.entry_choice_made = false
	Supabase.configured = true
	Supabase.google_enabled = true
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame

func _shot(path: String) -> void:
	await _frames(45)
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("SHOT: ", path, " err=", err, " size=", img.get_size())
	await _frames(2)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	# 1 — the login-choice screen.
	var entry := EntryScreen.new()
	add_child(entry)
	await _frames(5)
	await _shot(OUT_DIR + "/entry.png")
	# 2 — the name-pick sheet over it (taken provider name: the
	# sheet opens pre-filled with the suggested variant).
	var sheet := NameSheet.new()
	add_child(sheet)
	await _frames(5)
	sheet.set_prefill("TakenName 2")
	await _shot(OUT_DIR + "/namepick.png")
	# 3 — the same sheet after the taken name itself was typed.
	sheet._field.text = "TakenName"
	sheet.show_error("That name is taken — try another.")
	sheet.set_prefill("TakenName 2")
	await _shot(OUT_DIR + "/namepick-taken.png")
	sheet.queue_free()
	entry.queue_free()
	await _frames(2)
	Save.player_name = _save0["player_name"]
	Save.entry_choice_made = _save0["entry_choice_made"]
	Save.save()
	print("RENDER DONE")
	get_tree().quit(0)
