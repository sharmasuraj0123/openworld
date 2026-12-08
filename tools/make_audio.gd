# Synthesizes the ambient loops and one-shots that aren't Kenney samples, into audio/synth/*.wav:
#   wind, surf, fire, crickets, beacon_hum (seamless loops) and firework, splash, chime (one-shots).
# Run (then re-import):  godot --headless --path . --script res://tools/make_audio.gd
extends SceneTree

const SR := 44100
const OUT := "res://audio/synth/"

var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 4242
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var t := Time.get_ticks_msec()
	_save("wind", _loop(_wind(14.0), 2.0), true)
	_save("surf", _loop(_surf(16.0), 2.0), true)
	_save("fire", _loop(_fire(9.0), 1.0), true)
	_save("crickets", _loop(_crickets(6.5), 0.5), true)
	_save("beacon_hum", _hum(4.0), true)
	_save("firework", _firework(), false)
	_save("splash", _splash(), false)
	_save("chime", _chime(), false)
	print("make_audio: done in %d ms" % (Time.get_ticks_msec() - t))
	quit()


# ---------------------------------------------------------------- helpers

func _coef(fc: float) -> float:
	return 1.0 - exp(-TAU * fc / SR)


func _white() -> float:
	return rng.randf_range(-1.0, 1.0)


## Crossfades the last `fade` seconds onto the start so the result loops without a click.
func _loop(raw: PackedFloat32Array, fade: float) -> PackedFloat32Array:
	var f := int(fade * SR)
	var n := raw.size() - f
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = raw[i]
	for i in f:
		var x := float(i) / f
		out[i] = raw[i] * sqrt(x) + raw[n + i] * sqrt(1.0 - x)
	return out


func _normalize(s: PackedFloat32Array, peak := 0.8) -> PackedFloat32Array:
	var m := 0.0001
	for v in s:
		m = maxf(m, absf(v))
	for i in s.size():
		s[i] = s[i] / m * peak
	return s


func _save(sound_name: String, samples: PackedFloat32Array, looped: bool) -> void:
	samples = _normalize(samples)
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = bytes
	w.save_to_wav(OUT + sound_name + ".wav")
	var f := FileAccess.open(OUT + sound_name + ".wav.import", FileAccess.WRITE)
	f.store_string("[remap]\n\nimporter=\"wav\"\ntype=\"AudioStreamWAV\"\n\n[params]\n\nedit/loop_mode=%d\nedit/loop_begin=0\nedit/loop_end=-1\ncompress/mode=0\n" % (2 if looped else 1))
	print("  %-12s %5.1f s %s" % [sound_name, samples.size() / float(SR), "loop" if looped else ""])


# ---------------------------------------------------------------- sounds

func _wind(sec: float) -> PackedFloat32Array:
	var n := int(sec * SR)
	var gust := FastNoiseLite.new()
	gust.seed = 1
	gust.frequency = 0.35
	gust.fractal_octaves = 2
	var s := PackedFloat32Array()
	s.resize(n)
	var lp1 := 0.0
	var lp2 := 0.0
	var bp := 0.0
	for i in n:
		var t := float(i) / SR
		var g := clampf(0.55 + 0.6 * gust.get_noise_1d(t), 0.1, 1.0)
		var x := _white()
		lp1 += _coef(180.0 + 650.0 * g) * (x - lp1)
		lp2 += _coef(140.0 + 500.0 * g) * (lp1 - lp2)
		bp += _coef(900.0) * (x - bp)   # thin whistle that only shows in strong gusts
		s[i] = lp2 * g * 3.0 + (bp - lp1) * 0.05 * g * g
	return s


func _surf(sec: float) -> PackedFloat32Array:
	var n := int(sec * SR)
	var crashes := [[0.8, 1.0], [6.4, 0.8], [11.5, 0.65]]   # start time, strength
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var rumble := 0.0
	for i in n:
		var t := float(i) / SR
		var env := 0.12
		for c in crashes:
			var dt: float = t - c[0]
			if dt > -1.6 and dt < 6.0:
				var rise := smoothstep(-1.6, 0.0, dt)
				env += c[1] * (rise if dt < 0.0 else exp(-dt / 1.6))
		var x := _white()
		lp += _coef(250.0 + 2200.0 * clampf(env, 0.0, 1.0)) * (x - lp)
		rumble += _coef(120.0) * (x - rumble)
		s[i] = lp * env + rumble * 1.5
	return s


func _fire(sec: float) -> PackedFloat32Array:
	var n := int(sec * SR)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var crackle := 0.0
	var crackle_amp := 0.0
	var crackle_lp := 0.0
	for i in n:
		var x := _white()
		lp += _coef(220.0) * (x - lp)
		if rng.randf() < 22.0 / SR:
			crackle_amp = rng.randf_range(0.3, 1.0)
		if rng.randf() < 1.4 / SR:
			crackle_amp = rng.randf_range(1.2, 2.0)   # occasional pop
		crackle_amp *= exp(-1.0 / (0.0025 * SR))
		crackle = _white() * crackle_amp
		crackle_lp += _coef(1400.0) * (crackle - crackle_lp)
		s[i] = lp * 0.9 + (crackle - crackle_lp * 0.6) * 0.5
	return s


func _crickets(sec: float) -> PackedFloat32Array:
	var n := int(sec * SR)
	var s := PackedFloat32Array()
	s.resize(n)
	var bugs := [[4300.0, 0.95, 0.0, 1.0], [4650.0, 1.25, 0.37, 0.6], [3980.0, 1.1, 0.71, 0.45]]
	for i in n:
		var t := float(i) / SR
		var v := 0.0
		for b in bugs:
			var phase := fmod(t + b[2], b[1])
			if phase < 0.12:   # a chirp: 4 syllables at ~33 Hz
				var syl := fmod(phase, 0.03)
				var e := sin(PI * clampf(syl / 0.018, 0.0, 1.0)) if syl < 0.018 else 0.0
				v += sin(TAU * b[0] * t) * e * b[3]
		s[i] = v + _white() * 0.003
	return s


func _hum(sec: float) -> PackedFloat32Array:
	# Whole-cycle frequencies over 4 s so the loop is exact.
	var n := int(sec * SR)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / SR
		var trem := 1.0 + 0.25 * sin(TAU * 0.5 * t)
		s[i] = trem * (0.5 * sin(TAU * 110.0 * t) + 0.35 * sin(TAU * 110.25 * t)
			+ 0.22 * sin(TAU * 165.0 * t) + 0.15 * sin(TAU * 220.0 * t) + 0.05 * sin(TAU * 330.0 * t))
	return s


func _firework() -> PackedFloat32Array:
	var n := int(2.8 * SR)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	var boom_lp := 0.0
	var crackle_amp := 0.0
	for i in n:
		var t := float(i) / SR
		var v := 0.0
		if t < 0.75:   # rising whistle
			var f := lerpf(700.0, 1900.0, t / 0.75)
			phase += TAU * f / SR
			v += sin(phase) * 0.35 * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.65, 0.75, t))
		if t >= 0.75:   # pop + crackling tail
			var dt := t - 0.75
			boom_lp += _coef(900.0) * (_white() - boom_lp)
			v += boom_lp * 2.5 * exp(-dt / 0.18)
			if rng.randf() < 60.0 * exp(-dt / 0.8) / SR:
				crackle_amp = rng.randf_range(0.2, 0.7)
			crackle_amp *= exp(-1.0 / (0.002 * SR))
			v += _white() * crackle_amp
		s[i] = v
	return s


func _splash() -> PackedFloat32Array:
	var n := int(1.3 * SR)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var bubbles := []
	for k in 7:
		bubbles.append([rng.randf_range(0.15, 0.9), rng.randf_range(350.0, 900.0)])
	for i in n:
		var t := float(i) / SR
		lp += _coef(lerpf(3500.0, 350.0, clampf(t / 0.6, 0.0, 1.0))) * (_white() - lp)
		var v := lp * 1.6 * smoothstep(0.0, 0.01, t) * exp(-t / 0.28)
		for b in bubbles:
			var dt: float = t - b[0]
			if dt > 0.0 and dt < 0.08:
				v += sin(TAU * b[1] * (1.0 + dt * 4.0) * dt) * exp(-dt / 0.02) * 0.25
		s[i] = v
	return s


func _chime() -> PackedFloat32Array:
	var n := int(2.8 * SR)
	var s := PackedFloat32Array()
	s.resize(n)
	var notes := [[0.0, 523.25], [0.11, 659.25], [0.22, 783.99], [0.33, 1046.5]]
	var partials := [[1.0, 1.0, 1.4], [2.01, 0.4, 0.8], [2.76, 0.22, 0.5], [5.4, 0.08, 0.25]]
	for i in n:
		var t := float(i) / SR
		var v := 0.0
		for note in notes:
			var dt: float = t - note[0]
			if dt > 0.0:
				for p in partials:
					v += sin(TAU * note[1] * p[0] * dt) * p[1] * exp(-dt / p[2]) * smoothstep(0.0, 0.004, dt)
		s[i] = v
	return s
