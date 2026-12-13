// A garden plan drawn with placed shapes: rectangles, ellipses, Bézier
// curves, regular polygons, dashed strokes, rotation and a hand-made arrow.
#set page(width: 16cm, height: auto, margin: 8mm)
#set text(size: 8pt)

#let W = 140mm
#let H = 92mm
#let label(x, y, body) = place(dx: x, dy: y, box(fill: white.transparentize(20%), inset: 1mm, radius: 1mm, body))
#let bed(x, y, w, h, color, name) = {
  place(dx: x, dy: y, rect(width: w, height: h, radius: 1.5mm, fill: color.lighten(75%), stroke: 0.8pt + color))
  label(x + 2mm, y + 2mm, text(fill: color.darken(30%), weight: "bold", name))
}
#let tree(x, y, r) = place(dx: x - r, dy: y - r, circle(radius: r, fill: rgb("#0D9488").transparentize(40%), stroke: 0.6pt + rgb("#0D9488")))

#box(width: W, height: H, {
  // Plot boundary.
  place(rect(width: W, height: H, stroke: (paint: luma(120), thickness: 0.8pt, dash: "dashed")))
  // Winding path from the gate to the bench.
  place(curve(stroke: (paint: rgb("#D6C7A1"), thickness: 6mm, cap: "round"),
    curve.move((10mm, H)), curve.cubic((20mm, 60mm), (70mm, 80mm), (80mm, 50mm)),
    curve.cubic((88mm, 28mm), (110mm, 30mm), (124mm, 16mm))))
  bed(8mm, 8mm, 40mm, 22mm, rgb("#F59E0B"), "Herbs")
  bed(56mm, 8mm, 34mm, 16mm, rgb("#E11D48"), "Strawberries")
  bed(96mm, 46mm, 36mm, 36mm, rgb("#8B5CF6"), "Vegetables")
  // Pond.
  place(dx: 22mm, dy: 40mm, ellipse(width: 30mm, height: 18mm, fill: rgb("#0EA5E9").lighten(60%), stroke: 0.8pt + rgb("#0EA5E9")))
  label(30mm, 46mm, text(fill: rgb("#0369A1"))[Pond])
  tree(76mm, 34mm, 6mm)
  tree(64mm, 74mm, 6mm)
  tree(133mm, 36mm, 4mm)
  // Bench, rotated to face the pond.
  place(dx: 116mm, dy: 9mm, rotate(-30deg, rect(width: 14mm, height: 4mm, fill: rgb("#92400E"))))
  // Compass: a regular triangle and a hand-drawn arrow.
  place(dx: 8mm, dy: 66mm, polygon.regular(size: 9mm, vertices: 3, fill: rgb("#334155")))
  place(dx: 10.4mm, dy: 61mm, text(weight: "bold")[N])
  // Arrow from a note to the gate.
  place(line(start: (36mm, 84mm), end: (16mm, 88mm), stroke: 0.7pt))
  place(polygon(fill: black, (14mm, 88.4mm), (18mm, 86.2mm), (18.4mm, 89.6mm)))
  label(37mm, 80mm)[Gate]
})
#v(2mm)
#text(size: 8pt, fill: luma(90))[Scale 1 : 100. Dashed line: property boundary. Shaded circles: tree canopies.]
