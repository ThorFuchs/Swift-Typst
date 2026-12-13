// Color spaces, mixing, transparency and the three gradient kinds,
// including a sharp (stepped) gradient and gradient-filled text.
#set page(width: 16cm, height: auto, margin: 9mm)
#set text(size: 9.5pt)
#show heading: set text(size: 11pt)

#let chip(fill, label) = stack(spacing: 1.2mm,
  rect(width: 100%, height: 11mm, radius: 1.5mm, fill: fill),
  text(size: 7.5pt, font: "DejaVu Sans Mono", label))

= Color spaces
#grid(columns: (1fr,) * 5, gutter: 3mm,
  chip(oklch(65%, 0.17, 160deg), "oklch"),
  chip(oklab(60%, 0.12, -0.12), "oklab"),
  chip(cmyk(0%, 55%, 80%, 5%), "cmyk"),
  chip(color.hsl(200deg, 80%, 50%), "hsl"),
  chip(luma(40%), "luma"),
)

= Mixing and transparency
#grid(columns: (1fr,) * 5, gutter: 3mm,
  chip(rgb("#4F46E5"), "indigo"),
  chip(color.mix(rgb("#4F46E5"), rgb("#F59E0B")), "mix"),
  chip(rgb("#F59E0B"), "amber"),
  chip(rgb("#4F46E5").transparentize(60%), "60% clear"),
  chip(rgb("#F59E0B").rotate(180deg), "rotate hue"),
)

= Gradients
#let sky = (rgb("#0EA5E9"), rgb("#8B5CF6"), rgb("#F97362"))
#grid(columns: (1fr,) * 3, gutter: 3mm,
  chip(gradient.linear(..sky), "linear"),
  chip(gradient.radial(..sky, center: (30%, 40%)), "radial"),
  chip(gradient.conic(..sky, rgb("#0EA5E9")), "conic"),
  chip(gradient.linear(..sky, angle: 90deg), "linear, 90°"),
  chip(gradient.linear(..sky).sharp(5), "sharp(5)"),
  chip(gradient.linear(..color.map.viridis), "color.map.viridis"),
)

#v(2mm)
// Text gradients span the enclosing container, here a box around the words.
#align(center, box(text(size: 30pt, weight: "bold", fill: gradient.linear(..sky))[Gradient text]))
