// 29_mix.scd
// One mix for every sound of the game (Lesson 29): buses and groups in a
// fixed order of execution, a channel strip per family of sounds with a
// send to a reverb bus, convolution reverbs for four zones of the world
// crossfaded by the player's position, ducking of the music and the
// ambience under the voice, a limiter on the master, and a sampled voice
// line played from a Buffer.
//
// How the files relate:
//   05, 06, 25, 27, 28 (.scd)   define the sources. Their SynthDefs all have
//                       an `out` argument. Block 4 here replaces the
//                       responders that start synths, \footStep (05),
//                       \emitterPos and \wind (06) and \envWind (27), with
//                       copies that start each synth on a family bus in the
//                       source group, and points the score's Pdefs (28) at
//                       the music bus (README section 3.6). 25's \envWater
//                       needs no copy: it sets the \stream synth that
//                       \emitterPos starts. 13's \balanceTone, a test
//                       tone, stays outside the mix
//   game/src/audio/zone_reporter.gd   sends, 10 times per second, one bundle
//                       with one message per zone:
//     /env/zone  id weight name     i f s
//       id      0 open_field, 1 crawl_gap, 2 hollow, 3 climbing_face
//       weight  0..1, the zone's share; the weights of a bundle sum to 1
//   game/src/mix/voice_line.gd   sends on F11, when SuperCollider plays it:
//     /mix/voice  sample          i      index into ~mix.sampleFiles
//   block 4 sends to Godot (port 9000) once per second:
//     /mix/ready  zones samples  i i    impulse responses and samples loaded
//   game/assets/audio/ir/        the impulse responses: ir_<zone>.wav,
//                       48 kHz, 32-bit float, 2 channels, unit mean energy
//                       per channel (the mean of sum h^2 over the two
//                       channels is 1); ir_manifest.json lists them. Written by
//                       tools/mix_assets.sh from this file's blocks 1-2
//   game/assets/audio/samples/   vo_murmur_01.wav, the sampled voice line
//                       (tools/mix_assets.sh), 48 kHz, 16 bit, mono
//   tools/mix_nrt.sh     renders blocks 1-2 offline: stems, zones, ducking,
//                       the voice, the full mix; Godot measures the files
//
// Blocks 1-2 need no server. Block 3 loads the buffers and block 4 builds
// the mix: boot the server yourself (s.boot), run the source files' blocks
// as before (05 1-2, 06 1-2, 25 1-2, 27 1-2, 28 1-4), then blocks 1-4
// here. Block 5 reports, block 6 stops the mix.
//
// Order of execution on the server (README section 3.5):
//   default group
//   ├── source   every routed source synth writes a family bus
//   ├── strip    one \mixStrip per family: fader, reverb send, duck key
//   ├── fx       \mixDuck (music, ambience, wind under the key), \mixZoneReverb
//   └── master   \mixMaster: limiter, hardware outputs


// 1. The mix as data and functions (no server).
(
var mix, root;
mix = ();

// Q: Where are the asset folders?
// A: Two levels above this file. In the IDE, nowExecutingPath is this
//    file; the tools set ~mixRoot before running the block.
root = ~mixRoot ?? { thisProcess.nowExecutingPath !? { |p| PathName(p).pathOnly +/+ "../.." } };
if(root.isNil) { "29_mix.scd: set ~mixRoot to the repository folder".warn };
mix.root = root;
mix.irDir = root !? { root +/+ "game/assets/audio/ir" };
mix.sampleDir = root !? { root +/+ "game/assets/audio/samples" };
mix.channels = ~speakers ? 2;
mix.speedOfSound = 343;
mix.fftSize = 2048;
mix.maxTaps = 16;

// The families: what each bus carries, its fader (dB), its reverb send
// (dB, nil = none), whether the voice ducks it, and the loudness target
// in LUFS that tools/mix_nrt.sh measured the fader against (README 3.8).
mix.families = [
	(name: \steps, gainDb: 3.8, sendDb: -14, ducked: false, targetLufs: -26),
	(name: \ambience, gainDb: 5.1, sendDb: -10, ducked: true, targetLufs: -34),
	(name: \wind, gainDb: 8.1, sendDb: nil, ducked: true, targetLufs: -36),
	(name: \music, gainDb: -9.8, sendDb: nil, ducked: true, targetLufs: -30),
	(name: \voice, gainDb: -11.1, sendDb: -12, ducked: false, targetLufs: -23)
];
mix.familyIndex = { |self, name| self.families.detectIndex { |f| f[\name] == name } };
// Which family each SynthDef of Lessons 05, 06, 25, 27 and 28 belongs to
// (Lesson 13's \balanceTone is a test tone and stays outside the mix).
mix.familyOf = (
	stepGrass: \steps, stepDirt: \steps, stepRock: \steps,
	crickets: \ambience, bird: \ambience, noiseProbe: \ambience, stream: \ambience,
	windBed: \wind, windDetail: \wind,
	scorePad: \music, scoreLead: \music, scoreBass: \music,
	mixSample: \voice
);

// Ducking: the voice's level (the key) above threshDb lowers the ducked
// families by (1 - slopeAbove) dB per dB (README P7). attack and release
// are Compander's clampTime and relaxTime.
mix.duck = (threshDb: -26, slopeAbove: 0.4, attack: 0.01, release: 0.35);
mix.ceilingDb = -1;

// The zones. Ids and names match the ReverbZone nodes of the Lesson 29
// scene. rt60 in seconds; predelay and rise shape the tail's onset;
// earlyDb is the energy of the early reflections against the tail's;
// lowCut / highCut color both; wetDb is the zone's return level.
// The early reflections come from a box (image sources, README P5):
//   room     box size x, y, z in meters
//   ear      the listener (and source) inside it, from the box's corner
//   reflect  amplitude reflection factor of the six faces
//            [-x, +x, floor, ceiling, -z, +z]; 0 = open (sky, a passage end)
mix.zones = [
	(id: 0, name: \open_field, rt60: 0.8, predelay: 0.012, rise: 0.02, earlyDb: -3, lowCut: 100, highCut: 5000, wetDb: -16,
		room: [40, 20, 40], ear: [20, 1.6, 20], reflect: [0, 0, 0.7, 0, 0, 0]),
	(id: 1, name: \crawl_gap, rt60: 0.7, predelay: 0.006, rise: 0.01, earlyDb: 0, lowCut: 200, highCut: 4500, wetDb: -8,
		room: [1.1, 0.9, 2.4], ear: [0.55, 0.4, 1.2], reflect: [0.9, 0.9, 0.8, 0.9, 0, 0]),
	(id: 2, name: \hollow, rt60: 1.8, predelay: 0.03, rise: 0.05, earlyDb: -8, lowCut: 80, highCut: 6000, wetDb: -12,
		room: [12, 8, 9], ear: [6, 1.6, 4.5], reflect: [0.3, 0.3, 0.6, 0, 0.3, 0.3]),
	(id: 3, name: \climbing_face, rt60: 1.2, predelay: 0.02, rise: 0.03, earlyDb: -2, lowCut: 100, highCut: 8000, wetDb: -10,
		room: [8, 20, 6], ear: [4, 1.6, 4], reflect: [0, 0, 0.6, 0, 0, 0.85])
];
mix.irName = { |self, zone| "ir_" ++ zone[\name] ++ ".wav" };
mix.irPath = { |self, zone| self.irDir +/+ self.irName(zone) };
mix.sampleFiles = ["vo_murmur_01.wav"];
mix.samplePath = { |self, name| self.sampleDir +/+ name };

// Q: What does XLine(1, 1e-6, 2 rt60) have to do with RT60?
// A: RT60 is the time in which the energy falls by 60 dB, the amplitude
//    by a factor 1000. An exponential that falls by 120 dB in 2 rt60
//    falls by 60 dB in rt60: a(t) = 10^(-3 t / rt60) = e^(-t / tau) with
//    tau = rt60 / (3 ln 10) = rt60 / 6.908 (README P2).
mix.decayTau = { |self, rt60| rt60 / (3 * 10.log) };

// Image sources in a box (README P5). Mirroring the listener (who is
// also the source) across a face gives a virtual source behind it; its
// distance is the length of the reflected path. Repeated mirroring gives
// the higher orders. Returns up to `count` taps [delay s, gain, pan],
// strongest first; gain = product of the faces' factors / distance (1/r
// spreading, 1 at 1 m); pan = the image's x direction (+1 right).
mix.imageCoordinate = { |self, m, length, x|
	// Even m: shifted copies (m L + x); odd m: mirrored (m L + L - x).
	if(m.even) { (m * length) + x } { (m * length) + length - x }
};
mix.faceFactor = { |self, m, low, high|
	var toHigh, toLow;
	// Q: How many times does the path of image m hit each face?
	// A: Image 1 is behind the high face (one hit), image -1 behind the
	//    low face; image 2 is the mirror of image -1 across the high face
	//    (one hit each), and so on: the hits alternate.
	if(m >= 0) { toHigh = (m / 2).roundUp; toLow = (m / 2).floor } {
		toLow = (m.abs / 2).roundUp; toHigh = (m.abs / 2).floor
	};
	(low ** toLow) * (high ** toHigh)
};
mix.imageTaps = { |self, zone, maxOrder = 3, count|
	var size, ear, faces, taps;
	size = zone[\room];
	ear = zone[\ear];
	faces = zone[\reflect];
	count = count ? self.maxTaps;
	taps = List.new;
	(maxOrder.neg..maxOrder).do { |mx|
		(maxOrder.neg..maxOrder).do { |my|
			(maxOrder.neg..maxOrder).do { |mz|
				var order, image, distance, gain;
				order = mx.abs + my.abs + mz.abs;
				if((order > 0) and: { order <= maxOrder }) {
					image = [mx, my, mz].collect { |m, axis| self.imageCoordinate(m, size[axis], ear[axis]) };
					gain = [mx, my, mz].collect { |m, axis| self.faceFactor(m, faces[2 * axis], faces[(2 * axis) + 1]) }.product;
					distance = (image - ear).squared.sum.sqrt;
					gain = gain / distance.max(0.1);
					if(gain > 0) { taps.add([distance / self.speedOfSound, gain, (image[0] - ear[0]) / distance]) };
				};
			};
		};
	};
	taps.array.sort { |a, b| a[1] > b[1] }.keep(count)
};

// The order of the private buses; block 4 and the offline tool assign
// consecutive indexes from the first private bus.
//   <family>  the sources of a family (channels wide)
//   duck      the ducked families after their faders, before the duck
//   send      the reverb send
//   master    everything before the limiter
//   key       the voice, mono: the duck's control signal
mix.busPlan = { |self|
	self.families.collect { |f| [f[\name], self.channels] } ++ [[\duck, self.channels], [\send, self.channels], [\master, self.channels], [\key, 1]]
};
mix.assignBuses = { |self, first|
	var index, result;
	index = first;
	result = ();
	self.busPlan.do { |entry|
		result[entry[0]] = index;
		index = index + entry[1];
	};
	result[\next] = index;
	result
};
mix.busCount = { |self| self.busPlan.collect { |e| e[1] }.sum };

// Q: Why the square root of the weight?
// A: The four reverbs' outputs are uncorrelated noise-like tails; their
//    powers add. Gains sqrt(w_i) keep the summed power sum(w_i) = 1 while
//    the player crosses from one zone into another (README P6).
mix.zoneGains = { |self, weights| weights.collect { |w| w.max(0).sqrt } };

"mix: % families, % zones, % private bus channels, root %".format(mix.families.size, mix.zones.size, mix.busCount, root).postln;
~mix = mix;
)


// 2. SynthDefs (no server; boot before block 3 so they reach it).
(
var mix, channels, zoneCount, duck;
mix = ~mix;
channels = mix.channels;
zoneCount = mix.zones.size;

// The impulse response of one zone, rendered offline by
// tools/mix_assets.sh: early reflections on channels 0-1, the tail on
// channels 2-3. The tool mixes them at the zone's earlyDb and normalizes.
SynthDef(\mixImpulseResponse, { |rt60 = 1, predelay = 0.02, rise = 0.02, lowCut = 100, highCut = 6000|
	var tapDelays, tapGains, tapPans, click, early, decay, onset, tail;
	tapDelays = NamedControl.kr(\tapDelays, 0 ! mix.maxTaps);
	tapGains = NamedControl.kr(\tapGains, 0 ! mix.maxTaps);
	tapPans = NamedControl.kr(\tapPans, 0 ! mix.maxTaps);
	// One sample of 1 at time 0; each tap is a delayed, scaled copy.
	click = Impulse.ar(0);
	early = Mix(mix.maxTaps.collect { |i| Pan2.ar(DelayN.ar(click, 0.25, tapDelays[i]), tapPans[i], tapGains[i]) });
	// Q: Why noise for the tail?
	// A: Late in a room, reflections arrive from every direction, so many
	//    per millisecond that the response cannot be told apart from noise
	//    whose envelope is an exponential decay. Two noise generators make
	//    the two channels uncorrelated, which is heard as width.
	decay = XLine.ar(1, 0.000001, rt60 * 2);
	// The onset: 0 for predelay, then curvature 2 over rise. With
	// u = (t - predelay) / rise it is (e^(2u) - 1) / (e^2 - 1): 0.27 at the
	// middle, slow at first, as the reflections grow denser.
	onset = EnvGen.ar(Env([0, 0, 1], [predelay, rise], [0, 2]));
	tail = [WhiteNoise.ar, WhiteNoise.ar] * decay * onset;
	// A fixed filter colors the zone and does not change the decay rate.
	early = HPF.ar(LPF.ar(early, highCut), lowCut);
	tail = HPF.ar(LPF.ar(tail, highCut), lowCut);
	Out.ar(0, early ++ tail);
}).add;

// A channel strip: fader, post-fader reverb send, post-fader key.
SynthDef(\mixStrip, { |in = 0, out = 0, sendBus = 0, keyBus = 0, gainDb = 0, sendDb = -120, keyGain = 0, lagTime = 0.05|
	var sig;
	sig = In.ar(in, channels) * Lag.kr(gainDb.dbamp, lagTime);
	Out.ar(out, sig);
	Out.ar(sendBus, sig * Lag.kr(sendDb.dbamp, lagTime));
	Out.ar(keyBus, Mix(sig) * (keyGain / channels));
}).add;

// Q: How does Compander duck?
// A: It follows the level of `control` (a peak follower that rises with
//    clampTime and falls with relaxTime) and multiplies `in` by
//    (level / thresh) ^ (slopeAbove - 1) while the level is above thresh,
//    by 1 below it (slopeBelow 1). With the voice as control and the music
//    as in, the music falls while the voice is loud. One function for the
//    duck and its probe, so that the two are the same by construction.
duck = { |sig, key, threshDb, slopeAbove, attack, release|
	Compander.ar(sig, key, threshDb.dbamp, 1, slopeAbove, attack, release)
};
SynthDef(\mixDuck, { |in = 0, key = 0, out = 0, threshDb = -26, slopeAbove = 0.4, attack = 0.01, release = 0.35|
	Out.ar(out, duck.(In.ar(in, channels), In.ar(key, 1), threshDb, slopeAbove, attack, release));
}).add;
// The duck's gain alone: a constant 1 through the same Compander. Used by
// tools/mix_nrt.sh to measure attack and release.
SynthDef(\mixDuckProbe, { |key = 0, out = 0, threshDb = -26, slopeAbove = 0.4, attack = 0.01, release = 0.35|
	Out.ar(out, duck.(DC.ar(1), In.ar(key, 1), threshDb, slopeAbove, attack, release));
}).add;

// The zone reverbs: one partitioned convolution per zone and channel,
// mixed with gains sqrt(weight) * wet. spectra: the prepared buffers,
// [zone 0 left, zone 0 right, zone 1 left, ...].
SynthDef(\mixZoneReverb, { |in = 0, out = 0, lagTime = 0.3|
	var weights, wets, spectra, dry, wet;
	weights = NamedControl.kr(\weights, [1] ++ (0 ! (zoneCount - 1)));
	wets = NamedControl.kr(\wetDb, mix.zones.collect { |z| z[\wetDb] });
	spectra = NamedControl.ir(\spectra, 0 ! (zoneCount * 2));
	dry = In.ar(in, channels);
	wet = zoneCount.collect { |z|
		var gain;
		gain = Lag.kr(weights[z], lagTime).max(0).sqrt * wets[z].dbamp;
		// PartConv takes a mono impulse response: one per channel. With
		// more than two loudspeakers, channel c uses the IR's channel c mod 2.
		channels.collect { |c| PartConv.ar(dry[c], mix.fftSize, spectra[(2 * z) + (c % 2)]) } * gain
	}.sum;
	Out.ar(out, wet);
}).add;

// The master: a limiter with lookahead holds the peaks below the ceiling.
SynthDef(\mixMaster, { |in = 0, out = 0, ceilingDb = -1, lookahead = 0.01|
	Out.ar(out, Limiter.ar(In.ar(in, channels), ceilingDb.dbamp, lookahead));
}).add;

// A sample from a Buffer: mono, the same level on every channel.
SynthDef(\mixSample, { |out = 0, buf = 0, amp = 1, rate = 1|
	var sig;
	sig = PlayBuf.ar(1, buf, BufRateScale.kr(buf) * rate, doneAction: Done.freeSelf);
	Out.ar(out, (sig * amp) ! channels);
}).add;

// A copy of a bus to other channels: stems for recording or measuring.
SynthDef(\mixTap, { |in = 0, out = 0|
	Out.ar(out, In.ar(in, channels));
}).add;

"mix SynthDefs added: % channels, % zones, fft %".format(channels, zoneCount, mix.fftSize).postln;
)


// 3. Buffers: impulse responses (spectra for PartConv) and samples. Boot first.
(
var mix;
mix = ~mix;
fork {
	mix.irSpectra = mix.zones.collect { |zone|
		var path, frames;
		path = mix.irPath(zone);
		frames = SoundFile.use(path, { |f| f.numFrames });
		2.collect { |channel|
			var time, spectrum, size;
			// Q: Why prepare the IR at all?
			// A: PartConv multiplies spectra. The IR is cut into partitions of
			//    fftSize / 2 samples, each zero-padded to fftSize and
			//    transformed once here; the time-domain buffer is then freed.
			time = Buffer.readChannel(s, path, channels: [channel]);
			size = mix.fftSize * (frames / (mix.fftSize / 2)).roundUp.asInteger;
			spectrum = Buffer.alloc(s, size, 1);
			s.sync;
			spectrum.preparePartConv(time, mix.fftSize);
			s.sync;
			time.free;
			spectrum
		}
	};
	mix.samples = mix.sampleFiles.collect { |name| Buffer.read(s, mix.samplePath(name)) };
	s.sync;
	"mix buffers: % zones (% spectra), % samples".format(mix.irSpectra.size, mix.irSpectra.flatten.size, mix.samples.size).postln;
};
)


// 4. Build the mix and route the sources into it. Run block 3 first.
(
var mix, buses, first, groups, synths, route, families;
mix = ~mix;
families = mix.families;

// Buses: one contiguous block of private channels.
first = Bus.audio(s, mix.busCount);
mix.busBlock = first;
buses = mix.assignBuses(first.index);
mix.busIndex = buses;

// Q: Why four groups in a row?
// A: A synth that reads a bus must run after every synth that writes it
//    in the same control block, or it reads the previous block (or
//    nothing). The server runs nodes from head to tail, depth first.
//    Groups in the order source -> strip -> fx -> master make the order
//    hold for any synth added to its group later.
groups = ();
groups[\source] = Group.tail(s.defaultGroup);
groups[\strip] = Group.after(groups[\source]);
groups[\fx] = Group.after(groups[\strip]);
groups[\master] = Group.after(groups[\fx]);
mix.nodeGroups = groups;

synths = ();
families.do { |f|
	synths[f[\name]] = Synth(\mixStrip, [
		in: buses[f[\name]],
		out: if(f[\ducked]) { buses[\duck] } { buses[\master] },
		sendBus: buses[\send],
		keyBus: buses[\key],
		gainDb: f[\gainDb],
		sendDb: f[\sendDb] ? -120,
		keyGain: if(f[\name] == \voice) { 1 } { 0 }
	], groups[\strip]);
};
synths[\duck] = Synth(\mixDuck, [in: buses[\duck], key: buses[\key], out: buses[\master],
	threshDb: mix.duck[\threshDb], slopeAbove: mix.duck[\slopeAbove],
	attack: mix.duck[\attack], release: mix.duck[\release]], groups[\fx]);
synths[\reverb] = Synth(\mixZoneReverb, [in: buses[\send], out: buses[\master],
	spectra: mix.irSpectra.flatten.collect(_.bufnum)], groups[\fx]);
synths[\master] = Synth(\mixMaster, [in: buses[\master], out: 0, ceilingDb: mix.ceilingDb], groups[\master]);
mix.synths = synths;
mix.weights = [1] ++ (0 ! (mix.zones.size - 1));

// route.(defName): the arguments that put a synth of that SynthDef on its
// family's bus. Unknown SynthDefs go to the ambience. Outside this block
// call it as ~mix[\route].(defName): ~mix.route.(defName) would pass the
// Event itself as defName (32_dialogue.scd, block 2).
route = { |defName|
	[out: buses[mix.familyOf[defName.asSymbol] ? \ambience]]
};
mix.route = route;

OSCdef(\envZone, { |msg|
	var id;
	id = msg[1];
	if(id < mix.weights.size) {
		mix.weights[id] = msg[2];
		mix.synths[\reverb].setn(\weights, mix.weights);
	};
}, '/env/zone');

OSCdef(\mixVoice, { |msg|
	var buf;
	buf = mix.samples[msg[1]];
	buf !? { Synth(\mixSample, [buf: buf] ++ route.(\mixSample), groups[\source]) };
}, '/mix/voice');

// Q: Why copies of the earlier responders?
// A: Their synths start without `out` and land on the hardware outputs.
//    An OSCdef with the same key replaces the earlier one, so each copy
//    below is the earlier responder plus the family bus and the source
//    group. Block 6 frees them; run the earlier blocks 2 again to go back.
OSCdef(\footStep, { |msg, time|
	var foot, impact, slope, weights, delta;
	foot = msg[1];
	impact = msg[2];
	slope = msg[3];
	weights = msg[4..6];
	delta = time - thisThread.seconds;
	if(delta > 1) { delta = 0 };
	~steps !? { ~steps.received = ~steps.received + 1; ~steps.margins.add(delta); if(delta < 0) { ~steps.late = ~steps.late + 1 } };
	s.makeBundle(delta.max(0), {
		weights.do { |w, i|
			if(w > 0.02) {
				Synth(~stepNames[i], [amp: w * (~steps !? { ~steps.amp } ? 0.4), impact: impact, slope: slope,
					pan: [-0.15, 0.15, 0][foot]] ++ route.(~stepNames[i]), groups[\source]);
			};
		};
	});
}, '/foot/step');
~stepNames = ~stepNames ? [\stepGrass, \stepDirt, \stepRock];

OSCdef(\emitterPos, { |msg|
	var e;
	e = ~emitters !? { ~emitters[msg[1]] };
	if(e.notNil) {
		if(e.node.isNil) {
			e.node = Synth(e.kind, [amp: e.amp, az: msg[2], el: msg[3], dist: msg[4]] ++ route.(e.kind), groups[\source]);
		} {
			e.node.set(\az, msg[2], \el, msg[3], \dist, msg[4]);
		};
		e.seen = thisThread.seconds;
	};
}, '/emitter/pos');

OSCdef(\wind, { |msg|
	if(~wind.isNil) {
		~wind = Synth(\windBed, [strength: msg[1], az: msg[2]] ++ route.(\windBed), groups[\source]);
	} {
		~wind.set(\strength, msg[1], \az, msg[2]);
	};
}, '/wind');

OSCdef(\envWind, { |msg|
	if(~windDetail.isNil) {
		~windDetail = Synth(\windDetail, [speed: msg[1], gust: msg[2], foliage: msg[3], edge: msg[4]] ++ route.(\windDetail), groups[\source]);
	} {
		~windDetail.set(\speed, msg[1], \gust, msg[2], \foliage, msg[3], \edge, msg[4]);
	};
	~windState = (speed: msg[1], gust: msg[2], foliage: msg[3], edge: msg[4], seen: thisThread.seconds);
}, '/env/wind');

// Synths already running on the hardware outputs restart on their buses
// with the next message.
~emitters !? { ~emitters.do { |e| e.node !? { e.node.release }; e.node = nil } };
~wind !? { ~wind.release };
~wind = nil;
~windDetail !? { ~windDetail.release };
~windDetail = nil;

// Q: How does the score reach the music bus without a copy?
// A: Pdef's set() puts keys into the environment its events are built
//    in. The score's Pbinds set neither \out nor \group, so these values
//    reach every event; the next event of each pattern uses them.
[\scoreHarmony, \scoreBass, \scoreLead].do { |name|
	Pdef(name).set(\out, buses[\music], \group, groups[\source]);
};

// The heartbeat to Godot: VoiceLine plays through SuperCollider while it
// hears this (engine "auto").
mix.godot = NetAddr("127.0.0.1", 9000);
mix.heartbeat !? { |r| r.stop };
mix.heartbeat = Routine({
	loop {
		mix.godot.sendMsg('/mix/ready', mix.irSpectra.size, mix.samples.size);
		1.wait;
	}
}).play(SystemClock);

"mix running: buses from %, groups % % % %; listening for /env/zone, /mix/voice".format(
	first.index, groups[\source].nodeID, groups[\strip].nodeID, groups[\fx].nodeID, groups[\master].nodeID).postln;
)


// 5. Report: zone weights, faders, ducking. The node tree prints too.
(
var mix;
mix = ~mix;
"zone weights: %".format(mix.zones.collect { |z| z[\name] -> (mix.weights !? { |w| w[z[\id]].round(0.01) }) }).postln;
"reverb gains (sqrt w): %".format(mix.weights !? { |w| mix.zoneGains(w).round(0.01) }).postln;
mix.families.do { |f|
	"%: fader % dB, send %, % (target % LUFS)".format(f[\name], f[\gainDb], f[\sendDb] ? "none",
		if(f[\ducked]) { "ducked" } { "not ducked" }, f[\targetLufs]).postln;
};
"duck: thresh % dB, slopeAbove %, attack % s, release % s".format(mix.duck[\threshDb], mix.duck[\slopeAbove], mix.duck[\attack], mix.duck[\release]).postln;
s.serverRunning.if { s.queryAllNodes };
)


// 6. Stop: free the mix and the routed responders.
(
var mix;
mix = ~mix;
mix.heartbeat !? { |r| r.stop };
[\envZone, \mixVoice, \footStep, \emitterPos, \wind, \envWind].do { |key| OSCdef(key).free };
[\scoreHarmony, \scoreBass, \scoreLead].do { |name| Pdef(name).set(\out, 0, \group, nil) };
mix.nodeGroups !? { |g| [\source, \strip, \fx, \master].do { |k| g[k].free } };
mix.busBlock !? { |b| b.free };
mix.irSpectra !? { |list| list.flatten.do(_.free) };
mix.samples !? { |list| list.do(_.free) };
mix.nodeGroups = nil;
mix.synths = nil;
"mix stopped; run the blocks 2 of 05, 06 and 27 again for unrouted responders".postln;
)
