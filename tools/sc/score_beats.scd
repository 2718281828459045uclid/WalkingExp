// score_beats.scd
// Sending half of tools/score_roundtrip.sh. Run by sclang in batch mode;
// the receiving half is tools/godot/beat_listen.gd, run by Godot.
//
// Runs blocks 1-3 of audio/supercollider/28_score.scd, then:
//   - plays Pdef(\scoreHarmony) as rests (\type \rest) so that the chord
//     chain advances and the /music/bar messages carry changing chords;
//     no server is booted and nothing sounds
//   - starts the beat routine (score.startBeats) on a TempoClock against
//     127.0.0.1:<port> with the given lead, as block 4 does with s.latency
//   - stops after <beats> beats and exits 0
// Intensity is held at <intensity>, so the tempo stays constant
// (66 + 30 intensity bpm) and every tag spacing is one beat at that tempo.
//
// Arguments: <28_score.scd> <port> [beats] [lead seconds] [intensity]
//   defaults: 48 beats, lead 0.2 (the default s.latency), intensity 1

(
var args, scorePath, port, beats, lead, intensity, runBlocks, score, clock, address, harmony;
args = thisProcess.argv;
scorePath = args[0];
port = args[1].asInteger;
beats = (args[2] ? "48").asInteger;
lead = (args[3] ? "0.2").asFloat;
intensity = (args[4] ? "1").asFloat;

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
thisThread.randSeed = 28;
score.newState;
Pdefn(\scoreIntensity, intensity);
clock = TempoClock(score.tempoFor(intensity) / 60);
score.clock = clock;
address = NetAddr("127.0.0.1", port);

// As block 4: the harmony 0.05 beats ahead of the bar line, then the beats.
clock.schedAbs(1, {
	harmony = Pbindf(Pdef(\scoreHarmony), \type, \rest).play(clock, quant: Quant(4, 0, 0.05));
	score.startBeats(clock, address, lead);
	nil
});
"SEND % beats to port % at % bpm, lead % s".format(beats, port, score.tempoFor(intensity), lead).postln;

// Stop one beat after the last beat was sent.
clock.schedAbs(4 + beats, {
	score.stopBeats;
	harmony.stop;
	"SENT % beats, % bars".format(score.beatsSent, score.state[\bar] + 1).postln;
	AppClock.sched(0.5, { 0.exit; nil });
	nil
});
)
