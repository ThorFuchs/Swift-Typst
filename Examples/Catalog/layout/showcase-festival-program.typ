// A festival program laid out on a grid with spanning cells, rotated
// labels, layered placement and stacks.
#let indigo = rgb("#4F46E5")
#let teal = rgb("#0D9488")
#let coral = rgb("#F97362")
#let amber = rgb("#F59E0B")
#let violet = rgb("#8B5CF6")
#let slate = rgb("#334155")

#set page(width: 21cm, height: auto, margin: 10mm, fill: rgb("#FFFDF8"))
#set text(font: "Libertinus Serif", size: 9.5pt, fill: slate)
#let mono(body, fill: slate, size: 7.5pt) = text(font: "DejaVu Sans Mono", size: size, tracking: 0.1em, fill: fill, upper(body))

#let session(color, time, title, who) = block(width: 100%, height: 100%, inset: 3mm, radius: 2mm,
  fill: color.lighten(86%), stroke: (left: 3pt + color))[
  #mono(fill: color.darken(25%), time)
  #v(0.5mm)
  #text(size: 11pt, weight: "bold", title)
  #v(-1mm)
  #text(style: "italic", size: 8.5pt, who)
]
#let stage(name, color) = block(width: 100%, inset: (y: 2mm), stroke: (bottom: 2pt + color),
  align(center, mono(fill: color.darken(20%), size: 8pt, name)))
#let hour(t) = align(right + top, pad(top: 1mm, mono(t)))

// Header: a large title with a decorative circle layered behind it.
#box(width: 100%, height: 34mm, {
  place(top + right, dx: 6mm, dy: -14mm, circle(radius: 26mm, fill: amber.lighten(70%)))
  place(top + right, dx: -30mm, dy: 10mm, circle(radius: 8mm, fill: coral.lighten(55%)))
  place(top + left, stack(spacing: 2mm,
    mono(fill: indigo)[Harbourside folk weekend · Saturday 20 June],
    text(size: 30pt, weight: "bold")[Tides & Tunes],
    text(size: 12pt, style: "italic")[Three stages, one long summer day by the water.],
  ))
})

#grid(
  columns: (12mm, 1fr, 1fr, 1fr),
  rows: (auto,) + (18.5mm,) * 6,
  gutter: 2.5mm,
  [], stage("Quay stage", indigo), stage("Boathouse", teal), stage("Garden tent", coral),
  hour[11:00],
  grid.cell(rowspan: 2, session(indigo, "11:00 – 12:45", "The Saltmere Fiddlers", "Opening set, reels and jigs")),
  session(teal, "11:00", "Shanty workshop", "Bring your loudest voice"),
  session(coral, "11:15", "Storytelling for small sailors", "Ages 4–8"),
  hour[12:00],
  session(teal, "12:00", "Driftwood duo", "Guitar and cello"),
  grid.cell(rowspan: 2, session(coral, "12:00 – 13:40", "Long lunch & open mic", "Sign up at the tent")),
  hour[13:00],
  grid.cell(colspan: 2, block(width: 100%, height: 100%, radius: 2mm, fill: slate, inset: 3mm,
    align(horizon, text(fill: white)[#mono(fill: amber)[13:00 · All stages] #h(3mm) #text(size: 12pt, weight: "bold")[Boat parade along the quay]]))),
  hour[14:00],
  session(indigo, "14:00", "Merrow", "Harp and three voices"),
  session(teal, "14:00", "Ceilidh lesson", "No partner needed"),
  session(coral, "14:00", "Instrument petting zoo", "Try a bodhrán"),
  hour[15:00],
  grid.cell(rowspan: 2, session(indigo, "15:00 – 16:45", "Kestrel Lane band", "Headline set")),
  grid.cell(rowspan: 2, session(teal, "15:00 – 16:45", "Big ceilidh", "Callers: Morag & Ines")),
  session(coral, "15:00", "Poetry by the sea wall", "Open readings"),
  hour[16:00],
  session(coral, "16:00", "Lantern making", "For the evening walk"),
)

#v(3mm)
#grid(columns: (1fr, auto), align: horizon,
  stack(dir: ltr, spacing: 5mm,
    ..((indigo, "Concerts"), (teal, "Dance & workshops"), (coral, "Family & spoken word")).map(((c, l)) =>
      stack(dir: ltr, spacing: 1.5mm, box(width: 3mm, height: 3mm, radius: 50%, fill: c), text(size: 8.5pt, l)))),
  rotate(-3deg, box(fill: coral, inset: (x: 3mm, y: 2mm), radius: 1mm,
    text(fill: white, weight: "bold")[Free entry · all ages])),
)
