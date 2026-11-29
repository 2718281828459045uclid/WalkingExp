// triplanar_normals.gdshaderinc
//
// Lesson 20. Normal detail on a mesh without texture coordinates: three
// planar projections, each with its own tangent frame, blended onto the
// surface normal.
//
// How this file relates to the others:
//   shaders/detail/rock_detail.gdshader   includes this file and calls
//                                         triplanar_weights(),
//                                         height_normal(), unpack_normal()
//                                         and triplanar_blend()
//   src/render/normal_detail.gd           NormalDetail: the same weights
//                                         and the four blends in GDScript
//                                         (tests check them)
//   Lesson 03 (shaders/terrain_painted.gdshader) introduced triplanar
//   sampling of a color; this file extends it to normals, where the
//   direction of what is sampled matters, not only its value.
//
// Nothing here reads a uniform or a Godot built-in.
//
// ---------------------------------------------------------------------------
// The problem
// ---------------------------------------------------------------------------
// Q: What is a tangent-space normal?
// A: A normal written in the coordinates of a frame attached to the
//    surface: x along one tangent direction (T), y along another (B), z
//    along the surface normal (N). (0, 0, 1) means "the surface's own
//    normal, unchanged"; (0.3, 0, 0.95) means "tilted toward T". A normal
//    map stores such vectors, so the same map works on any surface that
//    supplies a frame. Turning (x, y, z) into a world vector is a change
//    of basis: n_world = x T + y B + z N, the matrix [T B N] applied to
//    (x, y, z) (README section 2, P1-P3; DDG section 3.5).
//
// Q: Where does the frame come from on a mesh with texture coordinates?
// A: T and B are the directions in which u and v increase on the surface
//    (the columns of the Jacobian of the uv-to-surface map), computed per
//    triangle and averaged per vertex: SurfaceTool.generate_tangents(),
//    or TangentFrame in src/render/tangent_frame.gd. The Lesson 08 rock
//    meshes have no texture coordinates, so they have no T and B.
//
// Q: Where does the frame come from here, then?
// A: From the world axes. Seen along x, a point on the rock moves across
//    the picture when z or y changes, so the projection along x uses the
//    plane coordinates (z, y) and the frame (T, B, N) = (z, y, x). The
//    projections along y and z use (x, z, y) and (x, y, z), as in
//    Ben Golus's "Normal Mapping for a Triplanar Shader" (2017). Each
//    projection gives a tangent-space normal in its own frame. The frame
//    is exact only where the surface faces that axis; elsewhere the
//    surface is tilted against the projection plane, and the three
//    results are blended by weights that favor the plane the surface
//    faces most.
//
// Q: Why can three frames that disagree with the surface still give a
//    correct normal?
// A: They do not, in general. The blends below differ in how they
//    correct for the tilt between the projection plane and the surface:
//      0 swizzle   ignores it: the projection's normal replaces the
//                  surface normal (wrong wherever the surface is tilted)
//      1 UDN       adds the detail's tangential part to the surface's
//      2 whiteout  the same, and multiplies the z parts (keeps strength
//                  where both are tilted)
//      3 RNM       rotates the detail normal by the rotation that takes
//                  (0, 0, 1) to the surface normal
//    The names and formulas follow Colin Barre-Brisebois and Stephen Hill,
//    "Blending in Detail" (2012), where they blend two normal maps; Golus
//    applies them with the surface normal as the base map.
//
// Q: Which one is right?
// A: RNM is exact when the detail is defined in the surface's own frame
//    (two normal maps that share texture coordinates, the setting of
//    "Blending in Detail"). Here the detail is projected: on a surface
//    tilted against the projection plane, the bump's slope along the
//    tilt is foreshortened by cos(tilt), and the rotation does not know
//    that. UDN and whiteout add the slope in the projection plane, where
//    it was defined, which keeps the foreshortening. On flat patches of
//    random orientation, against the exact normal of the displaced patch,
//    whiteout errs least (README section 3.3 gives the table); it is the
//    default.
// ---------------------------------------------------------------------------


// Triplanar weights: (|n| - offset)^k per axis, clamped at 0, divided by
// their sum.
//
// Q: What does the offset add to Lesson 03's weights?
// A: With offset 0 every axis gets some weight, however small, so every
//    pixel pays for three projections. Subtracting an offset sets the
//    small weights to 0, and the shader skips those projections.
//    The largest |n_i| of a unit vector is at least 1 / sqrt(3) = 0.577
//    (README P6), so any offset below that leaves at least one weight
//    positive and the sum never divides by zero.
vec3 triplanar_weights(vec3 n, float sharpness, float offset) {
	vec3 w = pow(max(abs(n) - offset, vec3(0.0)), vec3(sharpness));
	return w / (w.x + w.y + w.z);
}


// The tangent-space normal of the bump h on a projection plane, from its
// gradient (dh/da, dh/db) in meters per meter.
//
// Q: Why (-dh/da, -dh/db, 1)?
// A: The bumped plane is the graph c = h(a, b) over the plane. Its
//    tangents are (1, 0, dh/da) and (0, 1, dh/db); their cross product is
//    (-dh/da, -dh/db, 1) (Lesson 01 P3, with the axes renamed).
vec3 height_normal(vec2 gradient) {
	return normalize(vec3(-gradient, 1.0));
}


// Decodes a texel of a normal map written by tools/bake_normal_map.py
// into a tangent-space normal in the plane's (a, b) axes.
//
// Q: Why is green negated?
// A: The map follows Godot's NORMAL_MAP convention (measured, README
//    section 3.2): red points toward +u, green toward the top of the
//    image. Texture v grows downward in Godot, so "toward the top" is
//    -v. Here u runs along a and v along b, so the b component is -green.
//
// Q: Why is blue not read?
// A: The map holds unit vectors with z > 0, so z = sqrt(1 - x^2 - y^2).
//    Godot's own NORMAL_MAP path does the same and ignores blue
//    (README section 3.2); it allows two-channel compressed formats.
vec3 unpack_normal(vec3 texel) {
	vec2 xy = texel.rg * 2.0 - 1.0;
	xy.y = -xy.y;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}


// Reoriented normal mapping: rotates d by the rotation that takes
// (0, 0, 1) to base. Both are unit vectors with z >= 0.
//
// Q: Where does the formula come from?
// A: Barre-Brisebois and Hill derive it from the quaternion of the
//    shortest-arc rotation; with t = base + (0,0,1) and u = d * (-1,-1,1)
//    it reduces to t (t . u) / t.z - u. README section 3.3 and the test
//    test_20_normal_detail.gd compare it with Quaternion(z, base) * d.
vec3 reoriented_blend(vec3 base, vec3 d) {
	vec3 t = base + vec3(0.0, 0.0, 1.0);
	vec3 u = d * vec3(-1.0, -1.0, 1.0);
	return t * dot(t, u) / t.z - u;
}


// One projection: the surface normal written in the projection's frame
// (base, whose z may be negative on the back side) and the detail normal
// d of that projection. Returns the blended normal in the same frame.
//
// Q: What does the sign of base.z mean?
// A: Which side of the plane the surface faces. The projection along x
//    sees the faces toward +x and toward -x alike. A bump is a
//    displacement along the outward normal, so its tangential slope is
//    the same on both sides and only the z part follows the side
//    (README P7).
vec3 blend_one(vec3 base, vec3 d, int blend) {
	float side = base.z < 0.0 ? -1.0 : 1.0;
	if (blend == 0) {
		return vec3(d.xy, d.z * side);
	} else if (blend == 1) {
		return vec3(d.xy + base.xy, base.z);
	} else if (blend == 2) {
		return vec3(d.xy + base.xy, abs(d.z) * base.z);
	}
	vec3 r = reoriented_blend(vec3(base.xy, abs(base.z)), d);
	return vec3(r.xy, r.z * side);
}


// The world normal from the surface normal n (unit, world space), the
// three detail normals (in the frames (z,y,x), (x,z,y), (x,y,z)) and the
// weights.
//
// Q: What do .zyx, .xzy do at the end?
// A: They are the inverse change of basis. The projection along x wrote
//    the world vector (X, Y, Z) as (Z, Y, X); reading its result as
//    r.zyx puts each component back on its world axis. Each frame is a
//    permutation of the world axes, so its inverse is another
//    permutation (an orthonormal matrix: inverse = transpose). Here it is
//    the same one: .zyx swaps x and z, and .xzy swaps y and z; a swap
//    applied twice is the identity, so each swizzle is its own inverse
//    and the swizzle that wrote the frame also reads the result back.
vec3 triplanar_blend(vec3 n, vec3 detail_x, vec3 detail_y, vec3 detail_z, vec3 weights, int blend) {
	vec3 sum = vec3(0.0);
	if (weights.x > 0.0) {
		sum += weights.x * blend_one(n.zyx, detail_x, blend).zyx;
	}
	if (weights.y > 0.0) {
		sum += weights.y * blend_one(n.xzy, detail_y, blend).xzy;
	}
	if (weights.z > 0.0) {
		sum += weights.z * blend_one(n, detail_z, blend);
	}
	return normalize(sum);
}
