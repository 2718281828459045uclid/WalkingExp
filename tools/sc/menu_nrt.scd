// menu_nrt.scd
// Offline (non-real-time) render of the Lesson 33 level stage and of a
// Lesson 29 strip whose fader takes a /mix/level offset. Called by
// tools/menu_nrt.sh. scsynth renders the score to a file; no real-time
// server runs and nothing plays. sclang then reads the file and prints
// the measurements.
//
// Arguments: <repository root> <output folder>
// Blocks 1-2 of audio/supercollider/29_mix.scd and block 1 of
// 33_menu.scd run first. The render, menu_nrt.wav, 2 channels, 4.5 s, a
// constant signal of 1 (0 dBFS) in, so a sample's level in dB is the gain:
//   0  through \menuLevel (the master stage):
//        0.5 s  paused 1 (what /game/pause 1 sets)
//        1.5 s  paused 0
//        2.5 s  levelDb -120 (/mix/level master at the lowest slider value)
//        3.5 s  levelDb -6
//   1  through \mixStrip with the music family's fader; at 2.0 s the fader
//      becomes the family's gainDb - 12 (what /mix/level music -12 sets)
//
// Printed lines:
//   PAUSE  level fadeTime after the pause; time to within 0.5 dB of pausedDb
//   RETURN time after the resume to within 0.5 dB of 0 dB
//   MUTE   time to -60 dB; level fadeTime after the mute
//   LEVEL  time from -120 dB to within 0.5 dB of -6 dB
//   STRIP  steady gain before and after the offset
//   RESULT the output file

(
var args, root, outDir, rate, runBlocks, mix, music, score, path, options, duration, fadeTime, pausedDb;
args = thisProcess.argv;
root = args[0];
outDir = args[1];
rate = 48000;
duration = 4.5;

runBlocks = { |file, count|
	var lines, block, inBlock, done;
	lines = File.readAllString(file).split($\n);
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
runBlocks.(root +/+ "audio/supercollider/29_mix.scd", 2);
runBlocks.(root +/+ "audio/supercollider/33_menu.scd", 1);
mix = ~mix;
music = mix.families[mix.familyIndex(\music)];
fadeTime = SynthDescLib.global[\menuLevel].controlDict[\fadeTime].defaultValue;
pausedDb = SynthDescLib.global[\menuLevel].controlDict[\pausedDb].defaultValue;

SynthDef(\menuNrtOne, { |out = 0|
	Out.ar(out, DC.ar(1) ! 2);
}).add;
SynthDef(\menuNrtTap, { |in = 0, out = 0|
	Out.ar(out, In.ar(in, 1));
}).add;

score = Score.new;
[\menuLevel, \mixStrip, \menuNrtOne, \menuNrtTap].do { |name|
	score.add([0.0, ['/d_recv', SynthDescLib.global[name].def.asBytes]]);
};
// Groups: 100 sources, 101 the stages, 102 the taps.
score.add([0.0, [\g_new, 100, 1, 0]]);
score.add([0.0, [\g_new, 101, 3, 100]]);
score.add([0.0, [\g_new, 102, 3, 101]]);
score.add([0.0, [\s_new, \menuNrtOne, 1000, 1, 100, \out, 4]]);
score.add([0.0, [\s_new, \menuNrtOne, 1001, 1, 100, \out, 8]]);
score.add([0.0, [\s_new, \menuLevel, 1010, 1, 101, \bus, 4]]);
score.add([0.0, [\s_new, \mixStrip, 1011, 1, 101, \in, 8, \out, 12, \sendBus, 16, \keyBus, 18, \gainDb, music[\gainDb]]]);
score.add([0.0, [\s_new, \menuNrtTap, 1020, 1, 102, \in, 4, \out, 0]]);
score.add([0.0, [\s_new, \menuNrtTap, 1021, 1, 102, \in, 12, \out, 1]]);
score.add([0.5, [\n_set, 1010, \paused, 1]]);
score.add([1.5, [\n_set, 1010, \paused, 0]]);
score.add([2.0, [\n_set, 1011, \gainDb, music[\gainDb] - 12]]);
score.add([2.5, [\n_set, 1010, \levelDb, -120]]);
score.add([3.5, [\n_set, 1010, \levelDb, -6]]);
score.add([duration, [\c_set, 0, 0]]);
score.sort;

path = outDir +/+ "menu_nrt.wav";
options = ServerOptions.new.numOutputBusChannels_(2).numInputBusChannels_(0).verbosity_(-1);
// Q: Why name the score file (oscFilePath)?
// A: Without it recordNRT writes the score to SuperCollider's tmp folder
//    as temp_oscscore1001 in every new sclang, and two renders running
//    at once overwrite each other's score. The score goes beside the
//    output instead, and the action removes it.
score.recordNRT(oscFilePath: path ++ ".osc", outputFilePath: path, sampleRate: rate, headerFormat: "WAV", sampleFormat: "float",
	options: options, duration: duration, action: {
		AppClock.sched(0, {
			var file, data, frames, level, strip, toDb, dbAt, firstTime;
			File.delete(path ++ ".osc");
			toDb = { |x| if(x > 0) { 20 * log10(x) } { -200 } };
			file = SoundFile.openRead(path);
			frames = file.numFrames;
			data = FloatArray.newClear(frames * 2);
			file.readData(data);
			file.close;
			level = Array.fill(frames, { |i| toDb.(data[2 * i]) });
			strip = Array.fill(frames, { |i| toDb.(data[(2 * i) + 1]) });
			dbAt = { |list, t| list[(t * rate).asInteger] };
			// The first time after `from` at which test.(dB) holds, in seconds after `from`.
			firstTime = { |list, from, test|
				var i, found;
				i = (from * rate).asInteger;
				found = nil;
				while { found.isNil and: { i < frames } } {
					if(test.(list[i])) { found = i };
					i = i + 1;
				};
				found !? { (found / rate) - from }
			};
			"PAUSE pausedDb % dB, fadeTime % s: % dB at % s after the pause; within 0.5 dB of % dB after % s".format(
				pausedDb, fadeTime, dbAt.(level, 0.5 + fadeTime).round(0.001), fadeTime, pausedDb,
				firstTime.(level, 0.5, { |db| db < (pausedDb + 0.5) }).round(0.001)).postln;
			"RETURN within 0.5 dB of 0 dB after % s; % dB at % s after the resume".format(
				firstTime.(level, 1.5, { |db| db > -0.5 }).round(0.001), dbAt.(level, 1.5 + fadeTime).round(0.001), fadeTime).postln;
			"MUTE -60 dB after % s; % dB at % s after the mute".format(
				firstTime.(level, 2.5, { |db| db < -60 }).round(0.001), dbAt.(level, 2.5 + fadeTime).round(0.01), fadeTime).postln;
			"LEVEL within 0.5 dB of -6 dB after % s".format(
				firstTime.(level, 3.5, { |db| db > -6.5 }).round(0.001)).postln;
			"STRIP music fader % dB: % dB before, % dB after the offset -12 (at 1.9 s and 2.5 s)".format(
				music[\gainDb], dbAt.(strip, 1.9).round(0.001), dbAt.(strip, 2.5).round(0.001)).postln;
			"RESULT %".format(path).postln;
			0.exit;
			nil
		});
	});
)
