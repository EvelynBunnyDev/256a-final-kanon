//-----------------------------------------------------------------------------
// name: sound.ck
// desc: the audio engine. nothing in here knows about pictures.
//
//   FlowerVoice:  N SinOsc partials (k * f0, amplitude from the Species)
//                 -> Envelope (level, smoothed so frame-rate updates never
//                 zipper) -> Pan2 -> dry bus + reverb send.
//                 a StifKarp pluck plays the moment a flower is picked.
//   Mixer:        stereo busses, two NRevs (L/R), wind, limiters, WvOut2.
//   grains:       Mixer.grain() — a single short sine. letting go of a
//                 bouquet is a cloud of these at the bouquet's own partials;
//                 fireflies blink with them at night.
//
//   signal flow:
//     FlowerVoice ─┬─ pan ──> dryL/dryR ─────────────┐
//                  └─ send ─> revL/revR (NRev) ──────┤
//     Wind (Noise > BPF) ───────────────────────────┤
//     grains ───────────────────────────────────────┴─> master > Dyno (limit) > dac (+ WvOut2)
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck — not run on its own
//-----------------------------------------------------------------------------

public class Mixer
{
    Gain dryL; Gain dryR;           // flowers, panned
    Gain sendL; Gain sendR;         // reverb sends
    NRev revL; NRev revR;
    Gain masterL; Gain masterR;
    Dyno limL; Dyno limR;
    WvOut2 rec;
    0 => int recording;

    // wind: filtered noise; its loudness is the bouquet's roughness
    Noise wn; BPF wbp; Envelope wenv; Pan2 wpan;

    dryL => masterL; dryR => masterR;
    sendL => revL => masterL; sendR => revR => masterR;
    // NRev's mix is the wet ratio; the sends are fully wet
    1.0 => revL.mix; 1.0 => revR.mix;
    0.55 => revL.gain; 0.55 => revR.gain;
    0.8 => masterL.gain; 0.8 => masterR.gain;
    masterL => limL => dac.left;
    masterR => limR => dac.right;
    limL.limit(); limR.limit();
    0.5 => limL.thresh; 0.5 => limR.thresh;

    wn => wbp => wenv => wpan;
    wpan.left => masterL; wpan.right => masterR;
    500 => wbp.freq; 0.8 => wbp.Q; 1.0 => wn.gain;
    80::ms => wenv.duration; 0 => wenv.target;

    // called every frame with the bouquet's normalized tension (0..1)
    fun void wind( float amt, float t )
    {
        wenv.target( Math.min( 0.35, amt ) * 0.22 );
        // the wind's color moves too, slowly
        340 + 260 * (0.5 + 0.5 * Math.sin( t * 0.31 )) + 900 * amt => wbp.freq;
        0.6 * Math.sin( t * 0.17 ) => wpan.pan;
    }

    // one grain: a short enveloped sine. sporked; it cleans up after itself
    fun void grain( float f, float a, dur len, float p, float wet )
    {
        SinOsc s => Envelope e => Pan2 pn;
        pn.left => dryL; pn.right => dryR;
        Gain w; e => w; w => sendL; w => sendR; wet => w.gain;
        f => s.freq; a => s.gain; p => pn.pan;
        len * 0.35 => e.duration; e.keyOn();
        len * 0.35 => now;
        len * 0.65 => e.duration; e.keyOff();
        len * 0.65 + 5::ms => now;
        pn.left =< dryL; pn.right =< dryR; w =< sendL; w =< sendR;
        s =< e;
    }

    fun void toggleRecord( string path )
    {
        if( !recording )
        {
            limL => rec.chan(0); limR => rec.chan(1);
            rec => blackhole;
            path => rec.wavFilename;
            1 => recording;
            <<< "[kanon] recording to", path >>>;
        }
        else
        {
            0 => recording;
            limL =< rec.chan(0); limR =< rec.chan(1);
            rec.closeFile();
            <<< "[kanon] saved", rec.filename() >>>;
        }
    }
}

public class FlowerVoice
{
    SinOsc p[8];
    float detune[8];        // ratio per partial (1.0 unless the species is wild)
    float amp[8];
    float mult[8];
    int n;
    Gain sum; Envelope lvl; Pan2 pan; Gain send;
    StifKarp pluckS; Gain pluckG;
    Mixer @ mix;
    0 => int live;
    0.0 => float f0;
    1.0 => float mask;      // how many partials still sound (wilting thins the timbre)

    fun void setup( Mixer m )
    {
        m @=> mix;
        for( 0 => int k; k < 8; k++ ) { 1.0 => detune[k]; 0 => p[k].gain; }
        sum => lvl => pan;
        lvl => send;
        pluckS => pluckG => pan;
        0.0 => send.gain;
        0.0 => lvl.target; 70::ms => lvl.duration;
        0.5 => pluckG.gain;
    }
    // give this voice a timbre (called when a flower is born)
    fun void species( Species s )
    {
        s.n => n;
        for( 0 => int k; k < 8; k++ )
        {
            if( k < n )
            {
                s.mult[k] => mult[k]; s.amp[k] => amp[k];
                if( s.wild > 0 ) Math.pow( 2.0, Rnd.f( -s.wild, s.wild ) / 1200.0 ) => detune[k];
                else 1.0 => detune[k];
                // the fundamental keeps its pitch, even on a thistle
                if( k == 0 ) 1.0 => detune[k];
                p[k] => sum;
            }
            else { p[k] =< sum; 0 => amp[k]; }
            amp[k] => p[k].gain;
        }
        s.pluckBright => pluckS.pickupPosition;
    }
    fun void connect()
    {
        if( live ) return;
        pan.left => mix.dryL; pan.right => mix.dryR;
        send => mix.sendL; send => mix.sendR;
        1 => live;
    }
    fun void disconnect()
    {
        if( !live ) return;
        pan.left =< mix.dryL; pan.right =< mix.dryR;
        send =< mix.sendL; send =< mix.sendR;
        0 => live;
    }
    fun void freq( float f )
    {
        f => f0;
        for( 0 => int k; k < n; k++ ) f * mult[k] * detune[k] => p[k].freq;
    }
    fun float partialHz( int k ) { return f0 * mult[k] * detune[k]; }
    // level/pan/space, once per frame. lvl is an Envelope, so this is smooth.
    fun void set( float level, float panPos, float wet )
    {
        lvl.target( level );
        Ease.clamp( panPos, -1, 1 ) => pan.pan;
        wet => send.gain;
    }
    // per-partial loudness: m = how many partials survive (n .. 1)
    fun void thin( float m )
    {
        m => mask;
        for( 0 => int k; k < n; k++ )
            amp[k] * Ease.clamp( m - k, 0, 1 ) => p[k].gain;
    }
    fun void pluck( float v )
    {
        // keep the string from going too high and thin
        f0 => float f; while( f > 900 ) f / 2 => f;
        f => pluckS.freq;
        v => pluckS.noteOn;
    }
}
