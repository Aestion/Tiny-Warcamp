extends Node

const MIX_RATE := 22050.0
const SFX_VOICES := 6
const EVENTS := {
	"purchase": {"notes": [523.25, 659.25, 783.99], "duration": 0.18, "wave": "triangle"},
	"lock": {"notes": [392.0, 293.66], "duration": 0.14, "wave": "square"},
	"combine": {"notes": [392.0, 523.25, 659.25, 783.99], "duration": 0.30, "wave": "triangle"},
	"deploy": {"notes": [329.63, 493.88], "duration": 0.15, "wave": "triangle"},
	"withdraw": {"notes": [440.0, 329.63], "duration": 0.16, "wave": "triangle"},
	"invalid": {"notes": [174.61, 146.83], "duration": 0.20, "wave": "square"},
	"scout": {"notes": [587.33, 783.99, 880.0], "duration": 0.28, "wave": "sine"},
	"battle": {"notes": [146.83, 196.0, 293.66], "duration": 0.38, "wave": "square", "noise": 0.25},
	"sell": {"notes": [493.88, 392.0], "duration": 0.16, "wave": "triangle"},
	"core_hit": {"notes": [110.0, 82.41], "duration": 0.28, "wave": "square", "noise": 0.45},
	"unit_down": {"notes": [220.0, 164.81], "duration": 0.18, "wave": "triangle", "noise": 0.18},
	"building_down": {"notes": [130.81, 98.0, 73.42], "duration": 0.34, "wave": "square", "noise": 0.42},
	"charge": {"notes": [196.0, 293.66], "duration": 0.16, "wave": "square", "noise": 0.12},
	"heal": {"notes": [659.25, 783.99, 987.77], "duration": 0.22, "wave": "sine"},
	"victory": {"notes": [392.0, 523.25, 659.25, 783.99, 1046.5], "duration": 0.65, "wave": "triangle"},
	"defeat": {"notes": [293.66, 246.94, 196.0, 146.83], "duration": 0.62, "wave": "square", "noise": 0.10},
	"report": {"notes": [392.0, 523.25, 659.25], "duration": 0.24, "wave": "sine"},
}

var _sfx_players: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music_player: AudioStreamPlayer
var _music_playback
var _music_sample := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	for _voice in SFX_VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		var generator := AudioStreamGenerator.new()
		generator.mix_rate = MIX_RATE
		generator.buffer_length = 0.8
		player.stream = generator
		add_child(player)
		_sfx_players.append(player)
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
	var music_generator := AudioStreamGenerator.new()
	music_generator.mix_rate = MIX_RATE
	music_generator.buffer_length = 0.6
	_music_player.stream = music_generator
	add_child(_music_player)
	_music_player.play()
	_music_playback = _music_player.get_stream_playback()


func _process(_delta: float) -> void:
	if _music_playback == null:
		return
	var frames: int = mini(_music_playback.get_frames_available(), 4096)
	for _frame in frames:
		var sample := _music_frame(_music_sample)
		_music_playback.push_frame(Vector2(sample, sample))
		_music_sample += 1


func play_event(event_name: String) -> void:
	if _sfx_players.is_empty() or not EVENTS.has(event_name):
		return
	var player := _sfx_players[_next_voice]
	_next_voice = (_next_voice + 1) % _sfx_players.size()
	player.stop()
	player.play()
	var playback = player.get_stream_playback()
	if playback == null:
		return
	var definition: Dictionary = EVENTS[event_name]
	var notes: Array = definition.get("notes", [440.0])
	var duration := float(definition.get("duration", 0.18))
	var frame_count := maxi(1, int(MIX_RATE * duration))
	var note_frames := maxf(1.0, float(frame_count) / float(maxi(notes.size(), 1)))
	for frame in mini(frame_count, playback.get_frames_available()):
		var progress := float(frame) / float(frame_count)
		var note_index := mini(notes.size() - 1, int(float(frame) / note_frames))
		var frequency := float(notes[note_index])
		var local_time := float(frame) / MIX_RATE
		var tone := _wave(str(definition.get("wave", "sine")), frequency * local_time)
		var noise := _noise(frame, event_name.hash()) * float(definition.get("noise", 0.0))
		var attack := minf(1.0, progress * 24.0)
		var release := pow(maxf(0.0, 1.0 - progress), 1.7)
		var sample := (tone * 0.78 + noise * 0.22) * attack * release * 0.16
		playback.push_frame(Vector2(sample, sample))


func _music_frame(frame: int) -> float:
	var time := float(frame) / MIX_RATE
	var beat := time * 1.5
	var chord_roots := [146.83, 130.81, 174.61, 110.0]
	var root := float(chord_roots[int(beat / 8.0) % chord_roots.size()])
	var arp_steps := [0.0, 7.0, 12.0, 7.0, 3.0, 10.0, 12.0, 10.0]
	var arp := root * pow(2.0, float(arp_steps[int(beat * 2.0) % arp_steps.size()]) / 12.0)
	var pulse := 1.0 - fmod(beat * 2.0, 1.0)
	var pad := sin(TAU * root * time) * 0.44 + sin(TAU * root * 1.5 * time) * 0.18
	var melody := _wave("triangle", arp * time) * pow(pulse, 2.0) * 0.34
	var drum_phase := fmod(beat, 4.0)
	var drum := _noise(frame, 41) * exp(-drum_phase * 18.0) * 0.16
	return (pad + melody + drum) * 0.055


func _wave(kind: String, cycles: float) -> float:
	var phase := fmod(cycles, 1.0)
	match kind:
		"square": return 0.72 if phase < 0.5 else -0.72
		"triangle": return 1.0 - 4.0 * absf(phase - 0.5)
		_: return sin(TAU * phase)


func _noise(frame: int, salt: int) -> float:
	var value := sin(float(frame * 17 + salt * 13) * 12.9898) * 43758.5453
	return fmod(absf(value), 1.0) * 2.0 - 1.0

