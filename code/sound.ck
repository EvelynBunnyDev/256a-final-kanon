//-----------------------------------------------------------------------------
// name: sound.ck
// desc: the audio engine. nothing in here knows about pictures.
//
//   FlowerVoice:  N SinOsc partials (k * f0, amplitude from the Species)
//                 -> Envelope (level, smoothed so frame-rate updates never
//                 zipper) -> Pan2 -> dry bus + reverb send.
//                 a StifKarp pluck plays the moment a flower is picked.
//   Mixer:        stereo busses, two NRevs (L/R), wind, limiters, WvOut2.
//   grains:       Mixer.grain(): a single short sine. letting go of a
//                 bouquet is a cloud of these at the bouquet's own partials;
//                 fireflies blink with them at night.
//
//   signal flow:
//     FlowerVoice ─┬─ pan ──> dryL/dryR ─────────────┐
//                  └─ send ─> revL/revR (NRev) ──────┤
//     Wind (Noise > BPF) ───────────────────────────┤
//     grains ───────────────────────────────────────┴─> master > Dyno (limit) > dac (+ WvOut2)
//
//   the sim runs at frame rate and only ever sets targets (levels, pans,
//   sends, frequencies). the audio graph does the smoothing, so a dropped
//   frame never clicks.
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck. not run on its own
//-----------------------------------------------------------------------------

// Mixer: the one shared output stage. every voice, grain and the wind
// end up here. there is one Mixer for the whole program (made in main.ck);
// FlowerVoices and Levels hold a reference to it.
public class Mixer
{
    Gain dryL; Gain dryR;           // flowers, panned
    Gain sendL; Gain sendR;         // reverb sends
    NRev revL; NRev revR;           // one reverb per side, so pan survives the room
    Gain masterL; Gain masterR;     // dry + wet + wind + grains sum here
    Dyno limL; Dyno limR;           // limiters, last thing before the dac
    WvOut2 rec;                     // stereo wav writer, only patched in while recording
    0 => int recording;             // 1 while rec is patched in and writing

    // wind: filtered noise; its loudness is the bouquet's roughness
    Noise wn; BPF wbp; Envelope wenv; Pan2 wpan;

    // --- gain staging (runs once, when the Mixer is made) ---
    // dry path goes straight to the master. the send path goes through
    // the reverb first.
    dryL => masterL; dryR => masterR;
    sendL => revL => masterL; sendR => revR => masterR;
    // NRev's mix is the wet ratio; the sends are fully wet
    1.0 => revL.mix; 1.0 => revR.mix;
    // the wet return sits a little under the dry, so the room stays behind the flowers
    0.55 => revL.gain; 0.55 => revR.gain;
    // headroom: up to seven flowers plus wind and grains can stack up
    0.8 => masterL.gain; 0.8 => masterR.gain;
    masterL => limL => dac.left;
    masterR => limR => dac.right;
    // limiter mode with a threshold of 0.5: a full vase of sines in tune
    // can add up past 1.0 at the peaks. this catches those peaks instead of
    // clipping, and keeps a recorded take from distorting.
    limL.limit(); limR.limit();
    0.5 => limL.thresh; 0.5 => limR.thresh;

    // wind chain: white noise, band-passed, enveloped, panned, into the master
    // (not the reverb: it should feel like it is outside the room)
    wn => wbp => wenv => wpan;
    wpan.left => masterL; wpan.right => masterR;
    // a wide, soft band (low Q) around 500 Hz reads as air, not a whistle
    500 => wbp.freq; 0.8 => wbp.Q; 1.0 => wn.gain;
    // 80 ms ramp: wind() sets a new target every frame, the envelope glides there.
    // it starts silent.
    80::ms => wenv.duration; 0 => wenv.target;

    // called every frame with the bouquet's normalized tension (0..1)
    // amt: how rough the bouquet is (0..1, already scaled by night/stillness in Levels)
    // t:   sky time in seconds, used to drift the filter and the pan
    fun void wind( float amt, float t )
    {
        // capped at 0.35 so a very rough bouquet never turns into a storm.
        // the loudest the wind gets is 0.35 * 0.22, about 0.077.
        wenv.target( Math.min( 0.35, amt ) * 0.22 );
        // the wind's color moves too, slowly
        // band center: 340..600 Hz from a slow sine (period about 20 s),
        // plus up to 900 Hz more as the bouquet gets rougher (brighter, hissier)
        340 + 260 * (0.5 + 0.5 * Math.sin( t * 0.31 )) + 900 * amt => wbp.freq;
        // the wind wanders across the stereo field, period about 37 s
        0.6 * Math.sin( t * 0.17 ) => wpan.pan;
    }

    // one grain: a short enveloped sine. sporked; it cleans up after itself
    // f:   frequency in Hz (a partial of a released flower, or a firefly)
    // a:   peak gain of the sine
    // len: total length of the grain
    // p:   pan, -1..1
    // wet: how much of the grain goes to the reverb (0..1)
    // it builds its own little graph, plays, then unpatches itself so that
    // hundreds of grains over a night don't pile up on the busses.
    fun void grain( float f, float a, dur len, float p, float wet )
    {
        SinOsc s => Envelope e => Pan2 pn;
        pn.left => dryL; pn.right => dryR;
        // the reverb send taps the envelope before the pan (the sends are mono into each side)
        Gain w; e => w; w => sendL; w => sendR; wet => w.gain;
        f => s.freq; a => s.gain; p => pn.pan;
        // shape: 35% linear rise, 65% linear fall. a slow tail sounds like a
        // bell or a drop of water more than a click.
        len * 0.35 => e.duration; e.keyOn();
        len * 0.35 => now;
        len * 0.65 => e.duration; e.keyOff();
        // wait out the fall, plus 5 ms so the envelope is truly at zero before unpatching
        len * 0.65 + 5::ms => now;
        pn.left =< dryL; pn.right =< dryR; w =< sendL; w =< sendR;
        s =< e;
    }

    // start or stop writing the limited stereo output to a wav file.
    // path: where to write (ignored when stopping).
    // it taps the limiter outputs, so the file is exactly what you hear.
    fun void toggleRecord( string path )
    {
        if( !recording )
        {
            limL => rec.chan(0); limR => rec.chan(1);
            // WvOut2 only writes if something pulls samples through it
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

// FlowerVoice: the sound of one flower. each Flower owns one.
// up to 8 sine partials (one per petal) summed, then a level envelope,
// then a pan. a StifKarp pluck shares the pan but skips the level
// envelope, so you hear the pick even while the voice is silent.
// the voice is only patched into the Mixer while it is live (connect /
// disconnect): a flower connects when it is born and disconnects when it
// is hidden, so the busses only carry flowers that exist.
public class FlowerVoice
{
    SinOsc p[8];            // the partials; only the first n are patched in
    float detune[8];        // ratio per partial (1.0 unless the species is wild)
    float amp[8];           // full-bloom gain of each partial, from the Species
    float mult[8];          // partial k sounds at mult[k] * f0
    int n;                  // how many partials this species has
    Gain sum; Envelope lvl; Pan2 pan; Gain send;
    StifKarp pluckS; Gain pluckG;   // the pick sound and its level
    Mixer @ mix;
    0 => int live;          // 1 while patched into the Mixer
    0.0 => float f0;        // fundamental in Hz
    1.0 => float mask;      // how many partials still sound (wilting thins the timbre)

    // build the internal graph and remember the Mixer. call once.
    // sum -> lvl -> pan, and lvl -> send for the reverb.
    // the pluck goes straight into pan: it is dry only.
    fun void setup( Mixer m )
    {
        m @=> mix;
        for( 0 => int k; k < 8; k++ ) { 1.0 => detune[k]; 0 => p[k].gain; }
        sum => lvl => pan;
        lvl => send;
        pluckS => pluckG => pan;
        0.0 => send.gain;
        // 70 ms: long enough that per-frame level changes (about 16 ms apart)
        // blur into a glide, short enough that moving the hand still feels immediate
        0.0 => lvl.target; 70::ms => lvl.duration;
        0.5 => pluckG.gain;
    }
    // give this voice a timbre (called when a flower is born)
    // copies the partial ratios and amplitudes from the Species, patches
    // in the first s.n oscillators and unpatches the rest.
    // a wild species (the thistle) gets a random detune of up to +/- s.wild
    // cents on each overtone, so its partials never quite line up and it beats.
    fun void species( Species s )
    {
        s.n => n;
        for( 0 => int k; k < 8; k++ )
        {
            if( k < n )
            {
                s.mult[k] => mult[k]; s.amp[k] => amp[k];
                // cents to a frequency ratio: 2^(cents/1200)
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
    // patch this voice into the Mixer's dry and send busses. safe to call twice.
    fun void connect()
    {
        if( live ) return;
        pan.left => mix.dryL; pan.right => mix.dryR;
        send => mix.sendL; send => mix.sendR;
        1 => live;
    }
    // unpatch from the Mixer. safe to call twice.
    fun void disconnect()
    {
        if( !live ) return;
        pan.left =< mix.dryL; pan.right =< mix.dryR;
        send =< mix.sendL; send =< mix.sendR;
        0 => live;
    }
    // set the fundamental (Hz) and move every partial with it, keeping
    // each partial's ratio and its fixed detune
    fun void freq( float f )
    {
        f => f0;
        for( 0 => int k; k < n; k++ ) f * mult[k] * detune[k] => p[k].freq;
    }
    // the actual frequency (Hz) of partial k, detune included.
    // the Vase uses this to find which petals beat or coincide.
    fun float partialHz( int k ) { return f0 * mult[k] * detune[k]; }
    // level/pan/space, once per frame. lvl is an Envelope, so this is smooth.
    // level: target gain (0 = silent), panPos: -1..1 (clamped),
    // wet: reverb send gain (0..1). the pan and send jump; only the level glides.
    fun void set( float level, float panPos, float wet )
    {
        lvl.target( level );
        Ease.clamp( panPos, -1, 1 ) => pan.pan;
        wet => send.gain;
    }
    // per-partial loudness: m = how many partials survive (n .. 1)
    // partials below m play at full amp, the one straddling m is faded by
    // its fraction, the ones above are silent. so a wilting flower loses its
    // top overtones first and the timbre goes duller and purer.
    fun void thin( float m )
    {
        m => mask;
        for( 0 => int k; k < n; k++ )
            amp[k] * Ease.clamp( m - k, 0, 1 ) => p[k].gain;
    }
    // the pick sound: one StifKarp note at the flower's pitch.
    // v: velocity, 0..1
    fun void pluck( float v )
    {
        // keep the string from going too high and thin
        // (drop by octaves until it is at or below 900 Hz, so it stays the same pitch class)
        f0 => float f; while( f > 900 ) f / 2 => f;
        f => pluckS.freq;
        v => pluckS.noteOn;
    }
}
