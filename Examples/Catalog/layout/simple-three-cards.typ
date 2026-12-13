// A grid of three equal cards, with content aligned inside each one.
#set page(width: 14cm, height: auto, margin: 8mm)

#let card(title, body) = block(width: 100%, height: 26mm, inset: 3mm,
  stroke: 0.6pt + luma(170), radius: 2mm)[
  #align(center)[*#title*]
  #align(center + horizon, body)
]

#grid(
  columns: (1fr, 1fr, 1fr),
  gutter: 4mm,
  card[Plan][Pick a route and a day.],
  card[Pack][Water, snacks and a map.],
  card[Walk][Start early, finish happy.],
)
