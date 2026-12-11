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
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck — not run on its own
//-----------------------------------------------------------------------------

public class Paper extends GGen
{
    Sky @ sky;
    8.0 => float halfW;
    -2.7 => float groundY;
    -3.6 => float riverTop;
    0.0 => float alcoveL; 0.0 => float alcoveR; 4.6 => float alcoveT; -3.35 => float alcoveB;
    0.0 => float vaseX; -1.45 => float mouthY;

    // season colors of the paper (day), and night
    [ 0xf2ebe3, 0xeef0e4, 0xf1e6d3, 0xe9edf0 ] @=> int DAYCOL[];
    [ 0x6f7a5a, 0x5f7a4c, 0x8a7550, 0x8f9aa0 ] @=> int GRASSCOL[];

    FlatMaterial alcoveM; GMesh @ alcove;
    FlatMaterial pillarM; GMesh @ pillar;
    FlatMaterial plankM; GMesh @ plank;
    FlatMaterial vaseM; GMesh @ vase; FlatMaterial glazeM; GMesh @ glaze;
    FlatMaterial riverM; GMesh @ river;
    FlatMaterial earthM; GMesh @ earth;
    FlatMaterial sunM; GMesh @ sun;
    GLines ripple[7]; float rippleX[7]; vec2 rpts[12];
    120 => int NB;
    GMesh @ blade[120]; FlatMaterial bladeM; float bladeSeed[120]; float bladeX[120];
    FlatMaterial holdM; GMesh @ holdRing; 0.0 => float holdAmt;
    vec3 bg;

    fun void setup( Sky s )
    {
        s @=> sky;
        Mk.rect( this, 1, 1, alcoveM ) @=> alcove;
        Mk.rect( this, 1, 1, pillarM ) @=> pillar;
        Mk.rect( this, 1, 1, plankM ) @=> plank;
        Mk.rect( this, 1, 1, earthM ) @=> earth;
        Mk.rect( this, 1, 1, riverM ) @=> river;
        // the vase: a tall, narrow-necked tsubo
        [ @(-0.16, 0.0), @(0.16, 0.0), @(0.2, -0.12), @(0.42, -0.55), @(0.5, -1.0), @(0.44, -1.45), @(0.3, -1.72),
          @(-0.3, -1.72), @(-0.44, -1.45), @(-0.5, -1.0), @(-0.42, -0.55), @(-0.2, -0.12) ] @=> vec2 vp[];
        Mk.poly( this, vp, vaseM ) @=> vase;
        [ @(0.3, -0.62), @(0.36, -0.64), @(0.42, -1.05), @(0.37, -1.35), @(0.33, -1.33), @(0.37, -1.02) ] @=> vec2 gp[];
        Mk.poly( vase, gp, glazeM ) @=> glaze; glaze.posZ( 0.01 );
        CircleGeometry cg; cg.build( 1, 64, 0, 2 * pi );
        new GMesh( cg, sunM ) @=> sun; sun --> this;
        holdM.transparent( 1 );
        CircleGeometry ring; ring.build( 1, 64, 0, 2 * pi );
        new GMesh( ring, holdM ) @=> holdRing; holdRing --> this; holdRing.sca( 0 );
        for( 0 => int i; i < 7; i++ ) { ripple[i] --> this; ripple[i].width( 0.018 ); Rnd.f( 0, 1 ) => rippleX[i]; }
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
        earth.pos( @((-halfW + alcoveL) / 2, groundY - 0.45, -0.48) ); earth.sca( @(alcoveL + halfW, 0.9, 1) );
        river.pos( @(0, (riverTop - 5.2) / 2, -0.46) ); river.sca( @(2 * halfW + 0.2, riverTop + 5.2, 1) );
        for( 0 => int i; i < NB; i++ )
            -halfW + 0.15 + (alcoveL - 0.25 + halfW) * (i + 0.8 * Rnd.hash( i ) - 0.4) / NB => bladeX[i];
    }

    fun int inAlcove( vec2 p ) { return p.x > alcoveL && p.x < alcoveR && p.y > alcoveB - 0.2 && p.y < alcoveT; }
    fun int inRiver( vec2 p ) { return p.y < riverTop; }
    fun int onVase( vec2 p ) { return Math.fabs( p.x - vaseX ) < 0.5 && p.y < mouthY && p.y > mouthY - 1.75; }
    fun float meadowL() { return -halfW + 0.7; }
    fun float meadowR() { return alcoveL - 0.6; }

    fun void draw( float dt )
    {
        sky.night => float n;
        Col.hex( DAYCOL[sky.season] ) => vec3 dayC;
        Col.mix( Col.hex( 0xb9c2cc ), dayC, sky.dawn ) => vec3 lit;
        Col.mix( lit, Col.hex( 0x0d1222 ), n ) => bg;
        // morning glory: the room empties toward plain paper
        Col.mix( bg, Col.mix( Col.hex( 0xf4efe6 ), Col.hex( 0x0a0d18 ), n ), sky.empty * 0.6 ) => bg;
        GG.scene().backgroundColor( bg );
        bg => sky.bg;

        alcoveM.color( Col.mix( bg * 0.93, Col.hex( 0x121829 ), n * 0.9 ) );
        pillarM.color( Col.mix( Col.hex( 0x6b5a48 ), Col.hex( 0x1b2032 ), n ) );
        plankM.color( Col.mix( Col.hex( 0x4a3c2f ), Col.hex( 0x151a2a ), n ) );
        vaseM.color( Col.mix( Col.hex( 0x2a2c31 ), Col.hex( 0x06080f ), n ) );
        glazeM.color( Col.mix( Col.hex( 0x5b6170 ), Col.hex( 0x2a3450 ), n ) );
        earthM.color( Col.mix( Col.mix( bg * 0.95, bg, sky.empty ), Col.hex( 0x0b0f1c ), n ) );
        riverM.color( Col.mix( Col.hex( 0xd5dad8 ) * (0.96 + 0.04 * sky.dawn), Col.hex( 0x111a2e ), n ) );

        // sun by day (a vermilion seal), moon at night
        -halfW + 1.6 => float sx;
        sun.pos( @(sx, 3.4 + 0.8 * sky.dawn - 1.2 * n, -0.49) );
        sun.sca( 0.42 + 0.06 * n );
        sunM.color( Col.mix( Col.hex( 0xc8442f ), Col.hex( 0xe9e4d6 ) * 1.3, n ) );

        // river ripples: ink strokes drifting right, faster with wind
        for( 0 => int i; i < 7; i++ )
        {
            rippleX[i] + dt * (0.03 + 0.05 * sky.wind) * (1 - 0.8 * sky.still) => rippleX[i];
            if( rippleX[i] > 1.15 ) { -0.15 => rippleX[i]; }
            -halfW + rippleX[i] * 2 * halfW => float x0;
            riverTop - 0.25 - (i % 4) * 0.33 => float y0;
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
            0.25 + 0.55 * (0.5 + 0.5 * Math.sin( s * 3.7 )) => float h;
            blade[i].pos( @(bladeX[i], groundY - 0.05 - 0.25 * Math.sin( s ), -0.3 + 0.001 * i) );
            blade[i].sca( @(1, h * (1 - 0.8 * sky.empty), 1) );
            (0.06 + 0.4 * sky.wind) * (1 - sky.still) * Ease.wobble( sky.t * (0.8 + sky.wind), s ) + 0.1 * Math.sin( s ) => float a;
            blade[i].rotZ( -a );
        }

        // letting-go ring around the vase while you hold it
        holdRing.pos( @(vaseX, mouthY - 0.85, 0.08) );
        holdRing.sca( 0.7 + 0.5 * holdAmt );
        holdM.color( Col.mix( Col.hex( 0xc8442f ), Col.hex( 0xffd9a0 ), n ) );
        holdM.alpha( 0.25 * holdAmt );
    }
}

// loose petals ---------------------------------------------------------------------
public class Particles extends GGen
{
    160 => int N;
    GMesh @ m[160]; FlatMaterial mt[160];
    vec2 p[160]; vec2 v[160]; float life[160]; float maxLife[160]; float ang[160]; float rv[160];
    float size[160]; vec3 col[160]; int mode[160]; float a0[160];
    0 => int next;
    Sky @ sky; Paper @ paper;
    0 => static int DRIFT; 1 => static int RIVER; 2 => static int SNOW; 3 => static int LEAF;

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
    fun void spawn( vec2 pos, vec2 vel, vec3 c, float sz, float lifeS, int md )
    {
        next => int i; (next + 1) % N => next;
        pos => p[i]; vel => v[i]; c => col[i]; sz => size[i];
        lifeS => life[i]; lifeS => maxLife[i]; md => mode[i];
        Rnd.f( 0, 2 * pi ) => ang[i]; Rnd.f( -2, 2 ) => rv[i];
        0.85 => a0[i];
    }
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
                v[i] + @( (0.25 + 0.9 * sky.wind) * 0.6 - v[i].x * 0.8, -0.25 - v[i].y * 0.8 ) * dt => v[i];
            }
            else if( md == RIVER )
            {
                // fall to the water, then float downstream
                if( p[i].y > paper.riverTop - 0.6 ) v[i] + @( -v[i].x * 0.6, -1.3 ) * dt => v[i];
                else
                {
                    @( 0.55 + 0.2 * Math.sin( i ), 0.0 ) => vec2 flow;
                    v[i] + ((flow - v[i]) * 1.5) * dt => v[i];
                    if( p[i].y < paper.riverTop - 1.2 ) @( v[i].x, 0.1 ) => v[i];
                    0.4 * rv[i] => rv[i];
                }
            }
            else if( md == SNOW ) v[i] + @( 0.2 * Math.sin( sky.t + i ) - v[i].x, -0.4 - v[i].y ) * dt => v[i];
            else if( md == LEAF ) v[i] + @( 0.4 + 0.3 * Math.sin( sky.t * 2 + i ) - v[i].x, -0.6 - v[i].y ) * dt => v[i];
            p[i] + v[i] * dt => p[i];
            ang[i] + rv[i] * dt => ang[i];
            Ease.clamp( life[i] / Math.min( 1.5, maxLife[i] ), 0, 1 ) => float fade;
            m[i].pos( @(p[i].x, p[i].y, 0.6 + 0.0001 * i) );
            m[i].rotZ( ang[i] );
            m[i].sca( @(size[i], size[i] * (md == SNOW ? 1.0 : 0.45), 1) );
            mt[i].color( col[i] * (1 + sky.night * 1.5) );
            mt[i].alpha( a0[i] * fade );
        }
    }
}

// at night: one firefly per partial you let go of today -----------------------
public class Fireflies extends GGen
{
    48 => int N;
    GMesh @ m[48]; FlatMaterial mt[48];
    float hz[48]; float amp[48]; vec3 col[48]; vec2 p[48]; float seed[48]; float nextBlink[48]; float blink[48];
    0 => int count;
    Sky @ sky; Mixer @ mix; Paper @ paper;
    // everything released today, waiting for dark
    float keepHz[0]; vec3 keepCol[0];

    fun void setup( Sky s, Mixer mx, Paper pa, Geometry g )
    {
        s @=> sky; mx @=> mix; pa @=> paper;
        for( 0 => int i; i < N; i++ )
        {
            mt[i].transparent( 1 ); mt[i].alpha( 0 );
            new GMesh( g, mt[i] ) @=> m[i]; m[i] --> this; m[i].sca( 0 );
        }
    }
    fun void remember( float f, vec3 c ) { keepHz << f; keepCol << c; }
    // dusk: the released partials come back as light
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
    fun void sleep() { 0 => count; keepHz.clear(); keepCol.clear(); for( 0 => int i; i < N; i++ ) m[i].sca( 0 ); }
    fun void draw( float dt )
    {
        for( 0 => int i; i < count; i++ )
        {
            seed[i] => float s;
            p[i] + @( Ease.wobble( sky.t * 0.4, s ) * 0.35, Ease.wobble( sky.t * 0.33, s + 9 ) * 0.25 ) * dt => p[i];
            nextBlink[i] - dt => nextBlink[i];
            if( nextBlink[i] <= 0 && sky.night > 0.8 )
            {
                1.0 => blink[i];
                Rnd.f( 2.5, 7 ) => nextBlink[i];
                // the light and the sound are the same event
                spork ~ mix.grain( hz[i], 0.035, 700::ms, Ease.clamp( p[i].x / paper.halfW, -1, 1 ), 0.8 );
            }
            Ease.toward( blink[i], 0, 1.4, dt ) => blink[i];
            m[i].pos( @(p[i].x, p[i].y, 0.7) );
            m[i].sca( 0.035 + 0.05 * blink[i] );
            mt[i].color( col[i] * (0.6 + 4.0 * blink[i]) );
            mt[i].alpha( sky.night * (0.35 + 0.65 * blink[i]) );
        }
    }
}

// the meadow -------------------------------------------------------------------------
public class Meadow
{
    11 => int NP;
    int plotF[11]; float plotX[11]; float regrow[11];
    Flower @ fl[];
    Acoustics @ ac; Sky @ sky; Paper @ paper; Particles @ parts;
    -1 => int hovered;
    0 => int sawScatter;       // the teamLab nod: you watched one go and come back
    0.0 => float density;      // 0..1, for the opening

    // the meadow's scale, by season (midi)
    //   spring  G lydian    (the raised 4th: C#)
    //   summer  C major pentatonic
    //   autumn  D dorian
    //   winter  a just-intonation drone: C, G, D and their octaves, tuned pure
    [ [55, 57, 59, 61, 62, 64, 66, 67, 69, 71, 73, 74, 76, 78],
      [55, 57, 60, 62, 64, 67, 69, 72, 74, 76, 79],
      [57, 59, 60, 62, 64, 65, 67, 69, 71, 72, 74, 76, 77],
      [55, 60, 62, 67, 72, 74, 79] ] @=> int SCALE[][];

    fun void setup( Flower f[], Acoustics a, Sky s, Paper p, Particles pt )
    {
        f @=> fl; a @=> ac; s @=> sky; p @=> paper; pt @=> parts;
        for( 0 => int i; i < NP; i++ ) { -1 => plotF[i]; Rnd.f( 0.5, 6.0 ) => regrow[i]; }
    }
    fun void layout()
    {
        for( 0 => int i; i < NP; i++ )
            paper.meadowL() + (paper.meadowR() - paper.meadowL()) * (i + 0.5 + 0.5 * Rnd.hash( i + 50 ) - 0.25) / NP => plotX[i];
    }
    fun int freeFlower()
    {
        for( 0 => int i; i < fl.size(); i++ ) if( fl[i].state == Flower.NONE ) return i;
        return -1;
    }
    // a pitch from this season's scale; winter's are tuned pure to C
    fun float pickMidi( int plot )
    {
        SCALE[sky.season] @=> int sc[];
        sc[Rnd.i( 0, sc.size() - 1 )] => int m;
        // avoid the same pitch as a neighbour
        for( -1 => int d; d <= 1; 2 +=> d )
        {
            plot + d => int q;
            if( q >= 0 && q < NP && plotF[q] >= 0 && Math.round( fl[plotF[q]].midi ) == m ) sc[(Rnd.i( 0, sc.size() - 1 ))] => m;
        }
        if( sky.season == 3 )
        {
            // winter: just fifths over C, not equal-tempered ones
            Tone.hz( 48 ) => float c;
            ((m - 48) % 12) => int pc; ((m - 48) / 12) => int oct;
            1.0 => float r;
            if( pc == 7 ) 1.5 => r; else if( pc == 2 ) 1.125 => r;
            return Tone.midiOfHz( c * r * Math.pow( 2, oct ) );
        }
        return m $ float;
    }
    fun int pickSpecies()
    {
        Rnd.f( 0, 1 ) => float r;
        if( sky.season == 3 ) { if( r < 0.5 ) return Acoustics.KIKYO; return Acoustics.ASAGAO; }
        if( r < 0.1 ) return Acoustics.AZAMI;
        return Rnd.i( 0, 3 );
    }
    fun void sow( int plot ) { sow( plot, 0.0 ); }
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
    fun void vacate( Flower f )
    {
        if( f.plot >= 0 && f.plot < NP ) { -1 => plotF[f.plot]; Rnd.f( 3, 8 ) => regrow[f.plot]; }
        -1 => f.plot;
    }
    // replant a flower you carried back (its own plot = the nearest empty one)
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
    fun void turn()
    {
        for( 0 => int i; i < NP; i++ )
        {
            if( plotF[i] >= 0 ) { fl[plotF[i]].age => float a; fl[plotF[i]].life => float l; l - 0.35 * i - 0.1 => fl[plotF[i]].age; if( fl[plotF[i]].age < a ) a => fl[plotF[i]].age; }
            else 0.6 + 0.35 * i => regrow[i];
        }
    }
    fun void scatter( Flower f )
    {
        Flower.SCATTER => f.state;
        for( 0 => int k; k < f.sp.n; k++ )
        {
            f.tip( k ) => vec2 tp;
            parts.spawn( tp, @(Rnd.f( 0.1, 0.6 ), Rnd.f( -0.1, 0.5 )), Col.hsv( f.hueShown, 0.5, 0.86 ), 0.22, Rnd.f( 3, 6 ), Particles.DRIFT );
        }
        // were you there to see it?
        f.head - sky.pointer => vec2 d;
        if( Math.sqrt( d.x * d.x + d.y * d.y ) < 1.6 ) 1 => sawScatter;
    }

    fun void frame( float dt, int busy )
    {
        // hover: the nearest flower to the pointer leans in
        -1 => int best; 99.0 => float bd;
        for( 0 => int i; i < NP; i++ )
        {
            plotF[i] => int fi;
            if( fi < 0 ) { if( density > 0.5 ) regrow[i] - dt => regrow[i]; if( regrow[i] <= 0 ) sow( i ); continue; }
            fl[fi] @=> Flower f;
            if( f.state == Flower.MEADOW && f.age > f.life ) scatter( f );
            if( f.state == Flower.SCATTER && f.bloom < 0.03 )
            {
                f.hide(); Flower.NONE => f.state; -1 => plotF[i]; Rnd.f( 2, 5 ) => regrow[i]; continue;
            }
            f.head - sky.pointer => vec2 d;
            Math.sqrt( d.x * d.x + d.y * d.y ) => float dist;
            if( dist < bd && f.state != Flower.SCATTER ) { dist => bd; fi => best; }
        }
        (bd < 0.75 && !busy) ? best : -1 => hovered;
        for( 0 => int i; i < NP; i++ )
        {
            plotF[i] => int fi; if( fi < 0 ) continue;
            fl[fi] @=> Flower f;
            f.head - sky.pointer => vec2 d;
            (d.x * d.x + d.y * d.y) => float d2;
            // you hear the meadow where you stand: proximity = loudness
            Math.exp( -d2 / 1.1 ) => float prox;
            if( busy ) 0.4 * prox => prox;
            Ease.toward( f.hover, fi == hovered ? 1.0 : 0.0, 8, dt ) => f.hover;
            (0.012 + 0.12 * prox + 0.05 * f.hover) * f.bloom * (1 - 0.9 * sky.empty) * (1 - 0.6 * sky.night) => float lv;
            if( f.state == Flower.SCATTER ) 0 => lv;
            lv * 6 => f.level;
            f.voice.set( lv, f.head.x / paper.halfW * 0.85, 0.55 );
            // meadow flowers drop their top partials as they age (wilting thins the timbre)
            f.sp.n - Ease.clamp( (f.age - f.life * 0.6) / (f.life * 0.4), 0, 1 ) * (f.sp.n - 1) => float keep;
            f.voice.thin( keep );
            for( 0 => int k; k < 8; k++ ) { 0 => f.beatAmt[k]; 0 => f.link[k]; }
            f.draw( dt );
        }
    }
}

// the vase: where flowers listen to each other ---------------------------------
public class Vase extends GGen
{
    7 => int MAX;
    int in[7]; 0 => int count;
    int arrival[7]; 0 => int arrivals;
    Flower @ fl[];
    Acoustics @ ac; Sky @ sky; Paper @ paper; Mixer @ mix;
    0.0 => float tension;      // summed roughness (normalized), drives the wind
    0.0 => float beating;      // summed beating below 20 Hz
    0.0 => float stillFor;     // seconds the bouquet has been beat-free
    0 => int peak;             // most flowers held at once since it was last empty
    0 => int justSettled;      // a flower just found its ratio (for hints)
    32 => int NT;
    GLines thread[32]; vec2 tpts[5];

    fun void setup( Flower f[], Acoustics a, Sky s, Paper p, Mixer m )
    {
        f @=> fl; a @=> ac; s @=> sky; p @=> paper; m @=> mix;
        for( 0 => int i; i < NT; i++ ) { thread[i] --> this; thread[i].width( 0.0 ); thread[i].posZ( 0.4 ); }
    }
    fun int has( int id ) { for( 0 => int i; i < count; i++ ) if( in[i] == id ) return 1; return 0; }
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
    fun void relisten( Flower f, float rate )
    {
        for( 0 => int i; i < count; i++ ) if( in[i] == f.myId ) arrivals++ => arrival[i];
        negotiate( f, 60.0, rate );
    }
    // how much would f beat with everyone else, if its fundamental were f0c?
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
    fun int negotiate( Flower f, float tol, float rate )
    {
        -1 => int mine;
        for( 0 => int i; i < count; i++ ) if( in[i] == f.myId ) i => mine;
        if( mine < 0 ) return 0;
        -1.0 => float best; 1e9 => float bestScore; "" => string name;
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
        if( Math.fabs( Acoustics.cents( f.f0(), best ) ) > 0.5 ) 2.5 => f.ratioShow;
        return 1;
    }

    fun void frame( float dt )
    {
        0 => int nThreads;
        0.0 => float R; 0.0 => float B;
        for( 0 => int i; i < count; i++ )
        {
            fl[in[i]] @=> Flower f;
            for( 0 => int k; k < 8; k++ ) { 0 => f.beatAmt[k]; 0 => f.link[k]; 0 => f.beatHz[k]; }
            0 => f.leanPull;
        }
        // every pair of flowers, every pair of partials
        for( 0 => int i; i < count; i++ )
        {
            fl[in[i]] @=> Flower a;
            for( i + 1 => int j; j < count; j++ )
            {
                fl[in[j]] @=> Flower b;
                0 => int coincide;
                for( 0 => int k; k < a.sp.n; k++ )
                {
                    a.partialHz( k ) => float fa; a.partialAmp( k ) => float aa;
                    for( 0 => int l; l < b.sp.n; l++ )
                    {
                        b.partialHz( l ) => float fb; b.partialAmp( l ) => float ab;
                        Math.fabs( fa - fb ) => float df;
                        Acoustics.rough( fa, aa, fb, ab ) +=> R;
                        if( df < 0.15 )
                        {
                            // they share a partial: a thread of light
                            coincide++;
                            Math.max( a.link[k], 1 ) => a.link[k]; Math.max( b.link[l], 1 ) => b.link[l];
                            if( nThreads < NT && aa > 0.01 && ab > 0.01 )
                            {
                                drawThread( nThreads, a, k, b, l, Math.min( aa, ab ) );
                                nThreads++;
                            }
                        }
                        else if( df < 20.0 )
                        {
                            // they beat: both petals flicker at df Hz
                            aa * ab => float w;
                            w +=> B;
                            Ease.clamp( w * 18, 0, 1 ) => float amt;
                            if( amt > a.beatAmt[k] ) { amt => a.beatAmt[k]; df => a.beatHz[k]; }
                            if( amt > b.beatAmt[l] ) { amt => b.beatAmt[l]; df => b.beatHz[l]; }
                        }
                    }
                }
                // consonant ones lean together
                if( coincide > 0 )
                {
                    Math.min( 0.3, 0.07 * coincide ) => float pull;
                    if( b.head.x > a.head.x ) { pull +=> a.leanPull; pull -=> b.leanPull; }
                    else { pull -=> a.leanPull; pull +=> b.leanPull; }
                }
            }
        }
        for( nThreads => int i; i < NT; i++ ) thread[i].width( 0.0 );
        Ease.clamp( R * 9.0, 0, 1 ) => float tgt;
        Ease.toward( tension, tgt, 3, dt ) => tension;
        B => beating;

        // negotiation: newly arranged flowers drift into a just ratio, slowly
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
        if( count >= 3 && B < 0.0015 && !moving && !anyWild && !dragging ) stillFor + dt => stillFor;
        else 0 => stillFor;

        // voices: in the vase you hear every flower; lean = pan, distance from
        // the center (ma, the space between) = how much room it has
        for( 0 => int i; i < count; i++ )
        {
            fl[in[i]] @=> Flower f;
            Math.fabs( f.lean ) / 2.1 => float ma;
            0.2 / (1 + 0.12 * count) => float lv;
            if( sky.empty > 0 ) lv * (1 + 0.8 * sky.empty) => lv;
            f.voice.set( lv, f.lean / 2.1 * 0.9, 0.12 + 0.45 * ma );
            f.voice.thin( f.sp.n );
            1.0 => f.level;
            0 => f.hover;
            f.draw( dt );
        }
    }

    fun void drawThread( int i, Flower a, int k, Flower b, int l, float amp )
    {
        a.tip( k ) => vec2 p; b.tip( l ) => vec2 q;
        // a slack thread: it sags a little, and less when everything is still
        (0.15 + 0.2 * sky.wind) * (1 - 0.6 * sky.still) => float sag;
        for( 0 => int s; s < 5; s++ )
        {
            s / 4.0 => float u;
            @( p.x + (q.x - p.x) * u, p.y + (q.y - p.y) * u - sag * Math.sin( pi * u ) ) => tpts[s];
        }
        thread[i].positions( tpts );
        thread[i].width( 0.006 + 0.05 * Math.sqrt( amp ) );
        Col.hsv( (a.hueShown + b.hueShown) / 2, 0.55, 0.55 ) => vec3 dayC;
        Col.hsv( (a.hueShown + b.hueShown) / 2, 0.35, 1.0 ) * (1.4 + 1.2 * sky.still) => vec3 nite;
        thread[i].color( Col.mix( dayC * (1 + 0.6 * sky.still), nite, sky.night ) );
    }
}
