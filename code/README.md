# 花音 kanon: a meadow of overtones

Music 256A (CCRMA, Stanford) · Final project, "Design Your Own Interactive Audiovisual Software Tool" · Evelyn Song

Every flower is one tone, and every petal is one of its partials. Pick flowers from the meadow and arrange them in a vase. Partials that coincide are joined by a thread of light. Partials that almost coincide beat, and both petals flicker at exactly that beat rate. The bouquet's roughness is the wind. The newest flower slides into the just ratio that beats least with the others. When nothing is beating, nothing moves. Then you let the bouquet go down the river.

It's an instrument-game, not a sequencer: there's no grid, no loop and no playhead.

## run

```
chuck main.ck              # play
chuck main.ck:auto         # watch the scripted day from the video (~2.5 min)
chuck main.ck:auto:shots   # ...and save screenshots into shots/
chuck main.ck:auto:rec     # ...and record the audio to kanon-take.wav
chuck main.ck:film         # save every frame + the wav (slow), then:
swift tools/film.swift film/frames.txt kanon-take.wav kanon.mp4
```

Requires ChucK **1.5.5+** with ChuGL. Tested with chuck 1.5.5.6 on macOS. Every sound is synthesized: there are no samples and no extra chugins. The macOS app (`kanon.app`, on the project page) bundles chuck and ChuGL.

## play

- **Move:** listen. The flowers nearest the ring under your hand are the loudest.
- **Click a flower:** pick it (it plucks), then carry it.
- **Let go:**
  - in the alcove: it joins the vase
  - in the meadow: it's replanted
  - in the river: you let it go
- **Drag a vase flower:**
  - up or down: retune it (height = pitch). Let go and it settles into a just ratio.
  - sideways: lean, which sets pan and reverb.
- **Hold the vase:** let the whole bouquet go. Dusk falls, and at night its partials come back as fireflies.
- **Keys:**
  - **h** help
  - **f** fullscreen
  - **s** press a keepsake
  - **o** open the last keepsake
  - **p** screenshot
  - **r** record
  - **l** let go
  - **tab** next season

Five things are hidden. The small flower in the top-right corner keeps count, and hovering it gives a hint.

## files

| file | what |
|---|---|
| `main.ck` | entry: wiring, Input, Autopilot, screenshots, film, frame loop |
| `acoustics.ck` | Species (the five flowers), Sethares roughness, just ratios |
| `sound.ck` | Mixer (busses, NRev, wind, grains, limiter, WvOut2) and FlowerVoice |
| `flower.ck` | Flower (petal k = partial k) and Sky (shared state) |
| `garden.ck` | Paper, Particles, Fireflies, Meadow, Vase (pairwise acoustics, negotiation) |
| `levels.ck` | day cycle, letting go, seasons, the five hidden things, keepsakes |
| `util.ck` | colors, height ↔ pitch, hue on the circle of fifths, springs |
| `fonts/` | Shippori Mincho (SIL OFL, see `fonts/OFL.txt`) |
| `keepsakes/` | pressed bouquets: `bouquet-N.txt` (+ a png) |
| `tools/film.swift` | frames + wav → mp4 (macOS, AVFoundation) |
| `sketches/sketches.ck` | milestone 0: the three ideas as line sketches (`chuck sketches/sketches.ck:a`, `:b`, `:c`) |

## keepsake format

```
# 花音 keepsake — a pressed bouquet. one flower per line: species midi lean
season 1
flower 0 55.000000 -0.500000
flower 1 62.019550 0.800000
```

- **species:**
  - 0 kikyō
  - 1 nadeshiko
  - 2 yamabuki
  - 3 asagao
  - 4 azami
- **midi:** continuous, so `62.0196` is a D tuned a pure 3:2 above G.
- **lean:** offset from the vase in world units.
