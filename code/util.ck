//-----------------------------------------------------------------------------
// name: util.ck
// desc: small shared helpers for 花音 kanon
//       - Col:  colors written as sRGB hex (how a designer thinks), converted
//               to the linear values ChuGL renders with; hsv for petals
//       - Tone: the one mapping everything else leans on:
//               height on screen <-> pitch, and pitch class -> hue
//       - Mk:   one-liners for flat (unlit) meshes
//       - Rnd:  the simulation's own seeded random numbers (deterministic)
//       - Ease / Spring: so nothing moves linearly
//
//       everything here is static (or a tiny value class), so any file can
//       call Col.hex(...) or Tone.yOf(...) without making an object first.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck. not run on its own
//-----------------------------------------------------------------------------

// colors ----------------------------------------------------------------------
// ChuGL lights and blends in linear light, and its output pass encodes the
// final image back to sRGB for the screen. so a color picked as sRGB hex must
// be decoded to linear first, or it comes out washed out and too bright.
// the decode here is the simple power curve x^2.2, a close approximation of
// the exact piecewise sRGB curve. it is plenty for picking paper and ink.
public class Col
{
    // sRGB hex (0xRRGGBB) -> linear rgb (output pass applies gamma)
    // in:  h, one int with 8 bits per channel (red in the high byte)
    // out: vec3 of linear r, g, b in 0..1
    fun static vec3 hex( int h )
    {
        // unpack each byte and scale 0..255 to 0..1 (still sRGB-encoded)
        ((h >> 16) & 255) / 255.0 => float r;
        ((h >> 8) & 255) / 255.0 => float g;
        (h & 255) / 255.0 => float b;
        // sRGB -> linear: undo the display gamma
        return @( Math.pow(r, 2.2), Math.pow(g, 2.2), Math.pow(b, 2.2) );
    }
    // linear blend from a (t = 0) to b (t = 1). t is clamped so callers can
    // pass a raw progress value without overshooting either color.
    // both colors should already be linear, so the blend is in linear light.
    fun static vec3 mix( vec3 a, vec3 b, float t )
    {
        Math.max( 0, Math.min( 1, t ) ) => t;
        return a + (b - a) * t;
    }
    // hsv (all 0..1, in sRGB terms) -> linear rgb
    // petal hues come from Tone.hue, which can be above 1, so h wraps.
    // this is the standard six-sector hsv conversion: the hue wheel is cut
    // into 6 sectors (red, yellow, green, cyan, blue, magenta) and each
    // channel is either v, p (lowest), or ramps between them (q falls, t rises).
    fun static vec3 hsv( float h, float s, float v )
    {
        // keep only the fractional part: hue is a circle
        h - Math.floor( h ) => h;
        (h * 6) => float hh;
        // i = which sector, f = how far through it (0..1)
        Math.floor( hh ) $ int => int i;
        hh - i => float f;
        v * (1 - s) => float p;
        v * (1 - s * f) => float q;
        v * (1 - s * (1 - f)) => float t;
        vec3 c;
        if( i == 0 ) @(v, t, p) => c;
        else if( i == 1 ) @(q, v, p) => c;
        else if( i == 2 ) @(p, v, t) => c;
        else if( i == 3 ) @(p, q, v) => c;
        else if( i == 4 ) @(t, p, v) => c;
        else @(v, p, q) => c;
        // the result above is in sRGB terms; decode to linear like Col.hex
        return @( Math.pow(c.x, 2.2), Math.pow(c.y, 2.2), Math.pow(c.z, 2.2) );
    }
}

// pitch <-> picture ---------------------------------------------------------------
// height is register everywhere in the piece: in the meadow and in the vase a
// flower's head sits at the height of its pitch. 3 octaves = 5 world units.
// midi values are floats on purpose: a flower tuned to a just ratio sits a few
// cents off the equal-tempered grid, and its height shows that.
public class Tone
{
    // midi note -> world y. midi 48 (C3) sits at y = -0.9, and each semitone
    // is 5/36 world units, so 36 semitones (3 octaves) span 5 units.
    fun static float yOf( float midi ) { return -0.9 + (midi - 48.0) * (5.0 / 36.0); }
    // world y -> midi note. the exact inverse of yOf (used when dragging a flower).
    fun static float midiOf( float y ) { return 48.0 + (y + 0.9) * (36.0 / 5.0); }
    // midi -> frequency in Hz. 12-tone equal temperament with A4 (midi 69) = 440 Hz:
    // every semitone multiplies frequency by 2^(1/12).
    fun static float hz( float midi ) { return 440.0 * Math.pow( 2.0, (midi - 69.0) / 12.0 ); }
    // frequency in Hz -> continuous midi. the inverse of hz.
    fun static float midiOfHz( float f ) { return 69.0 + 12.0 * Math.log2( f / 440.0 ); }
    // pitch class -> position on the circle of fifths -> hue, so that
    // related tones look related (C and G are neighbours, C and F# opposite)
    // out: a hue (not wrapped, so 0.96 .. about 1.88). Col.hsv wraps it.
    fun static float hue( float midi )
    {
        Math.round( midi ) $ int => int m;
        // pitch class 0..11. the double modulo keeps it positive for negative m.
        ((m % 12) + 12) % 12 => int pc;
        // multiplying by 7 (semitones in a fifth) mod 12 walks the circle of
        // fifths: C=0, G=1, D=2 ... F#=6 ... F=11. 7 and 12 share no factor, so
        // every pitch class lands on its own step.
        (pc * 7) % 12 => int fifths;
        // 0.96 starts C just short of red; each fifth turns the hue 1/12 of the wheel
        return 0.96 + fifths / 12.0;
    }
    // "C4", "F#3": for the tiny labels
    // octave numbering follows the usual convention where midi 60 is C4.
    fun static string name( float midi )
    {
        [ "C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B" ] @=> string N[];
        Math.round( midi ) $ int => int m;
        return N[ ((m % 12) + 12) % 12 ] + Std.itoa( m / 12 - 1 );
    }
}

// mesh makers --------------------------------------------------------------------
// each maker builds a geometry, wraps it in a mesh with the given material,
// attaches it under parent and returns the mesh so the caller can move it.
// FlatMaterial is unlit: the look is paper and ink, so there is no shading.
public class Mk
{
    // a filled disc of radius r (world units). 40 segments is round enough at
    // flower scale without wasting vertices.
    fun static GMesh circle( GGen parent, float r, FlatMaterial m )
    {
        CircleGeometry g; g.build( r, 40, 0, 2 * pi );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    // a w by h rectangle (world units), centered on its origin. one segment
    // each way: it is only ever a flat fill.
    fun static GMesh rect( GGen parent, float w, float h, FlatMaterial m )
    {
        PlaneGeometry g; g.build( w, h, 1, 1 );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    // a filled polygon from a list of 2d points (petals, leaves, the vase)
    fun static GMesh poly( GGen parent, vec2 pts[], FlatMaterial m )
    {
        PolygonGeometry g; g.build( pts );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    // an opaque flat material of linear color c
    fun static FlatMaterial mat( vec3 c )
    {
        FlatMaterial m; m.color( c );
        return m;
    }
    // a material that alpha-blends (petals overlap like watercolor)
    // a is opacity, 0 (invisible) .. 1 (solid)
    fun static FlatMaterial glass( vec3 c, float a )
    {
        FlatMaterial m; m.color( c ); m.transparent( 1 ); m.alpha( a );
        return m;
    }
    // a text label under parent. font is a path to a .ttf ("" keeps ChuGL's
    // default font). size is the label's scale in world units.
    fun static GText text( GGen parent, string font, float size, vec3 c )
    {
        GText t --> parent;
        if( font != "" ) t.font( font );
        t.sca( size ); t.color( c );
        return t;
    }
}

// randomness -------------------------------------------------------------------------
// the simulation draws from its own seeded generator, never Math.random, so the
// same day plays out identically however fast it's rendered (see main.ck: film).
// sound-only randomness (grain pans, cloud timing) may use Math.random freely.
// why it matters: the film is made in two passes. the audio pass runs the day
// in real time and records the wav; the film pass runs it again, far slower,
// saving a png per frame. the frames only line up with the sound if both passes
// make exactly the same choices, and that only holds if every random number the
// simulation uses comes from the same seed in the same order.
public class Rnd
{
    // the generator state. one shared stream for the whole simulation.
    12345 => static int s;
    // restart the stream. the mask keeps the state in 31 bits and the +1
    // keeps it positive, so any int (even a negative one) is a valid seed.
    fun static void seed( int x ) { (x & 0x7fffffff) + 1 => s; }
    // next number, uniform in [0, 1).
    // a linear congruential generator: s = (a * s + c) mod 2^31, with the
    // classic a = 1103515245, c = 12345 (the old C library rand). chuck ints
    // are 64-bit, so a * s never overflows, and the mask does the mod 2^31.
    // it is not a strong generator, but it is tiny, fast and fully repeatable.
    fun static float u()
    {
        (s * 1103515245 + 12345) & 0x7fffffff => s;
        // divide by 2^31 so the result is in [0, 1)
        return s / 2147483648.0;
    }
    // uniform float in [lo, hi)
    fun static float f( float lo, float hi ) { return lo + (hi - lo) * u(); }
    // uniform int in [lo, hi], both ends included. the min() is a guard so a
    // value of u() at the very top can never land one past hi.
    fun static int i( int lo, int hi ) { return lo + Math.min( hi - lo, Math.floor( u() * (hi - lo + 1) ) $ int ); }
    // a fixed pseudo-random number for an index (layout jitter that never consumes the stream)
    // the familiar "fract(sin(x) * big)" hash: sin scrambles x, the large
    // factor pushes the interesting digits up, and taking the fraction gives
    // 0..1. same x always gives the same value, and Rnd.s is untouched.
    fun static float hash( float x ) { Math.sin( x * 12.9898 + 78.233 ) * 43758.5453 => float h; return h - Math.floor( h ); }
}

// motion ---------------------------------------------------------------------------
// small easing helpers. dt is always in seconds, rate in 1/seconds.
public class Ease
{
    // frame-rate independent exponential approach: x -> target
    // the gap to the target shrinks by a factor exp(-rate * dt) each step.
    // because exp(-r a) * exp(-r b) = exp(-r (a + b)), two steps of dt/2 land
    // exactly where one step of dt does, so motion looks the same at 30 or 120
    // fps. after 1/rate seconds about 63% of the gap is gone.
    fun static float toward( float x, float target, float rate, float dt )
    {
        return target + (x - target) * Math.exp( -rate * dt );
    }
    // the same approach for a vec3 (colors, positions)
    fun static vec3 towardV( vec3 x, vec3 target, float rate, float dt )
    {
        return target + (x - target) * Math.exp( -rate * dt );
    }
    // keep x inside [lo, hi]
    fun static float clamp( float x, float lo, float hi )
    {
        return Math.max( lo, Math.min( hi, x ) );
    }
    // smoothstep: 0 -> 1 with zero slope at both ends (3t^2 - 2t^3), so
    // fades start and stop gently instead of with a corner
    fun static float smooth( float t )
    {
        clamp( t, 0, 1 ) => t;
        return t * t * (3 - 2 * t);
    }
    // cheap smooth 1-d noise (sum of incommensurate sines), roughly -1..1
    // the three frequencies have no simple ratio, so the pattern takes a long
    // time to repeat. the weights sum to 1, which bounds the output to -1..1.
    // seed shifts the phases, so each flower sways differently.
    fun static float wobble( float t, float seed )
    {
        return 0.55 * Math.sin( t * 1.13 + seed * 7.1 ) + 0.3 * Math.sin( t * 2.71 + seed * 3.3 ) + 0.15 * Math.sin( t * 5.37 + seed );
    }
}

// a damped spring: anticipation + overshoot for free. kick .v; it rings to 0.
// x is the displacement (used as a squash or offset), v its velocity.
// with k = 120 and c = 9 the spring rings at about sqrt(120) = 11 rad/s
// (under 2 Hz) with a damping ratio of 9 / (2 sqrt(120)), about 0.41: it
// overshoots once or twice, then settles within about a second.
public class Spring
{
    0.0 => float x;
    0.0 => float v;
    120.0 => float k;           // stiffness (1/s^2): pull back toward 0
    9.0 => float c;             // damping (1/s): how fast the ringing dies
    // advance the spring by dt seconds and return the new x.
    // semi-implicit euler: update v first, then move x with the new v. this
    // is stable for a stiff spring where plain euler would gain energy.
    fun float step( float dt )
    {
        // a long frame (a hitch, a window drag) could make the step blow up,
        // so never integrate more than 1/30 s at once
        Math.min( dt, 1.0 / 30 ) => dt;
        v + (-k * x - c * v) * dt => v;
        x + v * dt => x;
        return x;
    }
}
