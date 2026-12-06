class_name StemOscillator
extends RefCounted
## Lesson 27: a damped harmonic oscillator integrated step by step, the CPU
## reference for the stateless response in the plant shader.
##
## How the files relate:
##   WindMath.response()   the analytic steady state that the shader uses
##   SwayingPlantField     integrates one oscillator per sample plant next
##                         to the analytic value (HUD)
##   tests/test_27_wind_math.gd, tools/godot/wind.gd   compare both with
##                         the closed forms below
##
## The equation (README P5), x a bend angle or a displacement:
##   x'' + 2 ζ ω x' + ω² x = f(t)          (f = F / m)
## ω the natural angular frequency, ζ the damping ratio. For 0 < ζ < 1 the
## free motion is a decaying cosine: x ∝ e^(−ζωt) cos(ω_d t + c) with
## ω_d = ω √(1 − ζ²).
##
## Q: Why does the shader not use this class?
## A: A vertex shader runs once per vertex per frame and keeps nothing:
##    there is no x or x' from the last frame to step from. The shader can
##    only evaluate a formula of the current time and position. This class
##    keeps x and x' between steps, which only the CPU can do for a few
##    plants; the tests check that both agree once the oscillator has
##    forgotten its start (P8).

enum Method {SEMI_IMPLICIT_EULER, RK4}
const METHOD_NAMES: Array[String] = ["semi-implicit Euler", "RK4"]

var omega := TAU
var zeta := 0.1
var position := 0.0
var velocity := 0.0
var method: Method = Method.RK4


func _init(natural_frequency: float = TAU, damping_ratio: float = 0.1) -> void:
	omega = natural_frequency
	zeta = damping_ratio


## x'' for a position, a velocity and a force per unit mass.
func acceleration(x: float, v: float, force: float) -> float:
	return force - 2.0 * zeta * omega * v - omega * omega * x


## Advances by dt. force is a Callable(tau) → float giving f at the time
## tau seconds after the start of this step (RK4 reads it at 0, dt/2, dt;
## Euler at 0).
##
## Q: What does each method cost and what does it get wrong?
## A: Semi-implicit Euler updates v first and then x with the new v: one
##    force evaluation, error O(dt) per unit time, and for an undamped
##    oscillator it neither gains nor loses energy on average; its
##    frequency is off by about (ω dt)² / 24. It is stable for
##    ω dt < 2. RK4 takes four slopes per step and combines them with
##    weights 1, 2, 2, 1: three force evaluations (two share dt/2), error
##    O(dt⁴). README O4 measures both against the closed forms.
func step(force: Callable, dt: float) -> void:
	if method == Method.SEMI_IMPLICIT_EULER:
		velocity += acceleration(position, velocity, force.call(0.0)) * dt
		position += velocity * dt
		return
	var f0: float = force.call(0.0)
	var fh: float = force.call(0.5 * dt)
	var f1: float = force.call(dt)
	var k1x := velocity
	var k1v := acceleration(position, velocity, f0)
	var k2x := velocity + 0.5 * dt * k1v
	var k2v := acceleration(position + 0.5 * dt * k1x, k2x, fh)
	var k3x := velocity + 0.5 * dt * k2v
	var k3v := acceleration(position + 0.5 * dt * k2x, k3x, fh)
	var k4x := velocity + dt * k3v
	var k4v := acceleration(position + dt * k3x, k4x, f1)
	position += dt / 6.0 * (k1x + 2.0 * k2x + 2.0 * k3x + k4x)
	velocity += dt / 6.0 * (k1v + 2.0 * k2v + 2.0 * k3v + k4v)


## ω_d = ω √(1 − ζ²), the frequency of the free, damped motion.
static func damped_frequency(w: float, z: float) -> float:
	return w * sqrt(maxf(1.0 - z * z, 0.0))


## The frequency of the largest steady response to a sinusoidal force:
## ω √(1 − 2ζ²) (no peak for ζ ≥ 1/√2).
static func resonance_frequency(w: float, z: float) -> float:
	return w * sqrt(maxf(1.0 - 2.0 * z * z, 0.0))


## The largest normalized gain, 1 / (2 ζ √(1 − ζ²)), at the resonance.
static func peak_gain(z: float) -> float:
	return 1.0 / (2.0 * z * sqrt(1.0 - z * z))


## The response to a unit step of the force f = ω² (static value 1),
## starting at rest (P5(c)):
##   x(t) = 1 − e^(−ζωt) (cos ω_d t + ζ / √(1 − ζ²) · sin ω_d t)
static func step_response(w: float, z: float, t: float) -> float:
	var wd := damped_frequency(w, z)
	var r := z / sqrt(1.0 - z * z)
	return 1.0 - exp(-z * w * t) * (cos(wd * t) + r * sin(wd * t))


## The time for the envelope e^(−ζωt) to fall to `fraction`.
static func settling_time(w: float, z: float, fraction: float = 0.01) -> float:
	return -log(fraction) / (z * w)
