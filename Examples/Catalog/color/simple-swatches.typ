// Colors from hex codes, RGB values and built-in names, lightened and darkened.
#set page(width: 13cm, height: auto, margin: 8mm)

#let swatch(c, name) = stack(spacing: 1.5mm,
  rect(width: 18mm, height: 12mm, radius: 1.5mm, fill: c),
  text(size: 7.5pt, name))

#stack(dir: ltr, spacing: 3mm,
  swatch(rgb("#0D9488"), "hex"),
  swatch(rgb(79, 70, 229), "rgb()"),
  swatch(orange, "orange"),
  swatch(luma(120), "luma"),
  swatch(rgb("#0D9488").lighten(50%), "lighten"),
  swatch(rgb("#0D9488").darken(40%), "darken"),
)
