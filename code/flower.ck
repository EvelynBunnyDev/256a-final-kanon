//-----------------------------------------------------------------------------
// name: flower.ck
// desc: Flower — one tone, drawn. (and Sky, the shared state every picture reads)
//
//       a flower is a fundamental f0 and its partials. each petal IS a
//       partial: petal k points at angle k/N around the head, its length is
//       that partial's amplitude, so the petal count is the timbre.
//       height of the head = pitch (Tone.yOf), hue = pitch class on the
//       circle of fifths (Tone.hue). the stem only says where it's rooted.
//
//       the bouquet (garden.ck) writes into a flower every frame:
//         beatHz[k], beatAmt[k]  — petal k is beating with someone: it
//                                  flickers at exactly that many Hz
//         link[k]                — petal k coincides with someone's petal
//       the flower turns that into light and motion. it never makes sound
//       decisions; it only tells its FlowerVoice its level/pan/space.
//
//       life (the teamLab nod: the meadow lives without you):
//         BUD -> MEADOW -> SCATTER -> (reborn elsewhere as a new tone)
//         picked: HELD -> VASE -> GONE (let go into the river)
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck — not run on its own
//-----------------------------------------------------------------------------

// state that every visual reads (and only the managers write)
public class Sky
{
    0.0 => float t;          // seconds since start
    0.0 => float night;      // 0 day .. 1 night
    0.0 => float dawn;       // 0 before first light .. 1 day
    0.0 => float wind;       // 0..1 (bouquet roughness)
    0.0 => float still;      // 0..1 (the bouquet stopped beating)
    0.0 => float empty;      // 0..1 (the room empties: one morning glory)
    0 => int season;         // 0 spring 1 summer 2 autumn 3 winter
    vec2 pointer;            // the listener / the hand
    "" => string font;
    vec3 bg;                 // the paper's color right now
    1 => int showLabels;
}

public class Flower extends GGen
{
    0 => static int NONE;
    1 => static int BUD;
    2 => static int MEADOW;
    3 => static int SCATTER;
    4 => static int HELD;
    5 => static int VASE;
    6 => static int GONE;

    NONE => int state;
    -1 => int myId;
    -1 => int plot;              // meadow plot (when rooted in the meadow)
    Species @ sp;
    -1 => int spIdx;
    FlowerVoice voice;
    Sky @ sky;

    60.0 => float midi;          // continuous: dragging glides it
    60.0 => float midiTarget;    // negotiation target (a just ratio)
    0.0 => float glide;          // glide rate (0 = not gliding)
    "" => string ratio;          // ratio it settled into ("3:2"), shown briefly
    0.0 => float ratioShow;

    vec2 root; vec2 head; vec2 headVel;
    0.0 => float stemLen;
    0.0 => float lean;           // vase only: head x offset from the vase mouth
    0.0 => float leanPull;       // consonant flowers lean toward each other
    0.0 => float bloom;          // 0 closed .. 1 open
    0.0 => float wait;           // seconds before a bud starts to grow
    0.0 => float age; 60.0 => float life;
    0.0 => float hover;          // 0..1 the pointer is near
    0.0 => float level;          // 0..1 how loud it is right now (light = sound)
    0 => int dragging;
    0.0 => float vaseTime;       // seconds since it was arranged
    0.0 => float sway; 0.0 => float seed;
    Spring pop;                  // pick / place / snap squash
    float beatHz[8]; float beatAmt[8]; float link[8];
    0.0 => float hue; 0.0 => float hueShown;

    // pictures
    GGen headG; GGen arm[8]; GMesh @ petal[8]; FlatMaterial pm[8];
    GMesh @ center; FlatMaterial cm;
    GLines stem; vec2 stemPts[10];
    GMesh @ leaf; FlatMaterial lm;
    GText label;

    fun void setup( int i, Mixer m, Sky s, Geometry roundG, Geometry pointG, Geometry leafG, Geometry dotG )
    {
        i => myId; s @=> sky;
        voice.setup( m );
        headG --> this;
        for( 0 => int k; k < 8; k++ )
        {
            arm[k] --> headG;
            pm[k].transparent( 1 ); pm[k].alpha( 0.84 );
            new GMesh( roundG, pm[k] ) @=> petal[k];
            petal[k] --> arm[k];
            0.001 * k => petal[k].posZ;
        }
        new GMesh( dotG, cm ) @=> center; center --> headG; center.posZ( 0.02 ); center.sca( 0.07 );
        stem --> this; stem.width( 0.03 );
        lm.transparent( 1 ); lm.alpha( 0.9 );
        new GMesh( leafG, lm ) @=> leaf; leaf --> this;
        label --> this; label.font( sky.font ); label.sca( 0.17 ); label.controlPoints( @(0.5, 0) );
        label.color( @(0.1, 0.1, 0.1) ); label.alpha( 0 );
        // remember both petal shapes: the species picks one
        roundG @=> rg; pointG @=> pg;
        hide();
    }
    Geometry @ rg; Geometry @ pg;

    fun void hide() { 0.0 => this.sca; voice.disconnect(); }

    // born: a new tone in the meadow (or loaded from a keepsake)
    fun void born( Acoustics ac, int species, float m, vec2 r, float len )
    {
        species => spIdx; ac.sp[species] @=> sp;
        m => midi; m => midiTarget; 0 => glide;
        r => root; len => stemLen;
        @(root.x, root.y + stemLen) => head; @(0, 0) => headVel;
        0 => bloom; 0 => wait; 0 => age; Rnd.f( 45, 90 ) => life;
        Rnd.f( 0, 100 ) => seed;
        0 => lean; 0 => leanPull; 0 => dragging; 0 => hover; 0 => level;
        "" => ratio; 0 => ratioShow;
        for( 0 => int k; k < 8; k++ ) { 0 => beatAmt[k]; 0 => link[k]; 0 => beatHz[k]; }
        voice.species( sp );
        voice.freq( Tone.hz( midi ) );
        voice.thin( sp.n );
        voice.set( 0, 0, 0 );
        voice.connect();
        Tone.hue( midi ) => hue; hue => hueShown;
        for( 0 => int k; k < 8; k++ )
        {
            if( k < sp.n )
            {
                petal[k].geometry( sp.pointy ? pg : rg );
                // petal k = partial k: evenly around, slightly spiralled
                (2 * pi * k / sp.n) + 0.35 => float a;
                arm[k].rotZ( a );
                Math.sqrt( sp.amp[k] / sp.amp[0] ) => float l;
                0.18 + 0.82 * l => l;
                petal[k].sca( @(l, l * sp.petalW, 1) );
            }
            else petal[k].sca( 0.0 );
        }
        1.0 => this.sca;
        BUD => state;
        label.text( sp.name + " · " + Tone.name( midi ) );
    }

    fun float f0() { return Tone.hz( midi ); }
    fun int partials() { return sp.n; }
    fun float partialHz( int k ) { return voice.partialHz( k ); }
    fun float partialAmp( int k ) { return sp.amp[k] * Ease.clamp( voice.mask - k, 0, 1 ); }
    fun int wild() { return sp.wild > 0; }
    fun float headR() { return 0.55 * bloom + 0.1; }
    fun vec2 tip( int k )
    {
        // world position of petal k's tip (threads of light attach here)
        (2 * pi * k / sp.n) + 0.35 + headG.rotZ() => float a;
        Math.sqrt( sp.amp[k] / sp.amp[0] ) => float l; 0.18 + 0.82 * l => l;
        l * headG.scaX() => l;
        return @( head.x + Math.cos( a ) * l, head.y + Math.sin( a ) * l );
    }
    fun int contains( vec2 p )
    {
        if( state != MEADOW && state != VASE && state != BUD ) return 0;
        p.x - head.x => float dx; p.y - head.y => float dy;
        return dx * dx + dy * dy < headR() * headR() * 1.2;
    }

    // ---- per frame -----------------------------------------------------------
    // the managers call this (not auto-update), after they've written the
    // relations, so what you see is this frame's acoustics.
    fun void draw( float dt )
    {
        if( state == NONE ) return;
        age + dt => age;
        pop.step( dt );

        // pitch glides toward its negotiated ratio: you hear the beating slow
        if( glide > 0 && !dragging )
        {
            Ease.toward( midi, midiTarget, glide, dt ) => midi;
            if( Math.fabs( midi - midiTarget ) < 0.0005 ) { midiTarget => midi; 0 => glide; }
            voice.freq( Tone.hz( midi ) );
        }
        Tone.hue( midi ) => hue;
        // hue moves around the circle the short way
        hue - hueShown => float dh; while( dh > 0.5 ) 1 -=> dh; while( dh < -0.5 ) 1 +=> dh;
        hueShown + dh * Math.min( 1, dt * 4 ) => hueShown;

        // --- where am I ---
        if( state == BUD || state == MEADOW || state == SCATTER )
        {
            // meadow heads sit at the height of their pitch (with wind)
            Ease.wobble( sky.t * (0.6 + sky.wind), seed ) * (0.04 + 0.22 * sky.wind) * (1 - sky.still) => sway;
            // buds grow up out of the grass; scattering flowers droop
            1.0 => float g;
            if( state == BUD ) Ease.smooth( bloom * 1.2 ) => g;
            if( state == SCATTER ) 0.4 + 0.6 * bloom => g;
            @( root.x + sway * stemLen * 0.4, root.y + (Tone.yOf( midi ) - root.y) * g ) => head;
            head.y - root.y => stemLen;
        }
        else if( state == VASE )
        {
            vaseTime + dt => vaseTime;
            if( !dragging )
            {
                Ease.wobble( sky.t * (0.5 + sky.wind * 1.5), seed ) * (0.02 + 0.18 * sky.wind) * (1 - sky.still) => sway;
                @( root.x + lean + leanPull + sway, Tone.yOf( midi ) ) => vec2 target;
                // spring toward place: overshoot when it's set down
                headVel + ((target - head) * 60.0 - headVel * 11.0) * Math.min( dt, 1.0 / 30 ) => headVel;
                head + headVel * dt => head;
            }
        }
        // HELD: the hand sets head; the stem hangs below it

        // --- bloom ---
        if( state == BUD && wait > 0 ) { wait - dt => wait; 0 => bloom; }
        else if( state == BUD ) { Ease.toward( bloom, 1, 0.8, dt ) => bloom; if( bloom > 0.97 ) MEADOW => state; }
        else if( state == SCATTER || state == GONE ) Ease.toward( bloom, 0, 3.5, dt ) => bloom;
        else Ease.toward( bloom, 1, 3, dt ) => bloom;
        if( state == MEADOW && sky.empty > 0 ) bloom * (1 - 0.85 * sky.empty) => bloom;

        // --- light (petal color = pitch class; brightness = sound) ---
        Col.hsv( hueShown, 0.5 - 0.12 * sky.night, 0.86 ) => vec3 base;
        1.0 + sky.night * (0.15 + 2.4 * level) => float glow;
        (1.0 + 0.25 * hover + pop.x) * (0.55 + 0.45 * bloom) => float s;
        // in the meadow they're smaller; in the vase you look closer
        if( state != VASE && state != HELD ) 0.74 * s => s;
        if( state == HELD ) s * 1.12 => s;
        headG.sca( s );
        // the whole head trembles with the bouquet's roughness (not in stillness)
        headG.rotZ( 0.25 * sway + (state == VASE ? 0.03 * Math.sin( sky.t * 23 + seed ) * sky.wind : 0.0) );
        for( 0 => int k; k < sp.n; k++ )
        {
            1.0 => float b;
            // beating: the petal flickers at the true beat rate |f1 - f2|
            if( beatAmt[k] > 0.001 )
                1.0 - Ease.clamp( beatAmt[k], 0, 1 ) * 0.55 * (0.5 - 0.5 * Math.cos( 2 * pi * beatHz[k] * sky.t )) => b;
            // coinciding partials: the petal is lit, steady
            b * (1.0 + 0.35 * link[k] * (1 + sky.night)) => b;
            pm[k].color( base * glow * b );
            pm[k].alpha( (0.82 + 0.1 * link[k]) * Ease.clamp( bloom * 1.5, 0, 1 ) );
            // a petal that's beating also shivers
            arm[k].rotZ( (2 * pi * k / sp.n) + 0.35 + beatAmt[k] * 0.06 * Math.sin( 2 * pi * beatHz[k] * sky.t ) );
        }
        cm.color( Col.mix( Col.mix( Col.hex( 0x2a2622 ), Col.hex( 0xffd9a0 ) * 2.0, sky.night * level ), sky.bg,
                           (state == MEADOW || state == BUD) ? 0.95 * sky.empty : 0.0 ) );

        // --- stem: a soft curve from root to head ---
        drawStem();
        Col.mix( Col.hex( 0x2b2a26 ), Col.hex( 0x3b4660 ), sky.night ) => vec3 ink;
        // the room empties: meadow stems fade into the paper
        stem.color( Col.mix( ink, sky.bg, (state == MEADOW || state == BUD) ? 0.94 * sky.empty : 0.0 ) );
        lm.color( Col.mix( Col.hex( 0x6f7a5a ), Col.hex( 0x2a3348 ), sky.night ) );
        lm.alpha( 0.9 * Ease.clamp( stemLen, 0, 1 ) * (state == MEADOW ? 1 - sky.empty : 1.0) );

        // --- label (only when you lean in) ---
        if( ratioShow > 0 ) ratioShow - dt => ratioShow;
        Math.max( hover, Ease.clamp( ratioShow, 0, 1 ) ) => float la;
        if( !sky.showLabels ) 0 => la;
        if( state == MEADOW || state == BUD ) la * (1 - sky.empty) => la;
        label.pos( @(head.x - this.posX(), head.y + 0.75 * s, 0.3) );
        label.color( Col.mix( Col.hex( 0x3a3530 ), Col.hex( 0xc9c3d8 ), sky.night ) );
        label.alpha( la * 0.85 );
        if( ratioShow > 0 ) label.text( ratio );
        else label.text( sp.name + " · " + Tone.name( midi ) );

        headG.pos( @(head.x, head.y, 0) );
    }

    fun void drawStem()
    {
        // quadratic bezier: root -> control -> head. the control point sits
        // under the head so stems arc like real ones; held stems hang.
        vec2 c;
        if( state == HELD ) @( head.x - headVel.x * 0.05, head.y - stemLen * 0.6 ) => c;
        else @( root.x, root.y + (head.y - root.y) * 0.55 ) => c;
        vec2 r;
        if( state == HELD ) @( head.x - headVel.x * 0.12, head.y - stemLen ) => r; else root => r;
        for( 0 => int i; i < 10; i++ )
        {
            i / 9.0 => float u;
            (1 - u) * (1 - u) => float a; 2 * (1 - u) * u => float b; u * u => float cc;
            @( a * r.x + b * c.x + cc * head.x, a * r.y + b * c.y + cc * head.y ) => stemPts[i];
        }
        stem.positions( stemPts );
        // one leaf, a third of the way up
        stemPts[3] => vec2 lp;
        leaf.pos( @(lp.x, lp.y, -0.01) );
        leaf.rotZ( 0.6 + 0.3 * Math.sin( seed ) + sway );
        leaf.sca( @(0.5 * Ease.clamp( bloom * 2, 0, 1 ), 0.16, 1) );
    }
}
