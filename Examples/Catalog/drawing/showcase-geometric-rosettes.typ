// Generative geometry: rotated regular polygons, star polygons and
// spirograph curves whose points are computed with calc.sin and calc.cos.
#let palette = (rgb("#4F46E5"), rgb("#0D9488"), rgb("#F97362"), rgb("#F59E0B"), rgb("#8B5CF6"), rgb("#0EA5E9"), rgb("#E11D48"))
#let slate = rgb("#334155")

#set page(width: 19cm, height: auto, margin: 11mm, fill: rgb("#FCFBF8"))
#set text(font: "Libertinus Serif", fill: slate)

// Points on a hypotrochoid (spirograph): R fixed ring, r rolling wheel, d pen offset.
#let spiro(R, r, d, scale, turns: 10, steps: 900) = {
  let pts = range(steps + 1).map(i => {
    let t = i / steps * 2 * calc.pi * turns
    let x = (R - r) * calc.cos(t) + d * calc.cos((R - r) / r * t)
    let y = (R - r) * calc.sin(t) - d * calc.sin((R - r) / r * t)
    (x * scale, y * scale)
  })
  (curve.move(pts.first()), ..pts.slice(1).map(p => curve.line(p)))
}
// A star polygon {n/k} with circumradius r.
#let star(n, k, r) = range(n).map(i => {
  let a = i * k * 360deg / n - 90deg
  (r * calc.cos(a), r * calc.sin(a))
})
// Draws around the center of a square tile: (0, 0) is the middle.
#let tile(size, body) = box(width: size, height: size, place(dx: size / 2, dy: size / 2, body))

#text(font: "DejaVu Sans Mono", size: 8pt, tracking: 0.18em, fill: palette.at(0))[STUDIES IN PATTERN · PLATE IV]
#v(-1mm)
#text(size: 26pt, weight: "bold")[Rosettes from simple rules]
#v(4mm)

#let S = 52mm
#grid(columns: (1fr,) * 3, gutter: 6mm, align: center,
  // 1. Twelve squares, each rotated a little further.
  tile(S, for i in range(12) {
    let s = 36mm - i * 2.2mm
    place(dx: -s / 2, dy: -s / 2, rotate(i * 7.5deg, square(size: s,
      stroke: 0.9pt + palette.at(calc.rem(i, 3)).transparentize(i * 5%))))
  }),
  // 2. Nested star polygons in alternating colors.
  tile(S, for (j, (n, k)) in ((12, 5), (9, 4), (7, 3), (5, 2)).enumerate() {
    place(polygon(..star(n, k, 24mm - j * 5mm), fill: palette.at(j + 2).transparentize(80%),
      stroke: 0.9pt + palette.at(j + 2)))
  }),
  // 3. Spirograph traces layered on top of each other.
  tile(S, {
    place(curve(stroke: 0.5pt + palette.at(5), ..spiro(10, 3, 5, 2mm, turns: 3)))
    place(curve(stroke: 0.6pt + palette.at(4), ..spiro(8, 5, 4, 2.3mm, turns: 5)))
    place(curve(stroke: 0.7pt + palette.at(6), ..spiro(7, 2, 1.2, 3mm, turns: 2)))
  }),
)

#v(2mm)
#grid(columns: (1fr,) * 3, gutter: 6mm,
  ..(("Turning squares", "Twelve squares shrink by 2 mm and turn 7.5° each step; fading strokes show depth."),
     ("Star polygons", "{12/5}, {9/4}, {7/3} and {5/2}: connect every k-th of n points on a circle."),
     ("Spirographs", "Three hypotrochoids traced by a pen on a wheel rolling inside a fixed ring."),
  ).map(((t, d)) => [#text(weight: "bold", t) \ #text(size: 9pt, d)]),
)

#v(5mm)
// A frieze of regular polygons with an increasing number of sides.
#align(center, stack(dir: ltr, spacing: 4mm,
  ..range(3, 11).map(n => polygon.regular(size: 14mm, vertices: n,
    fill: palette.at(calc.rem(n, 7)).lighten(70%), stroke: 1pt + palette.at(calc.rem(n, 7))))))
#v(1mm)
#align(center, text(size: 8.5pt, style: "italic")[From triangle to decagon: the more sides, the closer to a circle.])
