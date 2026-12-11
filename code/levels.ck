//-----------------------------------------------------------------------------
// name: levels.ck
// desc: Levels — the day, the words, and the five hidden things.
//
//   the day:   dawn -> day -> (you let the bouquet go) -> dusk -> night ->
//              (click) -> a new dawn, the meadow regrown.
//   letting go: each flower dissolves into petals that float down the river;
//              you hear it as a cloud of grains at that bouquet's partials.
//   hidden (the small flower in the top-right corner fills one petal each):
//     静 stillness        3+ flowers, nothing beating: the wind stops
//     朝顔 one morning glory  fill the vase (4+), then take away all but one
//     四季 seasons         pick three flowers, each a fifth above the last
//     夜 night garden      let a bouquet go; at night its partials are fireflies
//     生 the meadow lives  watch a flower you didn't pick scatter and regrow
//   keepsake:  letting go presses the bouquet: keepsakes/bouquet-N.txt (+ .png)
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck — not run on its own
//-----------------------------------------------------------------------------

public class Levels extends GGen
{
    0 => static int DAWN; 1 => static int DAY; 2 => static int DUSK; 3 => static int NIGHT;
    DAWN => int phase;
    0.0 => float phaseT;
    Sky @ sky; Paper @ paper; Meadow @ meadow; Vase @ vase; Particles @ parts;
    Fireflies @ flies; Mixer @ mix; Acoustics @ ac; Flower @ fl[];

    int found[5];
    [ "stillness", "one morning glory", "seasons", "night garden", "the meadow lives" ] @=> string LNAME[];
    [ "静", "朝顔", "四季", "夜", "生" ] @=> string LKANJI[];
    [ "three flowers that agree, and nothing else.",
      "fill the vase. then take away all but one.",
      "pick three flowers, each a fifth above the last.",
      "let the whole bouquet go, and wait for dark.",
      "watch a flower you didn't pick." ] @=> string LHINT[];
    [ "spring", "summer", "autumn", "winter" ] @=> string SEASON[];
    [ "春", "夏", "秋", "冬" ] @=> string SEASONK[];
    [ "no wind. / the vase keeps / one long breath.",
      "nothing beats. / the flowers have / agreed on the room.",
      "a held chord — / the grass forgets / which way it leans." ] @=> string POEM[];
    0 => int poemN;

    // words on screen
    GText title; GText sub; GText hint; GText poem; GText note; GText seasonT; GText helpT;
    0.0 => float titleA; 0.0 => float hintA; 0.0 => float poemA; 0.0 => float noteA; 0.0 => float seasonA;
    "" => string hintWant; 0.0 => float noteT;
    0 => int showHelp;
    0 => int endCard;           // the film's last shot: the title comes back
    // the corner flower: one petal per hidden thing
    GGen corner; GMesh @ cp[5]; FlatMaterial cpm[5]; GMesh @ cc; FlatMaterial ccm;
    0.0 => float cornerHover;
    // onboarding
    0 => int taught; 0.0 => float teachT; 0 => int beatTold;
    // seasons: the last three picks
    int picks[0];
    // stillness + glory
    0 => int isStill; 0 => int glory;
    0 => int keepN;
    0 => int arranged;          // ever put something in the vase
    0.0 => float letGoT; 0 => int letGoing;
    0.0 => float seasonParticleT;
    "" => string dir;

    fun void setup( Sky s, Paper p, Meadow m, Vase v, Particles pt, Fireflies ff, Mixer mx, Acoustics a, Flower f[], Geometry petalG, Geometry dotG )
    {
        s @=> sky; p @=> paper; m @=> meadow; v @=> vase; pt @=> parts; ff @=> flies; mx @=> mix; a @=> ac; f @=> fl;
        [ title, sub, hint, poem, note, seasonT, helpT ] @=> GText T[];
        for( 0 => int i; i < T.size(); i++ ) { T[i] --> this; T[i].font( sky.font ); T[i].alpha( 0 ); T[i].posZ( 2 ); }
        title.text( "花音" ); title.sca( 1.5 );
        sub.text( "kanon · a meadow of overtones" ); sub.sca( 0.2 );
        hint.sca( 0.22 ); hint.controlPoints( @(0, 0.5) );
        poem.sca( 0.28 ); poem.maxWidth( 30 ); poem.align( 1 );
        note.sca( 0.2 ); note.controlPoints( @(1, 0.5) );
        seasonT.sca( 0.5 );
        helpT.sca( 0.2 ); helpT.controlPoints( @(0, 1) ); helpT.maxWidth( 40 );
        helpT.text( "花音 — how to play\n\n"
            + "move      listen: the flowers nearest you are loudest\n"
            + "click     pick a flower (it plucks). carry it.\n"
            + "drop      in the alcove: it joins the vase\n"
            + "          in the meadow: it is replanted\n"
            + "          in the river: you let it go\n"
            + "in vase   drag up/down: retune (height = pitch)\n"
            + "          drag sideways: lean (pan, and space)\n"
            + "          let go of it: it settles into a just ratio\n"
            + "hold vase let the whole bouquet go (dusk)\n"
            + "night     click anywhere for morning\n\n"
            + "h help   f fullscreen   s press a keepsake   o open the last one\n"
            + "p screenshot   r record   tab next season   l let go\n\n"
            + "five things are hidden. the small flower, top right, keeps count." );
        corner --> this;
        for( 0 => int i; i < 5; i++ )
        {
            cpm[i].transparent( 1 );
            new GMesh( petalG, cpm[i] ) @=> cp[i]; cp[i] --> corner;
            cp[i].rotZ( pi / 2 + 2 * pi * i / 5 ); cp[i].sca( @(0.2, 0.09, 1) );
        }
        new GMesh( dotG, ccm ) @=> cc; cc --> corner; cc.sca( 0.035 ); cc.posZ( 0.01 );
    }
    fun void layout()
    {
        // the title hangs in the empty alcove, like a scroll
        title.pos( @(paper.vaseX, 2.5, 2) ); sub.pos( @(paper.vaseX, 1.35, 2) );
        (paper.meadowL() + paper.meadowR()) / 2 => float mc;
        hint.pos( @(-paper.halfW + 2.5, 4.55, 2) );
        poem.pos( @(mc + 0.7, 3.85, 2) );
        note.pos( @(paper.halfW - 0.95, 4.55, 2) );
        seasonT.pos( @(mc, 2.9, 2) );
        helpT.pos( @(-paper.halfW + 0.6, 4.3, 2.5) );
        corner.pos( @(paper.halfW - 0.45, 4.55, 2) );
    }
    fun int onCorner( vec2 p ) { return p.x > paper.halfW - 0.85 && p.y > 4.15; }

    fun void say( string s ) { note.text( s ); 4.0 => noteT; }
    fun void find( int i )
    {
        if( found[i] ) return;
        1 => found[i];
        say( LKANJI[i] + "  " + LNAME[i] );
        <<< "[kanon] found:", LNAME[i] >>>;
    }
    fun int foundCount() { 0 => int n; for( 0 => int i; i < 5; i++ ) found[i] +=> n; return n; }

    // --- events from Input -------------------------------------------------------
    fun void onPick( float midi )
    {
        picks << (Math.round( midi ) $ int);
        if( picks.size() > 3 ) picks.popFront();
        if( picks.size() == 3 )
        {
            ((picks[1] - picks[0]) % 12 + 12) % 12 => int a;
            ((picks[2] - picks[1]) % 12 + 12) % 12 => int b;
            if( a == 7 && b == 7 ) { nextSeason(); picks.clear(); }
        }
        if( phase == DAWN ) { DAY => phase; }
    }
    fun void onArrange() { 1 => arranged; }
    fun void nextSeason()
    {
        (sky.season + 1) % 4 => sky.season;
        meadow.turn();
        seasonT.text( SEASONK[sky.season] + "  " + SEASON[sky.season] );
        7.0 => seasonA;
        find( 2 );
    }

    // one flower into the river
    fun void release( Flower f )
    {
        if( vase.has( f.myId ) ) vase.remove( f );
        Flower.GONE => f.state;
        float hz[0]; float am[0];
        for( 0 => int k; k < f.sp.n; k++ )
        {
            f.tip( k ) => vec2 tp;
            Col.hsv( f.hueShown, 0.5, 0.86 ) => vec3 c;
            parts.spawn( tp, @(Rnd.f( -0.3, 0.3 ), Rnd.f( 0, 0.6 )), c, 0.26, Rnd.f( 7, 12 ), Particles.RIVER );
            flies.remember( f.partialHz( k ), Col.hsv( f.hueShown, 0.35, 1.0 ) );
            hz << f.partialHz( k ); am << f.partialAmp( k );
        }
        f.voice.lvl.duration( 2.5::second );
        f.voice.set( 0, f.voice.pan.pan(), 0.6 );
        spork ~ cloud( hz, am, 4.0, f.head.x / paper.halfW );
        fading << f; fadeT << 0.0;
    }
    // flowers on their way down the river (drawn by the sim until they're gone)
    Flower @ fading[0]; float fadeT[0];
    fun void fadeStep( float dt )
    {
        Flower @ keepF[0]; float keepT[0];
        for( 0 => int i; i < fading.size(); i++ )
        {
            fadeT[i] + dt => float t;
            fading[i].draw( dt );
            if( t < 3.0 && fading[i].state == Flower.GONE ) { keepF << fading[i]; keepT << t; }
            else if( fading[i].state == Flower.GONE ) { fading[i].hide(); Flower.NONE => fading[i].state; }
        }
        keepF @=> fading; keepT @=> fadeT;
    }
    // the granular cloud: sparse, then dense, then gone
    fun void cloud( float hz[], float am[], float secs, float panC )
    {
        if( hz.size() == 0 ) return;
        now => time t0;
        while( now - t0 < secs::second )
        {
            ((now - t0) / second) / secs => float u;
            Math.sin( pi * u ) => float s;
            Math.random2( 0, hz.size() - 1 ) => int i;
            spork ~ mix.grain( hz[i], 0.09 * Math.sqrt( am[i] ) * (0.4 + s), Math.random2f( 120, 520 )::ms,
                               Ease.clamp( panC + Math.random2f( -0.6, 0.6 ), -1, 1 ), 0.9 );
            (1.0 / (5 + 45 * s * s))::second => now;
        }
    }
    // the whole bouquet: press a keepsake, then dusk
    fun void letGo()
    {
        if( vase.count == 0 || letGoing ) return;
        pressKeepsake( 1 );
        1 => letGoing; 0 => letGoT;
    }
    fun void letGoNow()
    {
        float ids[0];
        for( 0 => int i; i < vase.count; i++ ) ids << vase.in[i];
        for( 0 => int i; i < ids.size(); i++ ) release( fl[ids[i] $ int] );
        0 => glory;
        DUSK => phase; 0 => phaseT;
    }
    fun void morning()
    {
        if( phase != NIGHT ) return;
        DAWN => phase; 0 => phaseT;
        flies.sleep();
        meadow.turn();
    }
    fun void endGlory()
    {
        if( !glory ) return;
        0 => glory; 1 => vase.peak;
    }

    // --- keepsakes: a bouquet pressed into a text file --------------------------
    fun string keepPath( int n ) { return dir + "keepsakes/bouquet-" + Std.itoa( n ) + ".txt"; }
    fun int exists( string path ) { FileIO f; f.open( path, FileIO.READ ); f.good() => int g; f.close(); return g; }
    fun void pressKeepsake( int withShot )
    {
        if( vase.count == 0 ) { say( "the vase is empty." ); return; }
        1 => int n; while( exists( keepPath( n ) ) ) n++;
        FileIO out; out.open( keepPath( n ), FileIO.WRITE );
        if( !out.good() ) { say( "couldn't write keepsakes/ (does the folder exist?)" ); return; }
        out <= "# 花音 keepsake — a pressed bouquet. one flower per line: species midi lean" <= IO.newline();
        out <= "season " <= sky.season <= IO.newline();
        for( 0 => int i; i < vase.count; i++ )
        {
            fl[vase.in[i]] @=> Flower f;
            out <= "flower " <= f.spIdx <= " " <= f.midi <= " " <= f.lean <= IO.newline();
        }
        out.close();
        n => keepN;
        say( "pressed: keepsakes/bouquet-" + Std.itoa( n ) + ".txt" );
        if( withShot ) 1 => wantShot;
    }
    0 => int wantShot;   // main.ck takes the picture (it owns the Shot)
    fun int openKeepsake( string path, Meadow m )
    {
        FileIO in; in.open( path, FileIO.READ );
        if( !in.good() ) return 0;
        // clear the vase back into nothing
        while( vase.count > 0 ) { fl[vase.in[0]] @=> Flower f; vase.remove( f ); f.hide(); Flower.NONE => f.state; }
        while( in.more() )
        {
            in.readLine() => string line;
            StringTokenizer tok; tok.set( line );
            if( !tok.more() ) continue;
            tok.next() => string w;
            if( w == "season" ) { tok.next() => Std.atoi => sky.season; }
            else if( w == "flower" )
            {
                tok.next() => Std.atoi => int s; tok.next() => Std.atof => float midi; tok.next() => Std.atof => float lean;
                m.freeFlower() => int i;
                if( i < 0 ) break;
                fl[i].born( ac, s, midi, @(paper.vaseX, paper.mouthY), Tone.yOf( midi ) - paper.mouthY );
                vase.add( fl[i], paper.vaseX + lean );
                // pressed flowers already agree; don't renegotiate them
                5.0 => fl[i].vaseTime;
                1.0 => fl[i].bloom;
            }
        }
        in.close();
        return 1;
    }

    // --- per frame ----------------------------------------------------------------------
    fun void frame( float dt, int holdingSomething )
    {
        phaseT + dt => phaseT;
        fadeStep( dt );
        // the day
        if( phase == DAWN )
        {
            Ease.toward( sky.dawn, 1, 0.35, dt ) => sky.dawn;
            Ease.toward( sky.night, 0, 0.5, dt ) => sky.night;
            Ease.toward( meadow.density, 1, 1.0, dt ) => meadow.density;
            if( phaseT > 9 ) DAY => phase;
        }
        else if( phase == DAY ) { Ease.toward( sky.dawn, 1, 0.5, dt ) => sky.dawn; Ease.toward( sky.night, 0, 0.5, dt ) => sky.night; }
        else if( phase == DUSK )
        {
            Ease.toward( sky.night, 1, 0.32, dt ) => sky.night;
            if( sky.night > 0.85 )
            {
                NIGHT => phase; 0 => phaseT;
                flies.wake();
                if( flies.count > 0 ) find( 3 );
            }
        }
        else if( phase == NIGHT )
        {
            Ease.toward( sky.night, 1, 0.5, dt ) => sky.night;
            if( phaseT > 60 ) morning();
        }
        // letting go: a beat for the keepsake picture, then the river
        if( letGoing ) { letGoT + dt => letGoT; if( letGoT > 0.25 ) { 0 => letGoing; letGoNow(); } }

        // stillness: the wind stops, the grass holds, a line of words
        if( vase.stillFor > 1.5 && !isStill )
        {
            1 => isStill; find( 0 );
            poem.text( POEM[poemN % POEM.size()] ); poemN++;
        }
        if( vase.stillFor == 0 && isStill ) 0 => isStill;
        Ease.toward( sky.still, isStill ? 1.0 : 0.0, isStill ? 1.1 : 3.0, dt ) => sky.still;
        // wind = the bouquet's roughness (and a little of its own)
        (vase.tension + 0.05) * (1 - sky.still) => float w;
        if( vase.count == 0 ) 0.08 + 0.04 * Math.sin( sky.t * 0.2 ) => w;
        Ease.toward( sky.wind, w, 1.5, dt ) => sky.wind;
        mix.wind( sky.wind * (1 - 0.6 * sky.night) * (1 - sky.empty), sky.t );

        // one morning glory: everything else leaves the room
        if( !glory && vase.count == 1 && vase.peak >= 4 && phase != DUSK && !letGoing )
        {
            1 => glory; find( 1 );
            poem.text( "rikyu cut every morning glory in his garden but one." );
        }
        if( glory && vase.count != 1 ) endGlory();
        Ease.toward( sky.empty, glory ? 1.0 : 0.0, glory ? 0.7 : 1.5, dt ) => sky.empty;

        // the meadow lives
        if( meadow.sawScatter ) find( 4 );

        // season weather
        seasonParticleT - dt => seasonParticleT;
        if( seasonParticleT <= 0 )
        {
            if( sky.season == 0 ) { 1.1 => seasonParticleT; parts.spawn( @(Rnd.f( -paper.halfW, paper.alcoveL ), 5.2), @(0.2, -0.2), Col.hex( 0xf0c6c8 ), 0.12, 14, Particles.DRIFT ); }
            else if( sky.season == 2 ) { 0.9 => seasonParticleT; parts.spawn( @(Rnd.f( -paper.halfW, paper.alcoveL ), 5.2), @(0.3, -0.4), Col.hex( 0xc77a3c ), 0.16, 14, Particles.LEAF ); }
            else if( sky.season == 3 ) { 0.12 => seasonParticleT; parts.spawn( @(Rnd.f( -paper.halfW, paper.halfW ), 5.2), @(0, -0.4), Col.hex( 0xffffff ), 0.035, 16, Particles.SNOW ); }
            else 1.0 => seasonParticleT;
        }

        teach( dt, holdingSomething );
        words( dt );
    }

    // quiet, one line at a time, and only until you've done the thing
    fun void teach( float dt, int holding )
    {
        teachT + dt => teachT;
        "" => string want;
        if( taught == 0 ) { if( teachT > 6 ) "move closer to a flower. listen." => want; if( meadow.hovered >= 0 && teachT > 7.5 ) { 1 => taught; 0 => teachT; } }
        else if( taught == 1 ) { "click to pick one. carry it to the vase." => want; if( vase.count > 0 ) { 2 => taught; 0 => teachT; } else if( holding ) "the alcove on the right. let go there." => want; }
        else if( taught == 2 ) { if( teachT > 3 ) "bring it company." => want; if( vase.count > 1 ) { 3 => taught; 0 => teachT; } }
        else if( taught == 3 )
        {
            if( vase.beating > 0.004 ) "the petals that flicker are beating — two partials, a few Hz apart." => want;
            else if( teachT > 2 ) "a thread of light: two petals that are the same frequency." => want;
            if( teachT > 12 ) { 4 => taught; 0 => teachT; }
        }
        else if( taught == 4 ) { "drag a flower up or down in the vase to retune it." => want; if( teachT > 10 ) { 5 => taught; 0 => teachT; } }
        else if( taught == 5 ) { if( vase.count >= 3 ) "hold the vase to let the bouquet go." => want; if( phase == DUSK ) { 6 => taught; 0 => teachT; } }
        else if( taught == 6 && phase == NIGHT ) { if( flies.count > 0 ) "the fireflies are the partials you let go of today. click for morning." => want; else "click for morning." => want; }
        if( phase == DAWN && taught == 6 ) { 7 => taught; }
        if( showHelp ) "" => want;
        want => hintWant;
    }

    fun void words( float dt )
    {
        Col.mix( Col.hex( 0x2b2724 ), Col.hex( 0xd6d2e6 ), sky.night ) => vec3 ink;
        // title only at first light
        Ease.toward( titleA, (sky.t < 8 && !arranged && meadow.hovered < 0) || (sky.t < 3) || endCard ? 1.0 : 0.0, sky.t < 8 ? 1.2 : 2.0, dt ) => titleA;
        title.color( ink ); title.alpha( titleA * 0.92 );
        sub.color( ink ); sub.alpha( titleA * 0.7 );
        // hint fades out, changes, fades back in
        if( hint.text() != hintWant )
        {
            Ease.toward( hintA, 0, 6, dt ) => hintA;
            if( hintA < 0.02 ) hint.text( hintWant );
        }
        else Ease.toward( hintA, hintWant == "" ? 0.0 : 1.0, 2.0, dt ) => hintA;
        hint.color( ink ); hint.alpha( hintA * 0.65 );
        // the poem: stillness or the morning glory
        Ease.toward( poemA, (isStill || glory) ? 1.0 : 0.0, (isStill || glory) ? 0.6 : 2.5, dt ) => poemA;
        poem.color( ink ); poem.alpha( poemA * 0.85 );
        // notes (found, saved)
        noteT - dt => noteT;
        Ease.toward( noteA, noteT > 0 ? 1.0 : 0.0, 3, dt ) => noteA;
        note.color( ink ); note.alpha( noteA * 0.75 );
        seasonA - dt => seasonA;
        seasonT.color( ink ); seasonT.alpha( Ease.clamp( seasonA, 0, 1 ) * 0.85 );
        helpT.color( ink ); helpT.alpha( showHelp ? 0.92 : 0.0 );
        // the corner flower
        for( 0 => int i; i < 5; i++ )
        {
            if( found[i] ) { cpm[i].color( Col.mix( Col.hex( 0xc8442f ), Col.hex( 0xff9a70 ) * 1.6, sky.night ) ); cpm[i].alpha( 0.9 ); }
            else { cpm[i].color( ink ); cpm[i].alpha( 0.13 + 0.15 * cornerHover ); }
        }
        ccm.color( ink );
        if( cornerHover > 0.5 && !showHelp )
        {
            -1 => int nxt; for( 0 => int i; i < 5; i++ ) if( !found[i] && nxt < 0 ) i => nxt;
            if( nxt >= 0 ) hint.text( LHINT[nxt] ) ; else hint.text( "all five. thank you for staying." );
            hint.text() => hintWant; 1 => hintA;
        }
    }
}
