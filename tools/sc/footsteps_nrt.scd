// footsteps_nrt.scd
// Offline checks of audio/supercollider/05_footsteps.scd. Called by
// tools/footsteps_nrt.sh. No real-time server runs and nothing plays
// through the speakers.
//
// Arguments: <path to 05_footsteps.scd> <output .wav path> [seed]
//
// Part 1, the responder (blocks 2, 3 and 4). Block 2 runs with a
// stand-in for the server's network address that records what the
// responder would send to scsynth. This sclang sends itself five
// /foot/step messages over UDP: three bundles tagged 0.2 s ahead, one
// tagged 0.05 s in the past, one tagged "immediately". Report: one
// RESPONDER line per check, then the report line of block 3.
// Part 2, the SynthDefs (block 1). Score: for each surface (grass, dirt,
// rock), impacts 0.5, 1.5, 3.0 m/s and slopes -25, 0, +25 degrees:
// 27 steps, one every 0.5 s, rendered by scsynth in non-real-time mode.
// Every step starts from the same seed of the server's random generator
// (default 8), so a second render gives the same samples; another seed
// draws other noise and shows the spread between renders.
// Report: one STEP line per step with peak and RMS (dBFS), and a RESULT
// line. A step passes if it is audible (peak above -60 dBFS), below
// 0 dBFS, and free of NaN and infinity.
// Exit code: the number of failed checks of both parts.
// Block 2's responder counts every /foot/step on this sclang's port
// (NetAddr.langPort) whatever its sender. Part 1 assumes that no other
// process (a Godot scene sends to 127.0.0.1:57120) sends /foot/step to
// that port while it runs; a foreign message fails the RESPONDER checks.

(
var args, sourcePath, outPath, oscPath, seed, blocks, blockLines, inBlock, score, steps, spacing, options, analyse;
var checkResponder, responderFailures;
args = thisProcess.argv;
sourcePath = args[0];
outPath = args[1];
seed = (args[2] ? "8").asInteger;
oscPath = outPath ++ ".osc";
spacing = 0.5;

// Q: How are the blocks found?
// A: By the block convention of tools/sc/check_syntax.scd: a line
//    holding only "(" opens a block, the next line holding only ")"
//    closes it. blocks[0] is block 1 of the file, blocks[1] block 2, ...
blocks = List.new;
inBlock = false;
File.readAllString(sourcePath).split($\n).do { |line|
	case
	{ inBlock.not and: { line == "(" } } { inBlock = true; blockLines = List.new }
	{ inBlock and: { line == ")" } } { inBlock = false; blocks.add(blockLines.join("\n")) }
	{ inBlock } { blockLines.add(line) };
};

// Block 1 defines the SynthDefs in SynthDescLib.
blocks[0].interpret;

// Q: Why a synth that only sets a seed?
// A: Dust2, PinkNoise and WhiteNoise draw from the server's random
//    generator 0, which scsynth seeds from the clock at start. Without a
//    seed every render differs, and about 2 renders in 100 put the
//    loudest grass step above 0 dBFS. RandSeed reseeds the generator
//    when the seed synth first runs. The seed synth goes to the head of
//    the group and the step's synth to its tail, in the same bundle, so
//    the seed is set before the step draws its first sample (as in
//    tools/sc/water_nrt.scd).
SynthDef(\footSeed, { |seed = 8|
	RandSeed.ir(1, seed);
	Line.kr(0, 0, 0.01, doneAction: Done.freeSelf);
}).add;

// Runs blocks 2-4 and returns the number of failed checks. Call it
// inside a Routine: it waits for the messages to arrive.
checkResponder = {
	var sent, standIn, realAddr, cases, failures, check;
	failures = 0;
	sent = List.new;
	// Q: How can block 2 run without a server?
	// A: Block 2 hands its Synth messages to s.makeBundle, which sends
	//    them through s.addr, the server's network address. Here s.addr
	//    is an Event that answers the same calls and records the
	//    messages instead of sending them. Nothing reaches port 57110,
	//    so a server booted by someone else plays nothing.
	standIn = (
		addr: 2130706433, port: 57110, hostname: "127.0.0.1", socket: nil,
		isLocal: true, hasBundle: false,
		sendClumpedBundles: { |self, time ... messages| sent.add([time, messages]) },
		sendBundle: { |self, time ... messages| sent.add([time, messages]) },
		sendMsg: { |self ... message| sent.add([nil, [message]]) }
	);
	realAddr = s.addr;
	s.addr = standIn;
	blocks[1].interpret;

	// Each case: time tag in seconds from now (nil: "immediately"), the
	// /foot/step arguments, the delay range that block 2 should pass to
	// makeBundle, and the SynthDefs it should start (weight above 0.02).
	cases = [
		[0.2, [0, 3.0, 10.0, 1.0, 0.0, 0.0], [0.15, 0.2], [\stepGrass]],
		[0.2, [1, 3.0, -5.0, 0.5, 0.3, 0.2], [0.15, 0.2], [\stepGrass, \stepDirt, \stepRock]],
		[0.2, [0, 1.5, 20.0, 0.01, 0.0, 0.99], [0.15, 0.2], [\stepRock]],
		[-0.05, [1, 3.0, 0.0, 0.0, 1.0, 0.0], [0, 0], [\stepDirt]],
		[nil, [2, 4.2, 0.0, 0.0, 0.0, 1.0], [0, 0], [\stepRock]]
	];
	cases.do { |c|
		NetAddr.localAddr.sendBundle(c[0], ['/foot/step'] ++ c[1]);
		0.05.wait;
	};
	0.3.wait;
	s.addr = realAddr;

	check = { |ok, text|
		"RESPONDER % %".format(if(ok) { "ok  " } { "FAIL" }, text).postln;
		if(ok.not) { failures = failures + 1 };
	};
	check.(~steps.received == cases.size, "steps received: % of %".format(~steps.received, cases.size));
	check.(~steps.late == 1, "late steps: % (1 expected: the one tagged in the past)".format(~steps.late));
	check.(sent.size == cases.size, "bundles for scsynth: % of %".format(sent.size, cases.size));
	cases.do { |c, i|
		var time, messages, names;
		time = sent[i] !? { sent[i][0] };
		messages = (sent[i] !? { sent[i][1] }) ? [];
		// One /s_new message: [9, name, node id, add action, target, \amp, amp, ...]
		names = messages.collect { |m| m[1].asSymbol };
		check.(time.notNil and: { time.inclusivelyBetween(c[2][0], c[2][1] + 0.001) },
			"step %: bundle delay % s, expected % to % s".format(i + 1, time, c[2][0], c[2][1]));
		check.(names == c[3], "step %: synths %, expected %".format(i + 1, names, c[3]));
		messages.do { |m|
			var weight;
			weight = c[1][3 + [\stepGrass, \stepDirt, \stepRock].indexOf(m[1].asSymbol)];
			check.((m[6] - (weight * 0.4)).abs < 1e-6,
				"step %: % amp %, expected weight * 0.4 = %".format(i + 1, m[1], m[6], weight * 0.4));
		};
	};
	// Block 3 prints the report line; block 4 frees the responder.
	blocks[2].interpret;
	blocks[3].interpret;
	check.(OSCdef.all[\footStep].isNil, "block 4 frees the responder");
	failures
};

steps = List.new;
[\stepGrass, \stepDirt, \stepRock].do { |name|
	[0.5, 1.5, 3.0].do { |impact|
		[-25, 0, 25].do { |slope|
			steps.add([name, impact, slope]);
		};
	};
};

score = Score.new;
[\footSeed, \stepGrass, \stepDirt, \stepRock].do { |name|
	score.add([0.0, ['/d_recv', SynthDescLib.global[name].def.asBytes]]);
};
steps.do { |step, i|
	score.add([0.1 + (i * spacing),
		Synth.basicNew(\footSeed, Server.default, 2000 + i).newMsg(nil, [seed: seed]),
		Synth.basicNew(step[0], Server.default, 1000 + i)
			.newMsg(nil, [amp: 0.4, impact: step[1], slope: step[2]], \addToTail)]);
};
score.add([0.1 + (steps.size * spacing) + 0.5, [\c_set, 0, 0]]);

options = ServerOptions.new.numOutputBusChannels_(2).verbosity_(-1);

analyse = {
	var file, data, frames, failures, peakAll;
	failures = 0;
	peakAll = 0;
	File.delete(oscPath);
	file = SoundFile.openRead(outPath);
	data = FloatArray.newClear(file.numFrames * file.numChannels);
	file.readData(data);
	file.close;
	steps.do { |step, i|
		var start, stop, peak, sumSq, n, bad, x;
		start = ((0.1 + (i * spacing)) * file.sampleRate).asInteger * 2;
		stop = ((0.1 + ((i + 1) * spacing)) * file.sampleRate).asInteger * 2;
		stop = stop.min(data.size);
		peak = 0; sumSq = 0; bad = 0; n = stop - start;
		(start..(stop - 1)).do { |k|
			x = data[k];
			if(x.isNaN or: { x.abs == inf }) { bad = bad + 1 } {
				peak = peak.max(x.abs);
				sumSq = sumSq + (x * x);
			};
		};
		peakAll = peakAll.max(peak);
		"STEP % impact % slope %  peak % dB  rms % dB  bad %".format(
			step[0], step[1], step[2],
			peak.ampdb.round(0.1), (sumSq / n).sqrt.ampdb.round(0.1), bad
		).postln;
		if(peak < -60.dbamp or: { peak >= 1 } or: { bad > 0 }) { failures = failures + 1 };
	};
	"RESULT % steps, % failed, overall peak % dB, seed %, file %".format(steps.size, failures, peakAll.ampdb.round(0.1), seed, outPath).postln;
	"RESULT responder: % failed check(s)".format(responderFailures).postln;
	AppClock.sched(0, { (failures + responderFailures).exit; nil });
};

// The responder check waits for messages, so it runs in a Routine; the
// render starts after it.
// Q: Why name the score file (oscFilePath)?
// A: Without it recordNRT writes the score to SuperCollider's tmp folder
//    as temp_oscscore1001 in every new sclang, and two renders running
//    at once overwrite each other's score. The score goes beside the
//    output instead, and analyse removes it.
fork {
	responderFailures = checkResponder.value;
	score.recordNRT(
		oscFilePath: oscPath,
		outputFilePath: outPath,
		sampleRate: 48000,
		headerFormat: "WAV",
		sampleFormat: "float",
		options: options,
		action: analyse
	);
};
)
