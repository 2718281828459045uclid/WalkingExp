// 25_water.scd
// The sound of the stream: a population of air bubbles, each a decaying
// sine whose pitch rises, plus a band of noise for the rush (Lesson 25).
//
// How the files relate:
//   06_spatial_audio.scd   block 1 defines ~spatialize (Lag, 1/d gain, air
//                          low-pass, panning); run it before block 1 here.
//                          Its block 2 starts one synth per emitter; the
//                          scene's emitter 3 has kind \stream, so the synth
//                          below is started and positioned by Lesson 06.
//   game/src/audio/water_audio_reporter.gd   sends
//     /env/water  speed flow foam distance    f f f f   10 times per second
//       speed     m/s at the nearest water point
//       flow      0..1, how much water passes there (log of the upstream
//                 area, Lesson 24's blue channel)
//       foam      0..1, the foam density there
//       distance  m, listener to the water point (the synth gets its
//                 distance from /emitter/pos; this copy is for receivers
//                 without Lesson 06's emitters)
//   tools/water_nrt.sh     renders block 1 offline and reports level and
//                          bubble density against speed, flow and foam
//
// Block 1 needs no server (it builds SynthDefs). Block 2 sets the synths
// that Lesson 06 starts on the server: boot it yourself (s.boot), run
// 06_spatial_audio.scd blocks 1-2, then block 2 here. Blocks 3 (report)
// and 4 (stop) use no server.
//
// The bubble (Minnaert 1933; van den Doel 2005; formulas as restated by
// Moss et al. 2010):
//   An air bubble of radius r in water rings at f0 with f0 r ≈ 3 m/s, so a
//   1 mm bubble sings near 3 kHz and a 6 mm bubble near 500 Hz.
//   Its sound decays as e^(-β t) with β = π f0 δ (δ: the damping
//   constant), and its pitch rises while it rises toward the surface:
//   f(t) = f0 (1 + ξ β t), ξ ≈ 0.1 (van den Doel's listening test).
//   Here δ = 0.04 is chosen by ear: the ring lasts about 1/(π δ) ≈ 8 cycles
//   at every size.


// 1. SynthDefs (no server). Run 06_spatial_audio.scd block 1 first.
(
var spatialize, voice;
spatialize = ~spatialize;
if(spatialize.isNil) {
	"25_water.scd: run block 1 of 06_spatial_audio.scd first; it defines ~spatialize".error;
} {
	// Q: What does one call return?
	// A: [the bubbles and the rush as one mono signal, the bubble triggers
	//    summed]. The triggers are an audio signal of impulses; the offline
	//    test counts them to measure the bubble density.
	voice = { |speed, flow, foam, voices = 12|
		var rate, largest, smallest, layers, bubbles, triggers, rush;
		// Bubbles per second: a few in still water, many in fast, full
		// water, more where the surface breaks into foam.
		rate = (15 + (250 * speed * flow) + (300 * foam)).max(1);
		// Faster water breaks the air into smaller bubbles: the largest
		// radius shrinks with speed, and the pitch rises.
		smallest = 0.0008;
		largest = (0.006 / (1 + speed)).max(smallest * 1.5);
		// Q: Why several voices, each with its own Dust?
		// A: One oscillator can ring only one bubble at a time; a new
		//    trigger would cut the last ring short. With twelve voices,
		//    each takes a twelfth of the triggers, and the rings overlap
		//    as the bubbles of a stream do.
		layers = voices.collect {
			var trig, radius, f0, beta, t, freq, env, level;
			trig = Dust.ar(rate / voices);
			// One radius per bubble, held until the next trigger.
			radius = TExpRand.ar(smallest, largest, trig);
			f0 = 3.0 / radius;
			beta = pi * f0 * 0.04;
			// Seconds since this voice's last trigger.
			t = Sweep.ar(trig, 1);
			freq = f0 * (1 + (0.1 * beta * t));
			// A 0.3 ms rise, then the decay: no click at the onset.
			env = ((beta.neg * t).exp - (t.neg / 0.0003).exp).max(0);
			level = TRand.ar(0.3, 1.0, trig) * (radius / largest).sqrt;
			[SinOsc.ar(freq) * env * level, trig]
		};
		bubbles = Mix(layers.collect { |l| l[0] });
		triggers = Mix(layers.collect { |l| l[1] });
		// The rush: many distant, unresolved bubbles heard as a band of
		// noise whose center rises with the speed.
		rush = BPF.ar(WhiteNoise.ar, 500 + (speed * 1500), 1.2) * (0.02 + (0.2 * flow * speed.min(2) / 2));
		[(bubbles * 0.2) + rush, triggers]
	};
	~waterVoice = voice;

	SynthDef(\stream, { |out = 0, amp = 0.5, az = 0, el = 0, dist = 10,
		refDist = 2, airMeters = 25, lagTime = 0.15, gate = 1,
		speed = 1, flow = 0.5, foam = 0|
		var env, sig;
		env = EnvGen.kr(Env.asr(2, 1, 2), gate, doneAction: Done.freeSelf);
		// /env/water arrives 10 times per second; Lag smooths the steps.
		sig = voice.(Lag.kr(speed, 0.5), Lag.kr(flow, 0.5), Lag.kr(foam, 0.3))[0];
		Out.ar(out, spatialize.(sig * amp * env, az, el, dist, refDist, airMeters, lagTime));
	}).add;

	"water SynthDef \\stream added".postln;
};
)


// 2. Responder: /env/water sets the \stream synth that Lesson 06 runs for
// the water emitter. Boot the server and run 06_spatial_audio.scd
// blocks 1-2 first.
(
~water = ~water ? (speed: 0, flow: 0, foam: 0, distance: 0, count: 0);
OSCdef(\envWater, { |msg|
	~water.speed = msg[1];
	~water.flow = msg[2];
	~water.foam = msg[3];
	~water.distance = msg[4];
	~water.count = ~water.count + 1;
	// Q: How is the stream's synth found?
	// A: Lesson 06's ~emitters holds one entry per emitter id, with the
	//    kind Godot announced (/emitter/kind arrives as a Symbol). Every
	//    running synth of kind \stream gets the new values.
	~emitters !? {
		~emitters.do { |e|
			if(e.kind == \stream and: { e.node.notNil }) {
				e.node.set(\speed, msg[1], \flow, msg[2], \foam, msg[3]);
			};
		};
	};
}, '/env/water');
"listening for /env/water on port %".format(NetAddr.langPort).postln;
)


// 3. Report: the last /env/water values.
(
if(~water.isNil) { "no /env/water yet".postln } {
	"water: speed % m/s  flow %  foam %  distance % m  (% messages)".format(
		~water.speed.round(0.01), ~water.flow.round(0.01),
		~water.foam.round(0.01), ~water.distance.round(0.1), ~water.count
	).postln;
};
)


// 4. Stop: remove the responder. Lesson 06's block 4 releases the synth.
(
OSCdef(\envWater).free;
~water = nil;
)
