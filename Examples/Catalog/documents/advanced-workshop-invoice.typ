// An invoice whose line items, subtotal, tax and total are computed from data.
#set page(paper: "a5", margin: (x: 15mm, y: 16mm))
#set text(size: 9.5pt)

#let items = (
  (desc: "Sourdough basics workshop", qty: 2, rate: 85),
  (desc: "Rye and spelt masterclass", qty: 1, rate: 120),
  (desc: "Starter culture kit", qty: 3, rate: 14.5),
  (desc: "Proofing basket, 1 kg", qty: 3, rate: 22),
)
#let tax-rate = 0.2

// Formats a number as pounds with two decimals and thousands separators.
#let money(x) = {
  let cents = int(calc.round(x * 100))
  let whole = str(calc.quo(cents, 100))
  let frac = calc.rem(cents, 100)
  let groups = ()
  while whole.len() > 3 {
    groups.insert(0, whole.slice(whole.len() - 3))
    whole = whole.slice(0, whole.len() - 3)
  }
  groups.insert(0, whole)
  "£" + groups.join(",") + "." + (if frac < 10 { "0" }) + str(frac)
}

#let subtotal = items.map(i => i.qty * i.rate).sum()
#let tax = subtotal * tax-rate
#let accent = rgb("#0D9488")

#grid(columns: (1fr, auto),
  [
    #text(size: 15pt, weight: "bold")[Crumb & Crust Bakehouse] \
    9 Mill Row, Ashbury AB3 5QT
  ],
  align(right)[
    #text(size: 18pt, weight: "bold", fill: accent)[Invoice] \
    No. CC-2026-041 \
    Issued 2 May 2026 · Due 30 May 2026
  ],
)

#v(6mm)
*Billed to* \
Priya Raman, Fernhill Community Kitchen \
22 Orchard Close, Ashbury AB2 8LN

#v(6mm)
#table(
  columns: (1fr, auto, auto, auto),
  align: (left, center, right, right),
  stroke: none,
  inset: (x: 2mm, y: 2.2mm),
  fill: (_, y) => if y == 0 { accent.lighten(85%) },
  table.header[*Description*][*Qty*][*Unit price*][*Amount*],
  table.hline(stroke: 0.8pt + accent),
  ..items.map(i => (i.desc, str(i.qty), money(i.rate), money(i.qty * i.rate))).flatten(),
  table.hline(stroke: 0.5pt + luma(180)),
)

#align(right)[
  #grid(columns: (auto, 26mm), align: (left, right), row-gutter: 2.5mm, column-gutter: 6mm,
    [Subtotal], money(subtotal),
    [VAT (#calc.round(tax-rate * 100)%)], money(tax),
    grid.cell(colspan: 2, line(length: 100%, stroke: 0.5pt)),
    text(weight: "bold")[Total due], text(weight: "bold", fill: accent, money(subtotal + tax)),
  )
]

#v(1fr)
#block(fill: luma(245), inset: 4mm, radius: 2mm, width: 100%)[
  Please pay by bank transfer and quote the invoice number. Thank you for
  baking with us!
]
