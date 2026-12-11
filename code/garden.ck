//-----------------------------------------------------------------------------
// name: garden.ck
// desc: the places. everything you see that isn't a flower, and the two
//       managers that own flowers:
//
//   Paper      washi ground, sun/moon, the tokonoma alcove + vase, the river,
//              grass. reads Sky; never touches audio.
//   Particles  a pool of loose petals (scattering, letting go, the seasons)
//   Fireflies  at night: one firefly per partial you let go of today
//   Meadow     plots where flowers are born, hum, scatter, and regrow
//   Vase       the bouquet: pairwise acoustics between the flowers in it,
//              threads of light, beating, negotiation, stillness
//
//   the split matters: the meadow is a place you walk through (you hear the
//   flower nearest you), the vase is a place where flowers hear each other
//   (every partial of every flower is compared with every other one, each
//   frame). the flowers themselves live in flower.ck; this file only decides
//   where they are, how loud they are, and what they are related to.
//
//   units: positions and sizes are world units (the screen is about 2 * halfW
//   wide, ground at y = -2.7). pitches are midi (float, so they can sit
//   between keys). frequencies and beat rates are Hz. dt is seconds.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck. not run on its own
//-----------------------------------------------------------------------------

// the paper ------------------------------------------------------------------
// the static world drawn behind and around the flowers: background wash, the
// alcove with its pillar, plank and vase, the river with ink ripples, the
// grass, the sun or moon, and the ring that grows while you hold the vase.
// it only reads Sky (time of day, season, wind, stillness) and never makes
// sound, so the look of the room can change without touching the music.
// it also answers "where is this point?" questions for main.ck's input code.
public class Paper extends GGen
{
    Sky @ sky;
    8.0 => float halfW;        // half the visible width (world units); set by layout()
    -2.7 => float groundY;     // the meadow's ground line, where stems are rooted
    -3.6 => float riverTop;    // the river's surface; everything below it is water
    // alcove bounds (world units). left/right are filled in by layout() so the
    // alcove always hugs the right edge of the window.
    0.0 => float alcoveL; 0.0 => float alcoveR; 4.6 => float alcoveT; -3.35 => float alcoveB;
    // the vase's center x (set by layout) and the y of its mouth, where
    // arranged stems are rooted
    0.0 => float vaseX; -1.45 => float mouthY;

    // season colors of the paper (day), and night
    // indexed by sky.season: 0 spring, 1 summer, 2 autumn, 3 winter
    [ 0xf2ebe3, 0xeef0e4, 0xf1e6d3, 0xe9edf0 ] @=> int DAYCOL[];
    [ 0x6f7a5a, 0x5f7a4c, 0x8a7550, 0x8f9aa0 ] @=> int GRASSCOL[];

    FlatMaterial alcoveM; GMesh @ alcove;
    FlatMaterial pillarM; GMesh @ pillar;
    FlatMaterial plankM; GMesh @ plank;
    FlatMaterial vaseM; GMesh @ vase; FlatMaterial glazeM; GMesh @ glaze;
    FlatMaterial riverM; GMesh @ river;
    FlatMaterial earthM; GMesh @ earth;
    FlatMaterial sunM; GMesh @ sun;
    // 7 ripple strokes, each a 12 point line. rippleX is each stroke's
    // position across the river as a fraction of the width (0..1, wraps).
    // rpts is scratch space reused for every stroke.
    GLines ripple[7]; float rippleX[7]; vec2 rpts[12];
    120 => int NB;             // number of grass blades
    // bladeSeed gives each blade its own height, lean and sway phase.
    // bladeX is its x position (world units), set by layout().
    GMesh @ blade[120]; FlatMaterial bladeM; float bladeSeed[120]; float bladeX[120];
    // holdAmt (0..1) is written by main.ck: how far along you are in holding
    // the vase to let the bouquet go. it grows the ring and fades it in.
    FlatMaterial holdM; GMesh @ holdRing; 0.0 => float holdAmt;
    vec3 bg;                   // this frame's background color (also copied to sky.bg)

    // builds every mesh once. s: the shared Sky. no return value.
    // positions are left for layout(), since they depend on the window's width.
    fun void setup( Sky s )
    {
        s @=> sky;
        Mk.rect( this, 1, 1, alcoveM ) @=> alcove;
        Mk.rect( this, 1, 1, pillarM ) @=> pillar;
        Mk.rect( this, 1, 1, plankM ) @=> plank;
        Mk.rect( this, 1, 1, earthM ) @=> earth;
        Mk.rect( this, 1, 1, riverM ) @=> river;
        // the vase: a tall, narrow-necked tsubo
        // outline in local units, with y = 0 at the mouth and the base 1.72 below
        [ @(-0.16, 0.0), @(0.16, 0.0), @(0.2, -0.12), @(0.42, -0.55), @(0.5, -1.0), @(0.44, -1.45), @(0.3, -1.72),
          @(-0.3, -1.72), @(-0.44, -1.45), @(-0.5, -1.0), @(-0.42, -0.55), @(-0.2, -0.12) ] @=> vec2 vp[];
        Mk.poly( this, vp, vaseM ) @=> vase;
        // a thin highlight down the right shoulder, so the vase reads as glazed
        [ @(0.3, -0.62), @(0.36, -0.64), @(0.42, -1.05), @(0.37, -1.35), @(0.33, -1.33), @(0.37, -1.02) ] @=> vec2 gp[];
        Mk.poly( vase, gp, glazeM ) @=> glaze; glaze.posZ( 0.01 );
        CircleGeometry cg; cg.build( 1, 64, 0, 2 * pi );
        new GMesh( cg, sunM ) @=> sun; sun --> this;
        holdM.transparent( 1 );
        CircleGeometry ring; ring.build( 1, 64, 0, 2 * pi );
        // the hold ring starts at scale 0; draw() sizes it from holdAmt
        new GMesh( ring, holdM ) @=> holdRing; holdRing --> this; holdRing.sca( 0 );
        for( 0 => int i; i < 7; i++ ) { ripple[i] --> this; ripple[i].width( 0.018 ); Rnd.f( 0, 1 ) => rippleX[i]; }
        // one blade: a thin triangle, 0.036 wide at the root, 1 tall.
        // all 120 blades share this geometry and one material.
        [ @(-0.018, 0.0), @(0.018, 0.0), @(0.0, 1.0) ] @=> vec2 bp[];
        PolygonGeometry bg2; bg2.build( bp );
        for( 0 => int i; i < NB; i++ )
        {
            new GMesh( bg2, bladeM ) @=> blade[i]; blade[i] --> this;
            Rnd.f( 0, 100 ) => bladeSeed[i];
        }
        // z layers: paper 0 < alcove/river .. < grass .. < flowers (0.1+) < text
        alcove.posZ( -0.5 ); pillar.posZ( -0.45 ); earth.posZ( -0.48 ); river.posZ( -0.46 );
        plank.posZ( -0.4 ); vase.posZ( 0.09 ); sun.posZ( -0.49 ); holdRing.posZ( 0.08 );
    }

    // places everything for a window whose half width is hw (world units).
    // called at start and again when the window's aspect changes. the alcove
    // is a fixed 4.9 wide against the right edge; the meadow gets the rest.
    fun void layout( float hw )
    {
        hw => halfW;
        halfW - 4.9 => alcoveL; halfW - 0.35 => alcoveR;
        (alcoveL + alcoveR) / 2 => vaseX;
        alcove.pos( @((alcoveL + alcoveR) / 2, (alcoveT + alcoveB) / 2, -0.5) );
        alcove.sca( @(alcoveR - alcoveL, alcoveT - alcoveB, 1) );
        pillar.pos( @(alcoveL - 0.06, 0.6, -0.45) ); pillar.sca( @(0.12, 10.4, 1) );
        plank.pos( @(vaseX, alcoveB + 0.06, -0.4) ); plank.sca( @(alcoveR - alcoveL, 0.14, 1) );
        vase.pos( @(vaseX, mouthY, 0.09) );
        // the earth strip runs from the left edge to the alcove, under the grass
        earth.pos( @((-halfW + alcoveL) / 2, groundY - 0.45, -0.48) ); earth.sca( @(alcoveL + halfW, 0.9, 1) );
        // the river spans the full width, from riverTop down to y = -5.2
        river.pos( @(0, (riverTop - 5.2) / 2, -0.46) ); river.sca( @(2 * halfW + 0.2, riverTop + 5.2, 1) );
        // blades evenly spaced across the meadow, each nudged by up to +-0.4 of
        // a slot. Rnd.hash( i ) is deterministic, so a relayout doesn't reshuffle them.
        for( 0 => int i; i < NB; i++ )
            -halfW + 0.15 + (alcoveL - 0.25 + halfW) * (i + 0.8 * Rnd.hash( i ) - 0.4) / NB => bladeX[i];
    }

    // hit tests for input, all in world units. each returns 1 or 0.
    // inAlcove allows 0.2 below the alcove's floor, so a drop near the plank still counts.
    fun int inAlcove( vec2 p ) { return p.x > alcoveL && p.x < alcoveR && p.y > alcoveB - 0.2 && p.y < alcoveT; }
    fun int inRiver( vec2 p ) { return p.y < riverTop; }
    // the vase body: 0.5 either side of center, from the mouth down 1.75
    fun int onVase( vec2 p ) { return Math.fabs( p.x - vaseX ) < 0.5 && p.y < mouthY && p.y > mouthY - 1.75; }
    // the meadow's left and right edges, with a margin so flowers don't touch
    // the window's edge or the alcove's pillar
    fun float meadowL() { return -halfW + 0.7; }
    fun float meadowR() { return alcoveL - 0.6; }

    // per frame: recolors everything from the sky and animates the ripples,
    // grass, sun and hold ring. dt: seconds since the last frame.
    fun void draw( float dt )
    {
        sky.night => float n;      // 0 day .. 1 night, used as the mix for every night color
        Col.hex( DAYCOL[sky.season] ) => vec3 dayC;
        // before first light the paper is a cool grey; dawn warms it to the season's color
        Col.mix( Col.hex( 0xb9c2cc ), dayC, sky.dawn ) => vec3 lit;
        Col.mix( lit, Col.hex( 0x0d1222 ), n ) => bg;
        // morning glory: the room empties toward plain paper
        Col.mix( bg, Col.mix( Col.hex( 0xf4efe6 ), Col.hex( 0x0a0d18 ), n ), sky.empty * 0.6 ) => bg;
        GG.scene().backgroundColor( bg );
        // other classes read sky.bg to blend their own colors toward the paper
        bg => sky.bg;

        // each surface has a day color and a night color, mixed by n
        alcoveM.color( Col.mix( bg * 0.93, Col.hex( 0x121829 ), n * 0.9 ) );
        pillarM.color( Col.mix( Col.hex( 0x6b5a48 ), Col.hex( 0x1b2032 ), n ) );
        plankM.color( Col.mix( Col.hex( 0x4a3c2f ), Col.hex( 0x151a2a ), n ) );
        vaseM.color( Col.mix( Col.hex( 0x2a2c31 ), Col.hex( 0x06080f ), n ) );
        glazeM.color( Col.mix( Col.hex( 0x5b6170 ), Col.hex( 0x2a3450 ), n ) );
        // the earth fades into the paper as the room empties
        earthM.color( Col.mix( Col.mix( bg * 0.95, bg, sky.empty ), Col.hex( 0x0b0f1c ), n ) );
        riverM.color( Col.mix( Col.hex( 0xd5dad8 ) * (0.96 + 0.04 * sky.dawn), Col.hex( 0x111a2e ), n ) );

        // sun by day (a vermilion seal), moon at night
        // it rises with dawn and sinks 1.2 as night comes; the moon is a little larger
        -halfW + 1.6 => float sx;
        sun.pos( @(sx, 3.4 + 0.8 * sky.dawn - 1.2 * n, -0.49) );
        sun.sca( 0.42 + 0.06 * n );
        sunM.color( Col.mix( Col.hex( 0xc8442f ), Col.hex( 0xe9e4d6 ) * 1.3, n ) );

        // river ripples: ink strokes drifting right, faster with wind
        // speed is 0.03..0.08 of the width per second, cut to a fifth in
        // stillness. strokes wrap from 1.15 back to -0.15 so they enter and
        // leave off screen.
        for( 0 => int i; i < 7; i++ )
        {
            rippleX[i] + dt * (0.03 + 0.05 * sky.wind) * (1 - 0.8 * sky.still) => rippleX[i];
            if( rippleX[i] > 1.15 ) { -0.15 => rippleX[i]; }
            -halfW + rippleX[i] * 2 * halfW => float x0;
            // four rows below the surface, 0.33 apart
            riverTop - 0.25 - (i % 4) * 0.33 => float y0;
            // a 1.32 long stroke with a small travelling sine wave on it
            for( 0 => int j; j < 12; j++ )
                @( x0 + j * 0.12, y0 + 0.025 * Math.sin( j * 0.9 + sky.t * 1.3 + i ) ) => rpts[j];
            ripple[i].positions( rpts );
            ripple[i].color( Col.mix( Col.hex( 0x9aa5a8 ), Col.hex( 0x2c3a5c ), n ) );
        }

        // grass: sways with the wind, holds perfectly still in stillness
        bladeM.color( Col.mix( Col.hex( GRASSCOL[sky.season] ), Col.hex( 0x1c2438 ), n ) );
        for( 0 => int i; i < NB; i++ )
        {
            bladeSeed[i] => float s;
            // height 0.25..0.8 world units, fixed per blade
            0.25 + 0.55 * (0.5 + 0.5 * Math.sin( s * 3.7 )) => float h;
            // roots sit a little above or below the ground line, and the tiny
            // z step per blade keeps overlapping blades from z-fighting
            blade[i].pos( @(bladeX[i], groundY - 0.05 - 0.25 * Math.sin( s ), -0.3 + 0.001 * i) );
            // the grass shrinks to a fifth of its height as the room empties
            blade[i].sca( @(1, h * (1 - 0.8 * sky.empty), 1) );
            // sway angle (radians): amplitude grows with wind and goes to zero
            // when sky.still reaches 1. the wobble runs faster in wind. the
            // constant 0.1 * sin( s ) is each blade's resting lean, so the
            // grass never looks combed even when it is still.
            (0.06 + 0.4 * sky.wind) * (1 - sky.still) * Ease.wobble( sky.t * (0.8 + sky.wind), s ) + 0.1 * Math.sin( s ) => float a;
            blade[i].rotZ( -a );
        }

        // letting-go ring around the vase while you hold it
        // radius 0.7 grows to 1.2 and alpha rises to 0.25 as holdAmt goes 0..1
        holdRing.pos( @(vaseX, mouthY - 0.85, 0.08) );
        holdRing.sca( 0.7 + 0.5 * holdAmt );
        holdM.color( Col.mix( Col.hex( 0xc8442f ), Col.hex( 0xffd9a0 ), n ) );
        holdM.alpha( 0.25 * holdAmt );
    }
}

// loose petals ---------------------------------------------------------------------
// a fixed pool of 160 petal meshes, reused round robin. petals come from
// flowers scattering in the meadow, from a bouquet let go into the river, and
// from the seasons (snow, autumn leaves). a fixed pool means no allocation
// while playing: when the pool is full the oldest petal is simply reused.
// each petal has a mode that decides how it moves.
public class Particles extends GGen
{
    160 => int N;
    GMesh @ m[160]; FlatMaterial mt[160];
    // per petal: position and velocity (world units, units per second),
    // seconds of life left, the life it started with, spin angle (radians)
    // and spin rate (radians per second)
    vec2 p[160]; vec2 v[160]; float life[160]; float maxLife[160]; float ang[160]; float rv[160];
    // size (world units), color, motion mode, and starting alpha
    float size[160]; vec3 col[160]; int mode[160]; float a0[160];
    0 => int next;             // the next pool slot to hand out (wraps around)
    Sky @ sky; Paper @ paper;
    // motion modes. DRIFT: blown by the wind. RIVER: falls to the water and
    // floats downstream. SNOW: falls straight, swaying. LEAF: falls and drifts right.
    0 => static int DRIFT; 1 => static int RIVER; 2 => static int SNOW; 3 => static int LEAF;

    // builds the pool. s: sky, pa: paper (for the river line), g: the petal
    // geometry shared by all 160 meshes. every petal starts hidden and dead.
    fun void setup( Sky s, Paper pa, Geometry g )
    {
        s @=> sky; pa @=> paper;
        for( 0 => int i; i < N; i++ )
        {
            mt[i].transparent( 1 ); mt[i].alpha( 0 );
            new GMesh( g, mt[i] ) @=> m[i]; m[i] --> this; m[i].sca( 0 );
            0 => life[i];
        }
    }
    // releases one petal. pos, vel: world units and units per second. c: color.
    // sz: size in world units. lifeS: seconds it lives. md: one of the modes.
    // takes the next slot even if that petal is still alive, so the newest
    // petals always appear.
    fun void spawn( vec2 pos, vec2 vel, vec3 c, float sz, float lifeS, int md )
    {
        next => int i; (next + 1) % N => next;
        pos => p[i]; vel => v[i]; c => col[i]; sz => size[i];
        lifeS => life[i]; lifeS => maxLife[i]; md => mode[i];
        // a random starting angle and spin, so a handful of petals don't look stamped
        Rnd.f( 0, 2 * pi ) => ang[i]; Rnd.f( -2, 2 ) => rv[i];
        0.85 => a0[i];
    }
    // per frame: ages, moves and draws every live petal. dt: seconds.
    // each mode pulls the velocity toward a target velocity, which reads as
    // drag: a petal eases into its drift instead of snapping to it.
    fun void draw( float dt )
    {
        for( 0 => int i; i < N; i++ )
        {
            if( life[i] <= 0 ) continue;
            life[i] - dt => life[i];
            if( life[i] <= 0 ) { m[i].sca( 0 ); continue; }
            mode[i] => int md;
            if( md == DRIFT )
            {
                // carried by the wind, slowly falling
                // target velocity: rightward 0.15..0.69 with wind, falling about 0.31
                v[i] + @( (0.25 + 0.9 * sky.wind) * 0.6 - v[i].x * 0.8, -0.25 - v[i].y * 0.8 ) * dt => v[i];
            }
            else if( md == RIVER )
            {
                // fall to the water, then float downstream
                // above the water (0.6 over the surface): gravity, and the sideways motion dies out
                if( p[i].y > paper.riverTop - 0.6 ) v[i] + @( -v[i].x * 0.6, -1.3 ) * dt => v[i];
                else
                {
                    // in the water: ease toward a current of 0.35..0.75 to the
                    // right (each petal its own speed), and stop most of the spin
                    @( 0.55 + 0.2 * Math.sin( i ), 0.0 ) => vec2 flow;
                    v[i] + ((flow - v[i]) * 1.5) * dt => v[i];
                    // don't sink more than 1.2 below the surface: bob back up
                    if( p[i].y < paper.riverTop - 1.2 ) @( v[i].x, 0.1 ) => v[i];
                    0.4 * rv[i] => rv[i];
                }
            }
            // snow: falls at 0.4, swaying side to side, each flake out of phase
            else if( md == SNOW ) v[i] + @( 0.2 * Math.sin( sky.t + i ) - v[i].x, -0.4 - v[i].y ) * dt => v[i];
            // leaves: fall faster than snow, drifting right and fluttering
            else if( md == LEAF ) v[i] + @( 0.4 + 0.3 * Math.sin( sky.t * 2 + i ) - v[i].x, -0.6 - v[i].y ) * dt => v[i];
            p[i] + v[i] * dt => p[i];
            ang[i] + rv[i] * dt => ang[i];
            // fade out over the last 1.5 seconds (or the whole life, if shorter)
            Ease.clamp( life[i] / Math.min( 1.5, maxLife[i] ), 0, 1 ) => float fade;
            // z 0.6 puts petals in front of the flowers; the tiny step per slot avoids z-fighting
            m[i].pos( @(p[i].x, p[i].y, 0.6 + 0.0001 * i) );
            m[i].rotZ( ang[i] );
            // snow is round; everything else is a long petal, 0.45 as wide as it is long
            m[i].sca( @(size[i], size[i] * (md == SNOW ? 1.0 : 0.45), 1) );
            // brighter at night, so petals glow against the dark paper
            mt[i].color( col[i] * (1 + sky.night * 1.5) );
            mt[i].alpha( a0[i] * fade );
        }
    }
}

// at night: one firefly per partial you let go of today -----------------------
// when you let a bouquet go, each partial's frequency and color is kept. at
// dusk they come back as fireflies, and each blink plays that same partial as
// a short grain. so the night replays the day's sounds, one at a time.
public class Fireflies extends GGen
{
    48 => int N;               // at most 48 fireflies on screen
    GMesh @ m[48]; FlatMaterial mt[48];
    // per firefly: its partial's frequency (Hz), an unused amp slot, color,
    // position (world units), wander seed, seconds until the next blink, and
    // the blink's brightness (1 at the flash, easing back to 0)
    float hz[48]; float amp[48]; vec3 col[48]; vec2 p[48]; float seed[48]; float nextBlink[48]; float blink[48];
    0 => int count;            // fireflies awake tonight
    Sky @ sky; Mixer @ mix; Paper @ paper;
    // everything released today, waiting for dark
    // grows without limit during the day; wake() samples it down to N
    float keepHz[0]; vec3 keepCol[0];

    // builds the 48 meshes, hidden. s: sky, mx: the mixer that plays grains,
    // pa: paper (for the scene bounds), g: the shared firefly geometry.
    fun void setup( Sky s, Mixer mx, Paper pa, Geometry g )
    {
        s @=> sky; mx @=> mix; pa @=> paper;
        for( 0 => int i; i < N; i++ )
        {
            mt[i].transparent( 1 ); mt[i].alpha( 0 );
            new GMesh( g, mt[i] ) @=> m[i]; m[i] --> this; m[i].sca( 0 );
        }
    }
    // keeps one released partial: f in Hz, c its color. called once per partial.
    fun void remember( float f, vec3 c ) { keepHz << f; keepCol << c; }
    // dusk: the released partials come back as light
    // wakes up to N fireflies at random spots over the meadow and alcove,
    // each with a random first blink 0.5..4 seconds away.
    fun void wake()
    {
        Math.min( N, keepHz.size() ) $ int => count;
        for( 0 => int i; i < count; i++ )
        {
            // spread over everything we kept, not just the first 48
            (i * keepHz.size() / count) $ int => int j;
            keepHz[j] => hz[i]; keepCol[j] => col[i];
            Rnd.f( 0, 100 ) => seed[i];
            @( Rnd.f( paper.meadowL(), paper.alcoveR ), Rnd.f( paper.groundY, 3.5 ) ) => p[i];
            Rnd.f( 0.5, 4 ) => nextBlink[i];
            0 => blink[i];
        }
    }
    // morning: hides every firefly and forgets the day, so tomorrow starts empty
    fun void sleep() { 0 => count; keepHz.clear(); keepCol.clear(); for( 0 => int i; i < N; i++ ) m[i].sca( 0 ); }
    // per frame: wanders, blinks and draws the awake fireflies. dt: seconds.
    fun void draw( float dt )
    {
        for( 0 => int i; i < count; i++ )
        {
            seed[i] => float s;
            // a slow smooth wander: wobble is roughly -1..1, so at most about
            // 0.35 units/s sideways and 0.25 up or down. two different rates
            // keep the path from looking like a circle.
            p[i] + @( Ease.wobble( sky.t * 0.4, s ) * 0.35, Ease.wobble( sky.t * 0.33, s + 9 ) * 0.25 ) * dt => p[i];
            nextBlink[i] - dt => nextBlink[i];
            // only blink once it is properly dark (night past 0.8)
            if( nextBlink[i] <= 0 && sky.night > 0.8 )
            {
                1.0 => blink[i];
                Rnd.f( 2.5, 7 ) => nextBlink[i];
                // the light and the sound are the same event
                // a quiet 700 ms grain at the kept frequency, panned by x
                spork ~ mix.grain( hz[i], 0.035, 700::ms, Ease.clamp( p[i].x / paper.halfW, -1, 1 ), 0.8 );
            }
            // the flash decays at rate 1.4 per second (about 0.7 s to fall to a third)
            Ease.toward( blink[i], 0, 1.4, dt ) => blink[i];
            m[i].pos( @(p[i].x, p[i].y, 0.7) );
            m[i].sca( 0.035 + 0.05 * blink[i] );
            // a dim glow between blinks, up to 4.6x brighter at the flash
            mt[i].color( col[i] * (0.6 + 4.0 * blink[i]) );
            mt[i].alpha( sky.night * (0.35 + 0.65 * blink[i]) );
        }
    }
}

// the meadow -------------------------------------------------------------------------
// owns the 11 plots where flowers grow. it chooses each new flower's pitch
// (from the season's scale) and species, ages flowers until they scatter,
// regrows empty plots, and mixes the meadow so you mostly hear the flowers
// near the pointer. flowers themselves come from a shared pool (fl), which
// the vase also uses; a plot only stores the index of its flower.
public class Meadow
{
    11 => int NP;              // number of plots
    // per plot: index of its flower in fl (-1 if empty), x position (world
    // units), and seconds until an empty plot sows a new flower
    int plotF[11]; float plotX[11]; float regrow[11];
    Flower @ fl[];             // the shared flower pool
    Acoustics @ ac; Sky @ sky; Paper @ paper; Particles @ parts;
    -1 => int hovered;         // pool index of the flower under the pointer, or -1
    0 => int sawScatter;       // the teamLab nod: you watched one go and come back
    0.0 => float density;      // 0..1, for the opening
                               // (empty plots only regrow once it passes 0.5)

    // the meadow's scale, by season (midi)
    //   spring  G lydian    (the raised 4th: C#)
    //   summer  C major pentatonic
    //   autumn  D dorian
    //   winter  a just-intonation drone: C, G, D and their octaves, tuned pure
    // every scale stays within G3..G5 (55..79), so new flowers fit the screen
    [ [55, 57, 59, 61, 62, 64, 66, 67, 69, 71, 73, 74, 76, 78],
      [55, 57, 60, 62, 64, 67, 69, 72, 74, 76, 79],
      [57, 59, 60, 62, 64, 65, 67, 69, 71, 72, 74, 76, 77],
      [55, 60, 62, 67, 72, 74, 79] ] @=> int SCALE[][];

    // stores references. f: the flower pool, a: species data, s: sky,
    // p: paper, pt: the petal pool. every plot starts empty and sows its
    // first flower after a random 0.5..6 seconds, so the meadow fills in
    // gradually instead of all at once.
    fun void setup( Flower f[], Acoustics a, Sky s, Paper p, Particles pt )
    {
        f @=> fl; a @=> ac; s @=> sky; p @=> paper; pt @=> parts;
        for( 0 => int i; i < NP; i++ ) { -1 => plotF[i]; Rnd.f( 0.5, 6.0 ) => regrow[i]; }
    }
    // spaces the plots evenly between the meadow's edges, each nudged by up
    // to a quarter of a slot. uses a deterministic hash, so relayout keeps
    // the same pattern. call after paper.layout().
    fun void layout()
    {
        for( 0 => int i; i < NP; i++ )
            paper.meadowL() + (paper.meadowR() - paper.meadowL()) * (i + 0.5 + 0.5 * Rnd.hash( i + 50 ) - 0.25) / NP => plotX[i];
    }
    // returns the pool index of an unused flower, or -1 if all are in use
    fun int freeFlower()
    {
        for( 0 => int i; i < fl.size(); i++ ) if( fl[i].state == Flower.NONE ) return i;
        return -1;
    }
    // a pitch from this season's scale; winter's are tuned pure to C
    // plot: which plot it will grow in. returns a midi pitch (float).
    fun float pickMidi( int plot )
    {
        SCALE[sky.season] @=> int sc[];
        sc[Rnd.i( 0, sc.size() - 1 )] => int m;
        // avoid the same pitch as a neighbour
        // checks the plots left and right. on a match it rerolls once; the
        // reroll can still match, which is fine, it only makes repeats rarer.
        for( -1 => int d; d <= 1; 2 +=> d )
        {
            plot + d => int q;
            if( q >= 0 && q < NP && plotF[q] >= 0 && Math.round( fl[plotF[q]].midi ) == m ) sc[(Rnd.i( 0, sc.size() - 1 ))] => m;
        }
        if( sky.season == 3 )
        {
            // winter: just fifths over C, not equal-tempered ones
            // pitch class 7 (G) becomes 3:2 and 2 (D) becomes 9:8 over C3,
            // C stays 1:1, all in the same octave as the scale note.
            // so winter flowers are already in tune with each other.
            Tone.hz( 48 ) => float c;
            ((m - 48) % 12) => int pc; ((m - 48) / 12) => int oct;
            1.0 => float r;
            if( pc == 7 ) 1.5 => r; else if( pc == 2 ) 1.125 => r;
            return Tone.midiOfHz( c * r * Math.pow( 2, oct ) );
        }
        return m $ float;
    }
    // returns a species index for a new flower. winter grows only kikyo and
    // asagao (half and half). otherwise azami, the wild one, is rare (10%),
    // and the rest pick evenly from the first four species.
    fun int pickSpecies()
    {
        Rnd.f( 0, 1 ) => float r;
        if( sky.season == 3 ) { if( r < 0.5 ) return Acoustics.KIKYO; return Acoustics.ASAGAO; }
        if( r < 0.1 ) return Acoustics.AZAMI;
        return Rnd.i( 0, 3 );
    }
    // grows a new flower in a plot, right away
    fun void sow( int plot ) { sow( plot, 0.0 ); }
    // grows a new flower in a plot. wait: seconds before it starts to grow.
    // does nothing if the pool has no free flower. the stem is rooted near
    // the plot (+-0.15 jitter) and is as tall as the pitch's height on screen,
    // so higher notes stand taller.
    fun void sow( int plot, float wait )
    {
        freeFlower() => int i;
        if( i < 0 ) return;
        pickMidi( plot ) => float m;
        fl[i].born( ac, pickSpecies(), m, @(plotX[plot] + Rnd.f( -0.15, 0.15 ), paper.groundY), Tone.yOf( m ) - paper.groundY );
        wait => fl[i].wait;
        plot => fl[i].plot;
        i => plotF[plot];
    }
    // a flower leaves its plot (picked); the plot will regrow
    // the empty plot sows a new flower after 3..8 seconds
    fun void vacate( Flower f )
    {
        if( f.plot >= 0 && f.plot < NP ) { -1 => plotF[f.plot]; Rnd.f( 3, 8 ) => regrow[f.plot]; }
        -1 => f.plot;
    }
    // replant a flower you carried back (its own plot = the nearest empty one)
    // x: where it was dropped (world units). returns 1 if it found an empty
    // plot, 0 if the meadow is full (the caller decides what happens then).
    // kicks the flower's pop spring so it squashes as it lands.
    fun int replant( Flower f, float x )
    {
        -1 => int best; 99.0 => float bd;
        for( 0 => int i; i < NP; i++ ) if( plotF[i] < 0 && Math.fabs( plotX[i] - x ) < bd ) { Math.fabs( plotX[i] - x ) => bd; i => best; }
        if( best < 0 ) return 0;
        best => f.plot; f.myId => plotF[best];
        @( plotX[best], paper.groundY ) => f.root;
        Flower.MEADOW => f.state;
        f.pop.v + 4 => f.pop.v;
        return 1;
    }
    // the seasons turn: every flower scatters, left to right, and regrows
    // a flower in plot i is aged to 0.35 * i + 0.1 seconds short of its life,
    // so they scatter one after another, a wave moving right. age is only
    // ever moved forward, so an older flower is not made younger. empty plots
    // regrow on the same left to right schedule, slightly behind.
    fun void turn()
    {
        for( 0 => int i; i < NP; i++ )
        {
            if( plotF[i] >= 0 ) { fl[plotF[i]].age => float a; fl[plotF[i]].life => float l; l - 0.35 * i - 0.1 => fl[plotF[i]].age; if( fl[plotF[i]].age < a ) a => fl[plotF[i]].age; }
            else 0.6 + 0.35 * i => regrow[i];
        }
    }
    // a flower's life is over: it lets its petals go. one loose petal per
    // partial flies off from each petal tip, blown right and up a little, for
    // 3..6 seconds. the flower itself fades in flower.ck, and frame() frees
    // the plot once it has.
    fun void scatter( Flower f )
    {
        Flower.SCATTER => f.state;
        for( 0 => int k; k < f.sp.n; k++ )
        {
            f.tip( k ) => vec2 tp;
            parts.spawn( tp, @(Rnd.f( 0.1, 0.6 ), Rnd.f( -0.1, 0.5 )), Col.hsv( f.hueShown, 0.5, 0.86 ), 0.22, Rnd.f( 3, 6 ), Particles.DRIFT );
        }
        // were you there to see it?
        // the pointer within 1.6 units of the flower's head counts as watching
        f.head - sky.pointer => vec2 d;
        if( Math.sqrt( d.x * d.x + d.y * d.y ) < 1.6 ) 1 => sawScatter;
    }

    // per frame: the meadow's life cycle, hover, and mix. dt: seconds.
    // busy: 1 while you are carrying a flower, which turns hover off and
    // quiets the meadow so you can hear what you're holding.
    fun void frame( float dt, int busy )
    {
        // hover: the nearest flower to the pointer leans in
        -1 => int best; 99.0 => float bd;
        // first pass: life cycle, and find the nearest flower to the pointer
        for( 0 => int i; i < NP; i++ )
        {
            plotF[i] => int fi;
            // empty plot: count down (only once the opening has filled in), then sow
            if( fi < 0 ) { if( density > 0.5 ) regrow[i] - dt => regrow[i]; if( regrow[i] <= 0 ) sow( i ); continue; }
            fl[fi] @=> Flower f;
            if( f.state == Flower.MEADOW && f.age > f.life ) scatter( f );
            // once a scattered flower has faded away, free it and its plot.
            // the plot regrows after 2..5 seconds.
            if( f.state == Flower.SCATTER && f.bloom < 0.03 )
            {
                f.hide(); Flower.NONE => f.state; -1 => plotF[i]; Rnd.f( 2, 5 ) => regrow[i]; continue;
            }
            f.head - sky.pointer => vec2 d;
            Math.sqrt( d.x * d.x + d.y * d.y ) => float dist;
            if( dist < bd && f.state != Flower.SCATTER ) { dist => bd; fi => best; }
        }
        // hover only counts within 0.75 units of a flower's head
        (bd < 0.75 && !busy) ? best : -1 => hovered;
        // second pass: loudness, pan, timbre, and drawing
        for( 0 => int i; i < NP; i++ )
        {
            plotF[i] => int fi; if( fi < 0 ) continue;
            fl[fi] @=> Flower f;
            f.head - sky.pointer => vec2 d;
            (d.x * d.x + d.y * d.y) => float d2;
            // you hear the meadow where you stand: proximity = loudness
            // a gaussian in distance: 1 at the pointer, about 0.4 at 1 unit,
            // under 0.03 at 2 units. so the meadow is never a chord, it's a walk.
            Math.exp( -d2 / 1.1 ) => float prox;
            if( busy ) 0.4 * prox => prox;
            // hover eases in and out at rate 8 per second (about 0.1 s)
            Ease.toward( f.hover, fi == hovered ? 1.0 : 0.0, 8, dt ) => f.hover;
            // level: a faint floor (0.012) so the whole meadow is always
            // barely there, plus proximity and hover. scaled by bloom (buds are
            // quiet), and turned down as the room empties and at night.
            (0.012 + 0.12 * prox + 0.05 * f.hover) * f.bloom * (1 - 0.9 * sky.empty) * (1 - 0.6 * sky.night) => float lv;
            if( f.state == Flower.SCATTER ) 0 => lv;
            // f.level is a 0..1ish copy for the visuals
            lv * 6 => f.level;
            // pan by x across the screen (kept inside +-0.85), little reverb
            f.voice.set( lv, f.head.x / paper.halfW * 0.85, 0.55 );
            // meadow flowers drop their top partials as they age (wilting thins the timbre)
            // all partials until 60% of its life, then down to 1 by the end
            f.sp.n - Ease.clamp( (f.age - f.life * 0.6) / (f.life * 0.4), 0, 1 ) * (f.sp.n - 1) => float keep;
            f.voice.thin( keep );
            // meadow flowers never beat or link: those relations only exist in the vase
            for( 0 => int k; k < 8; k++ ) { 0 => f.beatAmt[k]; 0 => f.link[k]; }
            f.draw( dt );
        }
    }
}

// the vase: where flowers listen to each other ---------------------------------
// holds up to 7 flowers. every frame it compares every partial of every
// flower with every partial of every other flower:
//   - under 0.15 Hz apart: they coincide. a thread of light joins the two
//     petals, and the two flowers lean toward each other.
//   - 0.15 to 20 Hz apart: they beat. both petals flicker at the beat rate.
//     20 Hz is about where the ear stops hearing beats as a pulse and starts
//     hearing roughness instead; 0.15 Hz is a beat slower than about 7 s,
//     which reads as in tune.
// it also sums roughness (tension, which drives the wind) and beating, and
// tracks stillness. when a flower arrives, it negotiates: it retunes to the
// just ratio that beats least with the flowers already there.
public class Vase extends GGen
{
    7 => int MAX;
    // in: pool indices of the flowers in the vase, in slot order. count: how many.
    int in[7]; 0 => int count;
    // arrival[i]: when slot i's flower arrived (a running counter, higher is
    // newer). negotiation uses it so a flower only tunes to the ones that were
    // already there, and older flowers don't chase the newcomer.
    int arrival[7]; 0 => int arrivals;
    Flower @ fl[];             // the shared flower pool
    Acoustics @ ac; Sky @ sky; Paper @ paper; Mixer @ mix;
    0.0 => float tension;      // summed roughness (normalized), drives the wind
    0.0 => float beating;      // summed beating below 20 Hz
    0.0 => float stillFor;     // seconds the bouquet has been beat-free
    0 => int peak;             // most flowers held at once since it was last empty
    0 => int justSettled;      // a flower just found its ratio (for hints)
    32 => int NT;              // at most 32 threads drawn at once
    // thread lines, and 5 points of scratch space reused for each thread
    GLines thread[32]; vec2 tpts[5];

    // stores references and builds the thread lines, all hidden (width 0).
    // f: the flower pool, a: acoustics (just ratios), s: sky, p: paper, m: mixer.
    fun void setup( Flower f[], Acoustics a, Sky s, Paper p, Mixer m )
    {
        f @=> fl; a @=> ac; s @=> sky; p @=> paper; m @=> mix;
        for( 0 => int i; i < NT; i++ ) { thread[i] --> this; thread[i].width( 0.0 ); thread[i].posZ( 0.4 ); }
    }
    // returns 1 if the flower with pool index id is in the vase
    fun int has( int id ) { for( 0 => int i; i < count; i++ ) if( in[i] == id ) return 1; return 0; }
    // arranges f in the vase. x: where it was dropped (world units); its
    // offset from the vase's center becomes the stem's lean (clamped to +-2.1).
    // returns 1, or 0 if the vase is full. negotiation doesn't happen here:
    // frame() starts it 1.2 seconds later, so you first hear it as it was.
    fun int add( Flower f, float x )
    {
        if( count >= MAX ) return 0;
        f.myId => in[count]; arrivals++ => arrival[count]; count++;
        if( count > peak ) count => peak;
        Flower.VASE => f.state;
        @( paper.vaseX, paper.mouthY ) => f.root;
        Ease.clamp( x - paper.vaseX, -2.1, 2.1 ) => f.lean;
        0 => f.vaseTime; 0 => f.leanPull;
        f.pop.v + 5 => f.pop.v;
        return 1;
    }
    // takes f out, shifting later slots down so in[] stays packed and in order.
    // when the vase empties, peak resets.
    fun void remove( Flower f )
    {
        for( 0 => int i; i < count; i++ )
        {
            if( in[i] != f.myId ) continue;
            for( i => int j; j < count - 1; j++ ) { in[j + 1] => in[j]; arrival[j + 1] => arrival[j]; }
            count--;
            break;
        }
        if( count == 0 ) 0 => peak;
    }
    // after you move a flower, it listens again (as the newest arrival)
    // rate: how fast it glides to the new ratio. it searches within 60 cents,
    // wider than on arrival (35), since you just moved it on purpose.
    fun void relisten( Flower f, float rate )
    {
        for( 0 => int i; i < count; i++ ) if( in[i] == f.myId ) arrivals++ => arrival[i];
        negotiate( f, 60.0, rate );
    }
    // how much would f beat with everyone else, if its fundamental were f0c?
    // f0c in Hz. returns the sum of amplitude products over every partial
    // pair that would land 0.15..20 Hz apart (the same beating window frame()
    // uses). other flowers are measured where they are heading (their
    // midiTarget), not where they are mid-glide, so two flowers negotiating
    // at once don't tune to each other's old pitches.
    fun float beatIf( Flower f, float f0c )
    {
        0.0 => float b;
        for( 0 => int i; i < count; i++ )
        {
            fl[in[i]] @=> Flower g;
            if( g.myId == f.myId ) continue;
            Tone.hz( g.midiTarget ) / g.f0() => float gs;   // where g is heading
            for( 0 => int k; k < f.sp.n; k++ )
            {
                // f's partial k at the candidate pitch, with the species' own detune
                f0c * f.sp.mult[k] * f.voice.detune[k] => float fa;
                for( 0 => int l; l < g.sp.n; l++ )
                {
                    Math.fabs( fa - g.partialHz( l ) * gs ) => float df;
                    if( df > 0.15 && df < 20 ) f.partialAmp( k ) * g.partialAmp( l ) +=> b;
                }
            }
        }
        return b;
    }
    // negotiation: f looks for a just ratio to any flower that was here
    // before it, and takes the one that beats least with *everyone*
    // (the nearest ratio in cents isn't always the one the ear settles on:
    // E over D is 9:8, but that E against G is 27:16, which beats at ~12 Hz).
    // tol: how far it may move, in cents. rate: glide speed.
    // score = beating with everyone + 0.0004 per cent moved. the cents term
    // is small: it only breaks near ties, so that between two equally calm
    // ratios the flower moves the shorter way (100 cents adds 0.04).
    // returns 1 if it found a target (and starts the glide), else 0.
    fun int negotiate( Flower f, float tol, float rate )
    {
        -1 => int mine;
        for( 0 => int i; i < count; i++ ) if( in[i] == f.myId ) i => mine;
        if( mine < 0 ) return 0;
        -1.0 => float best; 1e9 => float bestScore; "" => string name;
        // one candidate per earlier flower: the just ratio to it nearest f's
        // current pitch, within tol
        for( 0 => int i; i < count; i++ )
        {
            if( i == mine || arrival[i] > arrival[mine] ) continue;
            fl[in[i]] @=> Flower g;
            ac.nearestJust( f.f0(), Tone.hz( g.midiTarget ), tol ) => float t;
            if( t < 0 ) continue;
            Math.fabs( Acoustics.cents( f.f0(), t ) ) => float c;
            beatIf( f, t ) + 0.0004 * c => float score;
            if( score < bestScore ) { score => bestScore; t => best; ac.lastRatio => name; }
        }
        if( best < 0 ) return 0;
        Tone.midiOfHz( best ) => f.midiTarget;
        rate => f.glide;
        name => f.ratio;
        // show the ratio's name for 2.5 s, but only if the move is audible-ish (over half a cent)
        if( Math.fabs( Acoustics.cents( f.f0(), best ) ) > 0.5 ) 2.5 => f.ratioShow;
        return 1;
    }

    // per frame: the bouquet's acoustics, negotiation, stillness, mix and
    // drawing. dt: seconds. it writes each flower's beatAmt, beatHz, link and
    // leanPull before calling f.draw(), so what you see is this frame's sound.
    fun void frame( float dt )
    {
        0 => int nThreads;
        // R: summed roughness. B: summed beating weight. both over all pairs.
        0.0 => float R; 0.0 => float B;
        // clear last frame's relations
        for( 0 => int i; i < count; i++ )
        {
            fl[in[i]] @=> Flower f;
            for( 0 => int k; k < 8; k++ ) { 0 => f.beatAmt[k]; 0 => f.link[k]; 0 => f.beatHz[k]; }
            0 => f.leanPull;
        }
        // every pair of flowers, every pair of partials
        // at most 7 flowers of up to 8 partials: 21 pairs, 64 partial pairs each
        for( 0 => int i; i < count; i++ )
        {
            fl[in[i]] @=> Flower a;
            for( i + 1 => int j; j < count; j++ )
            {
                fl[in[j]] @=> Flower b;
                0 => int coincide;     // shared partials between a and b
                for( 0 => int k; k < a.sp.n; k++ )
                {
                    a.partialHz( k ) => float fa; a.partialAmp( k ) => float aa;
                    for( 0 => int l; l < b.sp.n; l++ )
                    {
                        b.partialHz( l ) => float fb; b.partialAmp( l ) => float ab;
                        Math.fabs( fa - fb ) => float df;
                        // roughness (Sethares' curve) is summed for every pair,
                        // beating or not: it peaks a little above the beat range
                        // and is what the wind follows
                        Acoustics.rough( fa, aa, fb, ab ) +=> R;
                        if( df < 0.15 )
                        {
                            // they share a partial: a thread of light
                            coincide++;
                            Math.max( a.link[k], 1 ) => a.link[k]; Math.max( b.link[l], 1 ) => b.link[l];
                            // only draw threads between partials you can hear (thinned ones are skipped)
                            if( nThreads < NT && aa > 0.01 && ab > 0.01 )
                            {
                                drawThread( nThreads, a, k, b, l, Math.min( aa, ab ) );
                                nThreads++;
                            }
                        }
                        else if( df < 20.0 )
                        {
                            // they beat: both petals flicker at df Hz
                            // weight = product of amplitudes: two loud partials beat
                            // hard, a loud and a faint one barely. a petal beating with
                            // several others shows the strongest one.
                            aa * ab => float w;
                            w +=> B;
                            Ease.clamp( w * 18, 0, 1 ) => float amt;
                            if( amt > a.beatAmt[k] ) { amt => a.beatAmt[k]; df => a.beatHz[k]; }
                            if( amt > b.beatAmt[l] ) { amt => b.beatAmt[l]; df => b.beatHz[l]; }
                        }
                    }
                }
                // consonant ones lean together
                // 0.07 per shared partial, up to 0.3 world units, each toward the other
                if( coincide > 0 )
                {
                    Math.min( 0.3, 0.07 * coincide ) => float pull;
                    if( b.head.x > a.head.x ) { pull +=> a.leanPull; pull -=> b.leanPull; }
                    else { pull -=> a.leanPull; pull +=> b.leanPull; }
                }
            }
        }
        // hide the threads not used this frame
        for( nThreads => int i; i < NT; i++ ) thread[i].width( 0.0 );
        // tension: roughness scaled into 0..1, eased at rate 3 per second
        // (about a third of a second) so the wind doesn't jump frame to frame
        Ease.clamp( R * 9.0, 0, 1 ) => float tgt;
        Ease.toward( tension, tgt, 3, dt ) => tension;
        B => beating;

        // negotiation: newly arranged flowers drift into a just ratio, slowly
        // it fires once, on the frame vaseTime crosses 1.2 s, and not while
        // you are still dragging it. the slow glide (rate 0.55) lets you hear
        // the beating slow down and stop.
        0 => int moving; 0 => int anyWild; 0 => int dragging;
        for( 0 => int i; i < count; i++ )
        {
            fl[in[i]] @=> Flower f;
            if( f.vaseTime > 1.2 && f.vaseTime - dt <= 1.2 && !f.dragging ) { if( negotiate( f, 35.0, 0.55 ) ) 1 => justSettled; }
            if( f.glide > 0 ) 1 => moving;
            if( f.wild() ) 1 => anyWild;
            if( f.dragging ) 1 => dragging;
        }
        // stillness: three or more flowers, nothing beating, nothing moving
        // also no wild flower (azami never settles) and no flower being
        // dragged. B under 0.0015 allows the faintest beats between partials
        // you can barely hear. stillFor counts up while all of that holds and
        // drops to 0 the moment any of it breaks; levels.ck waits for it to
        // pass 1.5 s before the wind stops.
        if( count >= 3 && B < 0.0015 && !moving && !anyWild && !dragging ) stillFor + dt => stillFor;
        else 0 => stillFor;

        // voices: in the vase you hear every flower; lean = pan, distance from
        // the center (ma, the space between) = how much room it has
        // level falls slowly as flowers are added, so a full vase isn't
        // seven times louder than one flower. as the room empties (one
        // flower left, morning glory) it gets up to 1.8x louder.
        for( 0 => int i; i < count; i++ )
        {
            fl[in[i]] @=> Flower f;
            Math.fabs( f.lean ) / 2.1 => float ma;      // 0 at center .. 1 at the widest lean
            0.2 / (1 + 0.12 * count) => float lv;
            if( sky.empty > 0 ) lv * (1 + 0.8 * sky.empty) => lv;
            // pan within +-0.9; reverb send 0.12 at center up to 0.57 at the edge
            f.voice.set( lv, f.lean / 2.1 * 0.9, 0.12 + 0.45 * ma );
            // a vase flower keeps all its partials (no wilting here)
            f.voice.thin( f.sp.n );
            1.0 => f.level;
            0 => f.hover;
            f.draw( dt );
        }
    }

    // draws thread i between petal k of flower a and petal l of flower b.
    // amp: the quieter of the two partials' amplitudes; louder shared
    // partials get thicker threads. color is between the two flowers' hues.
    fun void drawThread( int i, Flower a, int k, Flower b, int l, float amp )
    {
        a.tip( k ) => vec2 p; b.tip( l ) => vec2 q;
        // a slack thread: it sags a little, and less when everything is still
        // sag in world units: 0.15..0.35 with wind, down to 40% in stillness
        (0.15 + 0.2 * sky.wind) * (1 - 0.6 * sky.still) => float sag;
        // 5 points along the straight line, pulled down by a half sine
        // (0 at both ends, full sag in the middle)
        for( 0 => int s; s < 5; s++ )
        {
            s / 4.0 => float u;
            @( p.x + (q.x - p.x) * u, p.y + (q.y - p.y) * u - sag * Math.sin( pi * u ) ) => tpts[s];
        }
        thread[i].positions( tpts );
        // sqrt so faint shared partials still show a visible thread
        thread[i].width( 0.006 + 0.05 * Math.sqrt( amp ) );
        // by day a muted ink; at night a pale bright line. both brighten in stillness.
        Col.hsv( (a.hueShown + b.hueShown) / 2, 0.55, 0.55 ) => vec3 dayC;
        Col.hsv( (a.hueShown + b.hueShown) / 2, 0.35, 1.0 ) * (1.4 + 1.2 * sky.still) => vec3 nite;
        thread[i].color( Col.mix( dayC * (1 + 0.6 * sky.still), nite, sky.night ) );
    }
}
