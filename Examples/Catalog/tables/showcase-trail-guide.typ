// A polished comparison table: section rows spanning all columns, colored
// badges, difficulty dots, inline distance bars and custom rules.
#let teal = rgb("#0D9488")
#let amber = rgb("#F59E0B")
#let rose = rgb("#E11D48")
#let indigo = rgb("#4F46E5")
#let slate = rgb("#334155")

#set page(width: 19cm, height: auto, margin: 10mm, fill: rgb("#FAFAF9"))
#set text(font: "Libertinus Serif", size: 10pt, fill: slate)

#let badge(body, color) = box(fill: color.lighten(85%), inset: (x: 2mm, y: 1mm), radius: 99pt,
  text(size: 8pt, weight: "bold", fill: color.darken(15%), body))
#let level = (easy: ("Easy", teal, 1), moderate: ("Moderate", amber, 2), hard: ("Hard", rose, 3))
#let dots(n, color) = stack(dir: ltr, spacing: 1mm,
  ..range(3).map(i => circle(radius: 1.4mm, fill: if i < n { color } else { color.lighten(80%) }, stroke: none)))
#let bar(km) = box(width: 26mm, height: 2.2mm, radius: 1mm, fill: indigo.lighten(85%),
  box(width: km / 22 * 100%, height: 100%, radius: 1mm, fill: indigo))

#let trails = (
  ("Coast and cliffs", (
    ("Gull Point loop", 6.5, 180, "easy", "Sea views all the way; café at the lighthouse."),
    ("Seven Coves path", 14.2, 640, "moderate", "Steep steps down to each cove."),
    ("Black Rock traverse", 21.0, 1120, "hard", "Exposed ridge; check the tide table."),
  )),
  ("Forest and valley", (
    ("Millstream walk", 4.8, 90, "easy", "Step-free boardwalk, good for buggies."),
    ("Old Oak ridge", 11.3, 410, "moderate", "Bluebells in May; muddy after rain."),
  )),
)

#text(font: "DejaVu Sans Mono", size: 8pt, tracking: 0.14em, fill: teal)[HEADLAND TRAILS · SEASON GUIDE]
#v(-2mm)
#text(size: 22pt, weight: "bold")[Five walks, from stroll to scramble]
#v(1mm)

#table(
  columns: (auto, auto, auto, auto, auto, 1fr),
  align: (x, y) => (left, left, right, left, center, left).at(x) + horizon,
  stroke: none,
  inset: (x: 2.5mm, y: 2.6mm),
  table.header(
    ..("Trail", "Distance", "Ascent", "Difficulty", "", "Notes").map(h =>
      text(font: "DejaVu Sans Mono", size: 7.5pt, tracking: 0.08em, fill: slate.lighten(30%), upper(h)))
  ),
  table.hline(stroke: 1pt + slate),
  ..for (section, rows) in trails {
    (table.cell(colspan: 6, fill: teal.lighten(90%), inset: (x: 2.5mm, y: 2mm),
      text(weight: "bold", fill: teal.darken(20%), section)),)
    for (i, (name, km, up, lvl, note)) in rows.enumerate() {
      let (label, color, n) = level.at(lvl)
      (
        text(weight: "semibold", name),
        stack(dir: ltr, spacing: 2mm, box(width: 13mm, align(right)[#km km]), bar(km)),
        [#up m],
        badge(label, color),
        dots(n, color),
        text(size: 9pt, style: "italic", note),
      )
      if i < rows.len() - 1 { (table.hline(stroke: 0.4pt + luma(220)),) }
    }
  },
  table.hline(stroke: 1pt + slate),
)
#v(-1mm)
#text(size: 8.5pt, fill: slate.lighten(25%))[Bars are scaled to 22 km. Ascent is total height gained. All trails are fictional.]
