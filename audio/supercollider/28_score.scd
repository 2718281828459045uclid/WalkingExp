// 28_score.scd
// A generative score that follows the player (Lesson 28): harmony from a
// Markov chain whose transition matrix moves with the player's tension, a
// lead line from a second chain filtered by voice-leading rules, patterns
// whose parameters follow the game through Pdefns, and a beat clock that
// sends every beat back to Godot.
//
// How the files relate:
//   game/src/music/score_mapper.gd   sends to sclang (port 57120)
//     /music/controls  intensity density tension register mode traversal
//                      f f f i i i     10 times per second
//       intensity  0..1   speed and effort
//       density    0..1   wind and water near the player
//       tension    0..1   balance margin while leaning and standing still;
//                         1 in the air
//       register   -1, 0, 1   low, mid, high (altitude)
//       mode       0, 1, 2    aeolian, dorian, ionian (sun elevation)
//       traversal  0..5   walk, crouch, crawl, scramble, climb, air
//     /music/traversal  name  s       on change: walk crouch crawl
//                                     scramble climb air
//   block 4 here: OSCdef(\musicControls) writes the values into the
//     Pdefns \scoreIntensity, \scoreDensity, \scoreTension,
//     \scoreRegister, \scoreMode; OSCdef(\musicTraversal) swaps the
//     source of Pdef(\scoreLead) at the next bar line
//   block 3's beat routine sends to Godot (port 9000), on every beat, one
//     bundle whose time tag is the time the beat sounds (logical time +
//     lead, lead = s.latency):
//     /music/beat  bar beat beats_per_bar tempo lead    i i i f f
//     /music/bar   bar chord mode                       i s s  (downbeats)
//   game/src/music/beat_follower.gd    reads them and flashes the HUD
//   tools/score_patterns.sh   runs blocks 1-3 in sclang batch mode and
//                             checks the chains and the patterns' streams
//   tools/score_nrt.sh        renders a passage offline and checks levels
//   tools/score_roundtrip.sh  runs block 3's beat clock against a Godot
//                             receiver and measures latency and jitter
//
// Blocks 1-3 need no server. Block 4 needs it: boot it yourself (s.boot),
// then run blocks 1-4. Blocks 5 (report) and 6 (stop) use no server.
//
// The constraint rules (README section 3.6), tested for every lead note
// (R1 and R3 always hold; when no note keeps all four, R4 gives way first,
// then R2; leadNote() says when):
//   R1 range      the note lies in the lead window of the bar's register
//   R2 leap       |note - previous note| <= 7 semitones (a fifth)
//   R3 downbeat   the first note of a bar is a tone of the bar's chord
//                 (in the climb, scramble and crawl leads: every note)
//   R4 parallels  no parallel perfect fifths or octaves against the bass:
//                 when the bass and the lead both move, (lead - bass) mod
//                 12 may not be 0 or 7 on both sides of the move
//   R5 pad        while the register stays, no pad voice moves more than
//                 5 semitones from one chord to the next


// 1. Data and functions of the score (no server).
(
var score;
score = ();

// Q: Why an Event with functions instead of a class?
// A: A class must be compiled into the class library, which needs a
//    recompile and cannot be run block by block. An Event stores functions
//    under names; score.chordStep(0, 0.5) calls the function stored at
//    \chordStep with the Event itself as the first argument (`self`), then
//    the given arguments. Names that Event already understands (next,
//    reset, size, play, choose, blend, render, ...) must be avoided: the
//    Event's own method would answer instead.

score.root = 62;              // D4: the tonic of every mode
score.beatsPerBar = 4;
score.modeNames = [\aeolian, \dorian, \ionian];    // index = /music/controls mode
score.modes = [
	[0, 2, 3, 5, 7, 8, 10],   // aeolian
	[0, 2, 3, 5, 7, 9, 10],   // dorian
	[0, 2, 4, 5, 7, 9, 11]    // ionian
];
// Chords by scale degree. The case of the numeral is the ionian quality;
// in aeolian, "I" is a minor triad and "ii" a diminished one.
score.chordNames = ["I", "ii", "iii", "IV", "V", "vi"];

// Transition matrices: row = the chord now, column = the next chord, in
// the order of chordNames. Every row sums to 1 (tests check it).
// calm: the tonic and subdominant lead; V resolves to I.
score.calm = [
	[0.10, 0.15, 0.10, 0.30, 0.20, 0.15],   // I  ->
	[0.10, 0.05, 0.05, 0.10, 0.60, 0.10],   // ii ->
	[0.10, 0.05, 0.05, 0.30, 0.10, 0.40],   // iii->
	[0.35, 0.15, 0.05, 0.05, 0.30, 0.10],   // IV ->
	[0.60, 0.05, 0.05, 0.10, 0.05, 0.15],   // V  ->
	[0.10, 0.30, 0.10, 0.30, 0.15, 0.05]    // vi ->
];
// tense: ii and V are visited more, V often avoids I (V -> vi, the
// deceptive cadence), and I stays on I for a second bar in 5 % of cases.
score.tense = [
	[0.05, 0.25, 0.05, 0.15, 0.40, 0.10],
	[0.05, 0.05, 0.05, 0.05, 0.75, 0.05],
	[0.05, 0.10, 0.05, 0.10, 0.20, 0.50],
	[0.10, 0.25, 0.05, 0.05, 0.50, 0.05],
	[0.20, 0.05, 0.10, 0.05, 0.20, 0.40],
	[0.05, 0.35, 0.05, 0.15, 0.35, 0.05]
];

// MIDI windows per register (-1, 0, 1 -> index 0, 1, 2).
score.padWindows = [[50, 67], [55, 72], [60, 77]];
score.leadWindows = [[57, 74], [62, 79], [67, 84]];
score.bassWindow = [38, 49];
score.maxLeap = 7;
score.maxPadMotion = 5;

// The transition matrix at a tension t: (1 - t) calm + t tense.
// Q: Why is the mixture again a transition matrix?
// A: Each row of it is (1 - t) times a probability row plus t times
//    another: its entries stay >= 0 and its sum is (1 - t) + t = 1.
score.matrixAt = { |self, tension|
	var t;
	t = tension.clip(0, 1);
	self.calm.collect { |row, i| (row * (1 - t)) + (self.tense[i] * t) }
};

// The stationary distribution pi of a transition matrix P, by power
// iteration: start uniform and replace pi by pi P until it stops changing.
// Q: Why does this converge?
// A: Every entry of these matrices is positive, so the chain can reach
//    every chord from every chord in one step. Perron-Frobenius: P then
//    has the eigenvalue 1 once, every other eigenvalue has modulus < 1,
//    and pi P^n approaches the left eigenvector of 1 from any start, with
//    an error shrinking as |lambda_2|^n (README P2).
score.stationaryOf = { |self, matrix, iterations = 200|
	var n, dist;
	n = matrix.size;
	dist = Array.fill(n, { 1 / n });
	iterations.do {
		dist = (0..(n - 1)).collect { |j| sum(dist.collect { |p, i| p * matrix[i][j] }) };
	};
	dist
};

// An index drawn with the given weights (they need not sum to 1), from
// a uniform number u in [0, 1).
score.pickIndex = { |self, weights, u|
	var total, target, running, index;
	total = weights.sum;
	target = u * total;
	running = 0;
	index = weights.size - 1;
	block { |break|
		weights.do { |w, i|
			running = running + w;
			if(target < running) { index = i; break.value };
		};
	};
	index
};

// One step of the harmony chain from the chord index `current`.
score.chordStep = { |self, current, tension, u|
	self.pickIndex(self.matrixAt(tension)[current], u ? 1.0.rand)
};

// The MIDI note of scale step n (0 = the tonic D4; 7 = D5; -1 = the
// seventh below) in a mode.
score.scaleMidi = { |self, n, modeIndex|
	self.root + (12 * n.div(7)) + self.modes[modeIndex][n % 7]
};

// The scale step whose note lies nearest to a MIDI note (the lower one on
// a tie).
score.scaleIndexOf = { |self, midi, modeIndex|
	var guess, best, bestDistance, d;
	guess = ((midi - self.root) * 7 / 12).round.asInteger;
	best = guess;
	bestDistance = inf;
	((guess - 3)..(guess + 3)).do { |n|
		d = (self.scaleMidi(n, modeIndex) - midi).abs;
		if(d < bestDistance) { best = n; bestDistance = d };
	};
	best
};

// Pitch classes (0..11) of the triad on a chord index.
score.chordTones = { |self, chord, modeIndex|
	[0, 2, 4].collect { |k| self.scaleMidi(chord + k, modeIndex) % 12 }
};

score.isChordTone = { |self, midi, chord, modeIndex|
	self.chordTones(chord, modeIndex).includes(midi % 12)
};

// Three pad notes for a chord: every placement of its three pitch classes
// in the register's window spanning at most an octave; the one nearest to
// the previous voicing (sum of the voices' motions), or to the window's
// middle when there is none.
// Q: Why the sum of the motions?
// A: It is the taxicab distance between two chords seen as points in
//    pitch space (Tymoczko, A Geometry of Music): the smallest sum keeps
//    common tones and moves the other voices by step, the voice leading a
//    choir would sing.
score.voicingFor = { |self, chord, modeIndex, register, previous|
	var window, options, combos, best, bestCost, cost, middle;
	window = self.padWindows[register + 1];
	middle = window.mean;
	options = self.chordTones(chord, modeIndex).collect { |pc|
		(window[0]..window[1]).select { |m| m % 12 == pc }
	};
	combos = options.allTuples.collect(_.sort).select { |v| (v.last - v.first) <= 12 };
	bestCost = inf;
	combos.do { |v|
		cost = if(previous.isNil) { (v.mean - middle).abs } { (v - previous).abs.sum };
		if(cost < bestCost) { best = v; bestCost = cost };
	};
	best
};

// The bass: the chord's root in the bass window.
score.bassFor = { |self, chord, modeIndex|
	var pc, low;
	pc = self.scaleMidi(chord, modeIndex) % 12;
	low = self.bassWindow[0];
	low + ((pc - low) % 12)
};

// Tempo in beats per minute: 66 at rest, 96 at full intensity.
score.tempoFor = { |self, intensity|
	(66 + (30 * intensity.clip(0, 1))).round(1)
};

// Weights of the lead's next step in scale steps (-4 .. 4, index 0 .. 8),
// given the previous step: the rows of the melody chain.
// Q: Why a formula and not a 9 x 9 table?
// A: The rows differ in two rules only, and a formula states them:
//    steps are common, leaps rare; after a leap of a fourth or more
//    (3 scale steps), moves back by a second or a third (1 or 2 scale
//    steps) are four times as likely, and moves the same way by a third
//    or more (2 scale steps or more) a quarter as likely (gap fill);
//    after a step, a step the same way is 1.5 times as likely (a line
//    keeps going).
score.stepRow = { |self, lastStep|
	var w;
	w = [1, 2, 6, 12, 3, 12, 6, 2, 1].collect(_.asFloat);
	(-4..4).do { |d, i|
		if(lastStep.abs >= 3) {
			if((d.sign == lastStep.sign.neg) and: { d.abs <= 2 }) { w[i] = w[i] * 4 };
			if((d.sign == lastStep.sign) and: { d.abs >= 2 }) { w[i] = w[i] * 0.25 };
		};
		if((lastStep.abs == 1) and: { d == lastStep }) { w[i] = w[i] * 1.5 };
	};
	w.normalizeSum
};

// Parallel perfect fifth or octave (rule R4) between the moves a -> b in
// the lead and bassA -> bassB in the bass.
score.isParallel = { |self, a, bassA, b, bassB|
	var ia, ib;
	if(a.isNil or: { bassA.isNil } or: { a == b } or: { bassA == bassB }) { false } {
		ia = (a - bassA) % 12;
		ib = (b - bassB) % 12;
		(ia == ib) and: { [0, 7].includes(ia) }
	}
};

// The first rule a lead note breaks, or nil. ctx holds: \window, \prev,
// \prevBass, \bass, \downbeat, \chordOnly, \chord, \mode. Rules named in
// `skip` (\leap, \parallel) are not tested.
score.ruleBroken = { |self, note, ctx, skip = #[]|
	case
	{ (note < ctx[\window][0]) or: { note > ctx[\window][1] } } { \range }
	{ skip.includes(\leap).not and: { ctx[\prev].notNil } and: { (note - ctx[\prev]).abs > self.maxLeap } } { \leap }
	{ (ctx[\downbeat] or: { ctx[\chordOnly] }) and: { self.isChordTone(note, ctx[\chord], ctx[\mode]).not } } { \chordTone }
	{ skip.includes(\parallel).not and: { self.isParallel(ctx[\prev], ctx[\prevBass], note, ctx[\bass]) } } { \parallel }
	{ true } { nil }
};

// The next lead note: the melody chain proposes, the rules dispose.
// Returns [note, step taken, how].
// Q: Why propose and test instead of building the rules into the matrix?
// A: The rules depend on the chord, the bass and the window of this bar,
//    which the chain does not know. Drawing from the chain and redrawing
//    on a broken rule samples the chain's row restricted to the allowed
//    notes (rejection sampling).
// Q: What if no note satisfies every rule?
// A: It happens: after a change of register the previous note can lie
//    near the edge of the new window, and the one or two chord tones
//    within a fifth of it may form parallel octaves with the bass (README
//    O9). The rules then give way in a fixed order. R1 (range) and R3
//    (chord tone) always hold; R4 (parallels) is dropped first, then R2
//    (leap). `how` records which:
//      \chain     drawn from the chain within 12 tries, all rules hold
//      \fallback  the nearest scale note that keeps all rules
//      \relaxed   the nearest scale note that keeps R1, R2, R3
//      \forced    the nearest scale note that keeps R1, R3
score.leadNote = { |self, ctx|
	var n0, row, step, note, tries, found, allowed, how, levels;
	ctx[\prev] = ctx[\prev] ? self.scaleMidi(4, ctx[\mode]);
	n0 = self.scaleIndexOf(ctx[\prev], ctx[\mode]);
	row = self.stepRow(ctx[\lastStep] ? 0);
	tries = 0;
	found = false;
	while { found.not and: { tries < 12 } } {
		step = self.pickIndex(row, 1.0.rand) - 4;
		note = self.scaleMidi(n0 + step, ctx[\mode]);
		found = self.ruleBroken(note, ctx).isNil;
		tries = tries + 1;
	};
	how = \chain;
	levels = [[\fallback, #[]], [\relaxed, #[\parallel]], [\forced, #[\parallel, \leap]]];
	levels.do { |level|
		if(found.not) {
			allowed = (ctx[\window][0]..ctx[\window][1]).select { |m|
				(self.scaleMidi(self.scaleIndexOf(m, ctx[\mode]), ctx[\mode]) == m) and: { self.ruleBroken(m, ctx, level[1]).isNil }
			};
			if(allowed.notEmpty) {
				note = allowed.minItem { |m| (m - ctx[\prev]).abs };
				how = level[0];
				found = true;
				step = (self.scaleIndexOf(note, ctx[\mode]) - n0).clip(-4, 4);
			};
		};
	};
	[note, step, how]
};

// How many notes a beat gets: 0 (a rest), 1, 2 or 4, with weights from
// the density. The downbeat is never a rest, so every bar has its R3 note.
score.subdivisionFor = { |self, density, downbeat, u|
	var d, w;
	d = density.clip(0, 1);
	w = [if(downbeat) { 0 } { 0.5 * (1 - d) }, 0.5, d, 0.6 * d.squared];
	[0, 1, 2, 4][self.pickIndex(w, u ? 1.0.rand)]
};

// Starts the harmony and the lead from the beginning (bar -1, tonic).
score.newState = { |self|
	// The bass starts on the tonic, so that a pattern that reads the state
	// before the first bar line still finds a note.
	self.state = (bar: -1, chord: 0, mode: 2, register: 0, voicing: nil, bass: self.bassFor(0, 2), previousBass: nil, previousRegister: 0, tempo: 80);
	self.leadState = (prev: nil, lastStep: 0, prevBass: nil);
	self.counts = (chain: 0, fallback: 0, relaxed: 0, forced: 0);
	self.chordCounts = 0 ! 6;
	self.beatsSent = 0;
};

// The bar line: the controls of this moment become the bar's mode and
// register, the chain steps to the bar's chord, the pad and bass follow.
// The harmony pattern calls it once per bar (block 3); it returns the bar.
score.advanceBar = { |self, ev|
	var st;
	st = self.state;
	st[\bar] = st[\bar] + 1;
	st[\previousRegister] = st[\register];
	st[\mode] = (ev[\modeIndex] ? st[\mode]).asInteger.clip(0, 2);
	st[\register] = (ev[\reg] ? st[\register]).asInteger.clip(-1, 1);
	if(st[\bar] > 0) { st[\chord] = self.chordStep(st[\chord], ev[\tension] ? 0) };
	self.chordCounts[st[\chord]] = self.chordCounts[st[\chord]] + 1;
	st[\voicing] = self.voicingFor(st[\chord], st[\mode], st[\register], st[\voicing]);
	st[\previousBass] = st[\bass];
	st[\bass] = self.bassFor(st[\chord], st[\mode]);
	st[\tempo] = self.tempoFor(ev[\intensity] ? 0.3);
	// Tempo changes at the bar line (block 4 sets the clock).
	self.clock !? { |clock| clock.tempo = st[\tempo] / 60 };
	st[\bar]
};

score.newState;
~score = score;
"score: % chords, % modes; stationary at tension 0: %".format(
	score.chordNames.size, score.modes.size, score.stationaryOf(score.calm).round(0.001)
).postln;
)


// 2. SynthDefs (no server; boot before block 4 so they reach it).
(
// A pad voice: two detuned saws through a resonant low-pass filter, slow
// attack and release. The harmony event plays one per voicing note.
SynthDef(\scorePad, { |out = 0, freq = 220, amp = 0.05, cutoff = 1200, pan = 0, gate = 1|
	var env, sig;
	env = EnvGen.kr(Env.asr(0.8, 1, 1.5), gate, doneAction: Done.freeSelf);
	sig = Saw.ar(freq * [0.997, 1.003]).sum * 0.5;
	sig = RLPF.ar(sig, cutoff.clip(200, 8000), 0.6);
	Out.ar(out, Pan2.ar(sig * env * amp, pan));
}).add;

// The lead: a sine with a little of its octave, a quick attack and a
// vibrato that sets in after a quarter second.
SynthDef(\scoreLead, { |out = 0, freq = 440, amp = 0.1, pan = 0, gate = 1|
	var env, vibrato, sig;
	env = EnvGen.kr(Env.adsr(0.01, 0.2, 0.7, 0.4), gate, doneAction: Done.freeSelf);
	vibrato = SinOsc.kr(5, 0, 0.004 * EnvGen.kr(Env([0, 0, 1], [0.25, 0.5])), 1);
	sig = SinOsc.ar(freq * vibrato) + (SinOsc.ar(freq * 2 * vibrato) * 0.2);
	Out.ar(out, Pan2.ar(sig * env * amp, pan));
}).add;

// The bass: a sine and a filtered saw an octave apart.
SynthDef(\scoreBass, { |out = 0, freq = 55, amp = 0.15, gate = 1|
	var env, sig;
	env = EnvGen.kr(Env.asr(0.05, 1, 0.6), gate, doneAction: Done.freeSelf);
	sig = SinOsc.ar(freq) + (LPF.ar(Saw.ar(freq * 2), freq * 4) * 0.3);
	Out.ar(out, (sig * env * amp) ! 2);
}).add;

"score SynthDefs added: \\scorePad, \\scoreLead, \\scoreBass".postln;
)


// 3. Patterns and the beat clock (no server; nothing plays here).
(
var score;
score = ~score;

// The controls, as the game last sent them. Block 4 replaces them on every
// /music/controls; the patterns embed them, so a new value reaches the
// next event.
Pdefn(\scoreIntensity, 0.3);
Pdefn(\scoreDensity, 0.4);
Pdefn(\scoreTension, 0);
Pdefn(\scoreRegister, 0);
Pdefn(\scoreMode, 2);

// One event per bar: advanceBar() steps the chain, the event plays the
// pad's three voices.
Pdef(\scoreHarmony, Pbind(
	\instrument, \scorePad,
	\intensity, Pdefn(\scoreIntensity),
	\tension, Pdefn(\scoreTension),
	\reg, Pdefn(\scoreRegister),
	\modeIndex, Pdefn(\scoreMode),
	\bar, Pfunc { |ev| score.advanceBar(ev) },
	\chordIndex, Pfunc { score.state[\chord] },
	\midinote, Pfunc { score.state[\voicing] },
	\dur, Pfunc { score.beatsPerBar },
	\legato, 1.05,
	\amp, Pfunc { |ev| 0.03 + (0.03 * ev[\intensity]) },
	\cutoff, Pfunc { |ev| 500 + (2000 * ev[\intensity]) + (1500 * ev[\tension]) }
));

// The bass: the bar's root on beats 1 and 3.
Pdef(\scoreBass, Pbind(
	\instrument, \scoreBass,
	\intensity, Pdefn(\scoreIntensity),
	\midinote, Pfunc { score.state[\bass] },
	\dur, 2,
	\legato, 0.9,
	\amp, Pfunc { |ev| 0.08 + (0.06 * ev[\intensity]) }
));

// A lead Pbind. rhythm: \density (beats split by subdivisionFor), or a
// fixed number of notes per beat (2 = eighths, 0.5 = half notes).
// chordOnly: every note a chord tone (R3 on every note). window: nil for
// the register's window, or an index into leadWindows. gain scales amp.
// Q: How does the Prout know where the bar starts?
// A: It counts beats from its first event, which block 4 starts on a bar
//    line (quant 4) and Pdef swaps on a bar line; the downbeat is the
//    first note of each count of beatsPerBar beats.
score.melodyLead = { |self, rhythm = \density, chordOnly = false, window, gain = 1|
	Pbind(
		\instrument, \scoreLead,
		\intensity, Pdefn(\scoreIntensity),
		\density, Pdefn(\scoreDensity),
		[\dur, \silent, \downbeat], Prout({ |ev|
			var position, perBeat;
			position = 0;
			loop {
				perBeat = if(rhythm == \density) {
					self.subdivisionFor(ev[\density], position == 0)
				} { rhythm };
				case
				{ perBeat == 0 } { ev = [1, true, false].yield }
				{ perBeat < 1 } {
					// Fewer than one note per beat: one note across 1/perBeat beats.
					ev = [1 / perBeat, false, position == 0].yield;
					position = position + (1 / perBeat - 1).round.asInteger;
				}
				{ true } {
					perBeat.do { |k| ev = [1 / perBeat, false, (position == 0) and: { k == 0 }].yield };
				};
				position = (position + 1) % self.beatsPerBar;
			}
		}),
		[\midinote, \chordIndex, \modeIndex, \reg, \bassNote, \how], Pfunc({ |ev|
			var st, ls, ctx, result;
			st = self.state;
			ls = self.leadState;
			if(ev[\silent]) { [Rest(), st[\chord], st[\mode], st[\register], st[\bass], \rest] } {
				ctx = (
					window: self.leadWindows[window ? (st[\register] + 1)],
					prev: ls[\prev], lastStep: ls[\lastStep], prevBass: ls[\prevBass],
					bass: st[\bass], downbeat: ev[\downbeat], chordOnly: chordOnly,
					chord: st[\chord], mode: st[\mode]
				);
				result = self.leadNote(ctx);
				ls[\prev] = result[0];
				ls[\lastStep] = result[1];
				ls[\prevBass] = st[\bass];
				self.counts[result[2]] = self.counts[result[2]] + 1;
				[result[0], st[\chord], st[\mode], st[\register], st[\bass], result[2]]
			}
		}),
		\legato, 0.85,
		\amp, Pfunc { |ev| (0.05 + (0.1 * ev[\intensity])) * gain * if(ev[\downbeat]) { 1.15 } { 1 } }
	)
};

// The lead for each traversal state (/music/traversal).
score.leadFor = { |self, name|
	switch(name.asSymbol,
		\climb, { self.melodyLead(2, true) },               // eighths of chord tones
		\scramble, { self.melodyLead(2, true, nil, 0.8) },
		\crawl, { self.melodyLead(0.5, true, 0, 0.7) },     // half notes, low window
		\air, { Pbind(\midinote, Rest(), \dur, 1) },
		\crouch, { self.melodyLead(\density, false, nil, 0.6) },
		{ self.melodyLead }                                  // walk
	)
};

score.setLead = { |self, name|
	self.traversal = name.asSymbol;
	Pdef(\scoreLead, self.leadFor(name));
};

Pdef(\scoreLead, score.leadFor(\walk));
score.traversal = \walk;
// Swaps of the lead and new definitions wait for the next bar line.
Pdef(\scoreLead).quant = score.beatsPerBar;

// The beat clock: on every beat of `clock`, one bundle to `address` whose
// time tag is the time the beat sounds (README section 3.7).
// Q: Why sendBundle(lead, ...)?
// A: Inside a routine, sendBundle's time is added to the routine's
//    logical time, the exact time of the beat, not the late moment the
//    thread happens to wake. Synths started from patterns are delayed by
//    the same s.latency, so the tag is the moment the beat is heard.
score.startBeats = { |self, clock, address, lead|
	self.stopBeats;
	self.beatRoutine = Routine({
		var beats, bar, beat, messages;
		loop {
			beats = clock.beats.round.asInteger;
			bar = beats.div(self.beatsPerBar);
			beat = beats % self.beatsPerBar;
			messages = [['/music/beat', bar, beat, self.beatsPerBar, clock.tempo * 60, lead]];
			if(beat == 0) {
				messages = messages.add(['/music/bar', bar, self.chordNames[self.state[\chord]], self.modeNames[self.state[\mode]]]);
			};
			address.sendBundle(lead, *messages);
			self.beatsSent = self.beatsSent + 1;
			1.wait;
		}
	}).play(clock, quant: 1);
};

score.stopBeats = { |self|
	self.beatRoutine !? { |r| r.stop };
	self.beatRoutine = nil;
};

"score patterns defined: Pdef(\\scoreHarmony), Pdef(\\scoreBass), Pdef(\\scoreLead)".postln;
)


// 4. Start: responders, clock, patterns, beats. Boot the server first.
(
var score;
score = ~score;
score.newState;
score.clock = TempoClock(score.state[\tempo] / 60).permanent_(true);
score.godot = NetAddr("127.0.0.1", 9000);

OSCdef(\musicControls, { |msg|
	Pdefn(\scoreIntensity, msg[1]);
	Pdefn(\scoreDensity, msg[2]);
	Pdefn(\scoreTension, msg[3]);
	Pdefn(\scoreRegister, msg[4]);
	Pdefn(\scoreMode, msg[5]);
	score.controls = (intensity: msg[1], density: msg[2], tension: msg[3], register: msg[4], mode: msg[5], traversal: msg[6], seen: thisThread.seconds);
}, '/music/controls');

OSCdef(\musicTraversal, { |msg|
	score.setLead(msg[1]);
}, '/music/traversal');

// Q: Why does the harmony start 0.05 beats early?
// A: The bass and the lead read the bar's chord from score.state, which
//    the harmony's advanceBar() writes. Events at the same beat run in no
//    guaranteed order. Quant's third value (timingOffset) evaluates the
//    harmony 0.05 beats before the bar line and delays its sound by the
//    same amount, so the state is written before the others read it
//    (Pattern Guide, "Data Sharing"; tools/score_patterns.sh checks it).
// Q: Why start the three at beat 1 of the new clock and not at once?
// A: At beat 0 the next bar line for the bass and the lead is beat 0
//    itself, while the harmony, 0.05 beats early, cannot start in the past
//    and would wait for beat 4: the lead's first bar would read no chord.
//    From beat 1 all three wait for the bar line at beat 4.
score.clock.schedAbs(1, {
	Pdef(\scoreHarmony).play(score.clock, quant: Quant(score.beatsPerBar, 0, 0.05));
	Pdef(\scoreBass).play(score.clock, quant: score.beatsPerBar);
	Pdef(\scoreLead).play(score.clock, quant: score.beatsPerBar);
	nil
});
score.startBeats(score.clock, score.godot, s.latency);
"score playing at % bpm; beats to %:%; listening for /music/* on %".format(score.state[\tempo], score.godot.ip, score.godot.port, NetAddr.langPort).postln;
)


// 5. Report: the controls, the harmony so far, the rule outcomes.
(
var score, total, stationary;
score = ~score;
total = score.chordCounts.sum.max(1);
stationary = score.stationaryOf(score.matrixAt(score.controls !? { |c| c[\tension] } ? 0));
"controls: %".format(score.controls).postln;
"bar % chord % mode % register % tempo % lead %".format(score.state[\bar], score.chordNames[score.state[\chord]], score.modeNames[score.state[\mode]], score.state[\register], score.state[\tempo], score.traversal).postln;
"chord frequencies % (stationary at the current tension %)".format((score.chordCounts / total).round(0.01), stationary.round(0.01)).postln;
"lead notes: % from the chain, % fallback, % relaxed, % forced; beats sent %".format(score.counts[\chain], score.counts[\fallback], score.counts[\relaxed], score.counts[\forced], score.beatsSent).postln;
)


// 6. Stop.
(
~score.stopBeats;
[\scoreHarmony, \scoreBass, \scoreLead].do { |name| Pdef(name).stop };
OSCdef(\musicControls).free;
OSCdef(\musicTraversal).free;
"score stopped".postln;
)
