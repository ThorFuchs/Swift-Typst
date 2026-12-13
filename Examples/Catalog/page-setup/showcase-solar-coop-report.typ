// A two-page annual report: a cover band only on page one, mirrored
// inside/outside margins, a running header that names the current section,
// and a footer with page numbers and a progress bar.
#let indigo = rgb("#4F46E5")
#let amber = rgb("#F59E0B")
#let teal = rgb("#0D9488")
#let slate = rgb("#334155")
#let soft = rgb("#FFFBEB")
#let mono(body, fill: slate) = text(font: "DejaVu Sans Mono", size: 7.5pt, tracking: 0.12em, fill: fill, upper(body))

#set page(
  paper: "a4",
  binding: left,
  margin: (inside: 24mm, outside: 18mm, top: 24mm, bottom: 22mm),
  background: context if here().page() == 1 {
    place(top, rect(width: 100%, height: 92mm, fill: gradient.linear(indigo, indigo.darken(35%), angle: 30deg)))
    place(top + right, dx: 26mm, dy: -34mm, circle(radius: 46mm, fill: amber))
    place(top + right, dx: -40mm, dy: 50mm, circle(radius: 7mm, stroke: 1.5pt + amber))
  },
  header: context {
    let p = here().page()
    if p > 1 {
      // Prefer the first section that starts on this page, else the one still running.
      let here-page = query(heading.where(level: 1)).filter(h => h.location().page() == p)
      let previous = query(heading.where(level: 1).before(here()))
      let section = if here-page.len() > 0 { here-page.first().body } else if previous.len() > 0 { previous.last().body }
      set text(fill: slate.lighten(20%))
      grid(columns: (1fr, auto), mono[Sunfield Energy Co-op · Annual report 2026], mono(section, fill: indigo))
      v(-1.5mm)
      line(length: 100%, stroke: 0.5pt + slate.lighten(70%))
    }
  },
  footer: context {
    let (p, n) = (counter(page).get().first(), counter(page).final().first())
    grid(columns: (auto, 1fr, auto), align: horizon, column-gutter: 4mm,
      text(font: "DejaVu Sans Mono", size: 7.5pt, fill: indigo, weight: "bold")[#if p < 10 [0]#p],
      box(width: 100%, height: 1.2mm, radius: 1mm, fill: indigo.lighten(85%),
        box(width: p / n * 100%, height: 100%, radius: 1mm, fill: indigo)),
      mono[of #if n < 10 [0]#n],
    )
  },
)
#set text(font: "Libertinus Serif", size: 10.5pt, fill: slate)
#set par(justify: true, leading: 0.66em)
#show heading.where(level: 1): it => block(above: 7mm, below: 3.5mm)[
  #mono(fill: amber.darken(20%))[Section #counter(heading).display("01")]
  #v(-2mm)
  #text(size: 17pt, weight: "bold", it.body)
]
#set heading(numbering: "1")

// Cover band (drawn by the page background on page one).
#block(height: 66mm - 24mm + 22mm, width: 100%)[
  #set text(fill: white)
  #mono(fill: amber.lighten(40%))[Annual report · 2026]
  #v(2mm)
  #text(size: 34pt, weight: "bold")[Sunfield Energy \ Co-operative]
  #v(1mm)
  #text(size: 13pt, style: "italic")[A year of rooftops, batteries and shared power.]
]
#v(10mm)

#let stat(color, value, what) = block(width: 100%, inset: 4mm, radius: 2mm, fill: color.lighten(90%),
  stroke: (top: 2.5pt + color))[
  #text(size: 20pt, weight: "bold", fill: color.darken(10%), value) \
  #text(size: 9pt, what)
]
#grid(columns: (1fr,) * 3, gutter: 5mm,
  stat(indigo)[412 kWp][installed on 63 rooftops],
  stat(amber)[386 MWh][generated this year],
  stat(teal)[1,240][member households],
)

= A letter from the board
This was the year the co-operative stopped being an experiment. In
January we had panels on thirty-one roofs; by December, sixty-three
homes, two schools and the village hall were sharing their surplus
through our community battery. Every kilowatt-hour that once leaked back
to the grid at a fraction of its value now powers a neighbor’s kettle.

None of it would have happened without volunteers. Members surveyed
roofs, explained tariffs on doorsteps and, on one memorable Saturday,
carried forty-eight panels up the church lane by hand when the lorry
could not make the turn. Thank you.

= Generation
Output tracked the seasons closely. The long, clear June delivered a
record 58 MWh, while December — short days and three weeks of fog —
produced barely a sixth of that. The battery smoothed the evening peak
on 291 days, saving members an average of £148 each over the year.

#v(2mm)
#let months = ("J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D")
#let mwh = (9, 14, 27, 39, 50, 58, 55, 47, 35, 24, 12, 10)
#block(fill: soft, radius: 2mm, inset: 5mm, width: 100%)[
  #mono[Monthly generation, MWh]
  #v(1mm)
  #grid(columns: (1fr,) * 12, column-gutter: 2.5mm, row-gutter: 1.5mm, align: bottom + center,
    ..mwh.map(v => stack(spacing: 1mm, text(size: 7.5pt, str(v)),
      rect(width: 100%, height: v * 0.6mm, radius: (top: 1mm), fill: if v == calc.max(..mwh) { amber } else { indigo.lighten(30%) }))),
    ..months.map(m => text(font: "DejaVu Sans Mono", size: 7pt, m)),
  )
]

= Projects
#let milestone(color, when, title, body) = grid(columns: (22mm, 4mm, 1fr), column-gutter: 3mm,
  align(right, mono(fill: color.darken(10%), when)),
  box(width: 3mm, height: 3mm, radius: 50%, fill: color, baseline: -0.5mm),
  [*#title* \ #body],
)
#stack(spacing: 4mm,
  milestone(indigo)[February][Hall roof][98 panels on the village hall, wired to the stage lighting first.],
  milestone(amber)[May][Community battery][A 250 kWh battery in the old telephone exchange.],
  milestone(teal)[August][School program][Two primary schools, with a live output display in each classroom.],
  milestone(indigo)[November][Fair-share tariff][Members on low incomes pay half price for midday power.],
)

#v(3mm)
#block(inset: (left: 6mm, y: 2mm), stroke: (left: 3pt + amber))[
  #text(size: 14pt, style: "italic")[“Our electricity now comes from the roof across the road. My
  grandchildren think that is the most normal thing in the world.”]
  #v(1mm)
  #mono[Member since 2021, Orchard Row]
]

= Finances
The co-operative closed the year with a modest surplus, which members
voted to split between a maintenance reserve and a fund for insulating
the homes of members on low incomes.

#table(
  columns: (1fr, auto, auto), stroke: none, inset: (x: 2mm, y: 2.2mm),
  align: (left, right, right),
  fill: (_, y) => if y == 0 { indigo.lighten(88%) } else if calc.even(y) { luma(248) },
  table.header[*Item*][*2025*][*2026*],
  [Electricity sales to members], [£41,200], [£63,900],
  [Export to the grid], [£12,800], [£9,600],
  [Maintenance and insurance], [−£14,300], [−£18,100],
  [Battery loan repayments], [−£22,000], [−£22,000],
  table.hline(stroke: 0.6pt + slate),
  [*Surplus*], [*£17,700*], [*£33,400*],
)

= Looking ahead
Next year we plan a second battery at the primary school, solar
canopies over the station car park and a pilot of shared electric
cargo bikes charged entirely from members’ roofs. The annual meeting is
on 14 March in the village hall; every member has one vote, however
many shares they hold.

#v(1fr)
#align(center, text(size: 8.5pt, style: "italic", fill: slate.lighten(30%))[
  Sunfield Energy Co-operative is a fictional organization. All figures are invented.
])
