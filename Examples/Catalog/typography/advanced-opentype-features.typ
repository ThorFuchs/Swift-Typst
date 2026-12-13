// The bundled fonts side by side, their weights, and OpenType features
// switched on through `text` parameters.
#set page(width: 15cm, height: auto, margin: 9mm)
#set text(font: "Libertinus Serif", size: 10.5pt)
#show heading: set text(size: 12pt)

#let sample = [Quick foxes jump 1234567890]
#let row(name, body) = (text(font: "DejaVu Sans Mono", size: 7.5pt, fill: luma(110), name), body)

= Bundled families
#table(columns: (34mm, 1fr), stroke: none, inset: (x: 0pt, y: 2.4mm),
  ..row("Libertinus Serif", text(font: "Libertinus Serif", sample)),
  ..row("STIX Two Text", text(font: "STIX Two Text", sample)),
  ..row("DejaVu Sans Mono", text(font: "DejaVu Sans Mono", size: 9.5pt, sample)),
)

= Weights and styles
#table(columns: 4, stroke: none, inset: (x: 0pt, y: 1.5mm), column-gutter: 6mm,
  text(weight: "regular")[Regular], text(weight: "semibold")[Semibold],
  text(weight: "bold")[Bold], text(style: "italic")[Italic],
)

= OpenType features
#let pair(name, off, on) = (
  ..row(name, off), on,
)
#table(
  columns: (34mm, 1fr, 1fr), stroke: (_, y) => if y == 0 { (bottom: 0.5pt) },
  inset: (x: 0pt, y: 2.2mm), align: (left, left, left),
  [], text(size: 8.5pt, style: "italic")[off], text(size: 8.5pt, style: "italic")[on],
  ..pair("liga / dlig", text(ligatures: false)[office efficient],
    text(discretionary-ligatures: true)[office efficient]),
  ..pair("number-type", text(number-type: "lining")[Since 1987: 2,450 maps],
    text(number-type: "old-style")[Since 1987: 2,450 maps]),
  ..pair("number-width", stack(spacing: 1mm, text(number-width: "proportional")[1111.11], text(number-width: "proportional")[8888.88]),
    stack(spacing: 1mm, text(number-width: "tabular")[1111.11], text(number-width: "tabular")[8888.88])),
  ..pair("smcp", [Harbour Lane Choir], smallcaps[Harbour Lane Choir]),
  ..pair("frac", [3/4 cup, 1/2 tsp], text(fractions: true)[3/4 cup, 1/2 tsp]),
  ..pair("kerning", text(kerning: false)[AVATAR Today], text(kerning: true)[AVATAR Today]),
  ..pair("tracking", [MORNING EDITION], text(tracking: 0.18em)[MORNING EDITION]),
)
