// A magazine feature page: masthead, raised initial, small-caps byline,
// justified and hyphenated two-column text with a pull quote.
#let ink = rgb("#334155")
#let coral = rgb("#F97362")
#let deep = rgb("#C2410C")
#let paper = rgb("#FFF8F3")
#let kicker(body) = text(font: "DejaVu Sans Mono", size: 7.5pt, tracking: 0.16em, fill: deep, upper(body))

#set page(paper: "a4", margin: (x: 20mm, top: 18mm, bottom: 24mm), fill: paper,
  footer: context {
    line(length: 100%, stroke: 0.4pt + ink)
    v(-1mm)
    grid(columns: (1fr, auto), kicker[Tideline 14], kicker[Page 23])
  })
#set text(font: "Libertinus Serif", size: 10.5pt, fill: ink, number-type: "old-style",
  discretionary-ligatures: true, hyphenate: true, lang: "en")
#set par(justify: true, leading: 0.68em, spacing: 0.9em, first-line-indent: 0pt)


#grid(columns: (1fr, auto), kicker[Tideline · a quarterly of small places], kicker[Issue 14 · Autumn])
#v(-2mm)
#line(length: 100%, stroke: 1.4pt + ink)
#v(-3.4mm)
#line(length: 100%, stroke: 0.4pt + ink)

#v(10mm)
#kicker[Field notes]
#v(1mm)
#text(size: 44pt, weight: "bold", tracking: -0.02em, number-type: "lining")[The lighthouse \ keeper’s garden]
#v(2mm)
#block(width: 82%, text(size: 14.5pt, style: "italic", fill: ink.lighten(20%))[
  On a windswept headland, a retired keeper grows forty kinds of
  salad leaf in the lee of a white tower — and keeps a ledger of every storm.
])
#v(3mm)
#text(size: 9.5pt)[#smallcaps[Words by Elin Marsh] #h(4mm) · #h(4mm) #smallcaps[Drawings by Ravi Teague]]
#v(6mm)

#block(columns(2, gutter: 8mm)[
  #set par(first-line-indent: 1.2em)
  #text(size: 34pt, weight: "bold", fill: coral, baseline: -0.5pt)[T]he path to Gull Point
  ends where the gorse gives up. Beyond it, behind a dry-stone wall three
  feet thick, Hamish Collard has coaxed a kitchen garden out of thin soil
  and salt wind for nineteen years. “The tower does the hard work,” he
  says, pointing to the long shadow it casts across the beds at noon.
  “It breaks the gale. I just turn up with a trowel.”

  The garden is laid out like a compass: four quarters, each named after
  the wind that troubles it least. The northern quarter, sheltered by the
  tower itself, grows the tender things — butterhead, mizuna, a ruffled
  red oak-leaf he has saved seed from since 2009. The western beds, which
  take the worst of the Atlantic, are left to sea kale and samphire.

  It is not a hobby, he says, so much as a negotiation. Every bed is
  edged with driftwood, every path is gravel from the beach below, and
  nothing is planted that cannot survive a night of spray.

  #colbreak()
  #block(inset: (left: 5mm, y: 2mm), stroke: (left: 2.5pt + coral))[
    #set par(justify: false, first-line-indent: 0pt)
    #text(size: 15pt, style: "italic", fill: deep)[“Every storm gets a line in the ledger. The garden
    gets the rest of the page.”]
  ]
  #v(1mm)

  His ledger runs to eleven volumes. Each entry gives the date, the wind
  in points, the barometer at dawn and dusk, and a terse note on what was
  lost: _twelve lettuces, one cloche, the patience of the cat_. Read in
  sequence, the volumes are an almanac of a coast that is slowly
  changing — fewer frosts, wetter springs, gales that arrive in pairs.

  He shares the harvest with the three cottages along the lane and with
  the lifeboat crew, who collect a crate every Friday at 4 o’clock. In
  return they bring seaweed for the beds, 30 kg at a time, hauled up the
  cliff path in feed sacks. “Fair trade,” he says. “They keep the sea off
  people. I keep the slugs off lettuce.”

  As the light goes, he lights the old lamp in the lantern room — no
  longer needed by ships, but still, he insists, useful to gardeners.
])

#v(1fr)
#let fact(n, what) = block(width: 100%, inset: (x: 4mm, y: 3.5mm), fill: coral.lighten(88%), radius: 1.5mm,
  stack(spacing: 2mm,
    text(size: 22pt, weight: "bold", fill: deep, number-type: "lining", n),
    par(justify: false, text(size: 8.5pt, what))))
#kicker[Gull Point in numbers]
#v(-1mm)
#grid(columns: (1fr,) * 4, gutter: 4mm,
  fact[40][kinds of salad leaf grown each year],
  fact[19][years of gardening on the headland],
  fact[11][volumes of storm ledger],
  fact[30 kg][of seaweed per delivery],
)
