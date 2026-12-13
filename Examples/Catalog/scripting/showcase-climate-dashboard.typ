// A data dashboard generated from inline data: summary tiles computed with
// calc, a multi-series line chart with axes and gridlines, and small-multiple
// rainfall bars — all drawn by reusable Typst functions.
#let indigo = rgb("#4F46E5")
#let teal = rgb("#0D9488")
#let coral = rgb("#F97362")
#let amber = rgb("#F59E0B")
#let sky = rgb("#0EA5E9")
#let slate = rgb("#334155")
#let soft = (rgb("#EEF2FF"), rgb("#F0FDFA"), rgb("#FFF1EE"))

#set page(width: 21cm, height: auto, margin: 11mm, fill: rgb("#FBFBFE"))
#set text(font: "Libertinus Serif", size: 9.5pt, fill: slate)
#let mono(body, fill: slate, size: 7.5pt) = text(font: "DejaVu Sans Mono", size: size, tracking: 0.1em, fill: fill, upper(body))

#let months = ("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")
#let towns = (
  (name: "Saltmere", color: indigo,
    temp: (5.1, 5.4, 7.0, 9.2, 12.4, 15.1, 17.3, 17.2, 15.0, 11.8, 8.3, 6.0),
    rain: (98, 74, 70, 58, 55, 52, 54, 66, 72, 104, 112, 108)),
  (name: "Gull Point", color: teal,
    temp: (7.8, 7.6, 8.9, 10.6, 13.2, 15.8, 17.9, 18.3, 16.7, 13.9, 10.7, 8.8),
    rain: (130, 102, 96, 72, 64, 58, 61, 77, 92, 128, 144, 140)),
  (name: "Ashbury Fen", color: coral,
    temp: (3.6, 4.1, 6.8, 9.6, 13.4, 16.6, 19.2, 18.9, 15.9, 11.6, 7.0, 4.4),
    rain: (52, 40, 42, 44, 48, 55, 50, 56, 50, 60, 58, 54)),
)

#let mean(xs) = xs.sum() / xs.len()
#let fmt(x, unit) = str(calc.round(x, digits: 1)) + unit

#mono(fill: indigo, size: 8pt)[Coastal climate normals · 1996–2025]
#v(-1mm)
#text(size: 24pt, weight: "bold")[Three towns, one coastline]
#v(-1mm)
#text(style: "italic", size: 11.5pt)[How distance from the open sea shapes temperature and rain.]
#v(3mm)

// Summary tiles, one per town, computed from the data.
#grid(columns: (1fr,) * 3, gutter: 4mm,
  ..towns.enumerate().map(((i, t)) => block(width: 100%, inset: 4mm, radius: 2mm, fill: soft.at(i),
    stroke: (top: 2.5pt + t.color))[
    #text(size: 13pt, weight: "bold", fill: t.color.darken(15%), t.name)
    #v(-1mm)
    #grid(columns: (1fr, 1fr, 1.15fr), row-gutter: 1.5mm,
      mono[Mean], mono[Range], mono[Rain],
      text(size: 12.5pt, weight: "bold", fmt(mean(t.temp), " °C")),
      text(size: 12.5pt, weight: "bold", fmt(calc.max(..t.temp) - calc.min(..t.temp), " K")),
      text(size: 12.5pt, weight: "bold", str(t.rain.sum()) + " mm"),
    )
  ]),
)

#v(4mm)
// A reusable line chart: series is an array of (color, values).
#let line-chart(series, labels, width: 100mm, height: 50mm, lo: 0, hi: 20, step: 5, unit: "") = {
  let n = labels.len()
  let x(i) = i / (n - 1) * width
  let y(v) = height - (v - lo) / (hi - lo) * height
  box(width: width, height: height + 6mm, {
    for v in range(lo, hi + 1, step: step) {
      place(line(start: (0pt, y(v)), end: (width, y(v)), stroke: (paint: luma(225), thickness: 0.5pt)))
      place(dx: -9mm, dy: y(v) - 1.5mm, box(width: 7mm, align(right, text(size: 7pt, fill: luma(120), str(v) + unit))))
    }
    for (i, l) in labels.enumerate() {
      place(dx: x(i) - 4mm, dy: height + 1.5mm, box(width: 8mm, align(center, text(size: 7pt, fill: luma(110), l))))
    }
    for (color, values) in series {
      place(curve(stroke: (paint: color, thickness: 1.6pt, join: "round"),
        curve.move((x(0), y(values.first()))),
        ..values.enumerate().slice(1).map(((i, v)) => curve.line((x(i), y(v))))))
      for (i, v) in values.enumerate() {
        place(dx: x(i) - 1.2mm, dy: y(v) - 1.2mm, circle(radius: 1.2mm, fill: white, stroke: 1pt + color))
      }
    }
  })
}

#grid(columns: (1.55fr, 1fr), gutter: 7mm,
  block(width: 100%, inset: (left: 10mm, rest: 4mm), radius: 2mm, fill: white, stroke: 0.5pt + luma(225))[
    #h(-6mm) #mono[Mean monthly temperature]
    #v(1mm)
    #line-chart(towns.map(t => (t.color, t.temp)), months.map(m => m.first()),
      width: 98mm, height: 52mm, lo: 0, hi: 20, step: 5, unit: "°")
    #v(-2mm)
    #h(-6mm) #stack(dir: ltr, spacing: 4mm, ..towns.map(t => stack(dir: ltr, spacing: 1.5mm,
      box(width: 5mm, height: 1.6pt, fill: t.color, baseline: -1mm), text(size: 8pt, t.name))))
  ],
  block(width: 100%, inset: 4mm, radius: 2mm, fill: white, stroke: 0.5pt + luma(225))[
    #mono[Monthly rainfall, mm]
    #v(1mm)
    #let top = calc.max(..towns.map(t => calc.max(..t.rain)))
    #for t in towns [
      #grid(columns: (17mm, 1fr), align: bottom, column-gutter: 2mm,
        text(size: 8pt, weight: "bold", fill: t.color.darken(10%), t.name),
        grid(columns: (1fr,) * 12, column-gutter: 0.8mm, align: bottom,
          ..t.rain.map(r => rect(width: 100%, height: r / top * 13mm, radius: (top: 0.6mm),
            fill: if r == calc.max(..t.rain) { t.color } else { t.color.lighten(55%) }))),
      )
      #v(1.5mm)
    ]
    #grid(columns: (17mm, 1fr), column-gutter: 2mm, [],
      grid(columns: (1fr,) * 12, column-gutter: 0.8mm, ..months.map(m => align(center, text(size: 6.5pt, fill: luma(110), m.first())))))
  ],
)

#v(3mm)
// Findings derived from the data rather than typed by hand.
#let warmest = towns.sorted(key: t => -calc.max(..t.temp)).first()
#let wettest = towns.sorted(key: t => -t.rain.sum()).first()
#let mildest = towns.sorted(key: t => calc.max(..t.temp) - calc.min(..t.temp)).first()
#block(width: 100%, inset: 4mm, radius: 2mm, fill: rgb("#FFFBEB"), stroke: (left: 3pt + amber))[
  #mono(fill: amber.darken(25%))[What the numbers say] \
  *#warmest.name* has the warmest month (#fmt(calc.max(..warmest.temp), " °C") in
  #months.at(warmest.temp.position(v => v == calc.max(..warmest.temp)))).
  *#wettest.name* is the wettest, with #wettest.rain.sum() mm a year, while
  *#mildest.name* has the gentlest seasons — a range of only
  #fmt(calc.max(..mildest.temp) - calc.min(..mildest.temp), " K") between its coldest and warmest months.
]
