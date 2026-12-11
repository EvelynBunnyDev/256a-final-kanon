//-----------------------------------------------------------------------------
// name: main.ck
// desc: 花音 kanon — a meadow of overtones.
//       Music 256A final project, "Design Your Own Interactive Audiovisual
//       Software Tool". an instrument-game: not a sequencer (there is no
//       grid, no loop, no playhead; time is continuous and sound is held).
//
//       you walk a meadow where every flower is one tone and its petals are
//       its partials. pick flowers, arrange them in a vase, and they listen
//       to each other: partials that coincide join with a thread of light,
//       partials that almost coincide flicker at their true beat rate, and
//       the bouquet's roughness is the wind. settle them into just ratios and
//       everything goes still. then let them go down the river.
//
//       this file: wiring, Input (mouse/keys -> commands), the Autopilot (a
//       scripted vertical slice for screenshots / the film), and the frame loop.
//
//       architecture (class diagram on the webpage):
//         Input / Autopilot ─commands─> Meadow, Vase, Levels
//         Meadow, Vase ── write relations into ──> Flower (beatHz, link)
//         Flower ── tells ──> FlowerVoice (level, pan, space)   [audio]
//         Flower / Paper / Particles / Fireflies ── read ──> Sky [graphics]
//         Mixer: busses, NRev, wind, grains, limiter, WvOut2
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
//
// usage:
//   chuck main.ck              play
//   chuck main.ck:auto         watch the scripted vertical slice (~2.5 min)
//   chuck main.ck:auto:shots   ...and save screenshots into shots/
//   chuck main.ck:auto:rec     ...and record the audio to kanon-take.wav
//   chuck main.ck:film         render the same day frame by frame into film/ (slow;
//                              no sound). the wav comes from main.ck:auto:rec. then:
//                              swift tools/film.swift film/frames.txt kanon-take.wav kanon.mp4
// requires ChucK 1.5.5+ with ChuGL (tested: chuck 1.5.5.6, macOS)
//-----------------------------------------------------------------------------
@import "util.ck"
@import "acoustics.ck"
@import "sound.ck"
@import "flower.ck"
@import "garden.ck"
@import "levels.ck"

// ---- args ------------------------------------------------------------------------
0 => int debug; 0 => int auto; 0 => int autoShots; 0 => int autoRec; 0 => int autoFilm;
for( 0 => int i; i < me.args(); i++ )
{
    if( me.arg( i ) == "auto" ) 1 => auto;
    if( me.arg( i ) == "shots" ) { 1 => auto; 1 => autoShots; }
    if( me.arg( i ) == "rec" ) { 1 => auto; 1 => autoRec; }
    if( me.arg( i ) == "debug" ) 1 => debug;
    if( me.arg( i ) == "film" ) { 1 => auto; 1 => autoFilm; }
}
// the scripted day is the same every time (and identical between the audio pass and the film pass)
if( auto ) Rnd.seed( 256 ); else Rnd.seed( Math.random2( 1, 1000000 ) );

// ---- window + render -------------------------------------------------------------
GWindow.title( "花音 kanon" );
if( autoFilm ) GWindow.windowed( 960, 600 ); else GWindow.windowed( 1280, 800 );
GG.camera().orthographic();
GG.camera().viewSize( 10 );                // y in [-5, 5], x = ±5·aspect
GG.bloom( true );
GG.bloomPass().threshold( 1.0 );           // only HDR (> 1) glows: sounding petals at night
GG.bloomPass().intensity( 0.6 );
GG.bloomPass().radius( 0.8 );
GG.outputPass().tonemap( OutputPass.TONEMAP_LINEAR );   // washi stays washi

// ---- shared shapes --------------------------------------------------------------
// petals: unit length along +x, unit width (scaled per species)
fun vec2[] petalShape( float pw )
{
    vec2 pts[0];
    for( 0 => int i; i <= 12; i++ ) { i / 12.0 => float u; pts << @( u, 0.5 * Math.pow( Math.sin( pi * u ), pw ) ); }
    for( 11 => int i; i >= 1; i-- ) { i / 12.0 => float u; pts << @( u, -0.5 * Math.pow( Math.sin( pi * u ), pw ) ); }
    return pts;
}
PolygonGeometry roundG; roundG.build( petalShape( 0.45 ) );
PolygonGeometry pointG; pointG.build( petalShape( 1.0 ) );
PolygonGeometry leafG; leafG.build( petalShape( 0.8 ) );
CircleGeometry dotG; dotG.build( 1, 32, 0, 2 * pi );

// ---- the system -----------------------------------------------------------------
Sky sky;
me.dir() + "fonts/ShipporiMincho-Regular.ttf" => sky.font;
Acoustics ac; ac.setup();
Mixer mix;
Paper paper --> GG.scene(); paper.setup( sky );
24 => int NF;
Flower fl[NF];
for( 0 => int i; i < NF; i++ ) { fl[i] --> GG.scene(); fl[i].setup( i, mix, sky, roundG, pointG, leafG, dotG ); fl[i].posZ( 0.1 + 0.012 * i ); }
Particles parts --> GG.scene(); parts.setup( sky, paper, roundG );
Fireflies flies --> GG.scene(); flies.setup( sky, mix, paper, dotG );
Meadow meadow; meadow.setup( fl, ac, sky, paper, parts );
Vase vase --> GG.scene(); vase.setup( fl, ac, sky, paper, mix );
Levels lv --> GG.scene(); lv.setup( sky, paper, meadow, vase, parts, flies, mix, ac, fl, pointG, dotG );
me.dir() => lv.dir;

// the listener: a small ink ring where your hand is
FlatMaterial handM; handM.transparent( 1 );
CircleGeometry handG; handG.build( 1, 48, 0, 2 * pi );
GMesh hand( handG, handM ) --> GG.scene(); hand.sca( 0.06 );
FlatMaterial handIn; handIn.transparent( 1 );
GMesh handDot( handG, handIn ) --> hand; handDot.sca( 0.55 ); handDot.posZ( 0.01 );

fun void layout()
{
    GWindow.framebufferSize() => vec2 fb;
    paper.layout( 5.0 * fb.x / Math.max( 1, fb.y ) );
    meadow.layout();
    lv.layout();
}

// ---- screenshots (P) -------------------------------------------------------------
// the swapchain can't be read back, so a second OutputPass renders the bloomed
// frame into our own texture, which can be saved as a png.
// (framebuffer width must be a multiple of 64: 1280 / 960 windows are)
class Shot
{
    OutputPass cap; Texture @ tex; 0 => int w; 0 => int h;
    GG.outputPass() --> cap;
    cap.input( GG.bloomPass().colorOutput() );
    cap.tonemap( OutputPass.TONEMAP_LINEAR );
    fun void ensure()
    {
        GWindow.framebufferSize() => vec2 fb;
        if( fb.x $ int == w && fb.y $ int == h ) return;
        fb.x $ int => w; fb.y $ int => h;
        TextureDesc d; w => d.width; h => d.height; 0 => d.mips;
        new Texture( d ) @=> tex;
        cap.colorOutput( tex );
    }
    fun void take( string path )
    {
        ensure();
        repeat( 3 ) GG.nextFrame() => now;
        tex.save( path );
        repeat( 3 ) GG.nextFrame() => now;
        <<< "[kanon] screenshot", path >>>;
    }
}
Shot shot;

// ---- film: every frame as a png + its time, beside a clean wav ---------------------
// tools/film.swift turns the frames + wav into an mp4 (no screen recorder needed)
// the film pass advances the simulation exactly 1/30 s per rendered frame, so it
// can take as long as it likes to write pngs; the frame log is in sim time,
// which is the same clock the audio pass (main.ck:auto:rec) recorded against.
class Film
{
    0 => int on; 0 => int n; 0.0 => float t0; FileIO log; "" => string dir;
    fun void start( string d, float simNow )
    {
        d => dir; 1 => on; simNow => t0;
        log.open( dir + "frames.txt", FileIO.WRITE );
    }
    fun void save( float simNow )
    {
        if( !on ) return;
        shot.ensure();
        dir + "f" + Std.itoa( n ) + ".png" => string path;
        shot.tex.save( path );
        log <= path <= " " <= (simNow - t0) <= IO.newline();
        n++;
    }
    fun void stop() { 0 => on; log.close(); <<< "[kanon] film frames:", n >>>; }
}
Film film;

// ---- input: everything a hand can do, as commands ------------------------------------
class Input
{
    -1 => int held;          // the flower you're carrying
    -1 => int tuning;        // the vase flower you're dragging
    vec2 grabOff;
    0 => int holdingVase; 0.0 => float holdT;
    vec2 last;
    // the autopilot drives a virtual hand through the same code path
    0 => int virtual; vec2 vPos; 0 => int vDown; 0 => int vUp; 0 => int vHeld;
    0 => int full;

    fun vec2 mouseWorld()
    {
        if( virtual ) return vPos;
        GG.camera().screenCoordToWorldPos( GWindow.mousePos(), 1.0 ) => vec3 w;
        return @(w.x, w.y);
    }
    fun int down() { if( virtual ) { vDown => int d; 0 => vDown; return d; } return GWindow.mouseLeftDown(); }
    fun int up() { if( virtual ) { vUp => int u; 0 => vUp; return u; } return GWindow.mouseLeftUp(); }
    fun int isHeld() { if( virtual ) return vHeld; return GWindow.mouseLeft(); }
    fun int busy() { return held >= 0 || tuning >= 0; }

    // --- commands ---
    fun void pick( int id )
    {
        fl[id] @=> Flower f;
        meadow.vacate( f );
        Flower.HELD => f.state; id => held;
        f.voice.pluck( 0.85 );
        f.pop.v + 7 => f.pop.v;
        0 => f.hover;
        lv.onPick( f.midi );
    }
    fun void drop( vec2 p )
    {
        if( held < 0 ) return;
        fl[held] @=> Flower f;
        -1 => held;
        if( paper.inAlcove( p ) )
        {
            if( vase.add( f, p.x ) ) { lv.onArrange(); return; }
            lv.say( "the vase is full. seven is plenty." );
        }
        if( paper.inRiver( p ) ) { lv.release( f ); return; }
        if( !meadow.replant( f, Math.min( p.x, paper.meadowR() ) ) )
        {
            lv.say( "no room in the meadow. it goes to the river." );
            lv.release( f );
        }
    }

    fun void frame( float dt )
    {
        mouseWorld() => vec2 p;
        p => sky.pointer;
        down() => int pressed; up() => int released; isHeld() => int holding;
        Ease.toward( lv.cornerHover, lv.onCorner( p ) ? 1.0 : 0.0, 8, dt ) => lv.cornerHover;

        if( pressed )
        {
            if( lv.showHelp ) 0 => lv.showHelp;
            else if( lv.phase == Levels.NIGHT ) lv.morning();
            else
            {
                // vase flowers first (they're in front), newest on top
                -1 => int hit;
                for( vase.count - 1 => int i; i >= 0; i-- ) if( fl[vase.in[i]].contains( p ) ) { vase.in[i] => hit; break; }
                if( hit >= 0 )
                {
                    hit => tuning; 1 => fl[hit].dragging;
                    fl[hit].head - p => grabOff;
                    fl[hit].pop.v + 3 => fl[hit].pop.v;
                }
                else if( meadow.hovered >= 0 && (fl[meadow.hovered].state == Flower.MEADOW || (fl[meadow.hovered].state == Flower.BUD && fl[meadow.hovered].bloom > 0.4)) && fl[meadow.hovered].contains( p ) ) pick( meadow.hovered );
                else if( paper.onVase( p ) && vase.count > 0 ) { 1 => holdingVase; 0 => holdT; }
                else if( lv.glory ) lv.endGlory();
            }
        }
        if( holding )
        {
            if( tuning >= 0 )
            {
                fl[tuning] @=> Flower f;
                p + grabOff => vec2 h;
                if( paper.inAlcove( p ) && !paper.inRiver( p ) )
                {
                    // height is pitch: dragging glides the tone, continuously
                    Ease.clamp( h.y, Tone.yOf( 50 ), Tone.yOf( 86 ) ) => h.y;
                    (h - f.head) / Math.max( dt, 0.001 ) => f.headVel;
                    h => f.head;
                    Tone.midiOf( h.y ) => f.midi; f.midi => f.midiTarget; 0 => f.glide;
                    f.voice.freq( Tone.hz( f.midi ) );
                    Ease.clamp( h.x - paper.vaseX, -2.1, 2.1 ) => f.lean;
                }
                else
                {
                    // pulled out of the alcove: now you're carrying it
                    0 => f.dragging; vase.remove( f );
                    Flower.HELD => f.state; tuning => held; -1 => tuning;
                }
            }
            if( holdingVase )
            {
                holdT + dt => holdT;
                Ease.clamp( holdT / 1.4, 0, 1 ) => paper.holdAmt;
                if( holdT > 1.4 ) { lv.letGo(); 0 => holdingVase; }
            }
        }
        if( !holdingVase ) Ease.toward( paper.holdAmt, 0, 6, dt ) => paper.holdAmt;
        if( released )
        {
            if( tuning >= 0 )
            {
                fl[tuning] @=> Flower f;
                0 => f.dragging;
                // let go: it listens, and settles into the nearest just ratio
                if( vase.negotiate( f, 60.0, 2.6 ) ) {}
                vase.relisten( f, 2.6 );
                f.pop.v + 3 => f.pop.v;
                -1 => tuning;
            }
            if( held >= 0 ) drop( p );
            0 => holdingVase;
        }
        // the carried flower follows the hand, with a little lag
        if( held >= 0 )
        {
            fl[held] @=> Flower f;
            f.head => vec2 o;
            @( Ease.toward( o.x, p.x, 18, dt ), Ease.toward( o.y, p.y, 18, dt ) ) => f.head;
            (f.head - o) / Math.max( dt, 0.001 ) => f.headVel;
            Tone.yOf( f.midi ) => float py;
            1.0 => f.level;
            f.voice.set( 0.17, f.head.x / paper.halfW * 0.85, 0.2 );
            f.draw( dt );
        }
        // the hand
        hand.pos( @(p.x, p.y, 3) );
        hand.sca( 0.06 + 0.03 * (busy() ? 1 : 0) + 0.02 * paper.holdAmt );
        Col.mix( Col.hex( 0x2b2724 ), Col.hex( 0xd6d2e6 ), sky.night ) => vec3 ink;
        handM.color( ink ); handM.alpha( 0.35 );
        handIn.color( GG.scene().backgroundColor() ); handIn.alpha( virtual ? 1.0 : 0.0 );
        if( !virtual ) { handM.alpha( 0.18 ); keys(); }
    }

    fun void keys()
    {
        GWindow.keysDown() @=> int k[];
        for( 0 => int i; i < k.size(); i++ )
        {
            k[i] => int c;
            if( c == GWindow.KEY_H ) 1 - lv.showHelp => lv.showHelp;
            else if( c == GWindow.KEY_F ) { 1 - full => full; if( full ) GWindow.fullscreen(); else GWindow.windowed( 1280, 800 ); }
            else if( c == GWindow.KEY_S ) lv.pressKeepsake( 1 );
            else if( c == GWindow.KEY_O )
            {
                lv.keepN => int n;
                if( n == 0 ) { 1 => n; while( lv.exists( lv.keepPath( n + 1 ) ) ) n++; }
                if( lv.exists( lv.keepPath( n ) ) && lv.openKeepsake( lv.keepPath( n ), meadow ) ) lv.say( "opened keepsakes/bouquet-" + Std.itoa( n ) + ".txt" );
                else lv.say( "no keepsakes yet. press one with s." );
            }
            else if( c == GWindow.KEY_P ) spork ~ shot.take( me.dir() + "shots/kanon-" + Std.itoa( (now / second) $ int ) + ".png" );
            else if( c == GWindow.KEY_R ) { if( !mix.recording ) mix.toggleRecord( me.dir() + "kanon-" + Std.itoa( (now / second) $ int ) + ".wav" ); else mix.toggleRecord( "" ); lv.say( mix.recording ? "recording." : "saved the take." ); }
            else if( c == GWindow.KEY_TAB ) lv.nextSeason();
            else if( c == GWindow.KEY_L ) lv.letGo();
        }
    }
}
Input input;

// the simulation clock (seconds of world time) and its heartbeat
0.0 => float simT;
Event simTick;
0 => int pilotDone;

// ---- autopilot: a scripted vertical slice ---------------------------------------------
// the same commands a hand would send, through the same Input code, on a
// timeline. used for the reference screenshots and the film; playing by
// hand is the real thing.
class Autopilot
{
    0.0 => float t0; 0 => int shots;
    // the autopilot lives in sim time: it wakes once per simulation step
    fun void frame() { simTick => now; }
    fun void hold( float s ) { simT + s => float e; while( simT < e - 0.0001 ) frame(); }
    fun void at( float s ) { while( simT < t0 + s - 0.0001 ) frame(); }
    fun void snap( string name ) { if( shots ) spork ~ shot.take( me.dir() + "shots/" + name + ".png" ); }
    // move the hand along an eased curve (a slight arc, like a wrist)
    fun void move( vec2 to, float secs )
    {
        input.vPos => vec2 from; simT => float s0;
        while( simT - s0 < secs )
        {
            Ease.smooth( (simT - s0) / secs ) => float u;
            from + (to - from) * u => vec2 q;
            q + @(0, 0.35 * Math.sin( pi * u ) * Math.min( 1, (to - from).x * 0.1 )) => q;
            q => input.vPos;
            frame();
        }
        to => input.vPos;
    }
    // follow a flower's head while approaching it (meadow heads sway)
    fun void reach( int id, float secs )
    {
        input.vPos => vec2 from; simT => float s0;
        while( simT - s0 < secs )
        {
            Ease.smooth( (simT - s0) / secs ) => float u;
            from + (fl[id].head - from) * u => input.vPos;
            frame();
        }
        fl[id].head => input.vPos;
    }
    fun void press() { 1 => input.vDown; 1 => input.vHeld; frame(); }
    fun void release() { 0 => input.vHeld; 1 => input.vUp; frame(); }
    fun void carry( int id, vec2 to ) { reach( id, 1.1 ); hold( 0.25 ); press(); hold( 0.35 ); move( to, 1.8 ); hold( 0.3 ); release(); }
    // put a known flower in a plot (so the take has the same tones each time)
    fun int plant( int plot, int species, float midi )
    {
        meadow.plotF[plot] => int old;
        if( old >= 0 ) { fl[old].hide(); Flower.NONE => fl[old].state; -1 => meadow.plotF[plot]; }
        meadow.freeFlower() => int i;
        fl[i].born( ac, species, midi, @(meadow.plotX[plot], paper.groundY), Tone.yOf( midi ) - paper.groundY );
        plot => fl[i].plot; i => meadow.plotF[plot];
        999 => fl[i].life;   // these stay until picked
        0.35 => fl[i].bloom;
        return i;
    }
    fun vec2 inVase( float lean, int id ) { return @( paper.vaseX + lean, fl[id].head.y ); }

    fun void run( int takeShots, int rec, int filming )
    {
        takeShots => shots;
        1 => input.virtual; @( -paper.halfW - 0.5, 0.5 ) => input.vPos;
        frame();   // start on a step boundary
        if( rec ) mix.toggleRecord( me.dir() + "kanon-take.wav" );
        if( filming ) { GG.fps( 0 ); film.start( me.dir() + "film/", simT ); }
        simT => t0;
        // the morning's tones: G3 D4 A4 (a chain of fifths), and others
        plant( 1, Acoustics.KIKYO, 55 ) => int g;
        plant( 4, Acoustics.NADESHIKO, 62 ) => int d;
        plant( 7, Acoustics.ASAGAO, 69 ) => int a;
        fl[g].wait + 0.5 => fl[g].wait; 2.5 => fl[d].wait; 4.0 => fl[a].wait;
        for( 0 => int i; i < meadow.NP; i++ ) if( meadow.plotF[i] < 0 ) meadow.sow( i, 1.0 + 0.6 * i );

        // dawn. the hand walks in and listens
        at( 3.0 ); snap( "01-first-light" );
        move( @(-5.8, 0.4), 3.0 );
        reach( g, 1.4 ); hold( 1.6 ); snap( "02-listening" );
        move( @(-3.2, 1.4), 1.5 ); hold( 1.0 );
        // gather: three fifths stacked (the season turns on the third)
        carry( g, @(paper.vaseX - 0.5, Tone.yOf( 55 )) );
        hold( 1.5 );
        carry( d, @(paper.vaseX + 0.8, Tone.yOf( 62 )) );
        hold( 2.5 ); snap( "03-beating" );
        hold( 2.0 );
        carry( a, @(paper.vaseX - 1.3, Tone.yOf( 69 )) );
        hold( 2.0 ); snap( "04-summer" );
        // wait for them to agree: stillness
        move( @(paper.vaseX - 2.6, -0.8), 2.0 );
        while( !lv.isStill && simT - t0 < 60 ) frame();
        hold( 2.0 ); snap( "05-stillness" );
        hold( 4.0 );
        // a thistle: it never settles
        plant( 2, Acoustics.AZAMI, 66 ) => int th;
        hold( 2.5 );
        carry( th, @(paper.vaseX + 1.6, Tone.yOf( 66 )) );
        hold( 3.0 ); snap( "06-thistle" );
        // retune it by hand: up, down, let go
        reach( th, 0.8 ); press();
        fl[th].head => vec2 h0;
        move( h0 + @(0, 0.9), 2.2 ); move( h0 + @(-0.2, -0.5), 2.4 ); move( h0 + @(-0.1, 0.1), 1.2 );
        release(); hold( 3.0 );
        // ...and down the river
        reach( th, 0.7 ); press(); hold( 0.3 ); move( @(paper.vaseX + 1.0, -4.3), 1.6 ); release();
        hold( 3.0 ); snap( "07-river" );
        // two more from the summer meadow
        plant( 3, Acoustics.YAMABUKI, 64 ) => int e;
        plant( 9, Acoustics.NADESHIKO, 72 ) => int c;
        hold( 2.5 );
        carry( e, @(paper.vaseX + 1.4, Tone.yOf( 64 )) );
        hold( 1.5 );
        carry( c, @(paper.vaseX + 0.2, Tone.yOf( 72 )) );
        hold( 6.0 ); snap( "08-bouquet" );
        // one morning glory: take away all but the asagao
        [ c, e, d, g ] @=> int out[];
        for( 0 => int i; i < out.size(); i++ )
        {
            reach( out[i], 0.9 ); press(); hold( 0.2 );
            move( @(paper.vaseX + Rnd.f( -1.5, 1.5 ), -4.4), 1.3 ); release();
            hold( 1.2 );
        }
        move( @(paper.vaseX - 2.8, 0.6), 2.0 );
        hold( 5.0 ); snap( "09-one-morning-glory" );
        hold( 4.0 );
        // let go: hold the vase
        move( @(paper.vaseX, paper.mouthY - 0.8), 1.5 ); press(); hold( 1.6 ); release();
        hold( 6.0 ); snap( "10-dusk" );
        while( lv.phase != Levels.NIGHT ) frame();
        move( @(-2.5, 1.0), 6.0 ); hold( 3.0 ); snap( "11-night-garden" );
        move( @(-5.0, 2.0), 5.0 ); hold( 2.0 );
        // morning. the meadow regrows; watch one flower you didn't pick
        press(); release();
        hold( 7.0 );
        meadow.plotF[5] => int w;
        if( w >= 0 ) { reach( w, 1.5 ); fl[w].life - 0.5 => fl[w].age; }
        hold( 4.0 ); snap( "12-the-meadow-lives" );
        move( @(-1.6, -1.5), 3.0 );
        1 => lv.endCard;
        move( @(-paper.halfW - 0.5, -1.0), 3.0 );
        hold( 5.0 );
        if( filming ) film.stop();
        if( rec ) mix.toggleRecord( "" );
        <<< "[kanon] autopilot done. found", lv.foundCount(), "of 5" >>>;
        hold( 1.0 );
        1 => pilotDone;
    }
}
Autopilot pilot;

// ---- go ----------------------------------------------------------------------------
GG.nextFrame() => now;
layout();
fun void onResize() { WindowResizeEvent e; while( true ) { e => now; layout(); } }
spork ~ onResize();
// first light: the meadow grows in, one flower at a time
for( 0 => int i; i < meadow.NP; i++ ) if( Rnd.f( 0, 1 ) < 0.8 ) meadow.sow( i, 1.5 + Rnd.f( 0, 7 ) );
0.0 => float lastAspect; 0.0 => float dbgT;

// one step of the world: input in, then the places, then the words.
// everything that changes the world happens here and only here.
fun void step( float dt )
{
    sky.t + dt => sky.t;
    input.frame( dt );
    meadow.frame( dt, input.busy() );
    vase.frame( dt );
    paper.draw( dt );
    parts.draw( dt );
    flies.draw( dt );
    lv.frame( dt, input.held >= 0 );
    dbgT + dt => dbgT;
    if( debug && dbgT > 2 )
    {
        0 => dbgT;
        <<< "[debug] t", sky.t, "vase", vase.count, "R", vase.tension, "B", vase.beating, "still", vase.stillFor, "fps", GG.fps() >>>;
    }
    if( lv.wantShot ) { 0 => lv.wantShot; spork ~ shot.take( me.dir() + "keepsakes/bouquet-" + Std.itoa( lv.keepN ) + ".png" ); }
}
fun void tick( float dt ) { step( dt ); simT + dt => simT; simTick.broadcast(); me.yield(); }
fun void checkAspect()
{
    GWindow.framebufferSize() => vec2 fbs;
    if( fbs.y > 0 && Math.fabs( fbs.x / fbs.y - lastAspect ) > 0.001 ) { fbs.x / fbs.y => lastAspect; layout(); }
}
// scripted (not filming): the world steps at exactly 60 Hz of chuck time,
// whatever the frame rate is
fun void simLoop() { while( true ) { tick( 1.0 / 60 ); (1.0 / 60)::second => now; } }

if( auto ) spork ~ pilot.run( autoShots, autoRec, autoFilm );
if( auto && !autoFilm ) spork ~ simLoop();

// the frame loop
while( true )
{
    GG.nextFrame() => now;
    if( pilotDone ) break;
    checkAspect();
    if( autoFilm ) { film.save( simT ); tick( 1.0 / 60 ); tick( 1.0 / 60 ); }   // 30 fps of sim time per frame
    else if( !auto ) tick( Math.min( GG.dt(), 1.0 / 20 ) );                    // by hand: real time
}
