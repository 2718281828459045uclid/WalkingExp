// dialogue_nrt.scd
// Offline (non-real-time) render of the Lesson 32 typewriter blips through
// the Lesson 29 voice strip and duck. Called by tools/dialogue_nrt.sh.
// scsynth renders the score to a file; no real-time server runs and
// nothing plays. sclang then reads the file and prints the measurements.
//
// Arguments: <repository root> <output folder> [characters per second] [blip every]
// Blocks 1-2 of audio/supercollider/29_mix.scd and block 1 of
// 32_dialogue.scd run first. The render, dialogue_nrt.wav, 3 channels, 5 s:
//   0  the duck's gain (\mixDuckProbe of 29_mix.scd, the mix's settings)
//   1  the key: the voice strip's mono key output (after the voice fader)
//   2  one blip at 440 Hz before any fader, at 0.25 s (its raw level)
// The blips of channels 0-1 follow DialogueSound's rule for the first
// line of data/dialogue/cairn_conversation.tres: the reveal advances in
// frames of 1/60 s by floor(t * rate) characters, spaces are not counted,
// one blip per `blip every` counted characters, at most one per frame.
// The reveal starts at 1 s.
//
// Printed lines:
//   BLIP   raw peak, peak after the voice fader, distance to the threshold
//   DUCK   blips, reveal length, the duck's mean and deepest gain during
//          the reveal, the time after the last blip until the gain is
//          back within 0.5 dB of 0
//   RESULT the output file

(
var args, root, outDir, rate, cps, every, runBlocks, mix, voice, text, frameRate, start;
var times, freqs, counted, shown, frame, score, path, options, duration, keyBus, voiceBus, rawBus;
args = thisProcess.argv;
root = args[0];
outDir = args[1];
cps = (args[2] ? "30").asFloat;
every = (args[3] ? "2").asInteger;
rate = 48000;
frameRate = 60;
start = 1.0;
duration = 5.0;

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
runBlocks.(root +/+ "audio/supercollider/32_dialogue.scd", 1);
mix = ~mix;
voice = mix.families[mix.familyIndex(\voice)];

SynthDef(\dialogueNrtTap, { |in = 0, out = 0|
	Out.ar(out, In.ar(in, 1));
}).add;

// The parsed text of line 'look' (the BBCode tags removed, as
// RichTextLabel.get_parsed_text() returns it).
text = "Five stones, stacked by hand on the bank. Someone marked this place.";

// Q: How are the blip times found?
// A: As the game does it, frame by frame: after frame k the reveal shows
//    floor(k / 60 * cps) characters; each character shown in this frame
//    that is not a space counts; when the count reaches `every`, a blip
//    is due, with the pitch of the last counted character. One blip per
//    frame.
times = List.new;
freqs = List.new;
counted = 0;
shown = 0;
frame = 0;
while { shown < text.size } {
	var now, due, code;
	frame = frame + 1;
	now = min(text.size, ((frame / frameRate) * cps + 1e-9).floor.asInteger);
	due = nil;
	// One step per character shown in this frame: k = 0 .. now - shown - 1.
	(now - shown).do { |k|
		code = text.ascii[shown + k];
		if(code > 32) {
			counted = counted + 1;
			if(counted >= every) { counted = 0; due = code };
		};
	};
	shown = now;
	due !? {
		times.add(start + (frame / frameRate));
		freqs.add(440 * (2 ** ([0, 2, 4, 7, 9][due % 5] / 12)));
	};
};

voiceBus = 4;
keyBus = 8;
rawBus = 10;
score = Score.new;
[\dialogueBlip, \dialogueNrtTap, \mixStrip, \mixDuckProbe].do { |name|
	score.add([0.0, ['/d_recv', SynthDescLib.global[name].def.asBytes]]);
};
// Groups: 100 source, 101 strip, 102 fx, as in block 4 of 29_mix.scd.
score.add([0.0, [\g_new, 100, 1, 0]]);
score.add([0.0, [\g_new, 101, 3, 100]]);
score.add([0.0, [\g_new, 102, 3, 101]]);
score.add([0.0, [\s_new, \mixStrip, 1010, 1, 101, \in, voiceBus, \out, 20, \sendBus, 22, \keyBus, keyBus,
	\gainDb, voice[\gainDb], \keyGain, 1]]);
score.add([0.0, [\s_new, \mixDuckProbe, 1020, 1, 102, \key, keyBus, \out, 0,
	\threshDb, mix.duck[\threshDb], \slopeAbove, mix.duck[\slopeAbove],
	\attack, mix.duck[\attack], \release, mix.duck[\release]]]);
score.add([0.0, [\s_new, \dialogueNrtTap, 1021, 1, 102, \in, keyBus, \out, 1]]);
score.add([0.0, [\s_new, \dialogueNrtTap, 1022, 1, 102, \in, rawBus, \out, 2]]);
score.add([0.25, [\s_new, \dialogueBlip, 2000, 1, 100, \out, rawBus, \freq, 440]]);
times.do { |t, i|
	score.add([t, [\s_new, \dialogueBlip, 3000 + i, 1, 100, \out, voiceBus, \freq, freqs[i]]]);
};
score.add([duration, [\c_set, 0, 0]]);
score.sort;

path = outDir +/+ "dialogue_nrt.wav";
options = ServerOptions.new.numOutputBusChannels_(3).numInputBusChannels_(0).verbosity_(-1);
// Q: Why name the score file (oscFilePath)?
// A: Without it recordNRT writes the score to SuperCollider's tmp folder
//    as temp_oscscore1001 in every new sclang, and two renders running
//    at once overwrite each other's score. The score goes beside the
//    output instead, and the action removes it.
score.recordNRT(oscFilePath: path ++ ".osc", outputFilePath: path, sampleRate: rate, headerFormat: "WAV", sampleFormat: "float",
	options: options, duration: duration, action: {
		AppClock.sched(0, {
			var file, data, frames, gain, key, raw, peakRaw, peakKey, revealEnd, from, to, sum, n, deepest, last, back, toDb;
			File.delete(path ++ ".osc");
			toDb = { |x| if(x > 0) { 20 * log10(x) } { -200 } };
			file = SoundFile.openRead(path);
			frames = file.numFrames;
			data = FloatArray.newClear(frames * 3);
			file.readData(data);
			file.close;
			gain = Array.fill(frames, { |i| data[3 * i] });
			key = Array.fill(frames, { |i| data[(3 * i) + 1] });
			raw = Array.fill(frames, { |i| data[(3 * i) + 2] });
			peakRaw = raw.abs.maxItem;
			peakKey = key.abs.maxItem;
			"BLIP raw peak % dBFS; after the voice fader (% dB) % dBFS, % dB above the duck threshold (% dBFS)".format(
				toDb.(peakRaw).round(0.01), voice[\gainDb], toDb.(peakKey).round(0.01),
				(toDb.(peakKey) - mix.duck[\threshDb]).round(0.01), mix.duck[\threshDb]).postln;
			revealEnd = start + (frame / frameRate);
			from = (start * rate).asInteger;
			to = (revealEnd * rate).asInteger;
			sum = 0;
			n = 0;
			deepest = 0;
			(from..to).do { |i|
				var db;
				db = toDb.(gain[i]);
				sum = sum + db;
				n = n + 1;
				deepest = min(deepest, db);
			};
			last = (times.last * rate).asInteger;
			back = nil;
			(last..(frames - 1)).do { |i|
				if(back.isNil and: { toDb.(gain[i]) > -0.5 } and: { i > (last + (0.02 * rate)) }) { back = i };
			};
			"DUCK % blips over % s (% characters at % per second, one blip per % counted): mean gain % dB, deepest % dB; within 0.5 dB of 0 % ms after the last blip".format(
				times.size, (revealEnd - start).round(0.001), text.size, cps, every,
				(sum / n).round(0.01), deepest.round(0.01),
				back !? { ((back - last) / rate * 1000).round(1) } ? "never").postln;
			"RESULT %".format(path).postln;
			0.exit;
			nil
		});
	});
)
