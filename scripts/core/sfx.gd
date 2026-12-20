extends Node
## Autoload "Sfx". Plays sound files and procedural CS2-style tactile feedback.

const FOLDER := "res://assets/sounds/"
const VOICES := 32
const FAR_DISTANCE := 22.0
const NAMES: Array[String] = [
	"shot_ranger_0", "shot_ranger_1", "shot_hammer_0", "shot_hammer_1", "shot_hammer_2",
	"shot_lr300_0", "shot_lr300_1", "shot_scar_h_0", "shot_scar_h_1", "shot_scar_h_2",
	"shot_wasp_0", "shot_wasp_1", "shot_wasp_2", "shot_scorpion_0", "shot_scorpion_1",
	"shot_breacher_0", "shot_breacher_1",
	"shot_longbow_0", "shot_longbow_1", "shot_bulwark_0", "shot_bulwark_1", "shot_bulwark_2",
	"shot_sidekick_0", "shot_sidekick_1", "shot_sidekick_2", "shot_marshal_0", "shot_marshal_1",
	"shot_ranger_far", "shot_lr300_far", "shot_hammer_far", "shot_scar_h_far",
	"shot_wasp_far", "shot_scorpion_far", "shot_breacher_far",
	"shot_longbow_far", "shot_bulwark_far", "shot_sidekick_far", "shot_marshal_far",
	"step_0", "step_1", "step_2", "hit_metal_0", "hit_metal_1", "hit_metal_2",
	"hit_wood_0", "hit_wood_1", "hit_wood_2", "hit_flesh_0", "hit_flesh_1", "hit_flesh_2",
	"hit_concrete_0", "hit_concrete_1", "hit_concrete_2", "hit_helmet", "hit_armour",
	"knife_swing_0", "knife_swing_1", "knife_hit", "explosion",
	"reload_rifle", "reload_pistol", "reload_shell", "dry", "casing", "marker", "marker_head", "marker_kill",
]

var _streams: Dictionary[StringName, Array] = {}
var _voices_3d: Array[AudioStreamPlayer3D] = []
var _voices_ui: Array[AudioStreamPlayer] = []
var _next_3d := 0
var _next_ui := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_buses()
	for file in NAMES:
		var stream := load(FOLDER + file + ".ogg") as AudioStream
		if stream == null:
			continue
		var group := file
		if file.right(1).is_valid_int():
			group = file.left(file.rfind("_"))
		if not _streams.has(group):
			_streams[StringName(group)] = []
		_streams[StringName(group)].append(stream)
	_build_procedural_streams()
	for i in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"World"
		voice.unit_size = 9.0
		voice.max_distance = 110.0
		voice.attenuation_filter_cutoff_hz = 7000.0
		add_child(voice)
		_voices_3d.append(voice)
	for i in 14:
		var voice := AudioStreamPlayer.new()
		voice.bus = &"UI"
		add_child(voice)
		_voices_ui.append(voice)
	Settings.apply_all()


func play_at(sound: StringName, at: Vector3, pitch := 1.0, volume_db := 0.0) -> void:
	var stream := _pick(sound)
	if stream == null:
		return
	var voice := _voices_3d[_next_3d]
	_next_3d = (_next_3d + 1) % _voices_3d.size()
	voice.stream = stream
	voice.global_position = at
	voice.pitch_scale = pitch * randf_range(0.96, 1.04)
	voice.volume_db = volume_db
	voice.play()


func play(sound: StringName, pitch := 1.0, volume_db := 0.0, bus: StringName = &"UI") -> void:
	var stream := _pick(sound)
	if stream == null:
		return
	var voice := _voices_ui[_next_ui]
	_next_ui = (_next_ui + 1) % _voices_ui.size()
	voice.stream = stream
	voice.pitch_scale = pitch
	voice.volume_db = volume_db
	voice.bus = bus
	voice.play()


## CS2-inspired crisp hit, dink and kill confirmation audio.
func play_hit_confirm(headshot: bool, killed: bool) -> void:
	match Settings.hit_sound_style:
		0:  # CS2 Crisp
			if headshot:
				play(&"hit_helmet", randf_range(0.97, 1.03), -1.5, &"UI")
				if killed:
					play(&"cs2_headshot_kill", 1.0, -3.5, &"UI")
			elif killed:
				play(&"hit_armour", 0.98, -3.0, &"UI")
				play(&"cs2_kill_confirm", randf_range(0.97, 1.03), -2.5, &"UI")
			else:
				play(&"hit_armour", randf_range(0.96, 1.04), -4.0, &"UI")
		1:  # Metallic
			if headshot:
				play(&"cs2_headshot_dink", 1.12 if killed else 1.0, -3.0, &"UI")
			else:
				play(&"marker_kill" if killed else &"marker", 1.08, -4.0, &"UI")
		_:  # Classic
			if killed:
				play(&"marker_kill", 1.0, -2.0, &"UI")
			play(&"marker_head" if headshot else &"marker", randf_range(0.97, 1.03), -5.0, &"UI")


## Gunshots: the player's own are full-range, others switch to distant recordings.
func shot(data: WeaponData, at: Vector3, own: bool, suppressed := false) -> void:
	var sound := StringName("shot_" + data.id)
	if own:
		var pitch := randf_range(1.25, 1.32) if suppressed else randf_range(0.97, 1.03)
		var db := -10.5 if suppressed else -3.0
		play(sound, pitch, db, &"World")
		return
	var camera := get_viewport().get_camera_3d()
	var dist := camera.global_position.distance_to(at) if camera != null else 0.0
	if suppressed and dist > 26.0:
		return
	var far := not suppressed and dist > FAR_DISTANCE
	var key := StringName(sound + "_far") if far else sound
	var p := 1.28 if suppressed else 1.0
	var db := -9.0 if suppressed else (3.0 if far else -1.0)
	play_at(key, at, p, db)


func stop_all() -> void:
	for voice in _voices_3d:
		voice.stop()
		voice.stream = null
	for voice in _voices_ui:
		voice.stop()
		voice.stream = null


func _exit_tree() -> void:
	stop_all()
	_streams.clear()


func _pick(sound: StringName) -> AudioStream:
	if not _streams.has(sound) or _streams[sound].is_empty():
		return null
	return _streams[sound].pick_random()


func _build_buses() -> void:
	if AudioServer.get_bus_index(&"World") < 0:
		AudioServer.add_bus()
		var world_idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(world_idx, &"World")
		AudioServer.set_bus_send(world_idx, &"Master")
		var reverb := AudioEffectReverb.new()
		reverb.room_size = 0.55
		reverb.damping = 0.6
		reverb.wet = 0.12
		reverb.dry = 1.0
		AudioServer.add_bus_effect(world_idx, reverb)
	if AudioServer.get_bus_index(&"UI") < 0:
		AudioServer.add_bus()
		var ui_idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(ui_idx, &"UI")
		AudioServer.set_bus_send(ui_idx, &"Master")
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())


func _build_procedural_streams() -> void:
	_streams[&"cs2_headshot_dink"] = [_synth_wav(0.16, func(t: float) -> float:
		var env := exp(-t * 30.0)
		var ring := sin(TAU * 2380.0 * t) * 0.45 + sin(TAU * 3560.0 * t) * 0.35
		var snap := sin(TAU * 980.0 * t) * exp(-t * 85.0) * 0.5
		var transient := (randf() * 2.0 - 1.0) * exp(-t * 140.0) * 0.45
		return (ring * env + snap + transient) * 0.9)]
	_streams[&"cs2_headshot_kill"] = [_synth_wav(0.22, func(t: float) -> float:
		var dink := (sin(TAU * 2460.0 * t) * 0.42 + sin(TAU * 3720.0 * t) * 0.34) * exp(-t * 24.0)
		var crunch := ((randf() * 2.0 - 1.0) * 0.55 + sin(TAU * 155.0 * t) * 0.55) * exp(-t * 36.0)
		return (dink + crunch) * 0.95)]
	_streams[&"cs2_body_hit"] = [_synth_wav(0.08, func(t: float) -> float:
		var thud := sin(TAU * (240.0 - 120.0 * (t / 0.08)) * t) * exp(-t * 58.0)
		var tick := (randf() * 2.0 - 1.0) * exp(-t * 150.0) * 0.35
		return (thud * 0.7 + tick) * 0.85)]
	_streams[&"cs2_kill_confirm"] = [_synth_wav(0.14, func(t: float) -> float:
		var sub := sin(TAU * (190.0 - 90.0 * (t / 0.14)) * t) * exp(-t * 30.0) * 0.65
		var click := sin(TAU * 1650.0 * t) * exp(-t * 75.0) * 0.45
		return (sub + click) * 0.9)]
	_streams[&"ui_click"] = [_synth_wav(0.045, func(t: float) -> float:
		return sin(TAU * 1450.0 * t) * exp(-t * 110.0) * 0.55)]
	_streams[&"ui_hover"] = [_synth_wav(0.03, func(t: float) -> float:
		return sin(TAU * 1850.0 * t) * exp(-t * 150.0) * 0.25)]
	_streams[&"streak_ready"] = [_synth_wav(0.28, func(t: float) -> float:
		var f := 740.0 if t < 0.12 else 1110.0
		return sin(TAU * f * t) * exp(-fposmod(t, 0.12) * 18.0) * 0.45)]
	_streams[&"nuke_alarm"] = [_synth_wav(0.6, func(t: float) -> float:
		var sweep := 480.0 + 360.0 * sin(TAU * 2.5 * t)
		return sin(TAU * sweep * t) * 0.55 * (1.0 - t / 0.6 * 0.25))]


func _synth_wav(seconds: float, sample_fn: Callable) -> AudioStreamWAV:
	var rate := 22050
	var count := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / float(rate)
		var sample := clampf(float(sample_fn.call(t)), -1.0, 1.0)
		var pcm := int(round(sample * 32767.0))
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
