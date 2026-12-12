// score_nrt.scd
// Offline (non-real-time) render of the Lesson 28 score. Called by
// tools/score_nrt.sh. scsynth renders a score to a file; no real-time
// server runs and nothing plays.
//
// Arguments: <28_score.scd> <output .wav path> [bars per scenario] [seed]
// Blocks 1-3 of 28_score.scd run first. Then the streams of
// Pdef(\scoreHarmony), Pdef(\scoreBass) and the lead of each scenario are
// pulled bar by bar, harmony first (block 4 gets the same order from the
// harmony's timingOffset). Each note event becomes one s_new and one
// n_set gate 0 at the end of its sustain (dur * legato). The scenarios
// follow one another without a pause, as the game's controls would:
//   walk calm, walk dense, climb high, crouch, crawl low, air tense
// The register moves one level at a time, as HysteresisLevels moves it.
// The language's random generator starts from the seed (default 28), so a
// second render gives the same notes; the SynthDefs draw no random numbers.
// Report per scenario: notes started, peak and RMS of both channels in
// dBFS, NaN or infinite samples. Exit 0 if no scenario is silent (peak
// below -60 dBFS), clips (peak at or above 0 dBFS) or holds NaN.

(
var args, scorePath, outPath, barsPer, seed, runBlocks, score, scenarios, nrt, nodeID, addNote;
var harmony, bass, bassBeat, beatTime, time, beats, windows, options, analyse;
args = thisProcess.argv;
scorePath = args[0];
outPath = args[1];
barsPer = (args[2] ? "6").asInteger;
seed = (args[3] ? "28").asInteger;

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

runBlocks.(scorePath, 3);
score = ~score;
score.clock = nil;
thisThread.randSeed = seed;
score.newState;

// [label, intensity, density, tension, register, mode, lead]
scenarios = [
	["walk calm", 0.3, 0.4, 0, 0, 2, \walk],
	["walk dense", 0.6, 1.0, 0.2, 0, 1, \walk],
	["climb high", 1.0, 0.5, 0.5, 1, 2, \climb],
	["crouch", 0.2, 0.3, 0, 0, 1, \crouch],
	["crawl low", 0.5, 0.3, 0, -1, 0, \crawl],
	["air tense", 0.8, 0.4, 1, 0, 0, \air]
];

nrt = Score.new;
[\scorePad, \scoreLead, \scoreBass].do { |name|
	nrt.add([0.0, ['/d_recv', SynthDescLib.global[name].def.asBytes]]);
};
nodeID = 1000;

// One note event -> s_new at `start` and gate 0 after its sustain.
// Returns the number of synths started.
addNote = { |ev, start, secondsPerBeat|
	var notes, sustain, extra;
	notes = ev[\midinote];
	if(notes.isRest or: { ev[\silent] == true }) { 0 } {
		sustain = ev[\dur] * ev[\legato] * secondsPerBeat;
		extra = if(ev[\cutoff].notNil) { [\cutoff, ev[\cutoff]] } { [] };
		notes.asArray.do { |note|
			nrt.add([start, ['/s_new', ev[\instrument], nodeID, 1, 0, \freq, note.midicps, \amp, ev[\amp]] ++ extra]);
			nrt.add([start + sustain, ['/n_set', nodeID, \gate, 0]]);
			nodeID = nodeID + 1;
		};
		notes.asArray.size
	}
};

harmony = Pdef(\scoreHarmony).asStream;
bass = Pdef(\scoreBass).asStream;
bassBeat = 0;
beats = 0;
time = 0.5;
windows = List.new;
scenarios.do { |sc|
	var lead, leadBeat, startTime, started;
	Pdefn(\scoreIntensity, sc[1]);
	Pdefn(\scoreDensity, sc[2]);
	Pdefn(\scoreTension, sc[3]);
	Pdefn(\scoreRegister, sc[4]);
	Pdefn(\scoreMode, sc[5]);
	// Q: Why a fresh lead stream per scenario?
	// A: setLead swaps the Pdef's source at a bar line; the new source
	//    starts its own stream there, with its beat count at 0.
	lead = score.leadFor(sc[6]).asStream;
	leadBeat = beats;
	startTime = time;
	started = 0;
	barsPer.do {
		var ev, spb, barStart, barEnd;
		// The harmony first: advanceBar() sets the chord, bass and tempo
		// that the bass and the lead of this bar read.
		ev = harmony.next(());
		spb = 60 / score.state[\tempo];
		barStart = beats;
		barEnd = beats + score.beatsPerBar;
		// Q: How does a beat become a time?
		// A: The tempo holds for the whole bar (advanceBar sets it on the
		//    bar line), so a beat b of this bar sounds at
		//    time + (b - barStart) * spb.
		beatTime = { |b| time + ((b - barStart) * spb) };
		started = started + addNote.(ev, beatTime.(barStart), spb);
		while { bassBeat < barEnd } {
			ev = bass.next(());
			started = started + addNote.(ev, beatTime.(bassBeat), spb);
			bassBeat = bassBeat + ev[\dur];
		};
		while { leadBeat < barEnd } {
			ev = lead.next(());
			started = started + addNote.(ev, beatTime.(leadBeat), spb);
			leadBeat = leadBeat + ev[\dur];
		};
		time = beatTime.(barEnd);
		beats = barEnd;
	};
	windows.add([sc[0], startTime, time, started, score.state[\tempo]]);
};
// Let the last releases ring out, then end the render.
nrt.add([time + 2.5, [\c_set, 0, 0]]);
nrt.sort;

options = ServerOptions.new.numOutputBusChannels_(2).verbosity_(-1);
analyse = {
	var file, data, sr, failures;
	failures = 0;
	File.delete(outPath ++ ".osc");
	file = SoundFile.openRead(outPath);
	sr = file.sampleRate;
	data = FloatArray.newClear(file.numFrames * 2);
	file.readData(data);
	file.close;
	windows.do { |w|
		var start, stop, sumSq, peak, bad, x, rms;
		start = (w[1] * sr).asInteger;
		stop = (w[2] * sr).asInteger.min(file.numFrames);
		sumSq = 0;
		peak = 0;
		bad = 0;
		(start * 2 .. (stop * 2) - 1).do { |i|
			x = data[i];
			if(x.isNaN or: { x.abs == inf }) { bad = bad + 1 } {
				sumSq = sumSq + (x * x);
				peak = peak.max(x.abs);
			};
		};
		rms = (sumSq / (2 * (stop - start))).sqrt;
		"SCENARIO % : % s at % bpm, % notes, peak % dB, rms % dB, bad %".format(
			w[0], (w[2] - w[1]).round(0.1), w[4], w[3], peak.ampdb.round(0.1), rms.ampdb.round(0.1), bad
		).postln;
		if(peak < -60.dbamp or: { peak >= 1 } or: { bad > 0 }) { failures = failures + 1 };
	};
	"RESULT % scenarios, % failed, seed %, % s, file %".format(windows.size, failures, seed, (time + 2.5).round(0.1), outPath).postln;
	AppClock.sched(0, { failures.exit; nil });
};
// Q: Why name the score file (oscFilePath)?
// A: Without it recordNRT writes the score to SuperCollider's tmp folder
//    as temp_oscscore1001 in every new sclang, and two renders running
//    at once overwrite each other's score. The score goes beside the
//    output instead, and analyse removes it.
nrt.recordNRT(
	oscFilePath: outPath ++ ".osc",
	outputFilePath: outPath,
	sampleRate: 48000,
	headerFormat: "WAV",
	sampleFormat: "float",
	options: options,
	action: analyse
);
)
