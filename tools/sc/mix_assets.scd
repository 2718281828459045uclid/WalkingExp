// mix_assets.scd
// Renders the assets of Lesson 29 offline: one impulse response per zone
// and the sampled voice line. Called by tools/mix_assets.sh. scsynth
// renders scores to files; no real-time server runs and nothing plays.
//
// Arguments: <repository root> <scratch folder> [seed]
// Blocks 1-2 of audio/supercollider/29_mix.scd run first (~mix, the zone
// table, \mixImpulseResponse). For each zone:
//   1. The image-source taps of its box (~mix.imageTaps, up to order 3).
//   2. A 4-channel render, 1.5 rt60 long: early reflections on 0-1, the
//      tail on 2-3, from the seed of the server's random generator
//      (seed + zone id), so a second run writes the same samples.
//   3. Early and tail mixed so that their energies differ by earlyDb, then
//      scaled to unit mean energy per channel (the mean of sum h^2 over
//      left and right is 1).
//   4. Written to game/assets/audio/ir/ir_<name>.wav: 48 kHz, 32-bit
//      float, 2 channels.
// Then the voice line: a formant synthesizer (below) speaks four syllables
// (a hum, then the vowels of "father", "law", "bed"; Peterson and Barney
// 1952), normalized to a peak of -1 dBFS and written to
// game/assets/audio/samples/vo_murmur_01.wav (48 kHz, 16 bit, mono).
// Last, ir_manifest.json lists the zones for the Godot tools.
// Prints one IR line per zone and one SAMPLE line.

(
var args, root, scratch, seed, runBlocks, mix, zones, rate, renderZone, renderVoice, writeManifest, writeFile, results;
args = thisProcess.argv;
root = args[0];
scratch = args[1];
seed = (args[2] ? "29").asInteger;
rate = 48000;
results = List.new;

// Runs the first `count` blocks of a file (lines "(" ... ")").
runBlocks = { |path, count|
	var lines, block, inBlock, done;
	lines = File.readAllString(path).split($\n);
	block = List.new;
	inBlock = false;
	done = 0;
	lines.do { |line|
		if(done < count) {
			case
			{ inBlock.not and: { line == "(" } } { inBlock = true; block = List.new }
			{ inBlock and: { line == ")" } } { inBlock = false; done = done + 1; block.join("\n").interpret }
			{ inBlock } { block.add(line) };
		};
	};
};
~mixRoot = root;
runBlocks.(root +/+ "audio/supercollider/29_mix.scd", 2);
mix = ~mix;
zones = mix.zones;

// The seed synth of tools/sc/water_nrt.scd: at the head of the group, so
// the generator is reseeded before the rendering synth draws.
SynthDef(\mixAssetSeed, { |seed = 29|
	RandSeed.ir(1, seed);
	Line.kr(0, 0, 0.01, doneAction: Done.freeSelf);
}).add;

// Q: How does a buzz become a vowel?
// A: The vocal folds give a pulse train with every harmonic of f0; the
//    vocal tract's resonances (formants F1, F2, F3) lift the harmonics
//    near them. Three band-pass filters at the formants of each vowel,
//    gliding from vowel to vowel, give the vowels; a hum keeps F1 low.
SynthDef(\mixVoiceRender, {
	var times, pitch, f1, f2, f3, level, source, sig;
	// Segments: hum, gap, father, gap, law, gap, bed, end (seconds).
	times = [0.05, 0.30, 0.07, 0.38, 0.12, 0.38, 0.12, 0.43, 0.15];
	pitch = EnvGen.kr(Env([118, 126, 132, 138, 128, 112, 104], [0.3, 0.3, 0.3, 0.4, 0.4, 0.3], \sin));
	pitch = pitch * (1 + (LFNoise1.kr(6) * 0.008));
	f1 = EnvGen.kr(Env([250, 250, 250, 730, 730, 570, 570, 530, 530, 530], [0.05] ++ times.drop(1), \sin));
	f2 = EnvGen.kr(Env([1700, 1700, 1700, 1090, 1090, 840, 840, 1840, 1840, 1840], [0.05] ++ times.drop(1), \sin));
	f3 = EnvGen.kr(Env([2500, 2500, 2500, 2440, 2440, 2410, 2410, 2480, 2480, 2480], [0.05] ++ times.drop(1), \sin));
	level = EnvGen.kr(Env([0, 0, 0.5, 0.5, 0.05, 1, 1, 0.05, 0.9, 0.9, 0.05, 0.8, 0.8, 0],
		[0.05, 0.04, 0.20, 0.06, 0.07, 0.33, 0.07, 0.10, 0.33, 0.07, 0.10, 0.36, 0.10], \sin), doneAction: Done.freeSelf);
	source = LPF.ar(Blip.ar(pitch, 60), 3500) + (PinkNoise.ar * 0.02);
	sig = (BPF.ar(source, f1, 80 / f1) * 1) + (BPF.ar(source, f2, 100 / f2) * 0.5) + (BPF.ar(source, f3, 140 / f3) * 0.25);
	Out.ar(0, sig * level);
}).add;

// Writes interleaved samples to a WAV file.
writeFile = { |path, data, channels, format|
	var file;
	file = SoundFile.new.headerFormat_("WAV").sampleFormat_(format).numChannels_(channels).sampleRate_(rate);
	file.openWrite(path);
	file.writeData(data.as(FloatArray));
	file.close;
};

renderZone = { |index|
	var zone, taps, length, raw, score, padded, options;
	if(index >= zones.size) { renderVoice.value } {
		zone = zones[index];
		taps = mix.imageTaps(zone);
		length = zone[\rt60] * 1.5;
		raw = scratch +/+ "ir_raw_%.wav".format(zone[\name]);
		// Pads the tap arrays to maxTaps; unused taps have gain 0.
		padded = { |k| taps.collect { |t| t[k] } ++ (0 ! (mix.maxTaps - taps.size)) };
		score = Score.new;
		[\mixAssetSeed, \mixImpulseResponse].do { |name|
			score.add([0.0, ['/d_recv', SynthDescLib.global[name].def.asBytes]]);
		};
		score.add([0.0,
			Synth.basicNew(\mixAssetSeed, Server.default, 2000).newMsg(nil, [seed: seed + zone[\id]]),
			Synth.basicNew(\mixImpulseResponse, Server.default, 1000).newMsg(nil, [
				rt60: zone[\rt60], predelay: zone[\predelay], rise: zone[\rise],
				lowCut: zone[\lowCut], highCut: zone[\highCut],
				tapDelays: padded.(0), tapGains: padded.(1), tapPans: padded.(2)
			], \addToTail)]);
		score.add([length, [\c_set, 0, 0]]);
		options = ServerOptions.new.numOutputBusChannels_(4).verbosity_(-1);
		// Q: Why name the score file (oscFilePath)?
		// A: Without it recordNRT writes the score to SuperCollider's tmp folder
		//    as temp_oscscore1001 in every new sclang, and two renders running
		//    at once overwrite each other's score. The score goes beside the
		//    output instead, and the action removes it.
		score.recordNRT(oscFilePath: raw ++ ".osc", outputFilePath: raw, sampleRate: rate, headerFormat: "WAV", sampleFormat: "float", options: options,
			action: {
				var file, data, frames, energy, early, tail, gainEarly, gainTail, out, scale, path, firstTap;
				File.delete(raw ++ ".osc");
				file = SoundFile.openRead(raw);
				frames = file.numFrames;
				data = FloatArray.newClear(frames * 4);
				file.readData(data);
				file.close;
				// Energies of the early part and of the tail (both channels).
				early = 0;
				tail = 0;
				frames.do { |i|
					early = early + data[i * 4].squared + data[(i * 4) + 1].squared;
					tail = tail + data[(i * 4) + 2].squared + data[(i * 4) + 3].squared;
				};
				// Q: How are the two parts balanced?
				// A: Scaled by gains whose squares put the energies in the
				//    ratio 10^(earlyDb / 10) : 1; then the sum is scaled so that
				//    the mean energy of the two channels is 1.
				gainTail = 1 / tail.max(1e-30).sqrt;
				gainEarly = if(early > 0) { (10 ** (zone[\earlyDb] / 10)).sqrt / early.sqrt } { 0 };
				out = FloatArray.newClear(frames * 2);
				frames.do { |i|
					out[i * 2] = (data[i * 4] * gainEarly) + (data[(i * 4) + 2] * gainTail);
					out[(i * 2) + 1] = (data[(i * 4) + 1] * gainEarly) + (data[(i * 4) + 3] * gainTail);
				};
				energy = 0;
				out.do { |x| energy = energy + x.squared };
				scale = 1 / (energy / 2).sqrt;
				out = out * scale;
				path = mix.irPath(zone);
				writeFile.(path, out, 2, "float");
				firstTap = taps.collect { |t| t[0] }.minItem ? 0;
				results.add(zone);
				"IR % id % rt60 % s, % taps (first % ms, strongest % ms gain %), % frames, early/tail % dB -> %".format(
					zone[\name], zone[\id], zone[\rt60], taps.size, (firstTap * 1000).round(0.01),
					((taps[0] ? [0])[0] * 1000).round(0.01), ((taps[0] ? [0, 0])[1]).round(0.001),
					frames, zone[\earlyDb], path.replace(root +/+ "", "")).postln;
				// The six strongest taps before scaling: delay, gain (1 at 1 m), pan.
				taps.keep(6).do { |t, k|
					"TAP % % delay % ms gain % pan %".format(zone[\name], k, (t[0] * 1000).round(0.01), t[1].round(0.001), t[2].round(0.01)).postln;
				};
				renderZone.(index + 1);
			});
	};
};

renderVoice = {
	var raw, score, options;
	raw = scratch +/+ "vo_raw.wav";
	score = Score.new;
	[\mixAssetSeed, \mixVoiceRender].do { |name|
		score.add([0.0, ['/d_recv', SynthDescLib.global[name].def.asBytes]]);
	};
	score.add([0.0,
		Synth.basicNew(\mixAssetSeed, Server.default, 2000).newMsg(nil, [seed: seed]),
		Synth.basicNew(\mixVoiceRender, Server.default, 1000).newMsg(nil, [], \addToTail)]);
	score.add([2.1, [\c_set, 0, 0]]);
	options = ServerOptions.new.numOutputBusChannels_(1).verbosity_(-1);
	// The score file goes beside the output, as in renderZone.
	score.recordNRT(oscFilePath: raw ++ ".osc", outputFilePath: raw, sampleRate: rate, headerFormat: "WAV", sampleFormat: "float", options: options,
		action: {
			var file, data, peak, path, name;
			File.delete(raw ++ ".osc");
			file = SoundFile.openRead(raw);
			data = FloatArray.newClear(file.numFrames);
			file.readData(data);
			file.close;
			peak = data.abs.maxItem;
			data = data * (-1.dbamp / peak);
			name = mix.sampleFiles[0];
			path = mix.samplePath(name);
			writeFile.(path, data, 1, "int16");
			"SAMPLE % % frames (% s), peak -1 dBFS (raw peak % dB), 16 bit -> %".format(
				name, data.size, (data.size / rate).round(0.001), peak.ampdb.round(0.1), path.replace(root +/+ "", "")).postln;
			writeManifest.value;
		});
};

// Q: Why a manifest?
// A: The Godot tools fit Godot's reverb to these files and need each
//    zone's id, name, RT60 and return level; the manifest carries them
//    from this table to Godot, so they are written in one place.
writeManifest = {
	var path, file, entries, voice;
	voice = mix.families[mix.familyIndex(\voice)];
	entries = results.collect { |z|
		"    {\"id\": %, \"name\": \"%\", \"file\": \"%\", \"rt60\": %, \"wet_db\": %, \"early_db\": %, \"predelay\": %}".format(
			z[\id], z[\name], mix.irName(z), z[\rt60], z[\wetDb], z[\earlyDb], z[\predelay])
	};
	path = mix.irDir +/+ "ir_manifest.json";
	file = File(path, "w");
	file.write("{\n  \"sample_rate\": %,\n  \"format\": \"WAV, 32-bit float, 2 channels, unit mean energy per channel\",\n  \"voice_gain_db\": %,\n  \"voice_send_db\": %,\n  \"zones\": [\n%\n  ]\n}\n".format(
		rate, voice[\gainDb], voice[\sendDb], entries.join(",\n")));
	file.close;
	"RESULT % impulse responses, 1 sample, manifest %".format(results.size, path.replace(root +/+ "", "")).postln;
	AppClock.sched(0, { 0.exit; nil });
};

renderZone.(0);
)
