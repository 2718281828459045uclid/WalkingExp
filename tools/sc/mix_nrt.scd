// mix_nrt.scd
// Offline (non-real-time) renders of the Lesson 29 mix. Called by
// tools/mix_nrt.sh; tools/godot/mix_measure.gd (mode nrt) measures the
// files. scsynth renders scores to files; no real-time server runs and
// nothing plays.
//
// Arguments: <repository root> <output folder> [seed]
// Block 1 of 05, 06, 25 and 27, blocks 1-3 of 28 and blocks 1-2 of 29
// run first: the sources of every family and the mix's SynthDefs. Then
// five renders, each seeded (the server's generator from `seed`, the
// language's from `seed` for the score), so a second run gives the same
// samples:
//   stems.wav   10 channels, 10 s: each family raw (no fader) on its own
//               pair: steps 0-1 (four steps per second, impact 3), ambience
//               2-3 (crickets 10 m, a bird 15 m, the stream 8 m), wind 4-5
//               (bed at strength 0.3, detail at 4 m/s), music 6-7 (the
//               walk score at intensity 0.5, density 0.5), voice 8-9 (the
//               sample at 4 s). Godot measures each from 3.5 s on.
//   zones.wav   2 channels, 27.5 s: the reverb return of \mixZoneReverb.
//               A one-sample click into the send at 0.5 + 3.5 z s with only
//               zone z weighted; then pink noise into the send from 14.5 s,
//               open field until 17 s, a crossfade to the crawl gap in 20
//               steps of 0.1 s (as /env/zone arrives), the gap until 21 s;
//               the same again from 21 s with weights squared, so that the
//               gains sqrt(w) become w (an amplitude crossfade).
//   duck.wav    4 channels, 8 s: a 220 Hz tone at -20 dBFS through \mixDuck
//               on 0-1, the duck's gain (\mixDuckProbe) on 2, the key on 3.
//               Key: a 1 kHz square wave at -14 dBFS from 1 to 3 s, then the voice
//               through its strip (fader from the table) at 5 s.
//   master.wav  2 channels, 14 s: the whole graph of block 4 (strips, duck,
//               zone reverb, limiter) with every family playing; zones open
//               field, crawl gap (3.5 s), hollow (7 s), climbing face
//               (10.5 s); the voice at 6 s.
//   voice.wav   4 channels, 18 s: the voice through its strip (fader and
//               send from the table), dry on 0-1, the reverb return on 2-3;
//               zone z alone from 4.5 z s (weights without lag), the voice
//               at 4.5 z + 0.25 s. The reference for Godot's voice path
//               (tools/mix_godot.sh check).
// Then mix_nrt.json in the output folder describes the files for Godot.

(
var args, root, outDir, seed, rate, runBlocks, mix, families, zones, renders, renderAt, defs, addDefs, seedMsg;
var musicNotes, stemsScore, zonesScore, duckScore, masterScore, voiceScore, spectraMessages, irFrames, writeJson, voicePath, spectra;
args = thisProcess.argv;
root = args[0];
outDir = args[1];
seed = (args[2] ? "29").asInteger;
rate = 48000;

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
~speakers = 2;
~panner = \panAz;
runBlocks.(root +/+ "audio/supercollider/05_footsteps.scd", 1);
runBlocks.(root +/+ "audio/supercollider/06_spatial_audio.scd", 1);
runBlocks.(root +/+ "audio/supercollider/25_water.scd", 1);
runBlocks.(root +/+ "audio/supercollider/27_wind.scd", 1);
runBlocks.(root +/+ "audio/supercollider/28_score.scd", 3);
runBlocks.(root +/+ "audio/supercollider/29_mix.scd", 2);
mix = ~mix;
families = mix.families;
zones = mix.zones;
voicePath = mix.samplePath(mix.sampleFiles[0]);

SynthDef(\mixNrtSeed, { |seed = 29|
	RandSeed.ir(1, seed);
	Line.kr(0, 0, 0.01, doneAction: Done.freeSelf);
}).add;
SynthDef(\mixNrtClick, { |bus = 0|
	Out.ar(bus, Impulse.ar(0) ! 2);
	Line.kr(0, 0, 0.01, doneAction: Done.freeSelf);
}).add;
SynthDef(\mixNrtNoise, { |bus = 0, amp = 0.1|
	Out.ar(bus, [PinkNoise.ar, PinkNoise.ar] * amp);
}).add;
SynthDef(\mixNrtTone, { |bus = 0, amp = 0.1, freq = 220|
	Out.ar(bus, SinOsc.ar(freq) ! 2 * amp);
}).add;
// The duck's test key: a square wave of +-amp, whose magnitude is amp at
// every sample, so the duck's peak follower sees a constant level (a
// sine's magnitude falls between its peaks and the follower lags).
SynthDef(\mixNrtKey, { |bus = 0, amp = 0.2, freq = 1000, length = 2|
	var gate;
	gate = EnvGen.ar(Env([1, 1, 0], [length, 0]), doneAction: Done.freeSelf);
	Out.ar(bus, ((LFPulse.ar(freq) * 2) - 1) * amp * gate);
}).add;
SynthDef(\mixNrtKeyTap, { |in = 0, out = 0|
	Out.ar(out, In.ar(in, 1));
}).add;

defs = [\mixNrtSeed, \mixNrtClick, \mixNrtNoise, \mixNrtTone, \mixNrtKey, \mixNrtKeyTap,
	\stepGrass, \stepDirt, \stepRock, \crickets, \bird, \stream, \windBed, \windDetail,
	\scorePad, \scoreLead, \scoreBass,
	\mixStrip, \mixDuck, \mixDuckProbe, \mixZoneReverb, \mixMaster, \mixSample, \mixTap];
addDefs = { |score| defs.do { |name| score.add([0.0, ['/d_recv', SynthDescLib.global[name].def.asBytes]]) } };
// The seed synth first, at the head of the root group.
seedMsg = { |value| [\s_new, \mixNrtSeed, 999, 0, 0, \seed, value] };

// Groups in the order of block 4: 100 source, 101 strip, 102 fx, 103 master.
renderAt = { |score|
	score.add([0.0, [\g_new, 1, 0, 0]]);
	score.add([0.0, [\g_new, 100, 1, 1]]);
	score.add([0.0, [\g_new, 101, 3, 100]]);
	score.add([0.0, [\g_new, 102, 3, 101]]);
	score.add([0.0, [\g_new, 103, 3, 102]]);
};

// The voice buffer (bufnum 0) and the impulse responses: zone z, channel c
// read into buffer 10 + 2z + c, prepared into buffer 20 + 2z + c.
irFrames = zones.collect { |z| SoundFile.use(mix.irPath(z), { |f| f.numFrames }) };
spectra = zones.collect { |z, i| [20 + (2 * i), 21 + (2 * i)] }.flatten;
spectraMessages = { |score|
	score.add([0.0, [\b_allocRead, 0, voicePath]]);
	zones.do { |z, i|
		2.do { |c|
			var size;
			size = mix.fftSize * (irFrames[i] / (mix.fftSize / 2)).roundUp.asInteger;
			score.add([0.0, [\b_allocReadChannel, 10 + (2 * i) + c, mix.irPath(z), 0, 0, c]]);
			score.add([0.0, [\b_alloc, 20 + (2 * i) + c, size, 1]]);
			score.add([0.0, [\b_gen, 20 + (2 * i) + c, "PreparePartConv", 10 + (2 * i) + c, mix.fftSize]]);
		};
	};
};

// The walk score for `seconds` from `start`, every note on bus `out` in
// group `target` (the method of tools/sc/score_nrt.scd). Returns the next
// free node id.
musicNotes = { |score, start, seconds, out, target, firstNode|
	var sc, harmony, bass, lead, time, beats, bassBeat, leadBeat, nodeID, addNote, endTime;
	sc = ~score;
	sc.clock = nil;
	thisThread.randSeed = seed;
	sc.newState;
	Pdefn(\scoreIntensity, 0.5);
	Pdefn(\scoreDensity, 0.5);
	Pdefn(\scoreTension, 0.2);
	Pdefn(\scoreRegister, 0);
	Pdefn(\scoreMode, 2);
	harmony = Pdef(\scoreHarmony).asStream;
	bass = Pdef(\scoreBass).asStream;
	lead = sc.leadFor(\walk).asStream;
	nodeID = firstNode;
	time = start;
	beats = 0;
	bassBeat = 0;
	leadBeat = 0;
	endTime = start + seconds;
	addNote = { |ev, at, spb|
		var notes, sustain, extra;
		notes = ev[\midinote];
		if((notes.isRest.not) and: { ev[\silent] != true } and: { at < endTime }) {
			sustain = ev[\dur] * ev[\legato] * spb;
			extra = if(ev[\cutoff].notNil) { [\cutoff, ev[\cutoff]] } { [] };
			notes.asArray.do { |note|
				score.add([at, [\s_new, ev[\instrument], nodeID, 1, target, \freq, note.midicps, \amp, ev[\amp], \out, out] ++ extra]);
				score.add([at + sustain, [\n_set, nodeID, \gate, 0]]);
				nodeID = nodeID + 1;
			};
		};
	};
	while { time < endTime } {
		var ev, spb, barStart, barEnd, beatTime;
		ev = harmony.next(());
		spb = 60 / sc.state[\tempo];
		barStart = beats;
		barEnd = beats + sc.beatsPerBar;
		beatTime = { |b| time + ((b - barStart) * spb) };
		addNote.(ev, beatTime.(barStart), spb);
		while { bassBeat < barEnd } { ev = bass.next(()); addNote.(ev, beatTime.(bassBeat), spb); bassBeat = bassBeat + ev[\dur] };
		while { leadBeat < barEnd } { ev = lead.next(()); addNote.(ev, beatTime.(leadBeat), spb); leadBeat = leadBeat + ev[\dur] };
		time = beatTime.(barEnd);
		beats = barEnd;
	};
	nodeID
};

// Every family's reference material, from `start` to `stop`, on the buses
// of `buses` (family name -> bus index), in group `target`.
~mixNrtSources = { |score, start, stop, buses, target, firstNode|
	var nodeID, t, foot;
	nodeID = firstNode;
	// Steps: four per second (3 m/s at 0.75 m per step), grass 0.6, dirt 0.4,
	// amp = weight * 0.4 as in 05's responder.
	t = start + 0.25;
	foot = 0;
	while { t < stop } {
		[[\stepGrass, 0.6], [\stepDirt, 0.4]].do { |pair|
			score.add([t, [\s_new, pair[0], nodeID, 1, target, \amp, pair[1] * 0.4, \impact, 3, \slope, 0,
				\pan, [-0.15, 0.15][foot], \out, buses[\steps]]]);
			nodeID = nodeID + 1;
		};
		foot = 1 - foot;
		t = t + 0.25;
	};
	// Ambience: the scene's emitter kinds at typical distances.
	score.add([start, [\s_new, \crickets, nodeID, 1, target, \amp, 0.3, \az, 0.6, \el, 0.2, \dist, 10, \out, buses[\ambience]]]);
	score.add([start, [\s_new, \bird, nodeID + 1, 1, target, \amp, 0.25, \az, -1.0, \el, 0.3, \dist, 15, \out, buses[\ambience]]]);
	score.add([start, [\s_new, \stream, nodeID + 2, 1, target, \amp, 0.5, \az, 0.3, \el, -0.1, \dist, 8,
		\speed, 1, \flow, 0.8, \foam, 0.1, \out, buses[\ambience]]]);
	// Wind: the bed at Lesson 06's default strength, the detail at 4 m/s.
	score.add([start, [\s_new, \windBed, nodeID + 3, 1, target, \amp, 0.3, \strength, 0.3, \az, 0.5, \out, buses[\wind]]]);
	score.add([start, [\s_new, \windDetail, nodeID + 4, 1, target, \amp, 0.5, \speed, 4, \gust, 0.2,
		\foliage, 0.5, \edge, 0.3, \az, 0.5, \out, buses[\wind]]]);
	[0, 1, 2, 3, 4].do { |k| score.add([stop, [\n_free, nodeID + k]]) };
	nodeID = nodeID + 5;
	musicNotes.(score, start, stop - start, buses[\music], target, nodeID)
};

stemsScore = {
	var score, buses;
	score = Score.new;
	addDefs.(score);
	renderAt.(score);
	spectraMessages.(score);
	score.add([0.0, seedMsg.(seed)]);
	buses = (steps: 0, ambience: 2, wind: 4, music: 6, voice: 8);
	~mixNrtSources.(score, 0.0, 10.0, buses, 100, 1000);
	score.add([4.0, [\s_new, \mixSample, 900, 1, 100, \buf, 0, \out, buses[\voice]]]);
	score.add([10.5, [\c_set, 0, 0]]);
	[score, 10, 10.5]
};

zonesScore = {
	var score, send, weightsAt, t;
	score = Score.new;
	addDefs.(score);
	renderAt.(score);
	spectraMessages.(score);
	score.add([0.0, seedMsg.(seed + 1)]);
	send = 2;
	score.add([0.0, [\s_new, \mixZoneReverb, 500, 1, 102, \in, send, \out, 0, \lagTime, 0.3,
		\spectra, $[] ++ spectra ++ [$]]]);
	weightsAt = { |time, weights| score.add([time, [\n_set, 500, \weights, $[] ++ weights ++ [$]]]) };
	zones.do { |z, i|
		t = 0.5 + (3.5 * i);
		weightsAt.(t - 0.45, zones.collect { |y| if(y[\id] == z[\id]) { 1 } { 0 } });
		score.add([t, [\s_new, \mixNrtClick, 600 + i, 1, 100, \bus, send]]);
	};
	// Crossfades: equal power (as built), then amplitude (weights squared).
	[[14.5, false], [21.0, true]].do { |pair, k|
		var base, squared;
		base = pair[0];
		squared = pair[1];
		weightsAt.(base, [1, 0, 0, 0]);
		20.do { |step|
			var w;
			w = (step + 1) / 20;
			if(squared) { w = [(1 - w).squared, w.squared] } { w = [1 - w, w] };
			weightsAt.(base + 2.5 + (step * 0.1), [w[0], w[1], 0, 0]);
		};
	};
	score.add([14.5, [\s_new, \mixNrtNoise, 700, 1, 100, \bus, send, \amp, 0.1]]);
	score.add([27.5, [\c_set, 0, 0]]);
	[score, 2, 27.5]
};

duckScore = {
	var score, keyBus, voiceBus, duckBus, voice, settings;
	score = Score.new;
	addDefs.(score);
	renderAt.(score);
	spectraMessages.(score);
	score.add([0.0, seedMsg.(seed + 2)]);
	duckBus = 4;
	voiceBus = 6;
	keyBus = 8;
	voice = families[mix.familyIndex(\voice)];
	settings = [\threshDb, mix.duck[\threshDb], \slopeAbove, mix.duck[\slopeAbove], \attack, mix.duck[\attack], \release, mix.duck[\release]];
	score.add([0.0, [\s_new, \mixNrtTone, 400, 1, 100, \bus, duckBus, \amp, 0.1]]);
	score.add([0.0, [\s_new, \mixStrip, 410, 1, 101, \in, voiceBus, \out, 20, \sendBus, 22, \keyBus, keyBus,
		\gainDb, voice[\gainDb], \keyGain, 1]]);
	score.add([0.0, [\s_new, \mixDuck, 420, 1, 102, \in, duckBus, \key, keyBus, \out, 0] ++ settings]);
	score.add([0.0, [\s_new, \mixDuckProbe, 421, 1, 102, \key, keyBus, \out, 2] ++ settings]);
	score.add([0.0, [\s_new, \mixNrtKeyTap, 430, 1, 103, \in, keyBus, \out, 3]]);
	score.add([1.0, [\s_new, \mixNrtKey, 440, 1, 100, \bus, keyBus, \amp, 0.2, \length, 2]]);
	score.add([5.0, [\s_new, \mixSample, 450, 1, 100, \buf, 0, \out, voiceBus]]);
	score.add([8.0, [\c_set, 0, 0]]);
	[score, 4, 8.0]
};

masterScore = {
	var score, buses, settings;
	score = Score.new;
	addDefs.(score);
	renderAt.(score);
	spectraMessages.(score);
	score.add([0.0, seedMsg.(seed + 3)]);
	buses = mix.assignBuses(2);
	families.do { |f, i|
		score.add([0.0, [\s_new, \mixStrip, 300 + i, 1, 101, \in, buses[f[\name]],
			\out, if(f[\ducked]) { buses[\duck] } { buses[\master] }, \sendBus, buses[\send], \keyBus, buses[\key],
			\gainDb, f[\gainDb], \sendDb, f[\sendDb] ? -120, \keyGain, if(f[\name] == \voice) { 1 } { 0 }]]);
	};
	settings = [\threshDb, mix.duck[\threshDb], \slopeAbove, mix.duck[\slopeAbove], \attack, mix.duck[\attack], \release, mix.duck[\release]];
	score.add([0.0, [\s_new, \mixDuck, 310, 1, 102, \in, buses[\duck], \key, buses[\key], \out, buses[\master]] ++ settings]);
	score.add([0.0, [\s_new, \mixZoneReverb, 311, 1, 102, \in, buses[\send], \out, buses[\master], \spectra, $[] ++ spectra ++ [$]]]);
	score.add([0.0, [\s_new, \mixMaster, 312, 1, 103, \in, buses[\master], \out, 0, \ceilingDb, mix.ceilingDb]]);
	zones.do { |z, i|
		score.add([3.5 * i, [\n_set, 311, \weights, $[] ++ zones.collect { |y| if(y[\id] == z[\id]) { 1 } { 0 } } ++ [$]]]);
	};
	~mixNrtSources.(score, 0.0, 14.0, buses, 100, 1000);
	score.add([6.0, [\s_new, \mixSample, 900, 1, 100, \buf, 0, \out, buses[\voice]]]);
	score.add([14.5, [\c_set, 0, 0]]);
	[score, 2, 14.5]
};

voiceScore = {
	var score, voice;
	score = Score.new;
	addDefs.(score);
	renderAt.(score);
	spectraMessages.(score);
	score.add([0.0, seedMsg.(seed + 4)]);
	voice = families[mix.familyIndex(\voice)];
	score.add([0.0, [\s_new, \mixStrip, 410, 1, 101, \in, 4, \out, 0, \sendBus, 6, \keyBus, 8,
		\gainDb, voice[\gainDb], \sendDb, voice[\sendDb], \keyGain, 0]]);
	score.add([0.0, [\s_new, \mixZoneReverb, 420, 1, 102, \in, 6, \out, 2, \lagTime, 0.001,
		\spectra, $[] ++ spectra ++ [$]]]);
	zones.do { |z, i|
		score.add([4.5 * i, [\n_set, 420, \weights, $[] ++ zones.collect { |y| if(y[\id] == z[\id]) { 1 } { 0 } } ++ [$]]]);
		score.add([(4.5 * i) + 0.25, [\s_new, \mixSample, 900 + i, 1, 100, \buf, 0, \out, 4]]);
	};
	score.add([18.0, [\c_set, 0, 0]]);
	[score, 4, 18.0]
};

writeJson = {
	var file, familyText, zoneText;
	familyText = families.collect { |f, i|
		"    {\"name\": \"%\", \"channel\": %, \"gain_db\": %, \"target_lufs\": %, \"send_db\": %, \"ducked\": %}".format(
			f[\name], 2 * i, f[\gainDb], f[\targetLufs], f[\sendDb] ? "null", f[\ducked])
	};
	zoneText = zones.collect { |z, i|
		"    {\"id\": %, \"name\": \"%\", \"click\": %, \"rt60\": %, \"wet_db\": %, \"predelay\": %}".format(
			z[\id], z[\name], 0.5 + (3.5 * i), z[\rt60], z[\wetDb], z[\predelay])
	};
	file = File(outDir +/+ "mix_nrt.json", "w");
	file.write(("{\n  \"rate\": %,\n  \"fft_size\": %,\n  \"seed\": %,\n  \"ceiling_db\": %,\n" ++
		"  \"duck\": {\"thresh_db\": %, \"slope_above\": %, \"attack\": %, \"release\": %},\n" ++
		"  \"families\": [\n%\n  ],\n  \"zones\": [\n%\n  ]\n}\n").format(
		rate, mix.fftSize, seed, mix.ceilingDb, mix.duck[\threshDb], mix.duck[\slopeAbove], mix.duck[\attack], mix.duck[\release],
		familyText.join(",\n"), zoneText.join(",\n")));
	file.close;
};

// One render after another; each starts in the previous one's action.
renders = [["stems.wav", stemsScore], ["zones.wav", zonesScore], ["duck.wav", duckScore], ["master.wav", masterScore], ["voice.wav", voiceScore]];
~mixNrtNext = { |index|
	var entry, built, options, path;
	if(index >= renders.size) {
		writeJson.value;
		"RESULT % renders in %".format(renders.size, outDir).postln;
		AppClock.sched(0, { 0.exit; nil });
	} {
		entry = renders[index];
		built = entry[1].value;
		path = outDir +/+ entry[0];
		options = ServerOptions.new.numOutputBusChannels_(built[1]).numInputBusChannels_(0).verbosity_(-1);
		built[0].sort;
		// Q: Why name the score file (oscFilePath)?
		// A: Without it recordNRT writes the score to SuperCollider's tmp folder
		//    as temp_oscscore1001 in every new sclang, and two renders running
		//    at once overwrite each other's score. The score goes beside the
		//    output instead, and the action removes it.
		built[0].recordNRT(oscFilePath: path ++ ".osc", outputFilePath: path, sampleRate: rate, headerFormat: "WAV", sampleFormat: "float", options: options,
			duration: built[2],
			action: {
				File.delete(path ++ ".osc");
				"RENDERED % (% channels, % s)".format(entry[0], built[1], built[2]).postln;
				~mixNrtNext.(index + 1);
			});
	};
};
~mixNrtNext.(0);
)
