// wind_nrt.scd
// Offline (non-real-time) render of the wind detail of
// audio/supercollider/27_wind.scd. Called by tools/wind_nrt.sh. scsynth
// renders a score to a file; no real-time server runs and nothing plays.
//
// Arguments: <27_wind.scd> <output .wav path> [seed]
// Block 1 of 27 runs first (~windDetailVoice and \windDetail, 2 channels).
// A probe SynthDef \windProbe writes the voice's mix to channels 0-1, the
// first edge tone alone (4 mm) to channel 2 and the rustle's click
// triggers to channel 3. The score plays, one after another (4 s each,
// measured from 1.5 s):
//   CALM     speed 0, foliage 1, edge 1          (expected silent)
//   RUSTLE   foliage 1, edge 0, speed 2, 5, 10
//   WHISTLE  foliage 0, edge 1, speed 3, 6, 12
//   GUST     foliage 0.5, edge 0.5, speed 6 (the mean |U|), gust -0.5,
//            0, 0.5: the tone must follow u = speed (1 + gust), 3, 6 and
//            9 m/s, and the swell sounds only for gust 0.5
//   DETAIL   the \windDetail SynthDef itself (speed 6, gust 0.2, foliage
//            0.5, edge 0.5, az 0)
// Every case starts from the same seed of the server's random generator
// (default 27; the pattern of tools/sc/water_nrt.scd).
// Report per case: peak and RMS of channels 0-1 in dBFS, NaN or infinite
// samples, clicks per second (impulses on channel 3), the pitch of the
// 4 mm edge tone from the zero crossings of channel 2 (crossings / 2 per
// second; a narrow band around f crosses zero about 2f times per second)
// against 0.2 u / 0.004. Exit 0 if CALM is silent (peak below -80 dBFS),
// no other case is silent (below -60 dBFS), clips (0 dBFS or more) or
// holds NaN, and every measured pitch lies within 1 % of 0.2 u / 0.004.

(
var args, windPath, outPath, seed, runBlock, cases, score, t, options, analyse;
args = thisProcess.argv;
windPath = args[0];
outPath = args[1];
seed = (args[2] ? "27").asInteger;

// Runs block 1 of a file (the first lines "(" ... ")").
runBlock = { |path|
	var lines, block, inBlock, done;
	lines = File.readAllString(path).split($\n);
	block = List.new;
	inBlock = false;
	done = false;
	lines.do { |line|
		if(done.not) {
			case
			{ inBlock.not and: { line == "(" } } { inBlock = true }
			{ inBlock and: { line == ")" } } { done = true }
			{ inBlock } { block.add(line) };
		};
	};
	block.join("\n").interpret;
};

~speakers = 2;
runBlock.(windPath);

SynthDef(\windProbe, { |speed = 0, gust = 0, foliage = 0, edge = 0|
	var parts;
	parts = ~windDetailVoice.(speed, gust, foliage, edge);
	Out.ar(0, parts[0] + (parts[1] + parts[2]));
	Out.ar(2, parts[4]);
	Out.ar(3, parts[3]);
}).add;

// Sets the seed of random generator 0 before the case's synth runs (see
// tools/sc/water_nrt.scd for why the seed synth goes to the head).
SynthDef(\windSeed, { |seed = 27|
	RandSeed.ir(1, seed);
	Line.kr(0, 0, 0.01, doneAction: Done.freeSelf);
}).add;

// cases: [label, synth, arguments, start, length, u for the pitch or nil]
// u is the speed of the air, speed * (1 + gust): /env/wind sends the mean
// speed |U| and the gust factor apart.
cases = List.new;
t = 0.1;
cases.add(["CALM speed 0 foliage 1 edge 1", \windProbe, [speed: 0, foliage: 1, edge: 1], t, 4, nil]);
t = t + 4;
[2, 5, 10].do { |u|
	cases.add(["RUSTLE speed % foliage 1".format(u), \windProbe, [speed: u, foliage: 1], t, 4, nil]);
	t = t + 4;
};
[3, 6, 12].do { |u|
	cases.add(["WHISTLE speed % edge 1".format(u), \windProbe, [speed: u, edge: 1], t, 4, u]);
	t = t + 4;
};
[-0.5, 0, 0.5].do { |g|
	cases.add(["GUST speed 6 gust % foliage 0.5 edge 0.5".format(g), \windProbe, [speed: 6, gust: g, foliage: 0.5, edge: 0.5], t, 4, 6 * (1 + g)]);
	t = t + 4;
};
cases.add(["DETAIL synth speed 6 gust 0.2 foliage 0.5 edge 0.5", \windDetail, [speed: 6, gust: 0.2, foliage: 0.5, edge: 0.5, amp: 0.5, lagTime: 0.01], t, 4, nil]);
t = t + 4;

score = Score.new;
[\windSeed, \windProbe, \windDetail].do { |name|
	score.add([0.0, ['/d_recv', SynthDescLib.global[name].def.asBytes]]);
};
cases.do { |c, i|
	score.add([c[3],
		Synth.basicNew(\windSeed, Server.default, 2000 + i).newMsg(nil, [seed: seed]),
		Synth.basicNew(c[1], Server.default, 1000 + i).newMsg(nil, c[2], \addToTail)]);
	score.add([c[3] + c[4] - 0.001, ['/n_free', 1000 + i]]);
};
score.add([t + 0.1, [\c_set, 0, 0]]);

options = ServerOptions.new.numOutputBusChannels_(4).verbosity_(-1);

analyse = {
	var file, data, sr, failures, channels;
	failures = 0;
	channels = 4;
	File.delete(outPath ++ ".osc");
	file = SoundFile.openRead(outPath);
	sr = file.sampleRate;
	data = FloatArray.newClear(file.numFrames * channels);
	file.readData(data);
	file.close;
	cases.do { |c|
		var start, stop, sumSq, peak, bad, clicks, crossings, previous, x, rms, seconds, pitch, silent, measured, expected, offPitch;
		start = ((c[3] + 1.5) * sr).asInteger;
		stop = ((c[3] + c[4] - 0.01) * sr).asInteger;
		seconds = (stop - start) / sr;
		sumSq = 0;
		peak = 0;
		bad = 0;
		clicks = 0;
		crossings = 0;
		previous = 0;
		(start..(stop - 1)).do { |frame|
			2.do { |ch|
				x = data[(frame * channels) + ch];
				if(x.isNaN or: { x.abs == inf }) { bad = bad + 1 } {
					sumSq = sumSq + (x * x);
					peak = peak.max(x.abs);
				};
			};
			x = data[(frame * channels) + 2];
			if((x >= 0) != (previous >= 0)) { crossings = crossings + 1 };
			previous = x;
			if(data[(frame * channels) + 3] > 0) { clicks = clicks + 1 };
		};
		rms = (sumSq / (2 * (stop - start))).sqrt;
		measured = crossings / 2 / seconds;
		expected = if(c[5].notNil) { 0.2 * c[5] / 0.004 } { nil };
		offPitch = expected.notNil and: { (measured - expected).abs > (0.01 * expected) };
		pitch = if(expected.notNil) {
			"  tone % Hz (St u / d = % Hz, u % m/s)".format(measured.round(0.1), expected.round(0.1), c[5])
		} { "" };
		"% : peak % dB  rms % dB  bad %  clicks/s %%".format(
			c[0], peak.ampdb.round(0.1), rms.ampdb.round(0.1), bad, (clicks / seconds).round(1), pitch
		).postln;
		silent = if(c[0].beginsWith("CALM")) { peak >= -80.dbamp } { peak < -60.dbamp };
		if(silent or: { peak >= 1 } or: { bad > 0 } or: { offPitch }) { failures = failures + 1 };
	};
	"RESULT % cases, % failed, seed %, file %".format(cases.size, failures, seed, outPath).postln;
	AppClock.sched(0, { failures.exit; nil });
};

// Q: Why name the score file (oscFilePath)?
// A: Without it recordNRT writes the score to SuperCollider's tmp folder
//    as temp_oscscore1001 in every new sclang, and two renders running
//    at once overwrite each other's score. The score goes beside the
//    output instead, and analyse removes it.
score.recordNRT(
	oscFilePath: outPath ++ ".osc",
	outputFilePath: outPath,
	sampleRate: 48000,
	headerFormat: "WAV",
	sampleFormat: "float",
	options: options,
	action: analyse
);
)
