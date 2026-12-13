// A timetable with merged cells (colspan/rowspan), zebra striping,
// horizontal rules, a repeating header and a footer row.
#set page(width: 16cm, height: auto, margin: 8mm)
#set text(size: 9.5pt)
#let sky = rgb("#0EA5E9")

#show table.cell.where(y: 0): set text(fill: white, weight: "bold")
#show table.cell.where(y: 1): set text(weight: "bold")

#table(
  columns: (1fr, auto, auto, auto, auto, auto),
  align: (x, y) => if x == 0 { left + horizon } else { center + horizon },
  stroke: (x, y) => (
    top: if y <= 2 { none } else { 0.4pt + luma(215) },
    left: if x == 1 { 0.8pt + sky } else { none },
  ),
  fill: (x, y) => if y == 0 { sky } else if y == 1 { sky.lighten(80%) } else if calc.even(y) { luma(247) },
  inset: (x: 3mm, y: 2.2mm),
  table.header(
    table.cell(rowspan: 2, align: left + horizon)[Coastal line 7 · Stop],
    table.cell(colspan: 3)[Weekdays], table.cell(colspan: 2)[Weekends],
    [Early], [Midday], [Late], [Morning], [Evening],
  ),
  [Harbour Square], [06:10], [12:05], [21:40], [08:30], [18:15],
  [Lighthouse Road], [06:18], [12:13], [21:48], [08:38], [18:23],
  [Old Mill Bridge], [06:27], [12:22], [21:57], [08:47], [18:32],
  [Seal Bay (request stop)], [—], table.cell(colspan: 2, text(style: "italic")[summer only]), [08:55], [18:40],
  [Cliff Top Gardens], [06:41], [12:36], [22:11], [09:01], [18:46],
  [Gull Point Terminus], [06:52], [12:47], [22:22], [09:12], [18:57],
  table.footer(
    table.cell(colspan: 6, align: left, text(size: 8pt, fill: luma(90))[
      Times are departures. Bicycles travel free on weekend services.
    ]),
  ),
)
