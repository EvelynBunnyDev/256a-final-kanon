//-----------------------------------------------------------------------------
// name: sketches.ck
// desc: milestone 0 for 花音 kanon: the three ideas, sketched in chugl
//       as quick line drawings (ink on washi, one vermilion accent).
//         a  meadow -> bouquet   (the one that got built)
//         b  the single vase     (three stems, tune by bending)
//         c  pressed-flower journal
//       each run draws one sketch, saves sketches/<x>.png and quits.
//       the file runs on its own (no util.ck), so the few helpers it
//       needs are repeated here.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: (from code/)  chuck sketches/sketches.ck:a   (or :b, :c)
//-----------------------------------------------------------------------------

// which sketch to draw: the first chuck argument (a, b or c), default a
"a" => string which;
if( me.args() > 0 ) me.arg( 0 ) => which;

GWindow.title( "花音 sketch " + which );
GWindow.windowed( 1280, 800 );
GG.camera().orthographic();
// orthographic: a flat page, no perspective. viewSize is the visible height
// in world units, so x follows from the 16:10 window.
GG.camera().viewSize( 10 );                 // y in [-5, 5], x in [-8, 8]
GG.bloom( true ); GG.bloomPass().threshold( 10.0 );   // on so the capture pass has an input; nothing is bright enough to glow
// linear tonemap: no filmic curve, so the paper and ink colors come out as picked
GG.outputPass().tonemap( OutputPass.TONEMAP_LINEAR );

// sRGB hex -> linear (same as util.ck, repeated so this file runs alone)
// each byte is scaled to 0..1 and raised to 2.2 to undo the display gamma;
// the output pass encodes back to sRGB, so the page shows the hex as written.
fun vec3 hex( int h )
{
    return @( Math.pow( ((h >> 16) & 255) / 255.0, 2.2 ),
              Math.pow( ((h >> 8) & 255) / 255.0, 2.2 ),
              Math.pow( (h & 255) / 255.0, 2.2 ) );
}
// the palette: warm washi paper, ink, a lighter pencil gray, and one seal red
hex( 0xf2ebe3 ) => vec3 PAPER;
hex( 0x3a352f ) => vec3 INK;
hex( 0x8b8379 ) => vec3 PENCIL;
hex( 0xc8442f ) => vec3 SEAL;
GG.scene().backgroundColor( PAPER );

me.dir() + "../fonts/ShipporiMincho-Regular.ttf" => string FONT;
// seedN changes after every line, so no two lines wobble the same way
1 => int seedN;
0.012 => float J;                            // how much a line wobbles (world units)

// --- a few drawing tools ------------------------------------------------------------
// a sketched line: slightly wobbly, so it reads as a sketch and not a diagram
// in:  pts = the points to join, w = line width, c = color
// out: the GLines, already in the scene
// the wobble is sin/cos of the point index, not random, so a sketch
// redraws the same way every run.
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
// a straight stroke from a to b. it is split into 8 points so the wobble
// in line() has something to bend: a 2-point line would stay ruler-straight.
fun GLines seg( vec2 a, vec2 b, float w, vec3 c )
{
    vec2 p[8];
    for( 0 => int i; i < 8; i++ ) a + (b - a) * (i / 7.0) => p[i];
    return line( p, w, c );
}
// a curve through 3 points (quadratic bezier)
// it starts at a, ends at b, and is pulled toward m (it does not pass
// through m). B(t) = (1-t)^2 a + 2(1-t)t m + t^2 b, sampled at 16 points.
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
// an ellipse centered at c with radii rx, ry. 32 segments; the 33rd point
// repeats the first so the outline closes.
fun GLines ring( vec2 c, float rx, float ry, float w, vec3 col )
{
    vec2 p[33];
    for( 0 => int i; i < 33; i++ ) c + @( rx * Math.cos( i * 2 * pi / 32 ), ry * Math.sin( i * 2 * pi / 32 ) ) => p[i];
    return line( p, w, col );
}
// a rectangle outline from corner lo to corner hi
fun void box( vec2 lo, vec2 hi, float w, vec3 c )
{
    line( [ lo, @(hi.x, lo.y), hi, @(lo.x, hi.y), lo ], w, c );
}
// an arrow from a to b: the shaft plus two barbs at b. drawn with almost
// no wobble (J is lowered, then restored) so the head stays crisp.
fun void arrow( vec2 a, vec2 b, vec3 c )
{
    0.003 => J;
    seg( a, b, 0.025, c );
    // d = unit direction of the arrow, nn = d turned 90 degrees.
    // each barb goes 0.22 back along d and 0.12 out to one side.
    (b - a) => vec2 d; Math.sqrt( d.x * d.x + d.y * d.y ) => float n; d / n => d;
    @( -d.y, d.x ) => vec2 nn;
    seg( b, b - d * 0.22 + nn * 0.12, 0.025, c );
    seg( b, b - d * 0.22 - nn * 0.12, 0.025, c );
    0.012 => J;
}
// a flower head in outline: k petals, the k-th one shorter (petal k = partial k)
// in:  c = center, r = radius (world units), k = petal count
// each petal is 7% shorter than the one before, the way higher partials
// are quieter in the real piece (petal length = amplitude).
fun void flower( vec2 c, float r, int k, vec3 col )
{
    0.004 => J;                             // petals are small: barely any wobble
    for( 0 => int i; i < k; i++ )
    {
        // petal angle: evenly spaced, turned 0.3 rad so no petal points straight right
        i * 2 * pi / k + 0.3 => float a;
        r * (1.0 - 0.07 * i) => float len;
        // one closed petal: out along one edge, back along the other
        // points 0..12 go out from the center, 12..24 come back. t runs
        // 0 -> 1 -> 0 along the petal; sin(t pi) makes it widest in the
        // middle and pointed at both ends; the sign picks the side.
        // the petal starts at 0.14 r so it clears the center ring.
        // (along, wdt) is then rotated by angle a about c.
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
// a stem from base up to the flower head at top. bend pushes the middle
// sideways (world units), so stems curve instead of standing like rulers.
fun void stem( vec2 top, vec2 base, float bend, vec3 col )
{
    curve( base, (top + base) * 0.5 + @( bend, 0 ), top, 0.02, col );
}
// a text note in Shippori Mincho at p, scaled to size (world units)
fun GText note( string s, vec2 p, float size, vec3 c )
{
    GText t --> GG.scene();
    t.font( FONT ); t.text( s ); t.sca( size ); t.color( c );
    t.controlPoints( @(0, 0.5) );           // left-aligned at p
    // z = 0.1 lifts the text just in front of the lines
    t.pos( @(p.x, p.y, 0.1) );
    return t;
}
// the sketch title and its one-line idea, top left
fun void title( string s, string sub )
{
    note( s, @(-7.4, 4.3), 0.42, INK );
    note( sub, @(-7.4, 3.75), 0.24, PENCIL );
}
// the river: a few loose wavy lines
// three lines 0.22 apart, starting at y and going down, from x0 to x1,
// each with a gentle sine ripple shifted a little per line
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
// the idea that became kanon: a meadow where height is pitch, flowers
// carried to an alcove vase, threads for shared partials, flicker for beats,
// and the river at the bottom.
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
// the quieter idea: one vase, three stems in the ikebana triangle, tuned by
// bending. it ends after a still minute.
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
// a book of pressed bouquets, each page keeping its chord. turning pages
// to replay chords would make it a sequencer, which kanon is not meant to be,
// so only the pressing survived (as keepsakes in kanon).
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
    // a five-line staff, then three note heads stacked on it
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
// to save the picture, a second output pass
// renders the same picture (taken from the bloom pass's output, which is why
// bloom is on above) into an offscreen texture at the framebuffer's size,
// and that texture is written to a png.
// first let a few frames render so the scene is fully built
repeat( 3 ) GG.nextFrame() => now;
OutputPass cap; GG.outputPass() --> cap;
cap.input( GG.bloomPass().colorOutput() );
cap.tonemap( OutputPass.TONEMAP_LINEAR );
GWindow.framebufferSize() => vec2 fb;
// no mipmaps: the texture is only saved, never sampled at a smaller size
TextureDesc d; fb.x $ int => d.width; fb.y $ int => d.height; 0 => d.mips;
Texture tex( d ); cap.colorOutput( tex );
// a few frames for the new pass to fill the texture before it is read
repeat( 3 ) GG.nextFrame() => now;
me.dir() + which + ".png" => string out;
tex.save( out );
// and a few more so the save finishes before the program ends
repeat( 3 ) GG.nextFrame() => now;
<<< "[sketch] saved", out >>>;
