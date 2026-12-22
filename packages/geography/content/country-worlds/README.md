# Country worlds — the art brief

A country world is a side-scrolling parallax scene a child walks through after
tapping **Go there** on a country's card. It is not a picture of a country. It
is a place, drawn calmly enough that a five-year-old can look at one thing at a
time.

## The style: the icons, not a painting

**Draw a band the way the app's icons are drawn.** Soft matte clay, rounded
forms, flat areas of colour, gentle even light. A few large shapes rather than
many small ones. No photographic texture, no rendered grass blades, no
individually drawn leaves, no dramatic light.

This is the single biggest thing wrong with both worlds today. The animals and
people standing in them are clay toys; the landscape behind them is a detailed
painting. Put a Tiko elephant in front of the current savannah and the two look
like they come from different apps — because they do.

If a band takes longer than an icon to read, it is too detailed.

## The three rules

**1. Calm before rich.** The first Malta scene failed on this: every band was
packed edge to edge with plants, walls, rocks and flowers, so nothing stood out
and the eye had nowhere to rest. A band should be mostly ground and sky, with a
few things placed on it. If you can remove something and lose nothing, remove it.

**2. Space is a subject.** Each layer needs its own empty room — plain water,
plain field, plain sky. Emptiness is what makes the parallax legible: a child
reads depth from things moving against *nothing*, not against more things.

**3. Accurate, or leave it out.** The first Malta horizon showed a chain of six
or seven islands. Malta has **two** neighbours worth drawing — **Gozo** and
**Comino** — and drawing more teaches a child something false. If a fact is not
known, the band gets empty water instead.

## The layer stack

Seven bands, far to near. Each is a separate PNG with a transparent top.

| Band | What it carries | Notes |
| --- | --- | --- |
| `sky-band` | Sky gradient only | No clouds, no birds |
| `clouds-band` | A few soft clouds | Sparse. Half the width should be empty sky |
| `far-sea-band` | Horizon, water, distant land | Where accuracy lives |
| `<landmark>-band` | The one distant landmark | One per country, not a skyline |
| `<terrain>-band` | The country's ground | The main band; keep it open |
| `near-ground-band` | Ground close to the child | Fewer, larger objects |
| `foreground-band` | A thin fringe at the very bottom | Partly cropped by the screen edge |

### Sizes and shape

- Bands: **2172 × 724** (3:1). They tile horizontally, so **the left and right
  edges must match seamlessly** — a tile is repeated, not stretched.
- Objects (boat, animal, person): **1448 × 1086**, transparent background.
- The ground in a band must reach the **bottom edge of the PNG** with no
  transparent strip, or a line of sky shows through under it.
- Keep the horizon in `far-sea-band` on a straight, consistent line so it can be
  placed against the terrain band without a step.

### Transparency is the whole point

**A band carries no sky of its own.** Everything above its ground must be fully
transparent. This is not a preference — the scene paints a sky and a ground
colour behind the layers, and a band with its own sky baked in covers them, so
the backdrop can do nothing.

It is what is wrong with both worlds now: every band except the far ones is a
finished 16:9 illustration with its own horizon, so they cannot stack, and the
pale strips mid-scene are one band's sky drawn over another band's ground.

### The backdrop

Each scene declares what is behind everything:

```jsonc
"backdrop": { "sky": "#5FB2E4", "ground": "#C67C3E", "horizon": 0.56 }
```

Sky above the horizon, ground below it, `horizon` measured down from the top
like every other `y`. This is what stops a gap between two bands reading as
water. It is already wired through `diorama-core` and the renderer; it only
becomes visible once the bands stop painting their own sky over it.

---

## Malta (`MLT`) — redraw

**What is wrong now:** far too busy; a horizon of six or seven invented islands;
foreground so dense the individual plants are unreadable.

- **Horizon:** open Mediterranean, with **Gozo** and **Comino** only — low,
  honey-coloured limestone, flat-topped, not green hills. Most of the horizon
  should be plain water.
- **Landmark band:** **Valletta** alone — bastion walls rising straight out of
  the water, the dome of the Carmelite church and one or two spires. A silhouette
  of a fortified city, not a full skyline.
- **Terrain:** terraced fields behind **rubble walls** (*ħitan tas-sejjieħ*) —
  dry-stone, honey limestone. A few olive or carob trees. Wide bare terraces
  between them. Malta is low and flat; **no mountains**.
- **Near ground:** pale limestone, a handful of prickly pear and agave, and open
  stony ground between them. Perhaps a third of what is there now.
- **Foreground:** a thin fringe of one or two plant types.
- **Objects:** a **luzzu** (painted boat, Eye of Osiris on the bow) that must sit
  *on water*; a rabbit (*fenek*, the national dish and a real island animal).

## Zimbabwe (`ZWE`) — redraw

`ZWE.json` is written and the **Go there** button works. The art is the problem:
only `far-kopjes` is band-shaped. `sky`, `clouds`, `mid-savannah`, `near-ground`
and `foreground-grass` are each a finished 16:9 illustration carrying its own
sky and horizon, so they cannot stack.

Accuracy notes for whoever draws or checks it: **kopjes** (granite boulder
hills) are the signature landform; msasa and baobab are the trees; Great
Zimbabwe's conical tower is the landmark, not a generic ruin.

---

## Writing the scene file

`<ISO3>.json` places the bands. Positions are fractions of the viewport, `y`
measured **downward** from the top, and a band is anchored at its **foot** and
grows upward — so `y` is the line the band stands on and `height` is how far up
it reaches.

Two things that were wrong in the first Malta scene and are easy to repeat:

- **Every band stood on `y: 1.0`.** They then covered each other completely and
  the sea and the landmark were never visible at all. Stagger the standing lines
  — far bands high on screen, near bands low.
- **Bands were too short**, so a strip of sky showed between one band's foot and
  the next band's top. Make each band tall enough to overlap the one behind it;
  the overlap is hidden, the gap is not.

An object placed in a layer is drawn over that layer's bands but *under* every
nearer layer — so an animal standing on the near ground has to live in the
`nearWorld` layer, not in `life` behind it.
