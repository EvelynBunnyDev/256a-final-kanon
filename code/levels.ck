//-----------------------------------------------------------------------------
// name: levels.ck
// desc: Levels: the day, the words, and the five hidden things.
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
//   Levels owns no sound and no flowers of its own. it reads the state the
//   Vase and Meadow already keep (stillFor, peak, sawScatter, ...), decides
//   when something has been found, and drives the Sky's slow values
//   (dawn, night, still, wind, empty) that everything else draws from.
//   it also holds every line of text on screen.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck. not run on its own
//-----------------------------------------------------------------------------

// Levels: the game layer on top of the instrument.
// a GGen so the text and the corner flower can hang in the scene under it.
// main.ck calls setup() once, layout() when the window changes, the on*()
// events from Input, and frame() once per frame.
public class Levels extends GGen
{
    // the four phases of the day
    0 => static int DAWN; 1 => static int DAY; 2 => static int DUSK; 3 => static int NIGHT;
    DAWN => int phase;
    0.0 => float phaseT;        // seconds since the current phase began
    Sky @ sky; Paper @ paper; Meadow @ meadow; Vase @ vase; Particles @ parts;
    Fireflies @ flies; Mixer @ mix; Acoustics @ ac; Flower @ fl[];

    // found[i] is 1 once hidden thing i has been found.
    // order: 0 stillness, 1 morning glory, 2 seasons, 3 night garden, 4 the meadow lives
    int found[5];
    [ "stillness", "one morning glory", "seasons", "night garden", "the meadow lives" ] @=> string LNAME[];
    [ "静", "朝顔", "四季", "夜", "生" ] @=> string LKANJI[];
    // the hint shown when you hover the corner flower: the first one not yet found
    [ "three flowers that agree, and nothing else.",
      "fill the vase. then take away all but one.",
      "pick three flowers, each a fifth above the last.",
      "let the whole bouquet go, and wait for dark.",
      "watch a flower you didn't pick." ] @=> string LHINT[];
    [ "spring", "summer", "autumn", "winter" ] @=> string SEASON[];
    [ "春", "夏", "秋", "冬" ] @=> string SEASONK[];
    // stillness poems, used in turn each time the bouquet goes still
    [ "no wind. / the vase keeps / one long breath.",
      "nothing beats. / the flowers have / agreed on the room.",
      "a held chord — / the grass forgets / which way it leans." ] @=> string POEM[];
    0 => int poemN;             // which poem is next

    // words on screen
    GText title; GText sub; GText hint; GText poem; GText note; GText seasonT; GText helpT;
    // current alpha (0..1) of each line, eased every frame in words()
    0.0 => float titleA; 0.0 => float hintA; 0.0 => float poemA; 0.0 => float noteA; 0.0 => float seasonA;
    // hintWant: the hint teach() wants on screen. noteT: seconds the note has left
    "" => string hintWant; 0.0 => float noteT;
    0 => int showHelp;
    0 => int endCard;           // the film's last shot: the title comes back
    // the corner flower: one petal per hidden thing
    GGen corner; GMesh @ cp[5]; FlatMaterial cpm[5]; GMesh @ cc; FlatMaterial ccm;
    0.0 => float cornerHover;   // 0..1, eased by main.ck while the mouse is over the corner
    // onboarding
    // taught: which step of teach() we are on (0..7). teachT: seconds in that step.
    // beatTold is declared but not used in this file.
    0 => int taught; 0.0 => float teachT; 0 => int beatTold;
    // seasons: the last three picks
    int picks[0];               // rounded midi notes, newest last
    // stillness + glory
    0 => int isStill; 0 => int glory;
    0 => int keepN;             // number of the last keepsake pressed (0 = none this run)
    0 => int arranged;          // ever put something in the vase
    // letGoT: seconds since letGo() was asked for. letGoing: 1 during that short wait
    0.0 => float letGoT; 0 => int letGoing;
    0.0 => float seasonParticleT;   // seconds until the next bit of season weather
    "" => string dir;           // main.ck's folder, so keepsakes land next to the code

    // keep references to the shared scene objects, make the text, and build
    // the corner flower (five petals around a dot). petalG and dotG are the
    // shared geometries from main.ck, so this makes no new geometry.
    fun void setup( Sky s, Paper p, Meadow m, Vase v, Particles pt, Fireflies ff, Mixer mx, Acoustics a, Flower f[], Geometry petalG, Geometry dotG )
    {
        s @=> sky; p @=> paper; m @=> meadow; v @=> vase; pt @=> parts; ff @=> flies; mx @=> mix; a @=> ac; f @=> fl;
        // every line starts invisible and slightly in front of the scene (z = 2)
        [ title, sub, hint, poem, note, seasonT, helpT ] @=> GText T[];
        for( 0 => int i; i < T.size(); i++ ) { T[i] --> this; T[i].font( sky.font ); T[i].alpha( 0 ); T[i].posZ( 2 ); }
        title.text( "花音" ); title.sca( 1.5 );
        sub.text( "kanon · a meadow of overtones" ); sub.sca( 0.2 );
        // control points pick the anchor: hint grows from its left edge, note from its right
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
        // the corner flower: five petals spaced 72 degrees apart, the first pointing up
        corner --> this;
        for( 0 => int i; i < 5; i++ )
        {
            cpm[i].transparent( 1 );
            new GMesh( petalG, cpm[i] ) @=> cp[i]; cp[i] --> corner;
            cp[i].rotZ( pi / 2 + 2 * pi * i / 5 ); cp[i].sca( @(0.2, 0.09, 1) );
        }
        new GMesh( dotG, ccm ) @=> cc; cc --> corner; cc.sca( 0.035 ); cc.posZ( 0.01 );
    }
    // place every line of text in world units, from the Paper's current size.
    // called again when the window changes shape.
    fun void layout()
    {
        // the title hangs in the empty alcove, like a scroll
        title.pos( @(paper.vaseX, 2.5, 2) ); sub.pos( @(paper.vaseX, 1.35, 2) );
        (paper.meadowL() + paper.meadowR()) / 2 => float mc;     // middle of the meadow (x)
        hint.pos( @(-paper.halfW + 2.5, 4.55, 2) );
        poem.pos( @(mc + 0.7, 3.85, 2) );
        note.pos( @(paper.halfW - 0.95, 4.55, 2) );
        seasonT.pos( @(mc, 2.9, 2) );
        helpT.pos( @(-paper.halfW + 0.6, 4.3, 2.5) );
        corner.pos( @(paper.halfW - 0.45, 4.55, 2) );
    }
    // is world point p over the corner flower? (a box a bit larger than the flower)
    fun int onCorner( vec2 p ) { return p.x > paper.halfW - 0.85 && p.y > 4.15; }

    // show a short note at the top right for 4 seconds
    fun void say( string s ) { note.text( s ); 4.0 => noteT; }
    // mark hidden thing i as found (once), announce it, and log it to the console
    fun void find( int i )
    {
        if( found[i] ) return;
        1 => found[i];
        say( LKANJI[i] + "  " + LNAME[i] );
        <<< "[kanon] found:", LNAME[i] >>>;
    }
    // how many of the five have been found (0..5)
    fun int foundCount() { 0 => int n; for( 0 => int i; i < 5; i++ ) found[i] +=> n; return n; }

    // --- events from Input -------------------------------------------------------
    // a flower was picked from the meadow. midi: its pitch (continuous).
    // seasons trigger: keep the last three picks as rounded midi notes.
    // if both steps are 7 semitones mod 12, it is a chain of fifths in any
    // octave, so the season turns. the list is cleared so the next turn
    // needs three fresh picks.
    // the first pick also ends dawn early.
    fun void onPick( float midi )
    {
        picks << (Math.round( midi ) $ int);
        if( picks.size() > 3 ) picks.popFront();
        if( picks.size() == 3 )
        {
            // + 12 then % 12 again, so a step down still gives 0..11
            ((picks[1] - picks[0]) % 12 + 12) % 12 => int a;
            ((picks[2] - picks[1]) % 12 + 12) % 12 => int b;
            if( a == 7 && b == 7 ) { nextSeason(); picks.clear(); }
        }
        if( phase == DAWN ) { DAY => phase; }
    }
    // a flower went into the vase. after this the title no longer waits around.
    fun void onArrange() { 1 => arranged; }
    // turn to the next season: the sky and meadow change, the season's name
    // shows for a few seconds (seasonA counts down from 7), and it counts as found.
    // tab calls this directly too, so the key also finds 四季.
    fun void nextSeason()
    {
        (sky.season + 1) % 4 => sky.season;
        meadow.turn();
        seasonT.text( SEASONK[sky.season] + "  " + SEASON[sky.season] );
        7.0 => seasonA;
        find( 2 );
    }

    // one flower into the river
    // f leaves the vase (if it was there) and is marked GONE. each petal
    // becomes a river particle at its tip (lives 7..12 s) and its partial is
    // remembered by the fireflies for tonight. the voice fades out over 2.5 s
    // while its reverb send rises to 0.6, so it recedes into the room.
    // a 4 second grain cloud plays the flower's partials, panned where it was.
    fun void release( Flower f )
    {
        if( vase.has( f.myId ) ) vase.remove( f );
        Flower.GONE => f.state;
        float hz[0]; float am[0];   // the partials (Hz) and their amplitudes, for the cloud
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
    // fadeT[i]: seconds since fading[i] was released
    Flower @ fading[0]; float fadeT[0];
    // keep drawing released flowers for 3 seconds so they visibly dissolve,
    // then hide them and free their slot (state NONE). a flower that was
    // reused in the meadow during that time (state no longer GONE) is just
    // dropped from the list. the arrays are rebuilt each frame.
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
    // hz/am: the partials to draw from (Hz, amplitude). secs: how long.
    // panC: the cloud's center pan (-1..1).
    // s = sin(pi * u) goes 0 -> 1 -> 0 over the cloud. it shapes both the
    // loudness and the density: the gap between grains is 1 / (5 + 45 s^2)
    // seconds, so about 5 grains a second at the edges and 50 in the middle.
    // each grain picks a random partial, lasts 120..520 ms, sits within
    // +/- 0.6 of the center pan, and is mostly wet (0.9) so it sounds far off.
    // sqrt of the amplitude keeps the quiet upper partials audible.
    fun void cloud( float hz[], float am[], float secs, float panC )
    {
        if( hz.size() == 0 ) return;
        now => time t0;
        while( now - t0 < secs::second )
        {
            ((now - t0) / second) / secs => float u;    // 0..1 through the cloud
            Math.sin( pi * u ) => float s;
            Math.random2( 0, hz.size() - 1 ) => int i;
            spork ~ mix.grain( hz[i], 0.09 * Math.sqrt( am[i] ) * (0.4 + s), Math.random2f( 120, 520 )::ms,
                               Ease.clamp( panC + Math.random2f( -0.6, 0.6 ), -1, 1 ), 0.9 );
            (1.0 / (5 + 45 * s * s))::second => now;
        }
    }
    // the whole bouquet: press a keepsake, then dusk
    // the release itself waits 0.25 s (see frame()), so the keepsake
    // screenshot catches the bouquet still in the vase.
    // does nothing if the vase is empty or a let go is already pending.
    fun void letGo()
    {
        if( vase.count == 0 || letGoing ) return;
        pressKeepsake( 1 );
        1 => letGoing; 0 => letGoT;
    }
    // release every flower in the vase and start dusk.
    // the ids are copied first because release() removes flowers from vase.in.
    fun void letGoNow()
    {
        float ids[0];
        for( 0 => int i; i < vase.count; i++ ) ids << vase.in[i];
        for( 0 => int i; i < ids.size(); i++ ) release( fl[ids[i] $ int] );
        0 => glory;
        DUSK => phase; 0 => phaseT;
    }
    // night -> a new dawn: the fireflies go out (and forget their partials)
    // and the meadow regrows. only works at night.
    fun void morning()
    {
        if( phase != NIGHT ) return;
        DAWN => phase; 0 => phaseT;
        flies.sleep();
        meadow.turn();
    }
    // leave the morning glory state. setting vase.peak to 1 means the vase
    // has to be filled to 4 again before the glory can come back.
    fun void endGlory()
    {
        if( !glory ) return;
        0 => glory; 1 => vase.peak;
    }

    // --- keepsakes: a bouquet pressed into a text file --------------------------
    // path of keepsake number n
    fun string keepPath( int n ) { return dir + "keepsakes/bouquet-" + Std.itoa( n ) + ".txt"; }
    // 1 if a file can be opened for reading at path
    fun int exists( string path ) { FileIO f; f.open( path, FileIO.READ ); f.good() => int g; f.close(); return g; }
    // write the vase to the next free keepsakes/bouquet-N.txt (N never overwrites).
    // one line for the season, then one line per flower: species index,
    // midi (continuous, so a just retuning survives), lean (world units).
    // withShot: ask main.ck to save a matching png.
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
    // read a keepsake back into the vase. m: the meadow to borrow free flower slots from.
    // returns 1 if the file opened, 0 if not. lines it doesn't know
    // (like the # comment) are skipped. stops early if the meadow has no free slot.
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
                // born at the vase mouth, with a stem long enough to reach its pitch height
                fl[i].born( ac, s, midi, @(paper.vaseX, paper.mouthY), Tone.yOf( midi ) - paper.mouthY );
                vase.add( fl[i], paper.vaseX + lean );
                // pressed flowers already agree; don't renegotiate them
                // (the Vase retunes a new flower when its vaseTime crosses 1.2 s,
                // so starting at 5 skips that, and bloom 1 skips the opening)
                5.0 => fl[i].vaseTime;
                1.0 => fl[i].bloom;
            }
        }
        in.close();
        return 1;
    }

    // --- per frame ----------------------------------------------------------------------
    // dt: seconds since the last frame. holdingSomething: 1 if a flower is in hand.
    // all the slow values go through Ease.toward, an exponential approach
    // whose rate is per second: bigger is faster.
    fun void frame( float dt, int holdingSomething )
    {
        phaseT + dt => phaseT;
        fadeStep( dt );
        // the day
        // dawn: light comes up and the meadow fills in. it ends on the first
        // pick (onPick) or after 9 seconds, whichever is first.
        if( phase == DAWN )
        {
            Ease.toward( sky.dawn, 1, 0.35, dt ) => sky.dawn;
            Ease.toward( sky.night, 0, 0.5, dt ) => sky.night;
            Ease.toward( meadow.density, 1, 1.0, dt ) => meadow.density;
            if( phaseT > 9 ) DAY => phase;
        }
        // day: hold the light. it lasts until you let the bouquet go.
        else if( phase == DAY ) { Ease.toward( sky.dawn, 1, 0.5, dt ) => sky.dawn; Ease.toward( sky.night, 0, 0.5, dt ) => sky.night; }
        // dusk: night falls slowly (rate 0.32, about 6 s to reach 0.85).
        // at 0.85 it is night: the fireflies wake with the released partials.
        // night garden trigger: there were partials to remember.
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
        // night: a click brings morning, or it comes by itself after 60 s
        else if( phase == NIGHT )
        {
            Ease.toward( sky.night, 1, 0.5, dt ) => sky.night;
            if( phaseT > 60 ) morning();
        }
        // letting go: a beat for the keepsake picture, then the river
        if( letGoing ) { letGoT + dt => letGoT; if( letGoT > 0.25 ) { 0 => letGoing; letGoNow(); } }

        // stillness: the wind stops, the grass holds, a line of words
        // stillness trigger: the Vase counts stillFor up only while it holds
        // 3+ flowers, nothing beats, nothing moves, no thistle and no drag.
        // 1.5 s of that is long enough that it isn't a passing accident.
        if( vase.stillFor > 1.5 && !isStill )
        {
            1 => isStill; find( 0 );
            poem.text( POEM[poemN % POEM.size()] ); poemN++;
        }
        if( vase.stillFor == 0 && isStill ) 0 => isStill;
        // sky.still eases in at rate 1.1 and out at 3.0: the stillness
        // settles in slowly and breaks quickly when something beats again.
        Ease.toward( sky.still, isStill ? 1.0 : 0.0, isStill ? 1.1 : 3.0, dt ) => sky.still;
        // wind = the bouquet's roughness (and a little of its own)
        // stillness takes it to zero. an empty vase gets a faint breeze of its
        // own (0.04..0.12, drifting) so the meadow isn't dead before you start.
        (vase.tension + 0.05) * (1 - sky.still) => float w;
        if( vase.count == 0 ) 0.08 + 0.04 * Math.sin( sky.t * 0.2 ) => w;
        Ease.toward( sky.wind, w, 1.5, dt ) => sky.wind;
        // the wind is heard quieter at night (down to 40%) and not at all in the empty room
        mix.wind( sky.wind * (1 - 0.6 * sky.night) * (1 - sky.empty), sky.t );

        // one morning glory: everything else leaves the room
        // glory trigger: the vase has held 4 or more since it was last empty
        // (vase.peak) and now holds exactly one. not during dusk or a let go,
        // because those empty the vase on their own.
        if( !glory && vase.count == 1 && vase.peak >= 4 && phase != DUSK && !letGoing )
        {
            1 => glory; find( 1 );
            poem.text( "rikyu cut every morning glory in his garden but one." );
        }
        if( glory && vase.count != 1 ) endGlory();
        // the room empties (sky.empty) slowly and comes back a bit faster
        Ease.toward( sky.empty, glory ? 1.0 : 0.0, glory ? 0.7 : 1.5, dt ) => sky.empty;

        // the meadow lives
        // trigger: the Meadow sets sawScatter when a flower nobody picked
        // scatters within 1.6 world units of the pointer
        if( meadow.sawScatter ) find( 4 );

        // season weather
        // one particle each time the timer runs out, falling from just above
        // the top (y = 5.2). spring: pink petals every 1.1 s, autumn: leaves
        // every 0.9 s, both over the meadow only (left of the alcove).
        // winter: fine snow every 0.12 s across the whole width. summer: clear.
        // spawn args: position, velocity, color, size, life in seconds, kind.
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
    // onboarding as a small state machine. each step names one action and
    // moves on when you have done it (or after a while, for the ones you
    // can't be checked on). it only sets hintWant; words() does the fading.
    //   0 listen      (after 6 s; done once you've hovered a flower past 7.5 s)
    //   1 pick        (done when the vase has a flower)
    //   2 company     (done at 2+ flowers)
    //   3 beats and threads (12 s)
    //   4 retune      (10 s)
    //   5 let go      (done at dusk)
    //   6 night       (done at the next dawn: 7, no more hints)
    // the help screen hides the hint.
    fun void teach( float dt, int holding )
    {
        teachT + dt => teachT;
        "" => string want;
        if( taught == 0 ) { if( teachT > 6 ) "move closer to a flower. listen." => want; if( meadow.hovered >= 0 && teachT > 7.5 ) { 1 => taught; 0 => teachT; } }
        else if( taught == 1 ) { "click to pick one. carry it to the vase." => want; if( vase.count > 0 ) { 2 => taught; 0 => teachT; } else if( holding ) "the alcove on the right. let go there." => want; }
        else if( taught == 2 ) { if( teachT > 3 ) "bring it company." => want; if( vase.count > 1 ) { 3 => taught; 0 => teachT; } }
        else if( taught == 3 )
        {
            // explain whichever one is on screen right now: beating, or a thread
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

    // ease every line's alpha toward where it should be, and color it.
    // the ink goes from warm black by day to pale lavender at night, so
    // the words stay readable on both skies.
    fun void words( float dt )
    {
        Col.mix( Col.hex( 0x2b2724 ), Col.hex( 0xd6d2e6 ), sky.night ) => vec3 ink;
        // title only at first light
        // shown for the first 8 s until you arrange or hover something,
        // always for the first 3 s, and on the film's end card
        Ease.toward( titleA, (sky.t < 8 && !arranged && meadow.hovered < 0) || (sky.t < 3) || endCard ? 1.0 : 0.0, sky.t < 8 ? 1.2 : 2.0, dt ) => titleA;
        title.color( ink ); title.alpha( titleA * 0.92 );
        sub.color( ink ); sub.alpha( titleA * 0.7 );
        // hint fades out, changes, fades back in
        // (fast out at rate 6, the text swaps once it is nearly invisible)
        if( hint.text() != hintWant )
        {
            Ease.toward( hintA, 0, 6, dt ) => hintA;
            if( hintA < 0.02 ) hint.text( hintWant );
        }
        else Ease.toward( hintA, hintWant == "" ? 0.0 : 1.0, 2.0, dt ) => hintA;
        hint.color( ink ); hint.alpha( hintA * 0.65 );
        // the poem: stillness or the morning glory
        // slow in (0.6), quicker out (2.5)
        Ease.toward( poemA, (isStill || glory) ? 1.0 : 0.0, (isStill || glory) ? 0.6 : 2.5, dt ) => poemA;
        poem.color( ink ); poem.alpha( poemA * 0.85 );
        // notes (found, saved)
        // visible while noteT (set to 4 by say()) is still counting down
        noteT - dt => noteT;
        Ease.toward( noteA, noteT > 0 ? 1.0 : 0.0, 3, dt ) => noteA;
        note.color( ink ); note.alpha( noteA * 0.75 );
        // the season name fades out over its last second (seasonA counts down from 7)
        seasonA - dt => seasonA;
        seasonT.color( ink ); seasonT.alpha( Ease.clamp( seasonA, 0, 1 ) * 0.85 );
        helpT.color( ink ); helpT.alpha( showHelp ? 0.92 : 0.0 );
        // the corner flower
        // found petals are vermilion (brighter coral at night); the rest are
        // faint ink that gets a little darker while you hover
        for( 0 => int i; i < 5; i++ )
        {
            if( found[i] ) { cpm[i].color( Col.mix( Col.hex( 0xc8442f ), Col.hex( 0xff9a70 ) * 1.6, sky.night ) ); cpm[i].alpha( 0.9 ); }
            else { cpm[i].color( ink ); cpm[i].alpha( 0.13 + 0.15 * cornerHover ); }
        }
        ccm.color( ink );
        // hovering the corner: show the hint for the first thing not yet
        // found, right away (it skips the fade by setting hintA to 1)
        if( cornerHover > 0.5 && !showHelp )
        {
            -1 => int nxt; for( 0 => int i; i < 5; i++ ) if( !found[i] && nxt < 0 ) i => nxt;
            if( nxt >= 0 ) hint.text( LHINT[nxt] ) ; else hint.text( "all five. thank you for staying." );
            hint.text() => hintWant; 1 => hintA;
        }
    }
}
