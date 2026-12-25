extends Node
## Dec 25 audio proof: dump the actual in-game wooden hits
## (coin, striker, cushion, pocket + a short rally sequence)
## as WAV files so the user can hear them before installing.
## Run: godot --headless --path . res://tests/dec25_audio_dump.tscn
const OUT_DIR := "/home/hatch/workspace/goals/bms-carrom-game/hidden_files/dec25-bot-sound"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var SfxScript: GDScript = load("res://scripts/sfx.gd")
	var sfx = SfxScript.new()
	add_child(sfx)
	var kinds := ["piece", "striker", "wall", "pocket", "pocket_striker"]
	for kind in kinds:
		for force in [0.25, 0.7, 1.0]:
			var stream: AudioStreamWAV = sfx.make_wood_stream(kind, force, 0)
			var path := "%s/%s-%d.wav" % [OUT_DIR, kind, int(force * 100.0)]
			var err := stream.save_to_wav(path)
			print("WAV ", path, " err=", err)
	# Rally: launch, striker->coin, coin->coin, cushion, pocket.
	var seq: Array = []
	seq.resize(44100 * 3)
	for i in range(seq.size()):
		seq[i] = 0.0
	var hits := [["launch", 0.7, 0.05], ["striker", 0.9, 0.45],
		["piece", 0.8, 0.85], ["piece", 0.55, 1.15],
		["wall", 0.6, 1.45], ["piece", 0.7, 1.8], ["pocket", 0.5, 2.2]]
	for h in hits:
		var stream2: AudioStreamWAV = sfx.make_wood_stream(String(h[0]), float(h[1]), 1)
		var data := stream2.data
		var start := int(float(h[2]) * 44100.0)
		for i in range(data.size() / 2):
			var idx := start + i
			if idx < seq.size():
				seq[idx] = clampf(float(seq[idx])
					+ float(data.decode_s16(i * 2)) / 32767.0 * 0.9, -1.0, 1.0)
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = 44100
	out.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(seq.size() * 2)
	for i in range(seq.size()):
		var v := int(clampf(float(seq[i]), -1.0, 1.0) * 32767.0)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	out.data = bytes
	print("WAV rally err=", out.save_to_wav(OUT_DIR + "/rally-wooden-hits.wav"))
	get_tree().quit(0)
