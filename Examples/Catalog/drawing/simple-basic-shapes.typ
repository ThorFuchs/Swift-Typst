// The basic shapes, each with a fill and a stroke.
#set page(width: 14cm, height: auto, margin: 8mm)

#stack(dir: ltr, spacing: 5mm,
  rect(width: 20mm, height: 14mm, fill: rgb("#EEF2FF"), stroke: 1pt + rgb("#4F46E5")),
  square(size: 14mm, radius: 3mm, fill: rgb("#F0FDFA"), stroke: 1pt + rgb("#0D9488")),
  circle(radius: 7mm, fill: rgb("#FFF1EE"), stroke: 1pt + rgb("#F97362")),
  ellipse(width: 20mm, height: 12mm, fill: rgb("#FFFBEB"), stroke: 1pt + rgb("#F59E0B")),
  polygon(fill: rgb("#F5F3FF"), stroke: 1pt + rgb("#8B5CF6"),
    (0mm, 14mm), (8mm, 0mm), (16mm, 14mm)),
)
#v(3mm)
#line(length: 100%, stroke: (paint: rgb("#334155"), thickness: 1pt, dash: "dashed"))
