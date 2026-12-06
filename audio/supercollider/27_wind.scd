// 27_wind.scd
// Detail on top of Lesson 06's wind bed, driven by the scene's one wind
// field: leaves that rustle where plants stand, edge tones near rock, and a
// low swell that sounds while a gust is above the mean (Lesson 27).
//
// How the files relate:
//   06_spatial_audio.scd   block 2's OSCdef(\wind) starts and sets the
//                          \windBed synth. In the Lesson 27 scene the
//                          /wind strength and azimuth come from the wind
//                          field at the listener (FieldWindReporter), so
//                          the bed already follows the field; nothing in
//                          06 changes.
//   game/src/audio/wind_audio_reporter.gd   sends
//     /env/wind  speed gust foliage edge    f f f f   10 times per second
//       speed    m/s, the mean wind speed |U| at the listener (no gust)
//       gust     the gust factor g there (about -0.6 .. 0.6; 0 = the mean)
//       foliage  0..1, how many plants stand near the listener
//       edge     0..1, how near a rock surface is (1 at the surface)
//     The air at the listener moves at u = speed * (1 + gust) = |w|.
//   game/src/audio/spatial_audio_reporter.gd   /wind strength az (Lesson
//                          06); block 2 here also reads its azimuth (az: the
//                          direction the wind comes from, seen from the
//                          listener)
//   tools/wind_nrt.sh      renders block 1 offline and reports level,
//                          click rate and whistle pitch per case
//
// Block 1 needs no server (it builds a SynthDef). Block 2 needs the
// server: boot it yourself (s.boot), run 06_spatial_audio.scd blocks 1-2
// if the bed is wanted, then block 2 here. Blocks 3 (report) and 4 (stop)
// use no server.
//
// The edge tone: air passing a thin edge or twig of thickness d sheds
// vortices from one side, then the other, at
//   f = St * u / d,   St ≈ 0.2 (the Strouhal number)
// so a 4 mm edge at 6 m/s sings near 300 Hz, an octave higher at 12 m/s.
// This is the Aeolian tone that Strouhal (1878) measured on wires; the
// lesson calls it an edge tone in that sense. (In acoustics "edge tone"
// also names the tone of a jet striking a wedge, as in a flute, which
// follows other laws.) The pitch follows the speed itself, which is why
// /env/wind carries the speed in m/s.


// 1. SynthDef \windDetail and ~windDetailVoice (no server).
(
var speakers, voice;
speakers = ~speakers ? 2;

// Q: What does one call return?
// A: [rustle: an Array of `speakers` channels; the whistle and the swell
//    as mono signals; the rustle's click triggers summed (an audio signal
//    of impulses, counted by the offline test); the first edge's tone
//    alone (for the offline pitch measurement)].
voice = { |speed, gust, foliage, edge, edges = #[0.004, 0.0065]|
	var u, rustleRate, rustleLevel, rustle, triggers, tones, whistle, swell, level;
	// The speed of the air at the listener: the mean speed times 1 + g,
	// never below 0.
	u = (speed * (1 + gust)).max(0);
	// Q: Why does the click rate grow with u squared?
	// A: A leaf knocks when the drag on it, which grows with u², lifts it
	//    past its neighbor. More foliage, more leaves to knock.
	rustleRate = foliage * 60 * (u / 4).squared;
	rustleLevel = foliage * (u / 10).squared.min(1.5);
	// Q: Why one Dust per loudspeaker?
	// A: Leaves surround the listener. Independent clicks in each channel
	//    have no single position (as the bed's decorrelated noise in 06).
	triggers = speakers.collect { Dust.ar(rustleRate / speakers) };
	rustle = triggers.collect { |trig|
		var burst;
		// A click is a few milliseconds of bright noise.
		burst = Decay2.ar(trig, 0.0005, TExpRand.ar(0.004, 0.02, trig));
		BPF.ar(WhiteNoise.ar, TExpRand.ar(2000, 6000, trig), 0.8) * burst * TRand.ar(0.3, 1, trig)
	} * rustleLevel * 0.5;
	// Edge tones: for each edge a sine at St u / d whose level wanders,
	// with a little noise around it for the breath of the air.
	// Q: Why a sine and not a narrow band of noise?
	// A: Both sound like a whistle. The sine also lets the offline test
	//    read the pitch from its zero crossings; noise through a two-pole
	//    band-pass keeps a skirt of high frequencies that adds crossings
	//    (measured: 218 Hz read for a 150 Hz band).
	tones = edges.collect { |d|
		var f;
		f = Lag.kr((0.2 * u / d).clip(40, 8000), 0.2);
		(SinOsc.ar(f) * LFNoise2.kr(4).range(0.3, 1)) + (BPF.ar(WhiteNoise.ar, f, 0.05) * 0.5)
	};
	// Q: Why u cubed for the whistle's level?
	// A: An edge tone appears only once the flow is fast enough to shed
	//    vortices in a regular pattern, and then it grows fast; a cube
	//    keeps it quiet in a light breeze and present in a strong one
	//    (chosen by ear).
	level = edge * (u / 10).cubed.min(2) * 0.15;
	whistle = Mix(tones) * level;
	// Q: Why does the swell read the gust apart from the speed?
	// A: The bed (Lesson 06) already follows |w|, mean and gust together.
	//    The swell adds what the bed cannot tell: a gust above the mean.
	//    It is silent for g <= 0, grows as 4 g up to g = 0.375 and is
	//    scaled by the mean speed, so a steady 6 m/s and a 5 m/s wind in a
	//    gust of +0.2 sound different (README P12(b)).
	swell = LPF.ar(BrownNoise.ar, 80 + (30 * u)) * (speed / 10).squared.min(2) * (4 * gust).clip(0, 1.5) * 0.3;
	[rustle, whistle, swell, Mix(triggers), SinOsc.ar(Lag.kr((0.2 * u / edges[0]).clip(40, 8000), 0.2)) * level]
};
~windDetailVoice = voice;

SynthDef(\windDetail, { |out = 0, amp = 0.5, speed = 0, gust = 0, foliage = 0, edge = 0,
	az = 0, lagTime = 0.3, gate = 1|
	var env, parts, rustle, whistle, swell;
	env = EnvGen.kr(Env.asr(2, 1, 2), gate, doneAction: Done.freeSelf);
	// Q: Why Lag the controls?
	// A: /env/wind arrives 10 times per second, in steps. The gust waves
	//    pass a point in a second or more (README P3), so a 0.3 s glide
	//    removes the steps and keeps the gusts.
	parts = voice.(Lag.kr(speed, lagTime), Lag.kr(gust, lagTime), Lag.kr(foliage, 1), Lag.kr(edge, 1));
	rustle = parts[0];
	// The whistle and the swell come from the wind's direction.
	whistle = PanAz.ar(speakers, parts[1], Lag.kr(az, 0.3) / pi);
	swell = PanAz.ar(speakers, parts[2], Lag.kr(az, 0.3) / pi, width: 3);
	Out.ar(out, (rustle + whistle + swell) * amp * env);
}).add;

"wind detail SynthDef added: % channels".format(speakers).postln;
)


// 2. Responders: one \windDetail synth. Boot the server first.
(
OSCdef(\envWind, { |msg|
	// Q: Why start the synth at the first message and not at once?
	// A: As Lesson 06's emitters: started with the true values, the Lags
	//    glide from there instead of from 0.
	if(~windDetail.isNil) {
		~windDetail = Synth(\windDetail, [speed: msg[1], gust: msg[2], foliage: msg[3], edge: msg[4]]);
	} {
		~windDetail.set(\speed, msg[1], \gust, msg[2], \foliage, msg[3], \edge, msg[4]);
	};
	~windState = (speed: msg[1], gust: msg[2], foliage: msg[3], edge: msg[4], seen: thisThread.seconds);
}, '/env/wind');

// A second responder on /wind, beside Lesson 06's OSCdef(\wind): OSCdefs
// with different keys all receive the message.
OSCdef(\windDetailAz, { |msg|
	~windDetail !? { ~windDetail.set(\az, msg[2]) };
}, '/wind');

"listening for /env/wind (and /wind's azimuth) on port %".format(NetAddr.langPort).postln;
)


// 3. Report: the last /env/wind values.
(
if(~windState.isNil) { "no /env/wind yet".postln } {
	"mean % m/s  gust %  foliage %  edge %  (% s ago)  synth %".format(
		~windState.speed.round(0.01), ~windState.gust.round(0.01),
		~windState.foliage.round(0.01), ~windState.edge.round(0.01),
		(thisThread.seconds - ~windState.seen).round(0.01), ~windDetail.notNil
	).postln;
};
)


// 4. Stop: release the synth and remove the responders.
(
OSCdef(\envWind).free;
OSCdef(\windDetailAz).free;
~windDetail !? { ~windDetail.release };
~windDetail = nil;
~windState = nil;
)
