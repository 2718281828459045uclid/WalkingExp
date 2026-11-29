class_name SparseMatrix
extends RefCounted
## A square sparse matrix in compressed sparse row form (CSR), with 64-bit
## values (Lesson 23, DDG §6.4).
##
## How the files relate:
##   this file          storage, assembly from (row, column, value)
##                      triplets, the product A x, the queries the tests use
##   ConjugateGradient  solves A x = b with A symmetric positive definite;
##                      touches A only through multiply() and diagonal()
##   CotanLaplacian     assembles the cotan matrix L from Lesson 22's edge
##                      weights as triplets
##   MeanCurvatureFlow  forms M − hL with scaled_plus_diagonal()
##
## Storage. Row i holds the entries k = row_starts[i] .. row_starts[i + 1] − 1:
## column columns[k], value values[k], columns increasing within a row.
##
##   A = | 4 −1  0 |      row_starts = [0, 2, 5, 7]
##       |−1  4 −1 |      columns    = [0, 1,  0, 1, 2,  1, 2]
##       | 0 −1  4 |      values     = [4, −1, −1, 4, −1, −1, 4]
##
## A dense matrix of the climbing face (8492 vertices) would hold 72 million
## numbers, 577 MB in 64-bit; its Laplacian has about 59 000 nonzeros
## (README P2).
##
## Precision: values are PackedFloat64Array (64-bit). Positions in Godot are
## Vector3 (32-bit); the solvers work on 64-bit copies of the coordinates.

## Entries collected in any order, duplicates allowed. from_triplets() sorts
## them by row and column and adds the values of equal positions.
class Triplets:
	extends RefCounted
	var rows := PackedInt32Array()
	var columns := PackedInt32Array()
	var values := PackedFloat64Array()

	func add(row: int, column: int, value: float) -> void:
		rows.append(row)
		columns.append(column)
		values.append(value)

	func count() -> int:
		return rows.size()


var size := 0
var row_starts := PackedInt32Array()
var columns := PackedInt32Array()
var values := PackedFloat64Array()


## The n × n matrix whose entry (i, j) is the sum of the triplet values at
## (i, j). Every diagonal entry is stored, with value 0 if no triplet names
## it, so that scaled_plus_diagonal() can keep the pattern.
static func from_triplets(n: int, triplets: Triplets) -> SparseMatrix:
	var matrix := SparseMatrix.new()
	matrix.size = n
	var count := triplets.count()

	# Step 1. Count the entries of each row, the diagonal included once.
	var per_row := PackedInt32Array()
	per_row.resize(n)
	per_row.fill(1)
	for t in count:
		per_row[triplets.rows[t]] += 1

	# Step 2. Prefix sums: where each row's block starts.
	var starts := PackedInt32Array()
	starts.resize(n + 1)
	starts[0] = 0
	for i in n:
		starts[i + 1] = starts[i] + per_row[i]

	# Step 3. Drop every triplet into its row's block (a counting sort by
	# row). The first slot of each block is the diagonal.
	var cols := PackedInt32Array()
	var vals := PackedFloat64Array()
	cols.resize(starts[n])
	vals.resize(starts[n])
	var fill := PackedInt32Array()
	fill.resize(n)
	for i in n:
		cols[starts[i]] = i
		vals[starts[i]] = 0.0
		fill[i] = starts[i] + 1
	for t in count:
		var i := triplets.rows[t]
		cols[fill[i]] = triplets.columns[t]
		vals[fill[i]] = triplets.values[t]
		fill[i] += 1

	# Step 4. In each row, sort by column and add equal columns together.
	matrix.row_starts.resize(n + 1)
	matrix.row_starts[0] = 0
	for i in n:
		var first := starts[i]
		var last := starts[i + 1]
		# Q: Why an insertion sort?
		# A: A row of a mesh Laplacian holds one entry per neighbor plus
		#    the diagonal, about seven distinct columns. Before merging it
		#    holds two triplets per neighbor (one off the diagonal, one on
		#    it) and the diagonal stored in step 1, about thirteen entries.
		#    Insertion sort needs no extra storage and few moves on lists
		#    this short.
		for k in range(first + 1, last):
			var c := cols[k]
			var v := vals[k]
			var m := k - 1
			while m >= first and cols[m] > c:
				cols[m + 1] = cols[m]
				vals[m + 1] = vals[m]
				m -= 1
			cols[m + 1] = c
			vals[m + 1] = v
		var previous := -1
		for k in range(first, last):
			if cols[k] == previous:
				matrix.values[matrix.values.size() - 1] += vals[k]
			else:
				matrix.columns.append(cols[k])
				matrix.values.append(vals[k])
				previous = cols[k]
		matrix.row_starts[i + 1] = matrix.columns.size()
	return matrix


## y = A x.
func multiply(x: PackedFloat64Array) -> PackedFloat64Array:
	var y := PackedFloat64Array()
	y.resize(size)
	for i in size:
		var total := 0.0
		for k in range(row_starts[i], row_starts[i + 1]):
			total += values[k] * x[columns[k]]
		y[i] = total
	return y


## The entry (i, j), 0 if it is not stored.
func get_entry(i: int, j: int) -> float:
	for k in range(row_starts[i], row_starts[i + 1]):
		if columns[k] == j:
			return values[k]
	return 0.0


func diagonal() -> PackedFloat64Array:
	var d := PackedFloat64Array()
	d.resize(size)
	for i in size:
		d[i] = get_entry(i, i)
	return d


func row_sum(i: int) -> float:
	var total := 0.0
	for k in range(row_starts[i], row_starts[i + 1]):
		total += values[k]
	return total


func nonzero_count() -> int:
	return values.size()


## The largest |A_ij − A_ji| over the stored entries: 0 for a symmetric
## matrix.
func asymmetry() -> float:
	var largest := 0.0
	for i in size:
		for k in range(row_starts[i], row_starts[i + 1]):
			largest = maxf(largest, absf(values[k] - get_entry(columns[k], i)))
	return largest


## xᵀ A x.
func quadratic_form(x: PackedFloat64Array) -> float:
	var y := multiply(x)
	var total := 0.0
	for i in size:
		total += x[i] * y[i]
	return total


## D + scale · A, with D a diagonal given as one number per row. The
## result has the same pattern as A (every diagonal is stored) and shares
## A's row_starts and columns arrays; only values is new. A caller may
## change the result's values, not its pattern.
func scaled_plus_diagonal(scale: float, d: PackedFloat64Array) -> SparseMatrix:
	var result := SparseMatrix.new()
	result.size = size
	result.row_starts = row_starts
	result.columns = columns
	result.values.resize(values.size())
	for i in size:
		for k in range(row_starts[i], row_starts[i + 1]):
			result.values[k] = scale * values[k] + (d[i] if columns[k] == i else 0.0)
	return result


## Bytes held by the three arrays.
func memory_bytes() -> int:
	return 4 * row_starts.size() + 4 * columns.size() + 8 * values.size()
