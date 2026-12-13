// A concert poster on a deliberately dark page: layered radial gradients,
// translucent shapes, gradient strokes and a stepped color band.
#let indigo = rgb("#818CF8")
#let violet = rgb("#C4B5FD")
#let coral = rgb("#FDA4AF")
#let amber = rgb("#FCD34D")
#let teal = rgb("#2DD4BF")
#let ink = rgb("#E2E8F0")

#set page(paper: "a4", margin: (x: 18mm, y: 18mm),
  fill: gradient.linear(rgb("#0B1026"), rgb("#1E1B4B"), rgb("#3B0764"), angle: 90deg),
  background: {
    // A glowing moon and a scatter of stars, layered behind the content.
    place(top + right, dx: -24mm, dy: 30mm, circle(radius: 34mm,
      fill: gradient.radial(amber.transparentize(10%), coral.transparentize(60%), rgb("#3B0764").transparentize(100%))))
    for (x, y, r) in ((20, 22, 0.6), (48, 60, 0.4), (90, 14, 0.5), (130, 40, 0.3), (36, 120, 0.4),
      (170, 110, 0.6), (150, 180, 0.35), (8, 165, 0.5), (110, 96, 0.3), (182, 20, 0.4)) {
      place(dx: x * 1mm, dy: y * 1mm, circle(radius: r * 1mm, fill: ink.transparentize(20%)))
    }
    // Rolling hills drawn with curves and translucent gradient fills.
    place(bottom, curve(fill: gradient.linear(teal.transparentize(55%), indigo.transparentize(70%)),
      curve.move((0mm, 0mm)), curve.line((0mm, -70mm)),
      curve.cubic((60mm, -100mm), (120mm, -40mm), (210mm, -80mm)),
      curve.line((210mm, 0mm)), curve.close()))
    place(bottom, curve(fill: rgb("#0B1026").transparentize(15%),
      curve.move((0mm, 0mm)), curve.line((0mm, -40mm)),
      curve.cubic((70mm, -20mm), (130mm, -70mm), (210mm, -45mm)),
      curve.line((210mm, 0mm)), curve.close()))
  },
)
#set text(font: "Libertinus Serif", fill: ink)
#let mono(body, fill: ink, size: 9pt) = text(font: "DejaVu Sans Mono", size: size, tracking: 0.22em, fill: fill, upper(body))

#mono(fill: amber)[Willowmere Gardens presents]
#v(22mm)
// Text gradients span the enclosing container, so the title sits in its own box.
#box(text(size: 80pt, weight: "bold", tracking: -0.02em, fill: gradient.linear(amber, coral, violet))[Night \ Garden])
#v(2mm)
#text(size: 18pt, style: "italic", fill: violet)[Music under the summer stars]
#v(8mm)
#block(width: 62%, stroke: (left: 2pt + gradient.linear(amber, coral, angle: 90deg)), inset: (left: 5mm, y: 1mm))[
  #set text(size: 12pt)
  Bring a blanket. Three evenings of strings, harps and quiet electronics
  among the lantern-lit lawns, ending with a candle walk to the lake.
]

#v(1fr)
#let night(day, date, act, color) = block(width: 100%, inset: 4mm, radius: 2mm,
  fill: color.transparentize(85%), stroke: 0.8pt + color.transparentize(40%))[
  #mono(fill: color, size: 8pt)[#day] \
  #text(size: 26pt, weight: "bold", date) \
  #text(size: 11pt, act)
]
#grid(columns: (1fr,) * 3, gutter: 5mm,
  night("Friday", "17 Jul", "The Lantern Quartet", amber),
  night("Saturday", "18 Jul", "Harp & Hollow", coral),
  night("Sunday", "19 Jul", "Slow Tide ensemble", teal),
)

#v(22mm)
#block(width: 100%, height: 2.5mm, radius: 2mm, fill: gradient.linear(teal, indigo, violet, coral, amber).sharp(5))
#v(2mm)
#grid(columns: (1fr, auto),
  mono(size: 8pt)[Gates 19:30 · music 20:30 · lakeside lawn],
  mono(size: 8pt, fill: amber)[Free with garden entry],
)
