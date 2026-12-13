// A handbook page whose lists, headings, outline, footnotes and references
// are all restyled with set and show rules.
#let teal = rgb("#0D9488")
#let amber = rgb("#F59E0B")
#let violet = rgb("#8B5CF6")
#let slate = rgb("#334155")

#set page(width: 17cm, height: auto, margin: (x: 13mm, y: 12mm), fill: rgb("#FFFDF7"))
#set text(font: "Libertinus Serif", size: 10.5pt, fill: slate)
#set par(justify: true, leading: 0.64em)

// Headings: numbered with a colored chip.
#set heading(numbering: "1")
#show heading.where(level: 1): it => block(above: 6mm, below: 3mm)[
  #box(fill: teal, radius: 1.5mm, inset: (x: 2mm, y: 1.2mm),
    text(font: "DejaVu Sans Mono", size: 9pt, fill: white, weight: "bold", counter(heading).display()))
  #h(2mm) #text(size: 14pt, weight: "bold", it.body)
]

// Bullet markers change per nesting level; steps get numbered discs.
#set list(marker: (text(fill: teal)[●], text(fill: amber)[◆], text(fill: violet)[–]), indent: 2mm, body-indent: 2.5mm)
#set enum(numbering: n => box(baseline: 25%, circle(radius: 2.4mm, fill: amber.lighten(70%), stroke: 0.6pt + amber,
  align(center + horizon, text(size: 7.5pt, weight: "bold", fill: amber.darken(40%), str(n))))), body-indent: 3mm, spacing: 2.5mm)

// Term lists become a two-column glossary.
#show terms: it => grid(columns: (28mm, 1fr), row-gutter: 2.2mm, column-gutter: 4mm,
  ..it.children.map(item => (text(weight: "bold", fill: violet, item.term), item.description)).flatten())

// Footnotes and references in the accent color.
#show footnote: set text(fill: teal, weight: "bold")
#show footnote.entry: set text(size: 8.5pt)
#show ref: set text(fill: teal)
#show outline.entry: set text(fill: slate)

#text(font: "DejaVu Sans Mono", size: 8pt, tracking: 0.14em, fill: teal)[THE SLOW PANTRY · CHAPTER 4]
#v(-1mm)
#text(size: 26pt, weight: "bold")[Living jars]
#v(-1mm)
#text(size: 12.5pt, style: "italic")[A short guide to vegetable ferments at home.]

#block(fill: teal.lighten(90%), inset: 4mm, radius: 2mm, width: 100%)[
  #text(font: "DejaVu Sans Mono", size: 7.5pt, tracking: 0.12em, fill: teal)[IN THIS CHAPTER]
  #outline(title: none, depth: 1)
]

= What you need <sec-kit>
- A wide-mouth jar
  - one liter is right for a medium cabbage
  - a lid that lets gas escape
- Coarse salt, free of anti-caking agents#footnote[Additives can cloud the brine and slow the bacteria.]
- Vegetables, as fresh as you can find
  - firm cabbage, carrots, radishes
    - avoid anything bruised

= Making sauerkraut <sec-kraut>
+ Shred one cabbage finely and weigh it.
+ Add 2% of that weight in salt and massage until the leaves weep.
+ Pack tightly into the jar until brine covers the cabbage.
+ Weigh the top down and leave at 18–20 °C for one to three weeks.#footnote[Taste from day seven; colder rooms simply take longer.]

Keep the vegetables submerged at all times — the reason is in @sec-words.

= Words worth knowing <sec-words>
/ Brine: salty water that protects the ferment from mould.
/ Lacto-bacteria: microbes that turn sugars into tangy lactic acid.
/ Kahm yeast: a harmless white film; skim it off and carry on.
/ Burping: opening the lid briefly to release gas.

#v(2mm)
#align(center, text(size: 9pt, style: "italic")[Ready? Return to @sec-kit, gather the kit, and start with @sec-kraut.])
