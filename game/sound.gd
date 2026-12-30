extends Node

const TRACK := preload("res://game/morning.ogg")
const RATE := 22050
# Each partial has a delay, initial frequency, final frequency, duration and level.
const CUES := {
	"meow": [[0, 426, 758, 0.17, 0.17], [0.09, 633, 296, 0.39, 0.22],
			[0.09, 1266, 592, 0.27, 0.07]],
	"tap": [[0, 545, 735, 0.065, 0.23]],
	"lift": [[0, 280, 520, 0.105, 0.20]],
	"drop": [[0, 178, 76, 0.13, 0.39], [0.026, 480, 334, 0.065, 0.14]],
	"return": [[0, 370, 245, 0.12, 0.24], [0.08, 244, 154, 0.12, 0.22]],
	"scan": [[0, 920, 920, 0.08, 0.18], [0.09, 1220, 1220, 0.08, 0.14]],
	"ready": [[0, 659, 659, 0.18, 0.25], [0.08, 880, 880, 0.28, 0.20]],
	"dispatch": [[0, 180, 95, 0.22, 0.26], [0.10, 393, 523, 0.27, 0.22]],
	"reward": [[0, 988, 988, 0.22, 0.21], [0.07, 1318, 1318, 0.35, 0.18]],
	"finish": [[0, 392, 392, 0.38, 0.25], [0.11, 587, 587, 0.36, 0.21],
			[0.24, 740, 740, 0.5, 0.19], [0.38, 880, 880, 0.66, 0.18]],
}
static var clips := {}
var music := AudioStreamPlayer.new()
var voices: Array[AudioStreamPlayer] = []
var enabled := true
var suspended := false
var voice := 0


static func synth(notes: Array) -> AudioStreamWAV:
	var duration := 0.0
	for note in notes:
		duration = maxf(duration, note[0] + note[3])
	var samples := PackedFloat32Array()
	samples.resize(ceili(duration * RATE) + 1)
	for note in notes:
		var offset := floori(note[0] * RATE)
		var frames := floori(note[3] * RATE)
		for j in frames:
			var t := float(j) / RATE
			var phase: float = TAU * t * (note[1] + (note[2] - note[1]) * 0.5 * j / frames)
			var envelope := minf(1, t / 0.004) * pow(1.0 - float(j) / frames, 2)
			samples[offset + j] += note[4] * envelope * (sin(phase) + 0.15 * sin(phase * 2.01))
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, roundi(clampf(samples[i], -1, 1) * 32767))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = data
	return clip


func _ready() -> void:
	music.stream = TRACK
	music.volume_db = -12
	add_child(music)
	for i in 4:
		var player := AudioStreamPlayer.new()
		player.volume_db = -6
		add_child(player)
		voices.append(player)
	if clips.is_empty():
		for key in CUES:
			clips[key] = synth(CUES[key])


func configure(track: bool, effects: bool) -> void:
	enabled = effects
	if track and not music.playing:
		music.play()
	elif not track:
		music.stop()
	music.stream_paused = suspended
	if not enabled:
		for player in voices:
			player.stop()


func play(key: String) -> void:
	if not enabled or suspended or voices.is_empty():
		return
	var player := voices[voice]
	voice = (voice + 1) % voices.size()
	player.stream = clips[key]
	player.play()


func pause_audio(paused: bool) -> void:
	suspended = paused
	music.stream_paused = paused
	if paused:
		for player in voices:
			player.stop()


func _exit_tree() -> void:
	music.stop()
	music.stream = null
	for player in voices:
		player.stop()
		player.stream = null
