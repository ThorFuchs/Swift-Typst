// A two-column résumé: tinted sidebar drawn in the page background,
// skill meters made from boxes, a timeline and small-caps section labels.
#let indigo = rgb("#4F46E5")
#let slate = rgb("#334155")
#let soft = rgb("#EEF2FF")
#let muted = slate.lighten(35%)
#let side = 64mm

#set page(paper: "a4", margin: (left: side + 12mm, right: 16mm, y: 18mm),
  background: place(left + top, rect(width: side, height: 100%, fill: soft)))
#set text(font: "Libertinus Serif", size: 10.4pt, fill: slate)
#set par(leading: 0.62em, justify: true)

#let label(body) = {
  v(5.5mm)
  text(font: "DejaVu Sans Mono", size: 7.5pt, fill: indigo, tracking: 0.12em, upper(body))
  v(-1.5mm)
  line(length: 100%, stroke: 0.6pt + indigo.lighten(50%))
  v(1mm)
}
#let meter(name, level) = grid(columns: (1fr, auto), align: horizon, column-gutter: 3mm,
  name,
  stack(dir: ltr, spacing: 1mm, ..range(5).map(i =>
    box(width: 3.2mm, height: 3.2mm, radius: 50%,
      fill: if i < level { indigo } else { indigo.lighten(78%) }))),
)
#let role(title, org, years, body) = grid(columns: (5mm, 1fr),
  {
    box(width: 2.6mm, height: 2.6mm, radius: 50%, stroke: 1.2pt + indigo, fill: white)
  },
  [
    #text(size: 11.5pt, weight: "bold")[#title] #h(1fr) #text(size: 8.5pt, fill: muted, years) \
    #text(fill: indigo, style: "italic", org) #v(1mm)
    #body
    #v(3mm)
  ],
)

// Sidebar, placed into the left band of the page.
#place(left + top, dx: -side - 12mm, box(width: side, inset: (x: 8mm, top: 4mm))[
  #set par(justify: false)
  #box(width: 26mm, height: 26mm, radius: 50%, fill: indigo,
    align(center + horizon, text(size: 26pt, fill: white, weight: "bold")[MS]))
  #label[Contact]
  Westhaven \
  mara.solberg\@example.org \
  +00 555 0142
  #label[Skills]
  #set text(size: 9pt)
  #stack(spacing: 2.4mm,
    meter("Interaction design", 5),
    meter("Prototyping", 5),
    meter("Design systems", 4),
    meter("User research", 4),
    meter("Motion", 3),
  )
  #label[Languages]
  English — native \
  Portuguese — fluent \
  Norwegian — conversational
  #label[Tools]
  Vector drawing, interactive \
  prototypes, front-end code, \
  3D modelling, pen and paper
  #label[Interests]
  Letterpress printing, coastal hiking, field recordings of seabirds.
])

#text(size: 30pt, weight: "bold", fill: slate)[Mara Solberg]
#v(-3mm)
#text(size: 13pt, fill: indigo)[Product designer · tools for makers]
#v(2mm)
Ten years of turning tangled workflows into calm, useful software. I pair
careful research with fast prototyping, and I care about the last ten
percent: motion, wording and accessibility.

#label[Experience]
#role[Lead product designer][Tidewater Labs][2022 — now][
  Led design for a shared workspace used by 40,000 workshop owners.
  Built the component library and cut new-feature design time by a third.
]
#role[Senior designer][Fieldnote Studio][2018 — 2022][
  Designed research tools for ecologists; ran 60+ field interviews and
  shipped an offline-first data-collection app.
]
#role[Interaction designer][Compass & Kettle][2015 — 2018][
  Prototyped kiosk and mobile ordering flows for a chain of tea rooms.
]

#label[Selected projects]
#grid(columns: (1fr, 1fr), gutter: 4mm,
  ..(("Harbour", "Offline maps for kayak guides; 4.8 rating."),
     ("Loom", "Pattern editor for a knitting community."),
     ("Quiet hours", "Focus-mode study across eight teams."),
     ("Seedbank", "Inventory for a heritage seed library."),
  ).map(((t, d)) => block(fill: soft, radius: 2mm, inset: 3mm, width: 100%)[
    #text(weight: "bold", fill: indigo, t) \ #text(size: 9pt, d)
  ])
)

#label[Talks and writing]
#grid(columns: (14mm, 1fr), row-gutter: 2.2mm,
  text(fill: indigo, weight: "bold")[2025], [_Designing for gloves_ — interfaces for people working outdoors, Coastline UX.],
  text(fill: indigo, weight: "bold")[2024], [_The quiet release_ — shipping without launch-day stress, Makers’ Forum.],
  text(fill: indigo, weight: "bold")[2022], [_Offline first, people first_ — essay in the Fieldwork Quarterly.],
)

#label[Education]
*MA Interaction Design*, Northgate School of Art #h(1fr) #text(size: 8.5pt, fill: muted)[2013 — 2015] \
*BA Graphic Communication*, Riverside College #h(1fr) #text(size: 8.5pt, fill: muted)[2010 — 2013]
