// Inline data processed with map, sorting, sums and filters, then shown as
// a ranked table with conditional styling and a generated bar chart.
#set page(width: 16cm, height: auto, margin: 9mm)
#set text(size: 9.5pt)
#let sky = rgb("#0EA5E9")
#let rose = rgb("#E11D48")

#let results = (
  (team: "Harbour Herons", won: 9, drawn: 3, lost: 2, scored: 31, conceded: 14),
  (team: "Millbrook Otters", won: 7, drawn: 5, lost: 2, scored: 26, conceded: 15),
  (team: "Kestrel Vale", won: 8, drawn: 1, lost: 5, scored: 29, conceded: 22),
  (team: "Northgate Rovers", won: 4, drawn: 6, lost: 4, scored: 18, conceded: 19),
  (team: "Cliffside Athletic", won: 3, drawn: 4, lost: 7, scored: 15, conceded: 24),
  (team: "Saltmere Swifts", won: 2, drawn: 3, lost: 9, scored: 12, conceded: 37),
)

// Derived values: points and goal difference, then sort by points.
#let rows = (
  results
    .map(r => r + (points: 3 * r.won + r.drawn, diff: r.scored - r.conceded))
    .sorted(key: r => (-r.points, -r.diff))
)
#let signed(x) = if x > 0 { "+" + str(x) } else { str(x).replace("-", "−") }

= Coastal league · final table

#table(
  columns: (auto, 1fr, auto, auto, auto, auto, auto),
  align: (right, left, center, center, center, right, right),
  stroke: (_, y) => if y == 0 { (bottom: 0.8pt) } else { (bottom: 0.3pt + luma(220)) },
  fill: (_, y) => if y == 1 { sky.lighten(85%) } else if y == rows.len() { rose.lighten(88%) },
  table.header[*\#*][*Team*][*W*][*D*][*L*][*GD*][*Pts*],
  ..rows.enumerate().map(((i, r)) => (
    str(i + 1), r.team, str(r.won), str(r.drawn), str(r.lost),
    text(fill: if r.diff < 0 { rose } else { black }, signed(r.diff)),
    strong(str(r.points)),
  )).flatten(),
)
#text(size: 8pt, fill: luma(100))[Blue: champions. Red: relegated. Points are 3 for a win and 1 for a draw.]

= Goals scored
#let top = calc.max(..rows.map(r => r.scored))
#grid(columns: (32mm, 1fr), row-gutter: 1.6mm, column-gutter: 3mm, align: horizon,
  ..rows.sorted(key: r => -r.scored).map(r => (
    align(right, r.team),
    stack(dir: ltr, spacing: 2mm,
      box(width: r.scored / top * 80%, height: 3.2mm, radius: 1mm, fill: sky),
      text(size: 8.5pt, str(r.scored))),
  )).flatten(),
)

#let total = rows.map(r => r.scored).sum()
#let clean = rows.filter(r => r.conceded < 20).len()
League total: *#total goals* in #calc.quo(rows.map(r => r.won + r.drawn + r.lost).sum(), 2) matches;
#clean teams conceded fewer than twenty.
