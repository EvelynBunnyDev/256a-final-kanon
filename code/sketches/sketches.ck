//-----------------------------------------------------------------------------
// name: sketches.ck
// desc: milestone 0 for 花音 kanon: the three ideas, sketched in chugl
//       as quick line drawings (ink on washi, one vermilion accent).
//         a  meadow -> bouquet   (the one that got built)
//         b  the single vase     (three stems, tune by bending)
//         c  pressed-flower journal
//       each run draws one sketch, saves sketches/<x>.png and quits.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: (from code/)  chuck sketches/sketches.ck:a   (or :b, :c)
//-----------------------------------------------------------------------------

"a" => string which;
if( me.args() > 0 ) me.arg( 0 ) => which;

GWindow.title( "花音 sketch " + which );
GWindow.windowed( 1280, 800 );
GG.camera().orthographic();
GG.camera().viewSize( 10 );                 // y in [-5, 5], x in [-8, 8]
GG.bloom( true ); GG.bloomPass().threshold( 10.0 );   // on so the capture pass has an input; nothing is bright enough to glow
GG.outputPass().tonemap( OutputPass.TONEMAP_LINEAR );

// sRGB hex -> linear (same as util.ck, repeated so this file runs alone)
fun vec3 hex( int h )
{
    return @( Math.pow( ((h >> 16) & 255) / 255.0, 2.2 ),
              Math.pow( ((h >> 8) & 255) / 255.0, 2.2 ),
              Math.pow( (h & 255) / 255.0, 2.2 ) );
}
hex( 0xf2ebe3 ) => vec3 PAPER;
hex( 0x3a352f ) => vec3 INK;
hex( 0x8b8379 ) => vec3 PENCIL;
hex( 0xc8442f ) => vec3 SEAL;
GG.scene().backgroundColor( PAPER );

me.dir() + "../fonts/ShipporiMincho-Regular.ttf" => string FONT;
1 => int seedN;
0.012 => float J;                            // how much a line wobbles

// --- a few drawing tools ------------------------------------------------------------
// a sketched line: slightly wobbly, so it reads as a sketch and not a diagram
fun GLines line( vec2 pts[], float w, vec3 c )
{
    GLines l --> GG.scene();
    vec2 q[pts.size()];
    for( 0 => int i; i < pts.size(); i++ )
        pts[i] + @( J * Math.sin( i * 2.3 + seedN ), J * Math.cos( i * 1.7 + seedN ) ) => q[i];
    seedN++;
    l.positions( q ); l.width( w ); l.color( c );
    return l;
}
fun GLines seg( vec2 a, vec2 b, float w, vec3 c )
{
    vec2 p[8];
    for( 0 => int i; i < 8; i++ ) a + (b - a) * (i / 7.0) => p[i];
    return line( p, w, c );
}
// a curve through 3 points (quadratic bezier)
fun GLines curve( vec2 a, vec2 m, vec2 b, float w, vec3 c )
{
    vec2 p[16];
    for( 0 => int i; i < 16; i++ )
    {
        i / 15.0 => float t;
        a * ((1 - t) * (1 - t)) + m * (2 * (1 - t) * t) + b * (t * t) => p[i];
    }
    return line( p, w, c );
}
fun GLines ring( vec2 c, float rx, float ry, float w, vec3 col )
{
    vec2 p[33];
    for( 0 => int i; i < 33; i++ ) c + @( rx * Math.cos( i * 2 * pi / 32 ), ry * Math.sin( i * 2 * pi / 32 ) ) => p[i];
    return line( p, w, col );
}
fun void box( vec2 lo, vec2 hi, float w, vec3 c )
{
    line( [ lo, @(hi.x, lo.y), hi, @(lo.x, hi.y), lo ], w, c );
}
fun void arrow( vec2 a, vec2 b, vec3 c )
{
    0.003 => J;
    seg( a, b, 0.025, c );
    (b - a) => vec2 d; Math.sqrt( d.x * d.x + d.y * d.y ) => float n; d / n => d;
    @( -d.y, d.x ) => vec2 nn;
    seg( b, b - d * 0.22 + nn * 0.12, 0.025, c );
    seg( b, b - d * 0.22 - nn * 0.12, 0.025, c );
    0.012 => J;
}
// a flower head in outline: k petals, the k-th one shorter (petal k = partial k)
fun void flower( vec2 c, float r, int k, vec3 col )
{
    0.004 => J;                             // petals are small: barely any wobble
    for( 0 => int i; i < k; i++ )
    {
        i * 2 * pi / k + 0.3 => float a;
        r * (1.0 - 0.07 * i) => float len;
        // one closed petal: out along one edge, back along the other
        vec2 p[25];
        for( 0 => int j; j < 25; j++ )
        {
            (j <= 12 ? j / 12.0 : (24 - j) / 12.0) => float t;
            (j <= 12 ? 1.0 : -1.0) * Math.sin( t * pi ) * len * 0.26 => float wdt;
            r * 0.14 + t * (len - r * 0.14) => float along;
            c + @( Math.cos( a ) * along - Math.sin( a ) * wdt, Math.sin( a ) * along + Math.cos( a ) * wdt ) => p[j];
        }
        line( p, 0.016, col );
    }
    ring( c, r * 0.13, r * 0.13, 0.016, col );
    0.012 => J;
}
fun void stem( vec2 top, vec2 base, float bend, vec3 col )
{
    curve( base, (top + base) * 0.5 + @( bend, 0 ), top, 0.02, col );
}
fun GText note( string s, vec2 p, float size, vec3 c )
{
    GText t --> GG.scene();
    t.font( FONT ); t.text( s ); t.sca( size ); t.color( c );
    t.controlPoints( @(0, 0.5) );           // left-aligned at p
    t.pos( @(p.x, p.y, 0.1) );
    return t;
}
fun void title( string s, string sub )
{
    note( s, @(-7.4, 4.3), 0.42, INK );
    note( sub, @(-7.4, 3.75), 0.24, PENCIL );
}
// the river: a few loose wavy lines
fun void river( float y, float x0, float x1 )
{
    for( 0 => int r; r < 3; r++ )
    {
        vec2 p[30];
        for( 0 => int i; i < 30; i++ )
        {
            x0 + (x1 - x0) * i / 29.0 => float x;
            @( x, y - r * 0.22 + 0.05 * Math.sin( x * 3.1 + r ) ) => p[i];
        }
        line( p, 0.015, PENCIL );
    }
}

// --- a: meadow -> bouquet ---------------------------------------------------------------
fun void sketchA()
{
    title( "a  meadow → bouquet", "every flower is one tone. every petal is one partial." );
    // the meadow, heads at the height of their pitch
    [ -0.6, 0.9, -0.1, 1.6, 0.3, -0.9, 1.1 ] @=> float hy[];
    for( 0 => int i; i < hy.size(); i++ )
    {
        -6.6 + i * 0.75 => float x;
        stem( @(x, hy[i]), @(x + 0.1, -2.6), 0.15 * Math.sin( i * 1.9 ), PENCIL );
        flower( @(x, hy[i]), 0.42, 5 + i % 3, INK );
    }
    seg( @(-7.2, -2.6), @(-1.6, -2.6), 0.02, PENCIL );
    note( "height = pitch", @(-7.0, 2.6), 0.22, PENCIL );
    arrow( @(-7.35, -1.9), @(-7.35, 2.0), PENCIL );

    // carried to the alcove
    curve( @(-2.0, 1.9), @(-0.4, 3.0), @(1.2, 1.9), 0.02, PENCIL );
    arrow( @(1.05, 2.05), @(1.25, 1.85), PENCIL );
    note( "pick, carry", @(-1.5, 3.05), 0.22, PENCIL );

    // the alcove with a vase of three
    box( @(1.4, -2.6), @(6.8, 3.2), 0.02, INK );
    curve( @(3.6, -2.6), @(3.2, -1.6), @(3.7, -1.0), 0.02, INK );
    curve( @(4.6, -2.6), @(5.0, -1.6), @(4.5, -1.0), 0.02, INK );
    seg( @(3.7, -1.0), @(4.5, -1.0), 0.02, INK );
    [ @(2.8, 0.2), @(4.1, 1.5), @(5.5, 0.7) ] @=> vec2 heads[];
    for( 0 => int i; i < 3; i++ )
    {
        stem( heads[i], @(4.1, -1.0), 0.2 * (i - 1), PENCIL );
        flower( heads[i], 0.55, 5 + i, INK );
    }
    // a thread where two partials coincide; flicker marks where two beat
    curve( heads[0] + @(0.45, 0.2), @(3.4, 1.4), heads[1] + @(-0.45, -0.1), 0.03, SEAL );
    note( "same partial = a thread", @(1.7, 2.75), 0.2, SEAL );
    for( 0 => int i; i < 3; i++ )
        seg( heads[2] + @(0.55 + 0.12 * i, 0.35 + 0.1 * i), heads[2] + @(0.72 + 0.12 * i, 0.5 + 0.1 * i), 0.02, SEAL );
    note( "a few Hz apart = flicker", @(4.9, -0.2), 0.2, SEAL );
    note( "(you hear the same beat)", @(4.9, -0.5), 0.18, PENCIL );

    // and the river
    river( -3.4, -7.4, 7.4 );
    note( "still? let it go down the river. its partials come back as fireflies.", @(-7.0, -4.35), 0.22, PENCIL );
}

// --- b: the single vase -------------------------------------------------------------
fun void sketchB()
{
    title( "b  the single vase", "no meadow. one alcove, three stems." );
    box( @(-3.6, -3.6), @(3.6, 3.4), 0.02, INK );
    curve( @(-0.7, -3.6), @(-1.1, -2.6), @(-0.4, -2.1), 0.02, INK );
    curve( @(0.7, -3.6), @(1.1, -2.6), @(0.4, -2.1), 0.02, INK );
    seg( @(-0.4, -2.1), @(0.4, -2.1), 0.02, INK );
    // heaven, human, earth (天 人 地): the ikebana triangle
    [ @(0.3, 2.6), @(-1.9, 0.9), @(2.0, -0.6) ] @=> vec2 tips[];
    [ "天 heaven", "人 human", "地 earth" ] @=> string names[];
    [ 0.5, -0.6, 0.4 ] @=> float bends[];
    for( 0 => int i; i < 3; i++ )
    {
        stem( tips[i], @(0, -2.1), bends[i], INK );
        flower( tips[i], 0.4, 5, INK );
    }
    note( names[0], @(0.9, 2.75), 0.22, PENCIL );
    note( names[1], @(-1.35, 1.25), 0.22, PENCIL );
    note( names[2], @(2.55, -0.15), 0.22, PENCIL );
    // bending a stem retunes it
    curve( @(-2.4, 0.0), @(-2.9, 0.9), @(-2.4, 1.9), 0.025, SEAL );
    arrow( @(-2.5, 1.7), @(-2.4, 1.95), SEAL );
    note( "bend = tune, very slowly", @(4.0, 1.2), 0.22, SEAL );
    note( "ends when it has been", @(4.0, 0.4), 0.22, PENCIL );
    note( "still for a minute", @(4.0, 0.05), 0.22, PENCIL );
    note( "(almost a meditation timer)", @(4.0, -0.6), 0.18, PENCIL );
}

// --- c: pressed-flower journal --------------------------------------------------------
fun void sketchC()
{
    title( "c  pressed-flower journal", "press a bouquet between pages. its chord is kept." );
    box( @(-6.0, -3.4), @(-0.1, 2.9), 0.02, INK );
    box( @(0.1, -3.4), @(6.0, 2.9), 0.02, INK );
    seg( @(0, -3.5), @(0, 3.0), 0.03, INK );
    // left page: a flattened bouquet
    flower( @(-3.6, 0.9), 0.75, 6, INK );
    flower( @(-2.2, -0.4), 0.6, 5, INK );
    flower( @(-4.3, -1.2), 0.5, 7, INK );
    stem( @(-3.6, 0.9), @(-3.0, -2.9), 0.3, PENCIL );
    stem( @(-2.2, -0.4), @(-3.0, -2.9), -0.2, PENCIL );
    stem( @(-4.3, -1.2), @(-3.0, -2.9), 0.1, PENCIL );
    note( "12/1  G  D  A", @(-5.6, 2.4), 0.22, PENCIL );
    // right page: the chord written down
    for( 0 => int i; i < 5; i++ ) seg( @(0.8, 1.2 - i * 0.28), @(5.4, 1.2 - i * 0.28), 0.012, PENCIL );
    0.002 => J;
    ring( @(2.0, -0.08), 0.13, 0.1, 0.02, INK );
    ring( @(2.0, 0.34), 0.13, 0.1, 0.02, INK );
    ring( @(2.0, 0.76), 0.13, 0.1, 0.02, INK );
    0.012 => J;
    note( "G  D  A, each 3:2 above the last", @(2.45, 1.55), 0.2, PENCIL );
    note( "a diary of chords", @(0.8, -1.2), 0.22, PENCIL );
    // flipping pages replays them: the danger
    curve( @(4.2, -2.3), @(5.4, -1.4), @(5.8, -2.6), 0.025, SEAL );
    arrow( @(5.75, -2.4), @(5.8, -2.65), SEAL );
    note( "flip = replay ... that's a sequencer.", @(0.8, -2.0), 0.2, SEAL );
    note( "keep only the pressing (keepsakes)", @(0.8, -2.4), 0.2, PENCIL );
}

if( which == "b" ) sketchB();
else if( which == "c" ) sketchC();
else sketchA();

// --- save one picture and quit ------------------------------------------------------------
repeat( 3 ) GG.nextFrame() => now;
OutputPass cap; GG.outputPass() --> cap;
cap.input( GG.bloomPass().colorOutput() );
cap.tonemap( OutputPass.TONEMAP_LINEAR );
GWindow.framebufferSize() => vec2 fb;
TextureDesc d; fb.x $ int => d.width; fb.y $ int => d.height; 0 => d.mips;
Texture tex( d ); cap.colorOutput( tex );
repeat( 3 ) GG.nextFrame() => now;
me.dir() + which + ".png" => string out;
tex.save( out );
repeat( 3 ) GG.nextFrame() => now;
<<< "[sketch] saved", out >>>;
