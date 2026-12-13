// A recipe card that combines block, grid, stack, place, rotate, align, box and pad.
#set page(width: 16cm, height: auto, margin: 9mm)
#set text(size: 10pt)
#let teal = rgb("#0D9488")

#block(width: 100%, inset: 6mm, radius: 3mm, stroke: 0.8pt + teal, {
  // A badge pinned to the top-right corner, outside the normal flow.
  place(top + right, dx: 2mm, dy: -2mm, rotate(8deg,
    box(fill: teal, inset: (x: 3mm, y: 1.5mm), radius: 1mm, text(fill: white, weight: "bold", size: 8pt)[VEGAN])))

  text(size: 18pt, weight: "bold")[Smoky chickpea stew]
  linebreak()
  text(style: "italic", fill: luma(90))[One pot, forty minutes, serves four]

  v(3mm)
  // Key facts laid out horizontally with stack.
  stack(dir: ltr, spacing: 6mm,
    ..(("Prep", "10 min"), ("Cook", "30 min"), ("Serves", "4"), ("Heat", "mild")).map(((k, v)) =>
      stack(spacing: 1.2mm, text(size: 7.5pt, fill: teal, upper(k)), text(weight: "bold", v))))

  v(2mm)
  line(length: 100%, stroke: 0.5pt + teal.lighten(50%))

  grid(columns: (38%, 1fr), column-gutter: 6mm,
    [
      ==== Ingredients
      #set text(size: 9.5pt)
      #for (q, item) in (("2 tins", "chickpeas"), ("1 tin", "chopped tomatoes"), ("1", "red onion"),
        ("3 cloves", "garlic"), ("2 tsp", "smoked paprika"), ("1 handful", "spinach")) [
        #box(width: 16mm, align(right, text(fill: teal, q))) #h(2mm) #item \
      ]
    ],
    [
      ==== Method
      #[
        #set enum(spacing: 2mm)
        + Soften the onion in oil for five minutes.
        + Add garlic and paprika; stir for one minute.
        + Tip in the tomatoes and the drained chickpeas.
        + Simmer for twenty minutes until thick.
        + Stir through the spinach until wilted.
        + Season and finish with lemon.
      ]
    ],
  )

  v(2mm)
  align(right, pad(right: 1mm, text(size: 8.5pt, style: "italic", fill: luma(100))[Tip: a spoon of yoghurt on top cools the smoke.]))
})
