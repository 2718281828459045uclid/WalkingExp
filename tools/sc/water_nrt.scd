// water_nrt.scd
// Offline (non-real-time) render of the stream sound of
// audio/supercollider/25_water.scd. Called by tools/water_nrt.sh. scsynth
// renders a score to a file; no real-time server runs and nothing plays.
//
// Arguments: <06_spatial_audio.scd> <25_water.scd> <output .wav path>
// Block 1 of 06 runs first (~spatialize, PanAz, 2 channels), then block 1
// of 25 (~waterVoice and \stream). A probe SynthDef \waterProbe puts
// ~waterVoice through the spatializer at 2 m straight ahead on channels
// 0-1 and the bubble triggers on channel 2. The score plays, one after
// another (5 s each, measured from 2.5 s):
//   PROBE  speed 0, 0.5, 1, 2 m/s × flow 0.2, 1; and speed 1, flow 1, foam 1
//   STREAM the \stream SynthDef itself at 2, 8, 32 m (speed 1, flow 0.8)
// Report per case: peak and RMS of channels 0-1 in dBFS, NaN or infinite
// samples, bubbles per second (impulses on channel 2), zero crossings per
// second of channel 0. Exit 0 if no case is silent (peak below -60 dBFS),
// clips (peak at or above 0 dBFS) or holds NaN.

(
var args, spatialPath, waterPath, outPath, runBlock, cases, score, t, options, analyse;
args = thisProcess.argv;
spatialPath = args[0];
waterPath = args[1];
outPath = args[2];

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
~panner = \panAz;
runBlock.(spatialPath);
runBlock.(waterPath);

SynthDef(\waterProbe, { |speed = 1, flow = 0.5, foam = 0|
	var parts;
	parts = ~waterVoice.(speed, flow, foam);
	Out.ar(0, ~spatialize.(parts[0] * 0.5, 0, 0, 2, 2, 25, 0.15));
	Out.ar(2, parts[1]);
}).add;

// cases: [label, synth, arguments, start, length]
cases = List.new;
t = 0.1;
[0, 0.5, 1, 2].do { |speed|
	[0.2, 1.0].do { |flow|
		cases.add(["PROBE speed % flow % foam 0".format(speed, flow), \waterProbe, [speed: speed, flow: flow], t, 5]);
		t = t + 5;
	};
};
cases.add(["PROBE speed 1 flow 1.0 foam 1", \waterProbe, [speed: 1, flow: 1.0, foam: 1], t, 5]);
t = t + 5;
[2, 8, 32].do { |d|
	cases.add(["STREAM dist %".format(d), \stream, [dist: d, speed: 1, flow: 0.8, amp: 0.5], t, 5]);
	t = t + 5;
};

score = Score.new;
[\waterProbe, \stream].do { |name|
	score.add([0.0, ['/d_recv', SynthDescLib.global[name].def.asBytes]]);
};
cases.do { |c, i|
	score.add([c[3], Synth.basicNew(c[1], Server.default, 1000 + i).newMsg(nil, c[2])]);
	score.add([c[3] + c[4] - 0.001, ['/n_free', 1000 + i]]);
};
score.add([t + 0.1, [\c_set, 0, 0]]);

options = ServerOptions.new.numOutputBusChannels_(3).verbosity_(-1);

analyse = {
	var file, data, sr, failures, channels;
	failures = 0;
	channels = 3;
	file = SoundFile.openRead(outPath);
	sr = file.sampleRate;
	data = FloatArray.newClear(file.numFrames * channels);
	file.readData(data);
	file.close;
	cases.do { |c|
		var start, stop, sumSq, peak, bad, bubbles, crossings, previous, x, rms, seconds;
		start = ((c[3] + 2.5) * sr).asInteger;
		stop = ((c[3] + c[4] - 0.01) * sr).asInteger;
		seconds = (stop - start) / sr;
		sumSq = 0;
		peak = 0;
		bad = 0;
		bubbles = 0;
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
			x = data[frame * channels];
			if((x >= 0) != (previous >= 0)) { crossings = crossings + 1 };
			previous = x;
			if(data[(frame * channels) + 2] > 0) { bubbles = bubbles + 1 };
		};
		rms = (sumSq / (stop - start)).sqrt;
		"% : peak % dB  rms % dB  bad %  bubbles/s %  crossings/s %".format(
			c[0], peak.ampdb.round(0.1), rms.ampdb.round(0.1), bad,
			(bubbles / seconds).round(1), (crossings / seconds).round(10)
		).postln;
		if(peak < -60.dbamp or: { peak >= 1 } or: { bad > 0 }) { failures = failures + 1 };
	};
	"RESULT % cases, % failed, file %".format(cases.size, failures, outPath).postln;
	AppClock.sched(0, { failures.exit; nil });
};

score.recordNRT(
	outputFilePath: outPath,
	sampleRate: 48000,
	headerFormat: "WAV",
	sampleFormat: "float",
	options: options,
	action: analyse
);
)
