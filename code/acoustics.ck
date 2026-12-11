//-----------------------------------------------------------------------------
// name: acoustics.ck
// desc: the physics the whole piece is built on.
//
//       two tones sound smooth when their partials coincide and rough when
//       partials land close-but-not-equal: they beat at |f1 - f2| Hz
//       (Helmholtz). Plomp & Levelt (1965) measured how roughness depends on
//       the distance between two partials relative to the critical band;
//       Sethares (2005) fit that curve with two exponentials, used here:
//
//           s = 0.24 / (0.0207 * fmin + 18.96)
//           d = a1 * a2 * ( exp(-3.51 s |df|) - exp(-5.75 s |df|) )
//
//       - Species: a flower's timbre = which partials it has, how loud
//                  (petal count = partial count; petal length = amplitude)
//       - Acoustics: roughness, beating, and "negotiation" — finding the
//                  nearest just ratio to another flower
//
// author: Evelyn Song
// date: fall 2026, Music 256A, Stanford CCRMA
// usage: imported by main.ck — not run on its own
//-----------------------------------------------------------------------------

public class Species
{
    "" => string name;          // romaji, shown on hover
    "" => string kanji;
    int n;                      // number of partials = number of petals
    float mult[8];              // partial k is at mult[k] * f0
    float amp[8];               // relative amplitude (petal length)
    0.0 => float wild;          // cents of random detune per partial (thistle)
    0.32 => float petalW;       // petal width relative to length
    0.0 => float pluckBright;   // StifKarp pickup brightness
    0 => int pointy;            // petal shape: 0 round, 1 pointed

    // harmonic series 1..n with amplitude 1/k^r
    fun void harmonic( int count, float r, int oddOnly )
    {
        count => n;
        for( 0 => int k; k < n; k++ )
        {
            (oddOnly ? (2 * k + 1) : (k + 1)) => int h;
            h => mult[k];
            1.0 / Math.pow( h, r ) => amp[k];
        }
        // normalize so every species is about as loud
        0.0 => float s; for( 0 => int k; k < n; k++ ) amp[k] +=> s;
        for( 0 => int k; k < n; k++ ) amp[k] / s => amp[k];
    }
}

public class Acoustics
{
    Species sp[5];
    0 => static int KIKYO;      // bellflower: 5 partials, mellow
    1 => static int NADESHIKO;  // pink: 7 partials, bright
    2 => static int YAMABUKI;   // kerria: odd partials only, hollow (clarinet-ish)
    3 => static int ASAGAO;     // morning glory: 6 soft partials
    4 => static int AZAMI;      // thistle: detuned partials. it never settles.

    // just ratios a flower may settle into (5-limit, inside one octave)
    [ 1.0, 16.0/15, 9.0/8, 6.0/5, 5.0/4, 4.0/3, 3.0/2, 8.0/5, 5.0/3, 9.0/5, 15.0/8 ] @=> float R[];
    [ "1:1", "16:15", "9:8", "6:5", "5:4", "4:3", "3:2", "8:5", "5:3", "9:5", "15:8" ] @=> string RN[];

    fun void setup()
    {
        sp[KIKYO].harmonic( 5, 1.0, 0 );     "kikyo" => sp[KIKYO].name;     "桔梗" => sp[KIKYO].kanji;
        0.42 => sp[KIKYO].petalW; 1 => sp[KIKYO].pointy; 0.3 => sp[KIKYO].pluckBright;
        sp[NADESHIKO].harmonic( 7, 0.75, 0 ); "nadeshiko" => sp[NADESHIKO].name; "撫子" => sp[NADESHIKO].kanji;
        0.26 => sp[NADESHIKO].petalW; 0 => sp[NADESHIKO].pointy; 0.7 => sp[NADESHIKO].pluckBright;
        sp[YAMABUKI].harmonic( 5, 0.9, 1 );   "yamabuki" => sp[YAMABUKI].name;  "山吹" => sp[YAMABUKI].kanji;
        0.5 => sp[YAMABUKI].petalW; 0 => sp[YAMABUKI].pointy; 0.5 => sp[YAMABUKI].pluckBright;
        sp[ASAGAO].harmonic( 6, 1.4, 0 );     "asagao" => sp[ASAGAO].name;    "朝顔" => sp[ASAGAO].kanji;
        0.62 => sp[ASAGAO].petalW; 0 => sp[ASAGAO].pointy; 0.15 => sp[ASAGAO].pluckBright;
        sp[AZAMI].harmonic( 8, 0.8, 0 );      "azami" => sp[AZAMI].name;      "薊" => sp[AZAMI].kanji;
        0.14 => sp[AZAMI].petalW; 1 => sp[AZAMI].pointy; 0.9 => sp[AZAMI].pluckBright;
        14.0 => sp[AZAMI].wild;
    }

    // Sethares' roughness between two partials
    fun static float rough( float f1, float a1, float f2, float a2 )
    {
        Math.min( f1, f2 ) => float fmin;
        Math.fabs( f2 - f1 ) => float df;
        0.24 / (0.0207 * fmin + 18.96) => float s;
        return a1 * a2 * (Math.exp( -3.51 * s * df ) - Math.exp( -5.75 * s * df ));
    }

    // cents from b up to a
    fun static float cents( float a, float b ) { return 1200.0 * Math.log2( a / b ); }

    // nearest just ratio between frequency f and a reference g.
    // returns the target frequency (or -1 if nothing is within tol cents).
    // the name of the ratio found is left in lastRatio.
    "" => string lastRatio;
    fun float nearestJust( float f, float g, float tol )
    {
        -1.0 => float best; tol => float bestC;
        for( -3 => int o; o <= 3; o++ )
        {
            Math.pow( 2.0, o ) => float oct;
            for( 0 => int i; i < R.size(); i++ )
            {
                g * R[i] * oct => float c;
                Math.fabs( cents( f, c ) ) => float d;
                if( d < bestC ) { d => bestC; c => best; RN[i] => lastRatio; }
            }
        }
        // spell octaves out (2:1, 3:1 ...) when it's an octave of a simple ratio
        if( best > 0 ) { if( lastRatio == "1:1" && Math.fabs( cents( best, g ) ) > 1 ) "octave" => lastRatio; }
        return best;
    }
}
