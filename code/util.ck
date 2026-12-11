//-----------------------------------------------------------------------------
// name: util.ck
// desc: small shared helpers for 花音 kanon
//       - Col:  colors written as sRGB hex (how a designer thinks), converted
//               to the linear values ChuGL renders with; hsv for petals
//       - Tone: the one mapping everything else leans on —
//               height on screen <-> pitch, and pitch class -> hue
//       - Mk:   one-liners for flat (unlit) meshes
//       - Ease / Spring: so nothing moves linearly
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck — not run on its own
//-----------------------------------------------------------------------------

// colors ----------------------------------------------------------------------
public class Col
{
    // sRGB hex (0xRRGGBB) -> linear rgb (output pass applies gamma)
    fun static vec3 hex( int h )
    {
        ((h >> 16) & 255) / 255.0 => float r;
        ((h >> 8) & 255) / 255.0 => float g;
        (h & 255) / 255.0 => float b;
        return @( Math.pow(r, 2.2), Math.pow(g, 2.2), Math.pow(b, 2.2) );
    }
    fun static vec3 mix( vec3 a, vec3 b, float t )
    {
        Math.max( 0, Math.min( 1, t ) ) => t;
        return a + (b - a) * t;
    }
    // hsv (all 0..1, in sRGB terms) -> linear rgb
    fun static vec3 hsv( float h, float s, float v )
    {
        h - Math.floor( h ) => h;
        (h * 6) => float hh;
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
        return @( Math.pow(c.x, 2.2), Math.pow(c.y, 2.2), Math.pow(c.z, 2.2) );
    }
}

// pitch <-> picture ---------------------------------------------------------------
// height is register everywhere in the piece: in the meadow and in the vase a
// flower's head sits at the height of its pitch. 3 octaves = 5 world units.
public class Tone
{
    fun static float yOf( float midi ) { return -0.9 + (midi - 48.0) * (5.0 / 36.0); }
    fun static float midiOf( float y ) { return 48.0 + (y + 0.9) * (36.0 / 5.0); }
    fun static float hz( float midi ) { return 440.0 * Math.pow( 2.0, (midi - 69.0) / 12.0 ); }
    fun static float midiOfHz( float f ) { return 69.0 + 12.0 * Math.log2( f / 440.0 ); }
    // pitch class -> position on the circle of fifths -> hue, so that
    // related tones look related (C and G are neighbours, C and F# opposite)
    fun static float hue( float midi )
    {
        Math.round( midi ) $ int => int m;
        ((m % 12) + 12) % 12 => int pc;
        (pc * 7) % 12 => int fifths;
        return 0.96 + fifths / 12.0;
    }
    // "C4", "F#3" — for the tiny labels
    fun static string name( float midi )
    {
        [ "C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B" ] @=> string N[];
        Math.round( midi ) $ int => int m;
        return N[ ((m % 12) + 12) % 12 ] + Std.itoa( m / 12 - 1 );
    }
}

// mesh makers --------------------------------------------------------------------
public class Mk
{
    fun static GMesh circle( GGen parent, float r, FlatMaterial m )
    {
        CircleGeometry g; g.build( r, 40, 0, 2 * pi );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    fun static GMesh rect( GGen parent, float w, float h, FlatMaterial m )
    {
        PlaneGeometry g; g.build( w, h, 1, 1 );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    fun static GMesh poly( GGen parent, vec2 pts[], FlatMaterial m )
    {
        PolygonGeometry g; g.build( pts );
        GMesh x( g, m ); x --> parent;
        return x;
    }
    fun static FlatMaterial mat( vec3 c )
    {
        FlatMaterial m; m.color( c );
        return m;
    }
    // a material that alpha-blends (petals overlap like watercolor)
    fun static FlatMaterial glass( vec3 c, float a )
    {
        FlatMaterial m; m.color( c ); m.transparent( 1 ); m.alpha( a );
        return m;
    }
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
public class Rnd
{
    12345 => static int s;
    fun static void seed( int x ) { (x & 0x7fffffff) + 1 => s; }
    fun static float u()
    {
        (s * 1103515245 + 12345) & 0x7fffffff => s;
        return s / 2147483648.0;
    }
    fun static float f( float lo, float hi ) { return lo + (hi - lo) * u(); }
    fun static int i( int lo, int hi ) { return lo + Math.min( hi - lo, Math.floor( u() * (hi - lo + 1) ) $ int ); }
    // a fixed pseudo-random number for an index (layout jitter that never consumes the stream)
    fun static float hash( float x ) { Math.sin( x * 12.9898 + 78.233 ) * 43758.5453 => float h; return h - Math.floor( h ); }
}

// motion ---------------------------------------------------------------------------
public class Ease
{
    // frame-rate independent exponential approach: x -> target
    fun static float toward( float x, float target, float rate, float dt )
    {
        return target + (x - target) * Math.exp( -rate * dt );
    }
    fun static vec3 towardV( vec3 x, vec3 target, float rate, float dt )
    {
        return target + (x - target) * Math.exp( -rate * dt );
    }
    fun static float clamp( float x, float lo, float hi )
    {
        return Math.max( lo, Math.min( hi, x ) );
    }
    fun static float smooth( float t )
    {
        clamp( t, 0, 1 ) => t;
        return t * t * (3 - 2 * t);
    }
    // cheap smooth 1-d noise (sum of incommensurate sines), roughly -1..1
    fun static float wobble( float t, float seed )
    {
        return 0.55 * Math.sin( t * 1.13 + seed * 7.1 ) + 0.3 * Math.sin( t * 2.71 + seed * 3.3 ) + 0.15 * Math.sin( t * 5.37 + seed );
    }
}

// a damped spring: anticipation + overshoot for free. kick .v; it rings to 0.
public class Spring
{
    0.0 => float x;
    0.0 => float v;
    120.0 => float k;
    9.0 => float c;
    fun float step( float dt )
    {
        Math.min( dt, 1.0 / 30 ) => dt;
        v + (-k * x - c * v) * dt => v;
        x + v * dt => x;
        return x;
    }
}
