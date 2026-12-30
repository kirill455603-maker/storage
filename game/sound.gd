extends Node

const TRACK := preload("res://game/morning.ogg")
const TRACKS := [TRACK,preload("res://game/loft.ogg"),preload("res://game/rush.ogg"),preload("res://game/dusk.ogg"),preload("res://game/parade.ogg")]
const RATE := 22050
# Each partial has a delay, initial frequency, final frequency, duration and level.
const CUES := {
	"purr": [[0,33,32,1.1,0.30],[0,66,69,1.2,0.23],[0,99,94,1.2,0.13]],
	"horn": [[0,311,310,0.23,0.18],[0,392,390,0.22,0.16],[0.2,310,314,0.29,0.15]],
	"build": [[0,180,60,0.14,0.25],[0.21,200,64,0.13,0.28],[0.39,244,88,0.2,0.31]],
	"tape": [[0,1440,350,0.19,0.06],[0.04,740,260,0.22,0.09]],
	"rare": [[0,784,784,0.44,0.17],[0.12,1175,1175,0.52,0.14],[0.21,1568,1568,0.81,0.11]],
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
var other := AudioStreamPlayer.new()
var belt := AudioStreamPlayer.new()
var levels := [80,80,80]
var scene := 0
var fade: Tween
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
	add_child(other)
	add_child(belt)
	belt.stream = preload("res://game/conveyor.ogg")
	for i in 4:
		var player := AudioStreamPlayer.new()
		player.volume_db = -6
		add_child(player)
		voices.append(player)
	if clips.is_empty():
		for key in CUES:
			clips[key] = synth(CUES[key])
		var noise := RandomNumberGenerator.new()
		noise.seed = 827
		for key in ["lift","drop","tape"]:
			var data: PackedByteArray = clips[key].data
			for i in range(0,data.size(),2):
				var gain := 1.0-float(i)/data.size()
				var value := data.decode_s16(i)+int(noise.randf_range(-2200,2200)*gain)
				data.encode_s16(i,clampi(value,-32768,32767))
			clips[key].data = data


func configure(track: bool, effects: bool) -> void:
	enabled = effects
	if fade and fade.is_valid():
		fade.kill()
	other.stop()
	music.volume_db = volume(0)-10
	belt.volume_db = volume(1)-29
	if effects and not belt.playing:
		belt.play()
	elif not effects:
		belt.stop()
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
	var cat := key in ["meow","purr"]
	player.volume_db = volume(2 if cat else 1)-6
	player.pitch_scale = [0.87,1.0,1.16][randi()%3] if key=="meow" else 1.0
	player.stream = clips[key]
	player.play()


func pause_audio(paused: bool) -> void:
	suspended = paused
	music.stream_paused = paused
	other.stream_paused = paused
	belt.stream_paused = paused
	if paused:
		for player in voices:
			player.stop()


func _exit_tree() -> void:
	music.stop()
	music.stream = null
	other.stop()
	belt.stop()
	for player in voices:
		player.stop()
		player.stream = null


func volume(channel: int) -> float:
	return linear_to_db(maxf(0.00001,levels[channel]/100.0))


func transition(index: int) -> void:
	if index == scene or not music.playing or suspended:
		return
	scene = index
	if fade and fade.is_valid():
		fade.kill()
	other.stop()
	var previous := music
	music = other
	other = previous
	music.stream = TRACKS[index]
	music.volume_db = -55
	music.play()
	fade = create_tween().set_parallel()
	fade.tween_property(music,"volume_db",volume(0)-10,0.85)
	fade.tween_property(other,"volume_db",-65,0.9)
	fade.chain().tween_callback(other.stop)
