class_name ZoneBlend
extends RefCounted
## Turns the raw weights of overlapping reverb zones into shares that sum
## to 1 (Lesson 29, README P6). Static functions; ZoneReporter calls them
## and test_29_mix_math.gd checks them.
##
## The rule is painting with transparency, Porter and Duff's "over": sort
## the zones by priority, highest first. The first takes its weight w_1;
## the second takes its weight of what is left, w_2 (1 - w_1); the k-th
##   share_k = w_k * (1 - w_1) (1 - w_2) ... (1 - w_{k-1}),
## and the default zone (the open field) takes the rest. The shares are
## at least 0 and sum to 1 by construction: each step splits what is left
## into a taken part and a remainder.
##
## Example: the player in the crawl gap (w 1) at the edge of the hollow
## (w 0.4), the crawl gap's priority higher: crawl gap 1, hollow 0.4 * 0 =
## 0, open field 0. In the hollow's soft edge alone: hollow 0.4, open
## field 0.6.


## Shares from raw weights. priorities: one per zone, higher paints over
## lower; equal priorities keep the order given. default_index: the zone
## that takes the rest; its own raw weight is ignored.
static func composite(weights: PackedFloat64Array, priorities: PackedFloat64Array, default_index: int) -> PackedFloat64Array:
	var shares := PackedFloat64Array()
	shares.resize(weights.size())
	var order: Array[int] = []
	for i in weights.size():
		if i != default_index:
			order.append(i)
	# Q: Why a custom sort with the index as a tie-breaker?
	# A: sort_custom is not stable: zones of equal priority would come out
	#    in an unspecified order, not the order given in `weights`, and that
	#    order could change when the list of zones changes. The index as a
	#    tie-breaker makes the order defined.
	order.sort_custom(func(a: int, b: int) -> bool:
		return priorities[a] > priorities[b] or (priorities[a] == priorities[b] and a < b))
	var remaining := 1.0
	for i in order:
		var share := clampf(weights[i], 0.0, 1.0) * remaining
		shares[i] = share
		remaining -= share
	if default_index >= 0 and default_index < shares.size():
		shares[default_index] = remaining
	return shares


## The reverb gains for shares: sqrt(share). The zones' reverb tails are
## uncorrelated, so their powers add: sum of gain^2 = sum of shares = 1.
## 29_mix.scd (\mixZoneReverb) applies the same square root on the server.
static func gains(shares: PackedFloat64Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for s in shares:
		out.append(sqrt(maxf(s, 0.0)))
	return out


## The index of the largest share; -1 for an empty array.
static func dominant(shares: PackedFloat64Array) -> int:
	var best := -1
	for i in shares.size():
		if best < 0 or shares[i] > shares[best]:
			best = i
	return best
