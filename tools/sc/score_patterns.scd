// score_patterns.scd
// Checks the Markov chains and the patterns of
// audio/supercollider/28_score.scd without a server. Called by
// tools/score_patterns.sh; sclang batch mode, nothing is played.
//
// Arguments: <28_score.scd> [bars per lead] [seed]
// Blocks 1-3 of 28_score.scd run first. Then, printing one line per check:
//   MATRIX      every row of calm, tense and their mixtures sums to 1, all
//               entries positive
//   STATIONARY  pi at tension 0, 0.5, 1 by power iteration; the residual
//               max |pi P - pi|; pi(0.5) against the average of pi(0) and
//               pi(1); the decay ratio of the error after 9-12 bars and
//               |lambda_2| from the mean decay over 2000 bars
//   EMPIRICAL   chord frequencies over 100 000 chain steps against pi
//   RETURN      mean number of bars between two tonic bars against 1 / pi_I
//   MELODY      the step chain's stationary distribution against 100 000
//               free steps
//   STREAM      the patterns' events from asStream / next: keys, ranges,
//               bar lengths, per lead (walk, climb, crawl, crouch) over
//               the given number of bars with the controls changing every
//               16 bars
//   RULES       R1-R5 recomputed from the events by a checker of its own:
//               violations per rule, how the notes were chosen, the size
//               of the steps
//   DENSITY     notes per beat of the walk lead at constant densities
//               against the expectation of subdivisionFor's weights
//   PDEF        a Pdefn change reaches the next event; setLead swaps the
//               Pdef's source
//   ORDER       the harmony, bass and lead played as rests on a fast
//               TempoClock, the harmony started before and after the
//               other two: with the harmony's timingOffset, every lead
//               downbeat reads the chord of its own bar in both orders;
//               without it, how many read another bar's
// Exit code: the number of failed checks.

(
var args, scorePath, barsPerLead, seed, runBlocks, failures, check, score;
var calm, tense, mixtures, rowError, minEntry, stationary, residual, matrix, dist, error, previousError, ratios, lambda2, logSum, size;
var counts, chord, steps, freq, worst, visits, lastVisit, gaps, melody, melodyPi, step, stepCounts;
var schedules, runLead, order;
args = thisProcess.argv;
scorePath = args[0];
barsPerLead = (args[1] ? "400").asInteger;
seed = (args[2] ? "28").asInteger;
failures = 0;
check = { |ok, label| if(ok.not) { failures = failures + 1; "FAIL  %".format(label).postln } };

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
thisThread.randSeed = seed;

// MATRIX
mixtures = [0, 0.25, 0.5, 0.75, 1].collect { |t| score.matrixAt(t) };
rowError = (mixtures ++ [score.calm, score.tense]).collect { |m| m.collect { |row| (row.sum - 1).abs }.maxItem }.maxItem;
minEntry = (mixtures ++ [score.calm, score.tense]).collect { |m| m.flat.minItem }.minItem;
"MATRIX rows sum to 1 within %, smallest entry %".format(rowError, minEntry).postln;
check.(rowError < 1e-12 and: { minEntry > 0 }, "transition matrices");

// STATIONARY
stationary = IdentityDictionary.new;
[0, 0.5, 1].do { |t|
	matrix = score.matrixAt(t);
	dist = score.stationaryOf(matrix, 200);
	stationary[t] = dist;
	residual = (0..5).collect { |j| (sum(dist.collect { |p, i| p * matrix[i][j] }) - dist[j]).abs }.maxItem;
	"STATIONARY tension % pi % (sum %, residual %)".format(t, dist.round(0.0001), dist.sum.round(1e-12), residual).postln;
	check.(residual < 1e-12, "stationary residual at %".format(t));
};
"STATIONARY pi(0.5) - (pi(0) + pi(1)) / 2 = %".format((stationary[0.5] - ((stationary[0] + stationary[1]) / 2)).round(0.0001)).postln;
[0, 0.5, 1].do { |t|
	matrix = score.matrixAt(t);
	dist = [1, 0, 0, 0, 0, 0];
	previousError = nil;
	ratios = List.new;
	gaps = List.new;
	12.do {
		dist = (0..5).collect { |j| sum(dist.collect { |p, i| p * matrix[i][j] }) };
		error = (dist - stationary[t]).abs.sum;
		gaps.add(error);
		if(previousError.notNil and: { previousError > 1e-14 }) { ratios.add(error / previousError) };
		previousError = error;
	};
	// Q: Why is the ratio of two successive errors not |lambda_2|?
	// A: Here lambda_2 is a complex pair. The error turns by its angle each
	//    bar while it shrinks by its modulus, so the ratio of two successive
	//    errors oscillates around |lambda_2|. The mean of log(ratio) over
	//    many bars converges to log |lambda_2|: the oscillation stays
	//    bounded while the number of bars grows.
	// Q: Why renormalize the error and remove its pi component each bar?
	// A: Without renormalizing, the error falls below the float limit after
	//    about 30 bars. The error's entries sum to 0, and pi P = pi, so the
	//    error has no part along pi; rounding adds one, which the eigenvalue
	//    1 would keep while the rest shrinks. Subtracting (sum of e) pi
	//    removes it.
	error = [1, 0, 0, 0, 0, 0] - stationary[t];
	logSum = 0;
	2000.do {
		error = (0..5).collect { |j| sum(error.collect { |p, i| p * matrix[i][j] }) };
		error = error - (stationary[t] * error.sum);
		size = error.abs.sum;
		logSum = logSum + size.log;
		error = error / size;
	};
	lambda2 = (logSum / 2000).exp;
	"STATIONARY tension % from the tonic: sum |pi_n - pi| after 1, 2, 4, 8 bars %, %, %, %; decay ratio after 9-12 bars about %; |lambda_2| % (mean decay over 2000 bars)".format(
		t, gaps[0].round(0.0001), gaps[1].round(0.0001), gaps[3].round(0.00001), gaps[7].round(0.000001), ratios[(ratios.size - 4)..].mean.round(0.001), lambda2.round(0.001)).postln;
	check.(lambda2 < 1, "|lambda_2| < 1 at %".format(t));
};

// EMPIRICAL and RETURN
[0, 0.5, 1].do { |t|
	matrix = score.matrixAt(t);
	counts = 0 ! 6;
	chord = 0;
	steps = 100000;
	visits = 0;
	lastVisit = 0;
	gaps = 0;
	steps.do { |k|
		chord = score.pickIndex(matrix[chord], 1.0.rand);
		counts[chord] = counts[chord] + 1;
		if(chord == 0) { gaps = gaps + (k - lastVisit); lastVisit = k; visits = visits + 1 };
	};
	freq = counts / steps;
	worst = (freq - stationary[t]).abs.maxItem;
	"EMPIRICAL tension % frequencies % largest |f - pi| %".format(t, freq.round(0.0001), worst.round(0.0001)).postln;
	check.(worst < 0.01, "empirical frequencies at %".format(t));
	"RETURN tension % mean bars between tonics % against 1 / pi_I = %".format(t, (gaps / visits).round(0.01), (1 / stationary[t][0]).round(0.01)).postln;
};

// MELODY
melody = (-4..4).collect { |d| score.stepRow(d) };
melodyPi = score.stationaryOf(melody, 400);
stepCounts = 0 ! 9;
step = 0;
100000.do {
	step = score.pickIndex(melody[step + 4], 1.0.rand) - 4;
	stepCounts[step + 4] = stepCounts[step + 4] + 1;
};
"MELODY steps -4..4 stationary % ".format(melodyPi.round(0.0001)).postln;
"MELODY steps -4..4 free chain  % largest difference %".format((stepCounts / 100000).round(0.0001), ((stepCounts / 100000) - melodyPi).abs.maxItem.round(0.0001)).postln;
"MELODY mean |step| (scale steps) %".format(sum(melodyPi.collect { |p, i| p * (i - 4).abs }).round(0.001)).postln;
check.(((stepCounts / 100000) - melodyPi).abs.maxItem < 0.01, "melody chain frequencies");

// STREAM and RULES
// The controls change every 16 bars: [intensity, density, tension, register, mode].
// The register moves by one level at a time, as ScoreMapper sends it
// (HysteresisLevels steps one level per change, at most once per 4 s).
schedules = [
	[0.2, 0.2, 0.0, 0, 2], [0.8, 0.9, 0.0, 1, 2], [0.5, 0.5, 1.0, 1, 1], [0.1, 0.1, 0.6, 0, 0],
	[0.9, 1.0, 0.2, -1, 0], [0.4, 0.6, 0.8, -1, 1], [0.6, 0.3, 0.0, 0, 2], [0.3, 0.8, 0.4, 1, 1]
];
runLead = { |name|
	var h, b, l, he, be, le, bar, position, broken, prevNote, prevBass, intervals, notes, beats, pad, previousPad, previousRegister, padMotion, keysOk, rangeOk, lengthOk, controls, window, lastChange, afterChange;
	score.newState;
	thisThread.randSeed = seed;
	score.setLead(name);
	h = Pdef(\scoreHarmony).asStream;
	b = Pdef(\scoreBass).asStream;
	l = Pdef(\scoreLead).asStream;
	broken = (range: 0, leap: 0, chordTone: 0, parallel: 0, pad: 0);
	intervals = List.new;
	notes = 0;
	keysOk = true;
	rangeOk = true;
	lengthOk = true;
	padMotion = 0;
	prevNote = nil;
	prevBass = nil;
	previousPad = nil;
	previousRegister = nil;
	lastChange = -10;
	afterChange = 0;
	barsPerLead.do { |k|
		controls = schedules[(k div: 16) % schedules.size];
		Pdefn(\scoreIntensity, controls[0]);
		Pdefn(\scoreDensity, controls[1]);
		Pdefn(\scoreTension, controls[2]);
		Pdefn(\scoreRegister, controls[3]);
		Pdefn(\scoreMode, controls[4]);
		he = h.next(Event.default);
		keysOk = keysOk and: { he[\instrument] == \scorePad } and: { he[\midinote].size == 3 } and: { he[\dur] == 4 } and: { he[\bar] == k } and: { he[\amp] > 0 } and: { he[\amp] <= 0.06 };
		pad = he[\midinote];
		window = score.padWindows[score.state[\register] + 1];
		rangeOk = rangeOk and: { pad.every { |m| (m >= window[0]) and: { m <= window[1] } } } and: { pad == pad.copy.sort } and: { (pad.last - pad.first) <= 12 };
		if(previousPad.notNil and: { previousRegister == score.state[\register] }) {
			padMotion = padMotion.max((pad - previousPad).abs.maxItem);
			if((pad - previousPad).abs.maxItem > score.maxPadMotion) { broken[\pad] = broken[\pad] + 1 };
		};
		if(previousRegister.notNil and: { previousRegister != score.state[\register] }) { lastChange = k };
		previousPad = pad;
		previousRegister = score.state[\register];
		2.do {
			be = b.next(Event.default);
			rangeOk = rangeOk and: { be[\midinote] >= score.bassWindow[0] } and: { be[\midinote] <= score.bassWindow[1] } and: { be[\midinote] == score.state[\bass] };
		};
		position = 0;
		while { position < 4 } {
			le = l.next(Event.default);
			position = position + le[\dur];
			if(name != \air) {
				keysOk = keysOk and: { le[\instrument] == \scoreLead } and: { le[\dur] > 0 } and: { le[\chordIndex] == score.state[\chord] };
			};
			if(le[\midinote].isKindOf(Rest).not and: { le[\midinote].isNumber }) {
				// The checker of this tool, apart from score.ruleBroken.
				var note, ctxWindow, tones;
				note = le[\midinote];
				ctxWindow = score.leadWindows[if(name == \crawl) { 0 } { le[\reg] + 1 }];
				tones = [0, 2, 4].collect { |j| score.scaleMidi(le[\chordIndex] + j, le[\modeIndex]) % 12 };
				if((note < ctxWindow[0]) or: { note > ctxWindow[1] }) { broken[\range] = broken[\range] + 1 };
				if(prevNote.notNil and: { (note - prevNote).abs > 7 }) { broken[\leap] = broken[\leap] + 1 };
				if((le[\downbeat] or: { [\climb, \crawl, \scramble].includes(name) }) and: { tones.includes(note % 12).not }) { broken[\chordTone] = broken[\chordTone] + 1 };
				if(prevNote.notNil and: { prevNote != note } and: { prevBass != le[\bassNote] } and: { ((prevNote - prevBass) % 12) == ((note - le[\bassNote]) % 12) } and: { [0, 7].includes((note - le[\bassNote]) % 12) }) { broken[\parallel] = broken[\parallel] + 1 };
				if(prevNote.notNil) { intervals.add((note - prevNote).abs) };
				if([\relaxed, \forced].includes(le[\how]) and: { (k - lastChange) <= 1 }) { afterChange = afterChange + 1 };
				prevNote = note;
				prevBass = le[\bassNote];
				notes = notes + 1;
			};
		};
		lengthOk = lengthOk and: { (position - 4).abs < 1e-9 };
	};
	"STREAM % % bars: keys %, ranges %, every bar 4 beats %, % notes (%/beat), pad motion at most % semitones".format(
		name, barsPerLead, keysOk, rangeOk, lengthOk, notes, (notes / (4 * barsPerLead)).round(0.01), padMotion).postln;
	"RULES % violations: R1 range %, R2 leap %, R3 chord tone %, R4 parallel %, R5 pad %; notes from the chain %, fallback %, relaxed %, forced % (% of them in the bar of a register change or the next); mean |interval| % semitones, largest %".format(
		name, broken[\range], broken[\leap], broken[\chordTone], broken[\parallel], broken[\pad], score.counts[\chain], score.counts[\fallback], score.counts[\relaxed], score.counts[\forced], afterChange,
		if(intervals.isEmpty) { 0 } { intervals.mean.round(0.01) }, if(intervals.isEmpty) { 0 } { intervals.maxItem }).postln;
	check.(keysOk and: { rangeOk } and: { lengthOk }, "stream keys and ranges (%)".format(name));
	// R1, R3 and R5 always hold; R4 may break only on relaxed notes, R2
	// only on forced ones; together under 1 % of the notes.
	check.((broken[\range] + broken[\chordTone] + broken[\pad] == 0)
		and: { broken[\parallel] <= (score.counts[\relaxed] + score.counts[\forced]) }
		and: { broken[\leap] <= score.counts[\forced] }
		and: { (score.counts[\relaxed] + score.counts[\forced]) < (0.01 * notes.max(1)) }, "rules (%)".format(name));
};
[\walk, \climb, \crawl, \crouch, \air].do { |name| runLead.(name) };

// DENSITY: notes per beat of the walk lead at a constant density, against
// the expectation of subdivisionFor's weights: E(d) = sum(w n) / sum(w)
// for a downbeat (no rest) and for the other three beats.
[0, 0.25, 0.5, 0.75, 1].do { |d|
	var l, notes, expected, e;
	score.newState;
	thisThread.randSeed = seed;
	score.setLead(\walk);
	Pdefn(\scoreDensity, d);
	Pdefn(\scoreRegister, 0);
	l = Pdef(\scoreLead).asStream;
	notes = 0;
	(4 * 200).do {
		var position;
		position = 0;
		while { position < 1 } {
			var le;
			le = l.next(Event.default);
			position = position + le[\dur];
			if(le[\midinote].isNumber) { notes = notes + 1 };
		};
	};
	e = { |down|
		var w;
		w = [if(down) { 0 } { 0.5 * (1 - d) }, 0.5, d, 0.6 * d.squared];
		(w * [0, 1, 2, 4]).sum / w.sum
	};
	expected = (e.(true) + (3 * e.(false))) / 4;
	"DENSITY % : % notes per beat over 200 bars, expected %".format(d, (notes / 800).round(0.001), expected.round(0.001)).postln;
	check.(((notes / 800) - expected).abs < 0.05, "notes per beat at density %".format(d));
};

// PDEF
score.newState;
Pdefn(\scoreIntensity, 0.25);
order = Pdef(\scoreHarmony).asStream;
counts = [order.next(Event.default)[\intensity]];
Pdefn(\scoreIntensity, 0.75);
counts = counts.add(order.next(Event.default)[\intensity]);
score.setLead(\climb);
worst = Pdef(\scoreLead).source;
score.setLead(\walk);
"PDEF Pdefn(\\scoreIntensity) 0.25 then 0.75 -> events read %; setLead(\\climb) source %, setLead(\\walk) source %, quant %".format(
	counts, worst.class, Pdef(\scoreLead).source.class, Pdef(\scoreLead).quant).postln;
check.((counts == [0.25, 0.75]) and: { worst !== Pdef(\scoreLead).source }, "Pdefn and Pdef control");

// ORDER: the patterns played as rests on a fast clock, with and without
// the harmony's timingOffset, started as block 4 starts them (at beat 1,
// for the bar line at beat 4). Each harmony event logs the bar line it
// belongs to and the bar it wrote; each lead downbeat logs its beat and the
// bar it read. Finishes the run (exit) when both runs are done.
{
	var run;
	// harmonyLast: start the harmony after the bass and the lead.
	run = { |offset, harmonyLast = false|
		var clock, harmonyLog, leadLog, players, mismatches, harmony, others;
		score.newState;
		score.setLead(\walk);
		harmonyLog = IdentityDictionary.new;
		leadLog = List.new;
		clock = TempoClock(16);
		harmony = {
			Pbindf(Pdef(\scoreHarmony), \type, \rest, \log, Pfunc { |ev|
				harmonyLog[(thisThread.beats + offset).round.asInteger] = ev[\bar]; 0
			}).play(clock, quant: Quant(4, 0, offset))
		};
		others = {
			[
				Pbindf(Pdef(\scoreBass), \type, \rest).play(clock, quant: 4),
				Pbindf(Pdef(\scoreLead), \type, \rest, \log, Pfunc { |ev|
					if(ev[\downbeat] == true) { leadLog.add([thisThread.beats.round.asInteger, score.state[\bar]]) }; 0
				}).play(clock, quant: 4)
			]
		};
		clock.schedAbs(1, {
			players = if(harmonyLast) { others.value ++ [harmony.value] } { [harmony.value] ++ others.value };
			nil
		});
		(4 * 34 / 16).wait;
		players.do(_.stop);
		clock.stop;
		mismatches = leadLog.count { |entry| harmonyLog[entry[0]] != entry[1] };
		[leadLog.size, mismatches, leadLog.first]
	};
	order = [run.(0.05), run.(0), run.(0.05, true), run.(0, true)];
	"ORDER harmony timingOffset 0.05 beats, harmony started first: % lead downbeats (first at beat %), % read another bar's chord".format(order[0][0], order[0][2][0], order[0][1]).postln;
	"ORDER no timingOffset, harmony started first: % lead downbeats, % read another bar's chord".format(order[1][0], order[1][1]).postln;
	"ORDER harmony timingOffset 0.05 beats, harmony started last: % lead downbeats, % read another bar's chord".format(order[2][0], order[2][1]).postln;
	"ORDER no timingOffset, harmony started last: % lead downbeats, % read another bar's chord".format(order[3][0], order[3][1]).postln;
	check.((order[0][1] == 0) and: { order[0][0] >= 30 } and: { order[0][2] == [4, 0] } and: { order[2][1] == 0 }, "harmony evaluated before the lead's downbeat");
	"RESULT % failure(s), seed %".format(failures, seed).postln;
	AppClock.sched(0, { failures.exit; nil });
}.fork(SystemClock);
)
