// Numbered headings, an outline, figures with captions, labels,
// cross-references and footnotes.
#set page(width: 15cm, height: auto, margin: 9mm)
#set text(size: 10pt)
#set heading(numbering: "1.1")
#set enum(numbering: "a)")
#show heading.where(level: 1): set text(size: 12pt)
#show heading.where(level: 2): set text(size: 10.5pt)

#text(size: 16pt, weight: "bold")[Beekeeping field manual]
#v(1mm)
#outline(title: none, indent: auto, depth: 2)

= Inspecting a hive <sec-inspect>
Open the hive on a calm, warm day.#footnote[Below 14 °C the brood chills
quickly; keep inspections under ten minutes.] Work from the side, never
from the front, so the flight path stays clear.

== What to check
+ Eggs and young larvae — proof of a laying queen.
+ Capped honey along the top bars.
+ Space: a crowded box hints at swarming (see @sec-swarm).

#figure(
  table(columns: 3, inset: 2mm, align: center,
    table.header[*Frame*][*Brood*][*Stores*],
    [1–2], [none], [honey],
    [3–7], [capped], [pollen],
    [8–10], [none], [honey],
  ),
  caption: [A healthy brood box seen frame by frame.],
) <tab-frames>

== Recording
Log each visit as in @tab-frames, then note the temperament.#footnote[A
calm colony stays on the comb; a defensive one boils over the top bars.]

= Swarm season <sec-swarm>
Swarming peaks in late spring. The checks in @sec-inspect catch the first
queen cells, and @fig-cell shows what to look for.

#figure(
  box(width: 60%, inset: 4mm, stroke: 0.6pt + luma(160), radius: 2mm)[
    #align(center)[*Queen cell* — peanut-shaped, hanging from the lower edge of a frame.]
  ],
  caption: [Spotting a queen cell.],
) <fig-cell>
